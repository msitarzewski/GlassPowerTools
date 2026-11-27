//
//  TerminalRemoteShellSessionTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  The folder a local tab's ssh shell is in on the server (2026-11-27): 0.4.652 opened the server's home folder, not
//  where the shell was. The server lists its SSH sessions; which one is the tab's, and its folder. The listings here
//  have the shape the test VM's printed (Ubuntu, tmux 3.6), with neutral values.
//

import Foundation
import Testing
@testable import GlassTerminal

@Suite("Which shell on the server is a local tab's, and its folder")
struct TerminalRemoteShellSessionTests {
    private typealias Shells = TerminalRemoteShellSession

    /// A `session` line as the script prints it.
    private func line(_ shell: Int, started: Int, port: Int, terminal: String = "/dev/pts/0",
                      foreground: String = "bash", from: String = "shell", folder: String) -> String {
        "session\t\(shell)\t\(started)\t192.0.2.2 \(port) 192.0.2.6 22\t\(terminal)\t\(foreground)\t\(from)\t\(folder)"
    }

    private func listing(now: Int = 1_000_000, user: String = "casey", _ lines: [String]) -> String {
        (["now \(now)", "user \(user)"] + lines + ["end"]).joined(separator: "\n") + "\n"
    }

    /// Four sessions as the VM had them: straight to it, through a ProxyCommand, then two on one shared connection.
    private var four: String {
        listing([
            line(5532, started: 1_000_000 - 27, port: 51436, folder: "/srv/a"),
            line(5670, started: 1_000_000 - 21, port: 51883, terminal: "/dev/pts/1", folder: "/srv/b"),
            line(5864, started: 1_000_000 - 12, port: 52401, terminal: "/dev/pts/2", folder: "/srv/c"),
            line(5961, started: 1_000_000 - 4, port: 52401, terminal: "/dev/pts/3", folder: "/srv/d"),
        ])
    }

    /// This Mac's clock as the server read its own: the two agree unless a test says otherwise.
    private let askedAt = Date(timeIntervalSince1970: 1_000_000)

    private func folder(_ output: String, _ clue: Shells.Clue, askedAt: Date? = nil) throws -> String {
        let listing = try Shells.listing(from: output, machine: "alpha")
        let session = try Shells.session(in: listing, for: clue, askedAt: askedAt ?? self.askedAt, machine: "alpha")
        return try Shells.folder(of: session, machine: "alpha")
    }

    private func started(_ secondsBefore: TimeInterval) -> Date {
        Date(timeIntervalSince1970: 1_000_000 - secondsBefore)
    }

    @Test("a session is read whole: its shell, start, client port, terminal, foreground program and folder")
    func reading() throws {
        let listing = try Shells.listing(from: four, machine: "alpha")
        #expect(listing.now == 1_000_000)
        #expect(listing.user == "casey")
        #expect(listing.sessions.count == 4)
        #expect(listing.sessions.first == Shells.Session(shell: 5532, startedAt: 1_000_000 - 27, clientPort: 51436,
                                                         terminal: "/dev/pts/0", foreground: "bash",
                                                         folder: .path("/srv/a")))
    }

    @Test("ssh straight to the server: its connection's port here is the session's client port there")
    func byPort() throws {
        // A start time that would pick another session: the port decides.
        #expect(try folder(four, .init(program: "ssh", startedAt: started(4), localPorts: [51436])) == "/srv/a")
        #expect(try folder(four, .init(program: "ssh", localPorts: [51883])) == "/srv/b")
    }

    @Test("through a ProxyCommand, with no connection of its own: the session that started when it did")
    func byTime() throws {
        #expect(try folder(four, .init(program: "ssh", startedAt: started(20))) == "/srv/b")
        // The second session on a shared connection has no connection of its own either.
        #expect(try folder(four, .init(program: "ssh", startedAt: started(4.5))) == "/srv/d")
    }

    @Test("sessions on one shared connection share its port: when each started tells them apart")
    func sharedConnection() throws {
        #expect(try folder(four, .init(program: "ssh", startedAt: started(13), localPorts: [52401])) == "/srv/c")
        #expect(try folder(four, .init(program: "ssh", startedAt: started(4), localPorts: [52401])) == "/srv/d")
    }

    @Test("a port nothing on the server has, as when a router changed it on the way: when it started decides")
    func portChangedOnTheWay() throws {
        #expect(try folder(four, .init(program: "ssh", startedAt: started(27), localPorts: [61000])) == "/srv/a")
    }

    @Test("a server clock days behind this Mac's: what it says it is now puts its start times right")
    func skewedClock() throws {
        let behind = 4 * 86_400
        let output = listing(now: 1_000_000 - behind, [
            line(5532, started: 1_000_000 - behind - 27, port: 51436, folder: "/srv/a"),
            line(5670, started: 1_000_000 - behind - 21, port: 51883, folder: "/srv/b"),
        ])
        #expect(try folder(output, .init(program: "ssh", startedAt: started(21))) == "/srv/b")
    }

    @Test("two sessions that started too close together to tell apart: neither is guessed")
    func tooClose() {
        let output = listing([
            line(10, started: 1_000_000 - 10, port: 40001, folder: "/srv/a"),
            line(11, started: 1_000_000 - 9, port: 40002, folder: "/srv/b"),
        ])
        #expect(throws: Shells.Failure(.ambiguous, on: "alpha")) {
            try folder(output, .init(program: "ssh", startedAt: started(9.5)))
        }
    }

    @Test("no session started near when this tab's ssh did, or nothing to tell by: none is guessed")
    func noneNear() {
        #expect(throws: Shells.Failure(.notFound, on: "alpha")) {
            try folder(four, .init(program: "ssh", startedAt: started(600)))
        }
        #expect(throws: Shells.Failure(.notFound, on: "alpha")) {
            try folder(listing([]), .init(program: "ssh", startedAt: started(5)))
        }
        #expect(throws: Shells.Failure(.ambiguous, on: "alpha")) {
            try folder(four, .init(program: "ssh"))
        }
    }

    @Test("a tab signed in as another account than the Editor: its shells can't be seen, and that is said")
    func otherAccount() throws {
        #expect(throws: Shells.Failure(.otherAccount(tab: "root", editor: "casey"), on: "alpha")) {
            try folder(four, .init(program: "ssh", startedAt: started(27), localPorts: [51436], user: "root"))
        }
        #expect(try folder(four, .init(program: "ssh", localPorts: [51436], user: "casey")) == "/srv/a")
        // root sees every account's.
        #expect(try folder(listing(user: "root", [line(5532, started: 1_000_000 - 27, port: 51436, folder: "/srv/a")]),
                           .init(program: "ssh", localPorts: [51436], user: "casey")) == "/srv/a")
    }

    @Test("tmux on the server: the folder its pane is in; tmux silent, or a folder since deleted, said as such")
    func whereTheFolderCameFrom() throws {
        let tmux = listing([line(7, started: 1_000_000 - 30, port: 40001, foreground: "tmux: client", from: "tmux",
                                 folder: "/srv/in tmux")])
        #expect(try folder(tmux, .init(program: "ssh", localPorts: [40001])) == "/srv/in tmux")

        let silent = listing([line(7, started: 1_000_000 - 30, port: 40001, foreground: "tmux: client",
                                   from: "tmux-silent", folder: "")])
        #expect(throws: Shells.Failure(.tmuxSilent, on: "alpha")) {
            try folder(silent, .init(program: "ssh", localPorts: [40001]))
        }

        let gone = listing([line(7, started: 1_000_000 - 30, port: 40001, from: "gone", folder: "/srv/old (deleted)")])
        #expect(throws: Shells.Failure(.gone("/srv/old"), on: "alpha")) {
            try folder(gone, .init(program: "ssh", localPorts: [40001]))
        }

        // The foreground program's folder unreadable: another account's (`sudo -s`).
        let unreadable = listing([line(7, started: 1_000_000 - 30, port: 40001, foreground: "bash", folder: "")])
        #expect(throws: Shells.Failure(.unknownFolder, on: "alpha")) {
            try folder(unreadable, .init(program: "ssh", localPorts: [40001]))
        }
    }

    @Test("a folder whose name holds a tab is the rest of the line")
    func tabInAName() throws {
        let output = listing([line(7, started: 1_000_000 - 30, port: 40001, folder: "/srv/a\tb")])
        #expect(try folder(output, .init(program: "ssh", localPorts: [40001])) == "/srv/a\tb")
    }

    @Test("an answer cut short, a server without /proc, and lines not as written")
    func untrustedAnswers() throws {
        let cut = "now 1000000\nuser casey\n" + line(7, started: 1_000_000, port: 40001, folder: "/srv/a")
        #expect(throws: Shells.Failure(.noAnswer, on: "alpha")) { try Shells.listing(from: cut, machine: "alpha") }
        #expect(throws: Shells.Failure(.noAnswer, on: "alpha")) { try Shells.listing(from: "", machine: "alpha") }
        #expect(throws: Shells.Failure(.notLinux, on: "alpha")) {
            try Shells.listing(from: "now 1000000\nuser casey\nno-proc\n", machine: "alpha")
        }
        let garbled = listing([
            "session\tnot-a-number\t1\t192.0.2.2 40001 192.0.2.6 22\t/dev/pts/0\tbash\tshell\t/srv/a",
            "session\t7\t1",
            line(8, started: 1, port: 40001, from: "elsewhere", folder: "/srv/a"),
            line(9, started: 1, port: 40002, folder: "relative/path"),
            "a line from someone's .bashrc",
        ])
        let sessions = try Shells.listing(from: garbled, machine: "alpha").sessions
        #expect(sessions.map(\.shell) == [9])
        #expect(sessions.first?.folder == .unknown, "a relative path was taken for a folder")
    }

    @Test("what the server runs: the script, in single quotes a login shell of any kind passes to sh")
    func theCommandLine() {
        let line = Shells.commandLine
        #expect(line.hasPrefix("sh -c '"))
        #expect(line.hasSuffix("'"))
        #expect(Shells.script.contains("SSH_CONNECTION"))
        #expect(Shells.script.contains("'#{pane_current_path}'"))
        #expect(line.contains(#"'\''#{pane_current_path}'\''"#), "the script's own quotes weren't escaped")
        #expect(!Shells.script.hasPrefix(" "), "the script kept the Swift source's indentation")
    }

    @Test("asked through a connection: the command line run once, its answer read, the clocks compared")
    @MainActor func askedThroughAConnection() async throws {
        var asked: [String] = []
        let output = listing(now: Int(Date().timeIntervalSince1970), [
            line(5532, started: Int(Date().timeIntervalSince1970) - 30, port: 51436, folder: "/srv/a"),
        ])
        let found = try await Shells.folder(for: .init(program: "ssh", localPorts: [51436]), on: "alpha") { line, limit in
            asked.append(line)
            #expect(limit == .seconds(20))
            return (0, Data(output.utf8))
        }
        #expect(found == "/srv/a")
        #expect(asked == [Shells.commandLine])

        await #expect(throws: Shells.Failure(.noAnswer, on: "alpha")) {
            try await Shells.folder(for: .init(program: "ssh", localPorts: [51436]), on: "alpha") { _, _ in
                (127, Data())
            }
        }
    }

    @Test("mosh: its shells on the server can't be told apart, so the server isn't asked")
    @MainActor func mosh() async {
        var asked = false
        await #expect(throws: Shells.Failure(.mosh, on: "alpha")) {
            try await Shells.folder(for: .init(program: "mosh"), on: "alpha") { _, _ in
                asked = true
                return (0, Data())
            }
        }
        #expect(!asked)
    }

    @Test("what each failure says names the machine, and the account where accounts differ")
    func words() {
        #expect(Shells.Failure(.notFound, on: "alpha").errorDescription == "No shell on alpha came from this tab.")
        #expect(Shells.Failure(.otherAccount(tab: "root", editor: "casey"), on: "alpha").errorDescription
                == "This tab is signed in to alpha as root, and the Editor signs in as casey, which can’t see that account’s shells.")
        #expect(Shells.Failure(.gone("/srv/old"), on: "alpha").errorDescription
                == "This tab’s folder on alpha, “/srv/old”, no longer exists.")
    }
}
