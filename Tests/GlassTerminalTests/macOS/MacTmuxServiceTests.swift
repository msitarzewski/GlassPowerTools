#if os(macOS)
import Foundation
import os
import Testing
@testable import GlassTerminal

/// This Mac's tmux server under launchd (2026-10-12): a Force Quit of an app started inside a
/// session ended every local terminal, since a server an app starts is that app's to end.
@Suite("Local tmux under launchd", .serialized)
nonisolated struct MacTmuxServiceTests {
    static let host = "/Users/alpha/Library/Application Support/Glass Power Tools/Terminal Host.noindex/host-0123456789ab/"
        + "Glass Power Tools Terminal Host.app/Contents/MacOS/Glass Power Tools Terminal Host"

    @Test("the job runs the terminal host app as the host of tmux, at a terminal's priority, with the pane's environment less launchd's own")
    func job() throws {
        let job = MacTmuxService.job(host: Self.host, tmux: "/opt/homebrew/bin/tmux",
                                     environment: ["PATH": "/opt/homebrew/bin:/usr/bin", "LANG": "en_US.UTF-8",
                                                   "SSH_AUTH_SOCK": "/private/tmp/stale", "TMPDIR": "/var/folders/stale"])
        #expect(job["Label"] as? String == "com.glasspowertools.tmux")
        #expect(job["ProgramArguments"] as? [String] == [Self.host, "--tmux-host", "/opt/homebrew/bin/tmux"],
                "the host app, known to macOS as Glass Power Tools, so a terminal's programs answer to it")
        #expect(job["EnvironmentVariables"] as? [String: String] == ["PATH": "/opt/homebrew/bin:/usr/bin", "LANG": "en_US.UTF-8"],
                "the agent socket and temporary folder are launchd's, current for this login")
        #expect(job["ProcessType"] as? String == "Interactive" && job["KeepAlive"] as? Bool == false)
        #expect(job["RunAtLoad"] as? Bool == true && job["AbandonProcessGroup"] as? Bool == true)
        #expect(MacTmuxService.jobURL()?.path.contains("/Library/LaunchAgents/") == false, "no login item")
        let test = MacTmuxService.job(label: "t", host: "/h", tmux: "/t", environment: [:], serverArguments: ["-S", "/tmp/s"])
        #expect(test["ProgramArguments"] as? [String] == ["/h", "--tmux-host", "/t", "-S", "/tmp/s"])
        #expect(MacTmuxHostCopy.helper(of: .main) == nil, "a test runner is no app: it never hosts this Mac's tmux")
    }

    private final class Calls: @unchecked Sendable {
        let lock = NSLock()
        var list: [[String]] = []
        var serverAnswersAfter = Int.max
        /// tmux never says (its server busy past the time limit).
        var unanswered = false
        var bootstrapFails = false
        func run(_ executable: String, _ arguments: [String]) -> String? {
            lock.withLock {
                list.append([executable] + arguments)
                if arguments.first == "bootstrap" { return bootstrapFails ? nil : "" }
                return nil
            }
        }
        /// tmux's own answer, as `MacTmuxService.askServer` gives it.
        func ask(_ tmux: String, _ serverArguments: [String], _ environment: [String: String]) -> MacTmuxService.ServerState {
            lock.withLock {
                list.append([tmux] + serverArguments + ["-N", "list-sessions"])
                if unanswered { return .unanswered }
                serverAnswersAfter -= 1
                return serverAnswersAfter < 0 ? .running : .absent
            }
        }
    }

    /// No socket takes a connection: every check asks tmux.
    private static let refused: @Sendable (String) -> Bool = { _ in false }

    @Test("a running server is left alone; none is started under launchd, which is asked to drop a stale job first")
    func ensure() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gpt-tmuxjob-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: folder) }
        let jobURL = folder.appendingPathComponent("job.plist")

        let running = Calls()
        running.serverAnswersAfter = 0
        #expect(MacTmuxService.ensureServer(host: Self.host, tmux: "tmux", environment: [:], jobURL: jobURL, connects: Self.refused, ask: running.ask, run: running.run, wait: { _ in }) == .alreadyRunning)
        #expect(running.list == [["tmux", "-N", "list-sessions"]])
        #expect(!FileManager.default.fileExists(atPath: jobURL.path), "nothing written")

        let starting = Calls()
        starting.serverAnswersAfter = 3
        #expect(MacTmuxService.ensureServer(host: Self.host, tmux: "tmux", environment: ["LANG": "C"], jobURL: jobURL, connects: Self.refused, ask: starting.ask, run: starting.run, wait: { _ in }) == .started)
        let launchctl = starting.list.filter { $0.first == "/bin/launchctl" }.map { Array($0.dropFirst()) }
        #expect(launchctl.map(\.first) == ["bootout", "bootstrap"], "out first, so the new environment runs")
        #expect(launchctl.last?.last == jobURL.path)
        let written = try #require(NSDictionary(contentsOf: jobURL) as? [String: Any])
        #expect(written["EnvironmentVariables"] as? [String: String] == ["LANG": "C"])

        let refused = Calls()
        refused.bootstrapFails = true
        #expect(MacTmuxService.ensureServer(host: Self.host, tmux: "tmux", environment: [:], jobURL: jobURL, connects: Self.refused, ask: refused.ask, run: refused.run, wait: { _ in }) == .couldNotStart,
                "the claim then starts tmux itself, as before")

        let silent = Calls()
        var waited: Duration = .zero
        #expect(MacTmuxService.ensureServer(host: Self.host, tmux: "tmux", environment: [:], jobURL: jobURL, connects: Self.refused, ask: silent.ask, run: silent.run, wait: { waited += $0 }) == .couldNotStart)
        #expect(waited >= MacTmuxService.startTimeout)
    }

    @Test("a socket that takes a connection is a running server: tmux isn't asked, launchd isn't touched")
    func socketAnswers() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gpt-tmuxjob-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: folder) }
        let jobURL = folder.appendingPathComponent("job.plist")
        let calls = Calls()
        var tried: [String] = []
        let outcome = MacTmuxService.ensureServer(host: Self.host, tmux: "tmux", environment: [:], serverArguments: ["-S", "/tmp/s"],
                                                  jobURL: jobURL, connects: { tried.append($0); return true },
                                                  ask: calls.ask, run: calls.run, wait: { _ in })
        #expect(outcome == .alreadyRunning)
        #expect(tried == ["/tmp/s"], "the socket tmux's client would use")
        #expect(calls.list.isEmpty, "no tmux, no launchctl")
        #expect(!FileManager.default.fileExists(atPath: jobURL.path))
    }

    /// 2026-12-08: a busy server kept tmux from answering for 18 s, on the main thread. Taken for none, the job would be
    /// taken out, which ends the running server and every session in it ("Taken away, the job's server ends with it").
    @Test("a server tmux doesn't answer for in time is left alone: no job written, launchd not asked")
    func unanswered() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gpt-tmuxjob-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: folder) }
        let jobURL = folder.appendingPathComponent("job.plist")
        let calls = Calls()
        calls.unanswered = true
        #expect(MacTmuxService.ensureServer(host: Self.host, tmux: "tmux", environment: [:], jobURL: jobURL, connects: Self.refused,
                                            ask: calls.ask, run: calls.run, wait: { _ in }) == .unanswered)
        #expect(calls.list == [["tmux", "-N", "list-sessions"]], "asked once; no bootout, no bootstrap")
        #expect(!FileManager.default.fileExists(atPath: jobURL.path), "nothing written")
    }

    /// Known answers from tmux 3.8's source (tmux.c `main` and `make_label`, tmux.h `TMUX_SOCK` "$TMUX_TMPDIR:" _PATH_TMP).
    @Test("the socket path is tmux's: -S, else -L or TMUX, else TMUX_TMPDIR or /tmp resolved, tmux-uid, label or default")
    func socketPath() throws {
        let path = { MacTmuxService.socketPath(serverArguments: $0, environment: $1, uid: 501) }
        #expect(path([], [:]) == "/private/tmp/tmux-501/default", "/tmp is a link to /private/tmp, resolved")
        #expect(path(["-L", "work"], [:]) == "/private/tmp/tmux-501/work")
        #expect(path(["-S", "/tmp/s", "-f", "/dev/null"], ["TMUX": "/x,1,2"]) == "/tmp/s", "-S as given, not resolved")
        #expect(path(["-L", "a", "-S", "/tmp/s"], [:]) == "/tmp/s", "-S wins over -L")
        #expect(path([], ["TMUX": "/private/tmp/tmux-501/other,123,0"]) == "/private/tmp/tmux-501/other", "inside tmux: its socket")
        #expect(path(["-L", "work"], ["TMUX": "/x,1,2"]) == "/private/tmp/tmux-501/work", "TMUX only without -L")
        #expect(path([], ["TMUX": ",1,2"]) == "/private/tmp/tmux-501/default")
        #expect(path([], ["TMUX": ""]) == "/private/tmp/tmux-501/default")
        #expect(path([], ["TMUX_TMPDIR": ""]) == "/private/tmp/tmux-501/default", "empty: realpath fails, so /tmp")
        #expect(path([], ["TMUX_TMPDIR": "/no/such/folder"]) == "/private/tmp/tmux-501/default")

        let folder = URL(fileURLWithPath: "/tmp/gpt-sock-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("real"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createSymbolicLink(atPath: folder.appendingPathComponent("link").path,
                                                   withDestinationPath: folder.appendingPathComponent("real").path)
        #expect(path([], ["TMUX_TMPDIR": folder.appendingPathComponent("link").path])
                == "/private\(folder.path)/real/tmux-501/default", "TMUX_TMPDIR's links resolved too")
    }

    /// A listening socket in a temporary folder: `listen` and never `accept`, as a server too busy to take its turn.
    /// Closed on exec: a shell another test starts at that moment (SwiftTerm's `forkpty` and `execve`) kept it
    /// listening after `close`, and the socket still took connections (2026-12-09). SwiftTerm's PATCHES.md S8 now
    /// closes a shell's inherited descriptors too. Closed again if it can't listen.
    static func listener(at path: String) throws -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes + [0]) }
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        try #require(descriptor >= 0)
        do {
            try #require(fcntl(descriptor, F_SETFD, FD_CLOEXEC) == 0)
            let bound = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
            }
            try #require(bound == 0 && listen(descriptor, 16) == 0)
        } catch {
            close(descriptor)
            throw error
        }
        return descriptor
    }

    /// Whether `socket` refuses a connection, asked up to five times over a second. A child another test forks at the
    /// moment of a `close` holds a copy of the listener until it closes what it inherited (S8) or execs:
    /// microseconds. Five, not more: each connection a listener that never accepts takes fills its queue of 16, and a
    /// full queue refuses too, though something listens (`refusesOnlyOnceNothingListens`).
    static func refuses(_ socket: String) -> Bool {
        for ask in 1...5 {
            if !MacTmuxService.acceptsConnection(socket: socket) { return true }
            if ask < 5 { Thread.sleep(forTimeInterval: 0.25) }
        }
        return false
    }

    @Test("a listener still open elsewhere is never taken for closed by asking")
    func refusesOnlyOnceNothingListens() throws {
        let folder = URL(fileURLWithPath: "/tmp/gpt-sock-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let socket = folder.appendingPathComponent("s").path
        let descriptor = try Self.listener(at: socket)
        // As a child that inherited it would hold it; closed on exec itself.
        let copy = fcntl(descriptor, F_DUPFD_CLOEXEC, 0)
        close(descriptor)
        try #require(copy >= 0)
        defer { close(copy) }
        #expect(!Self.refuses(socket), "still listening through its copy")
    }

    @Test("a socket takes a connection while something listens, even never accepting; not once it's closed, missing or a file")
    func connection() throws {
        let folder = URL(fileURLWithPath: "/tmp/gpt-sock-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let socket = folder.appendingPathComponent("s").path
        let descriptor = try Self.listener(at: socket)
        let began = ContinuousClock.now
        #expect(MacTmuxService.acceptsConnection(socket: socket))
        #expect(MacTmuxService.acceptsConnection(socket: socket), "and again")
        #expect(ContinuousClock.now - began < .milliseconds(500), "without the listener's turn")
        close(descriptor)
        #expect(FileManager.default.fileExists(atPath: socket), "left behind, as by a server that ended")
        #expect(Self.refuses(socket), "a socket nothing listens on refuses")
        #expect(!MacTmuxService.acceptsConnection(socket: folder.appendingPathComponent("none").path))
        let file = folder.appendingPathComponent("file").path
        #expect(FileManager.default.createFile(atPath: file, contents: Data()))
        #expect(!MacTmuxService.acceptsConnection(socket: file))
        #expect(!MacTmuxService.acceptsConnection(socket: "/tmp/" + String(repeating: "x", count: 200)), "longer than a socket's path")
        #expect(!MacTmuxService.acceptsConnection(socket: ""))
    }

    /// A stand-in tmux: a script that exits with `status`, or sleeps first.
    static func fakeTmux(in folder: URL, _ body: String) throws -> String {
        let path = folder.appendingPathComponent("tmux-\(UUID().uuidString.prefix(6))").path
        try Data("#!/bin/sh\n\(body)\n".utf8).write(to: URL(fileURLWithPath: path))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        return path
    }

    @Test("tmux's own answer: status 0 runs, another none, and one it doesn't give in time, or can't, is no answer")
    func ask() throws {
        let folder = URL(fileURLWithPath: "/tmp/gpt-tmuxask-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let ask = { (tmux: String) in MacTmuxService.askServer(tmux: tmux, serverArguments: [], environment: [:], timeout: 0.5) }
        #expect(ask(try Self.fakeTmux(in: folder, "exit 0")) == .running)
        #expect(ask(try Self.fakeTmux(in: folder, "echo 'no server running on /private/tmp/tmux-501/default' >&2; exit 1")) == .absent)
        let began = ContinuousClock.now
        #expect(ask(try Self.fakeTmux(in: folder, "exec /bin/sleep 30")) == .unanswered)
        #expect(ContinuousClock.now - began < .seconds(5), "stopped at its time, not after 30 s")
        #expect(ask(folder.appendingPathComponent("missing").path) == .unanswered)
    }

    /// 2026-12-08 again, end to end without tmux: a server that takes connections but never answers, and a tmux that would
    /// wait for it for 30 s. The app read it as running at once; it had waited as long as tmux.
    @Test("a busy server is found running at once by its socket, though tmux would wait 30 s for its answer")
    func busyServer() throws {
        let folder = URL(fileURLWithPath: "/tmp/gpt-sock-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let socket = folder.appendingPathComponent("s").path
        let descriptor = try Self.listener(at: socket)
        // Closed once: another test's descriptor may take its number after.
        var listening = true
        defer { if listening { close(descriptor) } }
        let waits = try Self.fakeTmux(in: folder, "exec /bin/sleep 30")
        let began = ContinuousClock.now
        #expect(MacTmuxService.serverState(tmux: waits, serverArguments: ["-S", socket], environment: [:]) == .running)
        #expect(ContinuousClock.now - began < .milliseconds(500))
        // Its socket gone, tmux is asked, and its silence is no answer, at the time limit.
        close(descriptor)
        listening = false
        try FileManager.default.removeItem(atPath: socket)
        #expect(MacTmuxService.serverState(tmux: waits, serverArguments: ["-S", socket], environment: [:]) == .unanswered)
        #expect(ContinuousClock.now - began < .seconds(5))
    }

    /// launchd as the start sees it, for callers on several threads: a job loaded has a server a moment later, and one
    /// taken out while its server runs ends that server's host. `takes` false: launchd refuses the job.
    final class Launchd: @unchecked Sendable {
        private let lock = NSLock()
        private let takes: Bool
        private var running = false
        private var counts = (loads: 0, hostsEnded: 0)
        init(takes: Bool = true) { self.takes = takes }

        var state: MacTmuxService.ServerState { lock.withLock { running ? .running : .absent } }
        var loads: Int { lock.withLock { counts.loads } }
        var hostsEnded: Int { lock.withLock { counts.hostsEnded } }

        func run(_ executable: String, _ arguments: [String]) -> String? {
            // As long as launchctl takes, so callers overlap.
            Thread.sleep(forTimeInterval: 0.02)
            return lock.withLock {
                if arguments.first == "bootout" {
                    if running { counts.hostsEnded += 1 }
                    return nil
                }
                counts.loads += 1
                running = takes
                return takes ? "" : nil
            }
        }
    }

    /// What `callers` threads are each told, all of them having found no server before any starts one.
    static func ensureTogether(_ callers: Int, _ launchd: Launchd) throws -> [MacTmuxService.Outcome] {
        let folder = URL(fileURLWithPath: "/tmp/gpt-tmuxturn-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let label = "com.glasspowertools.tmux.test.\(UUID().uuidString.prefix(8))"
        let gate = NSCondition()
        let outcomes = OSAllocatedUnfairLock<[MacTmuxService.Outcome]>(initialState: [])
        let looked = OSAllocatedUnfairLock(initialState: 0)
        let group = DispatchGroup()
        for _ in 0..<callers {
            group.enter()
            Thread {
                var first = true
                let outcome = MacTmuxService.ensureServer(
                    host: "/h", tmux: "/t", environment: [:], label: label, serverArguments: ["-S", folder.path + "/s"],
                    jobURL: folder.appendingPathComponent("job.plist"), connects: { _ in false },
                    ask: { _, _, _ in
                        let state = launchd.state
                        guard first else { return state }
                        first = false
                        // Held until every caller has looked.
                        gate.lock()
                        looked.withLock { $0 += 1 }
                        gate.broadcast()
                        while looked.withLock({ $0 }) < callers, gate.wait(until: Date(timeIntervalSinceNow: 10)) {}
                        gate.unlock()
                        return state
                    },
                    run: launchd.run)
                outcomes.withLock { $0.append(outcome) }
                group.leave()
            }.start()
        }
        try #require(group.wait(timeout: .now() + 30) == .success, "every caller is answered")
        return outcomes.withLock { $0 }
    }

    /// 2026-12-21: the owner's tmux ran with no host. Terminals reopening together each took the job out.
    @Test("terminals that find no server together start one between them, and none ends its host")
    func together() throws {
        let launchd = Launchd()
        let outcomes = try Self.ensureTogether(8, launchd)
        #expect(outcomes.filter { $0 == .started }.count == 1)
        #expect(outcomes.filter { $0 == .alreadyRunning }.count == 7)
        #expect(launchd.loads == 1, "the job is loaded once")
        #expect(launchd.hostsEnded == 0, "a running server's job is never taken out")
    }

    @Test("when launchd won't start a server, terminals waiting for it take that answer rather than each trying again")
    func togetherRefused() throws {
        let launchd = Launchd(takes: false)
        let outcomes = try Self.ensureTogether(8, launchd)
        #expect(outcomes == Array(repeating: .couldNotStart, count: 8))
        #expect(launchd.loads == 1)
        // One that asks afterwards tries for itself.
        let folder = URL(fileURLWithPath: "/tmp/gpt-tmuxturn-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: folder) }
        let label = "com.glasspowertools.tmux.test.\(UUID().uuidString.prefix(8))"
        for _ in 0..<2 {
            #expect(MacTmuxService.ensureServer(host: "/h", tmux: "/t", environment: [:], label: label,
                                                jobURL: folder.appendingPathComponent("job.plist"), connects: { _ in false },
                                                ask: { _, _, _ in launchd.state }, run: launchd.run) == .couldNotStart)
        }
        #expect(launchd.loads == 3)
    }

    @Test("ending the server from Settings ends tmux, then takes the job out")
    func stop() {
        let calls = Calls()
        MacTmuxService.stopServer(tmux: "/t", label: "l", serverArguments: ["-S", "/tmp/s"], run: calls.run)
        #expect(calls.list == [["/t", "-S", "/tmp/s", "kill-server"], ["/bin/launchctl", "bootout", "gui/\(getuid())/l"]])
    }

    /// Nil inside the owner's tmux (`LiveTestGuard`): every live tmux test that is gated on it skips there.
    nonisolated static var tmux: String? { LiveTestGuard.refuses ? nil : MacLocalTmux.executablePath() }

    /// A process's resource coalition: macOS counts everything an app starts, and everything those
    /// start, as the app's, and a server tmux daemonizes stays in it (its parent and process group
    /// are its own either way). `PROC_PIDCOALITIONINFO` is flavor 20 of `proc_pidinfo`; the resource
    /// coalition's id comes first.
    static func coalition(_ pid: pid_t) -> UInt64? {
        var info = [UInt64](repeating: 0, count: 5)
        let size = Int32(info.count * MemoryLayout<UInt64>.size)
        let read = info.withUnsafeMutableBytes { proc_pidinfo(pid, 20, 0, $0.baseAddress, size) }
        return read == size && info[0] != 0 ? info[0] : nil
    }

    static func serverPID(socket: String) -> pid_t? {
        (MacLocalTmux.run("/usr/bin/pgrep", ["-f", "\(socket) -f /dev/null"]) ?? "").split(separator: "\n").compactMap { pid_t($0) }.first
    }

    /// The real thing on a private server: a socket of its own, no configuration, a label of its own,
    /// and the job file in a temporary folder — neither the owner's server nor his job is touched.
    @Test("launchd runs a private tmux server in a coalition of its own, where one this process starts shares its coalition",
          .enabled(if: MacTmuxServiceTests.tmux != nil))
    func live() throws {
        let tmux = try #require(Self.tmux)
        let folder = URL(fileURLWithPath: "/tmp/gpt-tmuxjob-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let socket = folder.appendingPathComponent("s").path
        let server = ["-S", socket, "-f", "/dev/null"]
        let ownSocket = folder.appendingPathComponent("o").path
        let ownServer = ["-S", ownSocket, "-f", "/dev/null"]
        let label = "com.glasspowertools.tmux.test.\(UUID().uuidString.prefix(8))"
        let jobURL = folder.appendingPathComponent("job.plist")
        // The app as host, as far as launchd sees it: a program given the host's arguments that
        // runs tmux in the foreground (MacTmuxHostTests runs the host's own code).
        let host = folder.appendingPathComponent("host").path
        try Data("#!/bin/sh\nshift\ntmux=\"$1\"\nshift\nexec \"$tmux\" \"$@\" -u -D\n".utf8).write(to: URL(fileURLWithPath: host))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: host)
        defer {
            MacTmuxService.remove(label: label, jobURL: jobURL)
            _ = MacLocalTmux.run(tmux, server + ["kill-server"])
            _ = MacLocalTmux.run(tmux, ownServer + ["kill-server"])
            try? FileManager.default.removeItem(at: folder)
        }
        let mine = try #require(Self.coalition(getpid()))
        // The contrast: a server this process starts is this process's, as the app's was.
        #expect(MacLocalTmux.run(tmux, ownServer + ["new-session", "-d", "-s", "own", "/bin/sleep", "600"]) != nil)
        #expect(Self.serverPID(socket: ownSocket).flatMap(Self.coalition) == mine, "a server started the old way shares the coalition")

        #expect(!MacTmuxService.serverRunning(tmux: tmux, serverArguments: server))
        let outcome = MacTmuxService.ensureServer(host: host, tmux: tmux, environment: ["PATH": "/usr/bin:/bin", "TMUX_TMPDIR": folder.path],
                                                  label: label, serverArguments: server, jobURL: jobURL)
        #expect(outcome == .started)
        let serverPID = try #require(Self.serverPID(socket: socket))
        let theirs = try #require(Self.coalition(serverPID))
        #expect(theirs != mine, "launchd's server is in a coalition of its own")
        #expect(MacLocalTmux.run(tmux, server + ["new-session", "-d", "-s", "probe", "/bin/sleep", "600"]) != nil)
        let pane = try #require((MacLocalTmux.run("/usr/bin/pgrep", ["-P", String(serverPID)]) ?? "")
            .split(separator: "\n").compactMap { pid_t($0) }.first)
        #expect(Self.coalition(pane) == theirs, "and so are its panes")
        #expect(MacTmuxService.ensureServer(host: host, tmux: tmux, environment: [:], label: label, serverArguments: server,
                                            jobURL: jobURL) == .alreadyRunning)
        // Taken away, the job's server ends with it.
        MacTmuxService.remove(label: label, jobURL: jobURL)
        var gone = false
        for _ in 0..<40 where !gone {
            gone = !MacTmuxService.serverRunning(tmux: tmux, serverArguments: server)
            if !gone { Thread.sleep(forTimeInterval: 0.05) }
        }
        #expect(gone)
    }
}
#endif
