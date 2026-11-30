# Touch and hold to copy on the iPhone and iPad (2026-11-29)

**Ask.** "Touch to copy is super finicky on iOS... taps don't regeister half the time. Sometimes when they do it
shows paste, not copy!"

**Owner:** this session. **Authorization:** the local change, tests and install; nothing committed or pushed.

## What was there (iOS and iPadOS)
- The terminal's gestures were SwiftTerm's own (`Packages/SwiftTerm/.../iOSTerminalView.swift`, `setupGestures`):
  a long press of 0.7 s that only opens `UIMenuController` at the press, and with nothing selected that menu is
  Select, Select All and Paste (`canPerformAction`: Copy only with a selection). A finger that moved 10 points
  first scrolled instead.
- Its double and triple taps go to a program that has the mouse as clicks (`allowMouseReporting &&
  mouseMode.sendButtonPress()`): in tmux (3.8 turns its mouse on) or Claude Code full screen, a double tap selected
  nothing.
- The headset had the same two failures and got its own hold-to-select on 2026-10-13/15 (`ReviewingTerminalView`,
  `#if os(visionOS)`): a hold selects the word, a drag grows it, letting go offers Copy (`UIEditMenuInteraction`);
  double and triple pinches always select; an end of the selection drags; a held link offers its actions.

## Change (uncommitted)
- `SwiftTermHostView.swift`, `ReviewingTerminalView`: the headset's selection is shared with iOS. The hold uses
  UIKit's own half second and 10 points there (the headset keeps 0.4 s and 60). SwiftTerm's long press and
  double and triple taps are off on both, as on the headset; its single tap waits for the double tap.
- On iOS selecting doesn't take the keyboard (`takeTheKeysForTheHeadset`): brought up, the keyboard shrinks the
  terminal, the program redraws at the new size and the selection goes with its text. A tap with the keyboard
  down clears a selection rather than bringing the keyboard up over it (`gestureRecognizerShouldBegin`).
- Shared now: the selection log (`terminal-selection`, places and states, never text), the feed's
  `isFeeding`/`noteFeedDropped`, which also dismisses the menu when output takes a selection away for good.
- A hold on empty cells (or only spaces) selects nothing and offers Paste and Select All, as Apple's text does on
  empty space; a double or triple tap there does nothing (`selectsNothing`, `showCopyMenuUnlessBlank`). It had
  selected the blank cells and offered a Copy of nothing (seen on the iPad simulator; the headset did the same).
  SwiftTerm's Select is left out of that menu (`editMenuInteraction`): it selects where SwiftTerm's own long press
  last opened its menu, which is nowhere now.
- Only SwiftTerm's own tap is stopped when it would bring the keyboard up over a selection (`tap.view === self`):
  UIKit asks the terminal about taps on the views around it too, and a first version cleared the selection on one
  of those, so SwiftTerm's tap, half a second later, found none and brought the keyboard up (the simulator's
  `terminal-selection` log). Not every run: a second filmed run had the taps the other way round.
- New DEBUG demo `--demo-open terminal-empty`: a prompt over an empty screen.
- Headset-only still: the trackpad drag and secondary click, hover Quick Look, the diagnostics file, the
  scroll-coast line, and selecting taking the keys.
- iPad trackpad: a double click now selects in the terminal, as on the headset, rather than going to a program
  that has the mouse; a single click and a drag are unchanged.

## Tests
- New `UITests/TerminalSelectionOnIPhoneUITests.swift` (iOS, `--demo-open terminal-tmux`, `-short`,
  `terminal-links`), run with `TerminalSwipeOnIPhoneUITests` by `<work>/uitest-iphone-selection.zsh` on a
  simulator made for the run.

## QA
- Before the change (iPhone 17 Pro simulator, iOS 27.2, made for the run): seven of the new tests failed, as he
  described. The hold's menu was Paste, Select, Select All, with nothing selected and the keyboard brought up; a
  double tap over the program with the mouse selected nothing; a held address offered no Copy Link. The swipe test
  passed.
- After (fresh simulators each run, iOS 27.2): iPhone 17 Pro, 13 of 13 (`TerminalSelectionOnIPhoneUITests` 10,
  `TerminalSwipeOnIPhoneUITests`, `TerminalPasteUITests` 2, whose Paste is reached by a hold); iPad Pro 13-inch
  (M5), 11 of 11 (selection and swipe). Copy tapped with the keyboard down reaches the terminal (the selection it
  copied clears); the clipboard is put back after (`UITestClipboard`).
- Each new check bites: the seven before the change; the tap-clears test's keyboard check against the unscoped
  stop (failed in the filmed run, passed in another: the order of the two taps varies); the empty-space test
  against `selectsNothing` always false ("a hold on empty space offered Copy").
- The first iPad run failed four: three were the test's aim (a wide screen ends a wrapped row before its middle,
  and the address lay higher), one the Copy of nothing above. The tests now try spots near a row's start a
  column apart.
- Vision Pro simulator (27.2), `GlassTerminalSelectionUITests`, after the sharing: 8 of 8; their 77–139 s
  durations match every earlier run of them (60 s idle waits in the headset runner).

- 0.4.664: macOS, iOS and visionOS Release builds succeeded; installed on the iPhone and Vision Pro (exit 0) and the
  Mac (running 0.4.664 from 14:54:07); no Glass crash reports.
- On his iPhone (0.4.664, same day): he selected a line of Claude Code's output in the terminal, copied it and
  pasted it elsewhere ("woot!!!"). Proven for that case; the iPad trackpad's double click is still untried on a
  device.

## State
DOCS. 0.4.664 installed on all three devices; copy proven on his iPhone. Not committed.
