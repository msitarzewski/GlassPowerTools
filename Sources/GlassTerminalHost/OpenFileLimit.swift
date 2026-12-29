//
//  OpenFileLimit.swift
//  Glass Power Tools — GlassTerminalHost
//
//  How many files tmux may have open at once (2026-12-27). launchd starts every job, and every app, with a soft limit
//  of 256. A tmux server holds four for each session a client shows (the pane's terminal, the client's socket and its
//  input and output) and three for each further client, so about 62 sessions shown on one device filled it: from then
//  on it could neither make a session nor take a client, and each one that tried ended with "server exited
//  unexpectedly", though the server ran (measured in the macOS 26 VM, tmux 3.8a). A process keeps the limit it was
//  started with, so it is raised in the process that starts the server, before it does.
//

#if os(macOS)
import Darwin

public nonisolated enum OpenFileLimit {
    /// macOS's own OPEN_MAX: about 2,500 sessions, five times the terminals macOS allows at once (`kern.tty.ptmx_max`,
    /// 511). Measured: a server with 1,167 files open, past the 1,024 that `select` was once held to, took clients and
    /// ran its panes as before. Not "unlimited", which some programs started in a pane take as a number to count to.
    public static let wanted: rlim_t = 10_240

    /// The soft limit to set, or nil when `limit` allows enough already; never past the hard one.
    static func raised(_ limit: rlimit) -> rlim_t? {
        let target = min(wanted, limit.rlim_max)
        return limit.rlim_cur < target ? target : nil
    }

    /// Raises this process's limit, which every program it starts from now on has too. False when macOS refused.
    @discardableResult
    public static func raise() -> Bool {
        var limit = rlimit()
        guard getrlimit(RLIMIT_NOFILE, &limit) == 0 else { return false }
        guard let target = raised(limit) else { return true }
        limit.rlim_cur = target
        return setrlimit(RLIMIT_NOFILE, &limit) == 0
    }
}
#endif
