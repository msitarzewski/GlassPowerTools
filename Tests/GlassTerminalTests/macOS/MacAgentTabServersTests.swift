//
//  MacAgentTabServersTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  Agent tabs on servers (D129). What must hold: a server is off until the person allows it, and off again at once when
//  they change their mind; only this Mac's tabs ask; what is typed never travels as a command's words; a connection that
//  dropped is not a command that ended; and a tab that didn't come up whole leaves nothing behind, here or there. The
//  server is a stand-in; the last test drives a real one, when one is given.
//

#if os(macOS)
import AppKit
import Foundation
import SwiftTerm
import Testing
import GlassSSHTransport
import GlassTerminalHost
@testable import GlassTerminal
@testable import GlassTerminalEmulator

extension MacAgentTabsTests {
    /// The stand-in server, reached by the tabs opened on it.
    @MainActor final class Server {
        let configuration: ServerConfiguration
        /// How a tab's connection there turns out.
        enum Arrival { case ready, noTmux, failed(String), never, unknownHost }
        var arrival = Arrival.ready
        var terminals: [TerminalSession] = []
        /// What its tmux was asked, and what each tab was typed.
        var asked: [[String]] = []
        var typed: [String] = []
        var display = "1 0 codex"
        var capture = "over there\n\n"
        var folders: Set<String> = ["~/site"]
        var shellInFront: Bool? = nil
        var answers = true
        var ended = false
        /// The connection drops as the nth thing is typed.
        var dropsAtTyping: Int?

        init(_ name: String, host: String) {
            configuration = ServerConfiguration(name: name, host: host, username: "ann")
        }

        func answer(_ arguments: [String]) -> MacAgentTabServers.Answer {
            asked.append(arguments)
            guard answers else { return .unreachable }
            guard !ended else { return .failed }
            switch arguments.first {
            case "display": return .output(arguments.last == "#{session_attached}" ? "1" : display)
            case "capture-pane": return .output(capture)
            default: return .output("")
            }
        }
    }

    /// The rig with servers `alpha` (allowed) and `beta` (not): a tab opened on one connects at the engine's next look.
    func withServers(_ body: (Rig, Server, Server) async throws -> Void) async throws {
        try await withRig(tabs: 2) { rig in
            let alpha = Server("alpha", host: "alpha.example.com"), beta = Server("beta", host: "192.0.2.7")
            let servers = [alpha, beta]
            rig.tabs.servers = { [beta.configuration, alpha.configuration] }
            rig.tabs.allowedServers = { [alpha.configuration.id] }
            rig.tabs.serverHears = { $0.state == .connected && $0.tmuxSessionName != nil }
            @MainActor func server(of terminal: TerminalSession) -> Server { servers.first { $0.configuration.id == terminal.server.id }! }
            rig.tabs.connectWait = .milliseconds(500)
            rig.tabs.serverTmux = { server(of: $0).answer($1) }
            rig.tabs.serverShellInFront = { terminal, _ in server(of: terminal).shellInFront }
            rig.tabs.serverHasFolder = { server(of: $1).folders.contains($0) }
            rig.tabs.typeOnServer = { terminal, data in
                let server = server(of: terminal)
                server.typed.append(String(decoding: data, as: UTF8.self))
                if server.typed.count == server.dropsAtTyping { terminal.state = .reconnecting; return false }
                return true
            }
            rig.tabs.pause = { _ in
                for tab in rig.window.tabs {
                    guard let pane = tab.state.root?.panes.first, pane.intent.kind == .ssh, tab.session(for: pane.id) == nil,
                          let server = servers.first(where: { $0.configuration.id == pane.intent.serverID }) else { continue }
                    if case .never = server.arrival { continue }
                    let terminal = TerminalSession(server: server.configuration, terminalWriteSink: { _ in })
                    server.terminals.append(terminal)
                    tab.adoptForTesting(terminal, paneID: pane.id)
                    switch server.arrival {
                    case .never: break
                    case .ready:
                        terminal.tmuxCommandRunner = { TerminalTmuxTests.offered(in: $0)?.first.map { "created \($0)\n" } ?? "" }
                        terminal.state = .connected
                        await terminal.waitForTmuxAttach()
                        // The same name on every machine: a session's name says nothing of which machine it is on.
                        if terminal.tmuxSessionName != nil { terminal.tmuxSessionName = Self.session(rig.window.tabs[0]) }
                    case .noTmux:
                        terminal.tmuxCommandRunner = { _ in "__glass_no_tmux__\n" }
                        terminal.state = .connected
                        await terminal.waitForTmuxAttach()
                    case .failed(let words): terminal.state = .error(words)
                    case .unknownHost:
                        terminal.state = .connecting
                        terminal.pendingHostKeyChallenge = HostKeyTrustChallenge(
                            host: server.configuration.host, port: 22, algorithm: "ssh-ed25519",
                            fingerprintSHA256: "SHA256:example", keyDataBase64: "ZXhhbXBsZQ==", reason: .unknown)
                    }
                }
            }
            allow(rig.window.tabs[0], in: rig.window)
            try await body(rig, alpha, beta)
        }
    }

    private func opened(_ rig: Rig, _ change: @escaping (inout AgentTabs.Request) -> Void = { $0.agent = "codex" }) async throws -> String {
        let reply = await rig.ask(.open, from: rig.window.tabs[0]) { $0.server = "alpha"; change(&$0) }
        try #require(reply.ok, "\(reply)")
        return try #require(reply.text)
    }

    // MARK: Which servers

    @Test("no server until the person allows it; the choice is kept, one server at a time")
    func allowedServersKept() throws {
        let suite = "MacAgentTabServersTests.\(UUID())"
        let defaults = try #require(UserDefaults.forTest(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let one = UUID(), two = UUID()
        #expect(MacAgentTabServers.allowed(in: defaults).isEmpty)
        MacAgentTabServers.set(one, allowed: true, in: defaults)
        MacAgentTabServers.set(two, allowed: true, in: defaults)
        #expect(MacAgentTabServers.allowed(in: defaults) == [one, two])
        MacAgentTabServers.set(one, allowed: false, in: defaults)
        #expect(MacAgentTabServers.allowed(in: defaults) == [two])
    }

    @Test("servers: the allowed ones only; a server not allowed is refused as one that isn't there, never named")
    func onlyAllowedServers() async throws {
        try await withServers { rig, alpha, beta in
            let caller = rig.window.tabs[0]
            #expect(await rig.ask(.servers, from: caller) == AgentTabs.Reply(ok: true, servers: ["alpha"]))
            #expect(await rig.ask(.servers, from: rig.window.tabs[1]) == .refused(MacAgentTabs.notAllowed), "from an allowed tab only")
            let refused = await rig.ask(.open, from: caller) { $0.server = "192.0.2.7" }
            let missing = await rig.ask(.open, from: caller) { $0.server = "gamma" }
            for (reply, name) in [(refused, "192.0.2.7"), (missing, "gamma")] {
                #expect(!reply.ok && reply.text?.contains("No server \"\(name)\" that agents may use") == true)
                #expect(reply.text?.contains("alpha") == true && reply.text?.contains("Settings") == true)
                #expect(reply.text?.contains("beta") == false, "what the person has saved isn't the agent's to know")
            }
            rig.tabs.allowedServers = { [] }
            #expect(await rig.ask(.servers, from: caller) == AgentTabs.Reply(ok: true, servers: []))
            #expect(await rig.ask(.open, from: caller) { $0.server = "alpha" }.ok == false)
            #expect(rig.window.tabs.count == 2 && alpha.terminals.isEmpty && beta.terminals.isEmpty, "nothing was opened")
        }
    }

    @Test("a server by its name in any case, else its address; one name on two servers is refused, for the address to say")
    func serverNamed() async throws {
        try await withServers { rig, alpha, beta in
            let caller = rig.window.tabs[0]
            #expect(await rig.ask(.open, from: caller) { $0.server = "ALPHA" }.ok)
            #expect(await rig.ask(.open, from: caller) { $0.server = "alpha.example.com" }.ok)
            #expect(alpha.terminals.count == 2)
            let twin = ServerConfiguration(name: "alpha", host: "192.0.2.8", username: "ann")
            rig.tabs.servers = { [alpha.configuration, twin] }
            rig.tabs.allowedServers = { [alpha.configuration.id, twin.id] }
            let reply = await rig.ask(.open, from: caller) { $0.server = "alpha" }
            #expect(!reply.ok && reply.text?.contains("alpha.example.com, 192.0.2.8") == true, "\(reply)")
            // Only one of the two allowed: no doubt which.
            rig.tabs.allowedServers = { [alpha.configuration.id] }
            #expect(await rig.ask(.open, from: caller) { $0.server = "alpha" }.ok)
        }
    }

    // MARK: Opening

    @Test("open on a server: an SSH tab after the caller, kept in tmux, its command typed there, nothing asked of this Mac's tmux")
    func openOnServer() async throws {
        try await withServers { rig, alpha, _ in
            let caller = rig.window.tabs[0]
            let chosen = rig.window.selectedTabID
            let handle = try await opened(rig) { $0.command = ["make", "it's"]; $0.name = "build"; $0.directory = "site" }
            let worker = rig.window.tabs[1]
            #expect(worker.agentRole == MacAgentTabRole(driver: caller.workspaceID, handle: handle))
            #expect(worker.tabLabel == "build" && rig.window.selectedTabID == chosen)
            let intent = try #require(worker.state.root?.panes.first?.intent)
            #expect(intent.kind == .ssh && intent.serverID == alpha.configuration.id)
            #expect(intent.sshDirectory == "~/site", "from the account's home, as SSH starts there")
            #expect(alpha.terminals.first?.needsTmux == true && alpha.terminals.first?.usesTmux == true,
                    "though the server's own setting is off")
            #expect(alpha.typed == ["make 'it'\\''s'\r"])
            #expect(!alpha.asked.contains { $0.contains { $0.contains("make") } }, "typed, never a command's words")
            #expect(!rig.fake.calls.contains { ["send-keys", "set-buffer", "set-option"].contains($0.first) })
            let list = await rig.ask(.list, from: caller).workers
            #expect(list?.map(\.server) == ["alpha"] && list?.map(\.handle) == [handle])
        }
    }

    @Test("open types only once the tab hears its session there")
    func openOnServerWaitsToHear() async throws {
        try await withServers { rig, alpha, _ in
            var looks = 0
            rig.tabs.serverHears = { _ in
                looks += 1
                #expect(alpha.typed.isEmpty)
                return looks >= 4
            }
            _ = try await opened(rig)
            #expect(looks == 4 && alpha.typed == ["codex\r"])
        }
    }

    @Test("a tab that didn't come up whole is closed again, its session there ended, and why is said",
          arguments: ["no tmux", "failed", "never", "no folder"])
    func openFails(how: String) async throws {
        try await withServers { rig, alpha, _ in
            let words: String
            var directory: String?
            switch how {
            case "no tmux": alpha.arrival = .noTmux; words = "tmux isn't installed on alpha"
            case "failed": alpha.arrival = .failed("The password wasn't accepted."); words = "Couldn't connect to alpha: The password wasn't accepted."
            case "never": alpha.arrival = .never; rig.tabs.connectWait = .zero; words = "alpha didn't get a terminal ready in time"
            default: directory = "/no/such"; words = "There's no folder /no/such on alpha"
            }
            let reply = await rig.ask(.open, from: rig.window.tabs[0]) { $0.server = "alpha"; $0.agent = "codex"; $0.directory = directory }
            #expect(!reply.ok && reply.text?.contains(words) == true, "\(reply)")
            #expect(rig.fake.closed == [rig.window.tabs[1].workspaceID], "the tab is closed")
            #expect(alpha.typed.isEmpty, "and nothing was started")
            #expect(alpha.asked.contains { $0.first == "kill-session" } == (how == "no folder"), "the session it had there ended")
        }
    }

    @Test("a server whose identity isn't known yet is the person's to check: the tab stays for them, nothing typed")
    func openUnknownHost() async throws {
        try await withServers { rig, alpha, _ in
            alpha.arrival = .unknownHost
            let caller = rig.window.tabs[0]
            let reply = await rig.ask(.open, from: caller) { $0.server = "alpha"; $0.agent = "codex" }
            #expect(!reply.ok && reply.text?.contains("identity has to be checked") == true, "\(reply)")
            #expect(rig.fake.closed.isEmpty && alpha.typed.isEmpty)
            let handle = try #require(rig.window.tabs[1].agentRole.handle)
            #expect(reply.text?.contains(handle) == true)
            #expect(await rig.ask(.close, from: caller) { $0.handles = [handle] }.ok, "no session there yet: it can go")
            #expect(rig.fake.closed == [rig.window.tabs[1].workspaceID])
        }
    }

    @Test("at most 8 tabs from one tab, wherever they are")
    func serversCountToo() async throws {
        try await withServers { rig, _, _ in
            let caller = rig.window.tabs[0]
            for _ in 0..<4 { _ = try await opened(rig) }
            for _ in 0..<4 { #expect(await rig.ask(.open, from: caller) { $0.agent = "codex" }.ok) }
            let reply = await rig.ask(.open, from: caller) { $0.server = "alpha" }
            #expect(!reply.ok && reply.text?.contains("8") == true, "\(reply)")
        }
    }

    // MARK: Who asks

    @Test("a session on a server never answers for this Mac's of the same name, nor can its tab ask")
    func namesAreOneMachines() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig)
            let caller = rig.window.tabs[0], worker = rig.window.tabs[1]
            #expect(alpha.terminals[0].tmuxSessionName == Self.session(caller), "the same name, two machines")
            #expect(await rig.ask(.list, from: caller).workers?.map(\.handle) == [handle], "one tab with that session, not two")
            #expect(!rig.tabs.places().contains { $0.tab === worker })
            rig.tabs.placesOverride = nil
            #expect(!rig.tabs.places().contains { $0.tab === worker }, "nor as the app itself finds them")
        }
    }

    // MARK: Driving

    @Test("send: the paste with its sender line, then Enter, through the tab's own terminal, never a command's words")
    func sendOnServer() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig)
            alpha.typed = []; alpha.asked = []; rig.fake.calls = []
            let reply = await rig.ask(.send, from: rig.window.tabs[0]) {
                $0.handles = [handle]; $0.text = "Run the \u{1B}[201~tests.\nReport back."
            }
            #expect(reply.ok, "\(reply)")
            #expect(alpha.typed.count == 2 && alpha.typed.last == "\r")
            let paste = try #require(alpha.typed.first)
            #expect(paste.hasPrefix("\u{1B}[200~From ") && paste.hasSuffix("\u{1B}[201~"))
            #expect(paste.components(separatedBy: "\u{1B}").count == 3, "the text can't end the paste and go on as keys")
            #expect(paste.contains("Report back."))
            #expect(!alpha.asked.contains { $0.contains { $0.contains("Report back") } })
            #expect(!rig.fake.calls.contains { ["set-buffer", "paste-buffer", "send-keys"].contains($0.first) })
            #expect(!rig.window.tabs[1].agentRole.takenOver, "glass typing isn't the person taking the tab over")
        }
    }

    @Test("send: into no shell, no dialog, no dropped connection, no person's tab; a drop midway says it may have arrived")
    func sendOnServerGuards() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig)
            let caller = rig.window.tabs[0]
            let terminal = alpha.terminals[0]
            alpha.typed = []
            @MainActor func send() async -> String {
                let reply = await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "go" }
                return reply.ok ? "sent" : reply.text ?? ""
            }
            alpha.display = "1 0 bash"
            #expect(await send() != "sent" && alpha.typed.isEmpty, "a shell would run it")
            alpha.display = "1 0 codex"
            terminal.terminalHostModel.programStatus.receive(Array("state=blocked:app=codex:kind=permission".utf8))
            #expect(await send().contains("waiting for a person") && alpha.typed.isEmpty)
            terminal.terminalHostModel.programStatus.receive(Array("state=idle:app=codex".utf8))
            terminal.state = .reconnecting
            #expect(await send().contains("without its connection to alpha") && alpha.typed.isEmpty)
            terminal.state = .connected
            alpha.answers = false
            #expect(await send().contains("without its connection to alpha") && alpha.typed.isEmpty)
            alpha.answers = true
            alpha.dropsAtTyping = 1
            #expect(await send().contains("may or may not have arrived") && alpha.typed.count == 1, "no Enter after it")
            terminal.state = .connected
            alpha.dropsAtTyping = nil
            terminal.terminalHostModel.onUserInput?()
            #expect(rig.window.tabs[1].agentRole.takenOver, "a person typed in it")
            #expect(await send().contains("took over"))
        }
    }

    /// `#{bracket_paste_flag}` came with tmux 3.7; Ubuntu's 3.4 leaves it empty (2026-12-29), and every send was refused.
    @Test("send where tmux is too old to say a paste is taken: to an agent past its start, not to a program that never asked")
    func sendThroughAnOlderTmux() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig)
            let caller = rig.window.tabs[0], tab = rig.window.tabs[1]
            let pane = try #require(tab.focusedPaneID)
            alpha.typed = []
            alpha.display = " 0 codex"
            @MainActor func send() async -> AgentTabs.Reply { await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "go" } }
            tab.setPaneContext(MacWorkspacePaneContext(program: "codex"), for: pane)
            #expect(await send().text?.contains("not taking input yet") == true && alpha.typed.isEmpty, "still starting")
            rig.tabs.startGrace = .zero
            #expect(await send().ok && alpha.typed.count == 2)
            alpha.typed = []
            tab.setPaneContext(MacWorkspacePaneContext(program: "python3"), for: pane)
            alpha.display = " 0 python3"
            #expect(await send().text?.contains("not taking input yet") == true && alpha.typed.isEmpty, "a program that never asked")
            alpha.display = "0 0 codex"
            tab.setPaneContext(MacWorkspacePaneContext(program: "codex"), for: pane)
            #expect(await send().text?.contains("not taking input yet") == true && alpha.typed.isEmpty, "a newer tmux's no is a no")
            alpha.display = " 1 codex"
            #expect(await send().text?.contains("scrolled back") == true && alpha.typed.isEmpty)
        }
    }

    @Test("read, close: the server's screen and session; a server that can't be asked is said, and its tab kept")
    func readAndCloseOnServer() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig)
            let caller = rig.window.tabs[0]
            @MainActor func ask(_ verb: AgentTabs.Verb) async -> AgentTabs.Reply { await rig.ask(verb, from: caller) { $0.handles = [handle] } }
            #expect(await ask(.read) == AgentTabs.Reply(ok: true, text: "over there"))
            alpha.answers = false
            for verb in [AgentTabs.Verb.read, .close] {
                let reply = await ask(verb)
                #expect(!reply.ok && reply.text?.contains("can't be reached") == true
                        && reply.text?.contains("may still be running") == true, "\(reply)")
            }
            #expect(rig.fake.closed.isEmpty, "its session would run on with no tab")
            alpha.answers = true
            #expect(await ask(.close).ok)
            #expect(alpha.asked.last?.first == "kill-session" && rig.fake.closed == [rig.window.tabs[1].workspaceID])
            #expect(!rig.fake.calls.contains { $0.first == "kill-session" }, "this Mac's session of that name is untouched")
        }
    }

    @Test("a server turned off again: its tabs are listed, and nothing more is done in them")
    func turnedOff() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig)
            let caller = rig.window.tabs[0]
            rig.tabs.allowedServers = { [] }
            alpha.asked = []; alpha.typed = []
            for verb in [AgentTabs.Verb.send, .read, .wait, .close] {
                let reply = await rig.ask(verb, from: caller) { $0.handles = [handle]; $0.text = "go"; $0.timeout = 1 }
                #expect(!reply.ok && reply.text?.contains("may no longer use alpha") == true, "\(verb): \(reply)")
            }
            #expect(alpha.asked.isEmpty && alpha.typed.isEmpty && rig.fake.closed.isEmpty)
            #expect(await rig.ask(.list, from: caller).workers?.count == 1)
        }
    }

    // MARK: Waiting

    @Test("wait: a command there is over when its shell is in front again, whatever tmux calls it; how it ended isn't known")
    func waitOnServer() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig) { $0.command = ["./deploy.sh"] }
            let caller = rig.window.tabs[0], tab = rig.window.tabs[1]
            rig.tabs.frontInterval = .zero
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(10)) }
            @MainActor func wait() async -> AgentTabs.Reply {
                await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = .exited; $0.timeout = 0.15 }
            }
            // A script goes by its shell's name.
            tab.setPaneContext(MacWorkspacePaneContext(program: "bash"), for: try #require(tab.focusedPaneID))
            alpha.shellInFront = true
            #expect(await wait().text?.hasPrefix("Timed out") == true, "not started yet")
            alpha.shellInFront = false
            #expect(await wait().text?.hasPrefix("Timed out") == true, "running")
            alpha.shellInFront = true
            let reply = await wait()
            #expect(reply.ok && reply.result == .unknown, "\(reply)")
            #expect(reply.text == "\(handle): exited, status unknown (the shell on alpha doesn't report it)")
        }
    }

    /// Turned off, "nothing more can be typed", as the help says: a message waits up to two minutes for its tab, a new tab
    /// one for its connection.
    @Test("turned off while a message or a new tab waits: nothing is typed after",
          arguments: ["the tab", "the server", "agent tabs", "the driving tab closed"])
    func turnedOffMeanwhile(what: String) async throws {
        try await withServers { rig, alpha, _ in
            let caller = rig.window.tabs[0]
            var off = false
            @MainActor func turnOff() {
                off = true
                switch what {
                case "the tab":
                    var role = caller.agentRole
                    role.allowsCoordination = false
                    rig.window.setAgentRole(role, of: caller.workspaceID)
                case "the server": rig.tabs.allowedServers = { [] }
                case "agent tabs": rig.tabs.isEnabled = { false }
                default: rig.window.removeTabs([caller.workspaceID], sessionManager: SessionManager(loadImmediately: false))
                }
            }
            let handle = try await opened(rig)
            let connecting = rig.tabs.pause
            alpha.typed = []
            rig.tabs.restWait = .seconds(5)
            alpha.display = "0 0 codex"
            rig.tabs.pause = { _ in turnOff(); alpha.display = "1 0 codex" }
            let sent = await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "rm -rf site" }
            #expect(off && !sent.ok && alpha.typed.isEmpty, "\(sent) \(alpha.typed)")
            #expect(sent.text?.contains("off") == true || sent.text?.contains("allow") == true, "\(sent)")

            // Between the message and its Enter.
            guard what != "the driving tab closed" else { return }
            rig.tabs.allowedServers = { [alpha.configuration.id] }
            rig.tabs.isEnabled = { true }
            allow(caller, in: rig.window)
            let pasted = await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "hello" }
            #expect(!pasted.ok && alpha.typed.count == 1 && alpha.typed.first?.contains("\r") == false, "\(pasted) \(alpha.typed)")

            // A new tab, as it connects.
            rig.tabs.allowedServers = { [alpha.configuration.id] }
            rig.tabs.isEnabled = { true }
            allow(caller, in: rig.window)
            alpha.typed = []
            rig.fake.closed = []
            rig.tabs.pause = { await connecting($0); turnOff() }
            let new = await rig.ask(.open, from: caller) { $0.server = "alpha"; $0.command = ["./deploy.sh"] }
            #expect(!new.ok && alpha.typed.isEmpty && rig.fake.closed.count == 1, "\(new) \(alpha.typed)")

            // One whose server never answers: told why at once, not that it couldn't connect.
            rig.tabs.allowedServers = { [alpha.configuration.id] }
            rig.tabs.isEnabled = { true }
            allow(caller, in: rig.window)
            alpha.arrival = .never
            rig.tabs.pause = { _ in turnOff() }
            let never = await rig.ask(.open, from: caller) { $0.server = "alpha"; $0.command = ["./deploy.sh"] }
            #expect(!never.ok && never.text?.contains("in time") == false && alpha.typed.isEmpty && rig.fake.closed.count == 2, "\(never)")

            // One already there, as its folder is looked for.
            rig.tabs.allowedServers = { [alpha.configuration.id] }
            rig.tabs.isEnabled = { true }
            allow(caller, in: rig.window)
            alpha.arrival = .ready
            rig.tabs.pause = connecting
            rig.tabs.serverHasFolder = { _, _ in turnOff(); return true }
            let there = await rig.ask(.open, from: caller) { $0.server = "alpha"; $0.directory = "~/site"; $0.command = ["./deploy.sh"] }
            #expect(!there.ok && alpha.typed.isEmpty && rig.fake.closed.count == 3, "\(there) \(alpha.typed)")
        }
    }

    @Test("send: a terminal just back from a dropped connection, at its login shell, is typed nothing")
    func sendWaitsForItsSession() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig)
            alpha.typed = []
            rig.tabs.serverHears = { _ in false }
            let reply = await rig.ask(.send, from: rig.window.tabs[0]) { $0.handles = [handle]; $0.text = "hello" }
            #expect(reply.text?.contains("without its connection to alpha") == true && alpha.typed.isEmpty, "\(reply)")
        }
    }

    @Test("wait: a command there that was over before it was asked is told, once; a tab opened with none is waited for")
    func waitAfterTheEnd() async throws {
        try await withServers { rig, alpha, _ in
            rig.tabs.frontInterval = .zero
            rig.tabs.startGrace = .zero
            let caller = rig.window.tabs[0]
            alpha.shellInFront = true
            @MainActor func wait(_ handle: String) async -> AgentTabs.Reply {
                await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.timeout = 0.15 }
            }
            let over = try await opened(rig) { $0.command = ["./deploy.sh"] }
            let shell = try await opened(rig) { _ in }
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(10)) }
            let reply = await wait(over)
            #expect(reply.ok && reply.result == .unknown, "\(reply)")
            #expect(reply.text == "\(over): exited, status unknown (the shell on alpha doesn't report it)")
            #expect(await wait(over).text?.hasPrefix("Timed out") == true, "told once")
            #expect(await wait(shell).text?.hasPrefix("Timed out") == true, "nothing was started in it")
        }
    }

    @Test("wait: a quiet command there that has only just begun isn't idle, nor is an agent that has said nothing yet")
    func waitFromTheStart() async throws {
        try await withServers { rig, alpha, _ in
            rig.tabs.frontInterval = .zero
            let caller = rig.window.tabs[0]
            let connecting = rig.tabs.pause
            for until in [AgentTabs.Until.any, .idle, .done] {
                rig.tabs.pause = connecting
                alpha.shellInFront = true
                let handle = try await opened(rig) { $0.command = ["./deploy.sh"] }
                var looks = 0
                rig.tabs.pause = { _ in
                    looks += 1
                    if looks == 2 { alpha.shellInFront = false }
                    if looks == 6 { alpha.shellInFront = true }
                    try? await Task.sleep(for: .milliseconds(5))
                }
                let reply = await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = until; $0.timeout = 1 }
                #expect(reply.text == "\(handle): exited, status unknown (the shell on alpha doesn't report it)", "\(until)")
                #expect(looks >= 6, "\(until): answered while it ran")
            }
        }
    }

    @Test("an agent there that exits unmarked has ended, whatever it last said; one still at rest hasn't")
    func agentGoneUnmarked() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig)
            let caller = rig.window.tabs[0]
            let status = alpha.terminals[0].terminalHostModel.programStatus
            rig.tabs.frontInterval = .zero
            @MainActor func state() async -> String? { await rig.ask(.list, from: caller).workers?.first?.state }
            for said in ["working", "blocked", "done", "idle"] {
                alpha.shellInFront = false
                status.receive(Array("state=\(said):app=codex".utf8))
                let running = await state()
                #expect(running != "exited" && running != "unknown", "\(said)")
                alpha.shellInFront = true
                #expect(await state() == "exited", "\(said), then gone")
            }
            alpha.shellInFront = false
            status.receive(Array("state=error:app=codex:msg=bm8gcXVvdGE=".utf8))
            alpha.shellInFront = true
            let failed = await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = .exited; $0.timeout = 0.2 }
            #expect(failed == AgentTabs.Reply(ok: true, text: "\(handle): exited, failed: no quota", result: .failed),
                    "an error it stopped with is still told")
            status.receive(Array("state=idle:app=codex".utf8))
            let reply = await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = .done; $0.timeout = 0.2 }
            #expect(reply.ok && reply.text?.hasPrefix("\(handle): exited") == true, "\(reply)")
        }
    }

    @Test("wait on a server whose shell reports: passed or failed", arguments: [(0, AgentTabs.WaitResult.passed), (2, .failed)])
    func waitOnReportingServer(status: Int, result: AgentTabs.WaitResult) async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig) { $0.command = ["make", "test"] }
            alpha.terminals[0].terminalHostModel.noteEnded(TerminalEndedCommand(status: status, command: "make test"))
            let reply = await rig.ask(.wait, from: rig.window.tabs[0]) { $0.handles = [handle]; $0.until = .exited; $0.timeout = 0.2 }
            #expect(reply == AgentTabs.Reply(ok: true, text: "\(handle): exited, status \(status)", result: result))
        }
    }

    @Test("wait: a dropped connection is not an end; back, the wait goes on; given up for good, it says so")
    func waitThroughADrop() async throws {
        try await withServers { rig, alpha, _ in
            let handle = try await opened(rig) { $0.command = ["make"] }
            let caller = rig.window.tabs[0]
            let terminal = alpha.terminals[0]
            rig.tabs.frontInterval = .zero
            alpha.shellInFront = false
            var looks = 0
            rig.tabs.pause = { _ in
                looks += 1
                switch looks {
                case 2: terminal.state = .reconnecting; alpha.shellInFront = true
                case 5: terminal.state = .connected; alpha.shellInFront = false
                case 8: alpha.shellInFront = true
                default: break
                }
                try? await Task.sleep(for: .milliseconds(1))
            }
            var reply = await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = .exited; $0.timeout = 5 }
            #expect(reply.ok && looks >= 8, "ended only once it had: \(looks) looks, \(reply)")

            terminal.reportError("The connection stopped answering")
            rig.tabs.lostWait = .zero
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(1)) }
            reply = await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = .exited; $0.timeout = 5 }
            #expect(!reply.ok && reply.text?.contains("can't be reached") == true, "\(reply)")
            #expect(await rig.ask(.list, from: caller).workers?.first?.state == "not connected")
        }
    }

    // MARK: Asking tmux there

    @Test("tmux's answer there is told from its refusal, and both from no answer")
    func serverAnswers() {
        #expect(MacAgentTabServers.answer("one\ntwo\n__glass_done__\n") == .output("one\ntwo"))
        #expect(MacAgentTabServers.answer("__glass_done__\n") == .output(""))
        #expect(MacAgentTabServers.answer("__glass_failed__\n") == .failed)
        #expect(MacAgentTabServers.answer("Last login: today\n") == .unreachable)
        #expect(MacAgentTabServers.answer("") == .unreachable)
        #expect(MacAgentTabServers.answer("__glass_done__\nmore") == .unreachable, "cut short, or not its end")
        #expect(MacAgentTabServers.folder("site") == "~/site" && MacAgentTabServers.folder("~/a") == "~/a")
        #expect(MacAgentTabServers.folder("/srv") == "/srv" && MacAgentTabServers.folder("") == nil)
    }

    // MARK: The person typing

    @Test("typing or pasting in an SSH terminal is the person's, a reply or a report the terminal makes isn't")
    func typingOverSSH() {
        let model = SwiftTermHostModel()
        var typed = 0
        model.onUserInput = { typed += 1 }
        let coordinator = SwiftTermHostView.Coordinator(model: model, onSendData: { _ in }, onResize: { _, _ in },
                                                         onTitleChanged: { _ in }, onBell: {})
        let view = TerminalView(frame: CGRect(x: 0, y: 0, width: 640, height: 400))
        coordinator.send(source: view, data: ArraySlice("a".utf8))
        #expect(typed == 1)
        coordinator.send(source: view, data: ArraySlice("\u{1B}[I".utf8))
        coordinator.send(source: view, data: ArraySlice("\u{1B}[<35;10;5M".utf8))
        #expect(typed == 1, "focus and the pointer moving aren't typing")
        coordinator.send(source: view, data: ArraySlice("\r".utf8))
        #expect(typed == 2)
    }

    // MARK: A real server

    /// The real server given for the live tests.
    func liveServerConnection() async throws -> (SSHTransport, SSHEndpoint) {
        let endpoint = SSHEndpoint(host: LiveRemoteEnvironment.host!, port: LiveRemoteEnvironment.port,
                                   username: LiveRemoteEnvironment.user!)
        let transport = SSHTransport(route: SSHRoute(target: SSHHop(displayName: "live agent tabs", endpoint: endpoint,
                                                                    credential: .custom("integration"),
                                                                    options: SSHConnectionOptions(keepAliveInterval: 15))),
                                     credentials: LiveCredentialResolver(), trustStore: InMemoryHostTrustStore(),
                                     trustDecider: TrustThisRun())
        try await transport.connect()
        return (transport, endpoint)
    }

    /// A test's own look at tmux there, whatever the account's shell.
    static func inTmux(_ command: String) -> String { "sh -c " + TerminalTmux.quoted(TerminalTmux.searchPath + command) }

    /// A shell there for a tab that has none yet, as the app gives it one; nil when it has.
    func connectLive(_ tab: MacWorkspaceController, to server: ServerConfiguration, over transport: SSHTransport,
                     settings: SettingsManager) async -> TerminalSession? {
        guard let pane = tab.state.root?.panes.first, pane.intent.kind == .ssh, tab.session(for: pane.id) == nil,
              let shell = try? await transport.openShell(pty: SSHPTYRequest(columns: 100, rows: 30)) else { return nil }
        let terminal = TerminalSession(server: server, terminalWriteSink: { try await shell.write($0) })
        terminal.tmuxCommandRunner = { try await transport.execute($0) }
        terminal.tmuxSessionDirectory = pane.intent.sshDirectory
        // With its terminal drawn offscreen, as the app starts one: nobody looks at this tab.
        tab.adoptForTesting(terminal, paneID: pane.id, settings: settings)
        Task { @MainActor in
            for await output in shell.output {
                switch output {
                case .stdout(let data), .stderr(let data): terminal.feedTerminalData(data)
                }
            }
            if case .remoteClosed = await shell.exit { terminal.handleCleanRemoteExit() }
        }
        terminal.state = .connected
        return terminal
    }

    /// Everything above, for real: an agent's tab on another machine over SSH, in tmux, opened, typed to, read, waited
    /// for and closed. The agent is a small program that takes pastes and keeps the bytes it is given.
    @Test("live: a tab on a server is opened, sent to, read, waited for and closed",
          .enabled(if: LiveRemoteEnvironment.isConfigured, "no test host: set GPT_SSH_TEST_HOST, _USER and a key or password"))
    func liveServer() async throws {
        let (transport, endpoint) = try await liveServerConnection()
        defer { Task { await transport.close() } }
        let folder = "/tmp/glass-agent-live-\(UUID().uuidString.prefix(8).lowercased())"
        let agent = """
            import os,sys,termios,time,tty
            fd=sys.stdin.fileno(); old=termios.tcgetattr(fd); tty.setraw(fd)
            say=lambda s: os.write(1,b"\\x1b]7501;state="+s+b":app=codex\\x1b\\\\")
            os.write(1,b"\\x1b[?2004hready\\r\\n"); say(b"idle")
            for name in ("got","last"):
                got=b""
                while not got.endswith(b"\\r"): got+=os.read(fd,4096)
                say(b"working"); time.sleep(1.5); open(name,"wb").write(got); say(b"idle")
            os.write(1,b"\\x1b[?2004l"); termios.tcsetattr(fd,termios.TCSADRAIN,old)
            print("done with it")
            """
        _ = try await transport.execute("mkdir -p '\(folder)/a b' && printf '%s\\n' \(TerminalTmux.quoted(agent)) > '\(folder)/a b/agent.py'")
        func sessions() async throws -> [String] {
            String(decoding: try await transport.run(Self.inTmux("tmux list-sessions -F '#{session_name}'")).standardOutput,
                   as: UTF8.self).split(separator: "\n").map(String.init)
        }

        let settings = SettingsManager.forTest()
        try await withRig(tabs: 1) { rig in
            // The server's own setting is off: the tab is in tmux because it is an agent's.
            let alpha = ServerConfiguration(name: "alpha", host: endpoint.host, username: endpoint.username)
            #expect(!alpha.keepsSessionsInTmux)
            rig.tabs.servers = { [alpha] }
            rig.tabs.allowedServers = { [alpha.id] }
            rig.tabs.restWait = .seconds(20)
            var terminals: [TerminalSession] = []
            rig.tabs.pause = { duration in
                for tab in rig.window.tabs {
                    if let terminal = await connectLive(tab, to: alpha, over: transport, settings: settings) { terminals.append(terminal) }
                }
                try? await Task.sleep(for: min(duration, .milliseconds(200)))
            }
            let caller = rig.window.tabs[0]
            allow(caller, in: rig.window)
            let missing = await rig.ask(.open, from: caller) { $0.server = "alpha"; $0.directory = "/no/such/folder"; $0.command = ["true"] }
            #expect(!missing.ok && missing.text?.contains("There's no folder /no/such/folder") == true, "\(missing)")
            let failed = try #require(terminals.last?.tmuxSessionName)
            #expect(!(try await sessions().contains(failed)), "and nothing of it is left there")
            rig.window.removeTabs(Set(rig.fake.closed), sessionManager: SessionManager(loadImmediately: false))

            let reply = await rig.ask(.open, from: caller) {
                $0.server = "ALPHA"; $0.directory = folder + "/a b"; $0.command = ["python3", "agent.py"]
            }
            let handle = try #require(reply.ok ? reply.text : nil, "\(reply)")
            let terminal = try #require(terminals.last)
            let name = try #require(terminal.tmuxSessionName)
            #expect(terminal.survivesClose)

            @MainActor func read() async -> String { await rig.ask(.read, from: caller) { $0.handles = [handle] }.text ?? "" }
            for _ in 0..<50 where !(await read().contains("ready")) { try await Task.sleep(for: .milliseconds(100)) }
            let screen = await read()
            #expect(screen.contains("ready"), "it runs, in its folder: \(screen)")

            let message = "Line one, it's $HOME.\nLine two: \u{00E9}\u{2713} `x` \\n"
            let sent = await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = message }
            #expect(sent.ok, "\(sent)")
            #expect(terminal.terminalHostModel.takesBracketedPaste, "this terminal saw it ask, whatever tmux's version")
            #expect(!rig.window.tabs[1].agentRole.takenOver)
            let turn = await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = .done; $0.timeout = 20 }
            #expect(turn.ok && turn.text == "\(handle): done", "its own report, read with nobody looking: \(turn)")
            #expect(await rig.ask(.send, from: caller) { $0.handles = [handle]; $0.text = "That's all." }.ok)
            let waited = await rig.ask(.wait, from: caller) { $0.handles = [handle]; $0.until = .exited; $0.timeout = 30 }
            #expect(waited.ok && waited.result == .unknown && waited.text?.hasPrefix("\(handle): exited") == true, "\(waited)")
            let got = try await transport.execute("cat '\(folder)/a b/got'")
            #expect(got.hasPrefix("\u{1B}[200~From "), "\(got.debugDescription)")
            #expect(got.replacingOccurrences(of: "\r", with: "\n").hasSuffix(message + "\u{1B}[201~\n"), "\(got.debugDescription)")
            #expect(await read().contains("done with it"))

            #expect(try await sessions().contains(name))
            #expect(await rig.ask(.close, from: caller) { $0.handles = [handle] }.ok)
            #expect(!(try await sessions().contains(name)), "its session there is gone")
            for terminal in terminals { terminal.terminalHostModel.onUserInput = nil }
        }
        _ = try await transport.execute("rm -rf '\(folder)'")
    }
}
#endif
