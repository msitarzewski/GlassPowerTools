# The Magnifier, and Trackpad on the Duo in every pose (0.4.724–0.4.725)

**Date:** 2026-12-21. **Authorization:** the owner: "yes, make Trackpad the Duo default for Desktop, let's see what
happens. I'd LOVE a Lupe icon that I can tap that puts a magnifier under the mouse cursor as I move it. blur the edges
like glass (on iPhone/iPad). put it right in the same area as the other Desktop controls near the keyboard."

## What changed

- **Magnifier** (`DesktopLoupe.swift`): `DesktopLoupeButton` beside the arrow pad in the status bar, the keyboard's bar
  and the strip below an iPhone Duo's fold; its state is the session's (`showsLoupe`), since those bars replace each other.
- **The lens** is on the pointer, 38% of the picture's shorter side (130–220 points), 2.5 times larger, and one size under
  the window's own zoom. It draws the remote's own pixels with the desktop's renderer: only that patch is uploaded
  (`region`), and `placement` puts it where it belongs by the desktop's edge, so the pointer keeps the lens's middle.
- **Its rim** is blurred in the shader (`rim`), more toward the edge, then fades into Apple's **clear** glass. Regular glass
  was tried first and put a dark ring over a white window and a pale one over a purple desktop.
- **Under a pressing finger** (Direct Touch) the lens is above it, or below at the top of the screen (`loupeClears`).
- **Trackpad:** `trackpadScreen` in `DesktopSessionView`: narrow windows, and an iPhone always. Beside the library a page is
  already narrow, so what changed is a desktop across both pages. A pointer chosen in Settings still wins.

## Checks

- Unit: `DesktopLoupeTests` (the pointer in the middle by every edge, nothing of the next display),
  `GPUPresentationTests` (`aPlacedRegionGoesWhereItIsPut`, `onlyTheLensRimIsBlurred`).
- UI: `DesktopLoupeUITests` on the Duo, iPhone and iPad simulators. `testAFingerIsATrackpadAcrossBothHalves` is the one
  that proves the Trackpad change; the drag beside the library passes without it.
- `DesktopDisplaysOnIOSUITests` taps the screen first in the laptop pose, where the desktop's buttons hide after two seconds.
- Not measured: the lens's cost on a real device while a remote screen is busy.

- A menu opened from the laptop pose's hiding band stays up while it is read (`testAMenuOutlastsTheHidingBand`, 5 seconds).
- The full unit suite passed.

## 0.4.725: his verdict

"I like it. I'd like a little less glass on the lupe, and a little larger. When switching to the built in keyboard, we
should either hide the lupe or figure out how to follow the cursor. Did we change the custom keyboard somehow? It feels
smaller?"

- **Larger:** 48% of the picture's shorter side, 165–280 points (was 38%, 130–220). **Less glass:** only the outer fifth is
  blurred, by 4.5% of the lens (was the outer third, 7%), and no
  shadow of ours. The glass is clipped to its circle: it tints the whole square it is drawn in, about 4 in 255, seen
  round the lens on a white window.
- **The device's own keyboard:** the lens steps aside as it comes up and as text is typed, and comes back as the pointer
  moves or the keyboard goes (`DesktopSessionModel.loupeRests`). It can't follow the text cursor: neither RDP nor VNC says
  where text goes. The button is lit only while the lens shows.
- **The custom keyboard did not change:** its file is as it was on 2026-10-31, and a picture of 2026-12-03 matches key for
  key. After the device's keyboard has been up it comes back a third of a point shorter, once, never more
  (`testTheKeysKeepTheirSizeAfterTheKeyboard`, six runs of three switches). Beside the iPhone's keyboard, ten keys across,
  its fourteen do look small.
- **The runner's 60-second waits** in that test ("App animations complete notification not received") are not the app: its
  main thread was idle in each of four samples, and runs since 2026-12-07 have them.

## Status

0.4.725 installed 2026-12-21 21:30 on the Mac, the Duo and the headset, read back, no new crash reports. 0.4.725 not yet tried on a
device. Committed 2026-12-21, pushed 2026-12-21.
