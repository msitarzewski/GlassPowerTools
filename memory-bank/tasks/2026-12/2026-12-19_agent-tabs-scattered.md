# 2026-12-19 — Agent tabs scattered after a relaunch (0.4.716)

## Objective

The owner, with a picture of his Mac window after 0.4.715 installed: "Why are these all jacked now?!" Each agent's tabs
showed under another agent: Glass Power Tools' two reviews under "local inference", Agency Agents Bot's two lanes under
the BBS lead, the BBS lead's four tabs under the We Streaming lead.

## What happened (read-only evidence)

- The window's saved record (`macWorkspaceRestoration.window.<id>`) and its `.previous` generation: the generation before
  held the right order, each agent's tabs after it; the current one, the scattered order.
- tmux's `@glass-window` on the window's 16 sessions (`tmux list-sessions -F`, read only): places 0 to 11 with 2, 4, 5
  and 8 each held by two sessions. One write gave places 0 to 8 to 9 of the 16 sessions; the other 7, all agents' tabs,
  kept places from an earlier write. The 9 include a session made at 16:56, so it was written after that.
- Sorted as following sorts kept sessions (place, then when made, then name), those places give exactly the order in his
  picture. At a launch the machines' word wins (`TerminalWindowFollowing`, D113 phase 2), so the relaunch for 0.4.715
  took it.
- Who wrote the 9 isn't known: the app's "Windows:" lines are info level and not kept. The likely writer is a device
  that held only the 9 it had opened; the code path that can do it is below.

## Cause in code

`TerminalWindowFollowing.plan` writes "every place again, so no two share one" when a window changes here, but only for
what the window holds (`target`): a session kept for the window that it doesn't show (declined, shown in another window
there, on its way) kept its old place, under the new ones.

## Changed

- `Sources/GlassTerminal/TerminalWindowFollowing.swift`: `writing(_:kept:leaving:)` puts each session kept for the
  window and not held here after the one before it on the machines, except those leaving (closed here, being closed,
  moved away); both write paths use it, and claims start after every place written (`placesWritten`).
- `Sources/GlassTerminal/macOS/MacWorkspaceController.swift`: `keepingAgentsTogether` puts each agent's tabs straight
  after its own, in the order they come; used when following arranges tabs, after a drag (an agent's tab takes its tabs
  with it; one of them moves only among them), and as a window's tabs are made (a restored window saves when it changed).
- Tests: `TerminalWindowFollowingTests` (a device holding part of a window, a first look with a claim, the merge rule)
  and `MacAgentTabOrderTests` (his window's order, tabs without their agent here, restore, following and drags).
- `RELEASE-NOTES.md` 0.4.716; `site/help/terminal-agent-tabs.md` (the sidebar line).

## Validation

- The new planner test failed on the old code (places held twice); passes with the change.
- Breaks, each caught (`<work>/kb-green/order-breaks.zsh`): both write paths without kept sessions, the claims' start,
  the leaving rule (twice), grouping off, following, drags, restore, the restored save, a worker's worker.
- `GlassTerminalTests`: 1,730 pass.

## Status

- 0.4.716 built for all three (with D124's uncommitted work). Installed on his Mac 18:56 (read back 0.4.716, no crash
  reports, tmux and its 31 sessions intact). Read back after, read only: the saved window has each agent's tabs after
  it again (two of Glass Power Tools' tabs swapped from before, as the scattered order had them), and tmux holds the
  window's 16 sessions at 16 places, 0 to 15, in that order. The Duo installed 0.4.716 at 18:57, the headset at 19:34
  (both read back 0.4.716; no new crash reports). Committed with 0.4.715 as `b1ac90f1` at his word (2026-12-20), pushed 2026-12-21.
- Not changed: at a launch the machines' word still wins for tabs that aren't an agent's; places held twice by an older
  build elsewhere sort as before until that device runs 0.4.716.
