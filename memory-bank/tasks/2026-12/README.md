# 2026-12 tasks

- 2026-12-01 — [iPhone and iPad: full screen with a hardware keyboard, the bars over it and hiding on their own](2026-12-01_ios-auto-hiding-bars.md): his "auto-hide the interface elements for all of the modes after a couple of seconds. A tap or a mouse move brings them back, overlay style" and "make the terminal et al take full screen with our interface overlayed on it". No earlier record of the ask; the pinch for Show All Windows is the Mac's only. `GlassAutoHidingBars` on the terminal, desktop, database and editor; simulators only, uncommitted. (Earlier the same day, the agent tools' checks and 0.4.672: `../2026-11/2026-11-27_agent-tabs.md`.)
- 2026-12-01 — [His iPhone feedback on 0.4.673–0.4.674](2026-12-01_iphone-feedback.md): the phone never saw a hardware keyboard (its diagnostics file); six problems tracked: width, keyboard detection, a phone shrinking shared tmux windows, choppy scrolling, a search in Active, Mac window names in Active. Then (0.4.678) iOS's keyboard scales the terminal instead of shrinking its grid, half size at least, with a drag past that; reverted the same evening at his word, a new approach to come. Ghost windows and tabs from other devices after his Mac restarted: the Mac's log examined, cause not settled, a design for short-lived ones to put to him. 2026-12-02, at his "yes, build both": machines-first Active built (D118: windows as the machines confirm them, a Mac's through its app's Open Windows file), uncommitted; the keyboard slide (termio's way) being built by an agent in a worktree.
- 2026-12-02 — [iPhone feedback, items 3 and 7](2026-12-01_iphone-feedback.md): machines-first Active (D118) on his iPhone and Mac as 0.4.679 (Mac notarized, not released; its Open Windows file checked); the keyboard slide built by an agent, merged after review, suites pass, going on his iPhone as 0.4.680.
- 2026-12-02 — [iPhone feedback, item 7 again](2026-12-01_iphone-feedback.md): his "It failed" after a tab closed on the Mac: a Mac window named by its given name or first tab, an ended terminal no longer stopping a set taking the name, and his "One window entry" (a window here listed once as the window it shows, "Open here", Show, Detach; D118 amended). Suites pass, ten breaks caught; 0.4.681 on his iPhone and Mac (Mac notarized, not released).
- 2026-12-02 — [Vision Pro: the pointer stuck in a window's title and toolbar](2026-12-02_vision-pointer.md): a clear margin (0.4.682) didn't help; a pointer trace in the diagnostics file (0.4.683) showed visionOS moves the pointer only onto what takes input, and the window's glass took none; the glass takes it (0.4.684, on the headset). 2026-12-03: he says it's fixed on 0.4.687, and the headset's trace agrees. Glass 0 and the app-wide audit are still open.
- 2026-12-02 — [Active: an icon for each device a session is open on](2026-12-02_active-device-icons.md): his "Can we just add an 'open on' icon"; window rows, "Also in" rows and the one-window entry gone, each session once with its devices' icons, another device's window from the row's menu (D118 amended). 0.4.685.
- 2026-12-02 — [Active: windows and sets again, each with its device’s icon](2026-12-02_active-windows-and-sets.md): his "Window and Set should still be present!" and "Listed in each"; every window and set under each machine it has sessions on, this device’s included, its device’s icon, a session in two windows in each, "Not in a Window" for the rest, a window named only after its machine going by its first session (D118 amended a third time); 0.4.686
- 2026-12-02 — [Windows follow each other across devices](2026-12-02_windows-follow.md): his "more the tmux host leads" and "Yep, do these"; each session keeps its window on its machine (`@glass-window`, `@glass-window-name`), every device plans a three-way merge per window and does the others' changes quietly; Active lists one window on several devices once with each device's icon, and a tab open here shows its machine's line (D113 amended, phase 2); three independent reviews, 22 findings fixed; 0.4.687 installed on Mac, headset and iPhone, awaiting his look
- 2026-12-02 — [Bringing the Mac's tab features to Linux tmux hosts](2026-12-02_linux-hosts.md): his "the tmux host leads" and "scale the cool" to other server systems; a read-only survey of what is Mac only, Ubuntu 26.04's tmux and its control-mode crash fixes, a proposed order. Nothing built; parked as a future upgrade, B-F58 ("We really need to get the Apple ecosystem nailed").
- 2026-12-03 — [Mac: a tab clicked in the sidebar gives the keyboard to its terminal](2026-12-03_mac-tab-click-focus.md): his "Can we focus the terminal side on tab click?" The list kept the keyboard: always on a click on the tab already shown, sometimes on another. Reproduced and fixed in the macOS VM (`MacSidebarClickFocus`); double-click rename checked.
- 2026-12-03 — [Mac: AppleScript, in Terminal's words](2026-12-03_applescript.md): his "Can we take AppleScript instructions?", answered "Every tab, like Terminal": Terminal's dictionary and codes, every tab, refusals that say why, each script logged with its app; the Apple events entitlement for scripts run in tabs, as iTerm2 and Ghostty carry. The macOS VM found and confirmed the fix of a crash answering a new tab. 0.4.689 on the Mac.
- 2026-12-03 — [iPhone Duo: bars that hide stood like a laptop and with a keyboard; the pages' roles](2026-12-03_duo-bars-and-pages.md): his "the terminal top nav doesn't hide when idle" half folded, "hide the controls" on the wide display with a keyboard, and "The landscape dual pane view is a mess" (his choice "Library + what you open", D93 amended); the right page's terminal fits and scrolls; a floating bar's accessibility after a hide and a unit test's timing fixed (2026-12-04). 0.4.690 on the Vision Pro, iPhone and Duo, read back; the Mac stays 0.4.689. Then his "The half open pose has two orientations... did you test both?" (2026-12-04): not before; every suite run in every pose, and turning with a session open found three defects, fixed for 0.4.691 (the pages trade roles on a turn, one say about the status bar, nothing under Back the other way round), with a turn check that bites.
- 2026-12-04 — [A new document from the library's +, and ⇧⌘E off the Mac](2026-12-04_new-document-from-the-library.md): his "there's no GUI way to create a new editor. Verify?" (off the Mac only behind Projects' own +), then "do both": the + is a menu (Add Host, New Document) on iPhone, iPad and Vision Pro; ⇧⌘E in each Connections and editor window; the editor's unseen key buttons out of the accessibility tree. 0.4.692. Found: Projects missing from the Vision Pro tab column; the Duo simulator loses its first key.
- 2026-12-05 — [The iPhone's tab list as the sidebar's rows](2026-12-05_iphone-tab-list-tree.md): his "this needs the heirarchical view like the sidebar/ tabs" on the iPhone's flat tab menu; he chose the sidebar's rows (asked: menu can't indent). The name opens them in a popover, workers set in under their agent with the tree's lines; a row's hold for its menu; the name held for the shown tab's; VoiceOver says "worker of". 0.4.693.
- 2026-12-06 — [Backlog recheck against the code](2026-12-06_backlog-recheck.md): his "examine each finding against actual code and let's see how long the list is". Seven read-only agents, Claude's spot checks all held: about 157 open (34 his decisions, 22 his device or eyes, 25 defects ours, about 19 small, 23 unfinished pieces, 50 features, 3 unclear); about 20 recorded-open items are done or gone. Supersedes the 11-13 status note. Agent Room tracking proposed, nothing written there.
- 2026-12-06 — [A Mac's desktop: Screen Sharing, not Remote Desktop](2026-12-06_screen-sharing-for-macs.md): his "why can't we use apple's sharing here?" over a Mac's desktop saved as Remote Desktop ("Check the connection"), then "Yep, please, then install the latest build on all devices". A refused Remote Desktop asks the machine's Screen Sharing port (`RFBServerProbe`) and offers Use Screen Sharing; a new desktop for a Mac starts as Screen Sharing. 0.4.694.
- 2026-12-06 — [Scrolling a Mac over Screen Sharing](2026-12-06_screen-sharing-scroll.md): his "pinch to scroll doesn't work on the mac". Apple's scroll message moves a real Mac (the VM, probe `--scroll`); the real Mac app in the VM sends a trackpad scroll as it; new bitten test. His headset's log: its pinches were mouse presses on a Mac. D46 amended by him and built (0.4.695): pinch clicks, pinch-drag scrolls, hold-drag drags, palm toward right-clicks; 9 bitten tests; his try on the headset is the check.
- 2026-12-06 — [The website brought up to 0.4.695](2026-12-06_site-refresh.md): audit (55 of 113 files differ from the live 0.4.665 publish), privacy and security pages, product pages and help edited for 0.4.665's gaps and 0.4.666–0.4.695; pictures and release-time versions listed; not published.
- 2026-12-07 — [A Duo terminal's first row off the top, stood like a laptop](2026-12-03_duo-bars-and-pages.md): found taking his "1/2 fold terminal view" site picture (`duo-laptop-terminal`, on the contact sheet). With the keyboard up the fold deck's work kept a height measured too tall as the bars hid and went 17 points off the top; now as tall as the fold and placed from the top. Two deck tests extended, each shown to bite; deck suite 8/8 on the Duo simulator (its simulated hardware keyboard now off). At his word, 0.4.696 on his Duo (read back 14:02).
- 2026-12-07 — [A Duo's remote desktop below its band, stood like a laptop](2026-12-03_duo-bars-and-pages.md): his "Bring the top down to the bottom of the curve? ... Yep. Do it." The screen starts 40 points down, clear of the rounded corners; floating bars leave the tree while hidden, since accessibility's hit test at a re-shown Back found the library kept under the session. The desktop test bites both halves; deck suite 8/8; auto-hiding bars on Duo, iPhone and iPad Air pass. 0.4.697 on his Duo (15:11); both desktop takes on the contact sheet.
- 2026-12-07 — [The Duo laptop desktop at 30 points](2026-12-03_duo-bars-and-pages.md), his "try 30 and re-shoot it": in the tree and tested, not installed. The demo desktop is centred in its area, so the picture moved 5 points; putting an undersized desktop at the top in this pose proposed, waiting on his word. The never-idle runner stall traced to an unfinished UIKit view animation not on any window, still open.
- 2026-12-07 — [The Duo laptop desktop at the top](2026-12-03_duo-bars-and-pages.md), his "yes, put it at the top, keep 30": the surface sized to the picture at the top of the room above the fold, so drawing, touches and pointer agree; the desktop test fails on the centred tree; deck suite 9/9. A pointer test written and deleted (it passed on the centred tree too). Sheet republished with the top-placed takes.
- 2026-12-07 — [The tab list scrolls to every tab with the keyboard up](2026-12-05_iphone-tab-list-tree.md), from his Duo: "the tab switcher needs to scroll properly". The list kept a fixed 560 points in a popover the keyboard shrank to 323; now its height is ideal and maximum, not fixed. New `many-tabs` demo and test: passes on Duo and iPhone, fails every check on both with the fixed height. XCUITest on the Duo sends points measured from the app to the outer display.
- 2026-12-08 — [Shipping 0.4.698](2026-12-08_ship-0.4.698.md): his "Looks good. Ship it.", then **Full release**. Main pushed (`27572b20`, the feed `4998308b`, the site's status lines `c8485b81`); Mac v0.4.698 notarized, GitHub Latest, the files downloaded back identical, the feed's signature verified, installed on his Mac; TestFlight 698 iOS and visionOS VALID, What to Test read back, in Testers, waiting for beta review; the site provisioned by him and live (114 of 114, the feed, its zip and signature, the download links), an independent agent agreeing on every point; it found an 18 s hang in the shipped build (a pane's body asking tmux on the main thread with no timeout), open. One test failure settled before the commit: the defaults sweep listed all of Preferences per prefix on the main thread (old 61 s with two failures, new 38 s passing). The headset unreachable, so the site says it has 0.4.695.
- 2026-12-09 — [The tmux server check no longer waits on a busy server](2026-12-09_tmux-check-off-the-wait.md): his "yes fix it. I see a hang sometimes... It's disrptive". A pane's view asked tmux on the main thread, with no time limit, whether its server ran; a busy server stopped the app (18 s on 12-08; the wait in 16 of 101 sampled hangs). Now a socket that takes a connection, as tmux's own client decides it, is a running server, with no wait; otherwise tmux has 1 s, and no answer never takes the job out. Tests bite (5 mutations); the hang reproduced in the test VM with a stopped server and gone with the fix; 4,049 package tests pass. 0.4.699 on his Mac (12-09 11:19, read back, no crash reports, his tmux sessions kept). Committed `9a1583ed` and pushed at his word.
- 2026-12-09 — [Dependencies brought current, and macOS 27.3's privacy settings](2026-12-09_dependencies-and-27.3-permissions.md): his "update all dependencies and make sure that we're current on Apple's new permissions systems with 27.3b3". Pins, Sparkle 2.10.1, SwiftTreeSitter 0.10.0, SwiftTerm S7 (four advisories) and S8 (basic terminals no longer inherit the app's descriptors; Codex approved it after three rounds); grammars Markdown v0.5.4, SQL v0.3.13, PHP v0.25.2, Swift scanner fixes, JSON `254c42a` (checked against upstream by Antigravity). On a 27.3 guest, tab programs' folder prompts and hand-added folders verified; a help page for it. 4,056 package tests pass; 0.4.700 on his Mac, Duo and Vision Pro (read back). Committed and pushed at his word on 2026-12-10 (`901b71e1`; the site's device lines at 0.4.700 in `18350407`). The site was provisioned by him and is live: 115 of 115 files match, and an independent agent agreed. Released in 0.4.700 (below).
- 2026-12-10 — [Shipping 0.4.700](2026-12-10_ship-0.4.700.md): his "release it". The Mac's nineteenth release (0.4.699 and 0.4.700): GitHub v0.4.700 Latest, the feed entry `f7a3a455`, installed on his Mac; TestFlight 700 for iPhone and Vision Pro in beta review; the site provisioned by him and live (115 of 115). An independent agent confirmed the release, the feed and the site from raw sources.
- 2026-12-10 — [Siri and automation on iOS: an audit](2026-12-10_siri-automation-audit-ios.md): his "audit our Siri and automation footprint on iOS". 16 actions, 4 entities, 9 App Shortcuts, opt-in Spotlight, 3 widgets, 2 controls, Handoff. 13 findings: What's Open answers on a locked phone; machine names reach Siri with search off; the default Spotlight index; `openAppWhenRun` deprecated, with iOS 27's execution targets; no end-to-end test or device run; plus gaps for shortcuts and Apple Intelligence. His word, "yes do 1-4":
  - Fixes 1–4 are implemented.
  - 26 unit tests pass and bite.
  - Two App Intents Testing tests pass on the iOS 27.2 simulator (warm and cold boot) and bite.
  - Spotlight answered 20–44 s late after a cold boot, so turning off now clears the index in one call, with the
    newest update winning.
  - Ten ideas for the 27 releases are proposed.
  - Committed and pushed at his word, 2026-12-11. Not in a build on any device.
- 2026-12-13 — [The package tests clean up after themselves](2026-12-13_tests-clean-up-after-themselves.md): his
  "yes fix the tests to clean up".
  - **Before:** one run left 83 temporary folders.
  - **Folders:** `TestScratch` removes each test's folder when the test ends, and sweeps earlier runs' leftovers,
    which also covers the catalog's late lock. 15 suites use it.
  - **Preference files:** eleven direct defaults suites now go through `TestDefaults`; they had gathered 76–320
    files each. The migration suites use a whole UUID; 785 had gathered.
  - **Results:** 4,057 tests pass before and after. The new run left nothing but three race folders, which the
    sweep handles. The sweep was shown to bite.
  - **Cleared:** 1,352 old leftovers.
  - **Status:** checked for secrets, then committed and pushed at his word.
- 2026-12-13 — [glass's tools after a lead's review](2026-12-13_agent-tabs-review-fixes.md): his "yes, please" to
  three fixes.
  - **Wait:** under Claude Code (which moves a call to the background after two minutes), a wait runs as long as asked;
    the 240 s steps were glass's own registration.
  - **Words:** results go in files; an agent starts in its own permission mode, and how to start one that asks.
  - **Mode:** `list_tabs` and `glass list` show a Claude Code tab's permission mode, read from its footer.
  - **Found and fixed:** Claude Code 2.1.346 writes its folder-trust and question dialogs in lower case, which glass
    read as at rest (a send would have pasted into them); and with no mode set it starts in auto mode.
  - **Verified:** 4,062 tests (new ones shown to bite); in the VM with real Claude Code, `list_tabs` said `plan` and
    `auto`, a 300 s wait answered once, and interactively Claude Code backgrounded it at 120 s and delivered it at 300 s.
  - **Status:** committed and pushed 2026-12-15 at his "ship it!"; built as 0.4.701 with the Siri fixes; not released.
- 2026-12-15 — [the Coding Agent look rings the agent's plan limits](2026-12-15_agent-plan-limits-ring.md): his "hell
  yes build that" to a ring of the week left around the agent's mark, in each of this Mac's tabs.
  - **Read from:** each agent's own command, no login read: `claude -p /usage` in safe mode, Codex's app server,
    `agy usage --json`.
  - **Verified:** 4,093 tests (25 deliberate breaks each caught); live on his Mac, all three agents answered with no
    hook fired.
  - **Status:** 0.4.702 installed on his Mac, the Duo and the headset; committed and pushed 2026-12-17 at his word
    ("yes, commit plan limits, etc.!"), not released.
- 2026-12-16 — [an agent's tab opened as it closes another jumps to the bottom](2026-12-16_worker-tab-reused-name.md):
  his screenshot of a worker tab below its driver's other tabs; "the top tab spawns a new one and it shows up in the
  middle or at the bottom".
  - **Cause:** the agent closed a tab and opened another in one step; tmux gave the new session the closed one's
    name, and window following, knowing sessions by name, took it for the closed tab and put it last unwritten.
  - **Verified:** two new tests red before the fix and green after; the rollback line bites; 4,095 package tests pass.
  - **Status:** 0.4.703 installed on his Mac, the Duo and the headset (read back); committed and pushed 2026-12-17
    with Plan Limits, not released.
  - **Then (same note):** the headset's window held its tabs twice ("All of my windows in here are double tabs?");
    its order, written with every copy, moved tabs on every device. Following now counts a session once per window
    and closes the copy; Open as Tab In skips a session shown. 4,098 tests; 0.4.704 on his Mac (09:45).
- 2026-12-16 — [Vision Pro's orb dock rebuilt as a bar of every window](2026-12-16_vision-dock-column.md) (D119,
  0.4.705): began with "The main dock is showing out side of the display so I had to trick it into letting me click
  it".
  - **Cause:** visionOS grows a window up from its bar, and a column's default was 1,340 points; the dock's own late
    fit was also kept as a hand's. Reproduced in the visionOS simulator; a shorter column still rose out of view.
  - **Then:** he asked for a better design and chose the bar ("Yep, let's see a first"): always a row of every window,
    five sizes, sized by its content, up while Into the Dock is on, a window wanting him forward.
  - **Status:** all 19 dock UI tests pass; 4,108 package tests pass. 0.4.705 on his Mac, the Duo and the headset
    (00:58 on 12-17). Committed and pushed 2026-12-17 with 0.4.702–0.4.704 and Mermaid 13.0.0, not released.
- 2026-12-17 — [Focus Mode environments that move: Aurora and Contours](2026-12-17_focus-live-environments.md) (D120,
  0.4.706): his "let's experiment with this type of system for GTP focus modes", after a visualizer app's room
  effects; his choices "One of each" and "Time only".
  - **Built:** Aurora (Night Sky with two drifting, breathing curtains) and Contours (rings of light on his own room,
    sensed by ARKit, moving outward; the room shown through). Reduce Motion holds both.
  - **Found in the simulator and fixed:** the rings moved inward; opening straight into Contours opened partway.
    The simulator draws no dimming under a mixed space, so the dimmed room is for the headset.
  - **Status:** 30 tests, 19 breaks each caught; 4,121 package tests pass. 0.4.706 on his Mac and the Duo (21:02, read
    back); the headset on 12-18 at 17:16, read back. Uncommitted, not released.
  - **Settled 2026-12-18:** "holy smokes", and "I don't mind the effect": the jagged rings stay.
- 2026-12-18 — the dock's Connections alone (0.4.707), in the
  [orb dock's note](2026-12-16_vision-dock-column.md): "This is messy", then "Orb, no panel". Connections whole, no
  glass while the bar is empty, no second label; Connections stays open when a reopened terminal has something to say;
  the carry test's flaky order read fixed in the test (20 of 20). All 19 dock UI tests pass; 0.4.707 on his Mac and
  the headset (22:27, read back); the Duo out of reach.
- 2026-12-18 — [Focus Mode: the rest of the visualizer's list, grouped](2026-12-18_focus-room-effects.md) (D121,
  0.4.708): "Let's add the rest of the list from that feature. Separate them in the sector... room effects vs
  environments".
  - **Built:** Paint, Stained Glass, Wireframe on the room; Lava, Quicksilver, Anemone, Bubbles in it, clear of the
    windows; Tunnel and Dunes; In Your Room / Environments / Yours in Settings and the moon's menu.
  - **Found and fixed:** the moon's menu drew its groups without headings (one Picker's nested Sections); the full
    suite's two real-network timeout tests ran 10 s over while these suites held the main actor (now `nonisolated`).
  - **Status:** 30 unit tests, 28 breaks each caught; Focus UI tests pass; 4,138 package tests pass. 0.4.708 on his Mac
    and the headset (22:53–22:54, read back); the Duo out of reach for the hour its install tried (to 23:54), then
    installed at his "try now" (12-19 08:44, read back).
    Uncommitted.
- 2026-12-19 — [The host library's lock held across suspension](2026-12-19_library-lock-suspension.md) (0.4.709): found
  in the Duo's crash reports at his "try now", three 0xdead10cc kills (0.4.700, 0.4.701, 0.4.706), each a library sync
  inside `HostCatalogStore.transaction` with its App Group `flock` held.
  - **Built:** background time held across the lock (`HostCatalogSuspensionGuard`, UIKit's task in `GlassShell`); none
    in the background → no lock, `.suspending`.
  - **Found and fixed:** the first guard captured a nil `UIApplication` (made in the app's `init`) and refused every
    read; the iPhone simulator showed it before any build left the Mac.
  - **Status:** 2 tests, 5 breaks each caught; 4,140 package tests pass; iPhone simulator 7 named tasks begun and ended.
    0.4.709 on his Mac, the headset and the Duo (09:11, read back). Uncommitted.
  - **Afternoon, 0.4.710** (same note): a silent push waits for the syncs it starts (his "make it wait for the
    sync"); the full suite found gone libraries' listeners holding every later push, fixed; codex's review (c7cb532c,
    two rounds): a layout read dropped before its first pass, a limit counted from its timer, both fixed; nine breaks
    caught. The ten-terminal test counts dials; SwiftTerm S9 (a shell's exit status read too early; agy's review,
    3f9e647a). The pointer at Glass 0: [2026-12-02_vision-pointer.md](2026-12-02_vision-pointer.md).
  - **Committed** 0.4.706–0.4.710 as `cb4f7212` at his "Go ahead and commit" (pushed 2026-12-21).
  - **Late afternoon, 0.4.711:** Vision Pro's dock, depth only for a window that wants you, and Connections an orb's
    size (his words from the headset; D119 amended):
    [2026-12-16_vision-dock-column.md](2026-12-16_vision-dock-column.md), "Depth only for needs you". Uncommitted.
  - **Evening, 0.4.712 (D122):** at Glass 0 a Vision Pro window keeps 2% of its glass so the pointer can get in (his
    test on 0.4.709: "Verified. 2% works."), replacing 0.4.710's paint:
    [2026-12-02_vision-pointer.md](2026-12-02_vision-pointer.md). Committed with 0.4.711 as `43c64ff5` (pushed 2026-12-21).
- 2026-12-19 — [Vision Pro: the Keys button turns green where typing goes](2026-12-19_vision-keyboard-green.md)
  (0.4.714, D123): his "show me when the keyboard is focused so I don't have to thrash", "filling the keyboard tools
  icon green". UIKit's application key window ("LastOneWins") is the last to post didBecomeKey; watched from launch.
  0.4.713 lost Keys after a key chosen from it (a bar menu's window turns key; every button redrew); 0.4.714 observes
  only the holder. Simulator UI tests pass and bite. Committed `65757dfe` (pushed 2026-12-21). His look on the headset (2026-12-20): "That green
  keyboard is amazing."
- 2026-12-19 — [Allow Coordination from Vision Pro, iPad and iPhone](2026-12-19_coordination-from-devices.md) (0.4.715,
  D124): his "I can't ... set it to allow agents ... on vision OS". The Mac's switch on the other devices; each request
  signed with a key the Mac keeps in iCloud Keychain, run as `glass device` over the tab's SSH connection; the Mac opens
  the session if no tab shows it. Reviewed by Codex and a Claude agent; 1,723 unit tests, 19 breaks caught. The Mac on
  0.4.715; built again as 0.4.716, on all three. Committed `b1ac90f1` (pushed 2026-12-21).
- 2026-12-19 — [Agent tabs scattered after a relaunch](2026-12-19_agent-tabs-scattered.md) (0.4.716): his "Why are these
  all jacked now?!" tmux held four of his window's places twice (a write gave 9 of 16 sessions places); the Mac took that
  order at its launch. A window now writes a place for every session kept for it, and a Mac window keeps each agent's
  tabs after it. 1,730 unit tests; eleven breaks caught. On all three. Committed `b1ac90f1` (pushed 2026-12-21).
- 2026-12-20 — Documentation brought to 0.4.716 (his "update all of our documentation, help files, etc."): the release
  notes' overview, README, the site's home and Terminal pages, help index and sync page, SECURITY, PRIVACY, the App
  Store description (not uploaded) and systemPatterns. Site build passes; not published. Committed `c0a4809d` (pushed 2026-12-21).
- 2026-12-20 — 0.4.717: a pinch takes the keys on Vision Pro, so Keys turns green at the pinch, not the first key (his
  "it doesn't actually light up until I type in a window"; "On pinch is a great sub"). D123 amended. Unit and simulator
  tests pass; two windows not provable in the runner, so the headset decides. On all three; committed `c0a4809d`
  with the documentation (pushed 2026-12-21). Note:
  [2026-12-19_vision-keyboard-green.md](2026-12-19_vision-keyboard-green.md).
- 2026-12-20 — 0.4.718: an agent's tabs go where it goes (D125; his "do the kids follow?!", then "yes, make the kids
  follow everywhere"): Move Tab to New Window and drags on the Mac, and every move on Vision Pro, iPad and iPhone,
  carry the tabs its agent opened. 1,738 unit tests; nine breaks caught. Committed 2026-12-21, pushed 2026-12-21. Note:
  [2026-12-20_agent-tabs-follow.md](2026-12-20_agent-tabs-follow.md).
- 2026-12-20 — 0.4.719: an agent's tabs collapse under it (D126; his "'turn up' a tab with kids … Like a disclosure"):
  a click at the row's leading edge, where its bar is, or under its mark; the count of hidden tabs in place of the line,
  pulsing while one works; the bar the most urgent of them; a tab that needs you stays shown. Mac sidebar, Vision Pro's
  sidebar, the iPhone's tab list. 0.4.719's click reached nothing (his "doesn't seem to work?"); 0.4.720 fixes it (the
  Mac's `GlassAgentFoldClicks`), simulator fold tests pass, the Mac's click tested in a real list; on the Mac 17:46, the Duo 17:47; the
  headset out of reach. Committed 2026-12-21, pushed 2026-12-21. Note: [2026-12-20_agent-tabs-fold.md](2026-12-20_agent-tabs-fold.md).
- 2026-12-21 — A desktop's displays on iPhone, Duo and iPad (his "didn't we build in a multiple screen feature", then
  "Verify the display switching UI on iPhone and Duo/iPad?"): Desktop Settings ▸ This Window ▸ Displays ▸ Show passes
  a new UI test on the iPhone, the Duo folded and open in landscape, and the iPad (which also offers a window per
  display). Then both things found on the way fixed at his "Both, yes." (0.4.721): Done on every page of a window's
  Settings on iPhone and iPad, and Display Windows offered only where a display's window can open. Committed 2026-12-21, pushed 2026-12-21.
  Note: [2026-12-21_desktop-displays-ios.md](2026-12-21_desktop-displays-ios.md).
- 2026-12-21 — The Duo's keyboard under a desktop, a hang and a lost Mac session (his "It's a regression - the double
  keyboard/tools row is one example. The app crashed on device."): a terminal out of sight held the keyboard; the desktop
  took the keys inside every update; a picture made smaller by Automatic ended the session. Fixed in 0.4.722; the hang
  itself not reproduced. Committed 2026-12-21, pushed 2026-12-21. Note: [2026-12-21_duo-keyboard-owner.md](2026-12-21_duo-keyboard-owner.md).
- 2026-12-21 — A phone shows one of a computer's displays at a time (his "fails... both screens showing at once."): the main
  display first, a Displays button, the choice kept. 0.4.723. Committed 2026-12-21, pushed 2026-12-21. Note:
  [2026-12-21_phone-one-display.md](2026-12-21_phone-one-display.md).
- **2026-12-21 (0.4.724): a Magnifier for remote desktops on iPhone and iPad, and Trackpad on the Duo in every pose.** A
  round glass lens on the pointer, 2.5 times larger, from the remote's own pixels; 0.4.725: larger, less glass, and out of
  the way while text is typed on the device's keyboard. Committed 2026-12-21, pushed 2026-12-21. Note:
  [2026-12-21_desktop-magnifier.md](2026-12-21_desktop-magnifier.md).
- 2026-12-21 — [The terminal host stops when several local terminals start tmux at once](2026-12-21_terminal-host-race.md):
  cause reproduced in the macOS 26 and 27.3 VMs; fixed and tested, in 0.4.726. Committed 2026-12-21, pushed 2026-12-21.
- 2026-12-22 — [A black blink just after a Mac's desktop appears](2026-12-22_desktop-first-flash.md): a resized picture was shown
  blank before the Mac had painted it; now the last one stays until the new one is whole. Tested, committed 2026-12-22, in 0.4.726.
- 2026-12-22 — [Documentation and pictures brought to 0.4.725](2026-12-22_documentation-0.4.725.md): README, release notes,
  site pages, the App Store description and the memory bank; three pictures taken again. Not published.
- 2026-12-22 — [Show All Windows: All, Needs You, Finished](2026-12-22_show-all-windows-filter.md): his "Seems more like a filter,
  right?"; one filter with counts on the Mac, iPhone, iPad and Vision Pro, Around You included (D127). Tested, in 0.4.726.
- 2026-12-23 — [Active's sub-tabs, and the filter in a window's overview](2026-12-23_active-subtabs-grid-filter.md): his two
  reports from the Duo on 0.4.726. Fixed and tested, in 0.4.727 on all three devices.
- 2026-12-23 — [Choosing several files in the Editor, and deleting them](2026-12-23_editor-file-selection.md): his request;
  ⌘- and ⇧-click, Select by touch, Move to Trash with undo (D128). Tested, in 0.4.728 on all three devices.
- 2026-12-25 — [0.4.728 as the Mac's release, and the site's Get page](2026-12-25_release-0.4.728.md): his "New build now,
  feature updates, and so on"; released on GitHub, the site live, TestFlight 728 in beta review.
- 2026-12-26 — [`glass wait` tells pass from fail](2026-12-26_glass-wait-results.md): his request; exit statuses, and two
  ways a running or missed command read as ended or passed, fixed. Tested; 0.4.729 on the Mac and Duo.
- 2026-12-26 — [Perplexity among the recognised agents](2026-12-26_perplexity-agent.md): his request; its mark, and its state from
  its title, since tmux drops the question it asks before reporting.
- 2026-12-27 — [A terminal's selection reaches every Service](2026-12-27_services-selection.md): offered by one name for text,
  asked for by the older one, and given nothing; fixed (0.4.730, Mac).
- 2026-12-27 — [tmux ran out of open files](2026-12-27_tmux-open-files.md): 256 of them, full at 62 sessions; raised, and a
  terminal tmux turns away now stays and says so (0.4.731).
- 2026-12-28 — [Tabs whose sessions ended stayed](2026-12-28_ended-tabs-stay.md): on a Mac showing another's terminals, a tab
  behind the one in front never heard its session end; its manager closes it now (0.4.732).
- 2026-12-29 — [Agent tabs on servers](2026-12-29_agent-tabs-servers.md): his "yes, build both, Mac to server first" (D129). Both
  parts built in the Mac's app, reviewed by a separate agent, its findings fixed; tested on throwaway servers (0.4.733).
