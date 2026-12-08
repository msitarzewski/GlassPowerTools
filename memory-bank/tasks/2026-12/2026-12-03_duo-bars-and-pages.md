# 2026-12-03/04 — iPhone Duo: bars that hide stood like a laptop and with a keyboard; the pages' roles

**Owner:** the coordinating agent. **Authorization:** his asks below; local edits, tests, builds and device installs.
Nothing committed, pushed or released (the last release is 0.4.665; everything is uncommitted since d073e035).

## His asks (2026-12-03, on his new physical Duo)

- **A.** "After some time with Duo... the terminal top nav doesn't hide when idle for a few seconds. Nor does it on
  Desktop", then "This is half folded mode if that matters." Proposed: stood like a laptop, the bars hide after two
  seconds as with a hardware keyboard; a tap above the fold brings them back, the keys and trackpad below never do;
  the content takes the space once. His word: "Nice."
- **B.** "On the wide display, in single pane mode, and a hardware keyboard attached, hide the controls like above.
  Both portrait and landscape."
- **C.** "The landscape dual pane view is a mess. It shows two sidebars, essentially." His choice of three layouts:
  "Library + what you open" (D93 amended).
- **D.** "I tried to load a terminal on the right side but I couldn't scroll (wiht my finger) and the input didn't
  show... is was cut off. The nav did hide though, there."

## What changed

- **Laptop pose (A).** `GlassAutoHidingBars.applies(… standsLikeALaptop:)`: the bars hide stood like a laptop.
  `counts(_:foldTop:)`: only a touch above the fold counts (`GlassTouchObserver` reports where a touch began).
  `glassSessionTopBar`: the remote desktop's 40-point band floats over the remote screen and hides with the bars,
  so the remote screen keeps the full height from the window's top to the fold (`DesktopSessionView.picture`).
- **The terminal's grid while bars come and go, stood like a laptop.** iOS keeps 82 points along the top while a
  navigation bar shows in this pose and reports the status bar shown at 2 points; hidden, both are 0, and no trait
  names it. `readDeviceInsets` learns each window geometry's insets the first time the bars hide and keeps to them
  while they show (`insetsWithBarsHidden`). Before: 25 ↔ 20 rows at every show and hide.
- **iOS's vertical bar (B and the pages).** On the Duo, iOS keeps a column for the status bar and the bar's buttons
  along one side (`traitCollection.verticalBarEdge`, iOS 27.1). While the bars float, the content takes that side
  too. `GlassLibraryPages` ignores the container safe area horizontally and gives each side's inset to the page at
  that side (`safeAreaPadding`), so pages no longer shrink and grow with the column (a terminal re-gridding 42 ↔ 58
  columns on his Duo).
- **The pages' roles (C, D93 amended).** The second page beside the first shows what the library opens, or
  "nothing open" (`GlassShellLibraryPage`, `GlassOpenedPagePlaceholder`, `glassPageHoldsLibrary`). Requests go to
  the second page while it is empty, then over the library (`GlassPageFocus.pageForRequests`, unit-tested).
- **The terminal on the right page (D).** It was 850 × 1136 points in a 669-point window; it now fits its page. A
  finger scroll moved the rows (SwiftTerm `setViewYDisp`), but SwiftTerm doesn't tell its delegate, so the
  terminal's accessibility value kept the rows from before the scroll until the next output.
  `ReviewingTerminalView.accessibleRowsFollowScroll` reads it again when the top row changes (iOS and visionOS;
  not from inside `init`, where `getTerminal()` traps, which a first version did).
- **The band's controls after a hide (found 2026-12-04).** Back in the band tapped by the UI runner reached the
  remote screen once the band had hidden and come back. Bisected with temporary variants and logs. The glass, the
  tilt modifiers, `opacity`, `offset`, `allowsHitTesting` and `animation` were each ruled out. A finger at Back's
  centre always worked. The touch landed at Back's corner (23, 7), outside its 32-point circle, because an
  accessibility hit test at the centre found the remote screen: toggling `.accessibilityHidden` on a bar over a
  UIKit view lost it accessibility's z-order. Fixed in `GlassSessionBottomBar` with
  `.accessibilityElement(children: .contain)`. Applies to every bar that floats (the iPad's floating desktop status
  row of 2026-12-01 too).
- **Demo surfaces:** `terminal-history` (200 numbered lines); the pages demo no longer moves focus to the other page.
- **A unit test's timing fixed (2026-12-04).** `TerminalCommandSecretsTests.speed` failed in a full run during three
  Release builds (ratio 153 against 100). Reproduced with every core busy plus the full suite (106, 84; the suite
  alone 54–71). Cause: a 0.4 s filtering pass against a 6 ms reading pass, best of three each; the short window
  found quiet moments the long one couldn't. Now interleaved per 100 commands, summed, best of five: 32–66 in six
  stressed full runs; alone 64; one regex per call 81 (passes, as noted); a regex per rule 137 and a quadratic step
  404 fail.

## Tests

- `UITests/DuoPagesUITests.swift` (rewritten, 11 tests): one library and an empty second page; a terminal beside the
  library fits its page; with a keyboard its grid holds as the bars hide and show; a finger scrolls it back through
  200 lines (read from its accessibility value); a second session over the library; Use Both Pages; Swap Pages;
  Show on the Other Page; All Windows on the page in use and on the other; with a keyboard a terminal across both
  halves hides its bars and keeps its grid (B).
- `UITests/DuoDeckUITests.swift`: the remote screen's band hides over it, the screen unmoved, trackpad touches don't
  bring it back, a screen tap does, Back leaves (the runner's tap, which caught the accessibility defect); a
  terminal's bars hide stood like a laptop, its grid unchanged, keyboard taps below the fold never bring them back.
- `UITests/GlassAutoHidingBarsUITests.swift`: the tap is on the terminal (the window's middle is the fold on the
  open Duo), and the width check is against the terminal's page when there are two.
- Unit: `GlassAutoHidingBarsTests` (laptop rule, fold counting), `GlassLibraryPagesTests` (`pageForRequests`).

## Validation (2026-12-04, Duo probe simulator, iOS 27.2)

- **Pages suite:** 11/11 unfolded on its side (Open); 10/10 half open like a book (before the 11th was added).
- **Deck suite, laptop pose:** 6/8. `testATerminalsFoldBringsUpTheKeyboard` and
  `testTheSwitchTradesTheTrackpadForTheKeyboard` fail identically on a build of d073e035 (worktree
  `tmp/head-wt`): Device Hub's hardware keyboard is on, and only the owner can switch it off (memory
  `duo-simulator`).
- **Auto-hiding bars suite:** 3/3 unfolded on its side, 3/3 unfolded upright (one pane, B), 3/3 folded (outer
  display, E). Upright and folded, `testOnItsSideTheTerminalHasTheScreen` passed without turning (found 2026-12-04;
  it now skips there), so those were 2/2 that checked something.
- **Mutations, each failing its test:** pages routing off (2 tests), both pages a library, the pages' full width
  off (grid 58 vs 53), the laptop rule off (2 tests), learned insets off (25 ↔ 20 rows, before the fix), the band's
  grouping off (every earlier run), the accessibility refresh off (before the fix).
- **SwiftPM suite:** 4,009 tests, all passing after the timing test's fix (one failure before it, in a run beside
  three Release builds).
- **Builds:** iOS, visionOS and macOS Release 0.4.690 succeeded. **Installed and read back 0.4.690 (690)** on the
  Vision Pro, his iPhone and his Duo. The Mac keeps 0.4.689: nothing in 0.4.690 changes it.

## Both orientations (2026-12-04, his question: "The half open pose has two orientations... did you test both?")

Not before: half open, the pages suite ran on its side only (10 tests, before the 11th), the deck suite upright only, and
the bars suite in neither. Run since in all four turns half open (Device Hub's Rotate Right: 0 and 2 on its side, 1 and
3 upright), and the turns between them driven with a session open.

- **Turning with something open (fixed, `GlassLibraryPages`).** Laptop → book: the session stayed on the first page
  beside "Nothing Is Open Here", no library (a remote desktop, captured). Book → laptop: the library filled the window,
  the terminal out of sight (captured, both upright turns). Now `GlassPageFocus.cameSideBySide` trades the pages' roles
  and sides when only the library's page shows something, and `leftOnePage` shows the page with something open. The
  roles became `libraryPage`/`openedPage` on the focus; `pageForRequests` takes the library's page. Unit-tested
  (`pagesTrade`, `pageAlone`, `pageForRequests` traded); seen in the simulator with the `pages` log, one line a turn.
- **The status bar after turning to a laptop (fixed).** With the terminal's page shown and the library's waiting out
  of sight, iOS kept its status bar and 82 points along the top; the terminal learnt them as its hidden-bars insets:
  76×20 below them instead of 76×25 from the top. Each page has its own navigation stack, and iOS heeded the waiting
  one's say (the library's: shown). Now, with one page shown, both pages say what the shown page's screen says
  (`GlassStatusBarHiddenKey`, published by `glassAutoHidingBars`, the app's only say about the status bar besides the
  desktop's, which it carries); side by side each says its own. Ruled out on the way: hiding the waiting library's
  navigation bar changed nothing (76×20 still); dropping the waiting page fixed it but lost the library's state
  (selection, search, an Add Host form half filled), so it was not kept. The same turn on the two builds is the proof:
  76×20 and the status bar shown with each page's own say, 76×25 and hidden with the shown page's.
- **A loop on the way (fixed before it shipped).** Two pages were told from the size the safe area leaves, which the
  status bar moves (635 → 553, under 560): 49 changes of pages in 20 s, the app stopped and the change reverted. Now
  from the window's size, which also removed a one-page blip in every turn. Read from the code, not seen: the
  safe area's bottom includes the iPhone's keyboard, so on its side the pages now stay two with it up, where before a
  keyboard over 109 points tall would have folded them to one. Unchecked: Device Hub's hardware keyboard keeps the
  software one away in the simulator, and his Duo is the place to see it.
- **The column, turned the second way on its side (fixed, `readDeviceInsets`).** The iPhone rule from 2026-12-01 that
  sends the Home-button side's inset to the edge zeroed the Duo's vertical bar (orientation 3): the terminal and the
  remote desktop ran under Back and the bar's buttons. It now leaves the vertical bar's side alone. The no-keyboard
  bars test checks the text never runs under Back beside it; with the fix undone it failed ("text (499.7…947) runs
  under Back (884…)"), with it it passes.
- **Tests that didn't know the poses (fixed).** `testWithoutAKeyboardTheBarsStay` failed stood like a laptop, where the
  bars hide by design: it now skips there, naming the deck test that covers it. `testOnItsSideTheTerminalHasTheScreen`
  turned the phone with `XCUIDevice.orientation`, which doesn't turn the Duo simulator: it measured the upright terminal
  three times and passed; it now skips when the window didn't turn.
- **Tools.** The pose probe reaches Device Hub's window on any Space (remote-token lookup, as window switchers do), and
  `menu File "New Window"` brings back a closed one (its window was closed once during these runs, and was on another
  Space later). `<work>/duo/matrix.sh` runs every suite in every pose; `turn-check.zsh` makes the
  turns with a terminal open and judges them from the log (changes of pages per turn, the status bar, the grid).
- **Seen, not settled: the tab's picture below the fold.** Launched on its side one way (rotation 0) and turned to a
  laptop the first time (iOS's upside-down portrait), the deck's picture of the terminal in the top half is drawn
  squashed (about 0.63 of its width, 0.28 of its height) and stays so as it is drawn again each second. The terminal's
  view is the right size (661×435 points, logged); the snapshot (`drawHierarchy` of a Metal-drawn view) is not. Every
  other turn, the same orientation included, drew it right. Simulator only so far; to see on his Duo.

**Validation for 0.4.691 (2026-12-04, Duo probe simulator, iOS 27.2, the final Debug build):**

| Pose (Device Hub) | Bars | Pages | Deck |
|---|---|---|---|
| Half open on its side, rotation 2 | 3/3 | 11/11 | — |
| Half open on its side, rotation 0 | 3/3 | 11/11 | — |
| Stood like a laptop, rotation 1 | 1 passed, 2 skipped by design | — | 6/8 |
| Stood like a laptop, rotation 3 | 1 passed, 2 skipped by design | — | 6/8 |
| Open flat upright | 2 passed, 1 skipped (no turn) | — | — |
| Open flat on its side | 3/3 | 11/11 | — |
| Folded (outer display) | 2 passed, 1 skipped (no turn) | — | — |

- The deck's two failures are the hardware keyboard's, word for word as on d073e035 ("the switch put the keyboard
  away", "the trackpad gave the keyboard its room").
- Bars suite on the iPhone 17 Pro 3/3 and the iPad Air 13 2/2 (one iPhone-only skip), both iOS 26.5: the pages'
  say about the status bar wraps every iPhone's and iPad's library, so the keyboard path of 2026-12-01 was rerun.
- Turn check (`turn-check.zsh`, both phases): 12/12 on the fixed build. Each break fails its own checks: each page
  its own status-bar say, 4 (76×20, status bar shown, both laptop orientations); no trade, 3 (no library on the left,
  "Nothing Is Open Here" on the right); no `leftOnePage`, 4 (the library in front).
- Unit: `GlassLibraryPagesTests` 7 pass; never trading, one page always the focused, and requests ignoring the
  library's page each fail their test.
- The column fix: `testWithoutAKeyboardTheBarsStay` failed with it undone, passes with it.
- SwiftPM suite: 4,012 tests (0.4.690's 4,009 and today's 3), all pass.
- Release 0.4.691 built for iOS, visionOS and macOS; **installed on his iPhone and Duo, read back 0.4.691 (691)**.
  The Vision Pro keeps 0.4.690 and the Mac 0.4.689: nothing in 0.4.691 reaches them (the pages need an iPhone with
  two scenes, the column iOS's vertical bar).

## The terminal's first row off the top, stood like a laptop (2026-12-07, fixed)

- **Found** taking the site picture he asked for ("Lets show a 1/2 fold terminal view on iPhone Duo. LOVE this view"):
  with the keyboard up, two seconds after a terminal opened (the bars hiding), the whole terminal moved 17 points up
  and its first row went off the top of the screen. Its scroll and slide were untouched (the host view itself moved:
  y 10 at one second, -7 at four).
- **Cause (`GlassFoldDeck`).** The work's height was `min(frame.height, fold − frame.minY)`, with `frame` the stack's
  own. iOS's keyboard room begins 17 points above the fold (the room ends at 438.6, the fold at 455.5), so the stack
  was 438.6 high; as the bars hid it measured a moment taller, the work took 455.5 from that and kept it, the stack
  overflowed the room by 17, and the terminal's window, which places it at its foot, pushed it up.
- **Fix.** The work is as tall as the fold, keyboard or not, and the stack is placed from the top at the room's height
  (`.frame(minHeight: 0, maxHeight: .infinity, alignment: .top)` while there is a laptop fold; a minimum of zero, or a
  frame is never shorter than what it holds). Past the room's foot it runs on to the fold, where the keyboard's own
  frame begins. Tried first and dropped: the work fitted to the room (`maxHeight`): no cut, but 25 rows became 23
  each time the keyboard came up, a new size for tmux; the terminal ignoring the keyboard's safe area in this pose:
  no effect, since a parent had already made room (as the `duo-simulator` memory says of a child's
  `ignoresSafeArea(.keyboard)`). The database, editor and desktop use the same deck.
- **Tests (`DuoDeckUITests`).** `testATerminalsBarsHideStoodLikeALaptop` now checks the terminal's drawing starts in
  the window after the bars hide; `testATerminalsFoldBringsUpTheKeyboard` checks its grid is the same with the
  keyboard put away and brought back.
- **Validation (Duo probe simulator, iOS 27.2, laptop pose, the 0.4.695 tree).** The fix: both pass, and the whole
  deck suite 8/8 (with `testTheSwitchTradesTheTrackpadForTheKeyboard` and `testATerminalsFoldBringsUpTheKeyboard`,
  failing since 2026-11-03 for the simulated hardware keyboard, which is now off). Each test bites: the original fails
  the first (top at −7); the fitted work fails the second (25 rows down, 23 up); the fold's height without the top
  placement fails both (−23.7; 27 rows). Pictures: the monitor at the same place with the keyboard up and down (the
  highlighted row at 299 points both ways; 282 before).
- **The simulated hardware keyboard** (on since 2026-11-03) is off: `<work>/duo/hwkbd` calls
  CoreSimulator's own switch. Something during test runs turned it back on once; the test script switches it off
  before each run.
- Not run: the pages and auto-hiding bars suites (the change applies only with a laptop fold; elsewhere the new frame
  has no bounds); the Mac and Vision Pro don't build this code (`GlassFoldDeck` is `#if os(iOS)`).
- **0.4.696 on his Duo (his "yes, install it on the Duo"):** a Release build for iOS from this tree
  (`<work>/build-install-696.zsh`), signature verified, installed 14:02 and read back 0.4.696 (696). The
  Mac and the Vision Pro keep 0.4.695. Release notes: 0.4.696. His try in his hands is owed.

## The remote desktop below its band, stood like a laptop (2026-12-07, 0.4.697)

- **Asked.** On the laptop desktop picture, its top bar's ends cut by the screen's corners: "shoudl we do the same
  with this on? Bring the top down to the bottom of the curve? Or leave that?" Recommended bringing it down (a
  desktop's menus and close buttons are in its top corners; his 2026-11-03 "give the full width to the VM after the
  curve"; the band no longer covering the remote's top bar); his word: "Yep. Do it."
- **Change (`DesktopSessionView`).** With a laptop fold and floating bars, `picture` takes `.padding(.top, 40)`
  (`laptopBarHeight`), and the band (`glassSessionTopBar`) sits in that strip, hiding as before and leaving it black;
  where the bars stay (VoiceOver, Switch Control) the band is an inset above the screen as it was. The band's dark
  gradient (for legibility over the remote screen) is gone, over black now. From 2026-12-03 to now the screen ran up
  under the band to the window's top.
- **Found by the test, fixed (`GlassSessionBottomBar`, `GlassAutoHidingBars.swift`).** With the band off the remote
  screen, the runner's Back tap after a hide and show missed again (the 2026-12-04 defect). A temporary probe calling
  UIKit's `_accessibilityHitTest:withEvent:` at Back's centre found `_UISplitViewControllerAdaptiveColumnView` (the
  library kept under the session, `GlassSessionCover`'s ZStack, hidden by SwiftUI's `accessibilityHidden` only) or a
  `UILayoutContainerView`; Back itself before the first hide. So 2026-12-04's `.accessibilityElement(children:
  .contain)` held only while a UIKit view of the desktop's own was under the band. Ruled out: the gradient (no
  change), the cover marked `.isModal` (library still in the tree, hit test still behind). A tap at Back's centre
  always left the desktop. Fix: a floating bar is taken out of the tree while hidden (insertion/removal transition,
  opacity and 12-point offset as before) instead of kept with `accessibilityHidden` toggled; a bar newly shown never
  lost the hit test. Applies to every floating bar (terminal and editor bottom bars, the iPad desktop status row);
  `barFrames` is read only while shown. Not on Mac or visionOS (`overlay` is never set there).
- **Not fixed, recorded:** the library kept under a session on the Duo stays in the accessibility tree (its
  "All Connections" bar and rows), SwiftUI's `accessibilityHidden` not reaching its UIKit split view; W39's
  `accessibilityElementsHidden` on the UIKit host is the known way. Whether VoiceOver reaches it on the Duo is untested.
- **Test (`DuoDeckUITests`).** `testTheRemoteScreenHasTheTopHalfBelowItsHidingBand` (renamed from
  `…ItsBandHidingOverIt`): the screen 40 points down, full width; the band's controls above it, read in one snapshot
  (asked one by one, the band could hide part way); a tap brings the band first if it has already hidden (hidden, it
  is no longer in the tree).
- **Validation (Duo probe simulator, laptop pose).** The fix passes; without the bars change it fails at Back ("Back
  left the desktop"); with the desktop as it was, at 0 ≠ 40. Deck suite 8/8. `GlassAutoHidingBarsUITests`: Duo 1 pass
  2 skip (pose); iPhone 17 Pro 2 pass; iPad Air 11-inch (fresh boot) 2 pass. On the "Scale iPad 27.2" simulator both
  fail with or without the change: its app window is 407 × 581 (left in a small window) and the demo terminal never
  opens there. `DesktopOnIPhoneUITests` 1 and `EditorOnIPhoneUITests` 8 pass.
- **Open, intermittent:** `testTheSwitchTradesTheTrackpadForTheKeyboard` sometimes takes ~192 s instead of ~14 s: with
  the keyboard up on the desktop the runner never gets "animations complete" and waits 60 s per step. One run in three
  on each of today's and the earlier layout; it passes either way.
- **Pictures:** `duo-laptop-desktop-full-top` re-shot (band hidden, 8 s) and `duo-laptop-desktop-band-shown` (5.6 s)
  from the simulator build, framed, on the contact sheet for his choice.
- **0.4.697 on his Duo** (`<work>/build-install-697.zsh`): installed 15:11, read back 0.4.697 (697).
- **30 points (in the tree, not on a device).** His "Looks better, but feels like a lot of room up there", then "try
  30 and re-shoot it": the remote screen starts at `laptopScreenTop` (30), the band (`laptopBarHeight`, 40) over its
  top 10 points while it shows. The display's corner radius is 55 points (the Duo simulator's device profile,
  `capabilities.plist`, display "primary-1"): at 30 points down the corners take about 6 points from each end of a
  row, at 40 about 2. The terminal, by comparison, runs from the top with its first row 12 points down. The desktop test
  expects 30 and the band's controls within 40: it passes; at 40 it fails (40 ≠ 30); without the bars change it fails
  at Back.
- **Why 30 hardly shows in the picture.** The renderer (`DesktopMetalRenderer.swift:184`) and the input mapping
  (`RDPRemoteDisplayViewport.contentRect`, RDPKit) fit the remote picture and centre it in its area. The demo desktop
  is a fixed 16:9 picture (376 points tall at 669 wide) in an area that runs to about 455 points down, so half the
  spare height is black above it: the picture starts 55 points down at 30 and 59 at 40. A desktop that resizes to the
  window (`matchWindow`, on by default; Windows) fills the area and starts at 30. Proposed to him, waiting on his
  word: in this pose, put a desktop that doesn't fill its area at the top, with the spare black below by the hinge
  (renderer, touch and pointer mapping together, with a pointer-position test). 0.4.698 not installed meanwhile.
- **Never idle, investigated (open).** The runner counts UIKit view animations (`XCTAutomationSupport` swizzles
  `UIViewAnimationState animationDidStart:` / `animationDidStop:finished:`) and waits 60 s per step while one has
  started and not stopped. Stalls: the switch test about 1 in 3 to 1 in 4 alone, the terminal test 1 in 25 alone and
  once in the suite, where its 3-second look for the bars came 60 s after its tap, after they had shown and hidden
  again ("a tap on the terminal didn't bring the bars back"). Also seen on `band-original`, from before today's band
  changes. In a stall the main thread idles (sampled) and the only layers animating are UIKit's own infinite Liquid
  Glass match animations (the keyboard window's `CASDFElementLayer`; once a `_UILiquidLensView` punch-out, 93 × 28),
  with no delegate, present in runs that don't stall too. So the animation the runner waits on is on no window's
  layer, and the runner's tracker keeps no fields to read. Next, if he wants it: a diagnostic build logging every
  `UIViewAnimationState` start and stop, to name the one that never stops. Tools: `fold-fix/idlehunt2.zsh` (TEST=, AT=,
  STOP=, HUNT=), `anims.lldb`. Attaching lldb early in a run pauses the app for seconds and fails timing checks itself.
- **At the top (0.4.698), his "yes, put it at the top, keep 30".** Stood like a laptop with a remote picture,
  `picture` sizes the surface to the fitted picture (`pictureSize(in:)`, through the new
  `DesktopCoordinates.fittedSize(of:in:)`) and sets it at the top of the area, the spare black below by the hinge.
  Sizing the surface rather than moving what it draws keeps the renderer, the input mapping
  (`RDPRemoteDisplayViewport.contentRect`), the pointer overlay and the pan clamp agreeing, since each fits within the
  surface's bounds. Elsewhere (no fold, or no picture yet) the surface fills the area as before. The demo picture now
  runs 30.0 to 406.3 points down, full width (measured on the re-shot pictures, from 0).
- **Test.** The desktop test also asks that the screen be the picture's own height (width × 1080 / 1920, ±1): passes;
  with the picture centred (the 30-point tree before this) it fails, 382 ≠ 376.3. Its two frame comparisons allow half
  a point (`same(_:_:)`; equal frames differed in the 14th decimal). A pointer test (Direct Touch, a tap a fifth of the
  way down should put the pointer a fifth down the desktop) was written and deleted: it passed on the centred tree too,
  with or without the keyboard, since either way touches land where the picture is drawn, and the 1920 × 1080 demo
  leaves only 3 points of black to move. Deck suite 9/9 on this tree with it (the other 8 untouched by its removal); `DesktopOnIPhoneUITests` and
  `GlassAutoHidingBarsUITests` pass on the iPhone 17 Pro; macOS and visionOS build.
- **Still to ask him:** with the band shown, it covers the remote screen's top 10 points (Back over the demo's
  "Applications", the pill over part of its tray), the band 40 high with its controls about 4 to 36 points down.

## Not yet seen

- His Duo in his hands with 0.4.690: the laptop pose, the pages, the right-page terminal. Through his use of
  0.4.689 (2026-12-03 17:00 to 00:01): no crash report from the app; eight Jetsam reports, each a system process
  over its own limit, the app suspended in five of them (145–300 MB) and never the one killed.
- The iPad's floating desktop status row after a hide, with the grouping fix (same code path, not run on an iPad).
- Whether the page handle ("…") should hide with the bars across both halves (not asked).
