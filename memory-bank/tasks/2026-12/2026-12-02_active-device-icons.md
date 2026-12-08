# Active: an icon for each device a session is open on (2026-12-02)

**Owner:** the coordinating agent. **Authorization:** the owner, of his Mac's Active listing an iPhone's window as a row
over its tabs faded "Also in …" and a headset's windows likewise: "This is weird. Can we just add an 'open on' icon
that represents the device it's open on?" Of three layouts shown, he chose "Tab rows + icons": no window rows, no
"On iPhone" line, no "Also in" rows; each running tab once under its machine with an icon for every device it's open
on, this one included in place of "Open here"; opening another device's whole window here moves to the row's menu.
Recorded as D118's second amendment.

## Changed

- `Sources/GlassShell/GlassDeviceKind.swift` (new): Mac desktop or laptop (an internal battery, IOKit), iPad, iPhone,
  Vision Pro; its symbol; `init?(record:name:)` guesses an earlier build's record from the device's name.
- `GlassLayout.swift`: `GlassLayoutWindow.deviceKind` (optional; schema version unchanged); `outcome(...deviceKind:)`
  publishes it and publishes a window again whose record lacks it. `GlassLayoutSync` passes `GlassDeviceKind.current`.
- `GlassActiveLayout.swift`: `GlassActiveDevice` (id, name, kind; `here`, `ordered`, `spoken`), `GlassActiveWindow`
  (another device's window and the running rows it opens), `GlassActiveShell`, `GlassActivePlacements`, and
  `GlassActiveLayout.placements(...)` with D118's confirmation rules unchanged.
- `GlassActiveConnections.swift`: `GlassActiveMachine` holds `here`, `openElsewhere`, `windowsHolding`, `shells`, and
  `devices(of:)` for open and running rows; `activeMachines()` fills them. The machine's section draws open sessions,
  running sessions and shells only. `GlassActiveDeviceIcons` on `GlassRunningSessionRow` and `GlassActiveSessionRow`;
  `GlassActiveShellRow`; the running row's menu has "Open <device>'s Window Here" (or "Open “<window>” from <device>"
  where two of a device's windows hold it). `GlassActiveWindowRow`, `GlassActiveShownTabRow`, `GlassActiveWindowTabRow`,
  `sessionRows`, `listedAsWindows` and `runningOutsideWindows` are gone.
- `GlassOpenSession.swift`: `GlassRunningPresence` and `GlassRunningSession.presence`; `line(devices:)` adds Detached or
  Open elsewhere only where no icon says it.
- `TerminalRunningSessions.swift`: Active's rows pass `presence` and leave it out of the subtitle
  (`runningDetails(withPresence: false)`); Exposé and the terminal's state line keep "Open here".
- `GlassActiveSearch.swift`: rows found by their devices' names; shells by title, line and device.
- `GlassShellModel+Layout.swift`: a shell's line "Not in tmux · Opens only on <device>".
- Demo (DEBUG): `demoWindowsElsewhere` gives the screenshot demo a Studio Mac window and a headset window.
- Help: `library-connect.md` (What your other devices have open; search), `terminal-tmux.md`, `library-sync.md` (a
  window's device kind syncs). Release notes 0.4.685.

## Validation

- `GlassActiveLayoutTests` rewritten (confirmation rules kept; devices, order, windows, menu titles, row devices and
  line, device kinds), `GlassActiveSearchTests.findsByDevice`, `GlassLayoutTests.publishesTheDeviceKind` (and an
  earlier build's record decoding without the kind). `MacLocalTmuxTests` read presence apart from the subtitle.
- Bite: five mutations at once (devices unordered, a Mac window counted without its app, "Open elsewhere" beside a
  device icon, the kind not republished, search without devices); each failed its test; sources restored and compared.
- GlassShellTests and GlassTerminalTests: 1539 Swift Testing tests in 185 suites and 480 XCTest tests passed; his tmux
  server read only, 14 sessions before and after.
- iPhone 18 Pro simulator (iOS 27.2), `--demo-open active`: shop shows the Studio Mac and Vision Pro icons, release the
  Studio Mac's, their lines without "Open elsewhere"; jobs and backups say Detached.
- `UITests/ActiveDeviceIconsUITests` (iPhone 18 Pro simulator, iOS 27.2, the demo): each session once, its spoken
  devices ("Open on Studio Mac and Vision Pro (Lab)"), no "Open elsewhere" beside icons, Detached where open nowhere, and
  "Open Studio Mac’s Window Here" in release's menu. Passed; with the running rows given no devices and no windows it
  failed four checks (devices, line, menu); restored, passed again.
- 0.4.685 Release installed 2026-12-02 on the Mac (detached), the headset and the iPhone; each read back 0.4.685 (685);
  no crash report. The owner's Mac screenshot after it: every session once under his Mac with the laptop icon, and the
  iPhone's and Vision Pro's where open there.
- Not checked on a screen: the shell row, the headset's and the iPhone's look.
