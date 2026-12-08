# Active: windows and sets again, each with its device's icon (2026-12-02)

**Owner:** the coordinating agent. **Authorization:** the owner, of his Mac's Active on 0.4.685 (each session once, an
icon per device on its row, no windows): "Window and Set should still be present! These are sessions (in a group:
[window|set]) and should be represented as such. Just which device it's open on is the icon use." Shown two layouts
for a session in two windows, he chose "Listed in each" and added: "and take the name of the first session/tab - NEVER
want to see '6 tabs - Terminal on [his Mac]' that's not helpful". Recorded as D118's third amendment. Follows
`2026-12-02_active-device-icons.md` (0.4.685), whose rows-and-icons layout this supersedes.

## Changed

- `GlassActiveLayout.swift`: `GlassActiveGroup` (a window or set under a machine: id, name, device, rows, opens,
  `openHere`; rows `.running`, `.open`, `.shell`) and `GlassActiveLayout.groups(here:device:elsewhere:answers:rows:open:
  running:machine:shellDetail:namesOnlyByDefault:)`: this device's windows from its snapshot, then the others' the
  machines confirm (rules unchanged), by device kind and name, a window across machines under each, a session in two
  windows in each. `GlassActiveLayout.name`: a window named only after its machines goes by its first session's name
  that says more. `GlassActiveDevice` keeps one icon per group (`groupNoun`: set on iPhone and iPad, window elsewhere);
  `ordered`, `spoken`, `GlassActiveWindow` and `GlassActivePlacements` are gone.
- `GlassLayout.swift`: `GlassLayoutSnapshot.Window.openSessionID` and `Tab.openSessionID`, the open session standing
  for each here; never published (the publisher builds its records field by field).
- `TerminalLayoutSnapshot.swift`: a set's window carries its set's entry, each tab its tab's; a Mac's SSH tab its
  terminal's.
- `GlassActiveConnections.swift`: `GlassActiveMachine.groups`, `openApart`, `runningApart`; `activeMachines()` builds the
  groups (`registry.layoutSnapshot()` for this device's, whatever the sharing setting); `namesOnlyByDefault(_:endpoints:)`
  (host name, kind, "kind on host", a default service name, several machines joined). The list draws open sessions
  apart, then each group (`GlassActiveGroupRow`: window symbol, name, its device's icon, Open or Show; a set here keeps
  its swipe, menu and gathering tag) over its rows indented, then "Not in a Window" over running sessions in none.
  `GlassRunningSessionRow` and `GlassActiveSessionRow` take `inGroup` instead of devices; the row menu's window items
  are gone; `open(_ group:)` replaces `open(_ window:)`.
- `GlassOpenSession.swift`: `GlassRunningSession.line(inGroup:)`: in a group, only where and when used; apart, Detached,
  Open elsewhere, Open here or Open here and elsewhere.
- `GlassActiveSearch.swift`: a group by its name or device's with all it holds, else its rows found (a driver and its
  workers together); a session found in a group stays choosable.
- Help: `library-connect.md` ("Windows and sets, on every device", search), `terminal-tmux.md`, `library-sync.md` link.
  Release notes 0.4.686.

## Validation

- `GlassActiveLayoutTests` rewritten (confirmation rules kept; listed in each and the order of devices, across
  machines, this device's windows and sets, another device's tab shown here, names, shells, apart, the row's line,
  device kinds); `GlassActiveSearchTests.findsGroups`; `TerminalLayoutSnapshotTests` checks the ids; `MacLocalTmuxTests`
  read `line(inGroup:)`. `GlassWindowShapeTests` now expects the dock's `.glassSpatialWindowGlass(pointerSurface: false)`
  (0.4.684's pointer change; the test reads the source).
- Whole package: every suite passed (GlassShell/GlassTerminal 1539 Swift Testing tests in 185 suites and 482 XCTest);
  his tmux server read only, 16 sessions before and after.
- Bite (`<work>/active-icons/groups-bite.py`, each break alone, the source restored and compared): a
  session listed once only, devices unordered, a given name kept when it only names the machine, a tab not checked
  against its machine's answer, the in-group line saying how it's open, search ignoring a group's name and device, and
  running sessions in groups listed apart again: each failed its named test. The restored tree builds and passes.
- `UITests/ActiveGroupsUITests` (replaces `ActiveDeviceIconsUITests`) on the iPhone 18 Pro simulator (iOS 27.2), the
  demo's windows: Shop twice (alpha and build) as "Window on Studio Mac", Lab once as "Window on Vision Pro (Lab)",
  Macs first, shop listed in both of alpha's, release in build's Shop, no "Open elsewhere" or device value on rows,
  jobs under "Not in a Window" saying Detached, no group named "Terminal on …". Passed; with the groups cleared in
  `activeMachines()` it failed ("Active lists no Shop window", counts 0), the file restored byte for byte.
- His tmux server, read only: 16 sessions before the bite run, 17 after; the new one is a glass-N session made at
  15:46, attached, one of his own tabs (the tests use their own sockets).

- Installed 2026-12-02 16:00 with `build-install.zsh 686`: the Mac (detached; running after) and iPhone at once, the
  headset on a second try (the first: "Failed to connect to remote device", it was briefly unreachable). All three read
  back 0.4.686 (686). No crash report on the Mac in the 15 minutes after; neither device's crash listing (890 and
  1,437 entries) has one for the app. His tmux 17 before and after.

## Open

- His look (2026-12-02 17:26, his iPhone on 0.4.686): "is iPhone out of sync? ... note how each device is separate?"
  The groups show copies drifting, as D113 phase 2 ("following") is unbuilt: Terminal 29 ("Admin view login details")
  is in Tandem General on his Mac but in the iPhone's set with Local Projects' tabs; the headset's window holds 6 of
  Tandem General's 8. Names differ too: other devices publish their own name (`TerminalLayoutSnapshot.current`,
  `elsewhere: .empty`), so the iPhone's Active says "base" where the headset, by 0.4.681's rule, says "Tandem
  General". Rows for sessions open here show the tab's line ("Connects when opened · in tmux (Terminal 2)"), not the
  machine's. **Proposed, his word needed:** following (Mac leads first), Active naming windows as their devices do,
  the machine's line on those rows.
- His answer to "Mac leads": "Less than Mac leads, but more the tmux host leads, maybe? I've considered moving these
  tabs and windows to [his Linux server] and using it just like I do here." **Proposed, his word needed:** keep each
  window on the tmux host itself, as session user options beside `@glass-name`, `@glass-repo`, `@glass-branch`,
  `@glass-bell` and `@glass-driver` (`TerminalTmux.swift:220-239`), read in the listing every device's Active already
  runs (`listFormat`, `:278`), and watched live by open windows over control mode (`refresh-client -B`, tmux 3.2+).
  No Glass needed on the host; every device, the Mac included, is a client. Limits: tabs not in tmux stay per device;
  a window mixing machines is held in parts, one per host; agent tabs are this Mac's tabs only, never SSH
  (`MacAgentTabs.swift:10`), so they would not come along to a Linux host as they are.
- Linux hosts are parked as a future upgrade, B-F58 (`2026-12-02_linux-hosts.md`): "We really need to get the Apple
  ecosystem nailed." Following between his Apple devices, with his Mac's tmux as the host, and the two small fixes still
  wait for his word.
- His Mac's own windows group by its layout snapshot; a local shell not in tmux is in no group (as before, Active lists
  none).
- The headset's and iPhone's own window and set titles still fall back to "Terminal on <machine>" for an unnamed set of
  several terminals; Active names those groups by their first session. Offer to apply the same rule there.
