//
//  MacEndedTabsTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  2026-12-28: from one Mac, an agent in a tab on another was asked to close the tabs it had opened. It did; their
//  sessions ended there, and here the tabs stayed: disconnected, nothing over them, nothing to press. A tab heard its
//  shell end only from its view, and a Mac window has a view only for the tab in front.
//

#if os(macOS)
import AppKit
import Foundation
import Testing
import GlassSSHTransport
@testable import GlassTerminal

@MainActor
@Suite("A Mac tab whose session ended closes, in front or not", .serialized)
struct MacEndedTabsTests {
    /// A window as its view keeps it: found by the registry, its tabs closed as Close Tab closes them.
    @MainActor final class Shown {
        let controller: MacWorkspaceWindowController
        let window = NSWindow()
        private(set) var closed = false

        init(_ controller: MacWorkspaceWindowController, _ manager: SessionManager) {
            self.controller = controller
            window.isReleasedWhenClosed = false
            MacWorkspacePreviewRegistry.shared.register(controller, window: window)
            MacWorkspacePreviewRegistry.shared.setFollowing(windowID: controller.windowID, .init(
                add: { _ in false },
                close: { [weak self] ids in
                    if controller.removeTabs(ids, sessionManager: manager) { self?.closed = true }
                }))
        }

        func remove(_ manager: SessionManager) {
            MacWorkspacePreviewRegistry.shared.remove(controller.windowID)
            for tab in controller.tabs where !tab.isClosed { tab.closeAllSessions(sessionManager: manager) }
        }
    }

    private let server = ServerConfiguration(name: "alpha", host: "192.0.2.10", username: "ann")

    private func withDefaults(_ body: (UserDefaults, SessionManager) async throws -> Void) async throws {
        let suite = "MacEndedTabsTests.\(UUID())"
        let defaults = try #require(UserDefaults.forTest(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try await body(defaults, SessionManager(loadImmediately: false))
    }

    /// A window of SSH tabs, each on a connected terminal, the first in front.
    private func window(_ count: Int, _ defaults: UserDefaults, _ manager: SessionManager) throws -> (Shown, [TerminalSession]) {
        let broker = MacLiveSessionBroker()
        let sessions = (0..<count).map { _ in TerminalSession(server: server, terminalWriteSink: { _ in }) }
        let tabs = sessions.map { session in
            session.state = .connected
            manager.registerSession(session)
            return MacWorkspaceTabRequest(initialPaneIntent: .ssh(serverID: server.id),
                                          liveSessionTicketID: broker.issue(session: session) {})
        }
        let controller = MacWorkspaceWindowController(request: MacWorkspaceLaunchRequest(tabs: tabs),
                                                      liveSessionBroker: broker, defaults: defaults)
        controller.select(controller.tabs[0].workspaceID)
        for (tab, session) in zip(controller.tabs, sessions) {
            #expect(tab.focusedPaneID.flatMap { tab.session(for: $0) } === session)
        }
        return (Shown(controller, manager), sessions)
    }

    /// Until `done`, or two seconds.
    private func wait(until done: @MainActor () -> Bool) async {
        for _ in 0..<200 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("tabs not in front close as their sessions end, and the one in front stays")
    func behind() async throws {
        try await withDefaults { defaults, manager in
            let (shown, sessions) = try window(4, defaults, manager)
            defer { shown.remove(manager) }
            let kept = [shown.controller.tabs[0], shown.controller.tabs[2]].map(\.workspaceID)
            sessions[1].handleCleanRemoteExit()
            sessions[3].handleCleanRemoteExit()
            await wait { shown.controller.tabs.count == 2 }
            #expect(shown.controller.tabs.map(\.workspaceID) == kept)
            #expect(shown.controller.selectedTabID == kept[0])
            #expect(!shown.closed)
            #expect(manager.sessions.map(\.id) == [sessions[0].id, sessions[2].id], "and nothing keeps the ended ones")
        }
    }

    @Test("the last tab's session ending closes the window")
    func last() async throws {
        try await withDefaults { defaults, manager in
            let (shown, sessions) = try window(1, defaults, manager)
            defer { shown.remove(manager) }
            sessions[0].handleCleanRemoteExit()
            await wait { shown.closed }
            #expect(shown.closed)
        }
    }

    @Test("a split tab loses the pane that ended and keeps the other")
    func split() async throws {
        try await withDefaults { defaults, manager in
            let (shown, sessions) = try window(2, defaults, manager)
            defer { shown.remove(manager) }
            let tab = shown.controller.tabs[1]
            let ended = try #require(tab.focusedPaneID)
            tab.addPane(intent: .ssh(serverID: server.id), axis: .horizontal)
            sessions[1].handleCleanRemoteExit()
            await wait { tab.state.root?.paneIDs.count == 1 }
            #expect(tab.state.root?.pane(id: ended) == nil)
            #expect(tab.state.root?.paneIDs.count == 1)
            #expect(shown.controller.tabs.count == 2)
        }
    }

    @Test("a dropped connection keeps its tab, which offers Reconnect")
    func dropped() async throws {
        try await withDefaults { defaults, manager in
            let (shown, sessions) = try window(2, defaults, manager)
            defer { shown.remove(manager) }
            sessions[1].reportError("The connection stopped answering")
            try await Task.sleep(for: .milliseconds(200))
            #expect(shown.controller.tabs.count == 2)
            #expect(sessions[1].isDown && !sessions[1].shellEnded)
        }
    }

    @Test("a tab moved to another window closes there")
    func moved() async throws {
        try await withDefaults { defaults, manager in
            let (first, sessions) = try window(3, defaults, manager)
            let (second, _) = try window(1, defaults, manager)
            defer { first.remove(manager); second.remove(manager) }
            let moving = first.controller.tabs[1].workspaceID
            second.controller.adoptTabs(first.controller.detachTabsForMove([moving]), at: 1)
            second.controller.select(second.controller.tabs[0].workspaceID)
            #expect(first.controller.tabs.count == 2 && second.controller.tabs.count == 2)
            sessions[1].handleCleanRemoteExit()
            await wait { second.controller.tabs.count == 1 }
            #expect(!second.controller.tabs.contains { $0.workspaceID == moving })
            #expect(second.controller.tabs.count == 1 && first.controller.tabs.count == 2)
        }
    }

    @Test("Close in Active takes the tab with its last pane, not only the pane")
    func closedFromActive() async throws {
        try await withDefaults { defaults, manager in
            let (shown, sessions) = try window(2, defaults, manager)
            defer { shown.remove(manager) }
            #expect(MacWorkspacePreviewRegistry.shared.close(sessionID: sessions[1].id, sessionManager: manager))
            #expect(shown.controller.tabs.count == 1)
            #expect(!shown.closed)
        }
    }

    @Test("an agent closing its tab, alone in a window of its own, closes that window")
    func agentsTabAlone() async throws {
        try await withDefaults { defaults, manager in
            let (shown, _) = try window(1, defaults, manager)
            defer { shown.remove(manager) }
            MacAgentTabs().closeTab(shown.controller, shown.controller.tabs[0].workspaceID)
            #expect(shown.closed)
        }
    }

    /// The whole way, as on 2026-12-28: three tabs in tmux on another machine, over SSH, and the sessions of the two
    /// behind ended there by someone else (an agent's `glass close` ends them so).
    @Test("live: tabs on another machine close as their tmux sessions are ended there",
          .enabled(if: LiveRemoteEnvironment.isConfigured, "no test host: set GPT_SSH_TEST_HOST, _USER and a key or password"))
    func liveEndedElsewhere() async throws {
        let endpoint = SSHEndpoint(host: LiveRemoteEnvironment.host!, port: LiveRemoteEnvironment.port,
                                   username: LiveRemoteEnvironment.user!)
        let transport = SSHTransport(route: SSHRoute(target: SSHHop(displayName: "live ended tabs", endpoint: endpoint,
                                                                    credential: .custom("integration"),
                                                                    options: SSHConnectionOptions(keepAliveInterval: 15))),
                                     credentials: LiveCredentialResolver(), trustStore: InMemoryHostTrustStore(),
                                     trustDecider: TrustThisRun())
        try await transport.connect()
        defer { Task { await transport.close() } }
        try await withDefaults { defaults, manager in
            let broker = MacLiveSessionBroker()
            var kept = server
            kept.tmux = true
            var sessions: [TerminalSession] = [], tabs: [MacWorkspaceTabRequest] = []
            for _ in 0..<3 {
                let shell = try await transport.openShell(pty: SSHPTYRequest(columns: 80, rows: 24))
                let session = TerminalSession(server: kept, terminalWriteSink: { try await shell.write($0) })
                session.tmuxCommandRunner = { try await transport.execute($0) }
                manager.registerSession(session)
                // As `SSHConnection.startShellTask` reads one.
                Task { @MainActor in
                    for await output in shell.output {
                        switch output {
                        case .stdout(let data), .stderr(let data): session.feedTerminalData(data)
                        }
                    }
                    if case .remoteClosed = await shell.exit { session.handleCleanRemoteExit() }
                }
                session.state = .connected
                await session.waitForTmuxAttach()
                sessions.append(session)
                tabs.append(MacWorkspaceTabRequest(initialPaneIntent: .ssh(serverID: kept.id),
                                                   liveSessionTicketID: broker.issue(session: session) {}))
            }
            let names = try sessions.map { try #require($0.tmuxSessionName) }
            #expect(Set(names).count == 3)
            let controller = MacWorkspaceWindowController(request: MacWorkspaceLaunchRequest(tabs: tabs),
                                                          liveSessionBroker: broker, defaults: defaults)
            controller.select(controller.tabs[0].workspaceID)
            let shown = Shown(controller, manager)
            defer { shown.remove(manager) }
            func clients() async throws -> String {
                try await transport.execute(TerminalTmux.searchPath + "tmux list-clients -F '#{session_name}'")
            }
            for _ in 0..<50 where !names.allSatisfy(try await clients().contains) { try await Task.sleep(for: .milliseconds(100)) }
            #expect(names.allSatisfy(try await clients().contains), "each tab is on its session")

            for name in names[1...] {
                _ = try await transport.execute(TerminalTmux.searchPath + "tmux kill-session -t '=\(name)'")
            }
            await wait { controller.tabs.count == 1 }
            #expect(controller.tabs.count == 1 && controller.selectedTabID == controller.tabs[0].workspaceID)
            #expect(sessions[0].state == .connected && !shown.closed)
            _ = try await transport.execute(TerminalTmux.searchPath + "tmux kill-session -t '=\(names[0])'")
            await wait { shown.closed }
            #expect(shown.closed)
        }
    }
}
#endif
