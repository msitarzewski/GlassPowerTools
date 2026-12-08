# Agent tabs: an agent opens tabs, starts other agents and types into them

**Status:** Proposed (design for the owner's review), 2026-11-27. Branch `feat/agent-tabs`, made from main at
`a17d0aa1`. Nothing built yet.

## The ask
The owner, 2026-11-27: give an agent running in a tab tools to open a tab, start another agent (Codex, say) in it and
send it instructions *through the actual terminal*, not by piping, so the coordination can be watched. Today he does
it by hand: one agent writes a brief per worker and he pastes each into the worker's tab. Also: each agent tab shows
how much of the plan's limits is left (5-hour, weekly). He chose to study what exists and build the best version.

## What exists here already
- Local tabs are sessions on the Mac's own tmux server (`Sources/GlassTerminal/macOS/MacLocalTmux.swift:5`), and each
  tab has a control-mode client (`Sources/GlassTerminalEmulator/TmuxControlClient.swift`).
- The app knows which agent runs in a tab (`TerminalAgent.identify`, `Sources/GlassTerminal/TerminalAgent.swift:152`)
  and draws its mark and colour.
- The emulator tracks bracketed-paste mode (`Sources/GlassTerminalEmulator/TerminalEmulator.swift`); SwiftTerm
  handles OSC 777 notifications and OSC 9;4 progress (`Packages/SwiftTerm/Sources/SwiftTerm/EscapeSequenceParser.swift:589`).
  No handler yet for OSC 7501 (program status).
- 0.4.653 matches a process to a session by start time and connection; the same matching serves Codex below.

## Where the ideas come from
A study of other terminals and agent managers (kept outside the repository). The parts adopted, by source: the paste
sequence (Diri, kitty's `--bracketed-paste auto`); the draft and dialog guard (cmux); holding messages until the
worker is at rest (agent-manager); authority by lineage with caps (Diri); a sender label (cmux, agent-manager, Claude
Code's cross-session messages); agent-opened tabs that don't take focus (cmux); start agents from an argument list,
not a typed command line (Claude Code issues; a fresh shell drops typed lines over 1024 bytes).

## Design (proposed)

### The command
A small `glass` command on PATH in every local tab, talking to the app over a Unix socket. Each tab's tmux session
carries `GLASS_TAB` (its id) and `GLASS_TOKEN` (a per-tab secret); the app also checks that the caller's process
descends from that tab's pane. An MCP mode of the same command (`glass mcp`) comes after the CLI.

| Verb | Does |
|---|---|
| `glass open [--agent codex] [--cwd DIR] [--worktree BRANCH] [--name N] [-- argv…]` | New tab in the caller's window, next to it, without taking focus, marked as opened by the caller. Started from an argument list. Prints the tab id. |
| `glass send TAB [--no-submit] TEXT\|--file F\|-` | Waits until the worker is ready and at rest, pastes once as a bracketed paste, waits briefly, presses Enter once, checks it arrived. Never resends; an unknown outcome is reported, not retried. Refuses (with the reason) while a human draft or a dialog is on screen. |
| `glass read TAB [--lines N] [--since CURSOR]` | The screen and scrollback as text, soft wraps joined; a cursor for "what's new". |
| `glass wait TAB… [--until needs-input\|idle\|done\|exited\|any] [--timeout S]` | Blocks until the state is reached *after* the call (an earlier idle doesn't count). |
| `glass list` | The caller's tab, its parent and children: agent, state, limits. |
| `glass close TAB` | Closes a child tab (its tmux session ends). |

Delivery goes through the tab's tmux session (load the text into a buffer, paste with bracketed paste, then Enter),
so the worker sees exactly what a person pasting would produce, and the tab shows it.

### Agent state on tabs
Layered, best signal first: OSC 7501 where the agent sends it inside tmux (Codex and OpenCode do; Pi does when the
tab's environment has `PI_PROGRAM_STATUS=1`; Claude Code and Antigravity do not, see Phase 0), kept as the
protocol's records (a root record and child records by `id`) under its limits and rules; for Claude Code, its hooks
when the user turns them on (exact, and they carry `TMUX_PANE`); for Antigravity, its status-line `agent_state`; OSC
9/777 notifications and the bell; then per-agent screen rules (input row, dialog footers, dim placeholder text) in a
data file the user can override. States shown: working, **needs you** (permission or question), idle, done, error.
"Needs you" looks different from idle; other tools' users complain most about those two looking alike.

### Guardrails
- Off until the user turns it on in Settings (his decision 2).
- One level (his decision 5): an agent drives only tabs it opened; the workers get no tools. Never the user's other
  tabs, never SSH tabs. At most 8 workers per tab (a setting).
- A worker tab shows who drives it. Typing in a worker tab takes it over; the driver's sends wait until it is handed
  back.
- Messages carry a short sender line ("From agy in tab ‘build’:") so the worker knows it isn't the user.
- The app never answers a worker's permission or trust prompts. Every action is logged.

### Plan limits on agent tabs
- **Codex:** read passively from the Codex session file of the Codex running in the tab (`token_count.rate_limits`:
  used percent, window length, reset time, credits), matched by folder and start time. No setup.
- **Claude Code and Antigravity:** they hand their limits only to a status-line command. An opt-in helper
  (`glass statusline`) installed into the agent's settings by a button in Settings, with a backup and an undo: it sends
  the limits to the app keyed by the tab and runs the user's own status-line command, printing its output unchanged.
- **Copilot, Cursor, Gemini CLI:** they don't expose it; the tab shows nothing rather than a guess.
- Windows are account-wide; each value shows when it was seen; countdowns from the reset time.
- Never: vendor endpoints, the user's login, `/usage` scraping.

### Phases
0. **VM experiments:** whether OSC 7501 from Claude Code and Codex reaches our emulator through tmux control mode
   (Claude Code asks tmux whether 7501 is supported); what a tab shows when Claude Code's agent teams split panes in
   its tmux session; the paste sequence against Claude Code, Codex and agy.
1. **State and limits on tabs**: useful alone, and `wait` needs it.
2. **The `glass` command** with the guardrails, Mac local tabs.
3. MCP mode and agent instructions; Claude Code agent teams opening as our tabs.
4. Agents on servers, over the tab's SSH connection.

## Decisions
His answers, 2026-11-27:
1. Delivery: he asked which agents have inboxes (answered below the design); open.
2. **Off until enabled** in Settings: "I don't want to force AI on anyone." Supersedes the ask-on-first-use proposal.
3. **The sender line: yes.**
4. He asked why the status-line helper is needed and proposed instead an **Agents window**: each agent's status
   while in use, charts, time remaining at the current rate of use. The helper stays the only way Claude Code's and
   Antigravity's limits reach the app; the window is where they show. Window to be confirmed before building.
5. **Worker tabs as a tree** under their parent. **One level only:** workers don't get the tools (his question;
   agreed). Supersedes depth 3.

Later the same day:
- ~~1: Claude Code's own messaging socket becomes an option beside typing~~ — my misreading of his "it should be an
  option", which answered "should any tab you open yourself be able to coordinate?". **Superseded the same evening**
  by his clarification (a screenshot of a tab's Get Info): **coordination is allowed per tab**, a switch on the tab
  ("Add an 'allow coordination' here so it's per tab?"). Tabs have no per-tab settings yet (their menu: Get Info, Copy
  tmux Session Name, Rename, Use Automatic Name, Close). Proposed: shown only with the feature on in Settings; off
  for each tab until switched on; kept on the tab's tmux session (`@glass-coordinate`, as `@glass-bell` is) so it
  survives restarts and is the same on every device; never offered on a worker tab. **Placement, his pick:** a
  switch in Get Info ("Coordination") plus a checked "Allow Coordination" item in the tab's right-click menu, both
  the same setting. Typing stays the only delivery; Claude Code's socket is not planned.
- He said to start phase 1 (2026-11-27, late evening).
- 2026-11-28, with a screenshot of 0.4.654's "Done" on a Claude Code tab: "Let's move these stati to colored bars under
  the agent's icon instead". Done: a 3-point capsule under the mark (needs you orange, done green, error red, taken
  over grey), drawn over the row so its height stays; the words stay in the row's spoken value and its help. Working
  keeps the pulse, no bar (my reading; his to change). **Superseded the same day:** on his own sidebar (many Codex
  tabs finished, one waiting) it was "really busy": a waiting tab said so three ways (mark turned orange and glowing,
  an orange glow under the row, the bar). His rule: "The mark, pulsing is for working"; states of need (bell, needs
  you, done, error, taken over) go behind the mark or in a left bar. Mockups (a private canvas: today, left bar, tint
  behind the mark, solid tile, leading dot, left bar with done faded); his pick: **E, the left bar, "with the full
  green for done"**, and "This will need to transfer to every version across all platforms too." Then: "a more
  precise aligned tree for nested agents" (a line from the driver's mark turning into each worker's).
- Implemented (2026-11-28): `GlassAttention` in GlassShell, one per tab, the most urgent first (needs you, error,
  bell, done, taken over), colours orange, red, orange, green, grey; `glassAttentionBar` at a row's leading edge (out
  in its margin) or inside a card's. Every row and card that glowed for the bell now shows it: the Mac sidebar, Show
  All Windows and its cards, the window overview and carousel tiles, the iPhone/iPad fold panel, Vision Pro's sidebar,
  Active's rows (open and running) on every device. Where the system draws the item (iPad tab bar, the iPhone's tab
  menu) a symbol in the colour; on an orb's ring the colour glows behind the mark, which keeps its own; a window alone
  on its orb takes a rim in the colour. The mark is never recoloured. Mac sidebar tree: `MacAgentTreeBranch` (trunk,
  tee, last; only where a worker's rows are together under its driver) and lines met to each mark's measured bounds.
  Tests: `GlassAttentionTests`, `TerminalAttentionTests`, `MacAgentTreeTests` (each shown to fail with the order or the
  tree walk broken); 1,449 terminal and 448 shell tests pass; iOS and visionOS compile. **VM (macOS 26.6, tmux 3.7c,
  stand-in agents named for each agent):** one sidebar with a driver and two workers (one taken over), done, error,
  needs you, a bell and two working tabs: each bar in its colour, the working ones only pulsing, the tree's lines
  meeting each mark, in dark and light; the same bars inside the window overview's cards. Not pictured: the orb's
  glow, Active's rows, iPhone/iPad and Vision Pro (same modifier; compile only). **0.4.656** (not released, not
  committed) installed on his Mac (running, no crash reports) and iPhone; the headset unreachable.
- The Agents window: "yes, but let's see it": a mockup made (a private canvas, not in the repository): the window
  with a section per agent in use (its tabs and their states, context fill, 5-hour and weekly gauges, a chart of the
  window with the projection to full, the reset), Codex's use per day from its session files, Copilot "not
  reported"; and the sidebar with worker tabs as a tree. His look (2026-11-27): "it's a great start". To correct
  in it: only the windows each plan reports (his Claude Code plan reports weekly only); OpenCode and Pi on local
  models report none.
- He asked whether each window has a hash so only a parent's children take its orders and IDs aren't discoverable.
  Proposed: callers known by process ancestry (not a secret in the environment, which other processes can read);
  `glass open` returns a random handle valid only from that parent; `glass list` shows only the caller's workers; no
  command lists tabs or windows. Stated limit: an agent running as the user can still reach tmux directly, so this
  stops mistakes, not a hostile program; options beyond it: workers on a separate tmux server with a private socket,
  and workers in their agent's own sandbox (to test).

### Inboxes (answer to 1)
Only Claude Code has a real one: a per-session messaging socket for other Claude sessions, which labels incoming
messages as from another session, can accept, hold or refuse them, and can say when the session goes idle. Hooks can
serve as a makeshift inbox where an agent's hook can hand it text when it stops (cmux and Warp do this): Claude Code,
Codex, partly Antigravity and Copilot. Codex also has a programmatic server mode, but that is a different way of
running Codex, not the one in a tab. Typing is the only path that works with every agent.

## Phase 0 results (2026-11-27, macOS VM, tmux 3.8, no agent signed in)
His word: "go ahead with the VM experiments". Scripts and logs in the working-files folder (`<work>/agent-tabs/`).
- **E1, Claude Code's state signal inside tmux.** Claude Code 2.1.332 (read from its binary) turns OSC 7501 on only if
  the terminal answers `OSC 7501 ; ?` before its DA1 query is answered (a 2 s probe); no setting forces it. In a pane,
  tmux answered XTVERSION and DA1 within 0.1 ms and ignored the 7501 query, so Claude Code in a tmux tab sends no
  7501. Our control-mode client does see the query in `%output`, too late to win. Everything a program sends reaches
  the control client raw in `%output`: OSC 7501 reports, OSC 9, OSC 777, the bell, the title. Codex 0.172 writes
  7501 (`app=codex`, with `kind`) and OSC 21337, and has no `7501;?` probe string; whether it sends them in tmux needs
  a signed-in run.
- **E3, the paste.** `load-buffer` + `paste-buffer -p` wraps the text in `ESC[200~ … ESC[201~` only when the program
  has turned bracketed paste on; without `-r` tmux turns each LF into CR, with `-r` the LFs stay; a separate
  `send-keys Enter` arrives as its own `\r`. Without bracketed paste every line break would submit, so `send` must
  require it.
- **E4, readiness.** tmux exposes it: `#{bracket_paste_flag}` (tmux 3.8 manual).
- **E5, sandboxes.** Unsandboxed, a process reached the private and default tmux servers and Unix sockets in /tmp and
  Application Support. Under `codex sandbox` (default and workspace-write) and Anthropic's sandbox runtime (`srt`,
  default settings) every one of those connections was refused ("Operation not permitted"). So workers started in
  their agent's sandbox can't reach tmux or our socket; and a coordinator whose shell commands are sandboxed can't
  run `glass` either, unless the socket is allowed (Claude Code's sandbox settings take Unix socket paths) or the
  tools come through MCP, whose servers the agent starts itself.

## Phase 0, signed-in runs (2026-11-27, the throwaway VM copy, tmux 3.8, Codex 0.172.0, Claude Code 2.1.326)
His word: "Ok, go ahead and start". He signed each tool in from his own browser (Codex by device code, Claude Code by
its one-time code); afterwards both were signed out and the VM copy recreated from clean. Each tab was a session on a
private tmux server with a control-mode client set up as `TmuxControlClient` does (size, `scroll-on-clear off`).
Scripts in `<work>/agent-tabs/` (`tabs.sh`, `row.py`, `hook-dump.sh`, `statusline-dump.sh`), logs beside them.
- **Delivery works with both.** One `paste-buffer -p -r` and a separate Enter: a three-line brief arrived as one
  message with its line breaks and was answered; a 59-line, 5 KB brief collapsed (Claude Code `[Pasted text #1 +59
  lines]`, Codex `[Pasted Content 5178 chars]`), one Enter submitted it, and both answered from its last line. Claude
  Code's hint "paste again to expand" means a resent paste changes the first: never resend.
- **`#{bracket_paste_flag}` is not readiness.** It was on during every dialog seen: Codex's folder trust and its
  permission prompt; Claude Code's theme picker, security notes, folder trust, a "try it" feature offer and its
  permission and question dialogs. A blind Enter took each dialog's default: Claude Code's folder trust defaults to
  "No, exit" (it quit); the feature offer to "Yes, try it" (it switched to full-screen rendering, and the brief pasted
  into the offer was lost). So `send` needs, besides the flag: Codex's 7501 state `idle`/`done` (not `blocked`), or for
  Claude Code the composer row present and no dialog footer ("Enter to confirm", "Enter to select", "Esc to cancel");
  Codex's prompt footer reads "Press enter to confirm or esc to cancel".
- **Drafts can be told from placeholders by attributes** (`capture-pane -e` on the cursor row): Codex's empty composer
  is `›` plus dim placeholder text, a draft is plain text; Claude Code's is `❯` plus its own reverse-video cursor, and
  in full-screen mode a dim suggestion; a draft is plain text before the cursor block.
- **A pane in a tmux mode swallows keys.** A `run-shell` of mine (without `-b`) left the pane in view mode; the next
  Enter and paste went to the mode, not the agent (tmux then reported the flag off). The app itself scrolls back with
  copy mode (`MacLocalTmux.swift:402`), so a person scrolled up in a worker tab would swallow a send the same way:
  `send` checks `#{pane_in_mode}`.
- **Codex's state is exact.** In tmux it sends `OSC 7501 ; state=idle|working|done ; app=codex` and, while a
  permission prompt is up, `state=blocked:app=codex:kind=permission`; the title carries a spinner and the thread name.
  Its commands run as children of the tab's process (pane shell → `codex` → `zsh -c …`), no daemon, so lineage works.
  Its sandbox refused tmux's socket; Codex then asked to run the command outside the sandbox, offering "don't ask again
  for commands that start with …", so one approval of `glass` covers later calls.
- **Claude Code in tmux signals nothing**: no 7501 (it asked `7501;?`, as predicted), no title change while working or
  waiting (the title is `✳` plus the topic), no notification or bell in 70 s at a question. Its **hooks are exact** and
  name the tab: each hook inherits `TMUX_PANE`. `PermissionRequest` fires the moment a permission or question dialog
  appears (`AskUserQuestion` counts), `Notification` (`permission_prompt`) about 6 s later, `PostToolUse` and `Stop`
  after the answer; an Escape at the prompt ("Interrupted") fired no `Stop`, so the screen settles that case. The
  version has 27 hook events, among them `TeammateIdle`, `TaskCreated`, `TaskCompleted` and `SubagentStart`.
- **Limits.** Claude Code's status-line input has no `rate_limits` before the first reply, then only the windows the
  plan has (here `seven_day` with `used_percentage` and `resets_at`; no `five_hour`). Codex's session file
  `token_count.rate_limits` held one weekly window (`window_minutes` 10080), `resets_at`, `credits` and `plan_type`.
  So the Agents window shows the windows each agent reports, not a fixed pair.
- **Agent teams.** By default Claude Code ran the teammate inside the one pane (a "main / teammate" list under the
  composer). With `teammateMode: "tmux"` it split the tab's own window: the lead's pane went to 47 of 160 columns, the
  teammate's took 112, and the split closed when it finished; Claude Code also set `pane-border-status top` on the
  window and left it, so the tab's pane stayed a row short. The app draws one pane per tab, so phase 3 must show such
  panes (as worker tabs) or keep the tab's window as the app set it. `CLAUDE_CODE_TEAMMATE_COMMAND` exists in the
  binary; what it controls is to be read before phase 3.
- **Both agents now have a built-in agents view** (`← for agents`; Codex calls it the Agent Command Center). Not yet
  examined; to study before phase 2.
- **Antigravity (agy 1.5.18)**, a second run in a fresh VM copy: installed with Google's script at his word (the copy
  read first; the Homebrew cask `antigravity-cli` installs the same program), signed in by him with Google's one-time
  code, signed out with `/logout`, the copy recreated from clean. Its first-run "Terms of Service & Data Use" screen
  has data sharing ticked by default; it was unticked (his account's choice, not ours to make).
  - Delivery as with the others: three lines as one message; 60 lines as `[Pasted text #1 +60 lines]`; one Enter.
  - Bracketed paste on in every dialog (sign-in method, terms, folder trust, the command permission prompt).
  - It asks `7501;?` (its release notes: it reports state only where the terminal says it supports it), so in tmux it
    sends no 7501, no title (`/title on` and title scripts exist; not tried) and no notification.
  - **Its status line is a state source:** the JSON it hands a status-line command (same settings shape as Claude
    Code's, in `~/.gemini/antigravity-cli/settings.json`) has `agent_state` (`idle`, `working`, `tool_use` seen),
    `cycle_mode`, `plan_tier` and `quota` buckets `gemini-5h`, `gemini-weekly`, `3p-5h`, `3p-weekly` with
    `remaining_fraction`, `reset_time`, `reset_in_seconds` (unused buckets carry a 1970 reset time). It also carries the
    account's email address, which the helper must drop. At a permission prompt `agent_state` stayed `tool_use`, so
    "needs you" comes from the screen ("Run this command?", "Requesting permission for:").
  - Hooks: `~/.gemini/config/hooks.json`, each hook named at the top level (`{"name": {"PreToolUse": [{"matcher":
    …, "hooks": [{"type": "command", "command": …}]}], "Stop": [{"type": "command", …}]}}`; a Claude Code-style
    `"hooks"` wrapper loads as one hook named "hooks"); events SessionStart, PreInvocation, PreToolUse, PostToolUse,
    Stop; camelCase input (`hookEventName`, `toolCall`); `TMUX_PANE` inherited. No permission or notification event.
    A failing PreToolUse hook blocks the tool call, and in plan mode a hook script was refused, so our helper must
    never fail and can't be the only source.
  - Its commands descend from the tab (pane shell → `agy` → `zsh -c …`). Default mode "auto" ran `rm` unasked.
  - agy has its own multi-agent mode, `/swarm` (a coordinator, members, a shared board); for the landscape study.

## Phase 0, OpenCode and Pi (2026-11-27, the throwaway VM copy, tmux 3.8, OpenCode 2.4.2, Pi 1.7.0)
His word: "approved" (install both, use his Mac's local inference). No sign-in: both used a local model
(`qwen3.6:35b-a3b-coding-nvfp4`) served by Ollama on his Mac, reached from the VM over the host network; loaded for the
run and unloaded after. OpenCode from its own Homebrew tap (`anomalyco/tap/opencode-v2`, the formula read first); Pi
with its installer (`pi.dev/install.sh`, read in full first), its install telemetry turned off
(`enableInstallTelemetry: false`). Copy recreated from clean afterwards.

The runs used one script for every agent, `agentprobe.sh` + `agentprobe.py` in `<work>/agent-tabs/`: a tab set up as
the app sets one up, with the control client's output timestamped; commands to type, send (one bracketed paste,
one Enter), read the cursor row and the bottom rows with their attributes, watch state changes, print the process
tree, and decode what the program sent (OSC 7501 records with `msg`/`title` decoded, OSC 9/777/99, bell, title,
terminal queries, modes). A self-test runs first: a fake program's 7501, notifications, title and bell must all be
caught, and a quiet tab must show none of them (it passed; it fails if the decoder misses one).
- **Pi.**
  - Delivery: three lines as one message, 60 lines (5 KB) as one message; one Enter each.
  - Input row: empty is a reverse-video cursor block alone (`<7> <0>`); a draft is plain text before it.
  - Plain tab: it asks `7501;?`, gets no answer from tmux and sends nothing but its title (`π - <folder>`).
  - With `PI_PROGRAM_STATUS=1` in the tab's environment (Pi's documented switch: report without asking), its reports
    reach the control client: `idle` at start, `working`, then `done`, and `blocked kind=question` with the dialog's
    first line as `msg` while a dialog waits; after Escape, `working` then `done`.
  - Pi has no permission prompts of its own; users add them as extensions (its `permission-gate.ts` example asks
    before `rm -rf`, `sudo`, `chmod 777`). Bracketed paste stays on during that dialog and its default is "Yes".
  - **A blind Enter approved a dangerous command**, in this run, by my mistake: keys I sent while testing Shift-Enter
    landed while that dialog was up (7501 said `blocked` 1.2 s before the Enter) and Pi ran `rm -rf` on the empty test
    folder. A `send` that checks the state first refuses there; nothing else is a safe default.
  - Commands descend from the tab (pane shell → `pi` → `bash -c …`).
  - **Shift-Enter:** Pi warns at start that tmux's `extended-keys` is off; then tmux sends Shift-Enter as Enter, which
    submits. With `set -s extended-keys on` on the server (and Pi restarted) the warning goes, `pane_key_mode` reads
    `Ext 2` and Shift-Enter makes a new line. What the app's own server sets, and what the app sends for Shift-Enter,
    is not checked yet.
- **OpenCode 2.4.2.**
  - Delivery the same: three lines and 60 lines each as one message, one Enter.
  - Input row: `┃` plus grey placeholder text (`Ask anything…`, colour 128,128,128) when empty; a draft is white text.
  - **Sends 7501 inside tmux without waiting for an answer** (as the protocol allows): root `idle` at start;
    `working` with the session's title; a child record per session (`id=ses_…`); at the end `clear` for the session
    and root `idle`. It never reports `done`, so for OpenCode "finished" is working followed by idle.
  - Bash runs without asking by default. With `"permission": {"bash": "ask"}` it reports `blocked kind=permission`
    (`msg` "Permission needs input", `title` the command) and shows "Permission required" with "Allow once" selected,
    so a blind Enter approves there too; bracketed paste stays on. Escape rejects (session cleared, root idle).
  - **Tabs share one background server.** The first OpenCode starts `opencode serve --service` (state file
    `~/.local/state/opencode/service.json`, a fixed port); later tabs use it, and it outlives the first tab (reparented
    to launchd). So the commands of every OpenCode tab run under that server, not under their tab: process ancestry
    can't name the tab. What does: each command's environment carries its own tab's `TMUX_PANE` and
    `OPENCODE_SESSION_ID`, the same id as that tab's 7501 child record.
  - **Its state reports cover other tabs' sessions.** Seen twice: an idle OpenCode tab reported `working`, with the
    other tab's session id and title, while the other tab worked. So the app can't take an OpenCode tab's root record
    at its word when two OpenCode tabs run; it needs the session ids (the tab where the work was sent, or the screen).
    Looks like an OpenCode bug.
  - Its plugin format changed in 2: a plugin in the 1.x shape (`export const X = async () => ({ event })`) is refused
    ("must export a default definition with an id and an effect or setup function"). Not needed here, since its 7501
    is exact.

### The general pattern (from five agents)
Built once for all agents: delivery (one bracketed paste, a separate Enter, never resent); tmux's own checks
(`bracket_paste_flag` on, `pane_in_mode` off); the OSC 7501 records. Per agent, a small profile (a data file):
- how it's recognised (program name; Pi renames itself);
- what to put in the tab's environment (Pi: `PI_PROGRAM_STATUS=1`);
- its state source, best first: its own 7501 (Codex, OpenCode, Pi with the switch), else hooks (Claude Code), else
  the status line (Antigravity), else screen rules;
- its input row, empty against draft, and its dialog footers, for agents whose state can't say "needs you";
- how its commands name their tab (process ancestry for Codex, agy and Pi; `TMUX_PANE` plus the session id for
  OpenCode; Claude Code's hooks carry `TMUX_PANE`, its tool commands' ancestry not yet checked);
- its limits source, or none (local models have none).
Every dialog seen in five agents keeps bracketed paste on, and most default to the risky answer, so `send` must
refuse whenever the state or the screen shows a dialog. A new agent is a run of the script plus a check of the draft
against the agent's code or docs.

## Phase 1 build plan (2026-11-27, his "start phase 1")
State on tabs, then Codex limits. Reuse: SwiftTerm's `parser.oscHandlers` (as `TerminalPromptTracker` installs 133/633),
`SwiftTermHostModel` (which keeps `bellNotice`, `outputActivity`), `TerminalTabMark` (agent mark, pulse, bell glow),
the bell's unseen notice / Dock count / notification, `MacLocalTmux.Launch.sessionEnvironment`, `TerminalProcessTable`.
1. **1a. OSC 7501 records** (`GlassTerminalEmulator/TerminalProgramStatus.swift`): the spec's parser and record set —
   pairs, value set, base64 `msg`/`title` refused with control characters, every limit (4096 / 16 / 2732→2048 /
   256→192 / 32 / 128-32-8 / 256 records, least recently updated dropped), ids and `clear` of a subtree, `app`
   inheritance, kinds only with `blocked`, progress 0–100 only with working/blocked; working/blocked (and idle) dropped
   when the program ends (the shell's command-finished mark), done/error kept. Wired in every engine beside the prompt
   tracker; kept on `SwiftTermHostModel.programStatus`. Tests: the spec's examples, each limit, and the five agents'
   real reports from Phase 0, end to end through SwiftTerm with no window.
2. **1b. A tab's state**: needs you (any record `blocked`), working, done (until seen), error, idle; from 7501, else
   today's output pulse. Shown on the tab mark and the sidebar row as in the approved mockup (needs you orange and
   distinct from idle); Get Info gains a State row; needs-you and done out of sight use the bell's notice path (Dock
   count, notification). OpenCode's reports from other tabs' sessions: shown by the session's child record only.
3. **1c. Pi**: `PI_PROGRAM_STATUS=1` in local tabs' session environment.
4. **1d. Answer `OSC 7501 ; ?`** in terminals the app emulates without tmux (Basic terminals, SSH without tmux), so
   Claude Code, Antigravity and Pi report there; never in a tmux tab (tmux answers DA1 first; the reply would arrive
   as typing).
5. **1e. Screen rules** for agents silent in tmux (Claude Code, Antigravity): a per-agent data file (input row, dialog
   footers, "esc to interrupt") → working / needs you / idle. Tests replay Phase 0's recorded control-mode output.
6. **1f. Codex limits**: tab → its `codex` process (process table) → the session file it has open → the last
   `token_count.rate_limits`; shown in Get Info.
Validation: unit tests per step (each shown to fail without its change); a VM run of the built app with OpenCode and
Pi on the local model; then a Mac build for him. Status-line helper, hooks and the Agents window follow phase 1.

**Progress (2026-11-27, night; uncommitted):**
- 1a built: `TerminalProgramStatus.swift` (report parser, records, reader that also answers the query),
  `SwiftTermHostView.swift` (a reader in each of the three engines; `SwiftTermHostModel.programStatus`; the shell's
  command-finished mark ends the program's records; in-sight passed on from the bell notice),
  `TerminalBellNotice.swift` (`onSightChanged`). Tests: `TerminalProgramStatusTests` (spec examples, every limit, the
  agents' real reports, activity, unseen finish, end to end through SwiftTerm, the query answer) — 24 passed with the
  bell suite before the query answer was added.
- 1b built (Mac): `TerminalTabActivity.swift`; `MacWorkspaceController` (`programActivity`, `isWorking`, `needsYou`,
  Get Info's State); `MacWorkspaceView` (mark pulse from the agent's word, orange mark and row glow for needs you,
  "Needs you" / "Done" / "Error" at the row's end, the state first in the row's help); `TerminalSessionInfo` (State
  row). Not yet: notification and Dock count for needs-you; iPhone/iPad/Vision Pro sidebars.
- 1c built: `PI_PROGRAM_STATUS=1` in new local tabs (`MacLocalTerminalPaneView.agentEnvironment`), the session's
  environment under tmux, the process's without; a value the Mac's environment sets is kept. Tabs made before the
  build don't have it (tmux applies `-e` when it makes the session).
- 1d built: the query answered in the reader; tmux tabs drop it (existing `isTmuxControlClient` / `isFeedingControlOutput`
  rules).
- Tests: 89 in the 8 affected suites pass (the two exact-launch-arguments tests now expect `-e PI_PROGRAM_STATUS=1`
  where tmux takes session variables; a new test pins the switch to the session, never the server, and keeps a value
  already set). Bite check (`<work>/agent-tabs/bite-1a.py`): the real code passes; dropping the control-character
  rule, the unseen-finish tracking, the in-sight hook or the query answer each fails its test; files restored.
- **VM run of the built app** (2026-11-27, Debug for the VM, throwaway copy, Pi 1.7.0 and OpenCode 2.4.2 on the host's
  model; captures in `<work>/agent-tabs/phase1-shots/`): a ⌘T tab in tmux had `PI_PROGRAM_STATUS=1` in its
  session's environment and not the server's; Pi idle: its mark, no word; Pi's permission-gate dialog: the row
  glowing orange, the mark orange, "Needs you" at its end; Pi finishing a 12 s task while another tab was in front:
  green "Done" on its row, gone once its tab was chosen; OpenCode's permission prompt: "Needs you", cleared on
  Escape; a Basic terminal (no tmux) with Pi started under `env -u PI_PROGRAM_STATUS`: "Needs you" too, so Pi had the
  app's answer to its query. Not seen: the pulse (stills); Get Info's State row (no right-click in the VM driver).
  Harness note: a `--ui-testing` run's workspace window reads `localTmux` from the standard domain
  (`MacWorkspaceController`'s default `defaults: .standard`), not the run's own suite; set both.
- **1e built** (his "keep building", 2026-11-28): `TerminalScreenRules.swift` (needs-you and working signs read from
  the last 10 rows with text; idle only where the working sign is reliable): Claude Code ("esc to interrupt";
  "Esc to cancel", "Enter to confirm", "Enter to select", "Do you want to proceed?"), Antigravity (its permission
  prompt only; its working screen wasn't recorded, so nothing else is said). Kept as the root record
  (`TerminalProgramStatus.readScreen`), never over a program's own reports (`heardProgram`, reset when the program
  ends); engines read the live screen (`liveScreenRows`); `SwiftTermHostModel.screenRules`, read as output settles;
  `MacWorkspaceController.followScreen` sets them from the pane's agent. VM run with a stand-in drawing Claude
  Code's real rows (a Node script named `claude`; no signed-in Claude Code): "Needs you" at its permission prompt in a
  tmux tab, "Done" after it finished out of sight.
- **Needs you outside the window**: an agent that begins waiting out of sight is counted on the Dock and notified
  ("… needs you", what it waits for) under the bell's own setting, taken back when seen or no longer waiting; a wait
  already seen isn't said again on leaving the tab (`needsYouUnseen`, `MacBellBadge`, `MacBellNotifications.waits`).
  "Done" stays in the sidebar only (quieter; his call to change).
- **1f built**: `CodexPlanLimits.swift` reads the newest `token_count.rate_limits` from Codex's session files
  (`$CODEX_HOME`, else `~/.codex`): windows named 5-hour / Weekly / by length, credits, plan, time written; account-wide,
  so not tied to a tab (no Codex process keeps its file open, checked on his Mac 2026-11-28; `codex resume` writes
  in the day folder where the session began, so the last 14 day folders are looked through). Get Info shows it as
  "Plan" for a local pane running Codex, read off the main actor.
- Tests: 105 in 10 suites pass; bite checks for 1e (3 mutations), the Dock count and notification (2), the Codex
  reader (3; the file-order one first didn't bite, which exposed the resumed-session gap above).
- **Every device**: a session sets its terminal's screen rules when its tmux pane is read (`TerminalSession.tmuxPane`
  didSet), so Claude Code on a server reads the same on iPhone, iPad and Vision Pro; the shared mark
  (`TerminalSessionMark`) pulses by the agent's word and turns orange while it waits; every list that glowed for an
  unseen bell (Vision Pro's rows and ornaments, the fold's tab panel, the window overview, the shell's orbs) glows for
  a waiting agent too (`SwiftTermHostModel.wantsAttention`).
- **VM run 3** (stand-ins for Claude Code and Codex, a made-up Codex limits record planted in the VM's session folder;
  notifications allowed through the banner's own Allow action): the row's accessibility value read "Working, …"
  while the stand-in worked; its permission prompt begun out of sight showed "Needs you", counted 1 on the Dock
  (AXStatusLabel) and was delivered as "✳ Claude Code needs you" (Notification Center's list); Get Info showed
  "State: Needs you" on that tab and "Plan: Weekly 42% used, resets Tue 7:17 AM · 1,234 credits" on the Codex tab.
- iOS and visionOS: `GlassTerminal` compiles for both simulators (the Codex reader is Mac-only: `#if os(macOS)`, as
  `homeDirectoryForCurrentUser` is). The build's own Mermaid step took Mermaid 12.3.0 → 12.4.0 (his 2026-09-23 rule);
  those files go with the next commit.
- **0.4.654** built from this branch (uncommitted) and installed for him with `build-install.zsh 654` (2026-11-28).
- Found on the way: Xcode 27.2 (27B52) couldn't run its Metal compiler ("missing Metal Toolchain") until
  `xcodebuild -downloadComponent MetalToolchain`; done 2026-11-27. App builds needed it too.

## Phase 2 build plan (2026-11-28, his "phase 2, the glass command")
Mac local tabs (tmux) first. Steps, each with tests that are shown to fail without their change:
1. **2a. The switches.** Settings: "Let agents open and drive tabs", off by default (his decision 2). Per tab:
   "Allow Coordination", a switch in Get Info and a checked item in the tab's menu (his pick), shown only with the
   Settings switch on, never on a worker tab or an SSH tab; kept on the tab's tmux session (`@glass-coordinate`).
2. **2b. The app's end.** A Unix socket in the app's Application Support folder (folder 0700, socket 0600); one JSON
   request per connection, one JSON reply (a `wait` replies when its condition is met or times out). The caller is
   found by the connecting process's ancestry (`LOCAL_PEERPID`, then parents) up to a local tab's pane (tmux
   `pane_pid`); else, for OpenCode whose commands run under its shared server, the `TMUX_PANE` the command sends,
   accepted only for a pane that is one of the app's tabs. Refusals say why and what to do.
3. **2c. The command.** The Terminal Host helper (small, signed, no AppKit) runs as `glass` when started by that
   name: a symlink in the app's folder, put first on PATH in tabs made while the Settings switch is on
   (`GLASS_AGENT_BIN` in the session environment, picked up by the shell integration).
4. **2d. The verbs.** `open [--agent A] [--cwd D] [--name N] [-- argv…]` (a new local tab right after the caller's,
   not chosen, its command typed into its shell; prints a handle valid only from that caller), `list` (the caller's
   workers: handle, name, agent, state), `send H TEXT|--file F|-` (only at rest: the worker's state idle or done, or
   unknown and quiet; bracketed paste on; the pane not in a mode; no dialog on its screen; not taken over by a
   person; then one bracketed paste with the sender line, a pause, one Enter; never resent), `read H [--lines N]`,
   `wait H… [--until needs-input|idle|done|exited|any] [--timeout S]` (a change after the call), `close H`.
   One level (a worker can't run them), at most 8 workers a tab, local tabs only.
5. **2e. In the sidebar.** Workers listed after their driver, indented, "Driven by <tab>"; typing in a worker takes it
   over (sends refused until "Hand Back to <tab>" in its menu); every action logged (`AgentTabs`).
Validation: unit tests for the protocol, the caller's identity, the guards, handles, caps and one level; VM runs:
a shell as the coordinator first, then a real agent (Pi on the host's model) driving OpenCode.

**Phase 2 progress (2026-11-28; uncommitted):** built 2a–2e as planned:
- `GlassTerminalHost/AgentTabsCommand.swift` (protocol, parsing, the client); `TerminalHost/main.swift` (the helper
  answers to `glass`); `TerminalProcessTable.parent/lineage`.
- `MacAgentTabs.swift` (the role, saved with the tab; the coordinator: caller by lineage or OpenCode's pane, the
  rules, the six verbs; the socket server, `nonisolated`: in this main-actor module its queue handlers otherwise
  trapped); `MacWorkspaceController` (`addWorkerTab`, `setAgentRole`, `canCoordinate`, takeover from
  `SwiftTermHostModel.onUserInput`, which only typed input fires); `MacWorkspaceView` (Allow Coordination and Hand
  Back in the tab menu, the Get Info switch, worker rows indented with "driven by …"); Settings ▸ Agents switch
  (`agentTabs`, this Mac's, off); new tabs get `glass` on PATH and `GLASS_AGENT_SOCKET` while it is on.
- Tests: `MacAgentTabsTests` + `AgentTabsCommandTests` (19, tmux a stand-in, the socket real in /tmp); 281 tests in
  22 suites pass; bite check: one level, no typing into a dialog, own workers only, takeover, caller by lineage —
  each fails its test when removed.

**Phase 2 VM runs (2026-11-28, glasspowertools-mac26-run, tmux 3.8, OpenCode 2.4.2, Pi 1.7.0, the host's
qwen3.6 35B through Ollama).** Each run found something; each fix has a test shown to fail without it:
1. `glass` wasn't on the tab's PATH: tmux gives a new session's first pane the PATH of the client that made it, not
   one set in the session's environment. The folder now goes on the claiming client's PATH; the socket stays in the
   session's environment.
2. A worker tab started its terminal only when someone looked at it, so its agent's reports went unread ("unknown").
   The window now starts a worker's panes as soon as the tab is added.
3. **A message ran as shell commands.** A worker whose program had failed to start was at its zsh prompt, which
   takes a bracketed paste like an agent's; the Enter ran "From an agent in tab ‘probe’:" and the message as
   commands. `send` now refuses a worker whose foreground program (`#{pane_current_command}`) is a shell, waiting up
   to 20 s after `open` typed a command (the agent starting). Checked in the VM: refused, nothing typed.
4. `wait` timed out though OpenCode had answered: its turn (260 ms on a warm model) began and ended before `wait`
   connected, and a tab in sight never shows OpenCode's finish as done. Turns begun and ended are now counted in
   `TerminalProgramStatus` whoever looks, `send` marks the count at its Enter, and the next `wait` counts from that
   mark; a turn's end reads as done. Checked in the VM: the 260 ms turn, waited on in sight, returned in 0.52 s.
5. Choosing a worker tab took it over: OpenCode asks for focus reports (DECSET 1004), and SwiftTerm sends them
   through the same path as keys. Takeover now fires only for bytes that aren't focus or mouse reports
   (`TerminalTypedInput`). Checked in the VM: choosing the tab leaves it the agent's; a key takes it over; Hand Back
   returns it.
6. `open` now types the agent's command only once the tab's terminal has joined its session (`#{session_attached}`):
   tmux gives a client no output from before it attached, so an agent's first report could be lost. A reasoned
   guard, shown by its unit test; no loss was caught in the VM (the one "unknown" seen was Node's cold start).
7. `open` starts the worker where `glass` runs (the agent's own folder); `--cwd` relative to it. Before, the tab's
   last prompt's folder was used, which an agent's `cd` leaves behind. `list` says "exited" when the agent has ended.
End to end: a zsh coordinator drove OpenCode (open, send, wait, read, close, takeover, Hand Back); then Pi, told
only to use `glass`, opened an OpenCode tab, sent "Reply with the single word PONG.", waited ("done", 19 s),
read it, closed it, and answered "It replied PONG." Bars seen: green under OpenCode's mark when it finished out of
sight, grey when taken over.
**Limit seen:** OpenCode 2 runs its sessions in a background service (`opencode serve --service`) that outlives the
tab, so `glass close` ends the tab but not work the service already started; once it held the host's model for
minutes. Not ours to kill (other OpenCode tabs share it). Not yet run through `glass`: Codex, Claude Code and
Antigravity as workers (their dialogs and paste were checked in phase 0).
Before the build: iOS and visionOS simulator compiles pass; all of GlassTerminalTests (1,444 tests in 173 suites)
pass. **0.4.655** (phases 1–2 and the bars; not released, not committed) installed on his Mac and iPhone; running,
no crash reports; the headset unreachable again (owed 0.4.653–0.4.655). Agent tabs stay off until he turns them on.

## His first live run, and what came of it (2026-11-28, evening)
- **A tab older than the setting.** He turned agent tabs on with an agent already running in a tab; it found no
  `glass` ("Applies to tabs opened after it is turned on"). The caller is known by its processes and the socket
  falls back to the app's folder, so only the command's folder was missing from that tab's PATH, which a running
  program can't have changed. I offered A (tell such a tab's agent the full path) and B (`glass` in /usr/local/bin,
  as VS Code puts `code` there). **His word: "Both, A first."**
- **A, built:** `MacAgentTabs.beganWithoutCommand` asks tmux for the tab's session environment (`show-environment
  -t =S`): no `GLASS_AGENT_SOCKET` means the session began before agent tabs were on (tmux 3.2+ only; where it can't
  tell, nothing is said). Allowing coordination from the tab's menu then opens Get Info beside it, whose note gives
  the full path with a Copy button (copied quoted for a shell); not shown once glass is in /usr/local/bin.
- **B, built:** `MacGlassCommandInstall` (state: absent, installed, another copy's, something else named glass;
  install, remove) and Settings ▸ Connections ▸ Agents rows ("glass in /usr/local/bin", Install…/Remove…, the note,
  the full path and Copy), shown while agent tabs are on or glass is installed. A folder the person can't write
  goes through `osascript`'s `do shell script … with administrator privileges`, off the main thread, the command and
  prompt passed as arguments; a cancel is no failure; something else named glass is never touched. **Wart:** the
  system dialog's heading says "osascript" (our prompt text below it says Glass Power Tools); in-process
  NSAppleScript would name the app but block the main thread while the dialog is up.
- **His live run's report:** open, list, send and read worked on a Claude Code and a Codex worker; `wait --until
  done` on the Claude Code tab never returned. Cause found: `wait` used up a tab's "since the last message" mark when
  it started, so a wait that timed out, or one on several tabs answered by another, left the next wait counting from
  after the turn had ended. Now kept until a wait on that tab is answered. (The app's info-level log lines weren't
  kept, so his exact sequence isn't known; Claude Code 2.1.332's screen was checked instead: "esc to interrupt" is in
  its footer now, still within the rows read.)
- **Tests:** `MacGlassCommandInstallTests` (4), `beganWithoutCommand`, and the wait test with Claude Code 2.1.332's
  screens; each shown to fail with its code broken (three mutations); 1,455 terminal tests pass.
- **VM (macOS 26.6, tmux 3.7c):** a tab opened with agent tabs off, then the setting turned on in Settings: its
  session has no socket variable; Allow Coordination from its menu opened Get Info with the note; Copy gave the
  quoted path; `glass` by name: "command not found"; by full path: answered. A tab opened after: no note, `glass` by
  name works. Install… → the system password dialog → a root-owned link in /usr/local/bin to the app's helper;
  the old tab's same shell then found `glass` by name, and its Get Info dropped the note. Remove… and a cancelled
  dialog behaved. With a compiled stand-in agent (3 s turns over OSC 7501): a wait timed out mid-turn, the next
  answered "done" at once.
- **His question, "How will agent controlled tabs reopen after a reboot of the app?!":** checked in the VM. App quit
  and reopen: the worker came back under its driver (role, handle, tree saved with the window), its agent still
  running in tmux; the driver listed, sent to, waited on and read it. Its state read "unknown" until the agent next
  reported (the last report isn't kept). Mac restart (tmux ended): every local tab ends with its agent, drivers and
  workers alike, and the app says "3 tabs weren't reopened"; nothing restarts the agents.
- **0.4.657** (A, B, the wait fix) installed on his Mac, iPhone and, at last, the headset. Its install quit the app
  during his driver's `glass wait`, which ended "Glass Power Tools gave no answer" (his agent's log).
- **His next ask: "Claude decided to open background agents … the agent icon isn't pulsing while those agents run.
  It'd be cool to see how many background agents are running per tab. Maybe a badge?"** Claude Code 2.1.332, read
  from his own worker tab (capture-pane, read-only): at its prompt it shows "✻ Waiting for 4 background agents to
  finish" and no "esc to interrupt", so the tab read idle; below its footer a list, "⏺ main" then a row per agent,
  "◯ Code Reviewer  Reading …  4m 43s · ↓ 234.5k tokens" while one works, "… idle" once done (a probe agent of mine).
  Built: `TerminalScreenRules.Helpers` (the list left out of the rows read for the state; working rows counted, or
  the waiting line's number), `TerminalProgramStatus.helpersWorking` (an agent at rest with helpers at work is
  working: the mark pulses and `wait --until done` waits for them), a count badge at the mark's top corner in the
  agent's colour (every surface that draws `TerminalTabMark`), the count in the row's spoken value and in `glass
  list` ("working, 2 background agents"); `send` still types while only helpers work.
- **`glass wait` across an app restart:** the CLI tells a dropped connection from an absent app; a wait whose app
  quit mid-way waits up to 60 s for it to come back and asks again (`resumed`: a tab at rest counts as there, the
  reply says "idle"). Other verbs aren't retried (a send must never be typed twice); their message says the app quit
  or is restarting and to ask again.
- Tests: background agents in the screen rules and the records, `glass` with them, a dropped connection, a resumed
  wait; each shown to fail with its code broken (five mutations, one re-run alone since another masked it); 1,460
  terminal tests pass. VM: a stand-in Claude Code drawing 2.1.332's list: badges 3 and 1, the mark pulsing; the
  agent's finish took the badge away and showed the green bar; dark and light (pictures sent).
- **0.4.658** installed (Mac, iPhone, headset). **His "do Codex's background agents too":** Codex 0.172 says nothing
  of its sub-agents to the terminal (OSC 7501 is its own state; OSC 21337 goes to iTerm2 only; its live list is a
  sidebar opened only when an agent is chosen; "Waiting for 3 agents" is a transcript line). Read from its source at
  `rust-v0.172.0` and this Mac's files: the default title "<spinner> <thread name> | <project>"; `session_index.jsonl`
  names threads; a sub-agent's session file starts with `session_meta.source.subagent.thread_spawn.parent_thread_id`
  (Codex's "guardian" reviewers are `other`); tasks are `task_started` then `task_complete`/`turn_aborted`. Codex
  runs threads in a background service holding every file (one process held all thread locks), so the title is the
  tab's tie. Built: `CodexSubagents` (name → thread → its sub-agents and theirs at work, files from the last 2 h; no
  task in a file's tail counts only if written in the last 10 min), `MacCodexSubagents` (every 4 s, off the main
  thread, only for local Codex tabs; a terminal Codex left goes back to 0), `TerminalProgramStatus.setHelpersWorking`;
  Codex "done" with sub-agents at work reads as working. Tests (5) with Codex-shaped files, each part shown to fail
  broken (four mutations); run once read-only over his real files: both Codex tabs' titles resolved to their
  threads (0 at work, correct), and the three sub-agents of an earlier thread were read from their real first lines.
  VM: a stand-in Codex (its title, its done, its files): badge 2, then 1, then none with the green bar. 1,465
  terminal tests pass. A Codex over SSH isn't counted (its files are on its host).
- **His Vision Pro notes (2026-11-28):** (1) "The vision pro version's main tab didn't spawn its kids automatically":
  the driver/worker link lives only in the Mac window's saved state; other devices open each tmux session alone.
  Proposed (awaiting his word): `@glass-driver` on a worker's session, read by every device's listing; opening a
  driver elsewhere opens its workers after it, new ones as they come, drawn as the Mac's tree, Active too. (2) "the
  connections in the otherwise empty dock isn't centered": the dock lays its orbs from the top-leading corner and
  visionOS keeps the window at least its narrowest, so Connections alone sat up and left. Fix: the line framed to at
  least the dock's visible size, centred (outside the line's coordinate space, so carrying is unchanged). Demo surface
  `dock-alone` (the dock on and Connections left in it; launch twice with one run): in the visionOS 27.2 simulator
  the lone orb's centre is within 3 px of the window's across; it sits a little high, the room below being its
  label's. **0.4.659** installed on Mac, iPhone and headset (no crash reports); its visionOS build was compiled after
  the dock change. Not committed.

## Workers on every device (2026-11-28, his "yes, build it")
- His design, in his words: workers "shouldn't show up in the active list by themselves … Just once a lead is opened
  and attached"; "show the workers under the lead, faded and unselectable maybe? Linked like the tab view". Agreed
  details: the worker's bar stays full colour; a tap on a worker opens the lead's group landing on it; VoiceOver hears
  workers with the lead's row; a worker whose lead has ended is a row of its own.
- **The link:** `@glass-driver` (`name:created`) on a worker's tmux session, written by the Mac at `glass open`
  (`MacAgentTabs.recordLink`) and for existing workers 15 s and 60 s after launch (`recordLinks`); read by every
  device's listing (field 17 of `listFormat`, `TerminalTmux.Lead`). tmux's `set-option -t` needs `=name:` (the VM:
  `=name` alone is "no such session").
- **Active:** `GlassTerminalCapability.arranged` (drivers followed by their workers; a worker whose driver is shown
  here is left to that window; one whose driver ended is alone; a later session by the driver's name isn't it);
  `GlassRunningSession.lead`; rows drawn with the shared `GlassAgentTree` (moved from the Mac sidebar), workers dimmed
  and indented, `selectionDisabled`, bar full colour, hidden from VoiceOver (named in the driver's value). A row's open
  opens the group (`.openTmuxSessions(group, select:)`, landing on the one chosen: Mac `initialSelectedTabID`, elsewhere
  `selectSession`); several chosen take their workers (`withWorkers`).
- **Opening elsewhere:** `TerminalWorkerFollower` (every 8 s, only over a connected terminal; not in demo runs): each
  terminal here learns its session's driver (`TerminalSession.tmuxDriver`; a Mac tab's `sessionLead`, display only),
  and a driver's workers not open here are brought to its window once each (a closed one stays closed); on a Mac only
  another machine's (its own are placed by `MacAgentTabs`). Trees: Vision Pro sidebar and Mac sidebar (role first, else
  the session's lead). Not drawn: iPad's tab bar and the iPhone's menus (system-drawn).
- Tests: arrangement (4), the option, Active's tree, the watcher (2), the Mac's link; each part shown to fail broken
  (four mutations). 1,473 terminal and 448 shell tests pass. VM (macOS, stand-in agents, sessions made by hand):
  Active showed the lead with two dimmed workers, the bell bar full colour, the orphan alone (picture sent); a click
  on a worker opened all three in one window on that worker; after a relaunch with the watcher, that window's sidebar
  drew them as a tree from their sessions alone. visionOS 27.2 simulator (`--demo-open agent-tree`): the Vision Pro
  sidebar's tree. Not run: bringing a worker started later on another machine (no second machine with SSH in the test
  set-up; the decision is unit-tested and the adding is Active's existing Open as Tab In path). A VM build that failed
  silently (`build-app` looked done; its log said BUILD FAILED) cost one relaunch: recorded in private memory.

## Claude Code that never pulsed (2026-11-29, his "the no subagent claude is broken (not pulsating while working)")
- **Seen on his Mac (0.4.660):** every Claude Code tab read "Done" (Get Info's state, read through accessibility)
  while its screen said "esc to interrupt", through a whole turn; the screen read never moved. Not workers alone.
- **Cause:** Claude Code 2.1.332's classic renderer (`"tui": "default"` in its settings, the normal screen) draws its
  footer by jumping the cursor over each space (`⏵⏵ CSI 6G auto CSI 11G mode …`). SwiftTerm gives a cell nothing was
  written to as NUL, so the row read `esc\0to\0interrupt` and the rules never matched; tmux's `capture-pane` shows the
  same cells as spaces, which hid it. The full-screen renderer (the alternate screen, its default without that
  setting) writes spaces, which is why the earlier VM runs passed.
- **Found by:** the real Claude Code 2.1.332 in the VM against a stand-in Messages API on the VM's loopback
  (`fakeapi.py` in `<work>/agent-tabs`: no account, no key), recorded through a control-mode client and replayed
  into SwiftTerm and the rules in a scratch test (deleted): the full-screen recording read working; the classic one
  read idle in all 161 chunks. In the VM app, the classic renderer's tab showed no state while Claude worked.
- **Fix:** `SwiftTermBufferText.text(of:in:)` reads a row as it shows (a wide character once, an unwritten cell a
  blank), as `TerminalPromptTracker.cellText` already did; used by the live rows the rules read, the last lines, Find's
  line and the VoiceOver text. `cellText(of:)` keeps one character a cell for the diagram finder, which places its
  mark by column. Tests: the classic footer's bytes as recorded (working, then at rest), and unwritten cells in the
  three readers; both fail without the fix (five issues). 1,475 terminal tests pass. Replaying the recording after the
  fix: working from the prompt on. `glass wait` and `send`'s readiness read the same state, so a driver's waits on a
  Claude Code worker were wrong the same way.

## A lead's window takes the lead's name (2026-11-29, his "the window title should take the name of the orchestrating tab or the name assigned")
- **Seen on his iPhone (0.4.661):** Active titled a window holding a lead and its two workers "Terminal on …" with
  "3 terminals in tmux": a window Connect named after its machine kept that name once it held more than one terminal
  (W11 named only a single terminal's window after the terminal).
- **Now:** `GlassTerminalCapability.windowName(of:live:)`: the name given the window; else, for a window named after
  its machine whose terminals are one lead and its workers (`lead(of:)`: exactly one terminal with no driver in the
  window, and every other one reaching it through its driver or its driver's), the lead's name as its tab names it;
  else what it was opened as. `title(of:live:)` (Active, the orb, All Windows, Move Tab To, the window settings'
  placeholder, the layout snapshot) and the Vision Pro sidebar's and iPad tab view's heading use it. The driver match
  moved from `VisionTerminalWorkgroupView.driverID` to `TerminalSession.driver(in:)` (every platform). The Mac is
  unchanged: its windows aren't Active rows, and its title is the focused tab's.
- Tests: `TerminalWindowNameTests.lead` (not yet known, one worker beside another terminal, a worker's worker, a
  session by the lead's name made at another time, two naming each other, the window's given name, a lead with no
  name); fails with the lead ignored (three issues) and without the reach check (one). 1,476 terminal tests pass.

## Shipped as a beta (2026-11-29, his "ship this with the new agent tooling labeled as beta and OPTIONAL")
- Labelled in Settings ("Beta" tag; "Optional, and off until you turn it on"), in `glass help`, the help page
  `terminal-agent-tabs.md`, the site and RELEASE-NOTES; released in 0.4.665 (`tasks/2026-11/2026-11-29_ship-0.4.665.md`).
- **Where glass shows up, his decision:** left as built. A per-tab PATH folder (glass only where both switches are
  on) was drawn for him; his answer: "I'm not good with the folder level litter... let's leave it the way it is. I
  had assumed that it was an MCP/skill that was going to be taking up space in the tools list no matter what." It
  isn't: `glass` is a plain command on the PATH of tabs opened while the switch is on, in no agent's tools list, and
  the socket refuses every tab not allowed. /usr/local/bin stays as built.
- The branch merged into main for the release.

## Codex refused in an allowed tab (2026-11-30, his "What happened here?", 0.4.665)
**Observed** on his Mac, read only (process table, process environments, `tmux list-panes`): a Codex 0.172 in a tab
with Allow Coordination on ran `glass list` and got "This tab isn't allowed to coordinate."
- On his Mac, Codex's TUI is a client of a shared background service (`codex app-server --managed-daemon`, under
  launchd, from Codex's own package folder; his Codex desktop settings have remote control on). Its commands run as
  children of that service, with the service's environment: the `TMUX_PANE` of the tab it was started from days
  earlier, no `GLASS_AGENT_SOCKET`, Codex's `CODEX_THREAD_ID` and `CODEX_SESSION_ID`. The TUI in the tab has no
  children. Phase 0's "no daemon, so lineage works" held in the VM, where no such service ran.
- So `caller(pid:pane:)` found no pane in the lineage, took the `TMUX_PANE` fallback (built for OpenCode, whose server
  hands each command its own tab's pane) and named the service's birth tab, which isn't allowed: refused.
- **The gate's hole:** were that birth tab allowed, every Codex on the Mac would be taken for it, and could open, list
  and drive its workers. `MacCodexSubagents` already ties a Codex tab to its thread by its title (2026-11-28) for the
  same reason.
- Proposed fix (not approved): the helper sends `CODEX_THREAD_ID`; with it, the caller is the one tab whose Codex
  title names that thread (a sub-agent's thread walked to its root), refused when none or several do, and
  `TMUX_PANE` is never taken for it; `TMUX_PANE` taken only with `OPENCODE_SESSION_ID`, the case it was built for.

**Approved** (his "yes, build it and test it. do not ship it to users, give me a local notarized build to test").
**Implemented** (committed and pushed 2026-12-01, not released):
- Helper (`AgentTabsCommand.swift`): the request carries `codexThread` (`CODEX_THREAD_ID`) and `openCodeSession`
  (`OPENCODE_SESSION_ID`); optional, so an older helper's request still decodes.
- `MacAgentTabs.caller`: the lineage walk stops at an agent's shared server (`isSharedServer(arguments:)`: Codex's
  `app-server`, its daemon keeper included; OpenCode's `serve`), since a server begun inside a tab would otherwise
  make every tab's commands that tab's. Then Codex's thread (`codexCaller`): its root thread
  (`CodexSubagents.rootThread`, sub-agents' spawns from their session files) against each Codex pane's title as tmux
  has it now (`list-panes` reads `pane_current_command` and `pane_title`: the app's copy is read when the terminal
  rests, which a working Codex's spinner prevents), by Codex's index; exactly one tab or none. Then the pane, only
  for OpenCode.
- A thread Codex hasn't named yet: the reply waits up to 30 s for the name (`codexNameWait`), then refuses with
  `codexUnnamed`; named but no single tab: `codexUnknown`. Both say /rename or `codex --no-daemon`.
- `CodexSubagents.threadID(named:)`: Codex 0.172's title keeps 45 characters of a longer name and adds "..."
  (`truncate_terminal_title_part`), not "…": matched as a beginning. The sub-agent count had the same gap.
- Help: *Codex's background service* in `terminal-agent-tabs.md`.

**Validation:**
- Unit: four new tests (the service's thread against the service's birth pane; a service begun in a tab; servers by
  their arguments; a name arriving while the command waits) and the OpenCode one tightened; each part shown to fail
  without it (8 removals: server stop, thread lookup, root walk, pane from anyone, "...", program check, the wait,
  the unnamed message). 1,488 terminal and 448 shell tests pass.
- VM (throwaway copy, tmux 3.8, Codex 0.172.0 on the host's local model, no sign-in): `codex app-server daemon
  start` from tab 1 (service under launchd, `TMUX_PANE=%0`); Codex in tab 2 (allowed) and tab 3 (not) both used it.
  The first build refused tab 2 ("can't tell which tab") on the "..." title; after the fix: tab 2 `glass list`
  answered for tab 2, its commands printing `TMUX_PANE=%0`; `glass open` put the new tab under tab 2, "driven by"
  it; tab 3 was refused as tab 3 ("isn't allowed"); a new thread's first-turn `glass list` took 10 s (other
  commands 6–60 ms) and answered for tab 2 once Codex named the thread. Codex named threads 10–30 s into the first
  turn on that model (a command 3 s in came first, before the wait was added).
- Not run: OpenCode through the stop at its server (unit test only); Codex on OpenAI's models.

**Local notarized build, not released** (2026-11-30, his "do not ship it to users"): 0.4.666 (666), from `1f58a457`
plus this uncommitted change, in the release worktree (`<work>/release-622-tree`, 0.4.665's outputs moved to
`build/release-665`). `release-mac.sh` archived, exported and passed its checks, then stopped at notarization: the
Keychain's notary item couldn't be read at that moment (read fine minutes later; the Mac had likely locked). The
script's own notarize, staple and disk-image steps were then run on the exported app (`<work>/release-666-local`):
app and disk image accepted, stapled, Gatekeeper "Notarized Developer ID"; no Sparkle zip, no feed entry, no tag,
nothing pushed. A public release of this must be numbered above 0.4.666, or a Mac with this build is never offered it.
Installed on his Mac at his word ("yes install it").

**Then 0.4.667 (667), local, not released** (his "do the callouts too, then build it"): the same worktree reset to
`1f58a457` and given this change plus the editor's carousels and callouts (`2026-11-30_editor-carousel.md`), the diff
checked identical to the working tree's. `release-mac.sh` ran through this time: app and disk image accepted and
stapled, Gatekeeper "Notarized Developer ID". Its feed entry in the worktree's `appcast.xml` reverted; no tag, no
release, nothing pushed. 0.4.666's outputs kept as `build/release-666`. Installed (09:22), running, no crash reports,
the tabs reattached. A public release of these must be numbered above 0.4.667.

**One thread in two tabs** (2026-11-30, 12:50, his "What's happening here?" on a Codex transcript): on 0.4.667 his
Codex was refused with `codexUnknown`, whose advice is `/rename`. Read-only: two tmux sessions, both Codex, both
titled with the same thread name, and Codex's index had that name for one thread only, so it was one thread open in
two tabs; a rename shows in both, and the advice couldn't help (the Codex agent followed it). Refusing stays right:
either tab could be the one asking, and a worker under the wrong tab is worse than none.
- His correction (13:05, "Shouldn't we fail with 'Two tabs are viewing this session' … and let the user decide?"):
  "quit Codex in the others" is wrong when the tabs are one tmux session. His were two sessions, two Codex
  processes (read-only: each pane's own `codex`; glass-44 since closed, its session running on), but a tab can
  name a session another tab shows (`MacLocalTmux.claimShown` refuses it a second client and its pane says so),
  and `caller` took the first such tab without a word, for every agent. Closing a tmux tab leaves the session
  running (help, `terminal-tmux.md`), so "close one" is safe advice; which to keep is his to say.
- Changed: `caller` returns `Asker` (`.tab` or `.refused(why)`). `tab(showing:among:)`: two or more tabs showing
  the asking session (by its processes, or OpenCode's pane) → `sessionInTabs(n)`, "close the ones you don't need
  (the session keeps running)". Codex: `codexTabs` (was `codexCaller`) returns every matching tab with the name;
  `codexRefusal(thread:tabs:)`: not named → `codexUnnamed`; none → `codexUnknown`; one session in them all →
  `sessionInTabs`; another thread of that name now (`CodexSubagents.threadCount(named:inIndex:)`, each thread by
  its newest index line) → `codexNameShared` (`/rename`); else `codexOpenTwice` ("each running its own Codex":
  close the tabs you don't need, or quit Codex in them). `panes()` reads tmux once. Help: the Codex line, and
  "Guess which tab is asking" under what an agent can't do.
- Checks: 40 tests in the agent-tabs and Codex suites pass. Each part shown to fail without it: the refusal's
  reasons (3 expectations), first of two tabs taken (2), one Codex session counted as two (1), the shared-name
  check (1), counting lines instead of threads (2).
- **0.4.668 (668), local, not released** (his "yes, do not ship to to users yet"): the release worktree reset to
  `1f58a457` and given the working tree's whole diff (0.4.667's change plus this; checked identical), 0.4.667's
  outputs kept as `build/release-667`. `release-mac.sh` ran through: app and disk image accepted and stapled,
  Gatekeeper "Notarized Developer ID"; both new refusals' words found in the app's binary. Its feed entry in the
  worktree's `appcast.xml` reverted; no tag, no release, nothing pushed. Disk image in `<work>/release-668-local/out`.
  Installed 13:33 with the detached installer: 0.4.668 (668) running, no crash reports, 45 tmux clients back. A
  public release of these must be numbered above 0.4.668.

## Answering isn't taking over (2026-11-30, his "what's this? We have too much friction for this to work")
**Observed (his Mac, 0.4.668, read-only):** a Codex lead opened two workers at 12:51 (Claude Code, Antigravity) in new
folders; each showed its first-run folder-trust prompt; `glass list` said the Claude Code one "needs you" (screen rules)
and the Antigravity one "unknown" (`glass wait`: idle). He answered both; answering is typing, so both were taken over,
the lead's sends were refused ("Someone took over … Sends wait until it's handed back"), and he had to Hand Back each by
hand before a brief could go. The menu read "Hand Back to Examine project and report findings | frametop" (the lead's
whole title). His asks: "Do these agents have some sort of tell…?", then "yes, test both in the VM and build it".

**The tells (VM, 2026-11-30, a private tmux server, a control-mode client answering `7501;?` from %output; script
`<work>/agent-tabs/probe7501.py`, helpers `answer-vm.zsh`):**
- Claude Code 2.1.332 sends `7501;?` and DA1 in the same instant; tmux answers DA1 itself; answered in the same
  millisecond it still reported nothing (its code: no reply before DA1's is "no"; no setting turns it on; a later
  `attach:` path is for its own background sessions). After its trust prompt it asked DA1 again, not 7501. A late
  answer left no stray text on its screen. So Claude Code stays on screen rules (they read its trust prompt: "Enter to
  confirm · Esc to cancel").
- Antigravity 1.5.20 sends `7501;?` with no DA1 and waits: answered 0, 50, 250, 1000 or 3000 ms later it reported
  within ~20 ms (`state=blocked:kind=auth:app=antigravity:msg=<Sign in required>` at its sign-in screen). Its release
  notes: `AGY_CLI_OSC7501=on` "for a terminal that supports it but doesn't answer the check"; with it set it reported
  without asking.
- Its trust prompt's texts from its binary: "Accessing workspace:", "Do you trust the contents of this project?".
  Not seen on screen: that needs a signed-in Antigravity (his Google sign-in in the VM). Whether it reports `blocked`
  at that prompt is not verified.

**Changed (his "build it"):**
- `MacWorkspaceController.personTyped`: keys while the tab's state is needs-you don't take it over; the screen is read
  first (`SwiftTermHostModel.readScreenNow`, from `onUserInput`), so a prompt drawn a moment ago counts.
- `MacLocalTerminalConfiguration.agentEnvironment`: `AGY_CLI_OSC7501=on` beside `PI_PROGRAM_STATUS=1`, in a new tab's
  session environment, a value already set kept.
- Late answer: `TerminalScreenRules.takesLateAnswer` (Antigravity's: true); `SwiftTermHostModel` remembers a `7501;?`
  heard under tmux control mode (`heardProgramReport`) and answers it once the pane's rules say the agent takes a late
  answer, after the output being read; a question is dropped when another agent's rules arrive or the command ends.
  `TerminalEngine.answerProgram`: the local engine sends it to tmux as `tmuxControl.input` does typing, but never
  through `sendUserInput` (so never `onUserInput`); the others do nothing (they answered in time). Covers tabs made
  before the switch existed.
- Antigravity's screen rules also read "Do you trust the contents of this project?" (for when it doesn't report).
- `MacWorkspaceView.driverTitle` (Hand Back to …, "driven by …"): the lead tab's own name, else its agent ("Codex"),
  else its title.
- Help: `terminal-agent-tabs.md` (answering isn't taking over; the Hand Back name), `terminal-sessions.md`
  (Antigravity reports itself; its switch; the late answer).

**Checks:** 129 tests in the 8 affected suites pass. Each part shown to fail without it (`answer-bite.zsh`): answering
taking over (3 expectations), no Antigravity switch (6), no late answer for Antigravity (5), answering without tmux (1),
a question kept for the next agent (2), answering any agent (3), the trust text unread (1). VM, the Debug build of this
tree (throwaway copy, stopped and reset after): a `glass open` Claude Code worker in a new folder showed its trust prompt,
`glass list` "needs you"; Down and Return typed through the app's window trusted the folder; `glass list` "idle", not
taken over; `glass send` "Sent to …"; an "x" typed at its prompt then took it over. Its menu: "Hand Back to Terminal 1"
(lead a shell), "Hand Back to Claude Code" (Claude Code in the lead). Two Antigravity workers: one in a new tab
(switch in its session and process), one started with the switch removed from its process (`env -u`): both "needs
you: sign in required", the second by the late answer alone; Down typed at its sign-in prompt moved its selection and
left it needs-you, not taken over. Suites: 1,492 terminal, 448 shell, 269 editor tests pass; this Mac's tmux session
list the same before and after.

**0.4.669 (669), local, not released:** the release worktree reset to `1f58a457` and given the working tree's whole diff
(checked identical), 0.4.668's outputs kept as `build/release-668`. `release-mac.sh` ran through: app and disk image
accepted and stapled, Gatekeeper "Notarized Developer ID", the new strings in the binary. Its feed entry reverted; no
tag, release or push. Disk image in `<work>/release-669-local/out`. Installed 15:34 with the detached installer:
running, no crash reports, 45 tmux clients back. A public release of these must be numbered above 0.4.669.
Tabs made before 0.4.669 don't have `AGY_CLI_OSC7501=on` (tmux sets a session's environment when it makes it); an
Antigravity started in one is answered late instead.
Open: Antigravity's folder-trust prompt under a signed-in Antigravity (whether it reports `blocked` there, and its
screen text) is unverified; it needs his Google sign-in in the VM.

## An allowed old tab, its agent restarted, still no glass (2026-11-30, his "This isn't finished", 0.4.669)
He opened a tab made before agent tabs were on, turned on Coordination, quit Antigravity and started it again; the
agent found no `glass` and asked whether a Glass CLI, MCP server or skill was missing. **Observed**, read only (process
table and environment, `tmux list-panes`, Antigravity's own log):
- The pane's shell began six days earlier; the new `agy` is its child, so it has that shell's PATH: no command folder,
  no `GLASS_AGENT_SOCKET`. Allowing a tab can't change a running shell's PATH. /usr/local/bin has no `glass` (the
  Settings install hasn't been done); he told the agent it should be linked there.
- Nothing tells an agent that `glass` exists: no skill, no MCP server, no instructions (as released). His 2026-11-29
  assumption ("an MCP/skill … taking up space in the tools list") is the expectation; the gap is phase 3.
- **Antigravity's sandbox:** its rules (1.5.20's prompt text) allow the workspace, its own folders, system binaries and
  /tmp, "no network access and no access to other files outside the workspace unless added explicitly by the user".
  Its log: a command hit "Operation not permitted" outside the project; the agent then asked for `BypassSandbox`, and
  Antigravity's safety monitor flagged that (severity 7) and its `env | grep` for glass variables as probing
  containment (severity 6). The app's socket is in Application Support, outside that sandbox. Not yet tested directly.
  Phase 0 E5: Codex's and Anthropic's sandboxes refuse the socket too. Antigravity registers MCP servers in
  `mcp_config.json` (`mcpServers`); an MCP server is started by the agent itself, outside its command sandbox.
- Proposed (not approved): phase 3 now: `glass mcp` (the verbs as MCP tools, refused outside allowed tabs) and a
  Settings switch that registers it with each installed agent that takes MCP, with Remove; and the /usr/local/bin
  install offered where an older tab is allowed, not only in Settings.

## Phase 3: glass's tools, and the tab's notice (2026-11-30)
**Approved**, his words: "Yes, the mcp route is the right one, and it can use the glass binary in the default location
without the alias. I'd also like a notice or alert of some kind for situations like this... meaning we used to brag
about uptime and now it's a liability". **The notice's look, his pick** (three mockups): a banner across the top of the
tab, gone once the agent restarts; Dismiss hides it for that run of the agent.

**Found before building** (read only, his Mac and upstream source):
- Where each agent starts its MCP servers: Claude Code and Antigravity as children of the agent in the tab (so the
  app's lineage walk names the tab); Codex in its background service (`codex app-server --managed-daemon`), one set
  per thread, with no thread or pane in their environment; OpenCode's service starts them for every tab alike.
- Codex 0.172 puts `threadId` and `sessionId` in every `tools/call`'s `_meta` (`codex-rs/core/src/mcp_tool_call.rs`,
  `with_mcp_tool_call_ids_meta`, at tag `rust-v0.172.0`), which the app's thread lookup takes as it does
  `CODEX_THREAD_ID`.
- Tool-call limits: Codex 0.172 `DEFAULT_TOOL_TIMEOUT` 300 s; Claude Code has `MCP_TOOL_TIMEOUT` and a per-server
  limit (default not found); Antigravity's and Pi's not found.
- Each agent has its own `mcp add`/`mcp remove` (Claude Code 2.1.333, Codex 0.172, agy 1.5.20, Pi). Their lists:
  `~/.claude.json` `mcpServers` (user scope), `~/.codex/config.toml` `[mcp_servers.*]`, `~/.gemini/config/mcp_config.json`
  `mcpServers`, `~/.pi/agent/mcp.json` `mcpServers`.

**Implemented** (committed and pushed 2026-12-01, not released):
- `AgentTabsMCP` (GlassTerminalHost): `glass mcp`, MCP's stdio transport (JSON-RPC 2.0, a message a line), versions
  2025-11-25 back to 2024-11-05, tools only: `open_tab`, `list_tabs`, `send_to_tab`, `read_tab`, `wait_for_tabs`,
  `close_tab`, each the command's request on a connection of its own (the app knows the tab by this process's
  parents); `_meta.threadId` over `CODEX_THREAD_ID`; `--longest-wait N` holds each wait under the agent's limit and
  answers "Still waiting after N seconds … call wait_for_tabs again" (not an error); cancelled calls get no answer;
  instructions say the tools work only in an allowed tab and never answer a worker's prompts. `AgentTabs.ask` (the
  command's resume-after-restart for waits) shared by both; `Reply.stillWaiting` set by the app's wait timeout.
- `MacGlassAgentTools`: Claude Code (`--scope user`), Codex, Antigravity, Pi; `mcp add glass -- <glass's full path>
  mcp --longest-wait N` (240 for Claude Code and Codex, 55 for the others), a glass that isn't this app's removed
  first; success read from the agent's list, never the exit status; when added kept (`glassToolsAdded`); the agent
  found on the login shell's PATH and common folders, and run with its folder first on PATH (`node` for scripts).
  OpenCode left out (its service names no tab). `GlassSpawn.run` gives an agent's words and a time limit.
- Settings ▸ Connections ▸ Agents: a row per agent (Added / Not added / Not found / Another glass server) with Add or
  Remove; the beta note no longer says nothing is added.
- The notice (`MacGlassToolsNotice`, `MacGlassToolsBanner`): in an allowed, non-worker tab's pane running an agent:
  "can't open or drive tabs yet" with **Add glass's Tools**; "started before it had glass's tools. Quit it and start it
  again"; for an agent without tools in a tab whose session has no glass on its PATH, open a new tab. A pane's program
  start is read with its tmux context (`MacWorkspacePaneContext.programStarted`); a session's lack of the command asked
  of tmux once a session (`MacAgentTabs.lacksCommand`, by name and creation time). Allowing a tab no longer opens Get
  Info (superseded by the banner); it reads the agents' lists again.
- `open_tab`'s relative folder is taken from the asking tab's (`MacAgentTabs.folder`).
- Help: `terminal-agent-tabs.md` (glass's tools, When a tab can't use glass, sandboxes, Codex's service, turning off).

**Checks:** `AgentTabsMCPTests` (12) and `MacGlassAgentToolsTests` (14); each of 11 rules shown to fail a test when
broken (`<work>/agent-tabs/mcp-bite.py`: Codex's thread from `_meta`, the wait step, cancel, still-waiting words, no
resend, Codex's table end, another path, an add trusted unread, restart order, tmux asked needlessly, the relative
folder); the first run found the TOML table-end rule untested, and a case was added. Suites: 1,518 terminal, 448 shell,
269 editor tests pass; this Mac's tmux session list the same before and after. Built `glass mcp` answers initialize
(2025-06-18) and lists the six tools on stdin, and exits when its input ends.
**VM** (the Debug build of this tree, throwaway copy, stopped and reset after; Claude Code 2.1.332, Codex 0.172.0,
agy 1.5.20, Pi 1.7.0, none signed in):
- Settings found all four (Pi only in `~/.pi/agent/bin`); **Add** for Claude Code, Codex and Pi ran each one's `mcp
  add`: `~/.claude.json` user `mcpServers.glass`, `[mcp_servers.glass]` in Codex's TOML, Pi's `mcp.json`, each by
  glass's full path with its `--longest-wait`. Each agent's own check: `claude mcp list` "✔ Connected"; `pi mcp list`
  "connected, 6 tools" with their names; `codex mcp get glass` reads it.
- The real Claude Code (`claude -p`, its model a scripted stand-in, `<work>/agent-tabs/fakeapi-tools.py`): Claude Code
  2.1.332 defers MCP tools behind ToolSearch (their names in the request, the stand-in loads them with `select:`).
  In a tab not allowed: `open_tab` → "This tab isn't allowed to coordinate." (the app named the tab from the server's
  parents). Allowed: `open_tab` → `we57g` (a tab opened, `sleep 300` typed), `list_tabs` its row, `read_tab` its
  screen, `wait_for_tabs` 3 s → "Timed out waiting (we57g: idle)." not an error, `close_tab` → "Closed we57g.",
  `list_tabs` → none.
- The notice, Antigravity at its sign-in screen in an allowed tab: "Antigravity CLI can't open or drive tabs yet…" with
  **Add glass's Tools**; pressed: agy's `mcp_config.json` had glass and the strip read "started before it had glass's
  tools. Quit it and start it again in this tab."; quit and started again: strip gone, and the new agy's child was
  `glass mcp --longest-wait 55`. **Remove** in Settings: glass gone from its list, the strip back to Add; **Dismiss** hid
  it. Not allowed, no strip.
- Not run: a tool call from Codex (needs sign-in; its service passes the thread in `_meta`, unit-tested), Antigravity
  (sign-in) or Pi (a model). Codex's service picking up a newly added server for a new thread is unverified.

## Phase 3 with real models (2026-12-01, 0.4.672)
His words: "run the agent tool checks in the VM then I'd like a new build for all platforms (local)". The throwaway VM
(the Debug build of `d073e035`, then with the fix below; tmux 3.8), no sign-in for Codex 0.172.0 or Pi 1.7.0: both on
the host's Ollama model (`qwen3.6:35b-a3b-coding-nvfp4`, loaded for the run). Each agent given glass's tools by
Settings ▸ Connections ▸ Agents **Add**, then the same brief in a tab allowed by its right-click menu: open a tab
running `sleep 300`, list, read it, wait 3 s, close it, list again. Scripts: `<work>/agent-tabs/tools-vm.zsh`,
`rollout_calls.py` (Codex's own session file), `mcp_call.py` + `mcp_calls.sh` (a payload sent as an agent sends it).
- **Codex, its service begun by its own TUI:** all six calls answered (`w6n2h`; "Timed out waiting (w6n2h: idle).";
  "Closed w6n2h."; "No tabs opened from this one."), exact in its session file. Codex 0.172's TUI starts the shared
  service itself (`codex app-server --managed-daemon`, a child of the first `codex`); it outlives that TUI under launchd.
- **Codex through the service under launchd**, as on his Mac: glass **Removed and Added** in Settings while it ran, then
  a new thread in the allowed tab: a new `glass mcp` under the service (no tab among its parents), all six answered, the
  tab found from the thread's title ("Test glass tab operations"). The same service from the tab not allowed: "This tab
  isn't allowed to coordinate. Turn on Allow Coordination in its right-click menu or Get Info." So a server added while
  the service runs reaches a new thread, and `_meta.threadId` names the asking tab.
- **Pi:** all six answered, `glass mcp` a child of `pi` in the tab. **Found:** its model wrote `open_tab({ command:
  "sleep 300" })`; Pi's tool layer passed one word, glass quoted it, and the new tab said `zsh: command not found:
  sleep 300` while open_tab reported success.
- **Fix** (`AgentTabsMCP.commandLine`, `AgentTabs.Request.line`, `MacAgentTabs.typedCommand`): a command given as one
  string, or as one word with a space in it that names no program file (an absolute or ~ path that is executable stays
  one word), is typed as the command line it is; a command of two lines is refused before a tab opens ("open_tab:
  command is one line; for several, open the tab and send_to_tab them"); the schema's description says so. The `glass`
  command's words are unchanged (a shell has split them). Two tests; each of six rules shown to fail a test when broken
  (`<work>/agent-tabs/cmdline-bite.py`); 1,520 terminal and 448 shell tests pass. In the VM with the fixed build, Pi's
  first payload `{"command":["sleep 300"]}` ran `sleep 300` in the new tab, `"echo one && sleep 200"` ran as written,
  and two lines were refused. Pi's second run sent words and passed again.
- **Read, not changed:** `list_tabs` says `busy` or `unknown` for a tab with no agent (printing or not), while its own
  description lists working, needs you, idle, done, exited and taken over, and `wait_for_tabs` says `idle` for the same
  quiet tab. Harmless for the agents seen; a wording to settle.
- **VM traps:** System Events' control-click opens no SwiftUI context menu there; `<work>/rclick` (CGEvent) does. The
  tab's login shell found Homebrew's `node@24`, broken when `brew install node` upgraded simdjson; Pi was run with
  `/opt/homebrew/bin` first.
- **Antigravity:** waits on his Google sign-in (its tools added by Settings, its sign-in screen in the allowed tab).

**0.4.672 (672), local, not released** (his "a new build for all platforms (local)"): the fix uncommitted, on
`d073e035`. Mac: the release worktree reset to `d073e035` with the fix applied, `release-mac.sh` with the released
Xcode: app and disk image notarized and stapled ("Notarized Developer ID"), its feed entry taken out, no tag, release
or push (`<work>/release-672-local/out`); installed on his Mac 06:41 with the detached installer: running, no crash
reports, his tmux 61 clients and 53 sessions before and after. iPhone and Vision Pro: Release builds from the working
tree (`<work>/build-devices.zsh 672`), the new icon in each catalog (the Liquid Glass icon's groups on iPhone, the
three-layer stack on the headset); installed by `devicectl` 06:42 and read back 0.4.672 (672) on both. Not launched on
either device by me.

## Validation plan
Unit tests for the paste sequence, readiness and guard rules, lineage and caps, and limit parsing (each shown to fail
without its fix). VM runs with real agents for each phase; nothing against real servers.
