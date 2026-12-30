//
//  TerminalAgentRequests.swift
//  Glass Power Tools — GlassTerminal
//
//  `glass` on a server (D129; `tasks/2026-12/2026-12-29_agent-tabs-servers.md`). An agent in an allowed tab on a server
//  runs a small shell script there, which hands its words to this app through the tab's own tmux session and prints what
//  comes back. No port and no network of its own: the words go from standard input into a tmux buffer, an option on the
//  session says there is one, and the tab's tmux client, which the app already has, hears that and answers into another
//  buffer. Nothing of it but the script's own arguments is in the server's list of processes, which every account on it
//  can read; `glass send HANDLE -` and `--file` keep a message out of that too.
//
//  The script decides nothing. What is allowed, and what each word means, is the app's (`MacAgentTabs`), so an old copy
//  on a server still does what the app now does. Whoever is signed in to the account there can ask as well as the agent
//  can; they could already type into its tmux. So what is asked can only ever reach that same account on that server.
//

import Foundation
import GlassTerminalEmulator

nonisolated enum TerminalAgentRequests {
    /// The session option that says which request is new, and the one that says this app listens: this run of the app,
    /// and the process of its tmux client there, by which a script waiting tells that the app has gone.
    static let option = "@glass-request"
    static let listeningOption = "@glass-app"

    /// Commands for the tab's own tmux client (`TerminalSession.agentListening`, `tellTmux`): the app listens, and it no
    /// longer does, unless another of the person's Macs listens there since.
    static func listenCommand(run: String) -> String { "set-option -qF \(listeningOption) '\(run) #{client_pid}'" }
    static func stopListeningCommand(run: String) -> String {
        "if-shell -F '#{m:\(run) *,#{\(listeningOption)}}' 'set-option -qu \(listeningOption)'"
    }

    /// A request's id: its session's number, the script's process and the time.
    static func isID(_ id: String, session: String) -> Bool {
        let parts = id.split(separator: "-", omittingEmptySubsequences: false)
        return parts.count == 3 && parts.allSatisfy { !$0.isEmpty && $0.utf8.count <= 20 && $0.utf8.allSatisfy { (0x30...0x39).contains($0) } }
            && session == "$" + parts[0]
    }

    // MARK: The script

    /// The first words of its second line, by which a `glass` of the app's is told from any other program of that name.
    static let marker = "# glass (Glass Power Tools)"

    static let script = #"""
        #!/bin/sh
        # glass (Glass Power Tools): opens tabs beside this one, on this machine, and drives them.
        # Put here when Allow Coordination was turned on for a terminal on this machine. It works only in such a terminal,
        # and only while the app shows it; its words go through that terminal's own tmux session. Safe to delete.
        say() { printf '%s\n' "$1" >&2; exit 1; }
        PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
        [ -n "$TMUX" ] && [ -n "$TMUX_PANE" ] || say "glass works in a terminal of Glass Power Tools kept in tmux; this isn't one."
        ask() { tmux display-message -p -t "$TMUX_PANE" "$1" 2>/dev/null; }
        app=$(ask '#{@glass-app}')
        [ -n "$app" ] || say "This tab isn't allowed to open tabs. The person can turn on Allow Coordination for it in Glass Power Tools on their Mac, in its right-click menu or Get Info."
        app=${app%% *}
        session=$(ask '#{session_id}') session=${session#?}
        id=$session-$$-$(date +%s) in=glass-in-$id out=glass-out-$id
        # Filled again first: told to delete a buffer that is gone, tmux 3.2 deletes the newest one, whoever's it is.
        trap 'tmux set-buffer -b "$in" x \; delete-buffer -b "$in" \; set-buffer -b "$out" x \; delete-buffer -b "$out" 2>/dev/null' EXIT
        trap 'exit 130' INT TERM HUP
        # The processes this one is in, for the app to tell which tab asks: an agent's background service runs every tab's.
        lineage() {
            p=$$ n=0
            while [ "${p:-0}" -gt 1 ] && [ $n -lt 64 ]; do
                n=$((n + 1)) up='' words=''
                if [ -r "/proc/$p/status" ]; then
                    while read -r key value; do if [ "$key" = PPid: ]; then up=$value; break; fi; done < "/proc/$p/status"
                    words=$(tr '\000\n' '  ' < "/proc/$p/cmdline" 2>/dev/null | cut -c1-400)
                else
                    up=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ') words=$(ps -o args= -p "$p" 2>/dev/null | tr '\n' ' ' | cut -c1-400)
                fi
                printf '%s %s\n' "$p" "$words"
                p=$up
            done
            [ "${p:-0}" != 1 ] || echo end
        }
        # What to send may come from standard input (glass send HANDLE -) or from a file here (--file).
        from='' last='' place=0
        if [ "$1" = send ]; then
            for word; do
                if [ "$last" = --file ]; then from=$word; last=''; continue; fi
                last=$word
                case $word in --file | --no-submit) continue ;; esac
                place=$((place + 1))
                [ $place -ne 3 ] || [ "$word" != - ] || [ -n "$from" ] || from=-
            done
            case $from in '' | -) ;; *) [ -f "$from" ] && [ -r "$from" ] || say "glass send: can't read $from" ;; esac
        fi
        {
            printf '%s\000' 1 "$PWD" "$(ask '#{pane_pid}')" "$CODEX_THREAD_ID" "$OPENCODE_SESSION_ID" "$(lineage)" "$#" "$@"
            case $from in '') ;; -) cat ;; *) cat < "$from" ;; esac
        } | tmux load-buffer -b "$in" - || say "glass couldn't hand its words to tmux."
        tmux set-option -q -t "$TMUX_PANE" @glass-request "$id"
        taken='' waited=0 pause=0.2 gone=0
        while ! answer=$(tmux show-buffer -b "$out" 2>/dev/null); do
            sleep $pause 2>/dev/null || sleep 1
            waited=$((waited + 1))
            if [ -z "$taken" ]; then
                if ! tmux show-buffer -b "$in" >/dev/null 2>&1; then taken=1
                elif [ $waited -ge 100 ]; then say "Glass Power Tools didn't answer: it isn't connected to this terminal now. Try again once the tab is back."; fi
            elif [ $waited -ge 150 ]; then
                pause=1 now=$(ask '#{@glass-app}')
                # The app started again, or stopped listening here, with the answer still to come: it won't.
                if [ "${now%% *}" != "$app" ] && ! tmux show-buffer -b "$out" >/dev/null 2>&1; then
                    say "Glass Power Tools started again, or stopped allowing this tab, before it answered. What was asked may have been done: glass list shows the tabs."
                fi
                # Its tmux client here went, and none came back. After a dropped connection one does, by itself.
                if [ $((waited % 10)) -eq 0 ]; then
                    if tmux list-clients -F '#{client_pid}' 2>/dev/null | grep -qx "${now##* }"; then gone=0; else gone=$((gone + 1)); fi
                    [ $gone -lt 60 ] || say "Glass Power Tools hasn't been connected to this terminal for 10 minutes, so it can't answer. What was asked may have been done: glass list shows the tabs once it is back."
                fi
            fi
        done
        code=${answer%%
        *}
        # Nothing to print: the shell has dropped the line's end with it.
        case $answer in *"
        "*) text=${answer#*
        } ;; *) text='' ;; esac
        case $code in
            0 | 3 | 4) [ -z "$text" ] || printf '%s\n' "$text" ;;
            1 | 2) printf '%s\n' "$text" >&2 ;;
            *) say "glass couldn't read the answer." ;;
        esac
        exit "$code"

        """#

    /// Puts the script in the account's own bin folder, where its agents usually are too, or beside it when another
    /// program there is called glass; prints where. Whole or not at all: written aside, then moved into place.
    static var installCommand: String {
        "sh -c " + TerminalTmux.quoted("""
            umask 022; d="$HOME/.local/bin"; f="$d/glass"
            if [ -e "$f" ] || [ -L "$f" ]; then head -n 2 "$f" 2>/dev/null | grep -qF \(TerminalTmux.quoted(marker)) || { d="$HOME/.glass/bin"; f="$d/glass"; }; fi
            mkdir -p "$d" && printf '%s' \(TerminalTmux.quoted(script)) > "$f.$$" && chmod 755 "$f.$$" && mv -f "$f.$$" "$f" && echo "installed $f" || { rm -f "$f.$$"; echo failed; }
            """)
    }

    /// Where the script went; nil when it couldn't be put there.
    static func installed(_ output: String) -> String? {
        output.split(whereSeparator: \.isNewline).lazy.compactMap { line in
            line.hasPrefix("installed /") ? String(line.dropFirst("installed ".count)) : nil
        }.first
    }

    // MARK: Asked

    /// The other requests waiting from a session: an option holds only the newest of two made at once.
    static func listCommand(session: String) -> String {
        "sh -c " + TerminalTmux.quoted(TerminalTmux.searchPath
            + "tmux list-buffers -F '#{buffer_name}' 2>/dev/null | grep '^glass-in-\(session.dropFirst())-'; exit 0")
    }

    static func waiting(_ output: String, session: String) -> [String] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let id = String(line.dropFirst("glass-in-".count))
            return line.hasPrefix("glass-in-") && isID(id, session: session) ? id : nil
        }
    }

    /// Takes a request, once: an option that can be set only while it isn't (`-o`) is one asker's, however many of the
    /// person's Macs hear of it. One left by a script that was killed is thrown away, not done hours later: a script
    /// waits two minutes at most for its request to be taken.
    static func takeCommand(_ id: String) -> String {
        let parts = id.split(separator: "-")
        let mark = "-t '$\(parts.first ?? ""):' @glass-took-\(id)"
        return "sh -c " + TerminalTmux.quoted(TerminalTmux.searchPath
            + "tmux show-buffer -b glass-in-\(id) >/dev/null 2>&1 && tmux set-option -o \(mark) 1 2>/dev/null || exit 0; "
            + "[ $(($(date +%s) - \(parts.last ?? "0"))) -ge 180 ] || tmux show-buffer -b glass-in-\(id) 2>/dev/null; "
            + "\(removing("glass-in-\(id)")); tmux set-option -u \(mark); exit 0")
    }

    /// Removes a buffer, there or not. Told to delete one that is gone, tmux 3.2 and older delete the newest instead
    /// (2026-12-30, Ubuntu 22.04: another command's answer went, and what the person had copied could have). Filled
    /// first, in the same step, it is always there.
    private static func removing(_ buffer: String) -> String {
        "tmux set-buffer -b \(buffer) x \\; delete-buffer -b \(buffer) 2>/dev/null"
    }

    /// Whether the script that made a request still runs: `there`, or `gone`. An agent's time limit kills it outright.
    static func aliveCommand(_ id: String) -> String {
        "sh -c " + TerminalTmux.quoted("kill -0 \(id.split(separator: "-").dropFirst().first ?? "0") 2>/dev/null && echo there || echo gone")
    }

    /// The most a request may be: a long message, with room.
    static let largest = 2 << 20

    struct Request: Equatable, Sendable {
        var folder: String
        var panePID: Int32?
        var codexThread: String?
        var openCodeSession: String?
        var lineage: [String]
        var words: [String]
        var input: String?
    }

    /// The fields the script wrote, a NUL after each, then what it was given on standard input. nil for anything else.
    static func request(_ taken: String) -> Request? {
        let fields = taken.split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
        guard fields.count >= 8, fields[0] == "1", let count = Int(fields[6]), count >= 0, count <= fields.count - 8 else { return nil }
        let words = Array(fields[7..<(7 + count)])
        let input = fields[(7 + count)...].joined(separator: "\0")
        return Request(folder: fields[1], panePID: Int32(fields[2]), codexThread: fields[3].isEmpty ? nil : fields[3],
                       openCodeSession: fields[4].isEmpty ? nil : fields[4],
                       lineage: fields[5].split(separator: "\n").map(String.init), words: words,
                       input: input.isEmpty ? nil : input)
    }

    /// Whether the processes a request came from are this terminal's.
    enum Origin: Equatable { case here, sharedServer, elsewhere, unknown }

    /// An agent's background service runs the commands of every tab, and began in one of them; its environment names
    /// that one. So the terminal's own process must come first, going up. Where the machine doesn't show them all, unknown.
    static func origin(of request: Request, isSharedServer: ([String]) -> Bool) -> Origin {
        for line in request.lineage {
            if line == "end" { return .elsewhere }
            let words = line.split(separator: " ").map(String.init)
            guard let process = words.first.flatMap({ Int32($0) }) else { continue }
            if process == request.panePID { return .here }
            if isSharedServer(Array(words.dropFirst())) { return .sharedServer }
        }
        return .unknown
    }

    // MARK: Answered

    /// The answer into the buffer the script waits for: its exit status, then what it prints. A command for the tab's
    /// own tmux client (`TerminalSession.tellTmux`).
    static func answerCommand(_ id: String, status: Int32, text: String) -> String {
        "set-buffer -b glass-out-\(id) \(TmuxControlClient.quoted("\(status)\n\(text)"))"
    }

    /// Removes an answer nobody waited for any more. For the account's shell, not the tab's client: that it ran says the
    /// connection stands.
    static func forgetCommand(_ id: String) -> String {
        "sh -c " + TerminalTmux.quoted(TerminalTmux.searchPath + removing("glass-out-\(id)") + "; exit 0")
    }
}
