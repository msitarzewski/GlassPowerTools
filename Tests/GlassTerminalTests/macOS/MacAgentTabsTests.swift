//
//  MacAgentTabsTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  The `glass` command (agent tabs, phase 2). What must hold, from the owner's rules and the VM runs of 2026-11-27:
//  off until turned on; only from a tab allowed to coordinate; one level; at most 8; an agent drives only what it
//  opened; the caller is known by its processes (or, for OpenCode, the pane it names); a message is one bracketed
//  paste with a sender line and one Enter, and only at rest — never into a dialog, never over a person who took the
//  tab over. tmux is a stand-in here: nothing reaches a real server.
//

#if os(macOS)
import CryptoKit
import Foundation
import Testing
import GlassTerminalEmulator
import GlassTerminalHost
@testable import GlassTerminal

@MainActor
@Suite("glass: agents opening and driving tabs", .serialized)
struct MacAgentTabsTests {
    /// The stand-in tmux: what it was asked, and what it answers.
    final class Fake {
        var calls: [[String]] = []
        /// `#{bracket_paste_flag} #{pane_in_mode} #{pane_current_command}`.
        var display = "1 0 codex"
        /// `#{session_attached}`: the tab's terminal has joined its session.
        var attached = "1"
        var capture = "first line\nsecond line\n\n\n"
        /// `show-environment -t`: a session's own environment; nil, tmux not answering.
        var environment: String? = "GLASS_AGENT_SOCKET=/agent-tabs/control.sock\nPI_PROGRAM_STATUS=1\n"
        var closed: [UUID] = []
        /// `list-panes`: each tab's program and title, by its index; a shell titled by its host when not given.
        var shown: [Int: (program: String, title: String)] = [:]
        /// From another device (D124): `#{session_created}` (nil, no such session) and `#{@glass-window}`.
        var created: String? = nil
        var keptWindow = ""
        /// Tabs a device's request opened, and the session each shows.
        var openedSessions: [UUID: String] = [:]
        var opened: [(targets: [TerminalTmuxTarget], window: UUID?)] = []
    }

    struct Rig {
        let tabs: MacAgentTabs
        let window: MacWorkspaceWindowController
        let fake: Fake

        /// The process a command run in tab `index` connects from.
        func pid(_ index: Int) -> pid_t { pid_t(9_000 + index) }
        func pid(of tab: MacWorkspaceController) -> pid_t { pid(window.tabs.firstIndex { $0 === tab }!) }

        func ask(_ verb: AgentTabs.Verb, from tab: MacWorkspaceController,
                 _ change: @escaping (inout AgentTabs.Request) -> Void = { _ in }) async -> AgentTabs.Reply {
            var request = AgentTabs.Request(verb: verb)
            change(&request)
            return await tabs.reply(to: request, from: pid(of: tab))
        }
    }

    static func session(_ tab: MacWorkspaceController) -> String {
        "s-" + tab.workspaceID.uuidString.prefix(8).lowercased()
    }

    func withRig(tabs count: Int, _ body: (Rig) async throws -> Void) async throws {
        let suite = "MacAgentTabsTests.\(UUID())"
        let defaults = try #require(UserDefaults.forTest(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let window = MacWorkspaceWindowController(request: MacWorkspaceLaunchRequest(), defaults: defaults)
        for _ in 1..<max(1, count) { window.addTab() }
        let fake = Fake()
        let agentTabs = MacAgentTabs()
        agentTabs.isEnabled = { true }
        agentTabs.windows = { [window] }
        agentTabs.sessionOf = { Self.session($0) }
        agentTabs.servers = { [] }
        agentTabs.allowedServers = { [] }
        // This Mac's tabs; a server's are found by the engine itself.
        agentTabs.placesOverride = {
            window.tabs.filter { $0.state.root?.panes.contains { $0.intent.kind == .ssh } != true }.compactMap { tab in
                tab.focusedPaneID.map {
                    MacAgentTabs.Place(window: window, tab: tab, paneID: $0,
                                       session: fake.openedSessions[tab.workspaceID] ?? Self.session(tab))
                }
            }
        }
        agentTabs.tmux = { arguments in
            fake.calls.append(arguments)
            if arguments.first == "display", arguments.last == "#{session_created}" { return fake.created }
            if arguments.first == "display", arguments.last == "#{@glass-window}" { return fake.keptWindow }
            switch arguments.first {
            case "list-panes":
                // Each tab's pane runs as process 1000 + its index, as tmux's pane_pid.
                return window.tabs.enumerated().map { index, tab in
                    let shown = fake.shown[index] ?? ("zsh", "host.local")
                    return "\(Self.session(tab))\t\(1_000 + index)\t%\(index)\t\(shown.program)\t\(shown.title)"
                }.joined(separator: "\n")
            case "display": return arguments.last == "#{session_attached}" ? fake.attached : fake.display
            case "capture-pane": return fake.capture
            case "show-environment": return fake.environment
            default: return ""
            }
        }
        // A command in tab i runs as 9000 + i, a child of that tab's pane process.
        agentTabs.lineage = { pid in pid >= 9_000 ? [pid, pid - 8_000] : [pid] }
        // Never this Mac's processes, whose numbers these stand-ins may share.
        agentTabs.isSharedServer = { _ in false }
        agentTabs.codexNameWait = .zero
        agentTabs.pause = { _ in }
        agentTabs.hears = { _ in true }
        agentTabs.restWait = .zero
        agentTabs.closeTab = { _, id in fake.closed.append(id) }
        agentTabs.coordinationKey = { Self.deviceKey }
        agentTabs.appRun = { TerminalCoordinationGrant.run(device: Self.macDevice, pid: Self.macPID) }
        agentTabs.dateNow = { Self.deviceNow }
        agentTabs.refreshAgentTools = {}
        agentTabs.openWait = .zero
        // Active's open, as a tab added here showing the session.
        agentTabs.openSessions = { targets, into in
            fake.opened.append((targets, into))
            for target in targets {
                if let tab = window.addTab() { fake.openedSessions[tab.workspaceID] = target.name }
            }
        }
        try await body(Rig(tabs: agentTabs, window: window, fake: fake))
    }

    static let deviceKey = SymmetricKey(size: .bits256)
    static let deviceNow = Date(timeIntervalSince1970: 1_800_000_000)
    /// This app's run, as its Open Windows file would say.
    static let macDevice = "this-mac"
    static let macPID = 4_242

    /// A device's request for this run of the app.
    private func grant(_ session: String, allow: Bool = true, nonce: String = UUID().uuidString) -> TerminalCoordinationGrant {
        TerminalCoordinationGrant(session: session, created: 1_799_999_000, allow: allow,
                                  app: TerminalCoordinationGrant.run(device: Self.macDevice, pid: Self.macPID),
                                  device: "Vision Pro", issued: Self.deviceNow, nonce: nonce)
    }

    /// The same, signed with `key` (the devices' own by default).
    private func signed(_ session: String, allow: Bool = true, nonce: String = UUID().uuidString,
                        key: SymmetricKey = deviceKey) -> String {
        grant(session, allow: allow, nonce: nonce).signed(with: key)!
    }

    func allow(_ tab: MacWorkspaceController, in window: MacWorkspaceWindowController) {
        var role = tab.agentRole
        role.allowsCoordination = true
        window.setAgentRole(role, of: tab.workspaceID)
    }

    private func model(of tab: MacWorkspaceController) throws -> SwiftTermHostModel {
        let pane = try #require(tab.focusedPaneID)
        return try #require(tab.localRuntime(for: pane)).model
    }

    // MARK: Who may ask

    @Test("off in Settings, outside the app's tabs, not allowed, or opened by an agent: refused, saying why")
    func refusals() async throws {
        try await withRig(tabs: 2) { rig in
            let first = rig.window.tabs[0]
            rig.tabs.isEnabled = { false }
            #expect(await rig.ask(.list, from: first) == .refused(MacAgentTabs.off))
            rig.tabs.isEnabled = { true }
            #expect(await rig.tabs.reply(to: AgentTabs.Request(verb: .list), from: 4_242) == .refused(MacAgentTabs.notATab),
                    "a process in no tab of the app")
            #expect(await rig.ask(.list, from: first) == .refused(MacAgentTabs.notAllowed))
            allow(first, in: rig.window)
            #expect(await rig.ask(.list, from: first).ok)
            #expect(await rig.ask(.list, from: rig.window.tabs[1]) == .refused(MacAgentTabs.notAllowed), "only the allowed tab")
        }
    }

    @Test("OpenCode's commands run under its shared server: the pane it names is taken, when it is one of these tabs")
    func paneNamed() async throws {
        try await withRig(tabs: 2) { rig in
            allow(rig.window.tabs[1], in: rig.window)
            var request = AgentTabs.Request(verb: .list)
            request.tmuxPane = "%1"
            request.openCodeSession = "ses_1"
            #expect(await rig.tabs.reply(to: request, from: 4_242).ok, "its own processes don't lead to the tab; its pane does")
            request.tmuxPane = "%7"
            #expect(await rig.tabs.reply(to: request, from: 4_242) == .refused(MacAgentTabs.notATab))
            request.tmuxPane = "%1"
            request.openCodeSession = nil
            #expect(await rig.tabs.reply(to: request, from: 4_242) == .refused(MacAgentTabs.notATab),
                    "a pane named by anything but OpenCode isn't taken: a shared server's own pane names its first tab")
        }
    }

    @Test("one tmux session shown in two tabs: refused however it is found, for the user to say which to keep")
    func sessionInTwoTabs() async throws {
        try await withRig(tabs: 3) { rig in
            let tabs = rig.window.tabs
            allow(tabs[1], in: rig.window)
            allow(tabs[2], in: rig.window)
            // Tab 2 names tab 1's session too (the app refuses it a second client; its pane says so).
            let shared = Self.session(tabs[1])
            rig.tabs.placesOverride = {
                tabs.compactMap { tab in
                    tab.focusedPaneID.map {
                        MacAgentTabs.Place(window: rig.window, tab: tab, paneID: $0, session: tab === tabs[2] ? shared : Self.session(tab))
                    }
                }
            }
            #expect(await rig.ask(.list, from: tabs[1]) == .refused(MacAgentTabs.sessionInTabs(2)), "by its processes")
            #expect(await rig.ask(.list, from: tabs[0]) == .refused(MacAgentTabs.notAllowed), "another session's tab: still itself")
            // Codex's background service: by the thread's name, which the one session shows.
            rig.fake.shown = [1: ("codex", "Fix the build | app")]
            let home = try codexHome(names: [("t-build", "Fix the build")])
            defer { try? FileManager.default.removeItem(at: home) }
            rig.tabs.codexHome = { home }
            rig.tabs.lineage = { pid in pid == 7_000 ? [7_000, 6_000] : [pid] }
            rig.tabs.isSharedServer = { $0 == 6_000 }
            var request = AgentTabs.Request(verb: .list)
            request.codexThread = "t-build"
            #expect(await rig.tabs.reply(to: request, from: 7_000) == .refused(MacAgentTabs.sessionInTabs(2)),
                    "one Codex in one session, shown twice: not two Codexes, and not for glass to pick")
            // OpenCode's pane, likewise.
            request.codexThread = nil
            request.tmuxPane = "%1"
            request.openCodeSession = "ses_1"
            #expect(await rig.tabs.reply(to: request, from: 4_242) == .refused(MacAgentTabs.sessionInTabs(2)), "by the pane named")
        }
    }

    /// A Codex home with the index of thread names, and a sub-agent's session file spawned by `parent`.
    private func codexHome(names: [(id: String, name: String)], subagent: (id: String, parent: String)? = nil) throws -> URL {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("codex-home-\(UUID())", isDirectory: true)
        let index = names.map { #"{"id":"\#($0.id)","thread_name":"\#($0.name)","updated_at":"2026-11-30T07:00:00Z"}"# }
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try (index.joined(separator: "\n") + "\n").write(to: home.appendingPathComponent("session_index.jsonl"), atomically: true, encoding: .utf8)
        if let subagent {
            let parts = Calendar.current.dateComponents([.year, .month, .day], from: .now)
            let day = home.appendingPathComponent(String(format: "sessions/%04d/%02d/%02d", parts.year!, parts.month!, parts.day!))
            try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
            let meta = #"{"type":"session_meta","payload":{"id":"\#(subagent.id)","source":{"subagent":{"thread_spawn":{"parent_thread_id":"\#(subagent.parent)","depth":1}}}}}"#
            try (meta + "\n").write(to: day.appendingPathComponent("rollout-2026-11-30T07-00-00-\(subagent.id).jsonl"),
                                    atomically: true, encoding: .utf8)
        }
        return home
    }

    @Test("Codex's background service: the tab whose title names the thread, never the pane the service began in")
    func codexService() async throws {
        try await withRig(tabs: 3) { rig in
            // Tab 0 is a shell the service was started from, days ago; tabs 1 and 2 run Codex, and tab 1 is allowed.
            let tabs = rig.window.tabs
            allow(tabs[1], in: rig.window)
            rig.fake.shown = [1: ("codex", "⠋ Fix the build | app"), 2: ("codex", "Write the docs | app")]
            let long = "Run the shell command glass list and tell me exactly what i…"
            let home = try codexHome(names: [("t-old", "Fix the build"), ("t-build", "Fix the build"), ("t-docs", "Write the docs"),
                                             ("t-long", long)],
                                     subagent: ("t-helper", "t-build"))
            defer { try? FileManager.default.removeItem(at: home) }
            rig.tabs.codexHome = { home }
            // The service's command: no tab among its processes; the service's own TMUX_PANE, tab 0's.
            rig.tabs.lineage = { pid in pid == 7_000 ? [7_000, 6_000] : [pid] }
            rig.tabs.isSharedServer = { $0 == 6_000 }
            func ask(thread: String, pane: String = "%0") async -> AgentTabs.Reply {
                var request = AgentTabs.Request(verb: .list)
                request.tmuxPane = pane
                request.codexThread = thread
                return await rig.tabs.reply(to: request, from: 7_000)
            }
            #expect(await ask(thread: "t-build").ok, "tab 1's thread: tab 1, not the service's tab 0")
            #expect(await ask(thread: "t-docs") == .refused(MacAgentTabs.notAllowed), "tab 2's thread: tab 2, not allowed")
            #expect(await ask(thread: "t-helper").ok, "a sub-agent of tab 1's thread: tab 1")
            #expect(await ask(thread: "t-old") == .refused(MacAgentTabs.codexUnknown),
                    "an older thread of the same name isn't the one tab 1 shows")
            #expect(await ask(thread: "t-gone", pane: "%1") == .refused(MacAgentTabs.codexUnnamed),
                    "a thread Codex hasn't named: refused, though its pane is the allowed tab's")
            rig.fake.shown[2] = ("codex", "Fix the build | app")
            #expect(await ask(thread: "t-build") == .refused(MacAgentTabs.codexNameShared("Fix the build")),
                    "two tabs show the name, and another thread has it too: can't say, and a name of its own will do")
            rig.fake.shown = [1: ("codex", "Write the docs | app"), 2: ("codex", "⠋ Write the docs | app")]
            #expect(await ask(thread: "t-docs") == .refused(MacAgentTabs.codexOpenTwice("Write the docs", tabs: 2)),
                    "one thread open in two tabs: can't say, and a new name would show in both, so quit one")
            rig.fake.shown = [1: ("codex", "⠋ Fix the build | app")]
            rig.fake.shown[2] = ("zsh", "Fix the build | app")
            #expect(await ask(thread: "t-build").ok, "a title like Codex's, from a program that isn't Codex, isn't Codex's")
            rig.fake.shown[1] = ("codex", "app")
            #expect(await ask(thread: "t-build") == .refused(MacAgentTabs.codexUnknown), "a thread not yet named: can't say")
            // A long name, as Codex 0.172 cuts it in the title (the VM, 2026-11-30).
            rig.fake.shown[1] = ("codex", "⠼ Run the shell command glass list and tell me ... | admin")
            #expect(await ask(thread: "t-long").ok, "its title's 45 characters and \"...\" begin the name")
        }
    }

    @Test("a Codex command early in a new thread's first turn waits for Codex to name the thread, then is its tab's")
    func codexNameLater() async throws {
        try await withRig(tabs: 2) { rig in
            allow(rig.window.tabs[1], in: rig.window)
            rig.fake.shown = [1: ("codex", "⠋ app")]
            let home = try codexHome(names: [("t-other", "Something else")])
            defer { try? FileManager.default.removeItem(at: home) }
            rig.tabs.codexHome = { home }
            rig.tabs.lineage = { pid in pid == 7_000 ? [7_000, 6_000] : [pid] }
            rig.tabs.isSharedServer = { $0 == 6_000 }
            var request = AgentTabs.Request(verb: .list)
            request.tmuxPane = "%0"
            request.codexThread = "t-new"
            #expect(await rig.tabs.reply(to: request, from: 7_000) == .refused(MacAgentTabs.codexUnnamed),
                    "not named, and no time to wait: says so")
            // Codex names it while the command waits: its index, then its title.
            var pauses = 0
            rig.tabs.codexNameWait = .seconds(30)
            rig.tabs.pause = { _ in
                pauses += 1
                guard pauses == 2 else { return }
                let index = home.appendingPathComponent("session_index.jsonl")
                let handle = try? FileHandle(forWritingTo: index)
                _ = try? handle?.seekToEnd()
                try? handle?.write(contentsOf: Data(#"{"id":"t-new","thread_name":"Fix the build","updated_at":"2026-11-30T13:42:21Z"}"#.utf8 + [10]))
                try? handle?.close()
                rig.fake.shown[1] = ("codex", "⠙ Fix the build | app")
            }
            #expect(await rig.tabs.reply(to: request, from: 7_000).ok, "the allowed tab, once named")
            #expect(pauses == 2, "asked again until the name came, not after")
        }
    }

    @Test("a shared server begun in a tab ends the walk: its commands aren't that tab's; a command in a tab still is")
    func sharedServerInATab() async throws {
        try await withRig(tabs: 2) { rig in
            let tabs = rig.window.tabs
            allow(tabs[1], in: rig.window)
            rig.fake.shown = [1: ("codex", "Fix the build | app")]
            let home = try codexHome(names: [("t-build", "Fix the build")])
            defer { try? FileManager.default.removeItem(at: home) }
            rig.tabs.codexHome = { home }
            // The service runs as 6000, begun in tab 0 (its pane is process 1000), and still its child.
            rig.tabs.lineage = { pid in pid == 7_000 ? [7_000, 6_000, 1_000] : (pid >= 9_000 ? [pid, pid - 8_000] : [pid]) }
            rig.tabs.isSharedServer = { $0 == 6_000 }
            var request = AgentTabs.Request(verb: .list)
            request.codexThread = "t-build"
            #expect(await rig.tabs.reply(to: request, from: 7_000).ok, "tab 1's thread, though the service is in tab 0")
            request.codexThread = "t-unnamed"
            #expect(await rig.tabs.reply(to: request, from: rig.pid(1)).ok,
                    "Codex without its service: the command is the tab's by its processes, its thread aside")
            #expect(await rig.tabs.reply(to: request, from: rig.pid(0)) == .refused(MacAgentTabs.notAllowed))
        }
    }

    @Test("shared servers are told by their arguments: Codex's service and its keeper, OpenCode's server")
    func sharedServers() {
        #expect(MacAgentTabs.isSharedServer(arguments: ["/x/codex", "app-server", "--listen", "unix://", "--managed-daemon"]))
        #expect(MacAgentTabs.isSharedServer(arguments: ["/x/codex", "app-server", "daemon", "pid-update-loop"]))
        #expect(MacAgentTabs.isSharedServer(arguments: ["codex", "-c", "features.x=true", "app-server"]))
        #expect(MacAgentTabs.isSharedServer(arguments: ["/opt/homebrew/bin/opencode", "serve", "--service"]))
        #expect(MacAgentTabs.isSharedServer(arguments: ["node", "/x/lib/opencode", "serve"]))
        #expect(!MacAgentTabs.isSharedServer(arguments: ["codex", "resume", "--last"]), "Codex in its tab")
        #expect(!MacAgentTabs.isSharedServer(arguments: ["codex", "explain app-server"]), "a prompt that names it")
        #expect(!MacAgentTabs.isSharedServer(arguments: ["/x/codex-code-mode-host", "--listen", "grpc+stdio://"]))
        #expect(!MacAgentTabs.isSharedServer(arguments: ["opencode"]))
        #expect(!MacAgentTabs.isSharedServer(arguments: ["-zsh"]))
        #expect(!MacAgentTabs.isSharedServer(arguments: []))
    }

    @Test("a tab whose session began before agent tabs were on is told apart: its agent gets the command's full path")
    func beganWithoutCommand() async throws {
        try await withRig(tabs: 2) { rig in
            let first = rig.window.tabs[0]
            rig.tabs.sessionsKeepEnvironment = { true }
            #expect(!rig.tabs.beganWithoutCommand(first, installed: false), "made with agent tabs on")
            #expect(rig.fake.calls.contains(["show-environment", "-t", "=" + Self.session(first)]), "its own session asked")
            rig.fake.environment = "PI_PROGRAM_STATUS=1\n"
            #expect(rig.tabs.beganWithoutCommand(first, installed: false), "made before they were on")
            #expect(!rig.tabs.beganWithoutCommand(first, installed: true), "glass in /usr/local/bin: found by name anyway")
            rig.fake.environment = nil
            #expect(!rig.tabs.beganWithoutCommand(first, installed: false), "tmux not answering: can't tell, so not said")
            rig.fake.environment = "PI_PROGRAM_STATUS=1\n"
            rig.tabs.sessionsKeepEnvironment = { false }
            #expect(!rig.tabs.beganWithoutCommand(first, installed: false), "a tmux before 3.2 keeps no session environment")
        }
    }

    @Test("the link for every device: a worker's session names its driver's, at open and again after a relaunch")
    func link() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            #expect(await rig.ask(.open, from: caller) { $0.agent = "codex" }.ok)
            let worker = Self.session(rig.window.tabs[1])
            let set = ["set-option", "-t", "=" + worker + ":", TerminalTmux.driverOption, Self.session(caller)]
            #expect(rig.fake.calls.contains(set), "its driver's session, written on its own")
            rig.fake.calls = []
            rig.tabs.recordLinks()
            #expect(rig.fake.calls.filter { $0.first == "set-option" } == [set], "written again for each worker, once")
        }
    }

    // MARK: open

    @Test("open: a tab after the caller, not chosen, its agent typed into its shell; a handle back")
    func open() async throws {
        try await withRig(tabs: 2) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let chosen = rig.window.selectedTabID
            let reply = await rig.ask(.open, from: caller) { $0.agent = "codex"; $0.name = "tests" }
            #expect(reply.ok)
            let handle = try #require(reply.text)
            #expect(handle.hasPrefix("w") && handle.count == 5)
            #expect(rig.window.tabs.count == 3)
            let worker = rig.window.tabs[1]
            #expect(worker.agentRole == MacAgentTabRole(driver: caller.workspaceID, handle: handle), "right after its driver")
            #expect(worker.tabLabel == "tests")
            #expect(rig.window.selectedTabID == chosen, "the person stays where they are")
            let target = "=" + Self.session(worker) + ":"
            #expect(rig.fake.calls.contains(["send-keys", "-t", target, "-l", "--", "codex"]))
            #expect(rig.fake.calls.last == ["send-keys", "-t", target, "Enter"])

            let second = await rig.ask(.open, from: caller) { $0.command = ["npx", "my tool", "it's"] }
            #expect(second.ok && second.text != handle)
            #expect(rig.window.tabs[2].agentRole.driver == caller.workspaceID, "after the workers it has")
            #expect(rig.fake.calls.contains(["send-keys", "-t", "=" + Self.session(rig.window.tabs[2]) + ":", "-l", "--",
                                             "npx 'my tool' 'it'\\''s'"]), "a command line, quoted for the shell")
        }
    }

    @Test("one level: a tab an agent opened can't open or drive tabs")
    func oneLevel() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            _ = await rig.ask(.open, from: caller) { $0.agent = "pi" }
            let worker = rig.window.tabs[1]
            #expect(await rig.ask(.open, from: worker) == .refused(MacAgentTabs.worker))
            #expect(await rig.ask(.list, from: worker) == .refused(MacAgentTabs.worker))
            #expect(!worker.canCoordinate, "nor can it be allowed to")
        }
    }

    @Test("at most 8 tabs from one tab")
    func cap() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            for _ in 0..<MacAgentTabs.maximumWorkers { #expect(await rig.ask(.open, from: caller).ok) }
            let ninth = await rig.ask(.open, from: caller)
            #expect(!ninth.ok && ninth.text?.contains("8 tabs") == true)
        }
    }

    @Test("an agent drives only what it opened: another tab's handles mean nothing to it; list shows its own")
    func ownWorkersOnly() async throws {
        try await withRig(tabs: 2) { rig in
            let first = rig.window.tabs[0], second = rig.window.tabs[1]
            allow(first, in: rig.window)
            allow(second, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: first) { $0.agent = "codex" }.text)
            let list = await rig.ask(.list, from: first)
            #expect(list.workers?.map(\.handle) == [handle])
            #expect(await rig.ask(.list, from: second).workers == [], "the other tab has none")
            for verb in [AgentTabs.Verb.read, .close] {
                var request = AgentTabs.Request(verb: verb)
                request.handles = [handle]
                let reply = await rig.tabs.reply(to: request, from: rig.pid(of: second))
                #expect(!reply.ok && reply.text?.contains("No tab") == true, "\(verb)")
            }
            #expect(rig.fake.closed.isEmpty)
        }
    }

    // MARK: send

    @Test("send: one bracketed paste with the sender line, then one Enter")
    func send() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller) { $0.agent = "codex" }.text)
            let worker = rig.window.tabs[1]
            rig.fake.calls = []
            let reply = await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "Run the tests.\nReport back." }
            #expect(reply.ok, "\(reply)")
            let target = "=" + Self.session(worker) + ":"
            let setBuffer = try #require(rig.fake.calls.first { $0.first == "set-buffer" })
            let message = try #require(setBuffer.last)
            #expect(message.hasPrefix("From ") && message.contains("in tab \u{2018}"), "\(message)")
            #expect(message.hasSuffix(":\nRun the tests.\nReport back."))
            let order = rig.fake.calls.map { $0.first ?? "" }.filter { ["set-buffer", "paste-buffer", "send-keys"].contains($0) }
            #expect(order == ["set-buffer", "paste-buffer", "send-keys"], "paste, then Enter, once each")
            #expect(rig.fake.calls.contains(["paste-buffer", "-p", "-r", "-d", "-b", "glass-\(handle)", "-t", target]))
            #expect(rig.fake.calls.last == ["send-keys", "-t", target, "Enter"])
        }
    }

    @Test("send refuses a dialog, a person's tab and a scrolled-back or unready terminal; waits out work, then says so")
    func sendGuards() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller) { $0.agent = "pi" }.text)
            let worker = rig.window.tabs[1]
            let status = try model(of: worker).programStatus
            @MainActor func sent() -> Bool { rig.fake.calls.contains { $0.first == "set-buffer" } }
            @MainActor func send() async -> AgentTabs.Reply {
                await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "go" }
            }

            status.receive(Array("state=blocked:app=pi:kind=permission".utf8))
            var reply = await send()
            #expect(!reply.ok && reply.text?.contains("waiting for a person") == true && !sent(), "never into a dialog")

            status.receive(Array("state=working:app=pi".utf8))
            reply = await send()
            #expect(!reply.ok && reply.text?.contains("still working") == true && !sent(), "waited, then said so")

            status.receive(Array("state=idle:app=pi".utf8))
            rig.fake.display = "1 1 pi"
            reply = await send()
            #expect(!reply.ok && reply.text?.contains("scrolled back") == true && !sent())
            rig.fake.display = "0 0 pi"
            reply = await send()
            #expect(!reply.ok && reply.text?.contains("not taking input") == true && !sent())

            rig.fake.display = "1 0 pi"
            try model(of: worker).onUserInput?()
            #expect(worker.agentRole.takenOver, "a person typed in it")
            reply = await send()
            #expect(!reply.ok && reply.text?.contains("took over") == true && !sent())
            var role = worker.agentRole
            role.takenOver = false
            rig.window.setAgentRole(role, of: worker.workspaceID)
            #expect(await send().ok && sent(), "handed back: sends go again")
        }
    }

    @Test("answering what a worker's agent waits for (a folder's trust, a permission, a question) isn't taking it over")
    func answeringIsNotTakingOver() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller) { $0.agent = "pi" }.text)
            let worker = rig.window.tabs[1]
            let status = try model(of: worker).programStatus
            @MainActor func send() async -> AgentTabs.Reply {
                await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "go" }
            }
            // Its own word: blocked on a permission.
            status.receive(Array("state=blocked:app=pi:kind=permission".utf8))
            try model(of: worker).onUserInput?()
            #expect(!worker.agentRole.takenOver, "the person answered its permission prompt")
            status.receive(Array("state=idle:app=pi".utf8))
            #expect(await send().ok, "the driver's sends go on")
            try model(of: worker).onUserInput?()
            #expect(worker.agentRole.takenOver, "typing at its prompt is taking it over")
        }
        // Claude Code, by its screen: the folder-trust dialog, then its prompt.
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            _ = try #require(await rig.ask(.open, from: caller) { $0.agent = "claude" }.text)
            let worker = rig.window.tabs[1]
            // The app gives a Claude Code pane its rules; this stand-in has no screen to read, so the state below stays.
            try model(of: worker).screenRules = .claudeCode
            let status = try model(of: worker).programStatus
            status.readScreen([" Quick safety check: Is this a project you created or one you trust?", " ❯ 1. Yes, I trust this folder",
                               "   2. No, exit", "", " Enter to confirm · Esc to cancel"], rules: .claudeCode)
            try model(of: worker).onUserInput?()
            #expect(!worker.agentRole.takenOver, "the person answered its trust prompt")
            status.readScreen(Self.claudeAtRest, rules: .claudeCode)
            try model(of: worker).onUserInput?()
            #expect(worker.agentRole.takenOver, "typing at its prompt is taking it over")
        }
    }

    @Test("send never types into a shell, whose Enter would run the message as commands; just after open, it waits")
    func sendNeverIntoAShell() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller) { $0.agent = "codex" }.text)
            @MainActor func send() async -> AgentTabs.Reply {
                await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "rm -rf ~" }
            }
            rig.fake.calls = []
            rig.fake.display = "1 0 zsh"
            var reply = await send()
            #expect(!reply.ok && reply.text?.contains("still starting") == true, "its agent just typed: starting")
            rig.tabs.startGrace = .zero
            for shell in ["zsh", "-zsh", "bash", "fish"] {
                rig.fake.display = "1 0 \(shell)"
                reply = await send()
                #expect(!reply.ok && reply.text?.contains("but its shell") == true, "\(shell)")
            }
            #expect(!rig.fake.calls.contains { $0.first == "set-buffer" || $0.first == "paste-buffer" }, "nothing typed")
            rig.fake.display = "1 0 codex"
            #expect(await send().ok)
        }
    }

    @Test("open types the agent's command only once the tab's terminal has joined its session")
    func openWaitsForTheTab() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            rig.fake.attached = "0"
            var pauses = 0
            rig.tabs.pause = { _ in pauses += 1; if pauses == 3 { rig.fake.attached = "1" } }
            #expect(await rig.ask(.open, from: caller) { $0.agent = "pi" }.ok)
            let joined = try #require(rig.fake.calls.lastIndex { $0.last == "#{session_attached}" })
            let typed = try #require(rig.fake.calls.firstIndex { $0.contains("-l") && $0.last == "pi" })
            #expect(joined < typed && pauses >= 3)

            rig.fake.attached = "0"
            rig.tabs.attachWait = .milliseconds(50)
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(10)) }
            rig.fake.calls = []
            #expect(await rig.ask(.open, from: caller) { $0.agent = "codex" }.ok, "never joined: typed all the same")
            #expect(rig.fake.calls.contains { $0.contains("-l") && $0.last == "codex" })
        }
    }

    // MARK: read, wait, close

    @Test("read: the screen's last lines, blank ones at the end dropped")
    func read() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller).text)
            let reply = await rig.ask(.read, from: caller) { $0.handles = [handle]; $0.lines = 20 }
            #expect(reply == AgentTabs.Reply(ok: true, text: "first line\nsecond line"))
            #expect(rig.fake.calls.last == ["capture-pane", "-p", "-J", "-S", "-20", "-t", "=" + Self.session(rig.window.tabs[1]) + ":"])
        }
    }

    @Test("wait: a change after the call — working then done reads as done; an earlier rest doesn't count; time runs out")
    func wait() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller) { $0.agent = "pi" }.text)
            let status = try model(of: rig.window.tabs[1]).programStatus
            status.receive(Array("state=idle:app=pi".utf8))
            var script = ["state=working:app=pi", "state=working:app=pi", "state=done:app=pi"]
            rig.tabs.pause = { _ in if !script.isEmpty { status.receive(Array(script.removeFirst().utf8)) } }
            var request = AgentTabs.Request(verb: .wait)
            request.handles = [handle]
            request.until = .idle
            request.timeout = 60
            var reply = await rig.tabs.reply(to: request, from: rig.pid(of: caller))
            #expect(reply == AgentTabs.Reply(ok: true, text: "\(handle): done"))

            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(20)) }
            reply = await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = .idle; $0.timeout = 0.2 }
            #expect(!reply.ok && reply.text?.hasPrefix("Timed out") == true, "at rest already: not a change after the call")

            status.receive(Array("state=blocked:app=pi:kind=question".utf8))
            reply = await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = .needsInput; $0.timeout = 1 }
            #expect(reply == AgentTabs.Reply(ok: true, text: "\(handle): needs input"), "waiting for a person: said at once")
        }
    }

    @Test("wait counts the turn the last message began, though it ended before the wait and the tab is in sight")
    func waitAfterAFastTurn() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller) { $0.agent = "opencode" }.text)
            let status = try model(of: rig.window.tabs[1]).programStatus
            status.isInSight = true
            status.receive(Array("state=idle:app=opencode".utf8))
            #expect(await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "one word" }.ok)
            // OpenCode answers before the coordinator gets to ask: working, then idle (it never says done).
            status.receive(Array("state=working:app=opencode".utf8))
            status.receive(Array("state=idle:app=opencode".utf8))
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(20)) }
            var request = AgentTabs.Request(verb: .wait)
            request.handles = [handle]
            request.until = .done
            request.timeout = 0.3
            var reply = await rig.tabs.reply(to: request, from: rig.pid(of: caller))
            #expect(reply == AgentTabs.Reply(ok: true, text: "\(handle): idle"), "its turn ended after the message")
            reply = await rig.tabs.reply(to: request, from: rig.pid(of: caller))
            #expect(!reply.ok && reply.text?.hasPrefix("Timed out") == true, "counted once: no new message, no new turn")
        }
    }

    /// A worker tab running a command, not an agent; the caller's `wait` on it.
    private func withCommand(_ body: (Rig, String, SwiftTermHostModel, @escaping (AgentTabs.Until?) async -> AgentTabs.Reply)
        async throws -> Void) async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller) { $0.command = ["make", "test"] }.text)
            let model = try model(of: rig.window.tabs[1])
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(20)) }
            try await body(rig, handle, model) { until in
                await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = until; $0.timeout = 0.2 }
            }
        }
    }

    @Test("wait on a command: passed or failed by its exit status, unknown when none was heard, whatever it waits for",
          arguments: [(0, "exited, status 0", AgentTabs.WaitResult.passed), (2, "exited, status 2", .failed),
                      (nil, "exited, status unknown", .unknown)] as [(Int?, String, AgentTabs.WaitResult)])
    func waitTellsPassFromFail(status: Int?, words: String, result: AgentTabs.WaitResult) async throws {
        try await withCommand { rig, handle, model, wait in
            rig.tabs.commandRuns = { _ in true }
            for until in [AgentTabs.Until.exited, .done] {
                #expect(await wait(until).text?.hasPrefix("Timed out") == true, "still running")
            }
            rig.tabs.commandRuns = { _ in false }
            model.noteEnded(TerminalEndedCommand(status: status, command: "make test"))
            let answer = AgentTabs.Reply(ok: true, text: "\(handle): \(words)", result: result)
            #expect(await wait(.any) == answer, "over before the wait was asked")
            #expect(await wait(.any).text?.hasPrefix("Timed out") == true, "any change: told once")
            for until in [AgentTabs.Until.exited, .done, .idle] { #expect(await wait(until) == answer) }
            // Someone types another command there: the answer stays the opened one's.
            model.noteEnded(TerminalEndedCommand(status: status == 0 ? 1 : 0, command: "make test"))
            #expect(await wait(.exited) == answer)
        }
    }

    @Test("the opened command's end unheard: another command ending there isn't its result")
    func waitNeverTakesAnothersResult() async throws {
        try await withCommand { rig, handle, model, wait in
            rig.tabs.startGrace = .zero
            rig.window.tabs[1].setPaneContext(MacWorkspacePaneContext(program: "zsh"),
                                              for: try #require(rig.window.tabs[1].focusedPaneID))
            for command in ["true", nil] {
                model.noteEnded(TerminalEndedCommand(status: 0, command: command))
                #expect(await wait(.exited) == AgentTabs.Reply(ok: true, text: "\(handle): exited, status unknown", result: .unknown))
            }
        }
    }

    @Test("open types only once the tab's terminal hears its session")
    func openWaitsToHear() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            var looks = 0
            rig.tabs.hears = { _ in
                looks += 1
                if looks < 4 { #expect(!rig.fake.calls.contains { $0.first == "send-keys" }) }
                return looks >= 4
            }
            #expect(await rig.ask(.open, from: caller) { $0.command = ["true"] }.ok)
            #expect(looks >= 4 && rig.fake.calls.contains { $0.first == "send-keys" })
        }
    }

    @Test("a tab just opened, its shell still in front, hasn't ended; after its time to start, it has, status unknown")
    func waitRightAfterOpen() async throws {
        try await withCommand { rig, handle, model, wait in
            let tab = rig.window.tabs[1]
            let place = MacAgentTabs.Place(window: rig.window, tab: tab, paneID: try #require(tab.focusedPaneID), session: "s")
            tab.setPaneContext(MacWorkspacePaneContext(program: "-zsh"), for: place.paneID)
            #expect(await rig.tabs.phase(of: place) == .starting)
            #expect(await wait(.exited).text?.hasPrefix("Timed out") == true)
            // A bash script goes by its shell's name while it runs.
            rig.tabs.commandRuns = { _ in true }
            rig.tabs.startGrace = .zero
            tab.setPaneContext(MacWorkspacePaneContext(program: "bash"), for: place.paneID)
            #expect(await rig.tabs.phase(of: place) != .exited)
            rig.tabs.commandRuns = { _ in false }
            #expect(await wait(.exited) == AgentTabs.Reply(ok: true, text: "\(handle): exited, status unknown", result: .unknown))
        }
    }

    @Test("after the app started again, only a command that ran through it has a result")
    func waitAfterRestartOnlyTheSameCommand() async throws {
        try await withRig(tabs: 2) { rig in
            for (tab, first, expected) in [(rig.window.tabs[0], TerminalEndedCommand(status: 0), nil),
                                           (rig.window.tabs[1], TerminalEndedCommand(status: 3, wasRunningBefore: true), 3)]
                as [(MacWorkspaceController, TerminalEndedCommand, Int?)] {
                let place = MacAgentTabs.Place(window: rig.window, tab: tab, paneID: try #require(tab.focusedPaneID), session: "s")
                try model(of: tab).noteEnded(first)
                try model(of: tab).noteEnded(TerminalEndedCommand(status: 0))
                #expect(rig.tabs.openedCommandEnd(of: place)?.status == expected, "someone's own command since isn't it")
            }
        }
    }

    @Test("an agent stopped by an error reads as failed, seen or not", arguments: [true, false])
    func waitOnAnAgentsError(inSight: Bool) async throws {
        try await withCommand { rig, handle, model, wait in
            model.programStatus.isInSight = inSight
            model.programStatus.receive(Array("state=working:app=pi".utf8))
            rig.tabs.pause = { _ in model.programStatus.receive(Array("state=error:app=pi:msg=bm8gcXVvdGE=".utf8)) }
            #expect(await wait(.done) == AgentTabs.Reply(ok: true, text: "\(handle): failed: no quota", result: .failed))
        }
    }

    /// Claude Code 2.1.332 as its screen shows it (a capture of one of the owner's tabs, 2026-11-28): "esc to interrupt"
    /// is in the footer now, not the spinner's line.
    private static let claudeWorking = ["✳ Seasoning… (8s · ↓ 1.2k tokens)", String(repeating: "─", count: 40), "❯ ",
                                        String(repeating: "─", count: 40), "  ⏵⏵ accept edits on · esc to interrupt"]
    private static let claudeAtRest = ["✻ Crunched for 8s", String(repeating: "─", count: 40), "❯ ",
                                       String(repeating: "─", count: 40), "  ? for shortcuts"]

    @Test("a wait that timed out, or that another tab answered, leaves the turn since the last message to the next wait")
    func waitKeepsTheTurnUntilAnswered() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let claude = try #require(await rig.ask(.open, from: caller) { $0.agent = "claude" }.text)
            let codex = try #require(await rig.ask(.open, from: caller) { $0.agent = "codex" }.text)
            let claudeStatus = try model(of: rig.window.tabs.first { $0.agentRole.handle == claude }!).programStatus
            let codexStatus = try model(of: rig.window.tabs.first { $0.agentRole.handle == codex }!).programStatus
            claudeStatus.readScreen(Self.claudeAtRest, rules: .claudeCode)
            codexStatus.receive(Array("state=idle:app=codex".utf8))
            #expect(await rig.ask(.send, from: caller) { $0.handles = [claude]; $0.text = "status?" }.ok)
            #expect(await rig.ask(.send, from: caller) { $0.handles = [codex]; $0.text = "status?" }.ok)
            claudeStatus.readScreen(Self.claudeWorking, rules: .claudeCode)
            codexStatus.receive(Array("state=working:app=codex".utf8))
            codexStatus.receive(Array("state=done:app=codex".utf8))
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(20)) }
            func wait(_ handles: [String]) async -> AgentTabs.Reply {
                var request = AgentTabs.Request(verb: .wait)
                request.handles = handles
                request.until = .done
                request.timeout = 0.2
                return await rig.tabs.reply(to: request, from: rig.pid(of: caller))
            }
            #expect(await wait([claude, codex]) == AgentTabs.Reply(ok: true, text: "\(codex): done"), "Codex answers")
            #expect(await wait([claude]).text?.hasPrefix("Timed out") == true, "Claude Code still working")
            claudeStatus.readScreen(Self.claudeAtRest, rules: .claudeCode)
            // Out of sight, a finished turn reads as done.
            #expect(await wait([claude]) == AgentTabs.Reply(ok: true, text: "\(claude): done"),
                    "its turn ended after the message, though two waits came and went meanwhile")
            #expect(await wait([claude]).text?.hasPrefix("Timed out") == true, "answered once")
        }
    }

    /// Claude Code at its prompt while two background agents work (2.1.332's list below its footer).
    private static let claudeHelpersWorking = ["✻ Waiting for 2 background agents to finish", String(repeating: "─", count: 40),
                                               "❯ ", String(repeating: "─", count: 40),
                                               "  ⏵⏵ accept edits on · ← 2 agents · ↓ to manage", "  ⏺ main",
                                               "  ◯ Explore  Reading src/a.swift   1m 2s · ↓ 12.5k tokens",
                                               "  ◯ Explore  Reading src/b.swift   1m 2s · ↓ 9.1k tokens"]

    @Test("background agents: list says how many; send types at its prompt; wait for done waits for them too")
    func backgroundAgents() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let claude = try #require(await rig.ask(.open, from: caller) { $0.agent = "claude" }.text)
            let worker = try #require(rig.window.tabs.first { $0.agentRole.handle == claude })
            let status = try model(of: worker).programStatus
            status.readScreen(Self.claudeAtRest, rules: .claudeCode)
            #expect(await rig.ask(.send, from: caller) { $0.handles = [claude]; $0.text = "review it" }.ok)
            status.readScreen(Self.claudeWorking, rules: .claudeCode)
            status.readScreen(Self.claudeHelpersWorking, rules: .claudeCode)
            #expect(worker.isWorking && worker.helpersWorking == 2, "its mark pulses, with a count")
            let listed = await rig.ask(.list, from: caller)
            #expect(listed.workers?.first?.state == "working, 2 background agents")
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(20)) }
            var request = AgentTabs.Request(verb: .wait)
            request.handles = [claude]
            request.until = .done
            request.timeout = 0.2
            #expect(await rig.tabs.reply(to: request, from: rig.pid(of: caller)).text?.hasPrefix("Timed out") == true,
                    "its own turn is over, its agents' isn't")
            #expect(await rig.ask(.send, from: caller) { $0.handles = [claude]; $0.text = "and the tests" }.ok,
                    "its prompt takes typing while only its agents work")
            status.readScreen(Self.claudeAtRest, rules: .claudeCode)
            #expect(await rig.tabs.reply(to: request, from: rig.pid(of: caller)) == AgentTabs.Reply(ok: true, text: "\(claude): done"))
        }
    }

    @Test("what wait counts as reached")
    func reached() {
        typealias P = MacAgentTabs.Phase
        #expect(MacAgentTabs.reached(.idle, now: .atRest, start: .atRest, sawUnderway: false) == false)
        #expect(MacAgentTabs.reached(.idle, now: .atRest, start: .atRest, sawUnderway: true))
        #expect(MacAgentTabs.reached(.idle, now: .done, start: .underway, sawUnderway: true))
        #expect(MacAgentTabs.reached(.done, now: .done, start: .done, sawUnderway: false) == false)
        #expect(MacAgentTabs.reached(.done, now: .done, start: .underway, sawUnderway: true))
        #expect(MacAgentTabs.reached(.needsInput, now: .needsInput, start: .needsInput, sawUnderway: false))
        #expect(MacAgentTabs.reached(.exited, now: .exited, start: .underway, sawUnderway: true))
        #expect(MacAgentTabs.reached(.any, now: .underway, start: .atRest, sawUnderway: true))
        #expect(MacAgentTabs.reached(.any, now: P.atRest, start: .atRest, sawUnderway: false) == false)
        #expect(MacAgentTabs.reached(.done, now: .atRest, start: .atRest, sawUnderway: true) == false, "at rest, no end")
        #expect(MacAgentTabs.reached(.done, now: .atRest, start: .atRest, sawUnderway: true, ended: true))
        #expect(MacAgentTabs.reached(.idle, now: .atRest, start: .atRest, sawUnderway: false, ended: true))
        #expect(MacAgentTabs.reached(.any, now: .atRest, start: .atRest, sawUnderway: false, ended: true))
        #expect(MacAgentTabs.reached(.done, now: .underway, start: .atRest, sawUnderway: true, ended: true) == false,
                "a turn ended but another runs")
    }

    @Test("close: its tmux session ended and its tab closed")
    func close() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller).text)
            let worker = rig.window.tabs[1]
            #expect(await rig.ask(.close, from: caller) { $0.handles = [handle] }.ok)
            #expect(rig.fake.calls.contains(["kill-session", "-t", "=" + Self.session(worker)]))
            #expect(rig.fake.closed == [worker.workspaceID])
        }
    }

    // MARK: Around it

    @Test("a tab's role is saved with its window; records from before it read as none")
    func saved() throws {
        var request = MacWorkspaceTabRequest(tabLabel: "build")
        request.agentRole = MacAgentTabRole(allowsCoordination: true)
        let descriptor = MacWorkspaceTabDescriptor(request)
        let decoded = try JSONDecoder().decode(MacWorkspaceTabDescriptor.self, from: JSONEncoder().encode(descriptor))
        #expect(decoded.request.agentRole == MacAgentTabRole(allowsCoordination: true))
        let old = #"{"id":"\#(UUID().uuidString)","tabLabel":"build"}"#
        #expect(try JSONDecoder().decode(MacWorkspaceTabDescriptor.self, from: Data(old.utf8)).agentRole == nil)
    }

    /// tmux gives a new session's first pane the PATH of the client that made it, not one in the session's environment
    /// (the VM run, 2026-11-28): the folder goes on the claiming client's PATH; the socket in the session's environment.
    @Test("a new tab's environment: glass first on the claiming client's PATH, the socket in the session's; only while on")
    func environment() {
        let inherited = ["HOME=/Users/ann", "PATH=/usr/bin:/bin"]
        let off = MacLocalTerminalConfiguration.agentTabsEnvironment(inherited, enabled: false)
        #expect(off.environment == inherited && off.session.isEmpty)
        let on = MacLocalTerminalConfiguration.agentTabsEnvironment(inherited, enabled: true)
        let folder = AgentTabs.folder().path
        #expect(on.environment == ["HOME=/Users/ann", "PATH=\(folder)/bin:/usr/bin:/bin"])
        #expect(on.session == ["GLASS_AGENT_SOCKET=\(folder)/control.sock"])
        #expect(MacLocalTerminalConfiguration.agentTabsEnvironment(["HOME=/h"], enabled: true).environment
                == ["HOME=/h", "PATH=\(folder)/bin"], "no PATH to add to: the folder alone")
    }

    @Test("words quoted for the shell only where they need it")
    func quoting() {
        #expect(MacAgentTabs.shellQuoted("codex") == "codex")
        #expect(MacAgentTabs.shellQuoted("--model=gpt-5") == "--model=gpt-5")
        #expect(MacAgentTabs.shellQuoted("two words") == "'two words'")
        #expect(MacAgentTabs.shellQuoted("it's") == "'it'\\''s'")
        #expect(MacAgentTabs.shellQuoted("$(rm -rf ~)") == "'$(rm -rf ~)'")
        #expect(MacAgentTabs.shellQuoted("") == "''")
    }

    @Test("open types the words quoted, a command line as written, or the agent's name; a line of two lines refused")
    func typedCommand() {
        var request = AgentTabs.Request(verb: .open)
        request.command = ["sleep", "300"]
        #expect(MacAgentTabs.typedCommand(request) == .typed("sleep 300"))
        request.command = ["sleep 300"]
        #expect(MacAgentTabs.typedCommand(request) == .typed("'sleep 300'"), "one word stays one word")

        request.command = nil
        request.line = "npm run dev -- --port 3000 && open http://localhost:3000"
        #expect(MacAgentTabs.typedCommand(request) == .typed("npm run dev -- --port 3000 && open http://localhost:3000"),
                "the shell reads the line as the agent wrote it")
        request.line = "echo one\necho two"
        guard case .refused(let reply) = MacAgentTabs.typedCommand(request) else {
            Issue.record("a newline would run the first line before the tab is set up")
            return
        }
        #expect(reply.ok == false)

        request.line = nil
        request.agent = "codex"
        #expect(MacAgentTabs.typedCommand(request) == .typed("codex"))
        request.agent = "codex; rm -rf ~"
        guard case .refused = MacAgentTabs.typedCommand(request) else {
            Issue.record("an agent is a program's name")
            return
        }
        request.agent = nil
        #expect(MacAgentTabs.typedCommand(request) == .typed(nil))
    }

    @Test("the socket: the person's own folder and socket, the connecting process told to the answer, one reply")
    func socket() async throws {
        let folder = URL(fileURLWithPath: "/tmp/gat-\(UUID().uuidString.prefix(8))", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = MacAgentTabsServer(folder: folder) { request, pid in
            AgentTabs.Reply(ok: true, text: "\(request.verb.rawValue) from \(pid)")
        }
        #expect(server.start())
        defer { server.stop() }
        let folderMode = try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int
        let socketMode = try FileManager.default.attributesOfItem(atPath: server.socketPath)[.posixPermissions] as? Int
        #expect(folderMode == 0o700 && socketMode == 0o600)
        let path = server.socketPath
        let exchange = await Task.detached { AgentTabs.exchange(AgentTabs.Request(verb: .list), socket: path) }.value
        #expect(exchange == .reply(AgentTabs.Reply(ok: true, text: "list from \(getpid())")), "the asking process, by the socket")
        server.stop()
        #expect(!FileManager.default.fileExists(atPath: path))
        let closed = await Task.detached { AgentTabs.exchange(AgentTabs.Request(verb: .list), socket: path) }.value
        guard case .failure(let reason) = closed else { Issue.record("answered while stopped"); return }
        #expect(reason.contains("isn't answering"))
        #expect(closed.isUnanswered)
    }

    @Test("whoever asked is killed while it waits: the wait ends with it, a short request doesn't", arguments: ["wait", "list"])
    func askerGone(verb: String) async throws {
        let folder = URL(fileURLWithPath: "/tmp/gat-\(UUID().uuidString.prefix(8))", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let look = MacAgentTabs.shared.askerLook
        MacAgentTabs.shared.askerLook = .milliseconds(20)
        defer { MacAgentTabs.shared.askerLook = look }
        var began = false, cancelled = false, stop = false
        let server = MacAgentTabsServer(folder: folder) { _, _ in
            began = true
            while !Task.isCancelled, !stop { try? await Task.sleep(for: .milliseconds(10)) }
            cancelled = Task.isCancelled
            return .refused("")
        }
        #expect(server.start())
        defer { server.stop() }
        let asker = Process(), input = Pipe()
        asker.executableURL = URL(fileURLWithPath: "/usr/bin/nc")
        asker.arguments = ["-U", server.socketPath]
        asker.standardInput = input
        asker.standardOutput = FileHandle.nullDevice
        try asker.run()
        var request = AgentTabs.Request(verb: try #require(AgentTabs.Verb(rawValue: verb)))
        request.handles = ["ab12"]
        input.fileHandleForWriting.write(try JSONEncoder().encode(request) + Data("\n".utf8))
        for _ in 0..<200 where !began { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(began && !cancelled, "while it is there")
        kill(asker.processIdentifier, SIGKILL)
        asker.waitUntilExit()
        try await Task.sleep(for: .milliseconds(200))
        #expect(cancelled == (verb == "wait"))
        stop = true
    }

    @Test("turned off as a tab opens here: its command isn't typed, and the tab goes")
    func turnedOffAsItOpens() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            var looks = 0
            rig.tabs.hears = { _ in
                looks += 1
                if looks > 2 { rig.tabs.isEnabled = { false } }
                return looks > 2
            }
            let reply = await rig.ask(.open, from: caller) { $0.command = ["./deploy.sh"] }
            #expect(reply == .refused(MacAgentTabs.off))
            #expect(!rig.fake.calls.contains { $0.first == "send-keys" } && rig.fake.calls.contains { $0.first == "kill-session" })
            #expect(rig.fake.closed.count == 1)
        }
    }

    @Test("the app gone mid-request — it quit or restarted — is told from a refusal: a wait can be asked again")
    func dropped() async throws {
        // A stand-in for the app that takes the request and closes without a reply, as a quitting app does.
        let path = "/tmp/gat-\(UUID().uuidString.prefix(8)).sock"
        defer { unlink(path) }
        let listener = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        defer { Darwin.close(listener) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: Array(path.utf8))
            raw[path.utf8.count] = 0
        }
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        #expect(bound == 0 && listen(listener, 1) == 0)
        let quitting = Task.detached {
            let client = Darwin.accept(listener, nil, nil)
            _ = MacAgentTabsServer.readRequest(client)
            Darwin.close(client)
        }
        let answer = await Task.detached { AgentTabs.exchange(AgentTabs.Request(verb: .wait), socket: path) }.value
        await quitting.value
        #expect(answer == .dropped && answer.isUnanswered)
        #expect(!AgentTabs.Exchange.reply(AgentTabs.Reply(ok: false, text: "no")).isUnanswered, "a refusal is an answer")
    }

    @Test("a wait asked again after the app restarted: a tab at rest counts as there, and says it is at rest")
    func resumedWait() async throws {
        try await withRig(tabs: 1) { rig in
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let handle = try #require(await rig.ask(.open, from: caller) { $0.agent = "claude" }.text)
            let status = try model(of: rig.window.tabs[1]).programStatus
            status.readScreen(Self.claudeAtRest, rules: .claudeCode)
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(20)) }
            var request = AgentTabs.Request(verb: .wait)
            request.handles = [handle]
            request.until = .done
            request.timeout = 0.2
            #expect(await rig.tabs.reply(to: request, from: rig.pid(of: caller)).text?.hasPrefix("Timed out") == true,
                    "asked the first time: at rest since before is no finish")
            request.resumed = true
            #expect(await rig.tabs.reply(to: request, from: rig.pid(of: caller)) == AgentTabs.Reply(ok: true, text: "\(handle): idle"))
            status.readScreen(Self.claudeWorking, rules: .claudeCode)
            #expect(await rig.tabs.reply(to: request, from: rig.pid(of: caller)).text?.hasPrefix("Timed out") == true,
                    "still working: still waited for")
        }
    }

    // MARK: From the person's other devices (D124)

    private func device(_ rig: Rig, _ grant: String, from pid: pid_t = 4_242) async -> AgentTabs.Reply {
        var request = AgentTabs.Request(verb: .device)
        request.grant = grant
        return await rig.tabs.reply(to: request, from: pid)
    }

    /// Done, in the app's signed word for exactly that request.
    private func isDone(_ reply: AgentTabs.Reply, _ grant: TerminalCoordinationGrant, _ word: String) -> Bool {
        reply.ok && reply.text == word && grant.isProof(reply.proof, with: Self.deviceKey)
    }

    @Test("a device's signed request allows a tab, and stops it; the tab's switch is what changes; done is signed")
    func deviceAllows() async throws {
        try await withRig(tabs: 2) { rig in
            rig.fake.created = "1799999000"
            let second = rig.window.tabs[1]
            let session = Self.session(second)
            let allowing = grant(session)
            #expect(isDone(await device(rig, allowing.signed(with: Self.deviceKey)!), allowing, MacAgentTabs.allowedWord))
            #expect(second.agentRole.allowsCoordination)
            #expect(!rig.window.tabs[0].agentRole.allowsCoordination, "only the tab showing the session")
            #expect(await rig.ask(.list, from: second).ok, "its agent may now open and drive tabs")
            let stopping = grant(session, allow: false)
            let stopped = await device(rig, stopping.signed(with: Self.deviceKey)!)
            #expect(isDone(stopped, stopping, MacAgentTabs.notAllowedWord))
            #expect(!allowing.isProof(stopped.proof, with: Self.deviceKey), "each word for its own request")
            #expect(!second.agentRole.allowsCoordination)
            #expect(rig.fake.opened.isEmpty, "a tab here showed it: nothing opened")
        }
    }

    @Test("an agent giving itself leave: signed with another key, sent again, or from its own tab, refused; nothing changes")
    func deviceRefusals() async throws {
        try await withRig(tabs: 2) { rig in
            rig.fake.created = "1799999000"
            let first = rig.window.tabs[0]
            let session = Self.session(first)
            // From inside the tab, as an agent there would run it: the process counts for nothing, the signature for all.
            let forged = signed(session, key: SymmetricKey(size: .bits256))
            #expect(await device(rig, forged, from: rig.pid(of: first))
                    == .refused(TerminalCoordinationGrant.Refusal.notSigned.words))
            #expect(await device(rig, "not.signed") == .refused(TerminalCoordinationGrant.Refusal.notSigned.words))
            #expect(await device(rig, "not signed") == .refused(TerminalCoordinationGrant.Refusal.unreadable.words))
            #expect(await device(rig, "") == .refused(TerminalCoordinationGrant.Refusal.unreadable.words))
            #expect(!first.agentRole.allowsCoordination)
            // Seen once, never again.
            let once = signed(session, nonce: "once")
            #expect(await device(rig, once).ok)
            #expect(await device(rig, once) == .refused(TerminalCoordinationGrant.Refusal.usedAlready.words))
            // No key on this Mac: nothing can be checked, so nothing is done.
            rig.tabs.coordinationKey = { nil }
            #expect(await device(rig, signed(session)) == .refused(MacAgentTabs.noDeviceKey))
            rig.tabs.coordinationKey = { Self.deviceKey }
            // Agent tabs off: as for any request.
            rig.tabs.isEnabled = { false }
            #expect(await device(rig, signed(session, allow: false)) == .refused(MacAgentTabs.off))
            #expect(first.agentRole.allowsCoordination, "still as the accepted request left it")
        }
    }

    @Test("a stop seen before, sent again after this app started again, or to another Mac with the key: refused")
    func deviceAnotherRun() async throws {
        try await withRig(tabs: 1) { rig in
            rig.fake.created = "1799999000"
            let first = rig.window.tabs[0]
            let allowing = signed(Self.session(first), nonce: "seen")
            #expect(await device(rig, allowing).ok)
            #expect(await device(rig, signed(Self.session(first), allow: false)).ok, "the person stopped it")
            // The app started again: a new process, the nonces it took forgotten. What an agent saw is spent.
            rig.tabs.appRun = { TerminalCoordinationGrant.run(device: Self.macDevice, pid: 77) }
            rig.tabs.resetNoncesForTesting()
            #expect(await device(rig, allowing) == .refused(TerminalCoordinationGrant.Refusal.anotherRun.words))
            // Another Mac, the same key.
            rig.tabs.appRun = { TerminalCoordinationGrant.run(device: "another-mac", pid: Self.macPID) }
            #expect(await device(rig, signed(Self.session(first))) == .refused(TerminalCoordinationGrant.Refusal.anotherRun.words))
            // This app before it said where it runs: nothing can be meant for it.
            rig.tabs.appRun = { nil }
            #expect(await device(rig, signed(Self.session(first))) == .refused(TerminalCoordinationGrant.Refusal.anotherRun.words))
            #expect(!first.agentRole.allowsCoordination)
        }
    }

    @Test("a session that ended, or one made since under its name, or a worker's: refused")
    func deviceSessionRefusals() async throws {
        try await withRig(tabs: 2) { rig in
            let first = rig.window.tabs[0]
            rig.fake.created = nil
            #expect(await device(rig, signed(Self.session(first))) == .refused(MacAgentTabs.sessionGone))
            rig.fake.created = "1799999999"
            #expect(await device(rig, signed(Self.session(first))) == .refused(MacAgentTabs.sessionGone),
                    "made at another moment: another terminal")
            #expect(!first.agentRole.allowsCoordination)
            // One no tab here shows, made again since: never opened here, as if it were the one the device meant.
            #expect(await device(rig, signed("glass-50")) == .refused(MacAgentTabs.sessionGone))
            #expect(rig.fake.opened.isEmpty)
            rig.fake.created = "1799999000"
            let second = rig.window.tabs[1]
            rig.window.setAgentRole(MacAgentTabRole(driver: first.workspaceID, handle: "wabc"), of: second.workspaceID)
            #expect(await device(rig, signed(Self.session(second))) == .refused(MacAgentTabs.workerFromDevice))
            #expect(!second.agentRole.allowsCoordination)
        }
    }

    @Test("a session no tab here shows: opened into the window here that is its window, else a new one, then allowed")
    func deviceOpens() async throws {
        try await withRig(tabs: 1) { rig in
            rig.fake.created = "1799999000"
            #expect(await device(rig, signed("glass-40")).ok)
            #expect(rig.fake.opened.count == 1)
            #expect(rig.fake.opened.first?.targets == [TerminalTmuxTarget(serverID: nil, name: "glass-40", created: 1_799_999_000)])
            #expect(rig.fake.opened.first?.window == nil, "kept in no window here: a new one")
            let opened = try #require(rig.window.tabs.first { rig.fake.openedSessions[$0.workspaceID] == "glass-40" })
            #expect(opened.agentRole.allowsCoordination)

            rig.fake.keptWindow = rig.window.windowID.uuidString.lowercased() + ":3"
            #expect(await device(rig, signed("glass-41")).ok)
            #expect(rig.fake.opened.last?.window == rig.window.windowID, "kept in this window: opened in it")

            // Stopping one no tab shows opens nothing.
            let stopping = grant("glass-42", allow: false)
            #expect(isDone(await device(rig, stopping.signed(with: Self.deviceKey)!), stopping, MacAgentTabs.notAllowedWord))
            #expect(rig.fake.opened.count == 2)
        }
    }

    @Test("a tab that didn't come: refused, saying what to do")
    func deviceNotOpened() async throws {
        try await withRig(tabs: 1) { rig in
            rig.fake.created = "1799999000"
            rig.tabs.openSessions = { _, _ in }
            #expect(await device(rig, signed("glass-40")) == .refused(MacAgentTabs.didNotOpen))
        }
    }

    @Test("while the tab opens, the session made again, a second tab on it, or agent tabs turned off: refused, nothing allowed")
    func deviceChangedWhileOpening() async throws {
        try await withRig(tabs: 1) { rig in
            rig.fake.created = "1799999000"
            let open = rig.tabs.openSessions
            rig.tabs.openSessions = { targets, into in
                open(targets, into)
                rig.fake.created = "1799999999"
            }
            #expect(await device(rig, signed("glass-40")) == .refused(MacAgentTabs.sessionGone))

            rig.fake.created = "1799999000"
            rig.tabs.openSessions = { targets, into in
                open(targets, into)
                open(targets, into)
            }
            #expect(await device(rig, signed("glass-41")) == .refused(MacAgentTabs.sessionInTabs(2)))

            rig.tabs.openSessions = { targets, into in
                open(targets, into)
                rig.tabs.isEnabled = { false }
            }
            #expect(await device(rig, signed("glass-42")) == .refused(MacAgentTabs.off))
            #expect(rig.window.tabs.allSatisfy { !$0.agentRole.allowsCoordination })
        }
    }

    @Test("a tab that came after the device stopped waiting: left as it was, never allowed behind the device's back")
    func deviceTooLate() async throws {
        try await withRig(tabs: 1) { rig in
            rig.fake.created = "1799999000"
            let start = ContinuousClock.now
            var elapsed: Duration = .zero
            rig.tabs.now = { start + elapsed }
            let open = rig.tabs.openSessions
            rig.tabs.openSessions = { targets, into in
                open(targets, into)
                elapsed = MacAgentTabs.deviceDeadline + .seconds(1)
            }
            #expect(await device(rig, signed("glass-40")) == .refused(MacAgentTabs.tooLate))
            #expect(rig.window.tabs.allSatisfy { !$0.agentRole.allowsCoordination })
            // Within the time: done.
            rig.tabs.openSessions = { targets, into in
                open(targets, into)
                elapsed = MacAgentTabs.deviceDeadline
            }
            elapsed = .zero
            #expect(await device(rig, signed("glass-41")).ok)
        }
    }

    @Test("a stop that arrives while an allow waits for its tab is done after it: the tab ends stopped")
    func deviceStopWhileOpening() async throws {
        try await withRig(tabs: 1) { rig in
            rig.fake.created = "1799999000"
            rig.tabs.openWait = .seconds(5)
            rig.tabs.pause = { _ in await Task.yield() }
            // The tab comes when the test says, as Active's takes a moment.
            var pending: [TerminalTmuxTarget] = []
            rig.tabs.openSessions = { targets, into in
                rig.fake.opened.append((targets, into))
                pending += targets
            }
            let allowing = Task { await device(rig, signed("glass-40")) }
            while pending.isEmpty { await Task.yield() }
            let stopping = Task { await device(rig, signed("glass-40", allow: false)) }
            for _ in 0..<50 { await Task.yield() }
            for target in pending {
                if let tab = rig.window.addTab() { rig.fake.openedSessions[tab.workspaceID] = target.name }
            }
            #expect(await allowing.value.ok)
            #expect(await stopping.value.ok)
            let tab = try #require(rig.window.tabs.first { rig.fake.openedSessions[$0.workspaceID] == "glass-40" })
            #expect(!tab.agentRole.allowsCoordination, "the person's last word")
            #expect(rig.fake.opened.count == 1)
        }
    }
}

@Suite("glass: the command line")
struct AgentTabsCommandTests {
    private func parse(_ words: String, stdin: String? = nil) throws -> AgentTabs.Request {
        try AgentTabs.parse(words.split(separator: " ").map(String.init), stdin: { stdin })
    }

    @Test("each verb and its options")
    func verbs() throws {
        var open = try parse("open --agent codex --cwd /src --name build")
        #expect(open.verb == .open && open.agent == "codex" && open.directory == "/src" && open.name == "build")
        open = try AgentTabs.parse(["open", "--", "npx", "tool", "--fast"])
        #expect(open.command == ["npx", "tool", "--fast"], "after --, the command's own options are its")
        let send = try parse("send w2kx run the tests now")
        #expect(send.handles == ["w2kx"] && send.text == "run the tests now" && send.submit)
        #expect(try parse("send w2kx --no-submit draft").submit == false)
        #expect(try parse("send w2kx -", stdin: "from\nstdin").text == "from\nstdin")
        #expect(try parse("read w2kx --lines 30").lines == 30)
        let wait = try parse("wait w2kx w9ab --until needs-input --timeout 90")
        #expect(wait.handles == ["w2kx", "w9ab"] && wait.until == .needsInput && wait.timeout == 90)
        #expect(try parse("list").verb == .list)
        #expect(try parse("servers").verb == .servers && open.server == nil)
        open = try AgentTabs.parse(["open", "--on", "alpha", "--cwd", "~/site", "--", "make"])
        #expect(open.server == "alpha" && open.directory == "~/site" && open.command == ["make"])
        #expect(try parse("close w2kx").handles == ["w2kx"])
    }

    @Test("misuse says what's wrong")
    func misuse() {
        for words in ["", "launch", "send w2kx", "send", "read", "read a b", "wait", "wait w1 --until soon",
                      "wait w1 --timeout x", "open --bogus", "open --on", "list extra", "servers extra", "read w1 --lines"] {
            #expect(throws: AgentTabs.ParseError.self, "\(words)") {
                try AgentTabs.parse(words.split(separator: " ").map(String.init), stdin: { nil })
            }
        }
    }

    @Test("a new tab's folder: where glass runs, unless --cwd says; a relative --cwd from where glass runs")
    func directory() {
        #expect(AgentTabs.directory(nil, from: "/src/app") == "/src/app")
        #expect(AgentTabs.directory("/var/data", from: "/src/app") == "/var/data")
        #expect(AgentTabs.directory("tests", from: "/src/app") == "/src/app/tests")
        #expect(AgentTabs.directory("../lib", from: "/src/app") == "/src/lib")
        #expect(AgentTabs.directory("~/notes", from: "/src/app") == NSHomeDirectory() + "/notes")
    }

    @Test("a list prints a row a tab, - where no mode is read or it is on this Mac; none says so")
    func output() {
        let workers = [AgentTabs.Worker(handle: "w2kx", name: "tests", agent: "Codex", state: "working")]
        #expect(AgentTabs.output(of: AgentTabs.Reply(ok: true, workers: workers), verb: .list) == "w2kx\ttests\tCodex\tworking\t-\t-")
        #expect(AgentTabs.output(of: AgentTabs.Reply(ok: true, workers: [
            AgentTabs.Worker(handle: "w9ab", name: "build", agent: nil, state: "exited", server: "alpha")
        ]), verb: .list) == "w9ab\tbuild\t-\texited\t-\talpha", "and the server it is on")
        #expect(AgentTabs.output(of: AgentTabs.Reply(ok: true, servers: ["alpha", "beta"]), verb: .servers) == "alpha\nbeta")
        #expect(AgentTabs.output(of: AgentTabs.Reply(ok: true, servers: []), verb: .servers) == AgentTabs.noServers)
        #expect(AgentTabs.output(of: AgentTabs.Reply(ok: true, workers: []), verb: .list) == "No tabs opened from this one.")
    }

    @Test("glass ends with 0 only where nothing failed or is unknown; a refusal stays 1")
    func exitStatus() {
        #expect(AgentTabs.exitStatus(of: AgentTabs.Reply(ok: true)) == 0)
        #expect(AgentTabs.exitStatus(of: AgentTabs.Reply(ok: true, result: .passed)) == 0)
        #expect(AgentTabs.exitStatus(of: AgentTabs.Reply(ok: true, result: .failed)) == 3)
        #expect(AgentTabs.exitStatus(of: AgentTabs.Reply(ok: true, result: .unknown)) == 4)
        #expect(AgentTabs.exitStatus(of: .refused("no")) == 1)
    }

    @Test("glass device: one signed request, passed as given; its output always a line the device reads")
    func deviceCommand() throws {
        let request = try AgentTabs.parse(["device", "abc.def"])
        #expect(request.verb == .device && request.grant == "abc.def")
        #expect(throws: AgentTabs.ParseError.self) { try AgentTabs.parse(["device"]) }
        #expect(throws: AgentTabs.ParseError.self) { try AgentTabs.parse(["device", "a", "b"]) }
        #expect(AgentTabs.deviceOutput(of: .failure("x")) == AgentTabs.unansweredMarker)
        #expect(AgentTabs.deviceOutput(of: .dropped) == AgentTabs.unansweredMarker)
        #expect(AgentTabs.deviceOutput(of: .reply(AgentTabs.Reply(ok: true, text: "allowed")))
                == #"{"ok":true,"text":"allowed"}"#)
        // The device's side reads the same marker and finds the command where the Mac puts it.
        #expect(AgentTabs.unansweredMarker == TerminalCoordinationAsk.unansweredMarker)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        #expect(MacAgentTabsServer.commandPath == home + "/" + TerminalCoordinationAsk.commandPath)
        // The app's signed word passes through glass whole, and the device believes it.
        let key = SymmetricKey(size: .bits256)
        let grant = TerminalCoordinationGrant(session: "glass-1", created: 1_799_999_000, allow: false, app: "this-mac/1",
                                              device: "iPhone")
        let printed = AgentTabs.deviceOutput(of: .reply(AgentTabs.Reply(ok: true, text: "not allowed",
                                                                        proof: grant.proof(with: key))))
        #expect(TerminalCoordinationAsk.answer(printed, machine: "alpha", to: grant, key: key) == nil, "\(printed)")
    }
}
#endif
