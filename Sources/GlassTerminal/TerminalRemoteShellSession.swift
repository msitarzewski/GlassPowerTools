//
//  TerminalRemoteShellSession.swift
//  Glass Power Tools — GlassTerminal
//
//  The folder a local tab's ssh shell is in on the server (2026-11-27; the owner, on 0.4.652's Open alpha’s Home
//  Folder in Editor: it opened the server's home, not the folder the shell was in). This Mac can't see that folder:
//  for the tab, tmux and the process table have the one ssh started in, here, and bash on a Linux server tells the
//  terminal nothing (no OSC 7, and inside tmux, whose TERM Debian's prompt doesn't know, no title either). The
//  server knows. Over the Editor's own connection, `script` lists the account's interactive SSH sessions — the shell
//  sshd started for each (a session leader whose terminal is its `SSH_TTY`, which leaves out a tmux pane's shell that
//  inherited another session's variables), its `SSH_CONNECTION`, when it started, and the folder of whatever is in
//  its terminal's foreground, asking tmux when that is a tmux client — and `session(in:for:)` picks the one this
//  tab's ssh made: by its connection's port on this Mac, else by when it started. Tried on the test VM (Ubuntu,
//  tmux 3.6): ssh straight to it, through a ProxyCommand, two sessions on one shared connection, tmux on the server
//  with and without `-L`, and a folder deleted under the shell.
//

import Foundation

public nonisolated enum TerminalRemoteShellSession {
    /// What this Mac knows about the tab's ssh.
    public struct Clue: Equatable, Sendable {
        /// "ssh" or "mosh", as `TerminalSSHCommand.knownName` gives it.
        public var program: String
        /// The ssh process here: the foreground group's leader in the tab's terminal.
        public var process: Int32?
        /// When it started, by this Mac's clock.
        public var startedAt: Date?
        /// Its own connections' ports on this Mac, to the port it connects to: what the server sees as the session's
        /// client port unless something between them changes it. None through a ProxyCommand or a shared connection.
        public var localPorts: [UInt16]
        /// The account it signs in as (`ssh -G`).
        public var user: String?

        public init(program: String, process: Int32? = nil, startedAt: Date? = nil, localPorts: [UInt16] = [],
                    user: String? = nil) {
            self.program = program
            self.process = process
            self.startedAt = startedAt
            self.localPorts = localPorts
            self.user = user
        }

        /// The same ssh asked about again: one window, one look.
        public var key: String {
            "\(program) \(process.map(String.init) ?? "-") \(startedAt.map { String($0.timeIntervalSince1970) } ?? "-")"
        }
    }

    /// One interactive SSH session on the server, as `script` lists it.
    public struct Session: Equatable, Sendable {
        /// The shell sshd started.
        public var shell: Int
        /// Seconds since 1970, by the server's clock, to the second.
        public var startedAt: Int
        /// The port of the session's connection on the computer it came from.
        public var clientPort: UInt16?
        public var terminal: String
        /// What runs in the terminal's foreground: "bash", "vim", "tmux: client".
        public var foreground: String
        public var folder: Folder

        public enum Folder: Equatable, Sendable {
            case path(String)
            /// Deleted or moved since the shell went there.
            case gone(String)
            /// The foreground program's folder couldn't be read: another account's (`sudo -s`).
            case unknown
            /// A tmux client is in the foreground, and its tmux didn't say which folder its pane is in.
            case tmuxSilent
        }

        public init(shell: Int, startedAt: Int, clientPort: UInt16?, terminal: String, foreground: String,
                    folder: Folder) {
            self.shell = shell
            self.startedAt = startedAt
            self.clientPort = clientPort
            self.terminal = terminal
            self.foreground = foreground
            self.folder = folder
        }
    }

    /// What the server said.
    public struct Listing: Equatable, Sendable {
        /// Its clock when it was asked, in seconds since 1970: how far it is from this Mac's.
        public var now: Int
        /// The account the Editor is signed in as.
        public var user: String?
        public var sessions: [Session]
    }

    /// Why the folder wasn't found, in words for the person who asked.
    public struct Failure: LocalizedError, Equatable, Sendable {
        public enum Reason: Equatable, Sendable {
            case notLinux
            case noAnswer
            case mosh
            case otherAccount(tab: String, editor: String)
            case notFound
            case ambiguous
            case gone(String)
            case unknownFolder
            case tmuxSilent
        }

        public let reason: Reason
        public let machine: String

        public init(_ reason: Reason, on machine: String) {
            self.reason = reason
            self.machine = machine
        }

        public var errorDescription: String? {
            switch reason {
            case .notLinux:
                "\(machine) doesn’t list its programs the way Linux does, so this tab’s folder there couldn’t be found."
            case .noAnswer:
                "\(machine) didn’t say which shells it runs."
            case .mosh:
                "This tab runs mosh, and a shell that mosh starts on \(machine) can’t be told from the others."
            case .otherAccount(let tab, let editor):
                "This tab is signed in to \(machine) as \(tab), and the Editor signs in as \(editor), which can’t see that account’s shells."
            case .notFound:
                "No shell on \(machine) came from this tab."
            case .ambiguous:
                "More than one shell on \(machine) could be this tab’s."
            case .gone(let path):
                "This tab’s folder on \(machine), “\(path)”, no longer exists."
            case .unknownFolder:
                "\(machine) didn’t say which folder this tab’s shell is in."
            case .tmuxSilent:
                "This tab runs tmux on \(machine), and tmux didn’t say which folder its pane is in."
            }
        }
    }

    /// The folder this tab's shell is in on `machine`, asked over a connection to it that `run` runs a command line on
    /// (given at most a time), answering with its exit status and standard output.
    @MainActor
    public static func folder(for clue: Clue, on machine: String,
                              run: @MainActor (String, Duration) async throws -> (status: Int?, output: Data)) async throws -> String {
        // mosh-server makes the shell's terminal itself, so the shell's SSH_TTY, left from the ssh that started
        // mosh-server, is never its own.
        guard clue.program != "mosh" else { throw Failure(.mosh, on: machine) }
        let sent = Date()
        let answer = try await run(commandLine, .seconds(20))
        let answered = Date()
        // A machine that doesn't say how a command ended still says `end` when this one finished.
        guard answer.status ?? 0 == 0 else { throw Failure(.noAnswer, on: machine) }
        let listing = try listing(from: String(decoding: answer.output, as: UTF8.self), machine: machine)
        // The server's clock was read in between.
        let askedAt = sent.addingTimeInterval(answered.timeIntervalSince(sent) / 2)
        return try folder(of: session(in: listing, for: clue, askedAt: askedAt, machine: machine), machine: machine)
    }

    /// The folder `session`'s shell is in.
    static func folder(of session: Session, machine: String) throws -> String {
        switch session.folder {
        case .path(let path): return path
        case .gone(let path): throw Failure(.gone(path), on: machine)
        case .unknown: throw Failure(.unknownFolder, on: machine)
        case .tmuxSilent: throw Failure(.tmuxSilent, on: machine)
        }
    }

    // MARK: Which session

    /// How far from its ssh's start, either way, a session may have started to be that ssh's: signing in with a
    /// password or a second factor takes a while. The server's start times are to the second and its clock is read to
    /// the second, so a few seconds early is still on time.
    static let startWindow: ClosedRange<TimeInterval> = -10...120
    /// Sessions whose starts are closer than this to one another can't be told apart by time.
    static let startMargin: TimeInterval = 2

    /// The session `clue`'s ssh made: the one whose connection has its port here, else the one that started nearest
    /// to when it did, by the server's clock.
    /// - Parameter askedAt: when, by this Mac's clock, the server read its own; the difference is how far apart the
    ///   two clocks are (the test VM's had once fallen four days behind).
    static func session(in listing: Listing, for clue: Clue, askedAt: Date, machine: String) throws -> Session {
        if let tab = clue.user, let editor = listing.user, tab != editor, editor != "root" {
            throw Failure(.otherAccount(tab: tab, editor: editor), on: machine)
        }
        var pool = listing.sessions
        if !clue.localPorts.isEmpty {
            let byPort = pool.filter { session in session.clientPort.map(clue.localPorts.contains) ?? false }
            if byPort.count == 1 { return byPort[0] }
            // Sessions on one shared connection (ControlMaster) all have its port.
            if !byPort.isEmpty { pool = byPort }
        }
        guard let started = clue.startedAt else {
            throw Failure(pool.isEmpty ? .notFound : .ambiguous, on: machine)
        }
        let skew = TimeInterval(listing.now) - askedAt.timeIntervalSince1970
        let expected = started.timeIntervalSince1970 + skew
        let near = pool
            .map { (session: $0, offset: TimeInterval($0.startedAt) - expected) }
            .filter { startWindow.contains($0.offset) }
            .sorted { abs($0.offset) < abs($1.offset) }
        guard let best = near.first else { throw Failure(.notFound, on: machine) }
        if near.count > 1, abs(near[1].offset) - abs(best.offset) < startMargin {
            throw Failure(.ambiguous, on: machine)
        }
        return best.session
    }

    // MARK: Asking the server

    /// `script` for a login shell of any kind to run: fish reads `'\''` as POSIX shells do.
    static var commandLine: String { "sh -c " + TerminalTmux.quoted(script) }

    /// A POSIX shell script for Linux's /proc. Its lines: `now <seconds>`, `user <account>`, then `no-proc` alone where
    /// there is no /proc; one `session` line a session, its fields separated by tabs — the shell's process, when it
    /// started (seconds since 1970), `SSH_CONNECTION`, its terminal, the foreground program's name, where the folder
    /// came from (`shell`, `tmux`, `tmux-silent`, `gone`) and the folder; then `end`, so that a listing cut short is
    /// never taken for a whole one. Only processes this account may read are read; nothing is changed.
    static let script = #"""
        LC_ALL=C
        echo "now $(date +%s)"
        echo "user $(id -un)"
        [ -r /proc/stat ] || { echo "no-proc"; exit 0; }
        boot=$(awk '$1 == "btime" { print $2 }' /proc/stat)
        hz=$(getconf CLK_TCK 2>/dev/null) || hz=100
        [ "$hz" -gt 0 ] 2>/dev/null || hz=100
        nl='
        '
        for d in /proc/[0-9]*; do
          pid=${d#/proc/}
          IFS= read -r s 2>/dev/null < "$d/stat" || continue
          set -f
          set -- ${s##*) }
          set +f
          [ "$4" = "$pid" ] && [ "$5" != 0 ] && [ "$6" -gt 0 ] 2>/dev/null || continue
          started=$((boot + ${20} / hz))
          fg=$6
          conn=$(tr '\0' '\n' 2>/dev/null < "$d/environ" | sed -n 's/^SSH_CONNECTION=//p')
          [ -n "$conn" ] || continue
          sshtty=$(tr '\0' '\n' 2>/dev/null < "$d/environ" | sed -n 's/^SSH_TTY=//p')
          tty=$(readlink "$d/fd/0" 2>/dev/null)
          [ -n "$tty" ] && [ "$tty" = "$sshtty" ] || continue
          comm=
          IFS= read -r comm 2>/dev/null < "/proc/$fg/comm"
          from=shell
          folder=$(readlink "/proc/$fg/cwd" 2>/dev/null)
          case $comm in
          tmux*)
            from=tmux-silent
            option= socket= previous=
            IFS=$nl
            set -f
            for word in $(tr '\0' '\n' 2>/dev/null < "/proc/$fg/cmdline"); do
              case $previous in -L|-S) option=$previous socket=$word ;; esac
              case $word in -L?*|-S?*) option=${word%"${word#??}"} socket=${word#??} ;; esac
              previous=$word
            done
            set +f
            unset IFS
            if [ -n "$option" ]; then
              pane=$(tmux "$option" "$socket" display-message -c "$tty" -p '#{pane_current_path}' 2>/dev/null)
            else
              pane=$(tmux display-message -c "$tty" -p '#{pane_current_path}' 2>/dev/null)
            fi
            folder=
            [ -n "$pane" ] && { from=tmux; folder=$pane; }
            ;;
          esac
          [ -z "$folder" ] || [ -d "$folder" ] || from=gone
          printf 'session\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$pid" "$started" "$conn" "$tty" "$comm" "$from" "$folder"
        done
        echo end
        """#

    /// What `script` printed, read strictly: it comes from the server, so a line that isn't as written is left out,
    /// and an answer without its `now` or its `end` is no answer.
    static func listing(from output: String, machine: String) throws -> Listing {
        var now: Int?
        var user: String?
        var sessions: [Session] = []
        var ended = false
        for line in output.split(separator: "\n", omittingEmptySubsequences: true) {
            if line == "no-proc" { throw Failure(.notLinux, on: machine) }
            if line == "end" {
                ended = true
                break
            }
            if line.hasPrefix("now ") {
                now = Int(line.dropFirst(4))
            } else if line.hasPrefix("user ") {
                let name = line.dropFirst(5)
                user = name.isEmpty ? nil : String(name)
            } else if line.hasPrefix("session\t"), let session = session(from: line) {
                sessions.append(session)
            }
        }
        guard ended, let now else { throw Failure(.noAnswer, on: machine) }
        return Listing(now: now, user: user, sessions: sessions)
    }

    private static func session(from line: Substring) -> Session? {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard fields.count >= 8, let shell = Int(fields[1]), shell > 0, let started = Int(fields[2]) else { return nil }
        // SSH_CONNECTION: client address, client port, server address, server port.
        let connection = fields[3].split(separator: " ")
        let clientPort = connection.count == 4 ? UInt16(connection[1]) : nil
        // A folder's name may hold a tab; the folder is the last field.
        let path = fields[7...].joined(separator: "\t")
        let folder: Session.Folder
        switch fields[6] {
        case "shell", "tmux":
            folder = path.hasPrefix("/") ? .path(path) : .unknown
        case "gone":
            let deleted = " (deleted)"
            folder = .gone(path.hasSuffix(deleted) ? String(path.dropLast(deleted.count)) : path)
        case "tmux-silent":
            folder = .tmuxSilent
        default:
            return nil
        }
        return Session(shell: shell, startedAt: started, clientPort: clientPort, terminal: String(fields[4]),
                       foreground: String(fields[5]), folder: folder)
    }
}
