import Foundation
import Testing
import GlassConnectionKit
import GlassLayers
import GlassShell
@testable import GlassTerminal

/// What iPhone, iPad and Vision Pro publish to the shared layout (phase 1, 2026-11-22): each workgroup a window, each
/// terminal a tab under the id it keeps across relaunches.
@Suite("The shared layout: the terminals off the Mac")
@MainActor
struct TerminalLayoutSnapshotTests {
    private func server(_ name: String, tmux: Bool) -> ServerConfiguration {
        var server = ServerConfiguration(name: name, host: "\(name).example.com", username: "ann")
        server.tmux = tmux
        return server
    }

    @Test("a terminal in tmux is a tab another device can join; one outside tmux is a shell here; one getting its session waits")
    func tabs() throws {
        let manager = GlassTerminalRuntime(layers: GlassLayerStore.forTest()).sessionManager
        let alpha = server("alpha", tmux: true), bravo = server("bravo", tmux: false)
        let window = manager.createWorkgroup(name: "Work", colorTag: .blue)
        func terminal(_ server: ServerConfiguration, tmux: String?) -> TerminalSession {
            let session = TerminalSession(server: server)
            session.tmuxSessionName = tmux
            manager.registerSession(session)
            _ = manager.appendSession(session, toWorkgroup: window)
            return session
        }
        let inTmux = terminal(alpha, tmux: "glass-3")
        inTmux.tmuxSessionCreated = 1_790_000_000
        let plain = terminal(bravo, tmux: nil)
        _ = terminal(alpha, tmux: nil)  // tmux on its machine, its session not claimed yet

        #expect(TerminalLayoutSnapshot.current(manager, settled: false) == nil,
                "nothing before the last run's windows are back")
        let snapshot = try #require(TerminalLayoutSnapshot.current(manager, settled: true))
        let only = try #require(snapshot.windows.first)
        #expect(snapshot.windows.count == 1 && only.id == window)
        #expect(only.tabs.map(\.id) == [inTmux.layoutTabID, plain.layoutTabID], "the one getting its session isn't listed yet")
        #expect(only.tabs[0] == GlassLayoutSnapshot.Tab(id: inTmux.layoutTabID, title: only.tabs[0].title,
                                                        endpointID: EndpointID(rawValue: alpha.id),
                                                        tmuxSession: "glass-3", tmuxCreated: 1_790_000_000,
                                                        isShellHere: false,
                                                        openSessionID: GlassTerminalCapability.tabID(sessionID: inTmux.id)))
        // Active's group for it lists each tab as the set's tab here, and switches to and ends the set by its entry.
        #expect(only.openSessionID == GlassTerminalCapability.sessionID(workgroupID: window))
        #expect(only.tabs[1].openSessionID == GlassTerminalCapability.tabID(sessionID: plain.id))
        #expect(only.tabs[1].isShellHere && only.tabs[1].tmuxSession == nil
                && only.tabs[1].endpointID == EndpointID(rawValue: bravo.id))

        let empty = manager.createWorkgroup(name: "Empty", colorTag: .blue)
        #expect(TerminalLayoutSnapshot.current(manager, settled: true)?.windows.map(\.id) == [window],
                "a window with no terminal isn't listed: \(empty)")
    }

    /// A window here shows the name its terminals' window has on another device (the owner, 2026-12-01: "not the name
    /// assigned to them on Mac"), and publishes its own: two devices showing the same sessions would otherwise hand one
    /// name back and forth after the window it came from had closed.
    @Test("a window shows the name its terminals' window has elsewhere, through the app's layout, and publishes its own")
    func publishesItsOwnName() throws {
        // Synchronous from here to the last read: no other test's runtime can become the current one meanwhile.
        let runtime = GlassTerminalRuntime(layers: GlassLayerStore.forTest())
        let manager = runtime.sessionManager
        let alpha = server("alpha", tmux: true)
        let window = manager.createWorkgroup(name: alpha.name, colorTag: .blue)
        var held: [(endpoint: EndpointID, name: String)] = []
        for name in ["glass-1", "glass-2"] {
            let session = TerminalSession(server: alpha)
            session.tmuxSessionName = name
            manager.registerSession(session)
            _ = manager.appendSession(session, toWorkgroup: window)
            held.append((EndpointID(rawValue: alpha.id), name))
        }
        let mac = UUID()
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        let elsewhere = GlassLayoutWindowElsewhere(
            window: GlassLayoutWindow(id: mac, name: "Glass Dev", device: "mac", deviceName: "Mac", updatedAt: at),
            tabs: held.enumerated().map { index, tab in
                GlassLayoutTab(id: UUID(), windowID: mac, position: Double(index), title: tab.name, endpointID: tab.endpoint,
                               tmuxSession: tab.name, tmuxCreated: nil, shellDevice: nil, shellDeviceName: nil,
                               splitGroup: nil, updatedAt: at)
            })
        let workgroup = try #require(manager.workgroup(for: window))
        let live = manager.sessions(inWorkgroup: window)
        #expect(GlassTerminalCapability.title(of: workgroup, live: live) == "alpha", "nothing wired in: its own")
        runtime.windowsElsewhere = { [elsewhere] }
        #expect(GlassTerminalCapability.title(of: workgroup, live: live) == "Glass Dev", "Active, the orb, Move Tab To")
        #expect(TerminalLayoutSnapshot.current(manager, settled: true)?.windows.first?.name == "alpha",
                "the layout gets its own name")
    }
}
