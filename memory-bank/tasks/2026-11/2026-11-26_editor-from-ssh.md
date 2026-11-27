# Open Folder in Editor from an SSH session (2026-11-25/26)

**Owner:** Claude (coordinator). **Authorization:** his report and his choices below; build, VM checks and installs
under the standing authorization. Not committed.

## Report
- **His report (2026-11-25, on 0.4.650):** with a local folder open in the Editor, Open Folder in Editor "from an SSH
  session" only brought that Editor forward; the server's folder never opened. Asked, he saw **the window with his
  files** come forward (not an empty one). Asked how the SSH session was started (a typed `ssh` in a local tab, or a
  library machine's terminal): not sure.
- **0.4.651 (diagnostic):** log lines for every step (`com.glasspowertools`, category `editor-open`). On it, his
  second try opened the server's folder in a window of its own ("It showed up!"). The lines were written at the info
  level, which macOS keeps in memory only, so neither try left a record; made notices since. The persisted log around
  the first try (2026-11-25, before 14:42, 0.4.650) holds nothing from the Editor or the terminal's opener.

## Cause (from the code; the first try's own path not recorded)
- A local tab in tmux takes its folder from tmux (`MacLocalShellFolder.resolve`, `.tmux`). While `ssh` runs in the
  pane, tmux's `pane_current_path` is the folder on the Mac where `ssh` was started. Open Folder in Editor then asks
  for that Mac folder (`openWorkingFolderInEditor`, server nil); when the open project holds it
  (`projects.project(containing:on:)`), that project's window comes forward and nothing else happens: the symptom he
  saw. A library machine's terminal goes by its own path and opens the server's folder in a window of its own (his
  second try).
- Also found: a window connecting to a server shows nothing to say so while the SSH connection is made, and it
  opens at the remembered size where the system puts it, which can be exactly over another Editor window.

## His choices (2026-11-26)
- **Connecting:** "Say so, and open offset": the new window says "Opening <folder> on <machine>…" with a spinner
  until the files arrive, says why if it can't connect, and opens offset from an Editor window already there.
- **A local tab running `ssh`:** "Say so, offer the server": Open Folder in Editor and Open Folder Here say the tab is
  connected to <server> with ssh, so its folder is on the server; when <server> is a machine in the library, a button
  opens that machine's home folder in the Editor; otherwise only OK. Never the Mac's folder.

## Built (0.4.652)
- **A local tab running ssh:** `TerminalSSHCommand` (GlassTerminal): which programs put a shell elsewhere (ssh,
  autossh, mosh, mosh-client) and the machine an ssh/autossh argument list names (options and their values, flags run
  together, `--`, `user@`, `ssh://` with ports and IPv6). `MacLocalShellFolder.remoteShell`: tmux's
  `#{pane_current_command}\t#{pane_pid}` for a tmux pane, else the plain shell's foreground program
  (`SwiftTermLocalProcessRuntime.foregroundArguments`, new); the foreground group's **arguments, each whole**
  (`TerminalProcessTable.arguments(of:)`, new; `commandLine` now joins them); the destination's host name from
  `ssh -G` (connects to nothing). Off the main actor. `MacLocalShellFolder.problem(for:machine:)`: "This Tab Is
  Connected to alpha" / "This tab is running ssh, so its folder is on alpha, where this Mac can't see it." with
  **Open alpha's Home Folder in Editor** when the library has the machine, else "Add alpha to your library…"; mosh
  without a name: "This Tab Is on Another Machine". Open Folder Here and Open Folder in Editor in a local pane ask
  it first (`MacLocalTerminalPaneView.remoteShellProblem`). The machine: `GlassTerminalRuntime.machine(forSSH:)`, the
  library's names (`machineForSSHDestination`, composition root: name, aliases, addresses; never This Mac), else a
  Terminal service whose host is one of the names and that a library machine owns.
- **The home folder:** `GlassEditorRuntime.openHomeFolder(on:reach:)`: the window first, saying "Opening the home
  folder on alpha…", one connection, `realpath(".")` (`GlassEditorRemoteFileAccess` gains `realPath`, the protocol
  `homeFolder()`), then the project at that path; asked again while connecting, the same window; once known, as any
  project (the window that has it comes forward); if another window turns out to have it, that one is shown and
  this one closes (`GlassEditorWorkspace.supersededBy`, `GlassEditorSupersededWindowCloser`). Composition root:
  `terminal.openMachineHomeInEditor`.
- **Connecting:** `GlassEditorWorkspace.opening` (`GlassEditorOpening`: folder or nil for home, machine), set while a
  remote project connects and cleared on success or failure; the window's empty state shows a spinner with the title
  and "Connecting to alpha. Its files appear here as soon as it answers."
- **Offset:** `GlassEditorWindowSize.origin(after:size:visible:mainTop:)` (28 points down and right of the Editor
  window in front; else the screen's top left + 28; else as near as fits) and `openingOrigin(size:)` (the frontmost
  visible `editor-AppWindow-*` NSWindow) in the scene's `defaultWindowPlacement`.
- **Logging** (`editor-open`, notices): each step of the terminal's opener, the runtime's window choice, the request
  to show, which presenter showed it, the remote connection's outcome, and each new window's placement.
- Help: `terminal-sessions.md` (The Mac's local shell), `editor-projects.md` (Open a folder on a server).
  RELEASE-NOTES 0.4.651, 0.4.652.

## Validation
- **Unit:** `TerminalSSHCommandTests` (4), `MacLocalRemoteShellTests` (5), `GlassEditorOpeningTests` (5),
  `GlassEditorWindowSizeTests` (+3). Bites, each seen failing: `-p` not taking a value; an ssh pane taken for a
  local one; the window not saying it connects; the message not cleared after success and after failure; a second
  home-folder ask making a second window and connection; a home folder already open elsewhere not noticed; the y
  not flipped to top-left; no start-over at the screen's edge; no clamp on a screen without room; arguments re-split
  on spaces. The terminal suite 1,358 and the Editor suite 264 passed.
- **macOS VM** (SIP on, 0.4.652 Debug, his builds' identity; `--ui-testing-seed-hosts alpha@192.0.2.6:ssh`): a local
  tmux tab, `cd ~/Documents && ssh -o ProxyCommand="sleep 600" alpha` (ssh waiting, connecting nowhere); tmux said
  `ssh`, folder `/Users/admin/Documents`. **First build:** Open Folder Here's alert said "Connected to 600": the
  process table's command line joined arguments with spaces, so `ProxyCommand=sleep 600` split. Fixed with the
  argument list. **Then:** the gear menu's Open Folder in Editor said "This Tab Is Connected to alpha" with **Open
  alpha's Home Folder in Editor** (`.scratch/shots/macvm/ssh-editor-alert.png`); pressing it opened an Editor window
  that tried to connect and said why it couldn't (the seeded machine has no server record behind its Terminal
  service, a fixture limit), so the connecting message itself was seen in unit tests only. **Placement** (display
  1920×1200): with an Editor window key, macOS cascades a new one by itself (+29, and back to 14,44 at the edge) and
  the position given is not what decides; **with the terminal key**, a second Editor window opened at the first
  Editor + 29 (439,245), where the system's own place for it is the centre (410,216), the first one's. Log notices
  showed each computed position. The display set back, the VM stopped.

## Installed
- 0.4.652 on the iPhone (08:14) and his Mac (08:27, running, no crash reports); the headset unreachable (on 0.4.649).
- **The Mac's first install didn't happen:** the app approved the install script's quit at 08:14:56.97 and a new
  instance of the old build checked in with LaunchServices 0.5 s later (`CHECKIN … 79515`), so the script waited
  out its 10 minutes and left 0.4.651. Not a person (too fast), not the hang watcher (it pings by process id), not
  the extensions' `openApplication` (on a user's action only). Suspected, not shown: the script's AppleScript
  `tell application id … to quit` re-resolving its target by bundle id after the app had gone (the app answers a quit
  later, `NSTerminateLater`). The retry at 08:27 installed it at once. Watch the next installs for it.

## His look at 0.4.652 (2026-11-27)
- The alert and its offer worked, and the offer opened the server's **home**: "It only open the remote's home not the
  cwd on the remote." He wants the folder the shell is in there.

## Built (0.4.653): the shell's own folder, from the server
- **Why the Mac can't see it:** tmux and the process table give the folder ssh started in, here. bash on a Linux
  server sends no OSC 7, and Debian's prompt sets the title (which `TerminalShellTitle` reads for the app's own SSH
  terminals) only for `TERM` `xterm*`/`rxvt*`, never inside tmux. Seen in passing: the test VM's Ubuntu 26.04 shell
  sends systemd's OSC 3008 context markers with `cwd=`, which newer distributions do; not used (his server's release
  is unknown, and the server's answer works on any Linux).
- **The server says** (`Sources/GlassTerminal/TerminalRemoteShellSession.swift`): a POSIX `sh` script, run over the
  Editor's own connection (`GlassEditorFileAccess.run`, new; the remote access's `command`), lists the account's
  interactive SSH sessions from /proc: a session leader whose terminal (`fd/0`) is its `SSH_TTY` (which leaves out a
  tmux pane's shell that inherited another session's variables), its `SSH_CONNECTION`, start (`btime` + start ticks),
  and the folder of its terminal's foreground group (`/proc/<tpgid>/cwd`); a tmux client in front is asked
  `display-message -c <tty> '#{pane_current_path}'` on its own socket (`-L`/`-S` read from its command line). Lines
  `now`, `user`, `session…`, `end`; read strictly (no `end` = no answer; `no-proc` = not Linux).
- **Which session is the tab's:** the ssh process's established TCP connections to ssh's port (`ssh -G` port;
  `TerminalProcessTable.connections(of:)`, libproc, new) give the client port the server sees; one session with it is
  the one. Several (ControlMaster) or none (ProxyCommand, ProxyJump, a NAT that changed it): the start time
  (`TerminalProcessTable.startTime(of:)`), with the server's clock offset taken from its `now`; the nearest within
  −10…+120 s, refused when the next is within 2 s. A tab signed in as another account than the Editor's (`ssh -G`
  user vs `id -un`, root excepted) says so; mosh is refused at once (mosh-server makes the shell's terminal).
- **Editor:** `GlassEditorRuntime.openFolder(on:reach:lookup:)` generalises `openHomeFolder` (now `lookup: .home`):
  `GlassEditorFolderLookup` (place, key, find); `GlassEditorOpening.Place` `.terminal` says "Opening the terminal’s
  folder on alpha…". A lookup other than home that fails opens the home folder and says why ("… Your home folder on
  alpha is open instead."). Asked again while it looks (same key: the ssh process and its start), the same window.
- **Terminal:** `GlassTerminalRuntime.openRemoteShellFolderInEditor(serverID, clue)` replaces
  `openMachineHomeInEditor`. Open Folder in Editor in a tab running ssh to a library machine goes straight there (no
  alert); not in the library: the alert as before. Open Folder Here: "This tab is running ssh, so its folder is on
  alpha, where Finder can’t open it." with **Open the Folder in Editor**. `MacLocalShellFolder.RemoteShell` carries
  the clue (process, start, ports to ssh's port, user); `SwiftTermLocalProcessRuntime.foregroundProcess` (new).
- **Composition root:** builds the lookup from `TerminalRemoteShellSession.folder(for:on:run:)`; logs each clue
  (process, start, ports) at notice.
- **Tooling:** `Tools/Screenshots/macvm/vmtool.swift` gains `focus <app> <identifier>`, `type <text>` and
  `key <code> [modifiers]`. `type` (Unicode on key code 0) doesn't reach some fields (the port, the key's name); real
  key codes do.
- Help: `terminal-sessions.md` (The Mac's local shell), `editor-projects.md`. RELEASE-NOTES 0.4.653.

## Validation (0.4.653)
- **By hand on the test VM** (Ubuntu 26.04, tmux 3.6), sessions from this Mac's `/usr/bin/ssh -tt`: direct (its
  `SSH_CONNECTION` client port = `lsof`'s local port), through `ProxyCommand=nc` (no TCP of its own; start −1 s),
  ControlMaster master and a second session on it (same port; starts 8 s apart), tmux on the default socket and on
  `-L`, a folder deleted under the shell (`(deleted)`); 0.2 s a listing. The shipped script = the tried one plus `user`.
- **Unit:** `TerminalRemoteShellSessionTests` (16), `TerminalProcessTableConnectionTests` (2, a real loopback
  connection), `MacLocalRemoteShellTests` (+1, updated), `TerminalSSHCommandTests` (+1), `GlassEditorOpeningTests`
  (+3). Bites, each seen failing: no clock offset, no ambiguity margin, no account check, no `end` required, ports
  without byte order, ports not filtered to ssh's, no home fallback, no port match. Terminal 1,379 and Editor 267
  passed.
- **Live** (`LiveRemoteShellFolderTests`, gated; through the 2223 loopback tunnel, the app's `SSHTransport`): two real
  sessions 4 s apart, each found in its folder (one with a space), then tmux `-L` in the second. Bite: a broken script
  line fails it (notFound). Left nothing on the VM.
- **macOS VM** (0.4.653 Debug): a local tmux tab, `cd ~/Documents && ssh alpha` (alias to the test VM through a tunnel
  on the bridge address), `cd '/tmp/glass-vm-e2e/sub folder'`: the tab said `~/Documents`. Open Folder in Editor went
  straight to an Editor window with the clue logged (ssh 8254, start = `ps`, port 49159 = `lsof`'s); the window then
  said the machine has no Terminal service to tunnel through: the seeded machine has no SSH record, and the VM build
  can't store a key ("The persisted SSH key catalog is malformed, unreadable, or too large", no Keychain entitlement),
  so a real machine couldn't be added there. Open Folder Here: the new alert; its button sent the same request. **Not
  seen in the app:** the folder opening over a real connection; covered by the live test of the same code path below
  the Editor. VM stopped, its key and config removed, tunnels closed.

## Installed (0.4.653)
- His Mac, 01:21 2026-11-27, first try, running, no crash reports. The iPhone later that day, once reachable (read
  back 0.4.653). Headset unavailable (on 0.4.649).

## His look at 0.4.653 (2026-11-27)
- "It works!": on his Mac, a local tab running `ssh` to his server, Open Folder in Editor opened the shell's folder
  there. The first run of the whole path over a real connection.

## Next
- The headset on 0.4.653 when reachable. Committed on main at his word (2026-11-27), not pushed.
- If wanted: macOS servers (no /proc: `ps`/`lsof`), mosh, OSC 3008 where a server sends it.
