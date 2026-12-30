# Tabs whose sessions ended stayed, dead, on another Mac

**Asked for:** 2026-12-28. The first time Glass on one Mac was used to work on another: agents in tabs there were asked to
close the tabs they had opened, and here those tabs stayed, "disconnected but still visible and unusable".
**State:** 0.4.732, tested; on the Duo and Vision Pro (read back, no crash reports), not on a Mac.
Committed and pushed at his word 2026-12-29; no release.

## Cause
The agents' `close_tab` calls all answered "Closed", which ends the tab's tmux session, and the SSH shells here ended with
them. A terminal said its shell had ended by changing `closeWindowNonce`, and only its **view** (`TerminalWindowView`)
acted on it. A Mac window has a view only of the tab in front, so a tab behind heard nothing. Chosen later, it said nothing
either: `TerminalConnectionNotice` shows no panel for an ended shell, as "its window closes it".

- iPhone: the same gap. It drops a hidden terminal's view as soon as that terminal is down.
- Vision Pro: a sweep as the window is shown has covered it since 2026-11-01.
- A Mac's own local tabs were never affected: their controller hears their process end.
- `TerminalWorkerFollower` closes tabs *closed* elsewhere while their session runs. It leaves ended ones to the terminal.

## Fix
The terminal tells its manager, seen or not: `TerminalSession.onShellEnded` → `SessionManager.closeEnded`, which closes it in
its workgroup (iPhone, iPad, Vision Pro) or through its pane's owner (`closesItsPane`, set by `MacWorkspaceController.watch`).
On a Mac, `MacWorkspacePreviewRegistry.closeTab` closes the tab in the window that holds it now, and the window with its last
tab. The view no longer acts for a tab. A dropped connection is not an ended shell: its tab stays, with Reconnect.

Three more ways to leave a tab or window behind, found on the way and sent through the same route:
- a local tab moved to another window and then ended: it told the window it had left (`startLocalPanes`);
- an agent closing its tab when that tab was alone in a window: the window stayed (`MacAgentTabs.closeTab`);
- Close in Active on a tab's only pane: the tab stayed, empty (`MacWorkspacePreviewRegistry.close(sessionID:)`).

## Validation
- `MacEndedTabsTests` (7 unit tests and a live one) and a new one in `ShownTerminalsReconnectTests`: each fails on the old
  code except the control (a dropped connection keeps its tab).
- Live, in the macOS VM: three tabs over real SSH in real tmux, sessions ended from another connection. Fix off: the tabs
  stay. Fix on: they close, and the window goes with the last.
- The full suite: 4,281 tests, no failures (live ones skipped on the Mac). Release builds for the Mac, iOS and visionOS.
- **Not tested:** the first of the three above has no test of its own. The app itself was not driven with two Macs.
- `WorkgroupMacTerminalsTests.relaunchJoinsOnly` had failed since 0.4.731: its stand-in machine sent a list without the
  "complete" mark every real one ends with, which 0.4.731 requires. The stand-in is corrected; the app was right.

The Mac showing the tabs needs this version; the one the agents run on does not.
