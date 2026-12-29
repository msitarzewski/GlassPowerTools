# `glass wait` tells pass from fail

**Asked for:** 2026-12-26, "yes, fix pass/fail in glass wait". It came from whether Glass should run scripted workflows. Agreed
line: other tools decide what runs and when; Glass is where it's watched and answered. No Run Script, no scheduler.
**State:** committed and pushed 2026-12-26 (`256eab91`). 0.4.729 is on the Mac and the Duo (read back); the Vision Pro got
it within 0.4.731 on 2026-12-27. No release.

## What it does
- `exited, status N`: the exit status of the command the tab was opened with, from the shell's own marks (OSC 133 `D`).
  An agent stopped by an error reads `failed: …`, seen or not. An end not heard reads `status unknown`.
- `glass` ends with 0, 3 (failed), 4 (unknown), 1 (refused, out of time), 2 (misuse). Unknown is never a pass.
- A command that ended answers `done` and `idle` too, instead of waiting out the time.
- Help: "Pass or fail" in `site/help/terminal-agent-tabs.md`; `glass help`; the `wait_for_tabs` description.

## Found on the way, fixed
- A bash or sh script goes by its shell's name in tmux, so it read as ended while it ran. The process table decides now.
- A wait straight after `open` saw the shell still in front and said exited. It counts as starting, for up to 20 s.
- In the VM: a command over within a moment of `open` ended before the tab's terminal heard its session (attached, its
  screen still being read). `open` now types once it's live.
- In the VM: that end missed, a later `true` in the tab was taken for the command's pass. A result counts only when the
  shell names the same command line, or the command was running already when the shell was first heard (an app restart).

## Checked
- Full unit run: 4263 tests passed. Nine breaks made on purpose, each failing its test.
- The app in the macOS VM: 15 commands (instant, slow, bash scripts, full-screen, missing, killed, over before the wait, another
  typed later), all as expected; a wait through an app restart gave status 5.
- iOS, visionOS and macOS Release builds succeed.
- **Not tried:** a real agent stopping with an error (unit test only); fish or bash as the login shell.

## Offered, unanswered
`glass ask`: a question to the person as Needs You, its answer returned to what asked.
