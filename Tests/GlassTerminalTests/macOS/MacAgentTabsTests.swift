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

    private static func session(_ tab: MacWorkspaceController) -> String {
        "s-" + tab.workspaceID.uuidString.prefix(8).lowercased()
    }

    private func withRig(tabs count: Int, _ body: (Rig) async throws -> Void) async throws {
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
        agentTabs.placesOverride = {
            window.tabs.compactMap { tab in
                tab.focusedPaneID.map { MacAgentTabs.Place(window: window, tab: tab, paneID: $0, session: Self.session(tab)) }
            }
        }
        agentTabs.tmux = { arguments in
            fake.calls.append(arguments)
            switch arguments.first {
            case "list-panes":
                // Each tab's pane runs as process 1000 + its index, as tmux's pane_pid.
                return window.tabs.enumerated().map { index, tab in "\(Self.session(tab))\t\(1_000 + index)\t%\(index)" }
                    .joined(separator: "\n")
            case "display": return arguments.last == "#{session_attached}" ? fake.attached : fake.display
            case "capture-pane": return fake.capture
            case "show-environment": return fake.environment
            default: return ""
            }
        }
        // A command in tab i runs as 9000 + i, a child of that tab's pane process.
        agentTabs.lineage = { pid in pid >= 9_000 ? [pid, pid - 8_000] : [pid] }
        agentTabs.pause = { _ in }
        agentTabs.restWait = .zero
        agentTabs.closeTab = { _, id in fake.closed.append(id) }
        try await body(Rig(tabs: agentTabs, window: window, fake: fake))
    }

    private func allow(_ tab: MacWorkspaceController, in window: MacWorkspaceWindowController) {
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
            #expect(await rig.tabs.reply(to: request, from: 4_242).ok, "its own processes don't lead to the tab; its pane does")
            request.tmuxPane = "%7"
            #expect(await rig.tabs.reply(to: request, from: 4_242) == .refused(MacAgentTabs.notATab))
        }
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
        #expect(try parse("close w2kx").handles == ["w2kx"])
    }

    @Test("misuse says what's wrong")
    func misuse() {
        for words in ["", "launch", "send w2kx", "send", "read", "read a b", "wait", "wait w1 --until soon",
                      "wait w1 --timeout x", "open --bogus", "list extra", "read w1 --lines"] {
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

    @Test("a list prints a row a tab; none says so")
    func output() {
        let workers = [AgentTabs.Worker(handle: "w2kx", name: "tests", agent: "Codex", state: "working")]
        #expect(AgentTabs.output(of: AgentTabs.Reply(ok: true, workers: workers), verb: .list) == "w2kx\ttests\tCodex\tworking")
        #expect(AgentTabs.output(of: AgentTabs.Reply(ok: true, workers: []), verb: .list) == "No tabs opened from this one.")
    }
}
#endif
