# An agent's tabs go where it goes (D125, 0.4.718)

**Owner:** the coordinating agent. **Authorization:** the owner, 2026-12-20: "If I open a tab with kids in a new
window... do the kids follow?!"; told they didn't and offered that they would, everywhere: "yes, make the kids follow
everywhere". Local edits, tests, builds and installs; committing needs his word.

## What it was

- **Mac:** Move Tab to New Window (`MacWorkspaceWindowController.transferTabs`) and a drag into another window
  (`acceptDroppedTabs`) moved only the tabs chosen. Within a window an agent's tabs already moved with it
  (`keepingAgentsTogether`, 2026-12-19). The agent kept reaching tabs left behind (`MacAgentTabs.places()` covers every
  window), and opened new ones beside itself in its new window.
- **Vision Pro, iPad, iPhone:** every move goes through `TerminalTabMoves.move` (Move Tab to New Window via
  `moveToNewWorkgroup`, Move Tab To, drops, Active's `gather`), which moved one terminal.
- **Active** already opened an agent with all its tabs together, when none was open (2026-11-28).

## Reuse

- A tab's agent, Mac: its role's driver, or its session's lead for one opened from Active or another machine: the
  sidebar's `driverTab(of:)`, moved from `MacWorkspaceView` to the window controller so the move and the sidebar share
  it. Devices: `TerminalSession.driver(in:)`, which `TerminalWorkerFollower` feeds and the window's name uses.
- The family rule is new and pure: `TerminalAgentFamily.following`, shared by both. Moved before any commit into
  GlassShell as `GlassAgentFamily.following` (`Sources/GlassShell/GlassAgentTree.swift`), so collapsing (D126,
  0.4.719) uses the same rule; its test moved with it (`GlassAgentFoldTests.agentFamily`).

## Changed

- `TerminalAgentFamily.swift` (new; in 0.4.719 replaced by `GlassAgentFamily` in GlassShell).
- `MacWorkspaceController.swift`: `driverTab(of:)`, `withAgentsTabs`, `movingSelectedTabCount`; `canTransferTabs` and
  `transferTabs` take the family; `acceptDroppedTabs` carries it, all or none against the window's limit, and
  `adoptTabs(_:at:selecting:)` selects only the dragged tab.
- `MacWorkspaceView.swift`: the sidebar's lookup uses the window's; the three menus count the tabs that move.
- `TerminalTabMoves.swift`: `move` carries `agentsTabs(of:in:manager:)` after the agent when the destination has room
  (`LayoutPreset.maximumSessionCount`), else the agent alone; the agent stays selected; `gather` skips a terminal
  already brought with its agent and counts what arrived.
- `VisionTerminalWorkgroupView.swift`: a drop of several tabs steps past the ones carried and doesn't move them twice.
- Tests: `TerminalTabMovesTests` +4, `MacAgentTabOrderTests` +2.
- Help (`terminal-sessions.md`, `terminal-agent-tabs.md`), release notes, D125.

## Checks

- `TerminalTabMovesTests`, `MacAgentTabOrderTests`, `MacWorkspaceTabDragTests`: 30 pass. Nine breaks, each caught by a
  new test (`<work>/kb-green/kids-breaks.zsh`): the family never growing, the device move leaving kids, the last kid
  selected, the window's room ignored, gathering's old loop, the Mac's new window and drag without the family, the Mac
  selecting every tab that came, the menu counting only the selection.
- `GlassTerminalTests`: 1,738 pass.
- Not tested: the visionOS drop of several tabs (the simulator's runner can't drive a system drag); the Mac menu's
  wording seen in a running app.
- iPhone UI tests `TerminalMoveOnIPhoneUITests` 2 of 2 on the iPhone 18 Pro simulator (iOS 27.2; shut down after).
- 0.4.718 built for visionOS, iOS and macOS; the Mac installed 15:44 (read back 0.4.718; tmux server kept; no crash
  report). The Duo installed (read back 0.4.718; its three crash reports all from before, none new). The headset:
  out of reach; the installer waits up to six hours.
