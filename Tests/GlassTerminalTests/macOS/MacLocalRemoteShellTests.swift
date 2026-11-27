#if os(macOS)
import Foundation
import Testing
import GlassTerminalEmulator
@testable import GlassTerminal

/// A local tab running ssh (2026-11-26): Open Folder in Editor there asked for the folder on this Mac that ssh was
/// started in, which tmux reports for the pane, and brought forward the Editor window holding it instead of anything
/// on the server. The pane now tells, and the machine says where its shell is (2026-11-27).
@Suite("A local tab whose shell is on another machine")
struct MacLocalRemoteShellTests {
    /// What the check asked, and on which thread.
    nonisolated final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var _asked: [String] = []
        private var _onMainThread: [Bool] = []
        var asked: [String] { lock.withLock { _asked } }
        var onMainThread: [Bool] { lock.withLock { _onMainThread } }
        func record(_ what: String) {
            let onMain = Thread.isMainThread
            lock.withLock {
                _asked.append(what)
                _onMainThread.append(onMain)
            }
        }
    }

    /// A tmux whose pane runs `program` with shell 4242, a terminal whose foreground program is process 5151 with
    /// `arguments`, an ssh configuration that turns `alias` into `hostName` on `port` as `user`, and a process 5151
    /// that started at `started` holding `connections`.
    private func lookups(program: String?, arguments: [String]?, alias: String = "alpha", hostName: String? = nil,
                         port: UInt16 = 22, user: String = "casey", started: Date? = nil,
                         connections: [TerminalProcessTable.Connection] = [],
                         asked: Asked = Asked()) -> MacLocalShellFolder.ProgramLookups {
        MacLocalShellFolder.ProgramLookups(
            tmuxForeground: { session in
                asked.record("tmux \(session)")
                return (program, 4242)
            },
            foreground: { shell in
                asked.record("process \(shell)")
                return arguments.map { .init(process: 5151, arguments: $0) }
            },
            configuration: { destination in
                asked.record("ssh -G \(destination)")
                return .init(hostName: destination == alias ? (hostName ?? destination) : destination, user: user,
                             port: port)
            },
            process: { process in
                asked.record("facts \(process)")
                return (started, connections)
            }
        )
    }

    @Test("ssh in a tmux pane: the machine it names and the host name ssh resolves, off the main thread")
    func sshInTmux() async {
        let asked = Asked()
        let remote = await MacLocalShellFolder.remoteShell(
            tmuxSession: "glass-3", shellIsRunning: true, plainForeground: { nil },
            lookups: lookups(program: "ssh", arguments: ["ssh", "-o", "ProxyCommand=sleep 600", "-p", "2222", "me@alpha"],
                             hostName: "192.0.2.7", asked: asked)
        )
        #expect(remote == .init(program: "ssh", destination: "alpha", hostName: "192.0.2.7", process: 5151, user: "casey"))
        #expect(remote?.names == ["alpha", "192.0.2.7"])
        #expect(asked.asked == ["tmux glass-3", "process 4242", "ssh -G alpha", "facts 5151"])
        #expect(asked.onMainThread.allSatisfy { !$0 }, "tmux and ssh ran on the main thread")
    }

    @Test("a shell, or any other program, in the pane is here: nothing more is asked")
    func shellHere() async {
        for program in ["zsh", "vim", "node", "scp"] {
            let asked = Asked()
            let remote = await MacLocalShellFolder.remoteShell(
                tmuxSession: "glass-3", shellIsRunning: true, plainForeground: { nil },
                lookups: lookups(program: program, arguments: [program, "something"], asked: asked)
            )
            #expect(remote == nil, "\(program)")
            #expect(asked.asked == ["tmux glass-3"], "\(program)")
        }
    }

    @Test("ssh in a plain shell, outside tmux, is told by the terminal's foreground program")
    func sshOutsideTmux() async {
        let remote = await MacLocalShellFolder.remoteShell(
            tmuxSession: nil, shellIsRunning: true, plainForeground: { .init(process: 777, arguments: ["ssh", "alpha"]) },
            lookups: lookups(program: nil, arguments: nil)
        )
        #expect(remote == .init(program: "ssh", destination: "alpha", process: 777, user: "casey"))
        let idle = await MacLocalShellFolder.remoteShell(
            tmuxSession: nil, shellIsRunning: true, plainForeground: { .init(process: 776, arguments: ["-zsh"]) },
            lookups: lookups(program: nil, arguments: nil)
        )
        #expect(idle == nil)
        let exited = await MacLocalShellFolder.remoteShell(
            tmuxSession: nil, shellIsRunning: false, plainForeground: { .init(process: 777, arguments: ["ssh", "alpha"]) },
            lookups: lookups(program: nil, arguments: nil)
        )
        #expect(exited == nil, "an exited shell's last program is not running")
    }

    @Test("mosh is on another machine too, though its client names none")
    func mosh() async throws {
        let remote = await MacLocalShellFolder.remoteShell(
            tmuxSession: "glass-3", shellIsRunning: true, plainForeground: { nil },
            lookups: lookups(program: "mosh-client", arguments: ["mosh-client", "-#", "alpha", "|", "192.0.2.7", "60001"])
        )
        #expect(remote == .init(program: "mosh", destination: nil, process: 5151))
        let problem = MacLocalShellFolder.problem(for: try #require(remote), machine: nil)
        #expect(problem.title == "This Tab Is on Another Machine")
        #expect(problem.offer == nil)
    }

    @Test("what tells the server which shell is this tab's: when ssh started, its connection to ssh's port, its account")
    func theClue() async throws {
        let started = Date(timeIntervalSince1970: 1_000_000)
        let remote = try #require(await MacLocalShellFolder.remoteShell(
            tmuxSession: "glass-3", shellIsRunning: true, plainForeground: { nil },
            lookups: lookups(program: "ssh", arguments: ["ssh", "-p", "2222", "alpha"], port: 2222, user: "casey",
                             started: started,
                             connections: [.init(localPort: 51436, remotePort: 2222),
                                           // A port forward's connection, to the service it forwards to.
                                           .init(localPort: 51437, remotePort: 8080)])
        ))
        #expect(remote.clue == .init(program: "ssh", process: 5151, startedAt: started, localPorts: [51436],
                                     user: "casey"))
    }

    @Test("what Open Folder Here says: Finder can't, the Editor can when the machine is in the library")
    func whatItSays() {
        let server = UUID()
        let remote = MacLocalShellFolder.RemoteShell(program: "ssh", destination: "alpha", process: 5151,
                                                     localPorts: [51436])
        let known = MacLocalShellFolder.problem(for: remote, machine: (name: "Alpha", serverID: server))
        #expect(known.title == "This Tab Is Connected to Alpha")
        #expect(known.message == "This tab is running ssh, so its folder is on Alpha, where Finder can’t open it.")
        #expect(known.offer == .init(title: "Open the Folder in Editor", serverID: server, clue: remote.clue))

        let unknown = MacLocalShellFolder.problem(for: remote, machine: nil)
        #expect(unknown.title == "This Tab Is Connected to alpha")
        #expect(unknown.message.hasSuffix("Add alpha to your library to open its files in the Editor."))
        #expect(unknown.offer == nil)
    }
}
#endif
