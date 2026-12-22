# 2026-12-21 — A desktop's displays on iPhone, iPhone Duo and iPad

**Owner:** on the iPhone Duo, open in landscape, a Mac's two displays arrived as one picture (the status bar read
"6032 × 2707 at 2x"): "didn't we build in a multiple screen feature for apple screen sharing?", then "Verify the display
switching UI on iPhone and Duo/iPad?". **Authorization:** verification, and the test that goes with it.

## What exists (D61, D64)

- Desktop Settings ▸ This Window ▸ **Displays** (`DesktopWindowSettingsView.remoteDesktop`), shown whenever the session
  knows more than one display: **Show** (All Displays, Main Display, Display 2 …), and where a second window can open
  (`GlassWindowPresentation.canOpenWindows`: Mac, Vision Pro, iPad; never a phone, the Duo included) **Open … in a New
  Window** for each display.
- **Display Windows** (Connection page, All Desktops): A Window for Each Display is the default on Vision Pro only; the
  iPhone, Duo and iPad start with One Window, so a Mac's displays arrive side by side in one picture until Show picks one.
- Verified on a real two-display Mac on 2026-10-11 (Vision Pro, 0.4.348); `progress.md`'s row said "not yet against a
  Mac" until today.

## Check

New UI test `UITests/DesktopDisplaysOnIOSUITests.swift` (`--demo-open desktop-displays`: a 1920 × 1080 main display
and a 1280 × 800 one beside it, connected to nothing). It opens the gear, goes to This Window (a narrow sheet opens on
its list of pages), and chooses Display 2, Main Display and All Displays in turn.

| Device (iOS 27.2 simulator) | Result |
|---|---|
| iPhone 18 Pro | passed; screenshots show Display 2 alone, the main display alone, then both. No Open … in a New Window |
| Duo probe, folded (outer display, 466 pt) | passed (as an iPhone) |
| Duo probe, open in landscape (951 × 669, the owner's pose; the library page beside the desktop) | passed; the inner display filmed from outside (XCUITest's screenshots are black there) shows both → Display 2 → main display. No Open … in a New Window |
| iPad Pro 11-inch (M5) | passed; the window's picture read 3200 × 1080 → 1280 × 800 → 1920 × 1080 → 3200 × 1080; Open Display 1 and Display 2 in a New Window offered |

The picture size is asserted only where the status bar has room to show it (iPad; the Duo open with the desktop alone
on the display); on a phone the test checks Show's own label, and the pictures were read from the screenshots.

Breaks (`<work>/kb-green/displays-breaks.zsh`, on the iPad): `nosection` (the section needs three displays),
`noswitch` (Show changes nothing). Both caught: "Desktop Settings has no Displays section"; "Display 2 chosen: the window is sent 3200 × 1080".

## Found on the way

- On a phone, Settings' Done is on the sheet's first page only; a pushed page (This Window) has Back. Shared by every
  window's Settings sheet (`GlassSettingsSheet`).
- Display Windows is offered on the iPhone and the Duo, where A Window for Each Display can't open a window.
- An iOS 26.5 simulator can't load this test bundle (built with the 27.2 SDK: `AppIntentsTypeSupport` missing); use a
  27.2 simulator.

## Not covered

- The owner's real Mac on the Duo: whether its display layout arrived there (the status bar's "at 2x" says the
  session knew its displays' densities, which come from that layout).

## Both fixed (0.4.721)

**Owner**, asked whether to fix the two found on the way: "Both, yes."

- **Done on every page.** `GlassSettingsSheet` puts its Done in the environment, on its stack, and
  `glassSettingsPage(_:)` (title, inline, Done) is what every page uses: the sheet's root, `GlassSettingsSections`'
  pushed pages (the Editor's on a phone), and the iOS page lists the Desktop, Database and Terminal sheets build
  themselves. The same identifier on every page (`session.display.done`, `terminal-settings-done` …). The app's own
  Settings already carried Done on each pushed page (`GlassShellSettingsView.sections`) and is unchanged.
- **Display Windows only where a window can open.** `DesktopWindowSettings.offersDisplayWindows`
  (`GlassWindowPresentation.canOpenWindows`) hides it on the Connection page and in All Desktops, its sentence in All
  Desktops' footer, and This Window ▸ Displays' "Open another display in a window of its own here." The Connection
  page is offered for VNC, or for several displays only where Display Windows is (an RDP desktop on a phone would
  have had an empty page). The session already opened no display windows on a phone (`applyDisplayWindows`).
- Help: `desktop-sessions.md` (the Connection page) and `desktop-display-and-scaling.md` (Display Windows) say Mac,
  Apple Vision Pro and iPad. Release notes 0.4.721.

The test now taps Done straight from each pushed page (no Back), and a second test,
`testDisplayWindowsOnlyWhereAWindowCanOpen`, scrolls the Connection page to its end and All Desktops to Mac Screen
Sharing a third of a window at a time, and asserts Display Windows passed through the window on the iPad and never
on a phone.

| Run (iOS 27.2 simulators) | Result |
|---|---|
| iPhone 18 Pro | both passed |
| iPad Pro 11-inch (M5) | both passed (the first try failed: a swipe carried All Desktops a row past Display Windows; the test scrolls in thirds now) |
| Duo probe, folded | both passed; once Done was a step of scrolling back up away (below) |
| Duo probe, open in landscape (the owner's pose) | both passed; filmed from outside: Back and Done on every pushed page, Done staying while a page scrolls; no Display Windows after Connection's Windows |

**The Duo's folded outer screen:** a page's title and Done are a bar along the top that scrolls away as the page
scrolls down; Back stays in iOS's column beside the time (filmed, `<work>/kb-green/att-duo/frames/sheet.png`). A
short scroll back up brings Done back. The system's layout there, as for every page with a bar; the test scrolls back
up rather than going Back.

Breaks (`<work>/kb-green/displays-breaks2.zsh`), each caught:

| Break | Where | Caught by |
|---|---|---|
| `nodone`: no Done on any page | iPhone | "Desktop Settings did not open" (the root's Done gone too) |
| `rootonly`: the desktop's pages as before, Done on the first page only | iPhone | "This Window has no Done: leaving it takes Back, then Done"; "Connection has no Done …" |
| `phoneshows`: Display Windows everywhere | iPhone | "a phone's Connection offers Display Windows" |
| `phoneshowsall`: All Desktops alone shows it | iPhone | "a phone's All Desktops offers Display Windows" |
| `padhides`: Display Windows nowhere | iPad | "an iPad's Connection has no Display Windows" |
| `padhidesall`: All Desktops alone hides it | iPad | "an iPad's All Desktops has no Display Windows" |

0.4.721 (Release, development signed) built for Vision Pro, iOS and macOS from a snapshot; on the Mac 15:54 (read
back 0.4.721, no crash report, tmux server up), the Duo 15:54 (read back 0.4.721, no new crash report); the headset
waiting to be reachable (`<work>/install-721-devices.zsh`, six hours). Committed 2026-12-21, pushed 2026-12-21.
