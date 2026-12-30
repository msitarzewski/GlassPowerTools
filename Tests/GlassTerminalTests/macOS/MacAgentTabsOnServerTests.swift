//
//  MacAgentTabsOnServerTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  `glass` on a server (D129). What must hold: an agent there reaches tabs on that same server and nothing else, only
//  while its own tab's switch is on; nothing it says is read as a file or a folder of this Mac; a request is taken once,
//  and always answered; and nothing is put on a server until the person turns the switch on. The script runs here
//  against a stand-in tmux; the last test runs it on a real server, when one is given.
//

#if os(macOS)
import Foundation
import Testing
import GlassSSHTransport
import GlassTerminalHost
@testable import GlassTerminal
@testable import GlassTerminalEmulator

extension MacAgentTabsTests {
    /// A tab of the person's on `server`, its terminal connected and in tmux.
    private func serverTab(_ rig: Rig, on server: Server, allowed: Bool = true) async throws -> (MacWorkspaceController, TerminalSession) {
        let tab = try #require(rig.window.addTab(MacWorkspaceTabRequest(initialPaneIntent: .ssh(serverID: server.configuration.id))))
        await rig.tabs.pause(.zero)
        let terminal = try #require(tab.focusedPaneID.flatMap { tab.session(for: $0) })
        server.folders.insert("/home/ann/site")
        if allowed { allow(tab, in: rig.window) }
        return (tab, terminal)
    }

    private func asked(_ words: [String], folder: String = "/home/ann/site", input: String? = nil,
                       lineage: [String] = ["70 sh glass", "50 -bash", "end"], codex: String? = nil) -> TerminalAgentRequests.Request {
        TerminalAgentRequests.Request(folder: folder, panePID: 50, codexThread: codex, openCodeSession: nil,
                                      lineage: lineage, words: words, input: input)
    }

    // MARK: What it reaches

    @Test("an agent on a server opens and drives tabs on that server, whatever servers this Mac's agents may use")
    func serverAgentOpens() async throws {
        try await withServers { rig, _, beta in
            beta.folders = ["/home/ann/site/api", "/home/ann/site"]
            let (tab, terminal) = try await serverTab(rig, on: beta)
            #expect(tab.canCoordinate && tab.isOnServer)
            let opened = await rig.tabs.answer(asked(["open", "--cwd", "api", "--name", "build", "--", "make", "it's"]), from: tab, terminal: terminal)
            try #require(opened.status == 0, "\(opened)")
            let index = try #require(rig.window.tabs.firstIndex { $0 === tab })
            let worker = rig.window.tabs[index + 1]
            let intent = try #require(worker.state.root?.panes.first?.intent)
            #expect(intent.kind == .ssh && intent.serverID == beta.configuration.id && intent.sshDirectory == "/home/ann/site/api")
            #expect(worker.agentRole == MacAgentTabRole(driver: tab.workspaceID, handle: opened.text))
            #expect(beta.typed == ["make 'it'\\''s'\r"])
            #expect(rig.fake.calls.allSatisfy { $0.first == "list-panes" }, "nothing asked of this Mac's tmux")

            let list = await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal)
            #expect(list.status == 0 && list.text.contains(opened.text) && list.text.contains("beta"), "\(list)")
            #expect(await rig.tabs.answer(asked(["read", opened.text]), from: tab, terminal: terminal).text == "over there")
            #expect(await rig.tabs.answer(asked(["close", opened.text]), from: tab, terminal: terminal).status == 0)

            let here = await rig.tabs.answer(asked(["open"]), from: tab, terminal: terminal)
            #expect(here.status == 0)
            #expect(rig.window.tabs.first { $0.agentRole.handle == here.text }?.state.root?.panes.first?.intent.sshDirectory == "/home/ann/site", "where glass was run")
        }
    }

    @Test("never this Mac, never another server: asked for, or among the tabs it holds")
    func serverAgentStaysThere() async throws {
        try await withServers { rig, alpha, beta in
            let (tab, terminal) = try await serverTab(rig, on: beta)
            let count = rig.window.tabs.count
            for words in [["open", "--on", "alpha"], ["open", "--on", "beta"], ["servers"], ["device", "abc"]] {
                #expect(await rig.tabs.answer(asked(words), from: tab, terminal: terminal) == (1, MacAgentTabs.onServerOnly), "\(words)")
            }
            #expect(rig.window.tabs.count == count)
            // Tabs under it that aren't there, however they came to be: not listed, not driven.
            let local = try #require(rig.window.addWorkerTab(after: tab, directory: nil, label: nil,
                                                             role: MacAgentTabRole(driver: tab.workspaceID, handle: "loc1")))
            let other = try #require(rig.window.addWorkerTab(after: tab, directory: nil, label: nil,
                                                             role: MacAgentTabRole(driver: tab.workspaceID, handle: "oth1"),
                                                             server: alpha.configuration.id))
            await rig.tabs.pause(.zero)
            let none = await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal).text
            #expect(!none.contains("loc1") && !none.contains("oth1"), "\(none)")
            for handle in ["loc1", "oth1"] {
                for words in [["read", handle], ["send", handle, "rm"], ["close", handle], ["wait", handle, "--timeout", "1"]] {
                    #expect(await rig.tabs.answer(asked(words), from: tab, terminal: terminal).status == 1, "\(words)")
                }
            }
            #expect(rig.window.tabs.contains { $0 === local } && rig.window.tabs.contains { $0 === other })
            #expect(alpha.typed.isEmpty && !rig.fake.calls.contains { $0.first == "send-keys" })
        }
    }

    @Test("nothing it says is read on this Mac: a file's text is what the script sent, a folder is the server's")
    func serverAgentReadsNoFileHere() async throws {
        try await withServers { rig, _, beta in
            let secret = FileManager.default.temporaryDirectory.appendingPathComponent("glass-\(UUID().uuidString)")
            try "this Mac's own".write(to: secret, atomically: true, encoding: .utf8)
            defer { try? FileManager.default.removeItem(at: secret) }
            let (tab, terminal) = try await serverTab(rig, on: beta)
            beta.folders = ["~", "/home/ann/site"]
            let opened = await rig.tabs.answer(asked(["open", "--agent", "codex", "--cwd", "~"]), from: tab, terminal: terminal)
            try #require(opened.status == 0, "\(opened)")
            let intent = rig.window.tabs.last { $0.agentRole.isWorker }?.state.root?.panes.first?.intent
            #expect(intent?.sshDirectory == "~", "its own home there, never this Mac's")
            beta.typed = []
            let empty = await rig.tabs.answer(asked(["send", opened.text, "--file", secret.path]), from: tab, terminal: terminal)
            #expect(empty == (2, "glass send: nothing to send") && beta.typed.isEmpty, "\(empty)")
            let sent = await rig.tabs.answer(asked(["send", opened.text, "--file", secret.path], input: "the server's own"), from: tab, terminal: terminal)
            #expect(sent.status == 0, "\(sent)")
            #expect(beta.typed.joined().contains("the server's own") && !beta.typed.joined().contains("this Mac's"))
        }
    }

    // MARK: Who may ask

    @Test("only the allowed tab, from the terminal itself, while agent tabs are on")
    func serverAgentAllowed() async throws {
        try await withServers { rig, _, beta in
            let (tab, terminal) = try await serverTab(rig, on: beta, allowed: false)
            #expect(await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal) == (1, MacAgentTabs.notAllowed))
            allow(tab, in: rig.window)
            #expect(await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal).status == 0)
            #expect(await rig.tabs.answer(nil, from: tab, terminal: terminal).status == 1, "not what the script writes")
            #expect(await rig.tabs.answer(asked(["list"], lineage: ["70 sh", "60 codex app-server", "50 -bash", "end"]), from: tab, terminal: terminal)
                == (1, MacAgentTabs.serviceOnServer))
            #expect(await rig.tabs.answer(asked(["list"], lineage: ["70 sh", "end"]), from: tab, terminal: terminal) == (1, MacAgentTabs.notThisTerminal))
            #expect(await rig.tabs.answer(asked(["list"], lineage: ["70 sh", "end"], codex: "t"), from: tab, terminal: terminal)
                == (1, MacAgentTabs.serviceOnServer))
            #expect(await rig.tabs.answer(asked(["list"], lineage: ["70 sh"]), from: tab, terminal: terminal).status == 0,
                    "a machine that doesn't show its processes")
            let stranger = TerminalSession(server: beta.configuration, terminalWriteSink: { _ in })
            #expect(await rig.tabs.answer(asked(["list"]), from: tab, terminal: stranger).status == 1, "not a terminal of this tab")
            let opened = await rig.tabs.answer(asked(["open"]), from: tab, terminal: terminal)
            let worker = try #require(rig.window.tabs.first { $0.agentRole.handle == opened.text })
            let its = try #require(worker.focusedPaneID.flatMap { worker.session(for: $0) })
            #expect(await rig.tabs.answer(asked(["open"]), from: worker, terminal: its) == (1, MacAgentTabs.worker), "one level")
            rig.tabs.isEnabled = { false }
            #expect(await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal) == (1, MacAgentTabs.off))
            #expect(await rig.tabs.answer(nil, from: tab, terminal: terminal) == (1, MacAgentTabs.off), "off, nothing it sends is read")
        }
    }

    @Test("a tab may be allowed when all of it is on one server; a mix of machines may not ask")
    func serverTabMayBeAllowed() async throws {
        try await withServers { rig, alpha, beta in
            let (tab, terminal) = try await serverTab(rig, on: beta)
            tab.addPane(intent: .ssh(serverID: beta.configuration.id), axis: .horizontal)
            #expect(tab.canCoordinate && tab.isOnServer)
            tab.addPane(intent: .ssh(serverID: alpha.configuration.id), axis: .horizontal)
            #expect(!tab.canCoordinate && !tab.isOnServer)
            #expect(await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal).status == 1)
            let mixed = rig.window.tabs[0]
            #expect(mixed.canCoordinate && !mixed.isOnServer)
            mixed.addPane(intent: .ssh(serverID: beta.configuration.id), axis: .horizontal)
            #expect(!mixed.canCoordinate)
        }
    }

    @Test("its words' help is a server's: nothing in it that only a tab on the Mac can ask")
    func serverUsage() async throws {
        try await withServers { rig, _, beta in
            let (tab, terminal) = try await serverTab(rig, on: beta)
            let help = await rig.tabs.answer(asked(["help"]), from: tab, terminal: terminal)
            #expect(help.status == 0 && help.text.contains("glass open [--agent NAME]") && help.text.contains("glass wait HANDLE"))
            for word in ["--on", "glass servers", "glass mcp", "this Mac"] { #expect(!help.text.contains(word), "\(word)") }
            for words in [[], ["mcp"], ["fly"]] {
                let wrong = await rig.tabs.answer(asked(words), from: tab, terminal: terminal)
                #expect(wrong.status == 2 && !wrong.text.contains("glass mcp\n"), "\(words)")
            }
            for word in ["--on SERVER", "glass servers", "glass mcp"] { #expect(AgentTabs.usage.contains(word)) }
        }
    }

    /// Closed with its terminal here, a tab once on this Mac can be on a server; and the other way round.
    @Test("the switch is for the machine it was turned on for: a tab that has moved to another isn't allowed there")
    func switchStaysWithItsMachine() async throws {
        try await withServers { rig, _, beta in
            rig.tabs.serverCarries = { _ in true }
            let sessions = SessionManager(loadImmediately: false)
            let tab = rig.window.tabs[0]
            let local = try #require(tab.focusedPaneID)
            #expect(tab.isCoordinating && tab.agentRole.server == nil)
            tab.addPane(intent: .ssh(serverID: beta.configuration.id), axis: .horizontal)
            await rig.tabs.pause(.zero)
            #expect(tab.isCoordinating && tab.allowsCoordination(on: nil), "its terminal here may still ask")
            tab.removePane(local, sessionManager: sessions)
            let pane = try #require(tab.state.root?.panes.first)
            #expect(tab.isOnServer && tab.agentRole.allowsCoordination && !tab.isCoordinating)
            let terminal = TerminalSession(server: beta.configuration, terminalWriteSink: { _ in })
            var ran: [String] = []
            terminal.tmuxCommandRunner = { ran.append($0); return "installed /home/ann/.local/bin/glass" }
            tab.adoptForTesting(terminal, paneID: pane.id)
            rig.tabs.listenOnServer(tab)
            try await Task.sleep(for: .milliseconds(50))
            #expect(ran.isEmpty && terminal.agentRequests == nil, "nothing is put there unasked")
            #expect(await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal) == (1, MacAgentTabs.notAllowed))
            allow(tab, in: rig.window)
            #expect(tab.isCoordinating && tab.agentRole.server == beta.configuration.id)
            #expect(await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal).status == 0)

            // The other way: a terminal here beside one allowed there has none of this Mac.
            tab.addPane(intent: .local, axis: .horizontal)
            let here = try #require(tab.state.root?.panes.first { $0.intent.kind == .local })
            rig.tabs.placesOverride = { [MacAgentTabs.Place(window: rig.window, tab: tab, paneID: here.id, session: Self.session(tab))] }
            #expect(await rig.ask(.servers, from: tab) == .refused(MacAgentTabs.notAllowed))
            tab.removePane(pane.id, sessionManager: sessions)
            #expect(!tab.isOnServer && tab.canCoordinate && !tab.isCoordinating)
            #expect(await rig.ask(.servers, from: tab) == .refused(MacAgentTabs.notAllowed))
        }
    }

    @Test("a server saved with another address since: the tab still on the old machine opens and drives nothing on the new one")
    func serverAddressChanged() async throws {
        try await withServers { rig, _, beta in
            let (tab, terminal) = try await serverTab(rig, on: beta)
            let opened = await rig.tabs.answer(asked(["open"]), from: tab, terminal: terminal)
            try #require(opened.status == 0)
            let worker = try #require(rig.window.tabs.first { $0.agentRole.handle == opened.text })
            let its = try #require(worker.focusedPaneID.flatMap { worker.session(for: $0) })
            let count = rig.window.tabs.count
            for change in [{ $0.host = "192.0.2.99" }, { $0.port = 2222 }, { $0.username = "bob" }] as [(inout ServerConfiguration) -> Void] {
                var moved = beta.configuration
                change(&moved)
                rig.tabs.servers = { [moved] }
                its.server = beta.configuration
                let refused = await rig.tabs.answer(asked(["open"]), from: tab, terminal: terminal)
                #expect(refused.status == 1 && refused.text.contains("address was changed") && rig.window.tabs.count == count, "\(refused)")
                #expect(await rig.tabs.answer(asked(["read", opened.text]), from: tab, terminal: terminal).status == 0, "both still there")
                its.server = moved
                #expect(await rig.tabs.answer(asked(["read", opened.text]), from: tab, terminal: terminal).status == 1, "reconnected elsewhere")
            }
        }
    }

    @Test("two allowed tabs on one session: refused, as which one asks can't be told")
    func serverSessionInTwoTabs() async throws {
        try await withServers { rig, _, beta in
            let (tab, terminal) = try await serverTab(rig, on: beta)
            let (second, other) = try await serverTab(rig, on: beta, allowed: false)
            terminal.tmuxSessionName = "work"
            other.tmuxSessionName = "work"
            #expect(await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal).status == 0, "only one of them asks")
            allow(second, in: rig.window)
            let refused = await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal)
            #expect(refused == (1, MacAgentTabs.sessionInTabs(2)), "\(refused)")
            other.tmuxSessionName = "another"
            #expect(await rig.tabs.answer(asked(["list"]), from: tab, terminal: terminal).status == 0)
        }
    }

    /// An agent's time limit kills its `glass wait` outright; the app's went on for half an hour, one of the tab's
    /// sixteen, and was the one told of the end the next wait was asked for (the review, 2026-12-30).
    @Test("whoever waited has gone: the wait ends, nothing is answered, and the end is left for the next to be told")
    func abandonedWait() async throws {
        try await withServers { rig, _, beta in
            let (tab, terminal) = try await serverTab(rig, on: beta)
            rig.tabs.serverCarries = { _ in true }
            rig.tabs.frontInterval = .zero
            rig.tabs.startGrace = .zero
            let opened = await rig.tabs.answer(asked(["open", "--", "./deploy.sh"]), from: tab, terminal: terminal)
            try #require(opened.status == 0)
            beta.shellInFront = false
            let wait = (["1", "/", "50", "", "", "50 -bash\nend", "2", "wait", opened.text]).joined(separator: "\0") + "\0"
            var told: [String] = [], alive = "there", looks = 0
            terminal.tmuxCommandRunner = { command in
                if command == TerminalAgentRequests.aliveCommand("3-70-1") { looks += 1; return alive + "\n" }
                if command == TerminalAgentRequests.aliveCommand("3-71-1") { return "gone\n" }
                if command == TerminalAgentRequests.aliveCommand("3-72-1") { return "there\n" }
                return command.contains("glass-took") ? wait : command.contains("list-buffers") ? "" : "installed /g"
            }
            rig.tabs.answerServer = { told.append($2) }
            rig.tabs.askerLook = .milliseconds(10)
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(10)) }
            rig.tabs.listenOnServer(tab)
            terminal.agentRequests?(terminal, "$3", "3-70-1")
            for _ in 0..<200 where looks < 5 { try await Task.sleep(for: .milliseconds(10)) }
            #expect(looks >= 5 && told.isEmpty, "waited for as long as it is there")
            alive = "gone"
            try await Task.sleep(for: .milliseconds(150))
            let after = looks
            beta.shellInFront = true
            try await Task.sleep(for: .milliseconds(150))
            #expect(told.isEmpty && looks == after, "\(told)")
            // The end nobody was told of is the next one's to hear.
            terminal.agentRequests?(terminal, "$3", "3-72-1")
            for _ in 0..<200 where told.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            #expect(told.count == 1 && told.first?.contains("exited, status unknown") == true, "\(told)")
            told = []
            // Its process can't be seen from here at all: then it is never taken for gone.
            beta.shellInFront = false
            terminal.agentRequests?(terminal, "$3", "3-71-1")
            try await Task.sleep(for: .milliseconds(150))
            beta.shellInFront = true
            for _ in 0..<200 where told.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            #expect(told.count == 1 && told.first?.contains("exited, status unknown") == true, "\(told)")
        }
    }

    @Test("a wait asked for longer than any clock counts is a long wait")
    func endlessWait() async throws {
        #expect(try AgentTabs.parse(["wait", "ab12", "--timeout", "inf"]).timeout == AgentTabs.longestTimeout)
        #expect(try AgentTabs.parse(["wait", "ab12", "--timeout", "1e300"], onServer: true).timeout == AgentTabs.longestTimeout)
        #expect(throws: AgentTabs.ParseError.self) { try AgentTabs.parse(["wait", "ab12", "--timeout", "nan"]) }
        try await withServers { rig, alpha, _ in
            rig.tabs.frontInterval = .zero
            rig.tabs.startGrace = .zero
            alpha.shellInFront = true
            let opened = await rig.ask(.open, from: rig.window.tabs[0]) { $0.server = "alpha"; $0.command = ["./deploy.sh"] }
            let reply = await rig.ask(.wait, from: rig.window.tabs[0]) { $0.handles = [opened.text ?? ""]; $0.timeout = 1e300; $0.until = .exited }
            #expect(reply.ok, "\(reply)")
        }
    }

    // MARK: Listening

    @Test("on: the command is put there, then the session says the app listens; off: it no longer does, and nothing is there before")
    func listensWhileAllowed() async throws {
        try await withServers { rig, _, beta in
            var told: [String] = [], ran: [String] = []
            rig.tabs.serverCarries = { _ in true }
            let (tab, terminal) = try await serverTab(rig, on: beta, allowed: false)
            let pane = try #require(tab.focusedPaneID)
            terminal.tmuxCommandRunner = { ran.append($0); return "Welcome\ninstalled /home/ann/.local/bin/glass\n" }
            rig.tabs.recordCoordination(of: tab, turnedOn: false)
            try await Task.sleep(for: .milliseconds(50))
            #expect(ran.isEmpty && terminal.agentRequests == nil && terminal.agentListening == nil, "off: not even looked at")
            allow(tab, in: rig.window)
            rig.tabs.recordCoordination(of: tab, turnedOn: true)
            for _ in 0..<100 where tab.agentCommand[pane] == nil { try await Task.sleep(for: .milliseconds(10)) }
            #expect(ran == [TerminalAgentRequests.installCommand])
            #expect(tab.agentCommand[pane] == .ready(path: "/home/ann/.local/bin/glass") && tab.agentCommand[pane]?.path == "~/.local/bin/glass")
            #expect(tab.agentNoticeShows == [pane])
            #expect(terminal.agentRequests != nil && terminal.agentListening == "set-option -qF @glass-app '\(MacAgentTabs.runToken) #{client_pid}'")
            rig.tabs.listenOnServer(tab)
            try await Task.sleep(for: .milliseconds(100))
            #expect(ran.count == 1, "once a terminal")
            #expect(!rig.fake.calls.contains { $0.first == "set-option" }, "a server's session is never looked for on this Mac")
            var role = tab.agentRole
            role.allowsCoordination = false
            rig.window.setAgentRole(role, of: tab.workspaceID)
            rig.tabs.tellServer = { told.append($1) }
            rig.tabs.recordCoordination(of: tab)
            #expect(terminal.agentRequests == nil && terminal.agentListening == nil)
            #expect(told.count == 1 && told.first?.contains("set-option -qu @glass-app") == true && told.first?.contains(MacAgentTabs.runToken) == true)
            #expect(tab.agentCommand.isEmpty && tab.agentNoticeShows.isEmpty)
        }
    }

    @Test("what keeps it from working is said, with what to do; back after a relaunch, only that is")
    func saysWhyNot() async throws {
        try await withServers { rig, _, beta in
            @MainActor func outcome(carries: Bool, answer: String, turnedOn: Bool, _ change: (Server) -> Void = { _ in }) async throws
                -> (MacServerAgentCommand?, shows: Bool, listens: Bool) {
                change(beta)
                rig.tabs.serverCarries = { _ in carries }
                let (tab, terminal) = try await serverTab(rig, on: beta)
                terminal.tmuxCommandRunner = { _ in answer }
                rig.tabs.listenOnServer(tab, turnedOn: turnedOn)
                for _ in 0..<100 where tab.agentCommand.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
                return (tab.agentCommand.values.first, !tab.agentNoticeShows.isEmpty, terminal.agentListening != nil)
            }
            let ready = "installed /home/ann/.glass/bin/glass\n"
            let back = try await outcome(carries: true, answer: ready, turnedOn: false)
            #expect(back.0 == .ready(path: "/home/ann/.glass/bin/glass") && !back.shows && back.listens)
            let refused = try await outcome(carries: true, answer: "failed\n", turnedOn: false)
            #expect(refused.0 == .notInstalled && refused.shows && !refused.listens)
            let plain = try await outcome(carries: false, answer: ready, turnedOn: true) { $0.arrival = .noTmux }
            #expect(plain.0 == .notInTmux && plain.shows && !plain.listens)
            for command in [MacServerAgentCommand.notInstalled, .notInTmux, .noTmuxThere, .oldTmux] {
                let words = command.words(server: "beta")
                #expect(words.contains("beta") && words.contains("open"), "\(words)")
            }
        }
    }

    @Test("a request is taken once and answered; one announced for another session, or taken already, isn't")
    func takesARequest() async throws {
        try await withServers { rig, _, beta in
            rig.tabs.serverCarries = { _ in true }
            let (tab, terminal) = try await serverTab(rig, on: beta)
            func written(_ words: [String]) -> String {
                (["1", "/home/ann/site", "50", "", "", "70 sh glass\n50 -bash\nend", "\(words.count)"] + words).joined(separator: "\0") + "\0"
            }
            // Two made at once: tmux tells of the last only.
            var waiting = ["3-70-1700000000": written(["list"]), "3-71-1700000000": written(["servers"])]
            var told: [String] = [], failing = false
            struct Dropped: Error {}
            terminal.tmuxCommandRunner = { command in
                if command == TerminalAgentRequests.installCommand { return "installed /home/ann/.local/bin/glass" }
                if failing { throw Dropped() }
                if command.contains("list-buffers") { return waiting.keys.map { "glass-in-\($0)\n" }.joined() + "glass-in-30-9-9\nbuffer0\n" }
                return waiting.keys.first { command.contains("glass-in-" + $0) }.flatMap { waiting.removeValue(forKey: $0) } ?? ""
            }
            rig.tabs.answerServer = { told.append($2) }
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(5)) }
            rig.tabs.listenOnServer(tab)
            let requests = try #require(terminal.agentRequests)
            @MainActor func settle(_ count: Int) async throws { for _ in 0..<100 where told.count < count { try await Task.sleep(for: .milliseconds(10)) } }
            requests(terminal, "$4", "3-71-1700000000")
            requests(terminal, "$3", "3-71-1700000000; kill-server")
            requests(terminal, "$3", "")
            try await Task.sleep(for: .milliseconds(80))
            #expect(told.isEmpty && waiting.count == 2)
            requests(terminal, "$3", "3-71-1700000000")
            try await settle(2)
            try await Task.sleep(for: .milliseconds(50))
            #expect(told.sorted() == [TerminalAgentRequests.answerCommand("3-70-1700000000", status: 0, text: AgentTabs.output(of: AgentTabs.Reply(ok: true, workers: []), verb: .list)),
                                      TerminalAgentRequests.answerCommand("3-71-1700000000", status: 1, text: MacAgentTabs.onServerOnly)])
            requests(terminal, "$3", "3-71-1700000000")
            try await Task.sleep(for: .milliseconds(80))
            #expect(told.count == 2, "announced again, as every reconnect does: gone already")
            failing = true
            requests(terminal, "$3", "3-72-1700000000")
            try await settle(3)
            #expect(told.last?.hasPrefix("set-buffer -b glass-out-3-72-1700000000 \"1\\012Glass Power Tools couldn\\047t take") == true, "never left waiting")
        }
    }

    @Test("no more than so many of one tab's requests wait at once")
    func requestsAreBounded() async throws {
        try await withServers { rig, _, beta in
            let (tab, terminal) = try await serverTab(rig, on: beta)
            rig.tabs.serverCarries = { _ in true }
            let opened = await rig.tabs.answer(asked(["open", "--agent", "codex"]), from: tab, terminal: terminal)
            try #require(opened.status == 0)
            let wait = (["1", "/", "50", "", "", "50 -bash\nend", "4", "wait", opened.text, "--timeout", "30"]).joined(separator: "\0") + "\0"
            var told: [String] = []
            terminal.tmuxCommandRunner = { $0.contains("glass-took") ? wait : "installed /g" }
            rig.tabs.answerServer = { told.append($2) }
            rig.tabs.pause = { _ in try? await Task.sleep(for: .milliseconds(20)) }
            rig.tabs.listenOnServer(tab)
            for id in 0..<(MacAgentTabs.mostRequests + 1) { terminal.agentRequests?(terminal, "$3", "3-\(id)-1") }
            for _ in 0..<100 where told.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            #expect(told.count == 1 && told.first?.contains("Too many glass commands") == true, "\(told)")
            // Its waits end with it.
            rig.window.removeTabs(Set(rig.window.tabs.filter { $0.agentRole.isWorker }.map(\.workspaceID)), sessionManager: SessionManager(loadImmediately: false))
            for _ in 0..<200 where told.count <= MacAgentTabs.mostRequests { try await Task.sleep(for: .milliseconds(10)) }
            #expect(told.count == MacAgentTabs.mostRequests + 1)
        }
    }

    // MARK: The words between

    @Test("an id is its session's number, a process and a time, and nothing a shell or tmux would read")
    func requestIDs() {
        #expect(TerminalAgentRequests.isID("3-70-1700000000", session: "$3"))
        for id in ["", "3", "3-70", "3-70-1-2", "3--1", "3-70-1x", "3-70-'", "30-70-1", "3-70-\u{0661}", "3-70-" + String(repeating: "1", count: 21)] {
            #expect(!TerminalAgentRequests.isID(id, session: "$3"), "\(id)")
        }
        #expect(TerminalAgentRequests.waiting("glass-in-3-1-2\nglass-in-30-1-2\nglass-in-3-1-2;x\nglass-out-3-1-2\nbuffer1\n", session: "$3") == ["3-1-2"])
    }

    @Test("a request is read field by field; what isn't one is refused")
    func requestFields() {
        let whole = "1\0/home/ann/a b\u{0}50\u{0}t-1\u{0}\u{0}70 sh glass\n50 -bash\nend\u{0}3\u{0}send\u{0}ab12\u{0}-\u{0}line one\nline\u{0}two"
        #expect(TerminalAgentRequests.request(whole) == .init(
            folder: "/home/ann/a b", panePID: 50, codexThread: "t-1", openCodeSession: nil,
            lineage: ["70 sh glass", "50 -bash", "end"], words: ["send", "ab12", "-"], input: "line one\nline\0two"))
        #expect(TerminalAgentRequests.request("1\0/\0x\0\0\0\u{0}0\0")?.words == [])
        for bad in ["", "1\0/", "2\0/\0x\0\0\0\u{0}0\0", "1\0/\0x\0\0\0\u{0}-1\0", "1\0/\0x\0\0\0\u{0}9\0a\0", "1\0/\0x\0\0\0\u{0}nine\0a\0",
                    // As many words as an Int can count: more than that once the fields before them are counted too.
                    "1\0/\0x\0\0\0\u{0}\(Int.max)\0a\0"] {
            #expect(TerminalAgentRequests.request(bad) == nil, "\(bad.debugDescription)")
        }
        #expect(TerminalAgentRequests.installed("motd\r\ninstalled /home/ann/.local/bin/glass\r\n") == "/home/ann/.local/bin/glass")
        #expect(TerminalAgentRequests.installed("installed \nfailed\n") == nil)
    }

    @Test("a server's help says who can read a message there, and how to keep it from them")
    func serverSendIsPrivate() {
        #expect(AgentTabs.usage(onServer: true).contains("once the agent there is at rest.\n        Other accounts here can read TEXT"))
        #expect(!AgentTabs.usage.contains("Other accounts"))
    }

    // MARK: For real

    /// The script on another machine, run in its shell, over that shell's own tmux session: turned on, it opens a tab
    /// there, waits for it, sends to it and closes it; two at once are both answered; turned off, it says so.
    @Test("live: glass on a server opens and drives tabs there, and only while it is allowed",
          .enabled(if: LiveRemoteEnvironment.isConfigured, "no test host: set GPT_SSH_TEST_HOST, _USER and a key or password"))
    func liveOnServer() async throws {
        let (transport, endpoint) = try await liveServerConnection()
        defer { Task { await transport.close() } }
        let out = "/tmp/glass-on-server-\(UUID().uuidString.prefix(8).lowercased())"
        _ = try await transport.execute("mkdir -p '\(out)/a b'")
        let settings = SettingsManager.forTest()
        try await withRig(tabs: 1) { rig in
            var alpha = ServerConfiguration(name: "alpha", host: endpoint.host, username: endpoint.username)
            alpha.tmux = true
            rig.tabs.servers = { [alpha] }
            rig.tabs.restWait = .seconds(20)
            rig.tabs.pause = { duration in
                for tab in rig.window.tabs { _ = await connectLive(tab, to: alpha, over: transport, settings: settings) }
                try? await Task.sleep(for: min(duration, .milliseconds(100)))
            }
            let tab = try #require(rig.window.addTab(MacWorkspaceTabRequest(initialPaneIntent: .ssh(serverID: alpha.id))))
            await rig.tabs.pause(.zero)
            let pane = try #require(tab.focusedPaneID)
            let terminal = try #require(tab.session(for: pane))
            for _ in 0..<200 where terminal.carriesAgentRequests != true { try await Task.sleep(for: .milliseconds(50)) }
            try #require(terminal.carriesAgentRequests == true, "on its session, tmux carrying requests")
            #expect(try await transport.execute("ls ~/.local/bin/glass 2>&1; exit 0").contains("No such"), "nothing is there before the switch is on")

            /// Types a command in the person's own terminal there; its output and status, once it has ended.
            @MainActor func run(_ command: String, _ name: String, seconds: Int = 30) async throws -> (text: String, status: String) {
                #expect(await terminal.typeForAgent(Data(("sh -c " + TerminalTmux.quoted("{ \(command); } > \(out)/\(name) 2>&1; echo $? > \(out)/\(name).status") + "\r").utf8)))
                for _ in 0..<(seconds * 5) {
                    let status = try await transport.execute("cat \(out)/\(name).status 2>/dev/null; exit 0").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !status.isEmpty { return (try await transport.execute("cat \(out)/\(name)").trimmingCharacters(in: .newlines), status) }
                    try await Task.sleep(for: .milliseconds(200))
                }
                return ("no answer", "-")
            }
            // What the person has copied in tmux there stays theirs, whatever glass tidies up.
            _ = try await transport.execute(Self.inTmux("tmux set-buffer -b mine 'copied by the person'"))
            rig.tabs.answerKept = .seconds(1)
            allow(tab, in: rig.window)
            rig.tabs.recordCoordination(of: tab, turnedOn: true)
            for _ in 0..<100 where tab.agentCommand[pane] == nil { try await Task.sleep(for: .milliseconds(50)) }
            let glass = try #require(tab.agentCommand[pane]?.path, "\(String(describing: tab.agentCommand[pane]))")
            #expect(glass == "~/.local/bin/glass")
            // The app's mark there: this run of it, and its own tmux client, which a script waiting looks for.
            let mark = try await transport.execute(Self.inTmux("tmux show-options -qv -t \(TerminalTmux.quoted(terminal.tmuxSessionName ?? "")) @glass-app; tmux list-clients -F '#{client_pid}'; exit 0"))
                .split(whereSeparator: \.isNewline).map(String.init)
            let client = mark.first?.split(separator: " ").last.map(String.init) ?? ""
            #expect(mark.first == "\(MacAgentTabs.runToken) \(client)" && mark.dropFirst().contains(client), "\(mark)")

            let listed = try await run("\(glass) list", "list")
            #expect(listed.status == "0" && listed.text == AgentTabs.output(of: AgentTabs.Reply(ok: true, workers: []), verb: .list), "\(listed)")
            let opened = try await run("cd '\(out)/a b' && \(glass) open --name build -- sh -c 'pwd; printf \"it is \\303\\251\\n\"; exec cat > got'", "open")
            try #require(opened.status == "0", "\(opened)")
            let handle = opened.text
            let worker = try #require(rig.window.tabs.first { $0.agentRole.handle == handle })
            #expect(worker.agentRole.driver == tab.workspaceID && worker.isOnServer && worker.tabLabel == "build")
            var screen = (text: "", status: "")
            for index in 0..<10 where !screen.text.contains("it is") { screen = try await run("\(glass) read \(handle)", "read\(index)") }
            #expect(screen.text.contains("\(out)/a b") && screen.text.contains("it is \u{E9}"), "\(screen)")
            let rows = try await run("\(glass) list", "rows")
            #expect(rows.text.contains(handle) && rows.text.contains("alpha"), "\(rows)")

            // Two at once, from one shell, again and again: each gets its own answer (every tenth or so on tmux 3.2 lost one).
            for round in 0..<15 {
                let both = try await run("(\(glass) read \(handle) > \(out)/one & \(glass) list > \(out)/two & wait)", "both\(round)")
                #expect(try await transport.execute("cat \(out)/one").contains("it is"))
                #expect(try await transport.execute("cat \(out)/two").contains(handle))
                try #require(both.status == "0", "round \(round)")
            }

            let elsewhere = try await run("\(glass) open --on alpha", "elsewhere")
            #expect(elsewhere == (MacAgentTabs.onServerOnly, "1"))
            // Killed as an agent's time limit does: the app's wait ends too, rather than answer nobody as the tab closes.
            var told = 0
            rig.tabs.askerLook = .seconds(1)
            rig.tabs.answerServer = { told += 1; $0.answerAgent($1, $2) }
            _ = try await run("\(glass) wait \(handle) --until exited & p=$!; sleep 2; kill -9 $p; wait", "killed")
            try await Task.sleep(for: .seconds(4))
            #expect(told == 0)
            let closed = try await run("\(glass) close \(handle)", "close")
            try await Task.sleep(for: .milliseconds(500))
            #expect(told == 1, "only the close is answered")
            #expect(closed.status == "0" && rig.fake.closed == [worker.workspaceID], "\(closed)")
            try await Task.sleep(for: .seconds(2))
            #expect(try await transport.execute(Self.inTmux("tmux list-buffers -F '#{buffer_name} #{buffer_sample}'; tmux show-options -t \(TerminalTmux.quoted(terminal.tmuxSessionName ?? "")) | grep took; exit 0"))
                    == "mine copied by the person\n", "nothing of it is left in tmux, and nothing of the person's is gone")

            var role = tab.agentRole
            role.allowsCoordination = false
            rig.window.setAgentRole(role, of: tab.workspaceID)
            rig.tabs.recordCoordination(of: tab)
            try await Task.sleep(for: .milliseconds(500))
            let off = try await run("\(glass) list", "off", seconds: 5)
            #expect(off.status == "1" && off.text.contains("Allow Coordination"), "\(off)")
            if let name = terminal.tmuxSessionName {
                _ = try await transport.execute(Self.inTmux("tmux kill-session -t \(TerminalTmux.quoted("=" + name)); exit 0"))
            }
        }
        _ = try await transport.execute("rm -rf '\(out)' ~/.local/bin/glass")
    }
}

/// The script by itself, each run in folders of its own, so all at once.
@Suite("glass on a server: the script")
struct GlassServerScriptTests {
    /// Runs the script under `shell` with a stand-in tmux whose buffers and options are files, and a stand-in app that
    /// takes the request and answers. Never a real tmux: `$TMUX` names a socket that isn't there.
    private func runScript(_ shell: String, _ words: [String], input: String? = nil, listening: String = "app1 77", inTmux: Bool = true,
                           answer: String? = "0\nab12", answerAfter: Duration = .milliseconds(250), client: String = "77",
                           quickly: Bool = false, files: [String: String] = [:]) async throws
        -> (status: Int32, out: String, error: String, request: TerminalAgentRequests.Request?, left: [String]) {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent("glass-script-\(UUID().uuidString)").resolvingSymlinksInPath()
        let state = folder.appendingPathComponent("state"), bin = folder.appendingPathComponent("bin"), work = folder.appendingPathComponent("a b")
        for each in [state, bin, work] { try manager.createDirectory(at: each, withIntermediateDirectories: true) }
        defer { try? manager.removeItem(at: folder) }
        for (name, text) in files { try text.write(to: work.appendingPathComponent(name), atomically: true, encoding: .utf8) }
        let tmux = """
            #!/bin/sh
            cd "$STATE" || exit 1
            case $1 in
            list-clients) echo "${CLIENT:-77}" ;;
            display-message) case $5 in *glass-app*) echo "$LISTENING" ;; *session_id*) echo '$3' ;; *pane_pid*) echo 50 ;; esac ;;
            load-buffer) cat > "$3" ;;
            show-buffer) [ -f "$3" ] && cat "$3" ;;
            set-buffer) printf %s "$4" > "$3"; if [ "$5" = ";" ]; then shift 5; exec "$0" "$@"; fi ;;
            # As tmux 3.2 does: one that isn't there takes the newest with it.
            delete-buffer) if [ -f "$3" ]; then rm "$3"; else rm "$(ls -t | grep -v announced | head -1)"; fi
                if [ "$4" = ";" ]; then shift 4; exec "$0" "$@"; fi ;;
            set-option) echo "$6" > announced ;;
            *) echo "unexpected: $*" >> unexpected; exit 1 ;;
            esac
            """
        // What the person has copied in tmux there, the newest there is: never the script's to touch.
        try "copied".write(to: state.appendingPathComponent("mine"), atomically: true, encoding: .utf8)
        try manager.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 3_600)], ofItemAtPath: state.appendingPathComponent("mine").path)
        let program = bin.appendingPathComponent("tmux"), script = folder.appendingPathComponent("glass")
        try tmux.write(to: program, atomically: true, encoding: .utf8)
        var source = TerminalAgentRequests.script
        if quickly {
            // Its minutes, in moments, once it is taken: not how long it waits for that.
            for (long, short) in [("[ $waited -ge 150 ]", "[ $waited -ge 2 ]"), ("pause=1 now", "pause=0.01 now"),
                                  ("$((waited % 10)) -eq 0", "0 -eq 0"), ("[ $gone -lt 60 ]", "[ $gone -lt 6 ]")] {
                #expect(source.components(separatedBy: long).count == 2, "\(long)")
                source = source.replacingOccurrences(of: long, with: short)
            }
        }
        try source.write(to: script, atomically: true, encoding: .utf8)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        let process = Process(), out = Pipe(), error = Pipe(), feed = Pipe()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = [script.path] + words
        process.currentDirectoryURL = work
        process.environment = ["PATH": bin.path + ":/usr/bin:/bin", "STATE": state.path, "LISTENING": listening, "CLIENT": client,
                               "CODEX_THREAD_ID": "t-1", "HOME": folder.path]
        if inTmux { process.environment?["TMUX"] = folder.path + "/none,1,0"; process.environment?["TMUX_PANE"] = "%0" }
        process.standardOutput = out; process.standardError = error; process.standardInput = feed
        try process.run()
        feed.fileHandleForWriting.write(Data((input ?? "").utf8))
        try feed.fileHandleForWriting.close()
        var request: TerminalAgentRequests.Request?
        for _ in 0..<500 where process.isRunning && request == nil {
            if let id = try? String(contentsOf: state.appendingPathComponent("announced"), encoding: .utf8).trimmingCharacters(in: .newlines),
               let data = try? Data(contentsOf: state.appendingPathComponent("glass-in-" + id)) {
                #expect(TerminalAgentRequests.isID(id, session: "$3"), "\(id)")
                request = TerminalAgentRequests.request(String(decoding: data, as: UTF8.self))
                try manager.removeItem(at: state.appendingPathComponent("glass-in-" + id))
                try await Task.sleep(for: answerAfter)
                if let answer {
                    // Whole at once, as tmux sets a buffer.
                    try answer.write(to: state.appendingPathComponent("glass-out-" + id), atomically: true, encoding: .utf8)
                }
            } else { try await Task.sleep(for: .milliseconds(10)) }
        }
        for _ in 0..<1_000 where process.isRunning { try await Task.sleep(for: .milliseconds(10)) }
        if process.isRunning { process.terminate(); Issue.record("the script still waits") }
        process.waitUntilExit()
        func text(_ pipe: Pipe) -> String { String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self) }
        #expect((try? String(contentsOf: state.appendingPathComponent("mine"), encoding: .utf8)) == "copied")
        let left = try manager.contentsOfDirectory(atPath: state.path).filter { $0 != "announced" && $0 != "mine" }
        return (process.terminationStatus, text(out), text(error), request, left)
    }

    @Test("the script carries its words, folder and input whole, and prints what comes back", arguments: ["/bin/sh", "/bin/dash", "/bin/zsh"])
    func scriptCarries(shell: String) async throws {
        let words = ["send", "ab12", "it's \"$HOME\"\n`x` \\n \u{E9}\u{2713}", ""]
        let sent = try await runScript(shell, words)
        #expect(sent.status == 0 && sent.out == "ab12\n" && sent.error.isEmpty && sent.left.isEmpty, "\(sent)")
        #expect(sent.request?.words == words && sent.request?.input == nil)
        #expect(sent.request?.folder.hasSuffix("/a b") == true && sent.request?.panePID == 50 && sent.request?.codexThread == "t-1")
        #expect(sent.request?.lineage.first?.contains("glass") == true && sent.request?.lineage.last == "end", "\(sent.request?.lineage ?? [])")

        let typed = try await runScript(shell, ["send", "ab12", "--no-submit", "-"], input: "one\n\ntwo\n")
        #expect(typed.request?.input == "one\n\ntwo\n" && typed.request?.words == ["send", "ab12", "--no-submit", "-"])
        let file = try await runScript(shell, ["send", "--file", "to do", "ab12"], input: "never read", files: ["to do": "from a file\n"])
        #expect(file.request?.input == "from a file\n")
        let dash = try await runScript(shell, ["send", "ab12", "a", "-", "b"], input: "never read")
        #expect(dash.status == 0 && dash.request?.input == nil, "a dash within a message is the message's")
    }

    @Test("the script's exit is the app's, its refusals on standard error", arguments: ["/bin/sh", "/bin/dash", "/bin/zsh"])
    func scriptExits(shell: String) async throws {
        for status in [Int32(3), 4] {
            let ended = try await runScript(shell, ["wait", "ab12"], answer: "\(status)\nab12: exited")
            #expect(ended.status == status && ended.out == "ab12: exited\n" && ended.error.isEmpty, "\(ended)")
        }
        let refused = try await runScript(shell, ["list"], answer: "1\nNot allowed.\nTurn it on.")
        #expect(refused.status == 1 && refused.out.isEmpty && refused.error == "Not allowed.\nTurn it on.\n")
        #expect(try await runScript(shell, ["list"], answer: "0\n").out.isEmpty)
        let garbled = try await runScript(shell, ["list"], answer: "$(id)\nx")
        #expect(garbled.status == 1 && garbled.error.contains("couldn't read"))

        let off = try await runScript(shell, ["list"], listening: "")
        #expect(off.status == 1 && off.request == nil && off.error.contains("Allow Coordination"), "\(off)")
        let outside = try await runScript(shell, ["list"], inTmux: false)
        #expect(outside.status == 1 && outside.request == nil && outside.error.contains("tmux"))
        let missing = try await runScript(shell, ["send", "ab12", "--file", "nope"])
        #expect(missing.status == 1 && missing.request == nil && missing.error.contains("can't read nope"))
    }

    /// The app quit and never came back: `@glass-app` still says what it said, and the script waited for good.
    @Test("a script stops waiting once the app's own client has been gone a while, not while it is there",
          arguments: ["/bin/sh", "/bin/dash", "/bin/zsh"])
    func scriptGivesUp(shell: String) async throws {
        let gone = try await runScript(shell, ["wait", "ab12"], answer: nil, client: "78", quickly: true)
        #expect(gone.status == 1 && gone.error.contains("hasn't been connected") && gone.left.isEmpty, "\(gone)")
        let there = try await runScript(shell, ["wait", "ab12"], answer: "0\ndone", answerAfter: .seconds(1), quickly: true)
        #expect(there.status == 0 && there.out == "done\n", "\(there)")
    }

    /// A request is what someone wants now: one whose script was killed before it was taken isn't done hours later.
    @Test("a request is taken once, and an old one is thrown away; a script is told from one that has gone")
    func takeCommand() async throws {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent("glass-take-\(UUID().uuidString)")
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: folder) }
        let program = folder.appendingPathComponent("tmux")
        try "copied".write(to: folder.appendingPathComponent("mine"), atomically: true, encoding: .utf8)
        try """
            #!/bin/sh
            cd "$(dirname "$0")" || exit 1
            case $1 in
            # Its script killed just as it was read: the buffer goes with it.
            show-buffer) cat "$3" 2>/dev/null; if [ -f vanishing ] && [ -f "@glass-took-${3#glass-in-}" ]; then rm "$3" vanishing; fi ;;
            set-buffer) printf %s "$4" > "$3"; shift 5; exec "$0" "$@" ;;
            delete-buffer) if [ -f "$3" ]; then rm "$3"; else rm mine; fi ;;
            set-option)
                [ "$2 $3 $4" = '-o -t $3:' ] && { [ ! -f "$5" ] && : > "$5"; exit; }
                [ "$2 $3 $4" = '-u -t $3:' ] && { rm "$5"; exit; } ;;
            esac
            """.write(to: program, atomically: true, encoding: .utf8)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        func run(_ command: String) throws -> String {
            let process = Process(), out = Pipe()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", command]
            process.environment = ["PATH": folder.path + ":/usr/bin:/bin"]
            process.standardOutput = out
            try process.run()
            process.waitUntilExit()
            return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        }
        let now = Int(Date().timeIntervalSince1970)
        for (made, taken) in [(now, "words"), (now - 120, "words"), (now - 200, ""), (now - 90_000, "")] {
            let id = "3-70-\(made)"
            try "words".write(to: folder.appendingPathComponent("glass-in-" + id), atomically: true, encoding: .utf8)
            #expect(try run(TerminalAgentRequests.takeCommand(id)) == taken, "\(now - made) seconds old")
            #expect(try run(TerminalAgentRequests.takeCommand(id)) == "", "once")
            #expect(try run(TerminalAgentRequests.forgetCommand(id)) == "")
            #expect(Set(try manager.contentsOfDirectory(atPath: folder.path)) == ["tmux", "mine"])
            // Another of the person's Macs is taking it.
            for name in ["glass-in-" + id, "@glass-took-" + id] { try "words".write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8) }
            #expect(try run(TerminalAgentRequests.takeCommand(id)) == "")
            for name in ["glass-in-" + id, "@glass-took-" + id] { try manager.removeItem(at: folder.appendingPathComponent(name)) }
        }
        for name in ["glass-in-3-70-\(now)", "vanishing"] { try "words".write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8) }
        #expect(try run(TerminalAgentRequests.takeCommand("3-70-\(now)")) == "words")
        #expect(Set(try manager.contentsOfDirectory(atPath: folder.path)) == ["tmux", "mine"], "what the person copied is still there")
        #expect(try run(TerminalAgentRequests.aliveCommand("3-\(getpid())-1")) == "there\n")
        let ended = Process()
        ended.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try ended.run()
        ended.waitUntilExit()
        #expect(try run(TerminalAgentRequests.aliveCommand("3-\(ended.processIdentifier)-1")) == "gone\n")
    }
}
#endif
