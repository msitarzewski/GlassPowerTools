#if os(macOS)
import Foundation
import os
import Testing
@testable import GlassTerminal
@testable import GlassTerminalHost

/// The background process local terminals run in (D66), the whole program of the terminal host app since D115: it
/// hosts tmux, which ends with its last session, and the host with it. Live tests use a private server: a socket of
/// their own and no configuration (rule 63).
@Suite("Local tmux host", .serialized)
nonisolated struct MacTmuxHostTests {
    @Test("it hosts only when asked: the flag, then tmux's full path, then a test's server arguments")
    func request() {
        #expect(MacTmuxHost.request(["host"]) == nil)
        #expect(MacTmuxHost.request(["host", "--tmux-host"]) == nil)
        #expect(MacTmuxHost.request(["host", "--other", "/t"]) == nil)
        #expect(MacTmuxHost.request(["host", "--tmux-host", "tmux"]) == nil, "a path, never a name looked up")
        #expect(MacTmuxHost.request(["host", "--tmux-host", "/opt/homebrew/bin/tmux"])
                == .host(tmux: "/opt/homebrew/bin/tmux", serverArguments: []))
        #expect(MacTmuxHost.request(["host", "--tmux-host", "/t", "-S", "/tmp/s"])
                == .host(tmux: "/t", serverArguments: ["-S", "/tmp/s"]))
        #expect(MacTmuxHost.request(["host", "--tmux-host-ready"]) == .ready)
        #expect(MacTmuxHost.request(["host", "--tmux-host-ready", "/t"]) == nil)
    }

    /// Opened from the Finder, or by anything that isn't the job, the helper has nothing to do; asked to be ready,
    /// it starts and ends well, which is how the app sees a new copy run before it hosts (`MacTmuxHostCopy.warm`).
    @Test("the program: ready ends at once with 0, anything else unasked with 64, and a host with tmux's status")
    func program() {
        #expect(MacTmuxHost.run(["host", "--tmux-host-ready"]) == 0)
        #expect(MacTmuxHost.run(["host"]) == 64)
        #expect(MacTmuxHost.run(["host", "-psn_0_12345"]) == 64)
        #expect(MacTmuxHost.run(["host", "--tmux-host", "/nonexistent/tmux"]) == 1, "a tmux that can't start")
    }

    /// 2026-10-24: a program the app starts from a thread other than the main one began with that
    /// thread's blocked signals — SIGINT, SIGHUP, SIGTERM and SIGCHLD among them — and a tmux server
    /// started so ignored `kill-server`. A shell that interrupts itself shows it: blocked, it lives
    /// to say so; as a new process should, it is ended.
    @Test("a program the app starts off the main thread gets its signals, as a new process does")
    func signalsReachWhatTheAppStarts() async {
        let interrupted = await Task.detached {
            MacLocalTmux.run("/bin/sh", ["-c", "kill -INT $$; echo survived"])
        }.value
        #expect(interrupted == nil, "the shell lived through its own SIGINT: \(interrupted ?? "")")
        #expect(await Task.detached { MacLocalTmux.run("/bin/sh", ["-c", "echo ran"]) }.value == "ran\n",
                "and a program that isn't interrupted runs as before")
    }

    @Test("its exit status is tmux's, or 128 and the signal that ended it")
    func exitStatus() {
        #expect(MacTmuxHost.exitStatus(0) == 0)
        #expect(MacTmuxHost.exitStatus(1 << 8) == 1)
        #expect(MacTmuxHost.exitStatus(9) == 137)
    }

    /// `serve` on a thread of its own, as the host's main thread runs it.
    private final class Serving: @unchecked Sendable {
        private let done = DispatchSemaphore(value: 0)
        private let result = OSAllocatedUnfairLock<Int32?>(initialState: nil)

        init(tmux: String, server: [String], firstSessionWait: Duration) {
            Thread.detachNewThread { [self] in
                let status = MacTmuxHost.serve(tmux: tmux, serverArguments: server, firstSessionWait: firstSessionWait,
                                               poll: .milliseconds(50))
                result.withLock { $0 = status }
                done.signal()
            }
        }

        func status(within seconds: Double) -> Int32? {
            done.wait(timeout: .now() + seconds) == .success ? result.withLock { $0 } : nil
        }
    }

    private func privateServer(_ tmux: String) throws -> (folder: String, server: [String]) {
        let folder = "/tmp/gpt-host-\(UUID().uuidString.prefix(8).lowercased())"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: false)
        return (folder, ["-S", folder + "/s", "-f", "/dev/null"])
    }

    private func until(seconds: Double, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.02)
        }
        return condition()
    }

    @Test("the server ends with its last session, and the host with it: -D left exit-empty off, the host turns it on",
          .enabled(if: MacTmuxServiceTests.tmux != nil))
    func endsWithLastSession() throws {
        let tmux = try #require(MacTmuxServiceTests.tmux)
        let (folder, server) = try privateServer(tmux)
        defer {
            _ = MacLocalTmux.run(tmux, server + ["kill-server"])
            try? FileManager.default.removeItem(atPath: folder)
        }
        let serving = Serving(tmux: tmux, server: server, firstSessionWait: .seconds(30))
        #expect(until(seconds: 3) { MacTmuxService.serverRunning(tmux: tmux, serverArguments: server) })
        #expect(serving.status(within: 0.3) == nil, "an empty server waits for its first session")
        #expect(MacLocalTmux.run(tmux, server + ["new-session", "-d", "-s", "a", "/bin/sleep", "600"]) != nil)
        #expect(MacLocalTmux.run(tmux, server + ["new-session", "-d", "-s", "b", "/bin/sleep", "600"]) != nil)
        #expect(until(seconds: 3) {
            MacLocalTmux.run(tmux, server + ["show-options", "-gv", "exit-empty"])?.trimmingCharacters(in: .whitespacesAndNewlines) == "on"
        })
        #expect(MacLocalTmux.run(tmux, server + ["kill-session", "-t", "=a"]) != nil)
        #expect(serving.status(within: 0.5) == nil, "one session left: still running")
        #expect(MacLocalTmux.run(tmux, server + ["kill-session", "-t", "=b"]) != nil)
        #expect(serving.status(within: 3) == 0, "the last session ended: tmux, then the host, ended")
        #expect(!MacTmuxService.serverRunning(tmux: tmux, serverArguments: server))
    }

    /// 2026-12-27: launchd's 256 open files were full at 62 sessions, and tmux then turned every client away.
    @Test("the host's server may open 10,240 files, whatever limit the host was started with",
          .enabled(if: MacTmuxServiceTests.tmux != nil))
    func openFiles() throws {
        #expect(OpenFileLimit.raised(rlimit(rlim_cur: 256, rlim_max: rlim_t.max)) == 10_240)
        #expect(OpenFileLimit.raised(rlimit(rlim_cur: 256, rlim_max: 4_096)) == 4_096, "never past the hard limit")
        #expect(OpenFileLimit.raised(rlimit(rlim_cur: 65_536, rlim_max: rlim_t.max)) == nil, "never lowered")

        let tmux = try #require(MacTmuxServiceTests.tmux)
        let (folder, server) = try privateServer(tmux)
        var before = rlimit()
        #expect(getrlimit(RLIMIT_NOFILE, &before) == 0)
        // Low enough to need raising, and far more than the tests beside this one use.
        var low = rlimit(rlim_cur: 8_000, rlim_max: before.rlim_max)
        #expect(setrlimit(RLIMIT_NOFILE, &low) == 0)
        defer {
            _ = MacLocalTmux.run(tmux, server + ["kill-server"])
            setrlimit(RLIMIT_NOFILE, &before)
            try? FileManager.default.removeItem(atPath: folder)
        }
        let serving = Serving(tmux: tmux, server: server, firstSessionWait: .seconds(30))
        #expect(until(seconds: 3) { MacTmuxService.serverRunning(tmux: tmux, serverArguments: server) })
        // The server's own limit, which what it starts has too.
        #expect(MacLocalTmux.run(tmux, server + ["new-session", "-d", "-s", "a", "/bin/sh -c 'ulimit -Sn > \(folder)/n; exec sleep 600'"]) != nil)
        #expect(until(seconds: 5) { (try? String(contentsOfFile: folder + "/n", encoding: .utf8))?.hasSuffix("\n") == true })
        #expect(try String(contentsOfFile: folder + "/n", encoding: .utf8) == "10240\n")
        #expect(serving.status(within: 0) == nil)
    }

    @Test("a server given no session is ended, and the host with it", .enabled(if: MacTmuxServiceTests.tmux != nil))
    func endsWithoutSessions() throws {
        let tmux = try #require(MacTmuxServiceTests.tmux)
        let (folder, server) = try privateServer(tmux)
        defer {
            _ = MacLocalTmux.run(tmux, server + ["kill-server"])
            try? FileManager.default.removeItem(atPath: folder)
        }
        let serving = Serving(tmux: tmux, server: server, firstSessionWait: .milliseconds(300))
        #expect(serving.status(within: 5) != nil)
        #expect(!MacTmuxService.serverRunning(tmux: tmux, serverArguments: server))
    }
}
#endif
