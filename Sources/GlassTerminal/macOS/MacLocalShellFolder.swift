//
//  MacLocalShellFolder.swift
//  Glass Power Tools — GlassTerminal
//
//  Open Folder Here on a local pane (2026-10-08): the folder the shell is in, or a plain "not
//  known". A new local terminal opened from this one asks the same, to start there (W37,
//  `MacLocalTerminalStart`). The button used to fall back to the tmux client's folder and then
//  Home, so a pane in tmux opened Home whenever tmux did not answer, and a deleted folder did
//  nothing at all. No answer is unknown, never a stale value (967749f's rule), and every failure
//  says what to do.
//

#if os(macOS)
import Foundation
import os
import GlassTerminalEmulator

nonisolated enum MacLocalShellFolder: Equatable, Sendable {
    /// A folder that exists.
    case folder(String)
    /// The shell is in a folder that has since been moved or deleted.
    case missing(String)
    /// Nothing reliable answered: tmux did not, or the shell has exited.
    case unknown

    /// Where the shell is standing, whether or not the folder is still there.
    var path: String? {
        switch self {
        case .folder(let path), .missing(let path): path
        case .unknown: nil
        }
    }

    /// What is asked, injected so tests need neither tmux nor particular folders.
    struct Lookups: Sendable {
        /// tmux's `pane_current_path` for a session — the folder of whatever runs in its active
        /// pane, the same answer that names the tab — or nil when tmux did not answer.
        var tmuxDirectory: @Sendable (_ session: String) -> String?
        /// Whether a path is a folder that exists.
        var isFolder: @Sendable (_ path: String) -> Bool

        /// The server's tmux, read as the lookups are made: a test's stand-in is never this Mac's.
        @MainActor static var live: Lookups {
            let tmux = MacLocalTmux.server.executablePath
            return Lookups(
                tmuxDirectory: { session in
                    tmux().flatMap { MacLocalTmux.context(session: session, tmux: $0)?.directory }
                },
                isFolder: Lookups.folderExists
            )
        }

        static let folderExists: @Sendable (_ path: String) -> Bool = { path in
            var isDirectory = ObjCBool(false)
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
        }
    }

    /// Whether there is anything to ask: a shell that has exited is in no folder, but a tmux
    /// session can outlive the client this pane ran, so it is still asked.
    static func isAvailable(tmuxSession: String?, shellIsRunning: Bool) -> Bool {
        tmuxSession != nil || shellIsRunning
    }

    /// Where a local pane's shell is.
    /// - Parameters:
    ///   - tmuxSession: the session the pane runs in, or nil for a plain shell.
    ///   - shellIsRunning: whether the pane's own process is running.
    ///   - processDirectory: the shell process's folder (`proc_pidinfo`), else what the shell
    ///     reported (OSC 7) — `SwiftTermLocalProcessRuntime.currentWorkingDirectory`. Read only
    ///     for a plain shell that is running.
    @MainActor
    static func resolve(tmuxSession: String?, shellIsRunning: Bool,
                        processDirectory: () -> String?,
                        lookups: Lookups = .live) async -> MacLocalShellFolder {
        let source: Source
        if let tmuxSession {
            // The process here is the tmux client, which stays where the session started; only
            // tmux knows where the shell is now.
            source = .tmux(tmuxSession)
        } else if isAvailable(tmuxSession: nil, shellIsRunning: shellIsRunning) {
            source = .path(processDirectory())
        } else {
            // The runtime still holds the exited shell's last folder; that is not where anything is.
            source = .path(nil)
        }
        return await classify(source, lookups: lookups)
    }

    private enum Source: Sendable {
        case tmux(String)
        case path(String?)
    }

    /// Off the main actor: asking tmux spawns it, and a folder on a slow volume can take a while
    /// to look at.
    @concurrent
    private static func classify(_ source: Source, lookups: Lookups) async -> MacLocalShellFolder {
        let path: String?
        switch source {
        case .tmux(let session):
            path = lookups.tmuxDirectory(session)
            if path == nil { logger.error("The shell's folder: tmux gave none for \(session, privacy: .public)") }
        case .path(let reported):
            path = reported
        }
        guard let path, path.hasPrefix("/") else { return .unknown }
        guard lookups.isFolder(path) else {
            logger.notice("The shell's folder is gone: \(path, privacy: .private)")
            return .missing(path)
        }
        return .folder(path)
    }

    // MARK: A shell on another machine

    /// The pane runs ssh or mosh to another machine (2026-11-26): its shell is there, in a folder this Mac can't see,
    /// and the folder tmux and the process table have for the pane is the one ssh was started in, here. Open Folder
    /// in Editor opened that, so the Editor window holding it came forward instead of anything on the server. The
    /// machine itself says which folder (`TerminalRemoteShellSession`), asked over the Editor's connection to it.
    struct RemoteShell: Equatable, Sendable {
        /// What connects it, as it is known: "ssh", "mosh".
        let program: String
        /// The machine as the command line names it (`alpha` in `ssh alpha`); nil when it doesn't (mosh's client).
        let destination: String?
        /// The host name this Mac's ssh configuration gives the destination (`ssh -G`), when it differs from it.
        var hostName: String? = nil
        /// What tells the server which of its sessions is this tab's (2026-11-27): the ssh process, when it started,
        /// its connection's port here and the account it signs in as.
        var process: Int32? = nil
        var startedAt: Date? = nil
        var localPorts: [UInt16] = []
        var user: String? = nil

        /// The names a library machine may be known by, the command line's first.
        var names: [String] {
            [destination, hostName].compactMap { $0 }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        }

        var clue: TerminalRemoteShellSession.Clue {
            TerminalRemoteShellSession.Clue(program: program, process: process, startedAt: startedAt,
                                            localPorts: localPorts, user: user)
        }
    }

    /// What is asked to tell, injected as `Lookups` is.
    struct ProgramLookups: Sendable {
        /// The program in a session's active pane, as tmux names it, and the pane's shell's process.
        var tmuxForeground: @Sendable (_ session: String) -> (program: String?, shell: Int32?)?
        /// The program in the foreground of a shell's terminal: its process, and its arguments, each whole.
        var foreground: @Sendable (_ shell: Int32) -> Foreground?
        /// What this Mac's ssh configuration says of a destination (`ssh -G`, which connects to nothing): the host name
        /// ssh would connect to, on which port, as whom.
        var configuration: @Sendable (_ destination: String) -> TerminalSSHCommand.Configuration? = { _ in nil }
        /// When a process started, and the TCP connections it holds.
        var process: @Sendable (_ process: Int32) -> (startedAt: Date?, connections: [TerminalProcessTable.Connection]) = { _ in
            (nil, [])
        }

        @MainActor static var live: ProgramLookups {
            let tmux = MacLocalTmux.server.executablePath
            return ProgramLookups(
                tmuxForeground: { session in
                    guard let tmux = tmux(),
                          let output = MacLocalTmux.run(tmux, ["-u", "display-message", "-p", "-t", "=" + session + ":",
                                                               "#{pane_current_command}\t#{pane_pid}"]) else { return nil }
                    let fields = output.trimmingCharacters(in: .newlines).split(separator: "\t", omittingEmptySubsequences: false)
                    guard fields.count == 2 else { return nil }
                    return (fields[0].isEmpty ? nil : String(fields[0]), Int32(fields[1]).flatMap { $0 > 0 ? $0 : nil })
                },
                foreground: { shell in
                    TerminalProcessTable.foregroundGroup(ofShell: shell).flatMap(Foreground.init(process:))
                },
                configuration: { destination in
                    MacLocalTmux.run("/usr/bin/ssh", ["-G", "--", destination])
                        .map(TerminalSSHCommand.configuration(from:))
                },
                process: { process in
                    (TerminalProcessTable.startTime(of: process), TerminalProcessTable.connections(of: process))
                }
            )
        }
    }

    /// The program in a terminal's foreground.
    struct Foreground: Equatable, Sendable {
        /// Its process group's leader.
        var process: Int32?
        /// Its arguments, each whole, its name first.
        var arguments: [String]

        /// The process's, from the process table; nil where they can't be read.
        init?(process: Int32) {
            guard let arguments = TerminalProcessTable.arguments(of: process) else { return nil }
            self.init(process: process, arguments: arguments)
        }

        init(process: Int32?, arguments: [String]) {
            self.process = process
            self.arguments = arguments
        }
    }

    /// Whether the pane's shell is on another machine, and which. Nil for a shell here, and when nothing answered.
    /// - Parameters:
    ///   - plainForeground: the foreground program in a pane outside tmux
    ///     (`SwiftTermLocalProcessRuntime.foregroundProcess`). Read only for a plain shell that is running.
    @MainActor
    static func remoteShell(tmuxSession: String?, shellIsRunning: Bool, plainForeground: () -> Foreground?,
                            lookups: ProgramLookups = .live) async -> RemoteShell? {
        let source: ProgramSource
        if let tmuxSession {
            source = .tmux(tmuxSession)
        } else if shellIsRunning, let foreground = plainForeground() {
            source = .foreground(foreground)
        } else {
            return nil
        }
        return await remoteShell(from: source, lookups: lookups)
    }

    private enum ProgramSource: Sendable {
        case tmux(String)
        case foreground(Foreground)
    }

    /// Off the main actor: asking tmux and ssh spawns them.
    @concurrent
    private static func remoteShell(from source: ProgramSource, lookups: ProgramLookups) async -> RemoteShell? {
        let program: String
        let foreground: Foreground?
        switch source {
        case .tmux(let session):
            guard let pane = lookups.tmuxForeground(session), let named = pane.program else { return nil }
            program = named
            foreground = TerminalSSHCommand.isRemoteShell(named) ? pane.shell.flatMap(lookups.foreground) : nil
        case .foreground(let given):
            guard let first = given.arguments.first else { return nil }
            program = first
            foreground = given
        }
        guard TerminalSSHCommand.isRemoteShell(program) else { return nil }
        let destination = foreground.flatMap { TerminalSSHCommand.destination(in: $0.arguments) }
        let configuration = destination.flatMap(lookups.configuration)
        let hostName = configuration?.hostName
        var remote = RemoteShell(program: TerminalSSHCommand.knownName(program), destination: destination,
                                 hostName: hostName == destination ? nil : hostName)
        if let process = foreground?.process {
            let facts = lookups.process(process)
            let port = configuration?.port ?? 22
            remote.process = process
            remote.startedAt = facts.startedAt
            remote.localPorts = facts.connections.filter { $0.remotePort == port }.map(\.localPort)
            remote.user = configuration?.user
        }
        return remote
    }

    /// What the pane says when the folder does not open: what happened, and what to do.
    struct Problem: Equatable, Sendable {
        let title: String
        let message: String
        /// The shell's folder on the other machine in the Editor, when that machine is in the library.
        var offer: Offer? = nil

        struct Offer: Equatable, Sendable {
            /// The button: "Open the Folder in Editor".
            let title: String
            /// The machine's Terminal service, which the Editor reaches it by.
            let serverID: UUID
            /// What tells the machine which of its shells is this tab's.
            let clue: TerminalRemoteShellSession.Clue
        }
    }

    /// A pane whose shell is on another machine, for Open Folder Here: its folder is there, where Finder can't open
    /// it; the Editor can, by way of the machine, when `machine` is in the library (2026-11-26, the owner's choice;
    /// the folder rather than the machine's home since 2026-11-27). Open Folder in Editor goes straight there
    /// instead, and says this only for a machine not in the library.
    static func problem(for remote: RemoteShell, machine: (name: String, serverID: UUID)?) -> Problem {
        let name = machine?.name ?? remote.destination
        let program = remote.program
        guard let name else {
            return Problem(title: "This Tab Is on Another Machine",
                           message: "This tab is connected to another machine, so its folder is there, where this Mac can’t see it.")
        }
        guard let machine else {
            return Problem(
                title: "This Tab Is Connected to \(name)",
                message: "This tab is running \(program), so its folder is on \(name), where this Mac can’t see it. "
                    + "Add \(name) to your library to open its files in the Editor."
            )
        }
        return Problem(
            title: "This Tab Is Connected to \(name)",
            message: "This tab is running \(program), so its folder is on \(name), where Finder can’t open it.",
            offer: Problem.Offer(title: "Open the Folder in Editor", serverID: machine.serverID, clue: remote.clue)
        )
    }

    /// Opens a folder that exists in Finder. Anything else, including the opener's refusal, comes
    /// back as a message to show; nothing fails silently.
    /// - Parameter opener: `NSWorkspace.open`, whose false is all it says about a failure.
    @MainActor
    static func open(_ folder: MacLocalShellFolder, with opener: (URL) -> Bool) -> Problem? {
        switch folder {
        case .folder(let path):
            // `open`, not `activateFileViewerSelecting`: selecting shows the folder highlighted
            // inside its *parent*, which is the wrong place — the point of the control is to
            // arrive where the shell already is. Opening the URL shows that directory's contents.
            guard opener(URL(filePath: path, directoryHint: .isDirectory)) else {
                logger.error("Open Folder Here: the system did not open \(path, privacy: .private)")
                return Problem(
                    title: "Couldn’t Open the Folder",
                    message: "Finder didn’t open “\(displayed(path))”. Try again, or type “open .” in the terminal."
                )
            }
            return nil
        case .missing(let path):
            return Problem(
                title: "This Folder No Longer Exists",
                message: "The shell is in “\(displayed(path))”, which may have been moved or deleted. Use cd to go to a folder that exists, then try again."
            )
        case .unknown:
            return Problem(
                title: "Couldn’t Find This Shell’s Folder",
                message: "Try again in a moment, or type “open .” in the terminal."
            )
        }
    }

    private static func displayed(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }

    private static let logger = Logger(subsystem: "sh.glas", category: "terminal")
}
#endif
