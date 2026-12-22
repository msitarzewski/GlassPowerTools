# A phone shows one of a computer's displays at a time (0.4.723)

- **Asked (2026-12-21):** "fails... both screens showing at once.", with two pictures of a Mac's two displays side by
  side on the Duo, open on its side and stood like a laptop (0.4.722).
- **Authorization:** local fix, tests, builds and installs. Commit awaiting his word.

## Found

- The Duo's diagnostics file: the Mac's layout arrived (`displays=2`), and every `event=flow` line says `sending=all`.
  Nothing had asked for one display: a phone started with all of them, the only switch was Desktop Settings ▸ This
  Window ▸ Displays ▸ Show, and `clearRemoteState` forgot the choice at every connection.

## Changed

- `DesktopSessionModel.applyShownDisplay`: when the layout arrives, the desktop's own window goes to the display chosen
  for it (`DesktopWindowSettings.shownDisplay`, kept with the window's settings on this device); with none, a device
  that can't open a second window shows the main display. A window for each display keeps no choice: its own window
  starts on the main one, as before. iPad and Mac still start with every display.
- `DesktopShownDisplayPicker`, shared by Show and a new **Displays** button beside Settings, only on a phone and only
  with several displays; in the keyboard's Tools menu and the laptop pose's band too, which draw the same actions.
- The display shown is in the button's accessibility **label**: a toolbar drops the value of what is in it.

## Checked

- `DesktopDisplayWindowTests`: `aPhoneShowsOneDisplay`, `aWindowForEachDisplayKeepsNoChoice`; without
  `applyShownDisplay` the first fails, and `aWindowForEachDisplay`.
- `DesktopDisplaysOnIOSUITests` on the Duo open on its side, an iPhone and an iPad; the button in each phone run.
  The button in the laptop pose and in Tools was not run. Whole unit suite passes.
- **A test that proved less than it said:** `testTheKeyboardGoesToThePageTapped` (0.4.722) passed only with the
  simulator's hardware keyboard on. With the on-screen one the terminal slides up, and the test's tap landed above the
  screen. It now taps what shows and requires the on-screen keyboard: passes on the fix, fails on the code before it.

## Open

- His question the same day about accelerated dragging: Trackpad has it (`TrackpadPointerController`, up to 2.5 ×), but
  an open Duo's regular width defaults to Direct Touch. Asked whether Trackpad should be the Duo's default in every pose.
