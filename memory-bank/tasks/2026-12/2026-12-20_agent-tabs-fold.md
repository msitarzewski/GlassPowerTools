# An agent's tabs collapse under it (D126, 0.4.719)

**Owner:** Claude (this session). **State:** BUILD done, QA under way. **Authorization:** the owner's design answers
(2026-12-20) to "how would we communicate that?"; builds install as usual. Commit, push and release need his word.

## Ask

"We should be able to 'turn up' a tab with kids to simplify the tab display. Like a disclosure. How would we
communicate that?" His answers: "Count + state is fine, but have the count replace the down connector when folded. A
click on the far left side where status is acts as the click to fold/unfold" (with a picture of the Mac sidebar, the
line's start under the lead's mark circled); "Count pulses"; "I like unfold, but only the tab that needs attention
maybe?"

## Reuse

- The tree's lines (`GlassAgentTreeLines`, `GlassAgentTreeBranch`) and status bar (`glassAttentionBar`,
  `GlassAttention.first`) already drew the family; the count goes into the lines' own view, the roll-up through
  `GlassAttention.first`.
- The family rule from D125 (`TerminalAgentFamily`, uncommitted) moved into GlassShell as `GlassAgentFamily` so the
  fold and the moves share it.
- The mark's breathing (`TerminalTabMark`) is the pulse's model; the count uses the same full-to-0.3 swing.
- Saved state rides the existing records: the Mac's tab request/descriptor (like `agentRole`), the devices' reopen
  record (like `layoutID`).

## Design as built

- `GlassAgentFold` (GlassShell): rows shown, `collapsed[id]` (hidden count, most urgent want, whether one works),
  `leads`, `folded(_:)`, `attention(of:own:)`, `branches(drivers:)`. A hidden tab waiting for you, or the tab in
  front, stays shown. State is asked lazily, only of hidden tabs.
- Count: under the mark, in the line's grey, 11 pt rounded semibold, breathing while a hidden tab works (still with
  Reduce Motion); a line to a tab still shown starts below it.
- Target: `glassAgentFoldTarget`, a clear button over the strip from the status bar to the mark and the column under
  the mark; hover highlight on Vision Pro, help tooltip on the Mac, VoiceOver label "Collapse the Tabs It Opened" /
  "Expand the N Tabs It Opened" with the row's name as value. Row menus carry the same command (SF Symbols
  `rectangle.compress.vertical` / `rectangle.expand.vertical`); the Mac row has it as an accessibility action, and
  each collapsed row says "N tabs collapsed under it".
- Mac: `MacWorkspaceWindowController.agentFold`, `setCollapsesAgentsTabs(_:of:)` (prunes a multi-selection, saves);
  the sidebar's `ForEach` shows the fold's rows, its drop index mapped back to the full order.
- Devices: `TerminalSession.collapsesAgentsTabs`; `agentFold`, `shownRows`, `toggleFold`, `foldAction` in
  `VisionTerminalWorkgroupView`; Vision Pro's sidebar and the iPhone's tab list (which stays open on a fold). The
  iPad's tab bar draws no tree. `TerminalSessionMark.working(_:)` is now shared by the mark and the count.

## Changed

- `Sources/GlassShell/GlassAgentTree.swift`: `GlassAgentFold`, `GlassAgentCollapsed`, `GlassAgentFamily` (moved),
  `GlassAgentFoldWords`, `glassAgentFoldTarget`, the count in `GlassAgentTreeLines`.
- `Sources/GlassTerminal/TerminalAgentFamily.swift`: removed (now `GlassAgentFamily`); `TerminalTabMoves.swift` and
  `MacWorkspaceController.swift` call the shared one.
- `macOS/MacWorkspaceState.swift`: `collapsesAgentsTabs` on `MacWorkspaceTabRequest` and `MacWorkspaceTabDescriptor`.
- `macOS/MacWorkspaceController.swift`: the tab's flag, its save and load; `agentFold`, `setCollapsesAgentsTabs`.
- `macOS/MacWorkspaceView.swift`: the list, row, menu item, accessibility.
- `Models.swift` (`TerminalSession.collapsesAgentsTabs`), `TerminalWorkgroupsToReopen.swift` (`collapsed`),
  `TerminalTabMark.swift` (`working(_:)`), `VisionTerminalWorkgroupView.swift` (both lists, row, helpers).
- Tests: new `Tests/GlassShellTests/GlassAgentFoldTests.swift` (8, one moved from `TerminalTabMovesTests`);
  `MacAgentTabOrderTests` +3; `TerminalWorkgroupReopenTests` two tests extended.
- Docs: `site/help/terminal-agent-tabs.md`, `site/help/terminal-sessions.md`, `RELEASE-NOTES.md` (0.4.719), D126,
  `systemPatterns.md`.

## Defect in 0.4.719, fixed in 0.4.720

- **His words, on his Mac with 0.4.719:** "doesn't seem to work?" The simulators' first UI runs said the same: the fold
  button was there (found by identifier, labelled), but a press at its leading edge did nothing.
- **Cause 1, every platform:** the click shape was on the button (`Button { Color.clear }.contentShape(shape)`). A
  press went to the view the shape is on, and the button's own press, on its clear label, never got it. The app's other
  clear buttons (the sidebar's empty space) put the shape on the label. Fixed so.
- **Cause 2, the Mac:** its list draws a row's status bar in its own margin, 8 points outside the row's view, where
  AppKit gives the row no click, and the strip from there to the mark was 5 points. Now `GlassAgentFoldClicks` (a
  local monitor, as `MacSidebarClickFocus` watches the sidebar) sees a plain click from 24 points left of the row (the
  sidebar's edge) to the mark, the row's height, or under the mark, before the list does: it folds and the row isn't
  selected. ⌘, ⇧, ⌥ and ⌃ clicks go to the list; a double click folds once; a row out of sight takes none.
- **Cause 3, accessibility:** a row's label, value, identifier and Selected trait applied after the fold target
  named its button too. Vision Pro's tree had six "rows" for four: the fold button and a wrapper visionOS puts around
  a view with `.help`, both with the agent row's identifier, Selected, and "Collapse the Tabs It Opened". Fixed: the
  Vision row's identifier and trait go before the target (the iPhone's already did, and its tree was right); `.help`
  comes after the button's own words; on the Mac, whose row says it all after the target, the button is hidden from
  accessibility, the row keeping Collapse and Expand as its actions. The Vision test checks one Collapse.
- **Lesson:** the unit tests proved the model and the saved state; nothing pressed the control until the UI tests,
  which ran after the Mac install. Run the pressing tests before installing.
- **The Mac's click, tested in a real list** (`GlassAgentFoldClickTests`): rows like the window's in a sidebar
  `List`, in an `NSWindow` never put on screen; real mouse-downs, placed from the row's frame in window space, handed
  to the watcher's `handle` as its monitor hands them. A test process's AppKit runs no local monitors for posted,
  pumped events (a probe monitor there never fired), so the step from AppKit to the monitor is the contract
  `MacSidebarClickFocus` relies on (VM, 2026-12-03), not tested here. Its first run showed 0.4.719's Mac geometry:
  the mark at the row's leading edge, the whole strip at negative x, outside the row's view.

## Checks

- Fold, attention, Mac order, moves, Mac window, reopen, window settings, agent tab and ended-session suites: 245 + 10
  pass (2026-12-20). Full `GlassTerminalTests` 1,740 and `GlassShellTests` 526 pass.
- Breaks: `<work>/kb-green/fold-breaks.zsh`, sixteen, each caught (nohide, needsyou, front, eager, rollup, working,
  branches, words, emptycount, macsave, macload, macdesc, macselect, macfront, reopenwrite, reopenread);
  `fold-mac-breaks.zsh`, three on the Mac's clicks (reach, modifiers, under), each caught.
- 0.4.719 built for all three; on the Mac 17:02 (read back, tmux kept, no crash report) and the Duo; the headset out
  of reach (its waiter stopped for 0.4.720).
- UI (0.4.719): iPhone `TerminalTabListUITests` 3 pass, the fold test failed (cause 1); Vision Pro's sidebar tests
  pass, its fold test saw six rows for four (cause 3).
- UI (0.4.720): iPhone fold test and `testTheTabListSetsWorkersInUnderTheirAgent` pass; Vision Pro fold test (four
  rows, one fold, one Collapse, collapse to two, the words, expand to four), `testTwoTerminalsHaveASidebar` and
  `testATabClosesFromItsSidebarRow` pass. Each fold test failed on 0.4.719's code.
- Mac breaks, `<work>/kb-green/fold-mac-breaks.zsh`, five, each caught: reach (8, as 0.4.719), modifiers, under,
  nowatcher (0.4.719's button alone), flip (caught once the test's points came from the window's space, not the
  watcher's). `GlassShellTests` 528 pass.
- 0.4.720: visionOS and iOS built from the snapshot with every fix but the Mac's `handle` (Mac-only code); the Mac
  rebuilt alone after it. On the Mac 17:46 (read back, tmux kept, no crash report) and the Duo 17:47 (read back, no
  new crash report); the headset not reachable in six hours, not installed.

## Remaining

- Run the breaks; the full GlassTerminalTests; the three release builds; UI checks on the visionOS and iPhone
  simulators (fold target by identifier, rows hidden and shown): done for 0.4.720. Install on the headset.
- Not testable here: the Mac click itself on screen (the VM, or his use), and Vision Pro gaze on a thin strip.
