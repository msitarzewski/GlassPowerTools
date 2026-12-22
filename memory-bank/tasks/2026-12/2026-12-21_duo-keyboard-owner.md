# iPhone Duo: the keyboard under a desktop, a hang, and a lost Mac session (0.4.722)

- **Asked (2026-12-21):** "These are from the latest Duo build. It's a regression - the double keyboard/tools row is one
  example. The app crashed on device. Please have a look.", with two pictures of a Mac's displays on the Duo open on its side.
- **Authorization:** local fix, tests, builds and installs. Commit awaiting his word.

## What was wrong

1. **Two rows of controls.** The lower one was a terminal's keyboard bar (Tools spelled out in the middle; a desktop's
   has its tools at the trailing edge). The desktop was across both halves; the terminal waited on the other page
   (`GlassLibraryPages`), drawn at opacity 0 and still allowed the keys, so it kept them, and asked for them whenever the
   app came to the front. What was typed went to that terminal.
2. **The hang** (watchdog, 10 s, as the app went to the background; main thread in `DesktopMTKView.update` taking first
   responder inside SwiftUI's update). `update` took the keys at every update that found the desktop without them, so
   a desktop and a terminal could each take them from the other. **Not reproduced in the simulator**; what was
   reproduced is the tug: a tap on the terminal beside a desktop with its keyboard up never got the keys.
3. **The session lost.** The Duo's diagnostics file: twice that day Automatic went to Data Saver, the Mac's layout made
   the picture 6032 × 2707 → 4524 × 2030, and within 90 ms a rectangle outside the new size ended the session and
   had that Mac not asked for its displays again. The rectangle's own size wasn't logged; that it was one sent before
   the layout is inferred from the timing. It is logged now (`event=picture-before-layout`).

## Fix

- `glassWindowOutOfSight` is true on the Duo's waiting page and for what `glassSessionCover` covers in a page. A
  terminal (`terminalCanOwnFocus`), a desktop (`remoteInputEnabled`), the SQL editor and the code editor let go of the
  keys and don't take them while it is.
- `DesktopMTKView` takes the keys on the next turn, once for each request (`DesktopSessionModel.keyboardRequests`);
  another view taking them ends the request, so the status row comes back.
- `VNCClient`: after a layout that changed the size, a rectangle that fits only the size before is read whole and dropped
  (`RFBRectangleDecoder.discard`); outside both sizes it still ends the session.

## Checked

- `DuoPagesUITests`: `testATerminalOutOfSightNeverHasTheKeyboard`, `testTheKeyboardGoesToThePageTapped`: both fail on
  the code before (the hidden terminal kept the keyboard; the desktop took it back) and pass after, on the Duo
  simulator open on its side.
- `AppleDisplaysTests`: `pictureFromBeforeTheLayout`, `rectangleOutsideEverySize`.
- Regressions: all 15 Duo tests open on its side, the 8 stood like a laptop (two keyboard ones only with the simulator's
  hardware keyboard switched off again before the run; old and new code alike), 7 on an iPhone, and the whole unit suite.
  `pictureFromBeforeTheLayout` fails without its fix, with the error the Duo logged.
- 0.4.722 (Release, development signed) on the Mac 17:07 and the Duo 17:07, read back, no new crash report; the headset
  waiting to be reachable (`<work>/install-722-devices.zsh`).
