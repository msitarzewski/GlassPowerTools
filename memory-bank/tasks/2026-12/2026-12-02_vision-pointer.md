# Vision Pro: the pointer stuck in a window's title and toolbar (2026-12-02)

**Owner:** the coordinating agent. **Authorization:** the owner, 2026-12-02: "please fix the mouse interactions on Vision
Pro. The mouse cursor gets stuck in the window title and lower ornaments. Find out why, fix it, then look through the
whole app to see where else that can be fixed", and "install it on the headset when it's ready".

## What happened

- **0.4.682 (headset):** a clear surface around each plain window's content (`GlassSpatialPointerSurface`), on the
  guess that the pointer had nothing between the canvas and the ornaments to cross. The owner: "it still gets stuck in
  the title and ornaments. It seems like maybe it's being excluded from the main terminal." Its diagnostics file had no
  pointer lines: nothing said where the pointer went.
- **0.4.683 (headset):** `GlassPointerTrace` (GlassConnectionUI) writes, to the app's diagnostics file (category
  `pointer`), each window the pointer enters and leaves, which band of it (title, controls, sides, inside) and the view
  types under it; places and types only. Ornaments carry `glassPointerTraced(_:)` (title, tab sidebar).
- **The trace (his try, copied off the headset with `devicectl`):** the pointer reached the terminal and the
  ornaments, never the clear surface. visionOS moves the pointer only onto what it knows takes input (system glass,
  list rows, hover regions); a SwiftUI `Color.clear` with a content shape is the app's alone. The window's own glass
  (`GlassSpatialWindowGlass`) had `allowsHitTesting(false)`.
- **0.4.684 (headset):** the window's glass takes hit testing (`takesPointer`, on by default) and does nothing with it;
  the dock passes `pointerSurface: false`. The tab sidebar ornament takes a content shape; the refresh counts ornament
  takes none.

## Evidence from the simulator

`UITests/GlassPointerSurfaceUITests.swift` (visionOS) taps, through invisible marks, the bands between a terminal and
its window's edge, and reads how many taps the window's background took (counted in UI-testing runs only, which start
at full Glass). Probes painted at 100%, 1%, 0.5% and 0.2% in the leading band: the system delivers taps to a 0.2%
patch. Top and leading bands counted; the bottom band's tap did not (something else is under its mark: not yet
looked at). The runner can't move a pointer on visionOS, so whether the pointer crosses is the headset's to show.

## His try on 0.4.687 (2026-12-03, about 00:13 CST)

- The owner: "The mouse cursor appears to be fixed in Vision Pro." The headset's diagnostics file (copied with
  `devicectl` at 00:35) agrees. The pointer went from the title into the window's top band and on into the terminal.
  It went from the tab sidebar to the window's leading edge and into the terminal. Those are the paths that stuck in
  0.4.683.
- He asked whether the window type changed too. It didn't. Every window traced is the same kind as in 0.4.683 and
  0.4.686: a 1200×800 application-role `UIWindow` with a `UIHostingController` root. No scene or window style changed
  in this round. What did change is the glass behind each window: it now takes the pointer and taps, as a system
  window's glass does.

## Open

- ~~His word on 0.4.684~~ given on 0.4.687 (above). The trace can come out once the audit below is done.
- ~~Glass 0: no glass, so nothing for the pointer to cross.~~ **Done 2026-12-19 (0.4.710)**, his words that day: "the
  cursor is still trapped in the bottom ornaments. So incredibly frustrating. Like quit the app frustrating", "this
  is vision pro". His photo: a Screen Sharing window, the room crisp between the remote screen and its toolbar
  ornament, so no glass. `GlassSpatialWindowGlass` now paints its window's shape at 0.2% white
  (`pointerPaint = 0.002`) under the glass whenever it takes the pointer, at every strength; the dock still passes
  `pointerSurface: false`. **Test** `GlassPointerSurfaceUITests.testAtGlassZeroTheBandsAroundADesktopTakeInput`
  (`--demo-open desktop --demo-glass 0.9,0`, every window at Glass 0; taps the bottom then top band beside the
  desktop): without the paint, visionOS 27.2 simulator, surface 0 then 0, fails; with it, same simulator, 1 then 2,
  passes (`<work>/pointer-glass0/`, before.log, after27-run.txt). **Not shown:** the pointer itself crossing on
  the headset (the simulator taps; the system's pointer routing is the headset's to confirm), and that his
  window was at Glass 0 (the headset was unreachable all afternoon: its trace and preferences not read).
  - **His test on the headset, 0.4.709 (2026-12-19, late afternoon, before 0.4.710 reached it):** "With no glass
    (the slider) the cursor never enters the terminal window. I set it to 13% and it works perfectly." That is the
    0.4.684 code: glass that takes the pointer, none drawn at 0. Asked for the lowest that works (the slider settles
    1% on 0, so 2% is its lowest step): "2%. Users will have to deal. I'll verify", then "Verified. 2% works."
  - **0.4.712 (D122):** the paint is gone; where a window takes the pointer it draws at least 2% of its glass
    (`GlassWindowGlass.pointerGlass`, `drawn(_:takesPointer:)`), so at 0 it draws what he verified. The dock still
    draws none at 0. `GlassWindowGlassTests.pointerGlass`: passes; two breaks caught (the floor at 0: 4 issues; no
    floor in `drawn`: 3). `testAtGlassZeroTheBandsAroundADesktopTakeInput`, visionOS 27.2 simulator, paint gone:
    surface 1 then 2, passes (`<work>/pointer-glass0/floor.log`); with `pointerGlass` 0 (restored after): 0 then 0,
    fails (`floorbite.log`). So the taps land on the 2% glass. GlassShell 518 and GlassLayers 57 pass. 0.4.712
    Release built for visionOS, iOS and macOS; the Mac read back 0.4.712, no crash report. **Not yet:** 0.4.712 on the
    headset (`<work>/install-712-devices.zsh` waits six hours for it).
- The bottom band's miss in the UI test; the probes then come out of the test harness, and the test must pass and be
  shown to fail with the glass taking no input.
  - **What was under the bottom mark (2026-12-06, the run's screen recording):** the system's resize handle. The
    runner aimed where the mark is, (72, 783) in the 1200 × 800 window, mirroring the top tap's (72, 17) that
    counted (the synthesized events' archives), and the frames after it show the handle slide in under the window
    and settle on its bottom-leading corner: near a bottom corner the system takes the tap. The bottom mark now sits
    six bands in (about 204 points), clear of that corner and left of the toolbar ornament (about 280 points in).
  - The probes no longer paint in every UI-test run: only with `--ui-testing-pointer-probes`, which this test alone
    passes (the opaque patch showed as a white square in the site's pictures, 2026-12-06).
  - **Passes, and bites (2026-12-06, visionOS 27.2 simulators, the 0.4.695 tree):** the top, leading and bottom bands
    counted 1, 2, 3. A build whose glass and surface take no input (`pointerSurface` forced off in
    `glassSpatialWindowGlass(strength:pointerSurface:)`, as before 0.4.682; restored after its build) failed all three
    at 0, its probe still answering. About 14.5 minutes a run: the app never idles, so each tap waits out the runner's
    60-second idle timeout. Still open below: the probes leaving the harness, Glass 0, the app-wide audit.
- The app-wide audit: the schema diagram volume's ornament, the library's and the database's tab-bar ornaments; editor
  and Files windows are covered by the glass.
