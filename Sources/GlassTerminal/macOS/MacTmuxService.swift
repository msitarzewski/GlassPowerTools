//
//  MacTmuxService.swift
//  Glass Power Tools — GlassTerminal
//
//  This Mac's tmux server, started by launchd rather than by the app (2026-10-12). The owner force
//  quit a scratch app an agent had left running, and every local terminal ended with it: the app
//  had been launched from inside one of the tmux sessions. macOS counts everything an app starts,
//  and everything those start, in the app's resource coalition — the tmux server (daemonized, so
//  its parent and process group are its own regardless) and every pane. Once the app that started
//  the server has quit, as an update quits it, each of them answers for itself, and the Dock's
//  Force Quit of an app launched from a pane ends the whole coalition: on this Mac, a probe app
//  force quit that way took its server and two bystander panes with it in the same second.
//
//  A server launchd runs is a coalition of its own, alive while it runs, and an app started from a
//  pane is the server's to answer for: the same Force Quit, the same probe, under such a server,
//  ended the probe alone.
//
//  So when no server runs, the app asks launchd to run one, from a job file in the app's Application
//  Support folder, not LaunchAgents — it is no login item, and starts only when a local terminal
//  needs it. The job runs the host (`MacTmuxHost`) — the app's own executable until 2026-11-23, then a
//  copy of the app no update replaces (D114), and since 2026-11-24 a copy of the small app the host is (D115,
//  `MacTmuxHostCopy`) — which starts tmux:
//  run by launchd directly, tmux answered for its panes, and macOS asked for the Desktop folder in
//  tmux's name rather than the app's. The job has the environment a pane's first claim used to give
//  the server, so its shells start the same. A server already running is left alone, whoever
//  started it; one that will not start leaves the claim to start it, as before. Settings ▸ Terminal
//  can end the server, and with it the host (`stopDefaultServer`).
//

#if os(macOS)
import Foundation
import GlassTerminalHost
import os

/// At the app's start: its own limit on open files, which a tmux server it starts itself has too (`OpenFileLimit`).
public nonisolated func glassTerminalRaiseOpenFileLimit() {
    if !OpenFileLimit.raise() {
        Logger(subsystem: "sh.glas", category: "local-tmux").error("The app's open-file limit could not be raised")
    }
}

nonisolated enum MacTmuxService {
    private static let logger = Logger(subsystem: "sh.glas", category: "local-tmux")
    static let label = "com.glasspowertools.tmux"
    /// How long launchd's server has to answer.
    static let startTimeout: Duration = .seconds(3)

    /// Variables launchd gives every job in the person's session itself, current for this login:
    /// written into the job, a stale agent socket or temporary folder would outlive the login.
    static let fromLaunchd: Set<String> = ["SSH_AUTH_SOCK", "TMPDIR", "__CF_USER_TEXT_ENCODING", "XPC_FLAGS"]

    /// The job's file.
    static func jobURL(fileManager: FileManager = .default) -> URL? {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Glass Power Tools", isDirectory: true)
            .appendingPathComponent("\(label).plist")
    }

    /// The job: the host, which runs tmux, at a terminal's priority, with the pane's environment.
    /// `serverArguments` only for a test's private server.
    static func job(label: String = label, host: String, tmux: String, environment: [String: String],
                    serverArguments: [String] = []) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": [host, MacTmuxHost.flag, tmux] + serverArguments,
            "EnvironmentVariables": environment.filter { !fromLaunchd.contains($0.key) },
            "RunAtLoad": true,
            "KeepAlive": false,
            // A background job is throttled; this one runs what people type.
            "ProcessType": "Interactive",
            // The panes are the server's; launchd leaves them be if it ever stops the job.
            "AbandonProcessGroup": true,
            "LimitLoadToSessionType": "Aqua",
        ]
    }

    /// What the check found of a server.
    enum ServerState: Equatable, Sendable {
        /// Its socket takes a connection, or tmux said it runs.
        case running
        /// tmux said none runs.
        case absent
        /// tmux didn't say in time (`answerTimeout`), or couldn't be run: never taken for absent, since starting a server
        /// takes the job out first, which ends a running one and every session in it.
        case unanswered
    }

    /// How long tmux has to say whether its server runs, when its socket took no connection. tmux answers in
    /// milliseconds; it waits for its server's turn, and a busy server's turn took 18 seconds on the owner's Mac (2026-12-08).
    static let answerTimeout: TimeInterval = 1

    /// Whether a tmux server runs, without starting one, as a tmux client decides it: its socket takes a connection
    /// (tmux 3.8's `client_connect`: only a refused or missing socket starts a server). The server needn't answer for
    /// that, so a busy one costs a connection, not its turn. A socket that takes none, or one not found where tmux puts
    /// it, asks tmux itself (`-N`), for at most `answerTimeout`.
    ///
    /// The app asked tmux on the main thread, with no time limit, whenever a pane's view was drawn (at most every ten
    /// seconds): with the server busy, the app stopped responding for as long, 18 seconds on 2026-12-08; this wait was in
    /// 16 of the 101 hangs sampled on the owner's Mac from 2026-11-08 to 12-08.
    static func serverState(tmux: String, serverArguments: [String] = [],
                            environment: [String: String] = ProcessInfo.processInfo.environment,
                            connects: (_ socket: String) -> Bool = acceptsConnection(socket:),
                            ask: (_ tmux: String, _ serverArguments: [String], _ environment: [String: String]) -> ServerState
                                = { askServer(tmux: $0, serverArguments: $1, environment: $2) })
        -> ServerState {
        let socket = socketPath(serverArguments: serverArguments, environment: environment)
        if let socket, connects(socket) { return .running }
        let answer = ask(tmux, serverArguments, environment)
        switch answer {
        case .running:
            logger.notice("tmux says its server runs, but its socket took no connection at \(socket ?? "no path", privacy: .public)")
        case .unanswered:
            logger.notice("tmux did not say in \(answerTimeout, privacy: .public) s whether its server runs; nothing changed")
        case .absent:
            break
        }
        return answer
    }

    /// Whether a tmux server runs (`serverState`), for the checks that wait for one to start or end.
    static func serverRunning(tmux: String, serverArguments: [String] = [],
                              environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        serverState(tmux: tmux, serverArguments: serverArguments, environment: environment) == .running
    }

    /// Where a tmux client looks for its server, as tmux 3.8's `main` and `make_label` (tmux.c) choose it: `-S`'s path;
    /// else, with no `-L`, the socket `TMUX` names (up to its first comma, unless empty or starting with one); else in
    /// the first of `TMUX_TMPDIR` and `/tmp` that exists, links resolved (`realpath`), `tmux-<uid>/` and `-L`'s label or
    /// `default`. Nil when neither folder exists.
    static func socketPath(serverArguments: [String], environment: [String: String], uid: uid_t = getuid()) -> String? {
        var path: String?
        var label: String?
        var index = 0
        while index < serverArguments.count {
            let option = serverArguments[index]
            if option == "-S" || option == "-L", index + 1 < serverArguments.count {
                if option == "-S" { path = serverArguments[index + 1] } else { label = serverArguments[index + 1] }
                index += 2
            } else {
                index += 1
            }
        }
        if let path { return path }
        if label == nil, let named = environment["TMUX"], !named.isEmpty, !named.hasPrefix(",") {
            return String(named.prefix { $0 != "," })
        }
        // `$TMUX_TMPDIR` unset is no folder; set but empty, realpath("") fails: either way `/tmp`.
        let folder = [environment["TMUX_TMPDIR"], "/tmp/"].lazy.compactMap { $0 }.compactMap(resolvedPath).first
        return folder.map { "\($0)/tmux-\(uid)/\(label ?? "default")" }
    }

    /// `realpath(3)`: nil when the path doesn't exist.
    static func resolvedPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Whether something listens on a Unix socket: a connection made and closed at once. The kernel queues it without
    /// the listener's turn (a full queue refuses it), so this doesn't wait on a busy server. A socket file left by a
    /// server that ended refuses it; no file, a path too long or anything else that isn't a listening socket: false.
    static func acceptsConnection(socket path: String) -> Bool {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        let bytes = Array(path.utf8)
        guard !bytes.isEmpty, bytes.count < capacity else { return false }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes)
            buffer[bytes.count] = 0
        }
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }
        // Closed on exec, so a program another thread starts meanwhile doesn't keep a connection to the tmux server.
        // Not atomic (macOS has no SOCK_CLOEXEC), and a terminal's shell closes what it inherits anyway (SwiftTerm's
        // PATCHES.md S8), so a failure here changes nothing the answer depends on.
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        // No SIGPIPE from a socket closed under it; nothing is written either way.
        var one: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        return connected == 0
    }

    /// tmux's own answer (`-N list-sessions`, which never starts a server), stopped after `timeout`: status 0 runs, any
    /// other status none; stopped, or not started, no answer.
    static func askServer(tmux: String, serverArguments: [String], environment: [String: String],
                          timeout: TimeInterval = answerTimeout) -> ServerState {
        let run = GlassSpawn.run(tmux, serverArguments + ["-N", "list-sessions"],
                                 environment: MacLocalTmux.spawnEnvironment(environment), errors: false, timeout: timeout)
        guard let status = run.status else { return .unanswered }
        return status == 0 ? .running : .absent
    }

    enum Outcome: Equatable { case alreadyRunning, started, couldNotStart, unanswered }

    /// One caller at a time takes the job out or puts it in (2026-12-21). Terminals reopening together each found no
    /// server, and each took the job out before loading it: the second ended the host the first had just started. tmux
    /// stayed (`AbandonProcessGroup`), the second host's tmux found the socket taken and ended, and the server was left
    /// with no host, answering for itself (reproduced in the macOS 26 and 27 VMs with two callers).
    private static let turn = NSLock()
    /// When a start last failed, by the job's label; read and written in `turn`. Callers that were waiting then take that
    /// failure as theirs: each trying again in turn would keep the last of fifty terminals waiting for minutes.
    nonisolated(unsafe) private static var failed: [String: ContinuousClock.Instant] = [:]

    /// A tmux server runs, under launchd if this call started it. `host` is asked only when one is to be started. One
    /// tmux doesn't say runs or not (`ServerState.unanswered`) is left as it is: `unanswered`. Callers that find none
    /// take turns, and look again when theirs comes (`turn`).
    @discardableResult
    static func ensureServer(host: @autoclosure () -> String, tmux: String, environment: [String: String],
                             label: String = label,
                             serverArguments: [String] = [], jobURL: URL? = jobURL(),
                             connects: (_ socket: String) -> Bool = acceptsConnection(socket:),
                             ask: (_ tmux: String, _ serverArguments: [String], _ environment: [String: String]) -> ServerState
                                 = { askServer(tmux: $0, serverArguments: $1, environment: $2) },
                             run: (_ executable: String, _ arguments: [String]) -> String? = { MacLocalTmux.run($0, $1) },
                             wait: (Duration) -> Void = { Thread.sleep(forTimeInterval: Double($0.components.seconds) + Double($0.components.attoseconds) / 1e18) })
        -> Outcome {
        func state() -> ServerState {
            serverState(tmux: tmux, serverArguments: serverArguments, environment: environment, connects: connects, ask: ask)
        }
        let asked = ContinuousClock.now
        // Without a turn first: a server that runs, nearly always, costs no wait.
        switch state() {
        case .running: return .alreadyRunning
        case .unanswered: return .unanswered
        case .absent: break
        }
        turn.lock()
        defer { turn.unlock() }
        // Started, or not, by another while this one waited.
        switch state() {
        case .running: return .alreadyRunning
        case .unanswered: return .unanswered
        case .absent: break
        }
        if let last = failed[label], last >= asked { return .couldNotStart }
        let outcome = start(host: host(), tmux: tmux, environment: environment, label: label,
                            serverArguments: serverArguments, jobURL: jobURL, state: state, run: run, wait: wait)
        failed[label] = outcome == .couldNotStart ? ContinuousClock.now : nil
        return outcome
    }

    /// Has launchd start a server, when none runs; only in `turn`.
    private static func start(host: @autoclosure () -> String, tmux: String, environment: [String: String],
                              label: String, serverArguments: [String], jobURL: URL?, state: () -> ServerState,
                              run: (_ executable: String, _ arguments: [String]) -> String?,
                              wait: (Duration) -> Void) -> Outcome {
        guard let jobURL else { return .couldNotStart }
        do {
            try FileManager.default.createDirectory(at: jobURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(
                fromPropertyList: job(label: label, host: host(), tmux: tmux, environment: environment,
                                      serverArguments: serverArguments),
                format: .xml, options: 0)
            try data.write(to: jobURL, options: .atomic)
        } catch {
            logger.error("The tmux job could not be written: \(error.localizedDescription, privacy: .public)")
            return .couldNotStart
        }
        let domain = "gui/\(getuid())"
        // A job left from a server that ended is loaded and stopped: out first, so the new file and
        // its environment are the ones that run.
        _ = run("/bin/launchctl", ["bootout", "\(domain)/\(label)"])
        guard run("/bin/launchctl", ["bootstrap", domain, jobURL.path]) != nil else {
            logger.error("launchd would not take the tmux job; the terminal starts tmux itself")
            return .couldNotStart
        }
        var waited: Duration = .zero
        while waited < startTimeout {
            if state() == .running {
                logger.notice("This Mac's tmux server started under launchd")
                return .started
            }
            wait(.milliseconds(50))
            waited += .milliseconds(50)
        }
        logger.error("launchd's tmux server did not answer in time; the terminal starts tmux itself")
        return .couldNotStart
    }

    /// A server confirmed this recently is taken as still running: a pane's configuration is
    /// resolved on every redraw, and checking each time would cost a connection each, or a process
    /// when the socket takes none. One tmux didn't answer counts too: asked again at once, it would
    /// wait again.
    static let confirmationLasts: Duration = .seconds(10)
    private static let confirmed = OSAllocatedUnfairLock<ContinuousClock.Instant?>(initialState: nil)

    /// `ensureServer` for the default server, at most once in `confirmationLasts` while it runs:
    /// before a claim makes a session and before a pane attaches, either of which would otherwise
    /// start the server in the app's group.
    static func ensureDefaultServer(tmux: String, environment: [String: String]) {
        // This Mac's tmux and no other: a test's shim names a private server, and the job and its
        // label are the owner's — booting them out would end every session.
        guard tmux == MacLocalTmux.executablePath(), let helper = MacTmuxHostCopy.helper(of: .main) else { return }
        let now = ContinuousClock.now
        if let last = confirmed.withLock({ $0 }), now - last < confirmationLasts { return }
        if ensureServer(host: defaultHost(helper: helper), tmux: tmux, environment: environment) != .couldNotStart {
            confirmed.withLock { $0 = now }
        }
    }

    /// What a new server's host runs: the terminal host app's copy, which no update replaces (`MacTmuxHostCopy`,
    /// D115), with copies nothing runs from removed; the helper inside the app when no copy can be made.
    static func defaultHost(helper: MacTmuxHostCopy.Helper, folder: URL? = MacTmuxHostCopy.folder()) -> String {
        guard let folder else { return helper.executable }
        guard let copy = MacTmuxHostCopy.executable(of: helper.bundle, in: folder), MacTmuxHostCopy.warm(copy) else {
            MacTmuxHostCopy.removeUnusedCopies(in: folder, keeping: [])
            return helper.executable
        }
        MacTmuxHostCopy.removeUnusedCopies(in: folder, keeping: Set([MacTmuxHostCopy.copyName(of: copy, in: folder)].compactMap { $0 }))
        logger.notice("The terminal host runs from its copy: \(copy, privacy: .public)")
        return copy
    }

    /// At the app's start, off the main thread: the helper's copy made and run once, so the first terminal after an
    /// update finds it ready, and copies nothing runs from removed. A host started before an update keeps the
    /// earlier copy it runs from.
    static func prepareHost(bundle: Bundle = .main, folder: URL? = MacTmuxHostCopy.folder()) {
        guard let helper = MacTmuxHostCopy.helper(of: bundle), let folder else { return }
        let copy = MacTmuxHostCopy.executable(of: helper.bundle, in: folder)
        if let copy { MacTmuxHostCopy.warm(copy) }
        MacTmuxHostCopy.removeUnusedCopies(in: folder, keeping: Set([copy.flatMap { MacTmuxHostCopy.copyName(of: $0, in: folder) }].compactMap { $0 }))
    }

    /// Ends this Mac's tmux server — every local terminal in it — and with it the host, for
    /// Settings ▸ Terminal. The job is taken out too, so nothing is left loaded.
    static func stopDefaultServer(tmux: String) {
        guard tmux == MacLocalTmux.executablePath() else { return }
        stopServer(tmux: tmux)
        confirmed.withLock { $0 = nil }
    }

    static func stopServer(tmux: String, label: String = label, serverArguments: [String] = [],
                           run: (_ executable: String, _ arguments: [String]) -> String? = { MacLocalTmux.run($0, $1) }) {
        // In turn, so a server being started isn't left without its host.
        turn.lock()
        defer { turn.unlock() }
        _ = run(tmux, serverArguments + ["kill-server"])
        _ = run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"])
        logger.notice("This Mac's tmux server was ended from Settings")
    }

    /// Takes a test's job away again.
    static func remove(label: String, jobURL: URL, run: (_ executable: String, _ arguments: [String]) -> String? = { MacLocalTmux.run($0, $1) }) {
        _ = run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"])
        try? FileManager.default.removeItem(at: jobURL)
    }
}
#endif
