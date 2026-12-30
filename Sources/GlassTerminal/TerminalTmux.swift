//
//  TerminalTmux.swift
//  Glass Power Tools — GlassTerminal
//
//  D44 (2026-10-01): a terminal that outlives the device. With the server's tmux setting on, each
//  terminal is its own tmux session — `glass-1`, `glass-2` — so a suspended app, a dropped network
//  or a closed lid leaves the work running on the host, and any device can attach to it again.
//
//  Everything here is text: the commands Glass sends and the parsing of what tmux answers. The
//  terminal still opens the ordinary PTY shell; the attach line is typed into it, the way a
//  workgroup's startup command is, because the PTY channel only ever asks for a shell.
//
//  **Every command goes through `sh -c`.** An exec channel runs the user's login shell, and fish
//  does not read `{ …; }` or `2>/dev/null ||` chains the way sh does. The typed attach line is the
//  one exception — it is typed into whatever shell the host gives — so it sticks to syntax bash,
//  zsh and fish all share: `command -v`, `&&`, `exec`, single quotes.
//
//  **Every tmux runs with `-u`.** Without a UTF-8 locale tmux prints the tabs in its `-F` answers
//  as `_`, and an SSH command on a Mac has no locale: every listing read as "no sessions", so a
//  new terminal took `glass-1` and joined the one running there (2026-10-08 — the iPhone and the
//  Vision Pro, connecting to a Mac). `-u` says the terminal is UTF-8 whatever the locale.
//

import Foundation

enum TerminalTmux {
    /// The prefix of the sessions Glass names. Sessions with other names are the user's own.
    nonisolated static let namePrefix = "glass-"

    /// One tmux session on a host.
    struct Session: Equatable, Sendable, Identifiable {
        var name: String
        /// Clients attached right now, on any device.
        var attachedClients: Int
        var windows: Int
        var lastActivity: Date?
        /// The tmux server running it: the same for every session of one listing (W6).
        var server: Server? = nil
        /// The name a tab gave it (`@glass-name`), held to what a tab can show.
        var givenName: String? = nil
        /// What its active pane shows: the title a program set (never tmux's default, the host
        /// name), the folder it is in, and the program in front.
        var title: String? = nil
        var directory: String? = nil
        var command: String? = nil
        /// The front program's command line, down to the words that tell an agent (`TerminalAgent.identifyingWords`):
        /// tmux says only a program's name, and Claude Code's own installer names its program for its version
        /// (`2.1.318`), its title the task once it has one (2026-11-16). Nil where the host's `ps` can't say.
        var programArguments: String? = nil
        /// The home folder of the account that listed it, so a folder is named as a tab names it.
        var home: String? = nil
        /// The repository and branch its active pane is in (W11): kept on the session by the tab
        /// that last showed it (`@glass-repo`, `@glass-branch`), or on this Mac read from the folder.
        var repository: TerminalRepository? = nil
        /// A bell rang in it that no device has shown since (`bellOption`).
        var bell = false
        /// When tmux made it, in seconds (`#{session_created}`): with the name, which session this is. A name comes
        /// back — after a restart every `glass-N` is free again, and the lowest free one is the next one made — and
        /// a terminal that met an earlier session by that name is not this one's (the owner, 2026-11-19).
        var created: Int? = nil
        /// Agent tabs: the session whose agent opened this one's tab, by name and when it was made (`driverOption`).
        /// Every device lists it under that one, and opens it with it (the owner, 2026-11-28).
        var driver: Lead? = nil
        /// The window it is in and its place there, as kept on it (`windowOption`, D113 phase 2); nil where none was
        /// kept yet.
        var window: WindowPlace? = nil
        /// The name that window was given (`windowNameOption`); nil for none.
        var windowName: String? = nil
        /// Its Mac tab is allowed to coordinate, as that Mac's app keeps on it (`coordinationOption`, D124).
        var coordinates = false
        var id: String { name }
        var isGlass: Bool { TerminalTmux.glassNumber(name) != nil }

        /// Whether this is the session a terminal met as `name` made at `created`. A terminal that never learnt when
        /// its session was made, or a listing that doesn't say, goes by the name alone.
        nonisolated func isSession(_ name: String, created: Int?) -> Bool {
            self.name == name && (created == nil || self.created == nil || self.created == created)
        }

        /// What Active and a tab showing it call it (`TerminalSessionNaming`).
        var displayName: String {
            TerminalSessionNaming.name(given: givenName, title: title, directory: directory, home: home, session: name,
                                       repository: repository)
        }
    }

    /// Why sessions a terminal had are gone, as far as the machine can tell (the owner, 2026-11-19: "We should let the
    /// user know that we lost the tmux session … right now I'd be wondering why my sessions didn't restore. Maybe check
    /// uptime, or check how long the tmux daemon has been running?").
    nonisolated enum EndedReason: Equatable, Sendable {
        /// The machine started after the sessions were made: a restart ended tmux (this Mac's boot time).
        case machineRestarted(at: Date)
        /// The machine's tmux server started after the sessions were made: tmux was restarted, or the machine was.
        case tmuxRestarted(at: Date)
        /// No tmux server runs there now.
        case tmuxNotRunning
        /// tmux runs as it did: the sessions were ended (an `exit`, End, or `kill-session`).
        case ended

        /// What happened, as one sentence about `them`, on `machine` (nil for this Mac).
        nonisolated func sentence(machine: String?, now: Date = .now) -> String {
            let there = machine.map { " on \($0)" } ?? ""
            switch self {
            case .machineRestarted(let at):
                return "\(machine ?? "Your Mac") restarted at \(Self.time(at, now: now)), which ended their tmux sessions and everything running in them."
            case .tmuxRestarted(let at):
                return "tmux\(there) was restarted at \(Self.time(at, now: now))\(machine == nil ? "" : " (\(machine!) itself may have restarted)"), which ended their sessions and everything running in them."
            case .tmuxNotRunning:
                return "tmux isn't running\(there) now, so their sessions have ended, with everything running in them."
            case .ended:
                return "Their tmux sessions\(there) were ended."
            }
        }

        /// A time today as "10:22 AM", another day with its date.
        nonisolated static func time(_ date: Date, now: Date) -> String {
            Calendar.current.isDate(date, inSameDayAs: now)
                ? date.formatted(date: .omitted, time: .shortened) : date.formatted(date: .abbreviated, time: .shortened)
        }
    }

    /// Why a session made at `created` is no longer in `listed`: tmux started after it, none runs, or it was ended.
    nonisolated static func whyEnded(created: Int?, listed: [Session]) -> EndedReason {
        guard !listed.isEmpty else { return .tmuxNotRunning }
        if let created, let server = listed.compactMap(\.server).first, server.startTime > created {
            return .tmuxRestarted(at: Date(timeIntervalSince1970: TimeInterval(server.startTime)))
        }
        return .ended
    }

    /// One tmux server, told apart from every other by its process, when it started and its
    /// socket. Two listings naming the same server list the same sessions however they were
    /// reached — this Mac's own, and this Mac reached over SSH as a host in the library (W6).
    struct Server: Equatable, Hashable, Sendable {
        var pid: Int
        var startTime: Int
        var socketPath: String
    }

    enum Listing: Equatable, Sendable {
        /// tmux is not installed on the host.
        case unavailable
        /// tmux is there; an empty list when no server is running.
        case sessions([Session])
        /// tmux answered with something other than a list — an error, or lines that do not read as
        /// sessions. Never "no sessions": a name chosen from it could be one already running.
        case failed
    }

    private nonisolated static let missingMarker = "__glass_no_tmux__"
    private nonisolated static let failedMarker = "__glass_tmux_failed__"
    private nonisolated static let completeMarker = "__glass_tmux_list_complete__"
    /// Starts the line after a listing that says whose home the listing ran in: `sh` knows it, and
    /// tmux formats cannot read the environment.
    private nonisolated static let homeMarker = "__glass_home__"
    /// Starts the line after a listing that says what a Mac's Glass app keeps on its own machine (`appFile`): its
    /// process, its device in the shared layout, its executable's name and the windows it holds; then what that process
    /// runs now, as `ps` says, so an app that quit or crashed is told from one that runs (2026-12-02).
    nonisolated static let appMarker = "__glass_app__"

    /// The file, in the home folder, a Mac's Glass app keeps itself in (2026-12-02): every device that asks the machine
    /// what runs there reads which of the shared layout's windows the app holds, and a window it doesn't hold — or whose
    /// app no longer runs — isn't listed as open (the owner, 2026-12-01, of windows a crash left listed: "we need to make
    /// sure they're short lived"). A file, not a tmux option: a Mac whose terminals aren't kept in tmux runs no tmux
    /// server to hold one, and a server that ends with its last session would take it along.
    nonisolated static let appFile = "Library/Application Support/Glass Power Tools/Open Windows"

    /// What a Mac's app keeps on its machine (`appFile`), as a listing read it.
    nonisolated struct App: Equatable, Sendable {
        var pid: Int
        /// Its device in the shared layout.
        var device: String
        /// Its executable's file name.
        var executable: String
        /// The layout's windows it holds.
        var windows: [UUID]
        /// What that process runs now, as `ps` said: nil when no process has that id.
        var running: String?

        /// The app that kept it still runs: its process runs the same executable, not another that took its id. macOS's
        /// `ps` says the executable's whole path; a name it cut to the kernel's 16 bytes still counts.
        nonisolated var isRunning: Bool {
            guard let running else { return false }
            let name = (running as NSString).lastPathComponent
            return name == executable || (name.utf8.count >= 15 && !running.contains("/") && executable.hasPrefix(name))
        }

        /// `appFile`'s contents: `pid device executable windows`, the executable's name percent-encoded so it holds no
        /// space, the windows' ids joined by commas. Nil for a device id `sh` would split.
        nonisolated var fileContents: String? {
            guard pid > 0, !device.isEmpty, !device.contains(where: { $0.isWhitespace || !$0.isASCII }),
                  let name = executable.addingPercentEncoding(withAllowedCharacters: .alphanumerics), !name.isEmpty
            else { return nil }
            return "\(pid) \(device) \(name) " + windows.map(\.uuidString).joined(separator: ",") + "\n"
        }
    }

    /// The app a listing says its machine keeps (`appMarker`); nil when none does, or its line doesn't read.
    nonisolated static func parseApp(_ output: String) -> App? {
        for line in output.split(whereSeparator: \.isNewline) where line.hasPrefix(appMarker + "\t") {
            let fields = line.dropFirst(appMarker.count + 1)
                .split(separator: "\t", maxSplits: 4, omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 5, let pid = Int(fields[0]), pid > 0, !fields[1].isEmpty,
                  let executable = fields[2].removingPercentEncoding, !executable.isEmpty else { return nil }
            let running = fields[4].trimmingCharacters(in: .whitespaces)
            return App(pid: pid, device: fields[1], executable: executable,
                       windows: fields[3].split(separator: ",").compactMap { UUID(uuidString: String($0)) },
                       running: running.isEmpty ? nil : running)
        }
        return nil
    }

    /// The app its machine keeps (`appFile`), if a number starts it, and what its process runs now. Run with a listing
    /// and when no server runs: a Mac with no tmux session can still hold windows.
    nonisolated static var appScript: String {
        "set -- $(cat \"$HOME/\(appFile)\" 2>/dev/null); "
            + "case \"$1\" in ''|*[!0-9]*) ;; *) printf '\(appMarker)\\t%s\\t%s\\t%s\\t%s\\t%s\\n' "
            + "\"$1\" \"$2\" \"$3\" \"$4\" \"$(ps -p \"$1\" -o comm= 2>/dev/null)\" ;; esac"
    }

    /// Starts a line after a listing with one session's front program's command line: the session's name, then the line
    /// (`programsScript`).
    nonisolated static let sessionProgramMarker = "__glass_session_program__"
    /// Between the host's processes and its sessions' panes, in what `programsScript` reads.
    private nonisolated static let panesMarker = "__glass_panes__"

    /// The user option a session's given name is kept in (W6): set when its tab is renamed, read
    /// by every device's Active and by a tab attaching to it.
    nonisolated static let givenNameOption = "@glass-name"

    /// The user options the repository and branch a tab found are kept in (W11), so every
    /// device's Active says them for the session.
    nonisolated static let repositoryOption = "@glass-repo"
    nonisolated static let branchOption = "@glass-branch"

    /// The user option a session's bell is kept in (the owner, 2026-11-15, on the iPhone: Active "doesn't highlight
    /// which terminals need attention"): set by the session's own `alert-bell` hook as the bell passes through tmux,
    /// whoever is attached, none included; cleared by the device that shows the terminal. Every device's Active reads
    /// it, so a terminal open on the Mac, or rung while the phone was put away, says so everywhere.
    nonisolated static let bellOption = "@glass-bell"

    /// Agent tabs: the user option on a worker's session naming its driver's — the session whose agent opened the
    /// worker's tab (`glass open`) — as `name:created` (tmux allows no `:` in a name). Set by the Mac that opened it;
    /// every device's Active lists the worker under its driver while the driver runs, and opening the driver opens it
    /// too (the owner, 2026-11-28: the Vision Pro's "main tab didn't spawn its kids automatically").
    nonisolated static let driverOption = "@glass-driver"

    /// Windows that follow each other (D113 phase 2; the owner, 2026-12-02: "more the tmux host leads"): the window a
    /// session is in, kept on the session, so every device showing it reads one answer from the machine it runs on —
    /// a Mac's own tmux or any server's — and none needs another device or iCloud to agree. `<window id>:<place>`, or
    /// `none` for a session closed out of every window (it keeps running, under Active's "Not in a Window").
    nonisolated static let windowOption = "@glass-window"
    /// The name the window was given, on each of its sessions; unset for none.
    nonisolated static let windowNameOption = "@glass-window-name"

    /// Agent tabs from the person's other devices (D124): `1` on a session whose Mac tab is allowed to coordinate,
    /// written by that Mac's app as the tab's switch changes, so Vision Pro, iPad and iPhone show the switch as it is.
    /// Shown only: the Mac allows by the tab's own role, never by this.
    nonisolated static let coordinationOption = "@glass-coordination"
    /// Starts a line after a listing with a session's name and its `coordinationOption` (empty where unset). Lines of
    /// their own, not fields of the listing's: every listing line and test keeps its shape, and only plain variables, as
    /// the listing's own, so any tmux that lists answers them.
    nonisolated static let coordinatingMarker = "__glass_coordinating__"

    /// The listing's coordination lines, one a session.
    nonisolated static func coordinatingScript(run: String) -> String {
        "\(run) list-sessions -F '\(coordinatingMarker)\t#{session_name}\t#{\(coordinationOption)}' 2>/dev/null"
    }

    /// What a session's `windowOption` says.
    nonisolated enum WindowPlace: Equatable, Hashable, Sendable {
        /// In this window, at this place (lower first).
        case window(UUID, place: Int)
        /// Closed out of every window: its session runs on, in none. (Not `none`, which an optional place would read
        /// as no place at all.)
        case noWindow

        nonisolated static let noneValue = "none"

        /// Reads the option; nil for an empty value or one Glass didn't write.
        nonisolated init?(optionValue value: String) {
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if text == Self.noneValue {
                self = .noWindow
                return
            }
            let parts = text.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, let id = UUID(uuidString: String(parts[0])), let place = Int(parts[1]),
                  (0...9_999).contains(place) else { return nil }
            self = .window(id, place: place)
        }

        nonisolated var optionValue: String {
            switch self {
            case .window(let id, let place): "\(id.uuidString.lowercased()):\(place)"
            case .noWindow: Self.noneValue
            }
        }

        /// The window, for one in a window.
        nonisolated var windowID: UUID? {
            if case .window(let id, _) = self { id } else { nil }
        }
    }

    /// One session's window to keep on it.
    nonisolated struct WindowKeep: Equatable, Sendable {
        var session: String
        var place: WindowPlace
        /// The window's given name; nil takes any away. Not written with `onlyIfUnset`.
        var name: String?
        /// Kept only where no window is kept yet: a session claimed for the first time, which a device that got there
        /// first may have claimed already.
        var onlyIfUnset = false

        nonisolated init(session: String, place: WindowPlace, name: String?, onlyIfUnset: Bool = false) {
            self.session = session
            self.place = place
            self.name = name
            self.onlyIfUnset = onlyIfUnset
        }
    }

    /// tmux's argv keeping each session's window on it, in one run: nil when none is a name tmux would take. A name
    /// is held to one line, as a tab's is. A claim made only where none is kept goes through `if-shell -F`, whose
    /// command tmux reads again, so only for a session whose name needs no quoting there; another is claimed outright.
    nonisolated static func windowArguments(_ keeps: [WindowKeep]) -> [String]? {
        var commands: [[String]] = []
        for keep in keeps where isValidSessionName(keep.session) {
            let target = "=" + keep.session + ":"
            let value = keep.place.optionValue
            if keep.onlyIfUnset, keep.session.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) {
                commands.append(["if-shell", "-F", "-t", target, "#{?\(windowOption),0,1}",
                                 "set-option -t \(target) \(windowOption) \(value)"])
                continue
            }
            commands.append(["set-option", "-t", target, windowOption, value])
            if keep.onlyIfUnset { continue }
            if keep.place != .noWindow, var name = keep.name.flatMap({ TerminalSessionNaming.displayText($0) }) {
                if name.hasSuffix(";") { name.insert("\\", at: name.index(before: name.endIndex)) }
                commands.append(["set-option", "-t", target, windowNameOption, name])
            } else {
                commands.append(["set-option", "-u", "-t", target, windowNameOption])
            }
        }
        guard !commands.isEmpty else { return nil }
        return ["-u"] + commands.enumerated().flatMap { index, command in index == 0 ? command : [";"] + command }
    }

    /// Printed after the windows are kept, so the caller knows tmux took them.
    nonisolated static let windowKeptMarker = "__glass_windows_kept__"

    /// The same, for a host: through `sh -c`, every word quoted, saying `windowKeptMarker` when tmux took them all.
    nonisolated static func windowCommand(_ keeps: [WindowKeep]) -> String? {
        windowArguments(keeps).map { arguments in
            "sh -c \(quoted(searchPath + "tmux " + arguments.map(quoted).joined(separator: " ") + " && echo \(windowKeptMarker)"))"
        }
    }

    /// A session by name and when it was made: the driver a worker's session names.
    nonisolated struct Lead: Equatable, Hashable, Sendable {
        var name: String
        var created: Int?

        /// `driverOption`'s value: `name:created`, or the name alone.
        nonisolated var optionValue: String { created.map { "\(name):\($0)" } ?? name }

        nonisolated init(name: String, created: Int?) {
            self.name = name
            self.created = created
        }

        /// Reads `driverOption`'s value; nil for none, or a name tmux couldn't have made.
        nonisolated init?(optionValue value: String) {
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = text.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard let name = parts.first, TerminalTmux.isValidSessionName(name) else { return nil }
            self.name = name
            self.created = parts.count == 2 ? Int(parts[1]).flatMap { $0 > 0 ? $0 : nil } : nil
        }

        /// Whether `session` is this one.
        nonisolated func names(_ session: Session) -> Bool { session.isSession(name, created: created) }

        /// Whether a terminal on `name`, made at `created`, is on this one.
        nonisolated func names(name: String, created: Int?) -> Bool {
            self.name == name && (self.created == nil || created == nil || self.created == created)
        }
    }

    /// What `list-sessions` prints for each session, read by `parse`: name, attached clients,
    /// windows, last activity; then (W6) the server's pid, start time and socket, the active pane's
    /// program, the host's names (tmux's default pane title), the session's given name, the
    /// pane's folder; (W11) its repository and branch; its bell; when it was made (2026-11-19); its driver (agent tabs,
    /// 2026-11-28); its window and that window's name (D113 phase 2, 2026-12-02); and last its title. Pane variables in
    /// a session's line are its active pane's. The title is last so that it may hold anything: `parse` splits a bounded
    /// number of times.
    nonisolated static let listFormat = "#{session_name}\t#{session_attached}\t#{session_windows}\t#{session_activity}"
        + "\t#{pid}\t#{start_time}\t#{socket_path}\t#{pane_current_command}\t#{host}\t#{host_short}"
        + "\t#{\(givenNameOption)}\t#{pane_current_path}\t#{\(repositoryOption)}\t#{\(branchOption)}"
        + "\t#{\(bellOption)}\t#{session_created}\t#{\(driverOption)}\t#{\(windowOption)}\t#{\(windowNameOption)}"
        + "\t#{pane_title}"
    private nonisolated static let listFieldCount = 20

    /// A session name Glass will pass to tmux: tmux rejects `:` and `.` in names, a leading `-`
    /// would read as an option, and control characters have no business in a tab's record.
    nonisolated static func isValidSessionName(_ name: String) -> Bool {
        !name.isEmpty && name.utf8.count <= 128 && !name.hasPrefix("-")
            && !name.unicodeScalars.contains { $0 == ":" || $0 == "." || $0.properties.generalCategory == .control }
    }

    /// An exec channel's `sh -c` has the system PATH only, and a Mac's tmux is usually Homebrew's
    /// (D47: a Vision Pro reaching a Mac's local tmux sessions over SSH). Appended, so a tmux
    /// already on the PATH still wins.
    nonisolated static let searchPath = #"PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"; "#

    /// Lists the host's sessions, or says tmux is missing. Exits 0 either way: "no server running"
    /// is an empty list, not a failure.
    static var listCommand: String {
        "sh -c \(quoted(searchPath + listScript(tmux: "tmux")))"
    }

    /// The listing as an `sh` script, for the host's tmux or this Mac's (`tmux` is a word or a
    /// quoted path). Only tmux's own "no server" answers count as an empty list; any other
    /// failure says so, rather than reading as a host with nothing running. After the sessions,
    /// one line says whose home this is (W6).
    /// - Parameter serverArguments: tests only — a private server (`-S socket`), never a real one.
    nonisolated static func listScript(tmux: String, serverArguments: [String] = []) -> String {
        let run = ([tmux, "-u"] + serverArguments.map(quoted)).joined(separator: " ")
        return "command -v \(tmux) >/dev/null 2>&1 || { echo \(missingMarker); exit 0; }; "
            + "out=$(\(run) list-sessions -F '\(listFormat)' 2>/dev/null) && { printf '%s\\n' \"$out\"; "
            + "printf '\(homeMarker)\\t%s\\n' \"$HOME\"; \(appScript); \(programsScript(run: run)); "
            + "\(coordinatingScript(run: run)); "
            + "echo \(completeMarker); exit 0; }; "
            + "case $(\(run) list-sessions 2>&1) in "
            + "*'no server running'*|*'error connecting to'*'No such file or directory'*|*'error connecting to'*'Connection refused'*) \(appScript); echo \(completeMarker) ;; "
            + "*) echo \(failedMarker) ;; esac; exit 0"
    }

    /// After a listing, each session's front program's command line, as a terminal's own read finds it
    /// (`paneStateCommand`): its pane's shell's terminal's process group. One `ps` of the host, joined to the sessions'
    /// panes on the host, so only those lines leave it, each read down to the words that tell an agent as it arrives
    /// (`parse`). A host whose `ps` or `awk` can't do it prints none, and the program's name stands alone.
    nonisolated static func programsScript(run: String) -> String {
        let join = "$0 == m { s = 1; next } "
            + "!s { p = $1; g = $2; sub(/^[ \\t]*[0-9]+[ \\t]+-?[0-9]+[ \\t]*/, \"\"); t[p] = g; a[p] = $0; next } "
            + "{ i = index($0, \"\\t\"); if (i < 2) next; g = t[substr($0, 1, i - 1)]; "
            + "if (g + 0 > 0 && (g in a)) { x = a[g]; gsub(/\\t/, \" \", x); "
            + "print o \"\\t\" substr($0, i + 1) \"\\t\" substr(x, 1, 1024) } }"
        return "{ ps -A -o pid= -o tpgid= -o args= 2>/dev/null; echo \(panesMarker); "
            + "\(run) list-sessions -F '#{pane_pid}\t#{session_name}' 2>/dev/null; } "
            + "| awk -v m=\(panesMarker) -v o=\(sessionProgramMarker) \(quoted(join)) 2>/dev/null"
    }

    /// Reads a listing. The markers count only as whole lines: a program's title can say anything.
    /// Lines from an older format — four fields — still read, without what came later.
    /// When an absent row can close a terminal, require the listing to finish and every row to read.
    static func parse(_ output: String, requireComplete: Bool = false) -> Listing {
        var home: String?
        var lines: [Substring] = []
        var programs: [String: String] = [:]
        var coordinating: Set<String> = []
        var completed = false
        for line in output.split(whereSeparator: \.isNewline) where !line.allSatisfy(\.isWhitespace) {
            switch line.trimmingCharacters(in: .whitespaces) {
            case missingMarker: return .unavailable
            case failedMarker: return .failed
            case completeMarker:
                completed = true
                continue
            default: break
            }
            if line.hasPrefix(homeMarker + "\t") {
                home = String(line.dropFirst(homeMarker.count + 1)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix(appMarker + "\t") {
                // The machine's app (`parseApp`), not a session.
                continue
            } else if line.hasPrefix(coordinatingMarker + "\t") {
                let fields = line.dropFirst(coordinatingMarker.count + 1)
                    .split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
                if fields.count == 2, !fields[0].isEmpty, fields[1].trimmingCharacters(in: .whitespaces) == "1" {
                    coordinating.insert(String(fields[0]))
                }
            } else if line.hasPrefix(sessionProgramMarker + "\t") {
                // Never kept whole: past an interpreter's script, a command line can hold a password (`mysql -p…`).
                let fields = line.dropFirst(sessionProgramMarker.count + 1)
                    .split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
                if fields.count == 2, !fields[0].isEmpty {
                    programs[String(fields[0])] = TerminalAgent.identifyingWords(String(fields[1]))
                }
            } else {
                lines.append(line)
            }
        }
        let sessions = lines.compactMap { line -> Session? in
            guard var session = session(from: line, home: home?.hasPrefix("/") == true ? home : nil) else { return nil }
            session.programArguments = programs[session.name]
            session.coordinates = coordinating.contains(session.name)
            return session
        }
        if requireComplete && (!completed || sessions.count != lines.count) { return .failed }
        // Lines and not one session: tmux's tabs turned to `_`, or an answer from something else.
        return !lines.isEmpty && sessions.isEmpty ? .failed : .sessions(sessions)
    }

    private static func session(from line: Substring, home: String?) -> Session? {
        let fields = line.split(separator: "\t", maxSplits: listFieldCount - 1, omittingEmptySubsequences: false)
            .map(String.init)
        guard fields.count >= 4, !fields[0].isEmpty else { return nil }
        var session = Session(name: fields[0],
                              attachedClients: Int(fields[1]) ?? 0,
                              windows: Int(fields[2]) ?? 1,
                              lastActivity: TimeInterval(fields[3]).map(Date.init(timeIntervalSince1970:)))
        guard fields.count == listFieldCount else { return session }
        if let pid = Int(fields[4]), let started = Int(fields[5]), !fields[6].isEmpty {
            session.server = Server(pid: pid, startTime: started, socketPath: fields[6])
        }
        session.command = fields[7].isEmpty ? nil : fields[7]
        session.givenName = TerminalSessionNaming.displayText(fields[10])
        session.directory = fields[11].hasPrefix("/") ? fields[11] : nil
        session.repository = TerminalSessionNaming.displayText(fields[12]).map {
            TerminalRepository(name: $0, branch: TerminalSessionNaming.displayText(fields[13]))
        }
        session.bell = !fields[14].isEmpty
        session.created = Int(fields[15]).flatMap { $0 > 0 ? $0 : nil }
        session.driver = fields[16].isEmpty ? nil : Lead(optionValue: String(fields[16]))
        session.window = WindowPlace(optionValue: fields[17])
        session.windowName = session.window?.windowID == nil ? nil : TerminalSessionNaming.displayText(fields[18])
        session.title = TerminalSessionNaming.programTitle(fields[19], hostNames: [fields[8], fields[9]])
        session.home = home
        return session
    }

    // MARK: A session's bell (2026-11-15)

    /// tmux's argv for keeping a session's bell on it: its own `alert-bell` hook sets `bellOption` as a bell passes
    /// through tmux, whoever is attached (tmux 3.8 with a control client on the window, detached, and renamed: the
    /// hook's `set-option` takes the session it fires in). Once per session; setting it again replaces it. Nil for a
    /// session name tmux could misread.
    nonisolated static func bellHookArguments(session: String) -> [String]? {
        guard isValidSessionName(session) else { return nil }
        return ["-u", "set-hook", "-t", "=" + session + ":", "alert-bell", "set-option \(bellOption) 1"]
    }

    /// tmux's argv for clearing a session's bell: shown here, it has been seen.
    nonisolated static func clearBellArguments(session: String) -> [String]? {
        guard isValidSessionName(session) else { return nil }
        return ["-u", "set-option", "-u", "-t", "=" + session + ":", bellOption]
    }

    /// The same two, for a host: through `sh -c`, every word quoted, as every exec-channel command is. A tmux that
    /// refuses (an old one, a session gone) changes nothing and says nothing.
    nonisolated static func bellHookCommand(session: String) -> String? {
        bellHookArguments(session: session).map(hostCommand)
    }

    nonisolated static func clearBellCommand(session: String) -> String? {
        clearBellArguments(session: session).map(hostCommand)
    }

    private nonisolated static func hostCommand(_ arguments: [String]) -> String {
        "sh -c \(quoted(searchPath + "tmux " + arguments.map(quoted).joined(separator: " ") + " 2>/dev/null; true"))"
    }

    // MARK: A session's given name (W6, 2026-10-08)

    /// tmux's argv for giving a session the name its tab was given, or with nil taking it away:
    /// a session option, so every device's Active and any tab attaching to it see the name. Nil
    /// for a session name tmux could misread. The name is held to one line, as a tab's is; a
    /// trailing `;` is escaped, because tmux reads an argument ending in one as the end of a
    /// command (`build;` was stored as `build`, found live on tmux 3.7c).
    nonisolated static func givenNameArguments(session: String, name: String?) -> [String]? {
        guard isValidSessionName(session) else { return nil }
        let target = "=" + session + ":"
        guard var value = name.flatMap({ TerminalSessionNaming.displayText($0) }) else {
            return ["-u", "set-option", "-u", "-t", target, givenNameOption]
        }
        if value.hasSuffix(";") { value.insert("\\", at: value.index(before: value.endIndex)) }
        return ["-u", "set-option", "-t", target, givenNameOption, value]
    }

    /// The same, for a host: through `sh -c`, every word quoted, as every exec-channel command is.
    nonisolated static func givenNameCommand(session: String, name: String?) -> String? {
        givenNameArguments(session: session, name: name).map { arguments in
            "sh -c \(quoted(searchPath + "tmux " + arguments.map(quoted).joined(separator: " ")))"
        }
    }

    // MARK: A session's repository and branch (W11, 2026-10-09)

    /// tmux's argv for keeping on a session the repository and branch its tab found, or with nil
    /// taking them away: every device's Active then says them. One tmux run, two commands. Nil
    /// for a session name tmux could misread. A trailing `;` is escaped, as in a given name.
    nonisolated static func repositoryArguments(session: String, repository: TerminalRepository?) -> [String]? {
        guard isValidSessionName(session) else { return nil }
        let target = "=" + session + ":"
        func setting(_ option: String, _ value: String?) -> [String] {
            guard var value = value.flatMap({ TerminalSessionNaming.displayText($0) }) else {
                return ["set-option", "-u", "-t", target, option]
            }
            if value.hasSuffix(";") { value.insert("\\", at: value.index(before: value.endIndex)) }
            return ["set-option", "-t", target, option, value]
        }
        return ["-u"] + setting(repositoryOption, repository?.name) + [";"] + setting(branchOption, repository?.branch)
    }

    /// The same, for a host: through `sh -c`, every word quoted, as every exec-channel command is.
    nonisolated static func repositoryCommand(session: String, repository: TerminalRepository?) -> String? {
        repositoryArguments(session: session, repository: repository).map { arguments in
            "sh -c \(quoted(searchPath + "tmux " + arguments.map(quoted).joined(separator: " ")))"
        }
    }

    // MARK: What a session says about itself (W11, 2026-10-09)

    /// What `display-message` prints for a session's active pane: its folder, the host's names
    /// (tmux's default pane title), the name a tab gave the session (W6), the program in the
    /// foreground and the pane's shell's process (2026-10-14: which AI agent a terminal is running,
    /// `TerminalAgent`), the bell, when the session was made (2026-11-19: which session it is), and last its title, so
    /// that the title may hold anything. This Mac's tabs ask with it (`MacLocalTmux.context`), and so do terminals on
    /// every other device (`paneStateCommand`).
    nonisolated static let contextFormat = "#{pane_current_path}\t#{host}\t#{host_short}\t#{\(givenNameOption)}"
        + "\t#{pane_current_command}\t#{pane_pid}\t#{\(bellOption)}\t#{session_created}\t#{pane_title}"

    /// What a session's active pane shows, and what the session is called.
    nonisolated struct PaneState: Equatable, Sendable {
        /// The name a tab gave the session, held to what a tab can show.
        var givenName: String?
        /// The title a program set; never tmux's default, the host name.
        var title: String?
        var directory: String?
        /// The home folder of the account asked, so a folder is named as a tab names it.
        var home: String?
        var repository: TerminalRepository?
        /// The foreground program's name, as tmux says it (`node` for a script run by node).
        var program: String? = nil
        /// The pane's shell's process, on the machine tmux runs on.
        var shellProcessID: Int32? = nil
        /// The foreground program and the script it runs, where the machine said them: what tells
        /// one node script from another. Never the rest of its command line, which can hold a secret.
        var programArguments: String? = nil
        /// A bell rang in the session that no device has shown since (`bellOption`).
        var bell = false
        /// When tmux made the session (`Session.created`): which session of that name this is.
        var sessionCreated: Int? = nil
    }

    /// Reads one `contextFormat` line.
    nonisolated static func parseContext(_ output: String) -> PaneState? {
        let fields = output.trimmingCharacters(in: .newlines)
            .split(separator: "\t", maxSplits: 8, omittingEmptySubsequences: false).map(String.init)
        guard fields.count == 9 else { return nil }
        return PaneState(givenName: TerminalSessionNaming.displayText(fields[3]),
                         title: TerminalSessionNaming.programTitle(fields[8], hostNames: [fields[1], fields[2]]),
                         directory: fields[0].hasPrefix("/") ? fields[0] : nil,
                         program: fields[4].isEmpty ? nil : fields[4],
                         shellProcessID: Int32(fields[5]).flatMap { $0 > 0 ? $0 : nil },
                         bell: !fields[6].isEmpty,
                         sessionCreated: Int(fields[7]).flatMap { $0 > 0 ? $0 : nil })
    }

    /// Starts the line with the foreground program's command line, in a pane-state read.
    nonisolated static let programMarker = "__glass_program__"

    /// Starts the line a pane-state read prints: the home folder, then the `contextFormat` fields.
    nonisolated static let paneMarker = "__glass_pane__"

    /// One read of what a host's session says about itself (W11), for a terminal on a device
    /// without the Mac's tabs: the name a tab gave it, its active pane's title and folder, the
    /// home folder, then the repository and branch that folder is in. One command, so one round
    /// trip; the session's name is the script's `$1`, never part of its text. A session that is
    /// not running answers nothing: `display-message` would print its format with every field
    /// empty, and exit 0 (tmux 3.7c).
    nonisolated static func paneStateCommand(session: String) -> String? {
        guard isValidSessionName(session) else { return nil }
        let script = "s=$1; tmux -u has-session -t \"=$s\" 2>/dev/null || exit 0; "
            + "c=$(tmux -u display-message -p -t \"=$s:\" \(quoted(contextFormat)) 2>/dev/null) || exit 0; "
            + "printf '\(paneMarker)\\t%s\\t%s\\n' \"$HOME\" \"$c\"; "
            // The foreground program's command line: the terminal's process group, from its shell.
            // `ps -o tpgid=` and `-o args=` read the same on Linux and on a Mac; a host without them
            // says nothing, and the program's name stands alone.
            + "p=$(tmux -u display-message -p -t \"=$s:\" '#{pane_pid}' 2>/dev/null); "
            + "g=$(ps -o tpgid= -p \"$p\" 2>/dev/null | tr -d ' '); "
            + "[ -n \"$g\" ] && [ \"$g\" -gt 0 ] 2>/dev/null && printf '\(programMarker)\\t%s\\n' \"$(ps -o args= -p \"$g\" 2>/dev/null)\"; "
            + "set -- \"$(tmux -u display-message -p -t \"=$s:\" '#{pane_current_path}' 2>/dev/null)\"; "
            + TerminalRepository.remoteScript
        return "sh -c \(quoted(searchPath + script)) _ \(quoted(session))"
    }

    /// Reads a pane-state answer; nil when tmux said nothing about the session.
    nonisolated static func parsePaneState(_ output: String) -> PaneState? {
        guard let line = output.split(separator: "\n").last(where: { $0.hasPrefix(paneMarker + "\t") }) else { return nil }
        let fields = line.dropFirst(paneMarker.count + 1).split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
        guard fields.count == 2, var state = parseContext(String(fields[1])) else { return nil }
        state.home = fields[0].hasPrefix("/") ? String(fields[0]) : nil
        if let program = output.split(separator: "\n").last(where: { $0.hasPrefix(programMarker + "\t") }) {
            state.programArguments = TerminalAgent.identifyingWords(String(program.dropFirst(programMarker.count + 1)))
        }
        state.repository = TerminalRepository.parseRemote(output).repository
        return state
    }

    /// Asks a host for the name a session was given: the line it prints, empty when none.
    nonisolated static func givenNameQuery(session: String) -> String? {
        guard isValidSessionName(session) else { return nil }
        let arguments = ["-u", "display-message", "-p", "-t", "=" + session + ":", "#{\(givenNameOption)}"]
        return "sh -c \(quoted(searchPath + "tmux " + arguments.map(quoted).joined(separator: " ")))"
    }

    // MARK: Claiming a name (2026-10-08)
    //
    // A name chosen from a list and then attached with `new-session -A` joins whatever took that
    // name in between: two devices connecting together landed in one session. A claim makes the
    // session with `new-session -d`, which refuses a name already running, and tries the next
    // one; the host's tmux is the only arbiter. Attaching follows, and `-A` then joins the
    // session just made.

    /// What a claim answered.
    enum Claim: Equatable, Sendable {
        /// The session was made for this terminal: a startup command belongs in it.
        case created(String)
        /// The one name asked for is running already. It is joined, and nothing is typed into it.
        case exists(String)
        /// tmux is not installed.
        case unavailable
        /// tmux failed, every name was taken, or the answer did not read.
        case failed
    }

    /// The most names one claim tries: far more than terminals opening together, and a bound on
    /// a host that refuses them all.
    nonisolated static let claimLimit = 32

    /// The names a new session tries, in order: the lowest `glass-N`s not in `taken`.
    static func claimCandidates(avoiding taken: Set<String>, count: Int = claimLimit) -> [String] {
        var names: [String] = []
        var number = 1
        while names.count < count {
            let name = "\(namePrefix)\(number)"
            if !taken.contains(name) { names.append(name) }
            number += 1
        }
        return names
    }

    /// The names to try when the sessions could not be read: numbers far above those in use.
    static func unlistedCandidates(avoiding taken: Set<String>, count: Int = claimLimit,
                                   random: () -> Int = { Int.random(in: 100...9_999) }) -> [String] {
        var names: [String] = []
        while names.count < count { names.append(unlistedName(avoiding: taken.union(names), random: random)) }
        return names
    }

    /// The claim for a host, through `sh -c` like every exec-channel command.
    static func claimCommand(candidates: [String], directory: String? = nil) -> String {
        "sh -c \(quoted(searchPath + claimScript(candidates: candidates, directory: directory, tmux: "tmux")))"
    }

    /// Makes a session under the first of `candidates` that nothing holds, as an `sh` script.
    /// `new-session -d` fails on a name already running; `has-session` then tells a taken name
    /// (try the next) from tmux failing (stop). Prints `created NAME`, or for a single candidate
    /// already running `exists NAME`; otherwise the failure marker, or the missing-tmux one.
    /// - Parameters:
    ///   - directory: the session's first folder; nil leaves it to tmux — where the claim runs.
    ///   - command: what the session runs in place of the login shell, one word each.
    ///   - tmux: a word or a quoted path, as for `listScript`.
    ///   - serverArguments: tests only — a private server (`-S socket`), never a real one.
    nonisolated static func claimScript(candidates: [String], directory: String? = nil, command: [String] = [],
                                        tmux: String, serverArguments: [String] = []) -> String {
        let run = ([tmux, "-u"] + serverArguments.map(quoted)).joined(separator: " ")
        let creates = (directory.map { ["-c", shellPath($0)] } ?? []) + command.map(quoted)
        let onTaken = candidates.count == 1 ? #"echo "exists $c"; exit 0"# : "continue"
        return "command -v \(tmux) >/dev/null 2>&1 || { echo \(missingMarker); exit 0; }; "
            + "for c in \(candidates.prefix(claimLimit).map(quoted).joined(separator: " ")); do "
            + (["\(run) new-session -d -s \"$c\""] + creates).joined(separator: " ")
            + #" </dev/null >/dev/null 2>&1 && { echo "created $c"; exit 0; }; "#
            + "\(run) has-session -t \"=$c\" >/dev/null 2>&1 || { echo \(failedMarker); exit 0; }; "
            + "\(onTaken); done; echo \(failedMarker); exit 0"
    }

    /// Reads a claim's answer. Only a name that was asked for counts: anything else the host
    /// printed — a login script's chatter — is not an answer.
    static func parseClaim(_ output: String, candidates: [String]) -> Claim {
        if output.contains(missingMarker) { return .unavailable }
        for line in output.split(whereSeparator: \.isNewline) {
            let words = line.split(separator: " ", maxSplits: 1)
            guard words.count == 2, candidates.contains(String(words[1])) else { continue }
            switch words[0] {
            case "created": return .created(String(words[1]))
            case "exists" where candidates.count == 1: return .exists(String(words[1]))
            default: continue
            }
        }
        return .failed
    }

    /// The first `glass-N` not in `taken`: the first name a claim tries.
    static func nextName(avoiding taken: Set<String>) -> String {
        claimCandidates(avoiding: taken, count: 1)[0]
    }

    /// A name for when the host's sessions could not be listed: a `glass-N` far above the numbers
    /// in use, so attaching cannot join a session someone already has.
    static func unlistedName(avoiding taken: Set<String>, random: () -> Int = { Int.random(in: 100...9_999) }) -> String {
        var name = namePrefix + String(random())
        while taken.contains(name) { name = namePrefix + String(random()) }
        return name
    }

    nonisolated static func glassNumber(_ name: String) -> Int? {
        guard name.hasPrefix(namePrefix) else { return nil }
        return Int(name.dropFirst(namePrefix.count)).flatMap { $0 > 0 ? $0 : nil }
    }

    /// The line typed into the shell: attach to the session, or create it — a new terminal's
    /// already exists, made by its claim. `exec` replaces the shell, so detaching from tmux ends
    /// the terminal cleanly instead of leaving a bare prompt.
    /// The leading space keeps it out of shell history where `ignorespace` is set. Without tmux
    /// the line does nothing and the shell stays.
    /// - Parameter joining: the session is one this terminal had, or one listed for it to join: attached only, never
    ///   made. Gone, tmux says so and leaves, and the terminal ends as an `exit` ends it (the owner, 2026-11-19, after
    ///   a restart had every terminal make its session again, empty: "I'd rather close it, or rather not reopen it").
    ///   Otherwise `new-session -A`: a session just claimed for it, or one the claim couldn't say runs.
    static func attachLine(name: String, takeOver: Bool, control: Bool = false, joining: Bool = false) -> String {
        let client = " command -v tmux >/dev/null && exec tmux -u\(control ? " -CC" : "")"
        guard joining else { return client + " new-session -A\(takeOver ? " -D" : "") -s \(quoted(name))" }
        return client + " attach-session\(takeOver ? " -d" : "") -t \(quoted("=" + name))"
    }

    /// A terminal kept in tmux attaches as a control-mode client (`TmuxControlClient`, D83), so tmux
    /// hands it every byte and the history is its own. On unless `terminalTmuxControlMode` is set off
    /// (`defaults write com.glasspowertools terminalTmuxControlMode -bool NO`): the way back to
    /// tmux drawing its own screen, should a host's tmux misbehave.
    nonisolated static var controlModeEnabled: Bool {
        UserDefaults.standard.object(forKey: "terminalTmuxControlMode") as? Bool ?? true
    }

    /// `tmux -V`, for whether a control-mode client can attach (3.2 or later).
    static let versionCommand = "sh -c \(quoted(searchPath + "tmux -V"))"

    /// The directory the session's active pane is in. tmux keeps the shell's OSC 7 reports to
    /// itself, so in tmux this is the only accurate answer to "where is this shell?". The target
    /// is a pane, so the exact session name needs its colon: `=name` alone answers nothing
    /// (found live on the test VM, tmux 3.6).
    static func currentPathCommand(name: String) -> String {
        "sh -c \(quoted(searchPath + "tmux -u display-message -p -t \(quoted("=" + name + ":")) '#{pane_current_path}'"))"
    }

    /// Scrolls the session's history `lines` toward earlier output, or back when negative: up
    /// enters copy mode, which `-e` leaves at the bottom; down outside it is a harmless error.
    /// tmux's `;` is quoted so that `sh` passes it to tmux rather than ending the command.
    static func scrollCommand(name: String, lines: Int) -> String {
        let target = quoted("=" + name + ":")
        let tmux = lines > 0
            ? "tmux -u copy-mode -e -t \(target) ';' send-keys -t \(target) -X -N \(lines) scroll-up"
            : "tmux -u send-keys -t \(target) -X -N \(-lines) scroll-down"
        return "sh -c \(quoted(searchPath + tmux))"
    }

    /// Everything a session's active pane holds — its history, then its screen — for Select All in
    /// a tab showing it: the terminal never holds it, since tmux draws on the alternate screen
    /// (2026-10-11). `-J` joins lines tmux wrapped, so a long line copies as it was printed.
    nonisolated static func historyArguments(session: String) -> [String] {
        ["-u", "capture-pane", "-p", "-J", "-S", "-", "-E", "-", "-t", "=" + session + ":"]
    }

    static func historyCommand(name: String) -> String {
        "sh -c \(quoted(searchPath + "tmux " + historyArguments(session: name).map(quoted).joined(separator: " ")))"
    }

    /// What `capture-pane -J` printed, without the blanks it keeps at each line's end or the empty
    /// rows below the last output.
    nonisolated static func historyText(_ captured: String) -> String {
        var lines = captured.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
            var line = line
            while let last = line.last, last == " " || last == "\t" { line.removeLast() }
            return line
        }
        while lines.last?.isEmpty == true { lines.removeLast() }
        return lines.joined(separator: "\n")
    }

    static func killCommand(name: String) -> String {
        "sh -c \(quoted(searchPath + "tmux -u kill-session -t \(quoted("=" + name))"))"
    }

    /// A word for any shell. `'\''` reads correctly in fish too, but not within a word quoted again, as a command within
    /// `sh -c` is: that puts a backslash before a quote inside single quotes, which fish alone reads as a quote
    /// (2026-12-30: `glass` couldn't be put on a server for a fish account). So a backslash before a quote or another
    /// backslash goes in double quotes. By scalar: a quote with an accent on it is one character, and still ends the word.
    nonisolated static func quoted(_ value: String) -> String {
        var out = "'"
        var rest = value.unicodeScalars[...]
        while let next = rest.popFirst() {
            switch next {
            case "'": out += "'\\''"
            case "\\" where rest.first.map { $0 == "'" || $0 == "\\" } ?? true: out += "'\"\\\\\"'"
            default: out.unicodeScalars.append(next)
            }
        }
        return out + "'"
    }

    /// A folder as a shell word, quoted, but with a leading `~` as the home of whoever runs it: a
    /// Mac terminal's folder may be written `~/project`, and in quotes the shell would not expand it.
    nonisolated static func shellPath(_ path: String) -> String {
        if path == "~" { return "\"$HOME\"" }
        if path.hasPrefix("~/") { return "\"$HOME\"/" + quoted(String(path.dropFirst(2))) }
        return quoted(path)
    }
}

/// Open a terminal in a tmux session that is already running — Active's attach and take over.
struct TerminalTmuxAttachment: Equatable, Sendable {
    var name: String
    var takeOver: Bool = false
    /// When the listed session was made (`TerminalTmux.Session.created`): the terminal joins that one, not a later
    /// one by the same name.
    var created: Int? = nil
}

// MARK: Find (2026-10-08)

extension TerminalTmux {
    /// One step of the find bar in tmux's own search, as an exec channel's `sh` runs it: enter copy
    /// mode, search, and print where the search landed — one invocation, so one round trip a step.
    /// `-u` first, as in every tmux command Glass builds. `end` leaves copy mode, so typing reaches
    /// the shell again; outside copy mode it is a harmless error.
    static func findCommand(name: String, request: TerminalTmuxFindRequest) -> String {
        let target = quoted("=" + name + ":")
        let tmux: String
        switch request {
        case .search(let term, let direction):
            tmux = "tmux -u copy-mode -t \(target) ';' send-keys -t \(target) -X "
                + "\(TerminalTmuxFind.searchCommand(direction)) -- \(quoted(TerminalTmuxFind.argument(term))) "
                + "';' display -p -t \(target) \(quoted(TerminalTmuxFind.replyFormat))"
        case .end:
            tmux = "tmux -u send-keys -t \(target) -X cancel"
        }
        return "sh -c \(quoted(searchPath + tmux))"
    }
}
