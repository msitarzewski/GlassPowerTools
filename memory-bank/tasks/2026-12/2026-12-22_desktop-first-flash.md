# A black blink just after a Mac's desktop appears

2026-12-22. The owner, on an iPhone: "There's a slight flash when the Desktop shows for the first time. Is that
reperable?"; the computer was a Mac laptop. No app build or install (his hold on builds stands).

## Cause
- As soon as a Retina Mac has connected, the app asks it for half its size (Retina displays at 1x, W38). An earlier log
  from an iPhone has the order: connected at 4112 x 2658, the scale asked 67 ms later, the Mac's layout at 2056 x 1329
  39 ms after that.
- `VNCClient.updateLoop` resized the framebuffer, which clears it, and counted that as a changed picture: a blank one
  was handed to the window, and the real one followed once the Mac had sent it. The same on every later size change
  (Automatic moving to Data Saver, a display added), over VNC to any computer and on every platform.
- The log has the size change, not the blank picture itself; the blank picture is shown by the new test on the old code.

## Fix (committed 2026-12-22; in 0.4.726, 2026-12-23)
- A resized picture is held until the area asked for has been painted, each listed display's part of it
  (`RFBFramebuffer.isPainted`: painted pixels are opaque, new ones clear). The last picture stays up meanwhile.
- The displays' new places wait with it, being in the new picture's pixels.
- After 3 seconds (`blankPictureLimit`) the next update is shown whatever it holds.

## Tests
- New, in `AppleDisplaysTests.swift`: a Mac's opening never shows a blank picture; a server that never paints all of a
  resized one has it shown after the limit.
- Four breaks (the blank handed on as before, a part taken for the whole, no limit, the displays sent early) each fail one.
- Four older tests sent one pixel, or a copy of blank pixels, as the picture after a resize; they now send a whole one.

## Not done
- Not seen on a device or against a real Mac.
- In the simulator, the demo desktop that resizes to the window (Remote Desktop's way) jumps from its first shape to the
  window's about a quarter of a second after it appears. Whether a real Remote Desktop server does is not known. Left as it is.
