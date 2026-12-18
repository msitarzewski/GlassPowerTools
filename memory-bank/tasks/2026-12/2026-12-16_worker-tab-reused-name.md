# An agent's tab opened as it closes another jumps to the bottom (2026-12-16)

## Task
- **Ask (the owner, 2026-12-16, with a screenshot of a window):** "The sub tab at the bottom belongs to the top tab. It
  happened again while working, too.. the top tab spawns a new one and it shows up in the middle or at the bottom."
- **Authorization:** the fix, tests, docs and builds/installs (Mac and devices go with every build). Commit, push and
  release still wait for his word.
- **Owner:** this session. Files: `Sources/GlassTerminal/TerminalWindowFollowing.swift`,
  `Tests/GlassTerminalTests/TerminalWindowFollowingTests.swift`, `RELEASE-NOTES.md`.

## What happened (evidence, read-only on his Mac)
- The window's tmux sessions (`tmux list-sessions` with the `@glass-window` and `@glass-driver` options, read only):
  every tab had its place kept but the worker, whose session had none; the tabs after it were kept one place further
  on, a gap where the worker had been counted.
- The driving agent's own transcript (Antigravity CLI) showed both times: `close_tab` on a worker and `open_tab` for
  its replacement in one step (05:17:43 and 05:45:09 local). tmux names the next session made after the lowest free
  `glass-N`, so the new worker took the closed one's name (`glass-34` the first time).
- A recorder of his tmux places (`<work>/tabs-0516/watch.py`, listing only) saw an agent in another window open two
  tabs under fresh names at 06:14:59: placed right, within a second. The bug needs the reused name.

## Cause
`TerminalWindowFollowing` knew sessions by machine and name (`TerminalFollowedSession`). The new worker, under the
closed one's name, was in the window's agreed order and last-seen set, so it wasn't "arrived here"; its new session
had no `@glass-window`, so the machines' order lacked it and the pass appended it last (`target.append` for a session
staying but not kept) and wrote nothing for it. Every later pass did the same until some other change here rewrote the
whole window. "In the middle": appended after every followed tab, which can be above tabs following doesn't arrange.

## Fix
- `State.made`: per window, when tmux made each session it held or agreed, as listed at the last pass (kept as it was
  where the machine didn't answer).
- `forgettingRemade` at the start of each pass: a session listed now under a remembered name, made at another moment,
  is dropped from that window's agreed order, last-seen, arrivals, copies and closing, and from declined and
  unclaimed. It is then a tab arrived here, written at its place in the window's order.
- `Plan.settled(after:)` rolls `made` back with the rest when a machine refuses the write, so the next pass still
  finds the session new.
- A terminal on another device still showing the closed session (its own `created` the old one) isn't looked at:
  `listed(_:created:)` already matched by creation, unchanged.

## Validation
- Two new tests, seen red before the fix (`["a", "b", "c", "w"]`, the worker last, its place never kept) and green
  after: `aTabMadeUnderAClosedTabsNameIsPlacedWhereItWasOpened`,
  `aTabMadeUnderAClosedTabsNameIsPlacedOnceARefusedWriteIsTaken`.
- The rollback line in `settled(after:)` bites: removed, the refused-write test fails; restored by digest.
- The suite "Windows that follow each other": 37 pass; the whole package: 4,095 pass, none failed.
- 0.4.703 (Release, development signed) built for macOS, iOS and visionOS; installed on his Mac at 06:35:26, the Duo
  and the headset, each read back as 0.4.703 (703). No crash report. The recorder saw all 40 tabs re-attach by
  06:35:30 with no place changed. This build's copies unregistered from Launch Services.
- Not yet seen live: an agent replacing a tab on the new build. The recorder keeps running (read only) until about
  10:10 to catch one.

## Then: the Vision Pro's window held its tabs twice (same day, 0.4.704)
- **Ask (the owner, with two headset pictures of one window's sidebar):** "Did this change get pushed to the vision
  pro? All of my windows in here are double tabs? There's weird shuffling now when the windows display (in the
  active list)." Yes: 0.4.703 was on the headset from 06:35:22.
- **Evidence (read only):** the recorder and `tmux list-clients` on his Mac. At 09:16:26 the headset attached; in one
  window five sessions got two headset clients each at once (restored, before any pass), another window two. At
  09:16:39 the headset wrote that window's places as one list holding each twice: every second copy's place won, so
  tabs after the first copy moved on every device, an agent's three tabs to places 11–13. The places at 06:10, before
  this build, already show the same two-copies pattern: the copies were in the headset's saved window from an earlier
  run (after 2026-12-15 05:02, from the sessions' ages). Which path made them is not proven: the headset was asleep
  and unreachable for `devicectl`, and following's own adds skip a session shown. Paths that don't check:
  `addTmuxSessions` (Open as Tab In; also how an agent's tabs are brought to the headset), `TerminalTabMoves.move`
  and `gather`.
- **Fix:** `TerminalWindowFollowing.plan` counts a session in two tabs of one window once (the first's place), and
  `derivedWindow` counts it once; `Plan.extras` names a running session shown twice, and `doHere` closes each tab after
  the first on it (`extraCopies`; one whose session was made at another moment is a terminal of an ended session and
  is left to go by itself), the session running on. `addTmuxSessions` skips a session the window shows, on Mac and
  off it. Moves and gathers are left to following's cleanup.
- **Validation:** three new tests; the two window ones red before (the doubled window wrote new places), green
  after; each half (counted once; copies closed) broken in turn makes them fail, restored by digest. Whole suite and
  the three builds: see below.
- **Not undone by the fix:** the order the headset wrote at 09:16:39 stands on the Mac (that window's agent tabs
  last) until moved once by hand; no write to his live tmux from here.

## Not in scope, noted
`TerminalWorkerFollower.apply` (bringing an agent's workers to other devices) and `held` also know sessions by name;
the same reuse could make another device skip bringing a replacement tab. Not reported; left unless he asks.

## State
DOCS. Committed and pushed 2026-12-17 at his word, with 0.4.702's Plan Limits and 0.4.705. Not released.
