import Foundation
import Testing
@testable import GlassTerminal
@testable import GlassTerminalEmulator

/// A terminal session kept in tmux attaches as a control-mode client where the host's tmux can have
/// one (D83, 2026-10-19): its attach line, what tmux sends back, and what it types, through the
/// session's own write queue — the wiring the live tests leave out.
@MainActor
@Suite("A terminal in tmux as a control-mode client")
struct TerminalTmuxControlSessionTests {
    @MainActor private final class Writes {
        var text = ""
        func receive(_ data: Data) { text += String(decoding: data, as: UTF8.self) }
        func take() -> String { defer { text = "" }; return text }
    }

    private func session(version: String, writes: Writes) -> TerminalSession {
        var server = ServerConfiguration(name: "alpha", host: "192.0.2.10", username: "ann")
        server.tmux = true
        let session = TerminalSession(server: server, terminalWriteSink: { writes.receive($0) })
        session.tmuxCommandRunner = { command in
            command == TerminalTmux.versionCommand ? version : command == TerminalTmux.listCommand ? "work\t0\t1\t0\n" : ""
        }
        // A name given, as Active gives one: attached without a claim.
        session.tmuxSessionName = "work"
        return session
    }

    private func reply(_ number: Int, _ lines: [String] = []) -> String {
        (["%begin 1700000000 \(number) 1"] + lines + ["%end 1700000000 \(number) 1"]).map { $0 + "\r\n" }.joined()
    }

    /// 2026-12-27: a tmux with no room for more clients turned away 23 of the headset's 24 terminals. Each one's shell
    /// ended with its attach, was taken for an `exit`, and closed without a word; the sessions were all still running.
    @Test("tmux turns a terminal away: it stays, says so and reconnects; it goes only when its session has ended")
    func turnedAway() async {
        let complete = "__glass_tmux_list_complete__\n"
        let row = "work\t0\t1\t0\n"
        // What the machine lists once the shell has ended, in turn (the last again), and whether the terminal stays.
        let cases: [(String, [String], Bool)] = [
            ("still running", [row + complete], true),
            ("tmux wouldn't say", ["__glass_tmux_failed__\n"], true),
            ("a list cut short", ["other\t0\t1\t0\n"], true),
            ("no server, then one after all", [complete, row + complete], true),
            ("no server, twice", [complete], false),
            ("ended", ["other\t0\t1\t0\n" + complete], false),
        ]
        for (what, answers, stays) in cases {
            let writes = Writes()
            let session = session(version: "tmux 3.8a\n", writes: writes)
            session.tmuxNoServerRecheck = .zero
            var told: [TerminalTmux.EndedReason] = []
            session.tmuxSessionGone = { told.append($0) }
            session.state = .connected
            await session.waitForTmuxAttach()
            var left = answers
            session.tmuxCommandRunner = { command in
                command == TerminalTmux.listCommand ? (left.count > 1 ? left.removeFirst() : left[0]) : ""
            }
            // As a full tmux 3.8a sent it to a -CC client (the macOS 26 VM): no start marker before it.
            session.feedTerminalData(Data("%exit server exited unexpectedly\r\n\u{1B}\\".utf8))
            session.handleCleanRemoteExit()
            await session.waitForTmuxAttach()
            #expect(session.closeWindowNonce == (stays ? 0 : 1), "\(what)")
            #expect(session.shellEnded == !stays && told.isEmpty == stays, "\(what): \(told)")
            if stays {
                #expect(session.state == .error(TerminalSession.tmuxRefusedMessage(machine: "alpha")), "\(what)")
                #expect(session.connectionNotice?.title == "Couldn't Open in tmux" && session.connectsOnShow, "\(what)")
            }
        }
    }

    @Test("once tmux has put it on its session, a shell that ends is an exit: the terminal closes, nothing asked")
    func endsAfterAttaching() async {
        let session = session(version: "tmux 3.8a\n", writes: Writes())
        session.state = .connected
        await session.waitForTmuxAttach()
        session.feedTerminalData(Data("\u{1B}P1000p%session-changed $1 work\r\n%exit\r\n\u{1B}\\".utf8))
        session.handleCleanRemoteExit()
        #expect(session.shellEnded && session.closeWindowNonce == 1 && session.state == .disconnected)
    }

    @Test("a new terminal turned away before its session was made: Reconnect makes it, rather than finding it gone")
    func newTerminalTurnedAway() async {
        let writes = Writes()
        let session = session(version: "tmux 3.8a\n", writes: writes)
        session.tmuxSessionName = nil
        session.tmuxNoServerRecheck = .zero
        var claims = 0
        let answer = session.tmuxCommandRunner
        session.tmuxCommandRunner = { command in
            if command.contains("new-session -d") { claims += 1; return "__glass_tmux_failed__\n" }
            return command == TerminalTmux.listCommand ? "__glass_tmux_list_complete__\n" : try await answer?(command) ?? ""
        }
        session.state = .connected
        await session.waitForTmuxAttach()
        let name = session.tmuxSessionName
        session.handleCleanRemoteExit()
        await session.waitForTmuxAttach()
        #expect(session.closeWindowNonce == 0 && session.connectionNotice?.title == "Couldn't Open in tmux")
        let before = claims
        session.state = .connected
        await session.waitForTmuxAttach()
        #expect(claims == before + 1 && session.tmuxSessionName == name && session.closeWindowNonce == 0)
    }

    @Test("tmux 3.2 or later: -CC, sized and asked for the pane once tmux starts, keystrokes as send-keys")
    func controlClient() async {
        let writes = Writes()
        let session = session(version: "tmux 3.6\n", writes: writes)
        session.state = .connected
        await session.waitForTmuxAttach()
        await session.waitUntilTerminalWritesComplete()
        #expect(writes.take() == " command -v tmux >/dev/null && exec tmux -u -CC attach-session -t '=work'\n")
        #expect(session.terminalHostModel.isTmuxControlClient)

        // Typed before tmux has started: held, not typed at the shell tmux replaces.
        session.sendTerminalData(Data("ls\r".utf8))
        await session.waitUntilTerminalWritesComplete()
        #expect(writes.take().isEmpty)

        session.feedTerminalData(Data("\u{1B}P1000p%session-changed $1 work\r\n".utf8))
        await session.waitUntilTerminalWritesComplete()
        #expect(writes.take().hasPrefix("refresh-client -C 120,40\nrefresh-client -f pause-after=30\nset-option -wq scroll-on-clear off\ndisplay-message -p"),
                "the session's own size")

        session.feedTerminalData(Data((reply(1) + reply(2) + reply(20) + reply(3, ["%3 @1"])).utf8))
        await session.waitUntilTerminalWritesComplete()
        #expect(writes.take().hasPrefix("capture-pane"))
        session.feedTerminalData(Data((reply(4) + reply(5, ["$ "]) + reply(6, ["$ "]) + reply(7)
                                       + reply(8, ["0,0,0,2,0,0,23,1,0,0,0,1,0,0,0,0,0,0,80,24,0"]) + reply(9)).utf8))
        await session.waitUntilTerminalWritesComplete()
        #expect(writes.take() == "send-keys -l -t %3 -- 'ls'\nsend-keys -H -t %3 0d\n", "what was held, to the pane")

        session.sendTerminalData(Data("q".utf8))
        // A resize's steps: held while they come, then the last once (2026-11-21). Each size tmux is
        // given makes Claude Code print its conversation again.
        session.updateTerminalGeometry(rows: 30, columns: 90)
        session.updateTerminalGeometry(rows: 30, columns: 95)
        session.updateTerminalGeometry(rows: 30, columns: 100)
        await session.waitUntilTerminalWritesComplete()
        #expect(writes.take() == "send-keys -l -t %3 -- 'q'\n", "no size while the resize goes on")
        await session.tmuxResizeHold.waitUntilHandedOn()
        await session.waitUntilTerminalWritesComplete()
        #expect(writes.take() == "refresh-client -C 100,30\n", "the last size, once")
        #expect(session.scrollTmux(deltaY: 3, precise: false) == false, "the terminal's own history scrolls")
        #expect(session.tmuxFindTarget == nil, "and is what Find searches")

        session.state = .reconnecting
        #expect(!session.terminalHostModel.isTmuxControlClient, "a connection's client ends with it")
        session.state = .disconnected
    }

    @Test("tmux older than 3.2 attaches the ordinary way")
    func olderTmux() async {
        let writes = Writes()
        let session = session(version: "tmux 3.1c\n", writes: writes)
        session.state = .connected
        await session.waitForTmuxAttach()
        await session.waitUntilTerminalWritesComplete()
        #expect(writes.take() == " command -v tmux >/dev/null && exec tmux -u attach-session -t '=work'\n")
        #expect(!session.terminalHostModel.isTmuxControlClient)
        session.sendTerminalData(Data("ls\r".utf8))
        await session.waitUntilTerminalWritesComplete()
        #expect(writes.take() == "ls\r", "typed at the terminal as always")
        session.state = .disconnected
    }
}
