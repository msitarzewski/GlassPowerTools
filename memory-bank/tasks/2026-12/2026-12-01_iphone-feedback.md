# His iPhone feedback on 0.4.673–0.4.674 (2026-12-01)

**His words:** "Scrolling text and trying to sroll and watch don't work as expected. It's very choppy and max
headroom. lol We're also still not 100% wide on iPhone. We also need a search/filter in the active list on all
devices. 50+ session is a lot to pilfer. And windows with multiple tabs show as "Terminal on <his Mac>" not the name
assigned to them on Mac. Let's keep track of these problems, or use glass tabs and other agents to fix them now".
Earlier: "look at glass-44 ... mac and iPhone with keyboard attached. iPhone doesn't show the input area, Mac does."

## What the phone's diagnostics file showed (0.4.674, copied with devicectl)
- `bars stay (hardware keyboard false …)` every time: GameController never saw a hardware keyboard, and iOS showed
  its own keyboard (frames +380 upright, +240 on its side). So the keyboard mode of
  `2026-12-01_ios-auto-hiding-bars.md` never turned on on his phone.
- On its side with that keyboard the terminal had 4–6 rows (`grid 108x4 view 792x60`), and `tmux size 108x4` went to
  tmux: the window glass-44 shared with the Mac became 108×4 (`window-size latest`).
- Both of the phone's tabs sent sizes (`terminal=684C` and `terminal=5162`): the tab not on screen resized its tmux
  window too, and the grids flapped through 0–9 rows while the keyboard moved.
- The terminal is 400 pt wide in a 440 pt window upright: 20 pt each side inside the window, besides the camera's
  62 pt on its side.

## A second copy of the file (later the same hour)
- The keyboard **was** detected 18:14:35–18:19:52 (`hardware keyboard true`): keyboard mode on, the terminal a steady
  116×26 on its side, the bars hiding and coming back with each tap, no grid changes. At 18:19:52 it went
  (`hardware keyboard false`, likely asleep or off): iOS's own keyboard came up for the terminal that had the keys and
  it fell to 108×4 on its side.
- Scrolling: no resizes in the keyboard period, so not that. Measured in the simulator with a probe: each time the
  bars showed over the terminal, UIKit gave its scroll view the bar's 44 points of inset and moved the text by as
  much (offset 690 → 646), and back as they hid. Fixed: `contentInsetAdjustmentBehavior = .never` and no automatic
  indicator insets on the terminal's scroll view (iOS); after it, no inset change through two shows and hides.

## 0.4.675 (675), local
- Width, the scroll inset and hidden tabs; Release, installed on his iPhone and read back.
- iPhone suites on the build (17 Pro Max simulator): bars, swipe, selection, tools, move, desktop, editor — 29 pass.
  `testCopyWithTheKeyboardDownReachesTheTerminal` fails in `UITestClipboard()` before the app is launched
  (`TerminalSelectionOnIPhoneUITests.swift:136`): iOS refuses the runner the simulator's clipboard ("Don't Allow
  Paste" stands for what the Mac's clipboard put there); the same on the 17 Pro and after `simctl pbcopy`. Clearing it
  means copying something new on the Mac: not done.

## The list (state)
1. **Not 100% wide on iPhone** — fixed: the terminal's side padding on iPhone 20 → 4 pt (432 of 440 upright, 49
   columns from 46); on its side the camera's inset on its side only, keyboard or not (`GlassDeviceInsetsOnly
   .forScreen`). UI test: the terminal within 10 pt of the window's width on iPhone.
2. **Keyboard detection** — works; his keyboard went away at 18:19:52 and iOS's own keyboard took over. **His answer
   (2026-12-01): "1 woudl be like vision pro right... no on screen keyboard unless I ask for it?"** Built: Vision Pro's
   arrangement on iPhone and iPad (the terminal's empty keyboard from `GlassSystemKeyboard.hidesSystemKeyboard`,
   Settings ▸ Terminal ▸ On-Screen Keyboard, Keys ▸ Show/Hide Keyboard), and on every device a keyboard that goes
   leaves the system's held back (`heldSinceKeyboardLeft`) until a tap/pinch on the terminal (Automatic,
   `tappedTerminal`, through SwiftTerm's own single tap) or Show Keyboard (`showAnyway`; on iPhone and iPad also the
   keyboard bar's leading button, which shows a plain keyboard while held). The test-only empty keyboard from
   `--demo-hardware-keyboard on` went: the real one does it now. `--demo-hardware-keyboard gone|leaves` added.
   Tests: `GlassSystemKeyboardTests` (the old "going brings the system's back" test rewritten to his rule, one new),
   `TerminalOnScreenKeyboardUITests` (connected, then gone: no keyboard, Show Keyboard offered, a tap brings it;
   bites with the old rule). A demo never takes the keys (`focusIfActive`); `--demo-keyboard` lifts that.
   Vision Pro: the hook covers a pinch too; not run there.
3. **Hidden tabs resized their tmux windows under the keyboard** — fixed: a tab out of sight ignores the keyboard's
   safe area (`compactTerminalTabs`). Checked with the diagnostics file: one grid change instead of two; bites.
   **The shown tab under iOS's keyboard on its side had 4 rows and sized a shared tmux window so** — his answer, "Can
   we shrink the whole terminal (scale it) instead?" then "yes, build the scaling with a half-size floor and allow the
   user to move with tap and drag maybe?": built (0.4.678). The terminal lies under the keyboard and keeps its whole
   room's grid; `TerminalHardwareKeyContainerView` draws it in the room above at the fitting scale, floor 0.5
   (`SwiftTermKeyboardScale.placement`), its foot under the keyboard past that with the cursor's row in sight; a drag
   at the history's live bottom moves it (`dragged`), typing follows the cursor again. `TerminalWindowView` (iOS):
   `ignoresSafeArea(.keyboard)` on the surface, the bottom bar unseen in place while the keyboard's bar has the tools,
   type-ahead's chips floating above the keyboard (`typeAheadRowHeight` keeps the drawing clear of them); after the
   keyboard moves, a scroll iOS made to clear the caret is put back to the live bottom (`keepLiveBottom`). A first
   design kept the grid the terminal had as the keyboard came; rotating with it up (iOS hides and shows it) kept 102x8.
   Tests: `TerminalKeyboardScaleTests` (5), `TerminalOnScreenKeyboardUITests` (scales upright and on its side, grid
   unchanged; turning with the keyboard up keeps each shape's whole grid — bites: 102x10 against 102x18 without the
   safe-area line). The drag checked once with a probe in the simulator (offset 65→21 down, 21→55 up), not kept as a
   test: the offset isn't visible to XCUITest.
   **Reverted the same evening, his word (2026-12-01): "The sclaing isn't lovely. I used and it wasn't what I expected
   at all. Let's revert all of those scaling changes made above and think about a new approach"; then "the scaling we
   just added, not what already existed via toggle/settings".** Undone edit by edit from the session's record, newest
   first (`tmp/revert-scale/undo.py`, the two call sites a shell edit had added by hand), the scaled files kept in
   `tmp/revert-scale/scaled-0.4.678/`: `SwiftTermKeyboardScale`, the keyboard frame and drag in
   `TerminalHardwareKeyContainerView`, `typeAheadRowHeight`, `ignoresSafeArea(.keyboard)` on the surface, the bottom
   bar kept unseen, the floating chips (back to the `safeAreaInset`), the two UI tests, `TerminalKeyboardScaleTests`,
   the help paragraph and the 0.4.678 notes. The Scale setting (D75) is untouched: its iOS path fits the bounds again,
   as before. The iOS build of the reverted tree succeeded. 0.4.678 stays on his iPhone until he says which approach
   comes next. Under iOS's keyboard the terminal again shrinks its grid, and a shared tmux window with it.
   GlassTerminalTests after the revert: three tests failed (`MacLocalTmuxTests` agentEnvironment and launching,
   `MacLocalTerminalStartTests` exactFolder), all three from where they ran: since the Mac's restart this session runs
   in a Glass tab, whose environment sets `PI_PROGRAM_STATUS=1` and `AGY_CLI_OSC7501=on`, and the launch rightly
   keeps a value already set. Passed with both unset (40 of 40). Fixed in the tests: `resolve` and `tmuxLaunch` take
   the Mac's environment (the app's own by default, unchanged) and the tests give one of their own
   (`MacLocalTmuxTests.mac`). 1,524 pass, run from the same tab; tmux 7 sessions and 7 clients before and after (four
   made at 21:56:21 by his own new window, a minute before the run).
   **His answers, 2026-12-02:** what felt wrong: "The vertical terminal scaled in the 9x16 or whatever proportion which
   made the text way too small, and it didn't feel right." Next approach: "On a mobile device, you can't not see what
   you're typing. What are other well used apps doing here?" (slide / resize with tmux held / plain resize were
   offered; researching other iOS terminals before proposing). 0.4.678 on his iPhone: "If the 0.4.678 is live for users,
   revert it. If not, I can wait." Not live, checked twice (mine and an independent agent's): App Store Connect's newest
   build is 665 (iOS and visionOS), both TestFlight groups top out at 665, no App Store version has a build, the Mac
   feed's newest is 0.4.665, the newest tag v0.4.665. It stays on his phone until the next approach.
   **What other iOS terminals do (research agent, 2026-12-02, from code, docs and issues; nothing run on a device;
   sources in `tmp/keyboard-research/`):** the established apps resize to the rows above the keyboard and the key bar
   takes rows too: Blink (`LayoutConstraintManager.m`), iSH (`TerminalViewController.m`), a-Shell (animated so glyphs
   never stretch), SwiftTerm's own sample (the library itself ignores the keyboard), Termux on Android. Complaints are
   about the resize's side effects: programs interrupted (iSH #1330), full-screen programs garbled until Ctrl+L
   (Termux), the screen jumping (Blink, whose per-session Layout Lock lets the keyboard cover the bottom rows instead).
   No app shrinks the font for the keyboard. Two newer tmux-centred clients slide instead: termio keeps the
   keyboard-hidden grid and moves the picture up just enough to keep the cursor's row and two more above the keys
   (`TerminalViewController.swift:106-117, 409-437`, read by me too: resizing "sent a SIGWINCH on every show/hide, and
   an agent TUI answers each one with a full repaint"); remux the same, and since 2026-12-01 resizes only a full-screen
   program in a one-pane tmux window, switching once it has redrawn. Termius and Prompt 3 not verified (closed, docs
   silent). Proposed to him: slide, termio's way.
   **Built (2026-12-02, "yes, build both"; an agent in the worktree `<work>/wt-keyboard`, merged by me after review):**
   the terminal lies under iOS's keyboard and keeps its keyboard-down grid; its drawing moves up
   (`TerminalHardwareKeyContainerView.placeSlide`, `scaler.frame` offset, clipped) by
   `SwiftTermKeyboardSlide.offset`: just far enough for the cursor's row and `marginRows` (2) more to clear the keyboard
   and type-ahead's chips (`overlap`, `typeAheadRowHeight`), never more than is covered, never past the cursor's row's
   top. Follows the cursor from SwiftTerm's `rangeChanged` and the scroll offset; holds while scrolled back until the
   cover changes. No slide with a hardware keyboard (`TerminalWindowView.slidesUnderKeyboard`) or a Duo stood like a
   laptop; under Scale (D75) the grid is fitted above the keyboard as before. Two side fixes: the terminal takes the
   theme's colour scheme (iOS 26 drew the top bar's buttons wrongly over a slid dark terminal, 1 launch in 3–5; 48/48
   and 36/36 fine after), and `keepKeyboardAppearance` keeps the keyboard in the phone's light or dark. Merged files:
   `SwiftTermScale.swift`, `SwiftTermHostView.swift`, `TerminalWindowView.swift` (reindented inside its new `ZStack`,
   code unchanged), `TerminalOnScreenKeyboardUITests.swift`, new `TerminalKeyboardSlideTests.swift` (9).
   **Checks (agent, simulator iPhone 17 Pro, iOS 26.5, light mode):** unit 9/9; keyboard UI suite 4/4 (upright 45x38 kept,
   cursor row 37 of 38, slide 306 of 306; on its side slide 222; short session slide 0 upright, 119 on its side; main
   had shrunk 45x38 to 45x19); 23/23 across six iPhone UI suites; bites: no offset (3 UI fail), shrink with the keyboard
   (3 UI fail), no cursor clamp, chips ignored, no margin (unit fails). **Mine after the merge:** GlassTerminalTests and
   GlassShellTests pass (1,538 and 475), tmux 14/14 before and after. The keyboard UI suite built from the main tree, 4/4 on the same simulator; 0.4.680 built after the last source edit, installed on his iPhone, read back 0.4.680 (680). **Not run:** iPad, the floating keyboard (unit
   only), the Duo, Scale with the keyboard up, dark mode, a real device. **For his word:** the chips float over rows
   below the cursor's margin, where D102 had chosen "never over the terminal's text"; while slid, the status bar's
   clock shows white over the terminal (side effect of the colour-scheme fix). 0.4.680 for his iPhone.
4. **Scrolling jumped as the bars came and went** — fixed (above).
5. **Search/filter in Active on every device (50+ sessions)** — built by an agent in a worktree, merged 2026-12-01
   (the help page and its index merged by hand beside the window-names agent's and the bars' text). `.searchable`
   on Mac, iPhone and iPad, the column header's field on Vision Pro; every word typed must be found in one of a
   row's fields: title and subtitle, window and tab names, the machine's names and other names, the program, agent
   or tmux session (`GlassActiveSearch`, `GlassLibrarySearch.matchesEveryWord`; the host list's own rule moved to
   `GlassLibrarySearch.matches`, unchanged). A lead and its workers stay together; collapsed machines open while
   searching; a hidden chosen row is unchosen (`GlassActiveSelection.keep(onlyIn:)`). Tests: 12 + 2 + 1 package,
   `ActiveSearchUITests` 2 (iPhone 17, iPad Air); 15 package bites and three UI bites (the agent's
   `tmp/active-search/bite.log`); `keep(onlyIn:)` doesn't bite on iPad because List unchooses hidden rows itself.
   Not seen on Mac or Vision Pro (builds only).
6. **A Mac window of several tabs shows as "Terminal on <Mac>" elsewhere, not the window's name** — built by an
   agent in a worktree, merged into the working tree 2026-12-01. Cause: off the Mac a set opened from the Mac's tmux
   sessions is named after the machine's Terminal service (`TerminalOpenTogether.swift`, `TerminalConnectFlow.swift`),
   and `GlassTerminalCapability.windowName` fell back to that; the Mac publishes each window's name in the shared
   layout (`TerminalLayoutSnapshot`), which other devices read only for Active's "On <device>" list. Now a set of two
   or more terminals still named after its machines takes the name of the window elsewhere that shows all of them
   (same server or address/port/user, same tmux session and creation time; the newest rename wins); a set never
   publishes a borrowed name (`TerminalWindowsElsewhere`, `GlassLayout.openWindows(elsewhereThan:)`,
   `GlassShellModel.layoutWindowsElsewhere()`). Tests: `TerminalWindowNameTests` 2, `TerminalLayoutSnapshotTests` 1,
   `GlassLayoutTests` 2; 13 bites (the agent's `tmp/active-names/bite.log`). Merged tree: those suites and the bars'
   pass (112), the iOS build succeeds; his tmux 51 sessions before and after.
   **Deployed 2026-12-01 at his "3 yes":** he signed in to the CloudKit Console in the automation browser; I created
   `LayoutItem` in Development (`item` Bytes, `updatedAt` Date/Time, no indexes, the same grants as `Host`); the
   Confirm Deployment diff showed only that type added (Production's schema was from 2026-10-18); he clicked Deploy.
   Production lists `LayoutItem` (8 fields). Before it the Mac's layout sync was refused ("Cannot create new type",
   15:30:58, retrying in 900 s). Not verified between two devices. A Mac reached by another Terminal service (another
   address) won't match.
7. **Ghost windows and tabs after a crash (his words, 2026-12-01, evening): "There are a bunch of shadow tabs and
   windows open after a crash. There were 0.0 tabs open on my <his Mac>, yet the iPhone insisted (and now the app
   agrees?) that there were. Not sure how these ghosts appeared, but we need to make sure they're short lived."** He
   found the layout's "On <device>" section in Active for the first time ("I hadn't scrolled down far enough").
   What his Mac's log shows (read-only; his Mac's app, 0.4.676): the run from 16:1x had 10 windows; the Mac restarted
   between 20:38 and 20:52 (no panic or app crash report kept); at 20:52 the app reopened them, closed 9 because their
   tmux sessions had ended with the restart, ran 7 iCloud saves (the library's and the layout's together), and by
   20:53:31 had no window; he quit it at 20:53:43;
   the Mac restarted again at 21:04:54; the app launched at 21:07:38 with no windows to reopen ("hosts.json couldn't be
   opened" at 21:08:07 and 21:08:27) and saved nothing to iCloud until a window opened at 21:35. Its preferences keep
   the same device id and now list 4 published records. So by the Mac's own record it had closed what it published by
   20:53; the ghosts are then more likely another device's windows, such as the iPhone's sets of the Mac's tmux
   sessions that the restart ended, or saves that never reached iCloud. Not settled: the account's records couldn't be
   read (the automation browser is down after the restart, and the CloudKit Console needs his Apple ID), and the phone
   was locked when its saved sets were asked for. Gaps in the code either way: a device's windows stay listed until
   that device runs again and says otherwise (a crash, a quit, a device that never comes back); and a device that
   can't read its preferences runs with a new random device id (`GlassShellPreferences()`), so it would list its own
   windows as another device's and publish new ones nothing ever closes.
   **Proposed fix 1 (2026-12-01), not taken:** a 20-minute presence check-in per device, tabs checked against their
   machine, each device clearing its own stale records, no publishing under a temporary id. His answer, 2026-12-02:
   "a 20-minute checking seems forced. Is this really the best approach? It meand that we could have dead tabs for 19
   minutes and that's not OK. Can we combine the two views in active and show what's really there and actually open on
   the remote machine (<his Mac> or not) and which windows and child tabs belog to those windows? Like a true layout sync
   that we discussed?" (D113's own words: "If the machine manages the windows… then other devices would simply read the
   layout.")
   **Proposed fix 2 (2026-12-02, sent; his word and a layout choice needed):** no timer. Active lists only what the
   machines confirm when asked (Active already asks every machine each time it shows,
   `GlassActiveConnections.swift:569`): a tab only while its tmux session runs; a Mac's window only while that Mac
   confirms its app holds it (its tmux clients die with the app); iPhone, iPad and Vision Pro sets named from iCloud
   but their tabs confirmed the same way; a machine that doesn't answer says so and lists nothing as open. iCloud
   carries names, order and sets, never what's listed. One list replaces the machines' sessions plus "On <device>".
   Plain shells have nothing to confirm on a machine: shown only where they run (a change to D113; the Mac's "Keep
   local terminals running with tmux" defaults off, `SettingsManager.swift:160`). To verify in a VM before building:
   telling the Mac app's tmux clients from other devices' (client process → parent).
   **His choice, 2026-12-02:** machines first ("I actually like the second. Machines."). His question: "Let's say I
   have a windows on <his Mac> with an SSH session to <a server>. What do I see on iPhone when I open the "set" there?"
   Answered (proposed): the set is the whole window, each tab in place, each joining its own machine. A local tab where
   `ssh` was typed is the Mac's tmux session: the phone joins it on the Mac and sees the server through it. A Glass SSH
   tab in the server's tmux: the phone goes straight to the server and joins (D113), if it can reach it with a key it
   holds; otherwise the tab stays in place and says why. A Glass SSH tab not in tmux lives in the Mac app's connection:
   shown in place while the Mac confirms the window, never opened, offering the server's tmux setting. Listed under
   each machine it touches, opened whole from either.
   **His word, 2026-12-02: "yes, build both"** (this and item 3's slide). **Built (D118), uncommitted:**
   - What is listed, pure and tested: `GlassActiveLayout.windows` (`Sources/GlassShell/GlassActiveLayout.swift`) takes
     the other devices' windows, each machine's answer and Active's rows; a tab in tmux only while its machine lists
     its session (name and creation time); a window of a device whose app a machine speaks for only while that app runs
     and holds it; a plain shell only in such a window; a window under each machine it has tabs on, with "N more tabs
     on X"; a session in two windows a row once, the held window first; a tab open here "Open here".
   - Answers: each listing now returns every session there, the app line, and creation times on its rows
     (`TerminalRunningSessions.swift`, `TerminalOpenTogether.swift`); `GlassRunningReport.answered`; the model keeps
     `machineAnswers` and `machineLastAnswered` ("Last answered at …" under a machine that didn't answer).
   - Presence: the Mac app writes `~/Library/Application Support/Glass Power Tools/Open Windows` ("pid device
     executable windows", `MacAppPresence.swift`) when its layout snapshot changes; the listing script reads it after a
     listing and when no tmux server runs, and prints what `ps -p` says runs as that pid (`TerminalTmux.appScript`).
     First built as a tmux server option; changed to a file because the Mac's "Keep local terminals running with tmux"
     defaults off, so many Macs run no tmux server to hold it. `ps -o comm=` on macOS gives the whole path (read on
     his Mac, read-only, for the running app); a name cut to 16 bytes also counts.
   - The view: windows under each machine, then "Not in a Window" for the rest; Open opens a window's sessions
     together; the "On <device>" sections and `GlassActiveOtherDevices.swift` removed; search finds windows by name,
     device and tabs. No publishing while preferences are read-only (a temporary device id).
   - Help: `site/help/library-connect.md` "What your other devices have open".
   **Checks:** `GlassActiveLayoutTests` (9), `TerminalAppPresenceTests` (5), `GlassActiveSearchTests` updated; all
   GlassShell and GlassTerminal tests pass (1,529 and 474 in two runs), his tmux 13 sessions and 13 clients before and
   after. Seventeen deliberate breaks, each caught by a named test (`<work>/active-machines/bite.py`, log beside it).
   The real listing script on the test VM (dash, tmux 3.6, temp home, private socket `-L glass-probe`, `sleep` as
   the app): app line with no server and with one; the field empty once the process ended; nothing for a file not
   starting with a number or no file; probe server and temp home removed after. **On his devices (2026-12-02):** Mac
   0.4.679 wrote `Open Windows` 12 s after launch (its pid, 3 windows); his iPhone on 0.4.680 lists the Mac's windows
   by name under the Mac, each "On <his Mac>" with its tabs and **Open** (his screenshot, 09:55: "this is really nice
   work"). **Not yet seen:** a window closed on the Mac dropping off the phone's list.
   **"It failed" (his words, 2026-12-02, after closing a tab on the Mac, with a screenshot): "now the active list shows
   the old tab group look with a faded new look."** Not presence: the phone listed its own set of the Mac's sessions as
   an old-style row ("Terminal on" his Mac, 6 terminals in tmux) above the Mac's window, every tab of it faded "Open
   here"; the window was named after the Mac's selected tab ("brew-browser") instead of "Local Projects" (the saved
   window record shows only the first three tabs carry the Workgroup's name); and the set couldn't take the window's
   name because one of its terminals (π - misc) had ended with the tab closed on the Mac. His words: "It should be the
   name of the window I gave it or the first tab, not the last"; "Keep the group name"; and, of the look, "One window
   entry".
   **Built for 0.4.681, uncommitted:**
   - The Mac window's layout name: its tabs' first Workgroup name, else its first tab's (`MacWorkspaceWindowController
     .layoutName`, `TerminalLayoutSnapshot.swift`); tested by `MacLayoutNameTests` (the selected tab's name was
     "brew-browser", the layout's "Glass Power Tools"; a grouped window keeps "Local Projects" whichever tab is chosen).
   - A set's name from the window elsewhere ignores terminals whose session ended (`TerminalWindowsElsewhere.name`);
     tested in `TerminalWindowNameTests`.
   - One window entry: each open terminal says which tmux session it shows (`GlassOpenSession.shows`, set by the
     terminal's tabs and lone sessions); `GlassActiveLayout.windows` takes what this device has open: a shown tab is
     `.shownHere(tab)`, drawn as an ordinary row that goes to that tab (`GlassActiveShownTabRow`); a window here that
     shows every running tab of a window elsewhere, and no other running session, is that window's `openHere`: "On Mac ·
     Open here", **Show**, Detach by swipe or menu, its attention bar; not drawn again as a row
     (`GlassActiveMachine.listedAsWindows`, `sessionRows`), still counted, not choosable in Select. Of two windows
     elsewhere showing the same sessions, the one its Mac's app holds takes it. Search finds a shown tab by its
     terminal's words too.
   **Checks (2026-12-02):** `GlassActiveLayoutTests` 3 new (12), GlassTerminal and GlassShell suites pass (1,539 and
   478), his tmux 14 sessions and 14 clients before and after. Eight deliberate breaks each caught
   (`<work>/active-machines/bite-one-entry.py` and the selection's), two naming breaks caught (`bite-names.py`). Docs:
   release notes 0.4.681, help (`library-connect.md`), D118 amended. On the way, `swift test` failed "missing Metal
   Toolchain": the shell's sandbox hid the toolchain's mount; run unsandboxed it built (a re-download of the component
   changed nothing).
