# Active's sub-tabs, and the filter in a window's own overview

**Asked:** 2026-12-23, from the Duo on 0.4.726: "the Active view doesn't reliably show sub tabs. It does in the terminal tab
list, but not in the active view", then "And there's no filter in the grid view."
**State:** implemented, tested and committed 2026-12-23, in 0.4.727 on the Mac, Duo and headset (read back). The filter amends D127.

## Cause
Active lists a window's tabs as running rows (sessions its machine lists that aren't open here) or open rows (what is open
here). Only a running row carried its agent's session (`GlassRunningSession.lead`): an open row had no lead, no indent and
no line. So a window open only on another device drew its tree, and the same window open here was flat. The tab list reads
`TerminalSession.tmuxDriver`, which Active never saw.

## What changed
- `GlassOpenSession.lead`: the tmux session whose agent opened this one's. The terminal gives it from `tmuxDriver`, or on a
  Mac from the tab holding the session (`MacWorkspaceController.sessionLead`).
- `GlassActiveGroup.leads(in:)`: matches each row to its agent's by tmux session (name, and when it was made), so open and
  running rows can be mixed. Active's rows and its search both read it: a search keeps an agent and its tabs together.
- An open sub-tab is as bright as any row, since it is chosen like any; VoiceOver says whose worker it is.
- The filter (`GlassAttentionFilterPicker`) in `TerminalWindowOverview` (Grid and Carousel on iPhone, iPad, Vision Pro) and
  `MacTerminalOverview` (Tab and Shift-Tab too). All each time it opens. On the Mac it stays up while it leaves tabs out,
  after the other controls have faded.

## Known limit
What a terminal wants comes from its own connection. A tab the device hasn't connected yet ("Connects when opened") says
nothing, so Needs You and Finished can't count it, in Show All Windows as well.

## Validation (2026-12-23)
- Passed: every unit test; the five `TerminalTabListUITests` on the Duo simulator, the new one
  (`testTheGridFiltersAndActiveSetsWorkersInUnderTheirAgent`) again after the last edit; the visionOS simulator build.
- Each new test was seen to fail on code broken for it: rows listed flat, an agent's session matched by name alone, a
  search splitting a family, no lead given, a filter that does nothing.
- Seen in the Duo's pictures: Active's tree, and the grid at All and at Needs You. The tree's line broke for 2 points
  between rows; `treeReach` is 15 on iOS now.
- Not run or seen: a real device; the picker in the Carousel, on Vision Pro and in the Mac's Terminal Overview, beyond
  compiling; Tab and Shift-Tab there.
