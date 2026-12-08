# iPhone and iPad: full screen with a hardware keyboard, the bars over it and hiding on their own (2026-12-01)

**Ask (the owner):** "I remember discussing the iOS version a while ago (I think?) and noting that when a keyboard is
attatched to auto-hide the interface elements for all of the modes after a couple of seconds. A tap or a mouse move
brings them back, overlay style. Is there record of that? Does a multifinger pinch show expose view? … We also need to
make the terminal et al take full screen with our interface overlayed on it."
**Status:** built 2026-12-01 (Debug, simulators); not committed, not on a device. Owner: this session.

## The record and the pinch (answered)
- **No record of the earlier ask.** Searched: the memory bank and `Documentation/` (auto-hide, hardware keyboard,
  keyboard attached, immersive, fade, idle), the sibling apps' notes, every message he typed in the Claude
  conversations kept for Glass Power Tools (since September), glassDT, glassdb and GlassReality, and every project's
  saved Claude memory (glas.sh's has no conversation kept, only memory). Nearest records:
  the Mac overview's controls that fade after 3 s idle (`MacOverviewIdlePolicy`, D96) and the Duo's desktop with no
  status bar or bar stood like a laptop (`../2026-11/2026-11-03_duo-desktop-top-half.md`).
- **Pinch:** Show All Windows opens by pinch on the **Mac only** (`GlassWindowPinchMonitor`, a trackpad magnify on
  terminal and desktop windows, `GlassShowAllWindows.swift:65-170`). iPhone and iPad have no pinch for it: hold the ⚡
  or pull down from a top bar's empty part (`GlassAllWindowsPane.swift`). On iPad a remote desktop's pinch zooms the
  remote picture (`DesktopMetalSurface.swift:198`); SwiftTerm's iOS view has no pinch.

## Built
- **`GlassAutoHidingBars`** (`Sources/GlassShell/GlassAutoHidingBars.swift`, new), applied per screen with
  `.glassAutoHidingBars()`:
  - Applies only while `GlassSystemKeyboard.shared.hardwareKeyboardConnected` (GameController) and never with
    VoiceOver or Switch Control.
  - The content takes the whole window (`ignoresSafeArea(.container, [.top, .bottom])`) kept clear of the device's
    own insets only (`safeAreaPadding` from the window's safe area with the status bar hidden); the status bar stays
    hidden the whole time (shown, it moved the iPad's safe area and the content with it).
  - Navigation, tab and bottom toolbars hide after 2 s (`GlassIdlePolicy`, moved from the Mac overview's
    `MacOverviewIdlePolicy`, now a typealias) and come back over the content; the home indicator hides with them.
  - A watcher view adds to its window a touch observer (never recognizes, cancels or delays) and a hover recognizer:
    a tap or a pointer move brings the bars back; typing never does. Held while a finger is down, the pointer rests
    on a bar, or a sheet or another screen is in front; a hold never brings hidden bars back.
  - A remote desktop reveals only for a pointer at the top or bottom 24 pt (`Reveal.pointerAtEdge`): its pointer is
    the desktop's, and a click there counts as the pointer's. A finger's tap reveals everywhere.
  - `glassAutoHidingBarsInside()` for a tab view's tabs and a split view's columns: those containers inset their
    content for their own bars and take those bars' visibility from inside (an iPad terminal's floating tab bar
    stayed, and the terminal stayed under it, until this).
  - `glassSessionBottomBar` / `glassFloatingBottomBar`: a screen's own bottom bar, inset as before or floating over
    the content's foot and hiding with the bars.
  - `GlassScreenHidesBarsKey` / `glassScreenHidesBars`: a screen that hides its bars itself (the Duo desktop stood
    like a laptop) says so, because the outer modifier's status bar rule beat the screen's (measured: on the iPad the
    outer `statusBarHidden(true)` hid it over the desktop's inner `false`).
- **Terminal** (`VisionTerminalWorkgroupView`, `TerminalWindowView`): both iOS stacks; each iPad tab inside. The
  keyboard's accessory is withheld in this mode and its tools (Tools with the cursor pad, Keys) float as the Duo's
  laptop bar does (`laptopBar`). `SwiftTermHostModel.setKeyboardAccessoryWithheld` now keeps what was asked and
  applies it on attach: asked before the terminal's view existed, it did nothing (seen in the first iPad picture).
- **Remote desktop:** iPhone cover and iPad window (`desktopWindowBar`), `.pointerAtEdge`; the status row floats
  (rounded, over the picture's foot) and the accessory is withheld.
- **Database:** iPad split view (+ both columns) and both iPhone stack screens.
- **Editor:** iPad split view (+ both columns) and the iPhone folder and document screens; the status line floats;
  the accessory (one Hide Keyboard button) withheld.
- **Not covered:** Files (a sheet); the in-content strips (database and editor tab strips, breadcrumb, find bar) stay.
- **Tests' keyboard:** `--demo-hardware-keyboard on|off` (Debug); a UI test that doesn't say has none on iPhone and
  iPad, so suites written before keep their bars. With `on` the terminal also keeps the simulator's on-screen keyboard
  down, as a real one does (it took 23 rows in the first run).
- Test mark: `terminal-grid-<columns>x<rows>` now on iPhone and iPad too, on an element of its own.

## Build 0.4.673 (673), local (his "build to iPhone and iPad")
- Release, iOS, from the working tree (`<work>/build-ios-device.zsh 673`), the feature's strings found in the binary;
  installed on his iPhone 2026-12-01 and read back 0.4.673 (673). Release notes have 0.4.673.
- No iPad is paired with the Mac (`devicectl list devices`: iPhone, Vision Pro, Watch, HomePod): a watcher installs it
  on the first iPad that becomes reachable within 12 hours (`<work>/install-ipad-673.zsh`).
- Not on the Mac or the headset: nothing changed for them in this build except Mermaid 12.4.1.

## His first look on the iPhone (0.4.673), and 0.4.674
- **His words:** "look at glass-44 ... mac and iPhone with keyboard attached. iPhone doesn't show the input area, Mac
  does. Also the terminal on iPhone is not left to right edge to edge. Should be dynamic based on screen orientation."
- **glass-44, read-only from his tmux:** while the phone's control-mode client was attached (from 11:43:56, over
  SSH), the window was **108×4** (`window-size latest`, the phone the latest client); Codex's input line is the
  pane's last. Once the phone left, 113×46 with the Mac alone. So the phone told tmux four rows.
- **Not reproduced in the simulator:** a 17 Pro Max on its side with the keyboard flag gets 91×23 (98×23 after the
  fix below). The flag keeps the simulator's on-screen keyboard down; a real phone's keyboard state is the unknown.
  Four rows at 108 columns fits a nav bar, a software keyboard and the accessory all on screen, as if the keyboard
  mode wasn't on and the system keyboard was up; unconfirmed.
- **Edge to edge on its side (0.4.674):** `readDeviceInsets` keeps the side inset only on the camera's side, by
  `effectiveGeometry.interfaceOrientation` (`.landscapeRight` keeps the left, `.landscapeLeft` the right), and the
  content ignores all four container edges (`GlassDeviceInsetsOnly`). Test `testOnItsSideTheTerminalHasTheScreen`
  (both landscapes ≥ 15 rows; pictures show the margin on one side only, swapping).
- **Diagnostics on iPhone and iPad (0.4.674):** the app's diagnostics file
  (`Library/Caches/com.glasspowertools/Diagnostics/screen-sharing.log`, `devicectl device copy from`) now gets
  `bars` (mode and why, device insets, hidden/shown) and `terminal-layout` (grid, view, window, keyboard guide,
  responder, accessory; tmux sizes sent; keyboard frames). `--ui-testing-keep-diagnostics` keeps it under a UI-test
  run (Debug). Checked in the simulator; copied off his phone (before he opened 674: no new lines yet).
- 0.4.674 (674) Release on his iPhone, read back. The iPad watcher installs whatever `dd-ios-dev` holds: now 674.

## Validation
- Unit: `GlassAutoHidingBarsTests` 3 (applies, edge reveal, 2 s and holds); GlassShellTests 451 pass;
  `MacWorkspaceTests` idle test passes on the typealias. Bites: VoiceOver/Switch Control ignored, the delay at 3 s
  and the edge made exclusive each failed their test (all three at once, file restored and compared).
- UI (`GlassAutoHidingBarsUITests` 2) on iPhone 17 Pro, iPad Air 13" (full-screen apps) and iPad Pro 11" (windowed
  apps, a small window) simulators, iOS 27.2, each from a fresh install: hidden within 6 s, a tap brings them back,
  hidden again; one grid from the first frame on (41×44, 115×78, 62×52; without a keyboard 41×38, 115×65, 62×41);
  without a keyboard the bars stay. Bites: hiding disabled → "the bars were still there after six seconds"; the
  full-screen layout removed → a re-grid on every show and hide (iPhone 41×35 ↔ 41×38, iPad Air 115×69 ↔ 115×76),
  caught; in the small iPad window the bars don't move the content, so nothing there to catch.
- The start-up step: the window counts the status bar for its first frames (iPad Air: window 32 while the status bar
  already said hidden, and `isFullScreen` false on a full-screen iPad), which re-gridded 115×76 → 115×78 once; an
  iPad window the screen's size now takes 0. Measured with the `bars` log (`device insets …`, `terminal grid …`).
- Existing suites on the final build: iPhone (`DesktopOnIPhone`, `EditorOnIPhone`, `EditorKeyboard`,
  `GlassTerminalToolsIPhone`, `TerminalMoveOnIPhone`) all pass; iPad `DatabaseOnIPad` passes;
  `GlassTerminalScaleIPad` passes its text test, its resize test skips (needs windowed apps at full size).
  Traps met: on a full-screen-apps iPad, the app restores earlier windows on relaunch and the demo's terminal stays
  behind the library (every terminal UI test fails, the scale test too): uninstall first. The scale test's drag
  leaves the windowed iPad's window small.
- Desktop demo on iPad with a keyboard: bars and status row shown, then hidden; the picture's place unchanged; the
  status bar hidden over the desktop's own `statusBarHidden(false)` (why `glassScreenHidesBars` exists).
- Mac and visionOS builds succeed.
- The Mermaid bundle went 12.4.0 → 12.4.1 at the first iOS build (the scheme's pre-action, `Tools/Mermaid`), with
  its licences and the acknowledgements: not this task's change, in the working tree with it.
- **His Duo, half folded (2026-12-03, 0.4.689):** "the terminal top nav doesn't hide when idle ... Nor does it on
  Desktop". The diagnostics file copied off the Duo (`<work>/duo-diag-2204/`): all 47 `bars` decisions read
  "bars stay (hardware keyboard false …)", so the rule above never applied; stood like a laptop the keyboard is the
  on-screen one in the lower half. The terminal keeps its navigation bar and status bar over the top half (grid 82×22,
  view 661×352); the desktop hides the system bar there by design (D93) but its own 40-pt band (`laptopBar`: Back,
  name, Settings, Clipboard, ⚡) has no idle rule at all. A design gap, not a regression: proposed to him that the
  laptop pose count as a keyboard for this rule, a tap above the fold bringing the bars back.
- **Not checked:** a real hardware keyboard on a device; a pointer (the runner has none on iOS); the Duo stood like a
  laptop (needs the Simulator's posture controls); a menu left open past 2 s (a sheet holds the bars; a menu may
  not); an iPad window in windowed apps at full size (the 66→68 seen once there was before the start-up fix).

**2026-12-03/04, follow-up** (`2026-12-03_duo-bars-and-pages.md`): the laptop pose now counts as a keyboard for this
rule, a tap above the fold bringing the bars back, and the desktop's band floats and hides with them. A bar that
floats (`glassSessionBottomBar`, `glassFloatingBottomBar`, `glassSessionTopBar`) lost accessibility's hit test to the
UIKit view under it once hidden and shown again, so the UI runner's taps on its buttons reached the remote screen (a
finger at a button's centre always worked); grouped with `.accessibilityElement(children: .contain)`. The iPad's
floating status row shares the code path; it was checked only visually here and not rerun on an iPad since.
