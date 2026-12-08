# The iPhone's tab list as the sidebar's rows (0.4.693)

- **Asked (the owner, 2026-12-05, with a picture of the iPhone's tab menu: seven tabs, flat):** "this needs the
  heirarchical view like the sidebar/ tabs". Asked how (the menu can't indent or draw lines); he chose the sidebar's own
  rows over a grouped or submenu'd system menu, with a row's hold for its menu.
- **Authorization:** the change, local; builds installed on his devices as usual. Nothing committed.
- **State:** built and verified on the iPhone and Duo simulators. Release 0.4.693 built for iOS and visionOS, and
  compiled for macOS. Installed on his Duo (18:34; reads back 0.4.693 693; no app crash or jetsam report). The
  Vision Pro was unreachable for the two hours after the build; a watcher installs it when it appears (up to twelve
  hours). He has since traded his iPhone for the Duo, so a plain iPhone is simulators only. Uncommitted.

## What was there

`VisionTerminalWorkgroupView.compactSessionSwitcher` (iPhone, and the Duo's compact pages): a `Menu` holding a
`Picker` of the window's tabs, one flat list with an icon each (what it wants, else its agent, else a dot), then the
shown tab's menu. Vision Pro's sidebar (`VisionTerminalSidebarRow`) and the Mac's tab sidebar set a driver's workers in
under it with the tree's lines (`GlassAgentTreeBranch`, from `TerminalSession.driver(in:)`); the iPhone had no tree.

## What changed

- **The name opens a popover of the sidebar's rows** (`phoneTabList`): `VisionTerminalSidebarRow`, now built for iOS
  too (with `VisionTerminalStatus`), each worker set in under its driver with the lines, where it is under its name,
  the attention bar; the shown tab tinted as in the sidebar. Named as the switcher names tabs (`switcherPosition`:
  "Terminal N · server" with no name of its own), so a row reads as the title. As tall as its rows up to 560 points,
  then it scrolls, opening on the shown tab; as wide as the bar allows, up to 380. `.presentationCompactAdaptation
  (.popover)`.
- **A tap on a row shows that tab; a hold offers its menu** (`tabActions`), and choosing closes the list. `tabActions`
  and `renameActions` take a `run` closure for that; elsewhere it runs the action as before.
- **Holding the name** still offers the shown tab's menu: the title stays a `Menu`, its tap now `primaryAction`, so it
  looks as before.
- **The popover in the terminal's light or dark** (`preferredColorScheme(themeColorScheme)` inside it): without it the
  list drew light over a dark terminal (the system's look), unlike the title.
- **VoiceOver names a worker's agent** ("worker of …") in the list and in the Vision Pro sidebar, which showed it only
  by the indent.

## Validation

| Check | Result |
|---|---|
| `TerminalTabListUITests` (new): agent-tree demo, four rows in order, the two workers "worker of" the driver, the others not; a tap shows the tab and closes the list; the name held offers Get Info; a row's Copy tmux Session Name closes the list; Rename Tab… on a worker renames that worker, not the tab on screen | pass, iPhone 17 Pro and Duo simulators |
| `TerminalGetInfoUITests`, `TerminalMoveOnIPhoneUITests` (2), now through a row's hold; `ActiveAgentMarksUITests` (2) | pass, iPhone; Get Info also on the Duo |
| Pictures | iPhone: tree lines and indent, dark over the dark theme (light before the fix); the Duo's terminal page filmed with the list open |
| Breaks caught | no drivers → the worker asserts fail; the name's tap opening nothing → the list test fails; a row's action leaving the list open → the Copy assert fails. Files restored from a saved copy, no MUTATION left |
| Not needed, removed | running a row's action only after the list closed: a sheet (Get Info) and an alert (Rename) opened either way, as iOS closes the popover for them |

Not run: the Vision Pro sidebar in the simulator (its change is the accessibility value only; visionOS compiles in the
Release build); iPad (its regular width shows a tab bar, not this switcher).

## Found on the way, not changed

- Holding the name opens the system menu, which follows the phone's light or dark, not the terminal's (as the old
  menu did).

## With the keyboard up, the list scrolls to every tab (2026-12-07, 0.4.698)

- **Reported.** From his Duo, open, in landscape, keyboard up: "the tab switcher needs to scroll properly", with a
  picture of the list's first and last rows cut off at the popover's edges.
- **Cause.** The list's `ScrollView` was framed at a fixed height, its measured rows up to 560 points. With the keyboard
  up iOS fits the popover into less (323 points on the Duo's inner screen, 401 on the iPhone 17 Pro), and the list kept
  its 560, running past both of the popover's edges (on the Duo from 53 points above the screen's top to 507 down,
  behind the keyboard at 449): rows beyond the edges were cut off where no scrolling reached them.
- **Fix (`VisionTerminalWorkgroupView.phoneTabList`).** The same height as `.frame(idealHeight:maxHeight:)`
  (`tabListHeight(sessions:)`): the most the list asks for, not a size it keeps, so it takes the room the popover gets
  and scrolls in it. Unchanged where the room is enough. iOS only; the Mac and Vision Pro don't have this list.
- **Demo.** `--demo-open many-tabs` (`GlassDemoMode`): twelve tabs, more than fit above a phone's keyboard.
- **Test.** `TerminalTabListUITests.testWithTheKeyboardUpTheTabListScrollsToEveryRow`: twelve tabs, keyboard up; the
  list inside its popover and the popover above the keyboard; dragged to the top, the first row whole in the part that
  shows (list ∩ popover); dragged to the bottom, the last row whole there; tapped, it closes the list and is the tab
  shown. Drags are measured from the popover element: on the Duo XCUITest's swipes refuse the popover's scroll view
  ("visible frame is empty"), and points measured from the app went to the outer display (display 0, at y −3.5, read
  from the run's synthesized-event attachments), so the first version's drags never reached the list.
- **Validation.** The fix passes on the Duo probe (open, landscape, 324 s) and the iPhone 17 Pro (380 s). With the
  fixed height, it fails every check on both: the list past the popover's edges, the first and last rows cut off (on
  the Duo the drags scrolled it, the last row stopping at 499 against a visible bottom of 382, as in his picture), and
  the tap not choosing Task 12. The two older tab list tests pass with the fix on the iPhone. The runner never sees
  the app idle with this popover over the keyboard (5 to 22 sixty-second waits a run); the app's CPU, sampled every
  10 s from 75 s in, was 0.0 to 0.6% apart from one 50% sample, so it is the runner's animation count, not work in the app (the same open question as the Duo note's
  never-idle section).

