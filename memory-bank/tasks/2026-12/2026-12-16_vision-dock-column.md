# Vision Pro's orb dock, rebuilt as a bar of every window (0.4.705, 2026-12-16)

**Ask (the owner, on the headset):** "The dock on vision pro is jacked up. It's vertical right now with show all windows
checked. The main dock is showing out side of the display so I had to trick it into letting me click it! hah Take a
look?" Then, after the cause was found: "Is there a better design for the dock all together? It was initially built as
a way for me to see windows and tabs as they need attention. The version we have right now isn't working... it has to be
resized manually as windows are added to it, it does this weird thing we encountered tonight. It's too big on vision
pro, like it needs a 1/2 size version (or a slider with 5 stops). It doesn't stay in position when the last window moves
and the connections shows up. It's just kind of a mess." Offered three options (A, a bar of every window; B, a widget
pinned in the room; C, a smaller fix); he chose A: "Yep, let's see a first." Taken as authorizing the implementation,
tests, builds and installs; not a commit. Decision: D119.
**Status:** BUILD/QA. Implemented, uncommitted; checking in the simulator.

## Evidence (the column)
- The headset's settings at 09:33 (copied read-only with devicectl, earlier the same morning): `dockOrientation`
  horizontal, `dockSize` 320x352 (Connections alone), no column length kept, Show Every Window off. He turned the dock
  vertical and Show Every Window on after that. The headset was unreachable over the network afterwards (six tries).
- **Reproduced in the visionOS 27.2 simulator** (`<work>/dock-column-sim.zsh`: the dock demo, four windows gathered into
  it, the dock alone; pictures in `<work>/dock-column/`). The dock opened beside Connections and grew to 320 × 1,336
  with its bar where it opened: visionOS keeps a window's bar where it is and grows the window up from it. Its top,
  Connections and the first orb, stood above the view.
- The app's log: `event=orb-dock-fit width=320 height=1336`, then 0.6 s later `orb-dock-fit-geometry width=1280
  height=720` (not given yet), then **`dock sized 320x1336 by hand: longest 1336`**: the dock's own fit, given late, was
  taken for a hand on its corner and kept as the column's length.
- A first fix (a shorter column, the late fit recognised) still rose out of view in the simulator at 1,016; it was
  reverted when he asked for a better design.

## History (his question: "when is the last time we touched the dock?")
Searched every ref, the stash, all worktrees and the working tree; an independent agent agreed. Last dock changes:
2026-12-02 (0.4.682–0.4.684, committed 12-08 in 27572b20, v0.4.698): the dock left off the new pointer surface; 11-28/29
(0.4.659): Connections centred in an empty dock, an orb's rim the colour of what its window wants; 11-13/15 (0.4.619):
Show Every Window; 11-05 (0.4.600): row or column; the late-fit-as-hand check dates from 10-27. Nothing in
0.4.702–0.4.704 touched the dock.

## What was built (Vision Pro only; the Mac's dock is unchanged)
- `GlassOrbBar` (`Sources/GlassShell/GlassOrbDockGeometry.swift`): the bar's measurements, the five sizes
  (`scale(atStop:)`, key `com.glasspowertools.orbs.dockSize.stop`, middle to start), its size around Connections and
  the orbs at a scale (`size(ringed:scale:widest:)`, through `GlassOrbLine.fitted`), and when it closes (`closes`).
  `GlassOrbDockEveryWindow.opacity` gained `wants`: an open window wanting the person is at full strength.
- `GlassOrbDockView` (`Sources/GlassShell/GlassOrbDock.swift`): always a row, every window, each orb drawn at full size
  and scaled whole, Connections at `0.75 × scale` of its 184-point orb; an orb whose window wants the person 48 × scale
  points forward and at full strength. Sized by a fixed frame inside and outside its look; the hand-resize machinery
  (`GlassWindowSizer`, `fitToOrbs`, `resized(to:)`, kept lengths, `--demo-dock-resize`) removed. Closes only by
  `GlassOrbBar.closes`. Windows come back above it (`isTall`, `tallSide` removed).
- Scene (`App/GlassPowerToolsApp.swift`): `.windowResizability(.contentSize)`, `glassOrbDockOpens()` (no kept size),
  `.restorationBehavior(.disabled)` removed.
- `GlassConnectionsIdleWatcher.comeBackAsLeft`: opens the bar at launch whenever Into the Dock is on.
- Settings (`GlassShellSettingsView.swift`, visionOS): Into the Dock opens the bar as chosen; **Dock Size** slider of
  five steps; the orientation picker, Show Every Window and Windows From a Vertical Dock removed there.
- Help: `site/help/library-connect.md` (Vision Pro dock section), `site/help/library-settings.md` (Orbs on Vision Pro).
  Release notes 0.4.705.

## Found on the way
- The first simulator run showed a small bar inside a 1280 × 720 window of glass: `GlassNativeWindowFrame` (inside
  the dock's look) takes `maxWidth/maxHeight: .infinity`, so a size set only on the orbs never reached the window and
  visionOS opened it at its default. The fixed frame now goes outside the look as well.

- **Observed: visionOS grows a content-sized window around its middle.** `--demo-dock-sizes` (DEBUG) steps the bar
  through its five sizes 6 s apart; shot from outside (`<work>/dock-sizes-sim.zsh`, `<work>/dock-column/sizes-*.png`,
  matched to the app's log by time): at half size the bar spanned x 1428–2043 of the picture, at seven eighths
  1195–2275, both centred on 1735, as was its window bar. So a row that gains an orb widens evenly both ways and its
  window bar stays where it is; only a change of size, which changes its height, moves the window bar (down by half
  the growth). Not the column's "grows up from its bar", which was seen with `requestGeometryUpdate`.

- **The first UI test run (`<work>/uitest-vision-dock.zsh bar1`, 19 tests, 13 passed) found three defects in the bar:**
  - *An orb lost its place when its window came back.* The bar lists the windows put away first, then the open ones
    (`GlassOrbDockEveryWindow.windows`), so a window brought back moved to the end of the row, and went back into the
    bar there ("bravo, alpha" from "alpha, bravo"). Fix: `GlassOrbDockOrder.note` gives each orb a place as it
    first shows, after the rest, and the bar notes its orbs as they change (`GlassOrbDockModel.note`). The order is
    kept as a person's moves are. The Mac's dock builds its list the same way (`GlassMacOrbDock.swift:1133`) and,
    with its Show Every Window on, would do the same: not changed (Vision Pro only), to tell him.
  - *The end arrow stayed up with nothing past it.* The bar fits whole orbs, then is no narrower than 320; held to 400
    by the test, 290 became 320, and one arrow step (to the next orb's start) stopped 3.5 points short of the end.
    Fix: `GlassOrbDockRoom.step` goes on to the end when only the line's inset would be left past it, and
    `more(back:inset:)` shows an arrow only where part of an orb is hidden, not only glass.
  - The five-sizes test had left out the 320 minimum (two windows take 293 at half size): the test was wrong.
  - *The demo's carry did not move an orb:* passed once orbs kept their places (the carry ran while both windows were
    open, listed newest first, and moved the orb to where docking then put it anyway). Logging added where a carried
    orb is let go (`put`) and when the demo's carry finds an orb not laid out.
  - *After a relaunch, the last run's failure was said in the bar.* The bar carries every capability's bootstrap (so
    an orb can open a window with Connections put away in it), and the requests and the last run's windows go to
    whichever window's `TerminalConnectFlow` asks first. Up from launch now, the bar asked first: "Connection Failed"
    stood in the bar's window (the run's view hierarchy and screen recording, `<work>/uitest-vision-dock/bar2-att`),
    its orb took no pinch ("a pinch on its orb did not bring the window back"), and Connections, showing nothing, went
    back into the bar ("Connections went into the dock with a question on it", the alert at 23:16:00.878, back into
    the dock at 03.431). Beyond the tests, a password prompt for Connect in Connections could have opened in the bar.
    Fix: `glassCarriesOutRequestsWithoutConnections` (`GlassShellWindowRecovery.swift`) sets the Duo's request gate
    (`glassPageIsFocused`) on the bar's content to "no Connections window on screen" (`visibleWindowKeys` lacks
    `main`); `TerminalConnectFlow` reopens the last run's windows only through that gate, and again when a window
    gains it. On an iPhone Duo only the page in use reopens them now (both asked before; one took them).
  - On November 5 this relaunch test passed with the runner's tap "Computed hit point {-1, -1}": its pinch landed
    nowhere and the window came back by another way, so it proved less than it said.

## Validation
- Unit: `GlassOrbBarTests` (7) with `GlassOrbDockOrderTests` and `GlassOrbDockGeometryTests`: 29 tests passed. Each
  new test fails with its rule broken: the bar's measures (four mutations, earlier), `note` made to do nothing (both
  order tests), the step's end rule removed, and the arrow's inset threshold removed.
- visionOS simulator: the bar renders as a row at each size and its window takes its size (after the frame fix);
  growth is about the middle.
- A window wanting the person: the dock demo with `--demo-bell 1@25`, its first window's orb shot at 22 s and 30 s
  (`<work>/dock-column/belldock-*.png`): the ringing tab's dot lit, and the orb stands forward (larger, higher).
- UI tests (`GlassSessionOrbUITests`, `GlassOrbRelaunchUITests`, visionOS 27.2 simulator made per run,
  `<work>/uitest-vision-dock.zsh`, the app's log streamed beside): `bar1` 13 of 19; after the order, arrow and test
  fixes, `bar2` 4 of the 6 rerun; after the request gate, `bar3` 18 of 19, the carry test failing on a race of its
  demo (it carried 6 s after two orbs showed, which the bar of every window now does as windows open, before the test
  read the order: "moved" at 23:31:40.27, read at 41.2). The demo now carries 6 s after two windows are put away and
  the test waits for that too: `carry3` passed 3 of 3 (`-test-iterations 3`). Natural bites: the two relaunch tests
  failed without the gate and pass with it; the order test failed before `note` and passes with it.
- Release builds 0.4.705 for visionOS, iOS and macOS succeeded (`<work>/build-705.sh`). The Mac's install read back
  0.4.705 at 23:45 with the app running; no crash report; 53 build copies taken out of Launch Services.
- The full package suite then failed two `AcknowledgementsTests`: the scheme's pre-action had taken Mermaid 13.0.0
  (see D35's 2026-12-16 note). Fixed in `Tools/Mermaid/mermaid-licenses.py` (`--notices`), `update-mermaid.sh` (keeps
  the release's `THIRD_PARTY_NOTICES`), `generate-acknowledgements.py` (a notice is no npm package) and the tests (a
  notice test; DOMPurify listed only when the bundle carries it; the list's count instead of "more than 50"). The
  13.0.0 tarball verified against the registry and matches the tree's bundle; the updater, run from 12.4.1 in a scratch
  root, writes the same list and notices. Bites: a DOMPurify listed, the fmin notice dropped and the acknowledgements
  one short each failed their test. Mermaid 13 checked in the automation browser under the preview's policy and
  stylesheet (`<work>/mermaid13-check`): ten diagrams, light and dark, preview and fit view; a hostile label is text.
  The installed 0.4.705 builds carry Mermaid 13 but predate this fix: their Acknowledgements lack the eight notices
  until the next build.

- The headset: the detached `<work>/headset-crash-and-install.zsh 705 12` installed 0.4.705 at 00:58 on 2026-12-17
  (devicectl: "App installed"); the headset was out of reach when checked on the evening of 2026-12-17, so the
  version is not read back. Its
  crash list, copied at the same time, has no Glass Power Tools crash since October. A JetsamEvent at 23:55 on
  2026-12-16, before the install, names Glass Power Tools the largest process: 2.4 GB resident while suspended
  (lifetime peak 2.85 GB, 1,333 memory regions); the system killed only `assetsd` then. Not investigated.

## Connections alone, and staying open (2026-12-18, 0.4.707)
- **Asked:** his picture of the bar holding only Connections, "This is messy": a dark glass square round a small
  Connections button whose name was cut to "Connecti…", and a second label, "Open Connections", under it. Asked how it
  should look, he chose "Orb, no panel (Recommended)".
- **Built:** `GlassOrbDock.swift`: Connections drawn at full size and scaled as a whole with the bar, its name with it
  (given the bar's scale, its circle shrank and its name didn't); `GlassOrbDockLook(bare:)` paints the bar's glass in a
  background and fades it out while no window is in the bar. `GlassConnectionsOrb.swift`: the `.help("Open
  Connections")` that drew the second label is gone. `--demo-connections-looked-at` (`App/GlassDemoMode.swift`) for the
  picture of its name shown.
- **Found by the UI tests and fixed:** with the dock on, a terminal from the last run that couldn't reconnect said so
  on Connections 0.3–0.8 s after Connections had gone into the dock, which took the message with it ("the terminal's
  failure was not said"). `GlassOrbDockModel.lastRunCameBack(saying:)` records that the reopening has
  something to say (`TerminalConnectFlow.reopenWorkgroupsFromLastRun`), and the idle watcher
  (`GlassConnectionsIdleWatcher.comeBackAsLeft`) then leaves Connections open.
- **The carry test's one failure in five was the test's.** `testAnOrbCarriedOntoAnotherTakesItsPlace` sorted orbs by
  (minY, minX); an orb still settling from its wobble stood a hundredth of a point higher (59.2399 against 59.25) and
  came first, so the order read before or after the carry could be wrong (its message: names `[bravo, alpha]` with
  bravo's frame at x 287 and alpha's at 137). The app's log showed every carry landing and the bar drawing the new order
  (`carried … to .on(0) … now …`, `bar draws …`, logging added for this), and the screen recording showed the orbs
  swap. Two app-side theories (a layout-changed accessibility notification; VoiceOver's order set after the slide) were
  tried and taken out: the first still failed, and the frames showed the second's premise wrong. The test now reads
  the order along the bar's line (by midX).
- **Validation:** `bare1` (all 19 dock UI tests, before the fixes): 17 passed, the Connections and carry tests failed.
  `twofix1` (both, three iterations each): 3 of 3 each, the app logging "stays open: it says what failed". The carry
  test by (minY, minX): `carry10` failed on its 5th run, `carry12` on its 5th, `carry20ax` (the notification) on its
  2nd, `carry20sort` on its 5th. Reading along the line, `carry20line`: 20 of 20.
- All 19 dock UI tests from the snapshot (`dock707all`, 22:07–22:22): 19 passed.
- Release builds 0.4.707 for visionOS, iOS and macOS from that snapshot succeeded (`<work>/build-707.sh`, changed not to
  re-take it: the tree has 0.4.708's Focus effects since). The Mac's install read back 0.4.707 at 22:27 with the app
  running; no crash report; 54 build copies taken out of Launch Services (the 108 "failures" are extensions inside
  them, gone with their app). The headset installed and read back 0.4.707 at 22:27. The Duo was not reachable for 20
  minutes; that install was stopped for 0.4.708, which carries the same.
- The full package suite then found `GlassWindowShapeTests` holding the dock's old frame line (`{ content }`); the
  frame is now a background (`{ Color.clear }`), and the test's record says so (fixed in 0.4.708's tree).
- **Not yet:** his look.

## Depth only for needs you; Connections an orb's size (2026-12-19, 0.4.711)
- **His words, from the headset:** "I want to look at the dock on visionOS. IT looks great, but I don't see a
  patter in the use of depth. The Connection icon is siginificantly smaller than the orb for a machine?", with a
  photo (one terminal window's orb, its ring of agent dots, Connections at its left). Then, to my proposal: "yes,
  depth only for needs you, Connections same size". D119 amended.
- **What depth was:** each orb `depth(of:)` = 5 points a step from the line's end; each opening dot 12 + 4 × its
  standing off its orb; wanting 48 × the bar's scale; the end arrows in front of all; Connections flat. Connections at
  `connectionsScale` 0.75 (84 points against a window orb's 112, then the bar's scale).
- **Tried in the visionOS 27.2 simulator** (`<work>/dock-depth/dock-depth-sim.zsh`, the dock demo alone, with
  `--demo-orb-names`): everything flat with `zIndex` for order: the capsules went clear (the orb showed through an open
  name) and a later dot covered an earlier one's name. Dots 2 points off, ordered by `zIndex`: glass right, order
  still wrong (each dot a layer of its own, as on 2026-10-26). Dots 2 to 3 points off by where they lie: right. Orbs
  then step 1.5 points (more than a ring's 1-point span) so a name over the next orb's dots stays over them.
  visionOS 27.3 SDK: `HoverEffectContent` offers `offset(x:y:)` only, so no look can lift a name.
- **Built:** `GlassOrbRing.lift`/`onOrb`/`orderSpan`, `GlassOrbBar.standOff`/`step`, `connectionsWidth` = 184;
  arrows `standOff(steps: count + 2)`. Help and release notes updated.
- **Validation:** `GlassOrbBarTests` (new: depth only for needs you, Connections an orb, and the sizes worked out
  again); five breaks each caught (Connections at three quarters, dots flat, no order in a ring, steps no more than
  a ring's span, the old 5-point staircase), restored passes; GlassShell 518 pass. Pictures before and after
  (`<work>/dock-depth/dock-0.4.711.png`, sent to him). A crab dimmer in one run measured as the agent's pulse: the
  same build bright in the next run. Not seen: the headset (away from home).

## Status
Committed and pushed 2026-12-17 at his "yes, commit plan limits, etc.!", with 0.4.702–0.4.704 and Mermaid 13.0.0. Not
released. 0.4.707's changes (above) are uncommitted. He was told "moves forward" was built as standing forward in depth, not reordering, and about the Mac
dock's order loss with Show Every Window on (not changed).
