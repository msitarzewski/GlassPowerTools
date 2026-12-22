# Vision Pro: the Keys button turns green where typing goes (2026-12-19, 0.4.713)

**Owner:** the coordinating agent. **Ask (the owner, on the headset):** "Sometime the keyboard still
doesn't focus and I end up thrash pinching to get it to work. That puts this ridiculous Paste/Select/Select all menu
up that doesn't go away until I click pinch again. The simple solution is to show me when the keyboard is focused so I
don't have to thrash."
**His choices** (asked with three looks and the pinch menu): "Given that I'm usually typing in the bottom, the title
isn't as useful as you'd think. I also think this is less about focus in Glass than it is a less than ideal keyboard
focus UX pattern in visionOS. So dimming other GPT windows is fine, a better solution might just be filling the
keyboard tools icon green?" The pinch menu: "Keep it". D123.

## What was found
- **The menu:** SwiftTerm's `singleTap` (`Packages/SwiftTerm/Sources/SwiftTerm/iOS/iOSTerminalView.swift:1009`): on a
  terminal already holding the keys, a pinch within 4 columns and 2 rows of the cursor calls `showContextMenu`
  (UIMenuController: Paste, Select, Select All); the next pinch hides it. Thrash-pinching at the prompt lands there.
  Kept, at his word.
- **The cursor already says it, where it shows:** SwiftTerm draws it hollow when the terminal isn't the first
  responder (`iOSCaretView.swift:151`). Claude Code and other full-screen programs hide the terminal's cursor.
- **Which window gets the keys is known after all.** 2026-11-03 (`2026-11/2026-11-03_vision-keyboard-bar.md`) said no
  API names it, from `UIWindow.h` (key per scene). The headset's own file says visionOS moves the key window between
  the app's windows: `<work>/vp-crash-694/screen-sharing.1.log` (2026-12-06) has "window became key" from a window of
  2 terminals at 19:01:44, 19:04:52 and 19:09:08, and from one of 6 at 19:01:46, 19:02:27, 19:09:17 and 19:10:07,
  as he moved between them. The visionOS 27.3 SDK has no newer API for it (UIKit headers searched).
- What isn't known: whether visionOS resigns our key window when he moves to another app's. The terminal now notes
  "window resigned key holding=" in the file, so the next copy says.

## Built
- `TerminalKeyboardFocus` (GlassTerminalEmulator, new `TerminalKeyboardFocus.swift`): the window made key last (until
  it resigns) and each window's first-responder terminal; the holder is the key window's. A key arriving at a terminal
  sets both. `TerminalKeyboardHolder.shared` (`@Observable`) keeps it; `watchKeyWindows()` follows
  `UIWindow.didBecomeKey`/`didResignKey` for every window from the first terminal on (visionOS).
- `ReviewingTerminalView` (`SwiftTermHostView.swift`, visionOS): taking the keys, giving them up, leaving a window and
  `pressesBegan` tell the holder, by its host model and window.
- `TerminalKeysMenu`: with `keyboardOwner` (the window's terminal in front, Vision Pro's bar only), the icon is
  `keyboard.badge.ellipsis.fill` in green while that terminal holds the keys; VoiceOver hears "Typing goes here".
- Help: `site/help/terminal-sessions.md`. Release notes 0.4.713.

## Validation
- `TerminalKeyboardFocusTests` (8): pass. Breaks, each restored: the holder ignoring the key window (7 issues), a
  resign doing nothing (3), giving up clearing any terminal (2), a moved terminal left in its old window (1), a key
  not naming its window (1), the holder changed in place so every Keys button redraws (1). A seventh, dropping the
  "only if changed" check, passed: Observation already skips an equal value; the check was removed.
- GlassTerminalTests whole: 1,700 pass (macOS).
- visionOS 27.2 simulator: `GlassTerminalOrnamentUITests.testKeysSayWhereTypingGoes` (`<work>/kb-green/ui-keys.zsh`,
  `terminal-tabs`): pinch the grid, wait for the Keys button's value "Typing goes here".
  - **First run failed** (`green.log`): nothing after the pinch. UIKit's own log (category KeyWindow) said why: "Key
    window API is scene-level: YES", "default evaluation strategy for UIUserInterfaceIdiomVision to LastOneWins".
    Every window is key in its own scene (both demo windows became key at launch, 15:53:16.759 and 17.631), and one
    is the *application* key window, the last to become key ("Window did become application key ... Window resigning
    application key"). The keyboard follows that one. Nothing public reads it (`UIApplication.keyWindow` is
    unavailable on visionOS), but each window's "requested to become key" posts `UIWindow.didBecomeKey`, so the last
    of those is it. The watch had begun with the first terminal, after both, and its fallback (exactly one key window)
    found two. Fixed: `glassTerminalFollowKeyWindows()` from the app's `init` (`App/GlassPowerToolsApp.swift`).
  - **Then passes** (`green2.log`, 26 s): before the pinch the value was empty, after it "Typing goes here". Frames
    from outside (`green2-shot-6`…`11`, `green2-bars.png`): the Keys icon plain in 6 and 7, filled and green from 8
    on; nothing else in the bar changes. Sent to him: `keys-green-0.4.713.png`.
  - **Bites:** the window not passing its terminal to Keys (`greenbite.log`): fails at 120 s, value empty; restored.
    The first run's failure is the launch watch's.
- **The whole ornament class then found a defect it made** (`ornament-all.log`): `testKeysAreInTheBar` failed, "the
  bar is gone after a key". Choosing Escape from Keys made the bar's own window key (UIKit: "Window became key in
  scene: _MRUIPlatterOrnamentBackingWindow"); every Keys button read all of `focus`, so each redrew as the menu
  closed, and visionOS took Keys out of the bar. Alone, twice: fails as built (`keysbar-now`), passes with the button
  reading nothing (`keysbar-unwired`). **Fixed:** only `holder` is observed (`focus` is `@ObservationIgnored`), and
  the label is one `Label` whose symbol and colour change. Breaks: the buttons reading all of `focus` again (single
  label kept) fails both menu tests (`keys-two-bite.log`); unit: the redraw check fails (1 issue), a holder never
  updated (3).
- **What the menu showed** (`keys-three`, UIKit's log): opening Keys makes the bar's window the application key
  window and the terminal's window posts "resigned key" (so the button is plain while a bar menu is open; that
  keys go to the menu then is read from UIKit's log, not typed and seen); choosing Escape gives key back to the
  terminal's window ("became key holding=true") and the button is green again. New test
  `testKeysStaysInTheBarAfterAKeyWhileGreen`: Keys stays and is green again; passes, fails with the old observation.
- **0.4.713** was built before this and installed only on the Mac (where Keys has no owner, so nothing changed); its
  device installer was stopped before any device was reachable. 0.4.714 carries the fix.

## Status
Committed `65757dfe` (pushed 2026-12-21). On the headset since 0.4.716 (installed 2026-12-19 19:34). **The owner's look
(2026-12-20, on the headset):** "That green keyboard is amazing."
- **0.4.714 checks** (2026-12-19): the whole `GlassTerminalOrnamentUITests` class on the visionOS 27.2 simulator,
  15 of 15 pass (`ornament-all2.log`), the two Keys tests among them; `GlassTerminalTests` on macOS, 1,700 pass;
  Release builds for visionOS, iOS and macOS succeeded (714 each). Device installer started; the Mac keeps 0.4.713
  (no change there) while the owner works on it from the headset.

## 0.4.717 — a pinch takes the keys (2026-12-20)

- **Asked** (the owner, on the headset): "the keyboard indicator looks great but it doesn't actually light up until I
  type in a window - which is what started the whole feature." Offered: a pinch on a terminal the keys don't go to
  asks visionOS for them. His word: "On pinch is a great sub."
- **Why the button waited for a key.** Each window keeps its own first responder. SwiftTerm's tap asks a terminal to
  become first responder only when it isn't one (`Packages/SwiftTerm/Sources/SwiftTerm/iOS/iOSTerminalView.swift`,
  `singleTap`), so a pinch on a terminal used before asked for nothing; the holder learned of it only when a key
  arrived (`pressesBegan` → `keyArrived`). In the visionOS 27.2 simulator UIKit's KeyWindow log showed each window
  becoming key once, as it opened, and no pinch moving it.
- **Changed.** `TerminalPinchForKeys` (`Sources/GlassTerminalEmulator/TerminalKeyboardFocus.swift`): whether a pinch
  only takes the keys; once, so a window that can't be given them never keeps every pinch. `ReviewingTerminalView`
  (`SwiftTermHostView.swift`): `gestureRecognizerShouldBegin` stops SwiftTerm's single tap when `pinchTakesTheKeys()`
  says so; that records the terminal as its window's (or becomes first responder), clears a selection, and calls
  `window.makeKey()`. `windowBecameKey` records its first-responder terminal. `pressesBegan` notes a key that
  arrives where the keys weren't known to go (`key=` its window's key state), for the headset's file.
- **Checks.** `TerminalKeyboardFocusTests` 10 of 10 (two new). Four breaks of `TerminalPinchForKeys` (always asks,
  never asks, holding doesn't reset, asking not remembered) each failed a new test (`<work>/kb-green/pinch-breaks.zsh`).
  `GlassTerminalTests` 1,732 pass. Simulator (visionOS 27.2): `GlassTerminalOrnamentUITests` 15 of 15 and
  `GlassTerminalSelectionUITests` 8 of 8 (`pinch-classes.log`); the log shows "pinch takes the keys" six times in them.
- **Not proven: across two windows.** The runner's tap on an element in a second window lands in the front window
  (`grids.element(boundBy: 1)` reached the first terminal: `tap1 ended at=20,65 ... first=true`), so the test written
  for it (`testKeysFollowAPinchBackToAWindowUsedBefore`) could not pinch the second window and was deleted. Also
  unseen: whether `makeKey()` moves the application key window from a window already key in its own scene; in the
  simulator it changed nothing there. The headset's file decides: "pinch takes the keys", "window became key" and
  "key arrived where the keys weren't known to go" lines in order.
- **The headset's file before the fix** (0.4.716, 2026-12-19 22:29 to 2026-12-20 18:11, copied 13:15): unlike the
  simulator, windows become key at pinches there (1,047 "window became key" lines, often in the second of a
  `tap1 ended`; a window's tabs each note it, 13 or 14 at once). Some pinches took the keys with no key-window change
  (22:37:14, 22:39:17), and some made a window key whose terminal already held its keys (`holding=true`, 22:33:20),
  which 0.4.716 recorded only when a key arrived. Its lines carry no window or terminal id, so they can't be paired;
  0.4.717's "key arrived where the keys weren't known to go" line counts the misses directly.
- **Installed** 0.4.717 on the Mac 12:57 (read back; tmux server kept; no crash report) and the headset when it came
  within reach, 13:15 (read back 0.4.717; its one crash report is 2026-12-19 11:26, known). The Duo 13:32 (read back
  0.4.717; its crash reports 2026-12-14, 12-15 and 12-18, all before, none new).
- **Committed** with the documentation sweep as `c0a4809d` at his word ("go ahead", 2026-12-20); pushed 2026-12-21.
