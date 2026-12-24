# Show All Windows: All, Needs You, Finished

**Asked:** 2026-12-22. He shared a suggestion for an "attention-only view" and a picture of his Show All Windows (56
terminals, four waiting for him, one of those cut off at the bottom), then: "Seems more like a filter, right? Make the
same filter available everywhere this view is available."
**State:** implemented, committed `1cf6e15d`, in 0.4.726 (2026-12-23); not yet looked at on a device. Decision D127.

## What changed
- `Sources/GlassShell/GlassAttentionFilter.swift` (new): the three choices, what each takes, its count, its empty words,
  and the one segmented control.
- Mac overlay: `MacTerminalExpose.swift` (a tile carries `attention`; `filtered(_:by:)`; All each time it opens),
  `MacTerminalExposeView.swift` (the control under the search; Tab and Shift-Tab).
- iPhone, iPad, Vision Pro's window: `GlassShowAllWindowsOverview.swift`.
- Around You: `GlassAllWindowsAround.swift` (the control with In a Window and Done; a group filtered out is removed from
  the arc), and `GlassAllWindowsWindow.swift` (the choice carried between window and arc).
- Help `site/help/library-connect.md`, `RELEASE-NOTES.md` under Next.

## Reuse
The state is the one each card's bar already shows (`GlassAttention`, `GlassOpenSession.wants`,
`MacWorkspaceController.attention`). No new detection. The layouts and cards are untouched.

## Checked
GlassShellTests 531 and GlassTerminalTests 1,744, all passed; GlassShell compiles for the iOS and visionOS simulators.
Four breaks made on purpose (an error left out of Needs You, Shift-Tab going forward, a tile without its state, the Mac
filter doing nothing) were each caught. Not checked, since nothing is built: how it looks on any device; Tab and
Shift-Tab reaching the Mac overlay, and typing still working after a click on the control; the arc closing up when a
group leaves or shrinks (its spacing uses each group's measured width, which may be read before the new size).

## Left out
A window's own overview (Grid, Carousel); conflicting changes and failed tests, which Glass doesn't detect.
