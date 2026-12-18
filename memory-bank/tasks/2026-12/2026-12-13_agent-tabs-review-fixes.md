# 2026-12-13 — glass's tools: a lead's review, three fixes

**Owner:** Claude (this session). **Authorization:** his "yes, please" (2026-12-13) to the three changes proposed from a
lead agent's review of the tab tools. Local edits, tests and the VM only; no commit, push, build install or release
without his word.

## The review, and what is glass's

A lead agent (Claude Code) drove two worker tabs (Codex, Claude Code) through glass's tools and reported:

1. **Waiting is polling.** `wait_for_tabs` moved to the background after about 2 minutes and came back "still waiting"
   after 4, though 15 were asked. Glass's: Settings registered Claude Code with `glass mcp --longest-wait 240`
   (`MacGlassAgentTools.swift`), so each call answered at 240 s. Claude Code's part is the background move, which is
   what makes a long wait cheap there.
2. **The screen is hard to read.** `read_tab` returns the agent's interface: spinners, status bars, output folded
   ("… +8 lines"). No screen read can unfold it; the results file was the only reliable signal.
3. **The tab's permission mode can't be seen.** The worker ran in auto mode. Not glass's doing: `open_tab` types
   `claude`, and his own Claude Code settings set `defaultMode: "auto"`, which every new Claude Code takes.
4. **Agents are slow at running scripts.** How the lead split the work; nothing in glass.

## Claude Code's limits (its documentation, read 2026-12-13)

- `MCP_TOOL_TIMEOUT`: "Timeout in milliseconds for MCP tool execution (default: 100000000, about 28 hours)."
  (code.claude.com/docs/en/env-vars). A per-server `timeout` (ms) in an `.mcp.json` entry overrides it.
- "An MCP tool call in the main conversation that runs past two minutes moves to a background task. Claude keeps
  working and gets the result when the call ends." (code.claude.com/docs/en/mcp; since 2.1.212;
  `CLAUDE_CODE_MCP_AUTO_BACKGROUND_MS`, default 120000, 0 turns it off). Not in `-p` mode unless
  `CLAUDE_AUTO_BACKGROUND_TASKS=1`.
- The servers it starts inherit `CLAUDECODE=1` (seen on this Mac's running glass server). Codex passes its servers only
  `HOME LANG LOGNAME PATH SHELL TERM TMPDIR USER __CF_USER_TEXT_ENCODING` (its running glass server's environment), so
  `CLAUDECODE` can't reach a Codex-started server. Antigravity passes its tab's environment, which has no `CLAUDECODE`.
- `--permission-mode` choices in 2.1.346: `acceptEdits, auto, bypassPermissions, manual, dontAsk, plan`; `default` is
  still accepted (2.1.346 starts with it), `manual` is the listed name (2.1.340–2.1.346 accept it).

## Changes

- **Wait:** `AgentTabsMCP.longestWait(arguments:environment:)`. Under Claude Code (`CLAUDECODE=1`) a wait runs as long
  as asked, under nine tenths of Claude Code's own limit (`MCP_TOOL_TIMEOUT` if set to 1000 ms or more, else its
  28-hour default), whatever `--longest-wait` was registered, so existing registrations get it at Claude Code's next
  start without being added again. Others: `--longest-wait`, else 55 s, as before. Settings now adds Claude Code's glass
  without `--longest-wait` (`MacGlassAgent.longestWait` is nil for it); Codex 240, Antigravity and Pi 55 unchanged.
- **Descriptions:** the server's instructions, `open_tab`, `list_tabs`, `read_tab` and `wait_for_tabs` say: an agent
  starts in its own settings' permission mode (start it with its own option, such as
  `["claude", "--permission-mode", "manual"]`, to have it ask); a tab's screen folds output, so ask for results in a
  file; a wait runs as long as asked where the agent allows it.
- **Mode in `list_tabs` and `glass list`:** a fifth column. `TerminalScreenRules.modes` / `mode(of:)` read Claude Code's
  footer (its last two rows with text above the background-agents list); `TerminalProgramStatus.permissionMode` keeps
  the last one seen while a dialog hides it and forgets it when the program ends or speaks for itself;
  `MacWorkspaceController.permissionMode`; `AgentTabs.Worker.mode` (optional, so an older reply decodes).
- Help page `site/help/terminal-agent-tabs.md`: `glass list`'s mode; "A long wait"; "An agent starts in its own
  permission mode"; "Results go in files".

## Found in the VM (Claude Code 2.1.346, a stand-in model, 2026-12-13)

Recorded with `<work>/agent-tabs/review-fixes-vm.zsh` (`footer`, `bypass`, `dialog`); screens in
`<work>/agent-tabs/review-fixes/`.

- **Each mode names itself in the footer**, at rest and while working: "⏸ manual mode on · ? for shortcuts" (also for
  `--permission-mode default`), "⏵⏵ auto mode on", "⏵⏵ accept edits on", "⏸ plan mode on", "⏵⏵ don't ask on",
  "⏵⏵ bypass permissions on" (after its warning is accepted); all but manual add "(shift+tab to cycle)". 2.1.332 showed
  only "? for shortcuts" in its default mode (an existing test fixture), read as manual.
- **No mode given and none in its settings, 2.1.346 starts in auto mode** (its notice "Auto mode lets Claude handle
  permission prompts automatically"): a permission prompt never appeared until started with `manual`. So a worker acts
  without asking unless told otherwise, on any Mac, not only his.
- **Its dialogs went lower case:** folder trust "enter to confirm · esc to cancel", a question "↑/↓ to navigate · enter
  to select · esc to cancel", a permission "tab to amend · ctrl+x r to report unwanted prompt · esc to cancel" (still
  under "Do you want to proceed?"). The rules matched "Esc to cancel", "Enter to confirm", "Enter to select" exactly, so
  the trust and question dialogs read as at rest: no orange bar, `wait_for_tabs` until needs-input never answered, and
  `send_to_tab` would have pasted into them (at trust, Enter on "No, exit"). Fixed: the dialog words match whatever the
  case (`TerminalScreenRules.state`).

## Validation

- Package tests for the touched suites: 103 pass (`<work>/agent-tabs/review-fixes-tests.zsh second …`). New tests:
  `longestWait`, `workerMode`, the list's mode column (MCP and command), `dialogs346`, `modes`, `modeInTheRecords`.
- **Shown to bite:** with Claude Code's environment ignored, the dialog words matched exactly again and the footer read
  from the top rows, `longestWait`, `dialogs346`, `modes` and `modeInTheRecords` all failed (31 issues); restored, pass.
- **The whole package suite:** 4,062 tests in 19 runs, none failing (4,057 before, five new). The touched suites again
  on the final code (a reset made conditional, so observers aren't told of unchanged values): 106 pass.
- **The built app in the VM** (Debug, `macvm.sh build-app`, unregistered from Launch Services after), agent tabs on, one
  tab allowed by its right-click menu, glass registered in Claude Code as Settings did before (`mcp --longest-wait
  240`), the lead real Claude Code 2.1.346 in `-p` on the stand-in model `fakeapi-review.py`: two Claude Code workers
  opened, one `--permission-mode plan`, one with none; `list_tabs` answered
  `w4w6w plan-worker Claude Code idle plan` and `wetrv plain-worker Claude Code idle auto`. A `wait_for_tabs` of 300 s
  answered once, at 300 s: "Timed out waiting (w4w6w: idle)." (the old code answered "still waiting" at 240 under this
  registration). Both tabs closed, the list empty after.
- **Interactive, as a lead really runs** (glass registered as Settings now adds it, `mcp`): the same calls, then the
  300 s wait. At 120 s Claude Code answered the call with "MCP tool "glass/wait_for_tabs" is still running after 120s.
  It was moved to the background as task keayqjw9t and keeps running; you'll receive a notification with the result
  when it completes." At 300 s it sent the lead a task notification, "MCP task keayqjw9t (glass/wait_for_tabs)
  completed", with `<result>Timed out waiting (wyhyw: idle).</result>` (the lead's transcript in the VM). One call, one
  answer, no asking again.
- The VM stopped afterwards; it is reset before its next use. Harness: `<work>/agent-tabs/review-fixes-vm.zsh`
  (`e2e_setup`, `glass_old`/`glass_new`, `lead`), stand-ins `fakeapi-review.py` and `fakeapi-dialogs.py`. Its `runin`
  can't carry single quotes (they end its own quoting): type a prompt into a running agent instead.

## Changed files

`Sources/GlassTerminalHost/AgentTabsMCP.swift`, `AgentTabsCommand.swift`; `Sources/GlassTerminalEmulator/
TerminalScreenRules.swift`, `TerminalProgramStatus.swift`; `Sources/GlassTerminal/macOS/MacAgentTabs.swift`,
`MacWorkspaceController.swift`, `MacGlassAgentTools.swift`; tests `AgentTabsMCPTests`, `MacAgentTabsTests`,
`MacGlassAgentToolsTests`, `TerminalScreenRulesTests`; `site/help/terminal-agent-tabs.md`; these records.

## State and next

Done (DOCS). 2026-12-15, his "ship it!": committed and pushed to main with RELEASE-NOTES' 0.4.701 entry, which also
covers the Siri fixes (`a42f29ac`) that 0.4.701 is the first build to carry. Then 0.4.701 (Release, development
signed) for his Mac, the Duo and the headset. A Claude Code already running keeps the old server until it starts
again. Not released: a release (notarized Mac build, GitHub, feed, site, TestFlight) is his to call.

Shipped (2026-12-15): `b1c1efbd`, pushed, GitHub's main read back. 0.4.701 built for all three (`<work>/build-701.sh`),
the built helper holding the new strings. His Mac 07:00 (`install-mac-701.zsh`, detached; read back 0.4.701 (701), no
crash reports, tmux sessions kept; the build copy unregistered from Launch Services). The Duo 07:00, read back. The
headset was out of reach for the hour (177 tries); `install-701-vision-wait.zsh` installed it at 15:33 (try 1,335),
read back 0.4.701 (701).
