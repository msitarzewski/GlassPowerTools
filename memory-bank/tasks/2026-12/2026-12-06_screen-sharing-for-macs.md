# A Mac's desktop: Screen Sharing, not Remote Desktop

**Date:** 2026-12-06 · **Owner:** Claude (this session) · **State:** QA done; Mac installed, Duo and Vision Pro waiting

## Ask

The owner, with a picture of a Mac's Sharing settings (Screen Sharing on, Administrators only, the VNC password off):
"why can't we use apple's sharing here?" His desktop for that Mac failed with "Unable to Connect … Check the
connection and try again." Told the cause and two fixes, he said "Yep, please, then install the latest build on all
devices."

## What was wrong (evidence)

- The Mac app's log (`/usr/bin/log`, subsystem `app.glassdt.rdp`): both attempts went out as **RDP** and ended
  `error=connect failed: connect failed: Connection refused`. A Mac serves no RDP.
- Screen Sharing with the Mac account is already supported: `RFBSecurityType.appleRemoteDesktop` (30) is chosen when
  a user name and password are saved (`Sources/VNCKit/VNCClient.swift:498-503`), and the form's protocol picker
  offers "Screen Sharing (VNC)" (`Sources/GlassDesktop/DesktopServiceFields.swift:33-41`).
- A new desktop starts as RDP (`Sources/GlassDesktop/DesktopServiceDraft.swift:73`), whatever the machine is.
- The failure said only "Check the connection and try again" (`DesktopFailurePresentation.swift`), hiding that the
  machine refused Remote Desktop.

## Plan

1. `RFBServerProbe` (VNCKit): connect to a host's port 5900, read the 12-byte greeting an RFB server sends first,
   send nothing, close. `RFB 003.889` is Apple's Screen Sharing (a Mac); any other valid 3.x greeting is VNC.
   Bounded by a short timeout.
2. A Remote Desktop attempt that fails reaching the server (RDPKit's "connect failed:" stage), before any desktop:
   probe 5900. If it answers, the failure says so in plain words with **Use Screen Sharing**, which saves the desktop
   as Screen Sharing on 5900 with the same account and password and connects again.
3. The add form: when the address is a Mac (the probe answers `003.889`) and the protocol was not chosen by hand,
   the form picks Screen Sharing and says why. Only a Mac; a Linux machine serving both stays as chosen.

## Changed

- New `Sources/VNCKit/RFBServerProbe.swift`; `GlassRDPSession.failedToReachServer` (`GlassRDPSession.swift`).
- `DesktopFailurePresentation.screenSharingInstead`, `DesktopSessionModel` (probe after a refused first attempt,
  `useScreenSharing()`), `DesktopAppModel.useScreenSharing(for:)` (protocol and port changed, a domain dropped with the
  saved password kept), `DesktopSessionView` (Use Screen Sharing in place of Reconnect/Enter Credentials).
- `DesktopServiceDraft` (probe while the address is typed, half a second after the last key; only a new desktop; a
  protocol chosen by hand stays), `DesktopServiceFields` (the picker goes through `chooseProtocol`, the Mac note).
- Tests: `Tests/VNCKitTests/ServerProbeTests.swift` (new), `GlassRDPTransportTests` (two),
  `SessionRegressionTests` suite "A Mac saved as Remote Desktop" (12), `UITests/DesktopScreenSharingUITests.swift`
  (new, iPhone simulator). `RELEASE-NOTES.md` 0.4.694.

## Validation

- **Unit tests passed:** the 19 new and changed tests (`swift test --filter
  'ScreenSharingInstead|ServerProbe|aServerThatAnswers|connectionFailureIsAnActual'`). The probe tests use a local
  listener sending a fixed greeting; one checks the client sent nothing.
- **Bite, three rounds, each restored and compared byte for byte afterwards:** every one of the 19 went red under at
  least one break. Breaks: `failedToReachServer` always true / always false; the greeting read `.mac` as `.vnc`; the
  session's probe replaced by nil; the probe's age/drop guard removed; `applyProbe` disabled; a chosen protocol left
  automatic; another VNC server treated as a Mac; an edited desktop treated as new; the domain branch skipped; the
  timeout raised to 600 s (`aSilentServerTimesOut` failed at the 60 s limit).
- **Whole suites passed:** GlassDesktopTests, VNCKitTests and GlassRDPTransportTests, 393 tests.
- **iPhone simulator (iOS 27.2), this Mac's own Screen Sharing at 127.0.0.1 standing in for a Mac:** the form found
  the Mac, picked Screen Sharing and showed the note; chosen by hand, Remote Desktop stayed. Saved as Remote Desktop
  and connected: refused, and the window said "This Mac Uses Screen Sharing" with Use Screen Sharing, Close and
  Technical Details (pictures checked). Use Screen Sharing not pressed in the test: it would sign in to this Mac.
- **Runner findings on the way (iPhone simulator):** the runner never calls the host page's Connect hittable (the
  shell's full-screen floating-bar window), so the test taps its position. The **first tap after Save is lost**: Save
  starts iOS's Save Password prompt (`SFPasswordSavingRemoteViewController`, requested three times), which the
  simulator fails to present ("Keyboard cannot present view controllers"); the second tap connects (app log: one RDP
  attempt, after the second tap). On a host seeded without the form, the first tap reached the app (a probe test,
  removed). Attributed to the simulator's prompt, **not proven**; not checked on a real phone, where the prompt shows.

- **Phone UI test bites:** passes as written; red at "the form did not say the machine is a Mac" with `applyProbe`
  off, and at "no Use Screen Sharing" with the session's probe nil; sources compared by checksum afterwards.

## Remaining

- Not tested anywhere: pressing **Use Screen Sharing** against a real Mac (it signs in with the saved account; the
  unit test covers the save and the VNC attempt with a fixture). His own iMac is the real check.
- The Mac app's form checked in the macOS VM (it found the Mac and picked Screen Sharing); its failure and the
  headset's form and failure not checked (the same views; built only).
- Whether a real phone loses the first tap after the Save Password prompt (simulator only, attributed, not proven).
