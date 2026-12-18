//
//  GlassSpawn.swift
//  Glass Power Tools — GlassTerminalHost
//
//  How the app starts a program of its own with `posix_spawn` — tmux, mostly — rather than with
//  `Process`, which leaves the app's descriptors open in the child (a tmux server kept them for as
//  long as it ran). Here rather than in the terminal's modules since 2026-11-24, so the terminal host
//  (`MacTmuxHost`), a small program of its own, starts tmux by the same rules as the app.
//
//  2026-10-24, found by the test audit: a child inherits the blocked signals of the thread that
//  spawns it, and the threads Swift's concurrency and Dispatch run work on block most of them —
//  SIGHUP, SIGINT, SIGTERM and SIGCHLD among them (mask fbfee027; the main thread blocks none). A
//  tmux server started from one answered `kill-server` and ignored it, and SIGTERM too, since its
//  panes never got the hangup and it could not reap them; every pane it started would have begun
//  with Ctrl-C blocked. Foundation's `Process` starts its children with no signal blocked and every
//  one at its default, and a server it started from the same thread ended as asked. So does this.
//

#if os(macOS)
import Darwin
import Foundation

public nonisolated enum GlassSpawn {
    /// None of the app's descriptors (`POSIX_SPAWN_CLOEXEC_DEFAULT`), and signals as a new process
    /// has them, whatever thread spawns it: none blocked, each at its default. `flags` adds others
    /// (`POSIX_SPAWN_SETSID`, say).
    public static func prepare(_ attributes: inout posix_spawnattr_t?, flags: Int32 = 0) {
        var unblocked = sigset_t()
        sigemptyset(&unblocked)
        var defaults = sigset_t()
        sigfillset(&defaults)
        sigdelset(&defaults, SIGKILL)
        sigdelset(&defaults, SIGSTOP)
        posix_spawnattr_setsigmask(&attributes, &unblocked)
        posix_spawnattr_setsigdefault(&attributes, &defaults)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | flags))
    }

    /// Runs `executable` with `arguments` and `environment` (`NAME=value` each), started as `prepare` starts it, with
    /// nothing for input and its errors dropped, and returns what it printed; nil when it couldn't start or didn't end
    /// with status 0. `posix_spawn` and `waitpid` rather than `Process`: `waitUntilExit` spins the caller's run loop,
    /// and the app asks tmux this way on the main thread while a tab is set up. tmux answers in milliseconds.
    public static func output(of executable: String, _ arguments: [String], environment: [String]) -> String? {
        let run = run(executable, arguments, environment: environment, errors: false, timeout: nil)
        return run.status == 0 ? run.output : nil
    }

    /// Runs `executable` as `output(of:)` does, and returns what it printed (with its errors, when `errors`) and how it
    /// ended: its exit status, or nil when it couldn't start or was stopped after `timeout` seconds. For programs not
    /// the app's own (an agent's `mcp add`, agent tabs phase 3), whose words say what went wrong.
    public static func run(_ executable: String, _ arguments: [String], environment: [String], errors: Bool,
                           timeout: TimeInterval?) -> (output: String, status: Int32?) {
        var output: [Int32] = [-1, -1]
        guard pipe(&output) == 0 else { return ("", nil) }
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, output[1], STDOUT_FILENO)
        if errors {
            posix_spawn_file_actions_adddup2(&actions, output[1], STDERR_FILENO)
        } else {
            posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)
        }
        posix_spawn_file_actions_addclose(&actions, output[0])
        posix_spawn_file_actions_addclose(&actions, output[1])
        // Nothing else of the caller's: a claim can start the tmux server, which keeps whatever its
        // first client inherited for as long as it runs — another run's pipe, or a pane's terminal,
        // or the signals the calling thread blocks. Reads and End run off the main thread.
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        prepare(&attributes)
        let argv = ([executable] + arguments).map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        let envp = environment.map { strdup($0) } + [nil]
        defer { envp.forEach { free($0) } }
        var pid: pid_t = 0
        let spawned = posix_spawn(&pid, executable, &actions, &attributes, argv, envp)
        close(output[1])
        let reader = FileHandle(fileDescriptor: output[0], closeOnDealloc: true)
        guard spawned == 0 else { return ("", nil) }
        // Stopped once its time is up, unless it has ended (and been reaped) by then: never another process that took
        // its number since.
        let ended = Ended()
        if let timeout {
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [pid] in
                ended.unlessEnded { kill(pid, SIGKILL) }
            }
        }
        let data = reader.readDataToEndOfFile()
        // Ended, but not yet reaped (its number not free for another), when the timeout is told so.
        var info = siginfo_t()
        while waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT) == -1, errno == EINTR {}
        let stopped = ended.end()
        var status: Int32 = 0
        while waitpid(pid, &status, 0) == -1, errno == EINTR {}
        let words = String(decoding: data, as: UTF8.self)
        // A normal exit's status; a signal (or the timeout's) is no status.
        guard !stopped, status & 0x7f == 0 else { return (words, nil) }
        return (words, (status >> 8) & 0xff)
    }

    /// Runs `executable` as `run` does, but writes `input` to its standard input and keeps it open, reading what it
    /// prints line by line until `isLast` says a line is the last one wanted; then closes its input and stops it and
    /// whatever it started (its own process group). For a program that serves requests on its input and quits as soon
    /// as the input closes, before answering: Codex's app server (2026-12-15). Its errors are dropped. Returns the
    /// lines read, the last one included; nil when it couldn't start, ended first, printed more than `limit` bytes, or
    /// was still going after `timeout` seconds.
    public static func converse(_ executable: String, _ arguments: [String], environment: [String], input: Data,
                                timeout: TimeInterval, limit: Int = 8 << 20,
                                until isLast: (Substring) -> Bool) -> [String]? {
        var toChild: [Int32] = [-1, -1]
        var fromChild: [Int32] = [-1, -1]
        guard pipe(&toChild) == 0 else { return nil }
        guard pipe(&fromChild) == 0 else {
            close(toChild[0]); close(toChild[1])
            return nil
        }
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, toChild[0], STDIN_FILENO)
        posix_spawn_file_actions_adddup2(&actions, fromChild[1], STDOUT_FILENO)
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)
        for descriptor in toChild + fromChild { posix_spawn_file_actions_addclose(&actions, descriptor) }
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        // A process group of its own, so what it starts is stopped with it.
        prepare(&attributes, flags: Int32(POSIX_SPAWN_SETPGROUP))
        posix_spawnattr_setpgroup(&attributes, 0)
        let argv = ([executable] + arguments).map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        let envp = environment.map { strdup($0) } + [nil]
        defer { envp.forEach { free($0) } }
        var pid: pid_t = 0
        let spawned = posix_spawn(&pid, executable, &actions, &attributes, argv, envp)
        close(toChild[0])
        close(fromChild[1])
        let writer = toChild[1], reader = fromChild[0]
        defer { close(reader) }
        guard spawned == 0 else {
            close(writer)
            return nil
        }
        // A program that ends without reading its input must not end the app with SIGPIPE.
        _ = fcntl(writer, F_SETNOSIGPIPE, 1)
        let ended = Ended()
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [pid] in
            ended.unlessEnded { kill(-pid, SIGKILL) }
        }
        let wrote = input.withUnsafeBytes { bytes -> Bool in
            guard let base = bytes.baseAddress else { return true }
            var offset = 0
            while offset < bytes.count {
                let count = write(writer, base + offset, bytes.count - offset)
                if count > 0 {
                    offset += count
                } else if count == -1, errno == EINTR {
                    continue
                } else {
                    return false
                }
            }
            return true
        }
        var lines: [String] = []
        var pending: [UInt8] = []
        var total = 0
        var finished = false
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        reading: while wrote {
            let count = buffer.withUnsafeMutableBytes { read(reader, $0.baseAddress, $0.count) }
            if count == -1, errno == EINTR { continue }
            guard count > 0 else { break }
            total += count
            guard total <= limit else { break }
            pending.append(contentsOf: buffer[0..<count])
            while let newline = pending.firstIndex(of: UInt8(ascii: "\n")) {
                let line = String(decoding: pending[..<newline], as: UTF8.self)
                pending.removeSubrange(...newline)
                lines.append(line)
                if isLast(Substring(line)) {
                    finished = true
                    break reading
                }
            }
        }
        // Its input closed, as it would close for a person; then it and what it started are asked to end. Not yet
        // reaped, so its number (and its group's) can't have been taken by another process.
        close(writer)
        kill(-pid, SIGTERM)
        var info = siginfo_t()
        while waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT) == -1, errno == EINTR {}
        let stopped = ended.end()
        var status: Int32 = 0
        while waitpid(pid, &status, 0) == -1, errno == EINTR {}
        return finished && !stopped ? lines : nil
    }

    /// Whether a child has ended, and whether its timeout stopped it first.
    private final class Ended: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false
        private var stopped = false

        func unlessEnded(_ stop: () -> Void) {
            lock.lock(); defer { lock.unlock() }
            guard !done else { return }
            stopped = true
            stop()
        }

        /// Marks it ended; true when the timeout stopped it.
        func end() -> Bool {
            lock.lock(); defer { lock.unlock() }
            done = true
            return stopped
        }
    }
}
#endif
