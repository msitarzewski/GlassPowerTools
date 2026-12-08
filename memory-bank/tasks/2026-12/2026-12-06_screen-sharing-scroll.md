# Scrolling a Mac over Screen Sharing

**Date:** 2026-12-06 · **Owner:** Claude (this session) · **State:** D46 built (0.4.695), installing; his try on the headset is the check

## Ask

The owner, away from home: "Screen sharing works perfectly... well... good enough. pinch to scroll doens't work on the
mac", then "Desktop. I think we were working on this at one point... pinch scroll acts as a scroll? Did we not?", then
"Now that we have the iMac you can deploy to that and test the pinch to scroll, or no?"

Not his iMac: signing in to it takes his Mac account, checking it scrolled means seeing its screen, and there is no
install path to it. The throwaway macOS VM stood in as the Mac, signed in with its stock account.

## History found

- 2026-10-11 on the headset: a pinch-drag scrolls a Remote Desktop and not a Mac's. Apple's scroll message (0x17) was
  added then, with a log of the first five scrolls of each session; never checked against a real Mac (B-V3). D46
  (palm-up pinch-drag as a scroll on Vision Pro) is Proposed, not built (B-Q1).
- His Mac app's Screen Sharing log for today: one session, 16:43:20–16:43:42 UTC, connected (003.889, security 30,
  4480 x 2520), **no scroll recorded**.
- Saved Duo logs (2026-12-04): two-finger scrolls reached the session as Apple's scroll (`vnc-scroll apple=true`).

## Evidence

1. **Apple's scroll message moves a real Mac.** `GlassVNCProbe --apple --scroll apple|wheel` (new option) against the
   VM's own Screen Sharing (macOS 26.6.2, answered 3.889, the Mac lists 0x17), TextEdit holding a 3000-line file:
   20 × 30 points moved it from line 1 to line 47 (600 points at about 13 a line). RFB's wheel buttons, 20 clicks,
   moved it about one line. Pictures before and after each, taken in the VM.
2. **The Mac app's view passes a trackpad scroll on.** New `Tests/GlassDesktopTests/MacTrackpadScrollTests.swift`: the
   real `DesktopSessionView` in a window around a connected session with a picture; a precise trackpad scroll sent to
   the window over the picture reaches the session as −120 (12 points). Passes; red when `scrollWheel` returns early
   (restored, checksum identical). AppKit hands a scroll on only in a window on screen (an off-screen plain AppKit
   window dropped it too), so the test shows its window briefly.
3. **The real Mac app, end to end.** The VM's Debug build, signed in to the VM's own Screen Sharing
   (`--ui-testing-memory-credentials`, new, Debug only: the ad hoc build has no Keychain group, so the form's Add
   failed with "The password could not be saved in Keychain"), scrolled over the desktop window by the VM tool: the
   app's log recorded `vnc-scroll apple=true vertical=-300` and TextEdit scrolled. Only two of the ten scroll events
   went through the app; the Mac moved its own pointer onto TextEdit after the first (the session and the screen are
   the same machine), so the rest scrolled TextEdit directly. That loop is the self-connection, not the app.
4. On the way: on the Mac too, the form found the Mac and picked Screen Sharing by itself (0.4.694's change), and the
   connection took about 33 s of key exchange in the VM.

## What it means

On the Mac app, two fingers on the trackpad do scroll a Mac: proven in the VM, not on his iMac. His one session today
recorded no scroll attempt. So the failure he saw is most likely another device or gesture:

- **Duo:** two fingers scroll by the finger's travel in the phone's points, and the Mac's screen is shown several times
  smaller, so the Mac's content moves several times less than the finger (`DesktopMetalSurface.scrollGesture`:
  `delta * 10`, then 10 units a point in `GlassVNCSession.scroll`). A pinch that leaves the picture even slightly
  above 100% turns two fingers into moving the picture instead of scrolling. Both read as "scroll doesn't work".
  Neither is changed yet.
- **Vision Pro:** a pinch-and-drag is a mouse drag on a Mac (D46, not built).

## The headset (read 12:27, once it was reachable)

- His Vision Pro's Screen Sharing log (`screen-sharing.1.log`, copied with devicectl): a session to a Mac at
  17:20:40–17:23+ UTC (4112 x 2658, 003.889, scale 0.375). A trackpad paired to the headset (pointer lines over
  `DesktopMTKView`, scrolls with no touches) **did** reach the Mac as Apple's scroll (`vnc-scroll apple=true`, −3 to
  −42 points). His four pinches were touches (`kind=touch type=0`): on a Mac a pinch is a click or a mouse drag,
  never a scroll. That is "pinch to scroll doesn't work on the mac", and the 2026-10-11 report again; D46 is the
  unbuilt answer.
- **A Mac scrolls what the message names:** probe `--pointer-at 200 760 --scroll-at 1544 760` with TextEdit on the
  right half: it scrolled 600 points with the pointer left on the desktop, as it did with the pointer on TextEdit.
- **Five light hangs on the headset in 0.4.693** (11:19–12:08 local, "Blown CA Fence", 0.5–1.4 s each), each at a
  terminal moment in the same log (the app back in front, a terminal reconnecting, its tools bar drawn 12 times in
  2 s, windows becoming key, a window of 70 panes opening), none at the Screen Sharing session. Not symbolicated: the
  0.4.693 build was replaced by 0.4.694. 0.4.694's headset symbols are kept in `<work>/dsyms/0.4.694`.
  Reports in `<work>/vp-crash-694`.

## D46, built (0.4.695)

His answer: "maybe the 'right-click' is the facing palm and pinch, hold, drag is normal" (restated to him: quick
pinch clicks, pinch-drag scrolls, pinch-hold-drag drags, palm toward right-clicks; Screen Sharing only).

- `Sources/GlassDesktop/DesktopHandPinch.swift` (new, every platform, the rule): slop 8 points, hold 0.5 s; a click
  and a scroll go where the pinch began; a trackpad's press is the button at once.
- `Sources/GlassDesktop/DesktopHandGesture.swift` (new, visionOS): `SpatialEventGesture` on the remote picture for a
  VNC desktop, one pinch followed at a time; the palm from `inputDevicePose` and `chirality` with October's measured
  axes (toward past +0.2). `DesktopHandRouter.pointerOver` (from the view's hover) turns the gesture off while a
  trackpad's pointer is over the desktop and two seconds after, so its presses reach UIKit with their buttons.
- `DesktopMetalSurface.swift`: the view runs the rule (hold check on a task, on the spatial events' clock), takes
  keyboard focus on a pinch, and sends through its own input queue; notes `pinch-click|scroll|drag|right-click|press`
  in the Screen Sharing log (first five of each). `DesktopSessionView.swift`: the gesture and the router.
- Tests: `Tests/GlassDesktopTests/DesktopHandPinchTests.swift`, 9, each red under at least one of nine breaks
  (`<work>/bite-695/bite.py`, restored byte for byte). GlassDesktopTests 252 pass. visionOS Release
  build clean.
- **Not proven on the headset:** that the palm reading still separates (October's numbers, one sitting); that hover
  still reaches UIKit with the gesture attached (if not, a trackpad press arrives as a spatial `pointer` event:
  left button only, no right click); that a trackpad's two-finger scroll still arrives. The simulator cannot say:
  it has no hands, and its runner cannot press in a window that never idles. His log will show `pinch-*` notes.

## Help (2026-12-06, for the next release)

His "update the relevant memory bank and docs". `site/help/desktop-input.md` (Point and click, Vision Pro: a Mac's
pinches; Remote Desktop's unchanged), `desktop-vision-pro.md` (Input in the headset; a trackpad right-clicks and
scrolls), `desktop-add-service.md` (step 3: the sheet picks Screen Sharing for a Mac, 0.4.694),
`desktop-sessions.md` (new "A Mac saved as Remote Desktop": the two titles and **Use Screen Sharing**, 0.4.694),
`registry.json` (two summaries). Wording from the code (`DesktopFailurePresentation.swift:36-43`,
`DesktopServiceFields.swift:46`, `DesktopServiceDraft.swift:138-175`). Site built locally: 53 pages, every link and
anchor resolves. Not published: the live site is the 0.4.665 publish, and publishing waits for the release and his
word.

## Changed

- `Tests/LiveDesktop/Sources/GlassVNCProbe/main.swift`: `--scroll <apple|wheel>`, `--scroll-at`, `--pointer-at`.
- `Sources/GlassDesktop/GlassDesktopCapability.swift`: `--ui-testing-memory-credentials` (Debug UI-test runs only).
- New `Tests/GlassDesktopTests/MacTrackpadScrollTests.swift`.
- Working scripts (not in the repo): `<work>/vm-scroll-check.zsh`, `vm-app-scroll.zsh`, `vm-fill.js`.

## Remaining

- His choice for the headset (D46 as proposed, palm toward you; or any pinch-drag scrolls); then build it.
- The Duo's scroll scale and zoom threshold: real, not what he reported; unchanged.
- His iMac itself: untested by me; his check.
