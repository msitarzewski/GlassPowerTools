# Bringing the Mac's tab features to Linux tmux hosts (2026-12-02)

**Status: parked as a future upgrade, B-F58** (the owner, 2026-12-02, on reading the survey: "Let's put this in the
memory bank as a future upgrade. We really need to get the Apple ecosystem nailed."). Nothing built; pick it up from
the Open section when he names it.

**Owner:** the coordinating agent. **Authorization:** survey only. The
owner, after the following proposal (`2026-12-02_active-windows-and-sets.md`, Open): "Less than Mac leads, but more the
tmux host leads, maybe? I've considered moving these tabs and windows to [his Linux server] and using it just like I do
here. That wouldn't be mac then, it'd be Ubuntu", then "[it] is on 26.04 too. Ok, so we're learning that there may be
other server operating systems than Mac and we need to figure out how to scale the cool to them." Building any of it
needs his word on the order and on the agent-tabs trust question below.

## Survey

Read only (no tmux run). Two passes: an inventory agent over `Sources/`, help and task notes, and the coordinator's own
checks of its key citations (`canCoordinate`, OSC 52, Pi's switches, Codex's files, the tmux version gates, the agent
tabs plan).

**Already the same on any tmux host over SSH:** sessions that outlive the app (D44) and rejoin only their own (D111);
control mode with full history (D83; 2,150 of 2,150 lines on the Linux VM's tmux 3.6); Active (list, open, take over,
end, open together); tab names (`@glass-name`); the program, agent mark and identity from the host's `ps`
(`TerminalTmux.swift:318-331`, "the same on Linux and on a Mac"); an agent's state on its tab (Codex and OpenCode
report it, Claude Code and Antigravity are read from the screen); needs-you, bell (`@glass-bell`), Dock count and
notifications; workers under their driver (`@glass-driver`); Get Info but its Plan row; Find and history; paths in
output (Open Folder in Editor, Quick Look, Watch Log File); dropped files and pasted pictures uploaded; type-ahead's
prompt detection after one Install per machine.

**Mac only, or weaker over SSH:**

| What | Where | Why | Linux route (proposed) |
|---|---|---|---|
| Windows following each other (D113 phase 2) | not built | — | the window on the host as session options beside `@glass-name`; see the windows task note |
| Agent tabs (`glass`, `glass mcp`) | `MacWorkspaceController.swift:807-810` (`canCoordinate`: every pane `.local`); `MacAgentTabs.swift:10`; plan step 4, `2026-11/2026-11-27_agent-tabs.md:83` | local Unix socket; the caller known by its process (`LOCAL_PEERPID`, lineage to a pane); the Mac's tmux binary; `GlassTerminalHost` is `#if os(macOS)`, Darwin sockets | `glass` built for Linux and installed on the host, acting on the host's tmux itself; Allow Coordination kept as a session option. On a host, any program running as the person could claim to be any tab: the guardrails hold by agreement there, not by the kernel. His call. |
| Setting glass up for agents (Add/Remove, the banner) | `MacGlassAgentTools.swift:65-80`; `MacLocalTmux.swift:327-331` | the Mac's PATH, config files and process table | the same `mcp add` run over SSH once `glass` exists there |
| Codex's sub-agent count and Get Info's Plan | `MacCodexSubagents.swift:74-84`; `MacWorkspaceController.swift:655-659` | the Mac's `~/.codex` files | read the host's `~/.codex` over the connection, per host not per tab |
| Pi's state (and Antigravity's switch) | `MacLocalTerminalPaneView.swift:957-966` | the switches are given to local sessions only | `-e` on the host session's `new-session` (tmux 3.2+); meanwhile, exports in the host's shell start-up |
| New tab or split in the same folder | `MacWorkspaceView.swift:1056-1070`; `MacLocalTerminalStart.swift` | folder taken from a local pane only; ⇧⌘T on an SSH tab opens at home | the SSH pane's folder is already read from tmux; pass it as the claim's starting folder |
| Programs copying to the clipboard | `SwiftTermHostView.swift:220` (OSC 52 writes denied); `MacProgramCopy.swift` | a remote program can only use OSC 52 | allow OSC 52 writes for SSH tabs behind consent; check tmux forwards them to a control client |
| Launch offers ("still running", "weren't reopened: your Mac restarted") and Show All Windows' sessions in no window | `MacLocalTmuxLaunchOffer.swift`; `MacLocalTmux.swift:578-638`; `MacTerminalExpose.swift:127-131` | the Mac's own tmux and boot time | the host listings Active makes; boot time from `/proc/stat` |
| Active's repository line for sessions no tab shows | `TerminalTmux.swift:224-227` | the last `@glass-repo`/`@glass-branch` a tab kept | read the repository in the listing |
| Finding tmux | `TerminalTmux.swift:294` (`searchPath`: Homebrew's folders only) | written for a Mac | add `~/.local/bin` and Linuxbrew's folder |
| Background server, folder permissions, End All | `MacTmuxService.swift`, D66, D115 | launchd, TCC: macOS problems | not needed |

## Ubuntu 26.04's tmux

3.6a (release 3.6a-2): control mode needs 3.2, theme colours told to tmux 3.5. Ubuntu revisions, from Launchpad's
changelog: 3.6a-2ubuntu0.2 (updates, 2026-10-21) "Don't notify clients if not fully initialized (LP: #2169164)", a
server crash while a control-mode client connects; 3.6a-2ubuntu0.3 (proposed only, 2026-11-10) "Fix server crash when
control client session is destroyed (LP: #2172659)", in `control_check_subs_timer`, which serves format subscriptions
(`refresh-client -B`). Glass uses no subscriptions today; following must poll on a host without that fix rather than
subscribe. Sources: https://launchpad.net/ubuntu/+source/tmux/+changelog,
https://www.ubuntuupdates.org/package/core/resolute/main/proposed/tmux.

## Open

- His word on the order. Proposed: (1) following through the host, with the small items (same folder, Pi's switches,
  finding tmux, launch offers from host listings, the repository line); (2) agent tabs on servers, after his call on
  trust there; (3) Codex's files and the clipboard.
- Untested on a real Linux host: agent state there (only the VM and Mac runs are recorded). Tests go on the test VM.
