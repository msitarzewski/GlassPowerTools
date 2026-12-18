# The Coding Agent look rings the agent's plan limits (2026-12-15)

## Task
- **Asked (the owner, 2026-12-15):** poll each agent in use for how much of the week's allowance is left and show it as
  a Simon-like ring; then "what if it's a background image option? The agent logo with a ring of availability around
  it?!", "just that agent, right?" (yes: each tab rings the agent it runs). Mockup shown (a private canvas, not in the
  repository); his word: "hell yes build that." Build authorized; commit, push, release not.
- **Scope:** the Coding Agent look (`TerminalAgentBackdrop`, D84) on this Mac's terminals (local and local tmux): a
  ring around the agent's mark for the share of the week left, a thin inner ring for the 5-hour window where the plan
  reports one; on by default, a switch in the window's Look settings. Get Info's Plan line from the same reads.
- **Owner:** this session. Files: `Sources/GlassTerminal/AgentPlanLimits.swift` (new), `TerminalBackdropView.swift`,
  `TerminalLooks.swift`, `TerminalLooksSettingsView.swift`, `macOS/MacLocalTerminalPaneView.swift`,
  `macOS/MacWorkspaceController.swift`, `Sources/GlassTerminalHost/GlassSpawn.swift`, tests, help, release notes.

## What each agent says, read 2026-12-15 on his Mac
- **Claude Code 2.1.348:** `claude -p /usage --output-format json --no-session-persistence --safe-mode` answers
  locally (`num_turns` 0, cost 0, about 4.5 s) with text: "Current week (all models): 46% used · day 7 of 7 · resets
  Dec 16 at 7pm (America/Chicago)", "Current week (Fable): …"; the program's strings also have "Current session" (the
  5-hour window) and "Current week (Sonnet only)". Without `--safe-mode` it starts every MCP server (8.5 s) and runs
  the person's SessionStart/SessionEnd hooks (seen: his session-report hook fired; with `--safe-mode` it didn't).
  Without `--no-session-persistence` it leaves a transcript; from `/` in safe mode it leaves no project folder.
- **Codex 0.177.4:** `codex app-server`, JSON-RPC `initialize`, `initialized`, `account/rateLimits/read` (experimental
  protocol; schema from `codex app-server generate-json-schema`): `rateLimitsByLimitId.codex.primary
  {usedPercent, windowDurationMins, resetsAt}`, `credits {hasCredits, unlimited, balance}`, `planType`. Under 1 s. It
  exits as soon as its input closes, before answering, so its input stays open until the answer. No hooks fire.
- **Antigravity 1.5.31:** `agy usage --json`: `command.data.groups[]` ("Gemini Models", "Claude and GPT models", each
  with "Models within this group: …") of `buckets[]` (`window` weekly / 5h, `remaining_fraction`, `reset_time`;
  no reset time when full). About 2 s, no turn, no hook. The model a tab uses: agy's `settings.json` `model`
  ("Gemini 4 Neon (High)"), matched to a group's list.
- Copilot counts monthly premium requests; OpenCode and Pi here run on local models: no ring.

## Plan
1. `AgentPlanLimits`: windows (group, its models, minutes, share left, reset), credits; parsers for the three answers;
   the ring for a tab (the whole plan's windows, or the group of the tab's model; none when it can't be told).
2. Reading (Mac): each agent found as Settings ▸ Agents finds it (`MacGlassAgentTools.locate`, its environment);
   `GlassSpawn.converse` for Codex (input kept open, a process group stopped after); timeouts; raw errors to the log.
3. `AgentPlanLimitsStore` (main actor): one read per agent at a time, at most every 10 minutes while a ring shows it,
   and after a turn ends (at most every 2 minutes); a failed read keeps the last answer up to an hour, then none.
4. The look: `TerminalLookStyle.planLimits` (default on), the switch, the ring drawn around the mark; only where the
   pane says it is this Mac's.
5. Get Info's Plan line for Claude Code, Codex and Antigravity from the store (Codex's session files as before when
   none).
6. Tests (parsers from neutral fixtures, reset times, ring choice, store pacing, `converse`, the ring drawn), each
   shown to bite; a live read on his Mac; the whole suite; build 0.4.702, install.

## Built
- `AgentPlanLimits.swift` (all platforms; parsing is plain data): `Window`, `AgentPlanRing`, `ring(model:now:)`
  (the whole plan's windows, or the group holding the tab's model; a passed reset counts as full; none when nothing
  applies), `summary` for Get Info, and the three parsers. Claude Code's reset words ("Dec 16 at 7pm", "7:30pm",
  "Dec 16") are read in the time zone it names; a date over a day past is next year's. An answer with a turn or a cost
  is refused (`tookATurn`): it would spend the plan it reports.
- `GlassSpawn.converse`: input written and kept open until the wanted line, its own process group (stopped with
  SIGTERM after, SIGKILL at the timeout), SIGPIPE off on the input pipe.
- `macOS/AgentPlanLimitsStore.swift`: `AgentPlanLimitsReader` (the three commands; Antigravity's model from its
  settings) and the store's pacing as planned.
- The look: `TerminalWindowSettings.backdropPlanLimits` ("Plan Limits", in `lookStyleKeys`), `TerminalLookStyle
  .planLimits` (on), the switch under Look (Mac, Coding Agent only), the footer's words; `TerminalBackdropView
  .ringsPlanLimits` (set by `MacLocalTerminalPaneView` only), `ringedAgent` (never in a picture of the terminal);
  `TerminalAgentBackdrop.ring`: the week's ring 1.5 × the mark across, the 5-hour ring inside it, a faint track each.
- Get Info: the cached summary at once, refreshed by the asking pass; Codex's session files when nothing is known.
- `CodexPlanLimits.when` now shares `AgentPlanLimits.when`.
- Help (`site/help/terminal-looks.md`, "How much of the agent's plan is left") and RELEASE-NOTES 0.4.702.

## Validation
- Tests: `Tests/GlassTerminalTests/AgentPlanLimitsTests.swift` (parsers, reset times, rings, summary, the setting,
  `ringedAgent`, the ring drawn at 45°/135°/225°/315° and the inner ring) and `macOS/AgentPlanLimitsStoreTests.swift`
  (pacing, per agent, one read at a time, an hour's keeping, Antigravity's model, Claude Code's flags, `converse`:
  answered, ended first, timeout, process group); a live suite behind `GLASS_LIVE_PLAN_LIMITS`. 40 pass.
- Bite: 25 deliberate breaks (`<work>/usage-ring/bite.py`), each failing its test; the SIGPIPE one killed the test
  process with signal 13, so it ran alone. Every source file restored and checked by digest.

- Whole package suite: 4,093 tests pass (4,062 before, 31 new), none failing; live shell/tmux suites refused as
  always on his Mac (TMUX set).
- Live, on his Mac (21:08, `GLASS_LIVE_PLAN_LIMITS=1`): Codex 0.7 s (weekly window used up, credits left),
  Antigravity 1.6 s (both groups, weekly and 5-hour), Claude Code 6.1 s (the whole plan's week and Fable's). His
  Claude hook's report file unchanged by it; no transcript written.

- 0.4.702 (Release, development signed, the uncommitted tree; `<work>/build-702.sh`): built for all three platforms;
  installed on his Mac at 21:11 (detached installer; the app relaunched; version read back from /Applications; no
  crash reports), on the Duo and the headset at 21:11 (read back). Build copies unregistered from Launch Services (the
  build's six app extensions can't be by path; pluginkit uses only /Applications' copies).
- Not done: the ring seen on a screen in the running app (needs a signed-in agent in a Coding Agent tab: his Mac, or a
  VM signed in to an agent), and the Settings switch seen on screen.

## State
DOCS (2026-12-15, 21:15): built and installed as 0.4.702. Committed and pushed 2026-12-17 at his "yes, commit plan
limits, etc.!", with 0.4.703–0.4.705. Release waits for his word.
