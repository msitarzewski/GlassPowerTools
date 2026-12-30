# Active context

Where the work is now. Rewritten 2026-09-27; the session-by-session log it replaces is in git
history, and each piece of work's evidence is in its task note under `tasks/2026-09/`.

## State: release preparation; features only at the owner's ask while he tests

The owner decided on 2026-09-26 to stop adding features and prepare the first public release.
All four capabilities (terminal, databases, remote desktops, editor) and the shell are built; see
`progress.md` for what is verified and how.

**Authorization in force:** local edits, tests, builds and local commits for release preparation and for
what the owner asks while testing ("go with your recommendations, commit each piece as it lands"). Mac builds
are installed over the running app when ready (the owner, 2026-10-08: "install mac builds when ready since we
have tmux"), except while he says he is working in it.
**Not authorized without the owner's explicit word:** pushing, opening pull requests or issues
upstream, deploying the site, the git history rewrite, anything touching real servers (SSH and database tests
use the disposable test VM only).

## Release-prep checklist

| # | Item | State |
|---|---|---|
| 1 | Licences and acknowledgements | done (`2026-09-26_licensing-and-acknowledgements.md`) |
| 2 | Dependency refresh | done within reach: point releases, SwiftTerm 1.20 (D48), swift-nio 2.104.0, swift-log 1.16.1; tree-sitter 0.27 and swift-crypto 5 blocked upstream (`techContext.md`) |
| 3 | Public-release audit fixes | done (`2026-09-27_release-audit-fixes.md`) |
| 4 | Memory bank curated | done; quotes paraphrased; `.brain/` untracked |
| 5 | README, SECURITY, CONTRIBUTING, building guide, release notes | done; brought current with the code 2026-10-17, and `RELEASE-NOTES.md` added |
| 6 | Upstream contributions (swift-nio-ssh, Citadel) | drafted locally for the owner's review; nothing sent |
| 7 | Help, site and the Mac release path (D38, D39) | built (`2026-09-27_help-site-and-updates.md`); the Sparkle key made and the site live (2026-10-18); the Developer ID profiles and CloudKit's production schema done, and the dry run passed; remaining: the first release run, after the repository is public |
| 8 | History rewrite, then the first push | only on the owner's word. Scanned 2026-10-18: today's tree is clean (one test fixed, de0610d); old file versions, the session log once committed and about 20 commit messages hold private details (the specifics are in `.private/`, never committed). Then, at his word, main became the checked rewrite (history kept, private values replaced, cited commit ids translated; 799 commits). The original history is archived outside the repository, a pre-push hook refuses anything descending from it, and `origin` pushes main only (details in `.private/`). **Pushed 2026-10-18:** github.com/msitarzewski/GlassPowerTools is public, main only; README, description, website and private vulnerability reporting set; the site says the source is public. Further pushes still on his word |
| 9 | App Store listing (iPhone, iPad, Vision Pro) | started 2026-10-18 at his word ("free, start now"): the listing's text and App Store Connect answers in `Documentation/AppStore/`, `PRIVACY.md` and `SUPPORT.md` rendered by the site build, the app's privacy manifest (`App/PrivacyInfo.xcprivacy`, missing until now), and screenshots from `Tools/Screenshots/store_shots.sh`. Committed at his word; 0.4.480 to TestFlight (the iPad database fix and the manifest); the site staged. 1.0 when it ships, TestFlight stays 0.4.n. Accessibility audit approved and done (2026-10-18, five naming fixes; labels not yet declarable). The iPhone Duo checked on every page and six problems fixed; the largest text sizes fixed at his word (2026-10-19), then the terminal's 28-point maximum, text following the system size, and the iPad editor's wider file list (same day); a wrapped paste joined again (`2026-10-19_wrapped-paste.md`). All of these, the page tour, the framed-screenshot tools and D83 (tmux tabs as control-mode clients, `2026-10-19_tmux-scrollback.md`) committed at his word on 2026-10-19; 0.4.483 holds them. TestFlight next, on his word. Open for him: a demo server for App Review, the France encryption declaration, an App Store Connect API key (lets the listing, builds and TestFlight groups be set from here). Proposed, not started: translations (the app is English-only). Task note `tasks/2026-10/2026-10-18_app-store-listing.md` |

## 2026-12-30 — RESUME HERE: agent tabs on servers (D129), 0.4.733

- **His words:** "yes, build both, Mac to server first". An agent in an allowed tab on the Mac opens and drives tabs on servers he
  allows; an agent on a server does so on that server only. Built, reviewed by a separate agent, its findings fixed, tested on
  throwaway servers. Task note: `tasks/2026-12/2026-12-29_agent-tabs-servers.md`.
- **Where it is:** 0.4.733 on the Duo and, at his word, on the Mac (2026-12-30, both read back, no crash reports). The Vision Pro
  wasn't reachable in two hours of trying; install it when it is awake. Committed and pushed at his word 2026-12-30; no release.
- **His windows didn't come back at that install.** Not this build: macOS's preferences service (`cfprefsd`) had run out of open
  files the night before, so Glass read no settings and started as if new. It keeps a folder open for every settings name that
  is removed, as our tests do for each test; their runs that night are the likely cause. The service restarted at his word, all
  3 windows and 16 terminals came back. **Next, his ask ("We can't have this happen to users though"):** Glass has to come
  through an unreadable settings service, and our tests must stop using it up. Until then, no test runs on his Mac.
- **Then his to do:** Allow Coordination on his server's tab, and give the agent there the banner's words. Nothing has been put
  on any real server.
- Next, if he wants: the headset, iPad and iPhone as drivers; an agent's server tabs drawn under their lead on other devices.

## 2026-12-28 — tabs whose sessions ended stayed, dead, on another Mac

- **His words:** "when I asked a tab to close its glass tabs, it got confused and left dangling tabs disconnected but still
  visible and unusable." Only a tab's view heard its shell end, and a Mac has a view only of the tab in front. Now the
  terminal's manager closes it. Built and tested as 0.4.732, on the Duo and Vision Pro; on no Mac yet, and the Mac
  *showing* the tabs is the one that needs it. Committed at his word 2026-12-29; no release.
  Task note: `tasks/2026-12/2026-12-28_ended-tabs-stay.md`.
- The Mac restarted that evening, so its tmux started afresh under 0.4.731.

## 2026-12-27 — tmux's open-file limit, and terminals that closed without a word

- **His words:** "fix it correctly - I'll have to restart soon enough and it can take place then." Built and tested as
  0.4.731, read back on the Duo and Vision Pro (which has 0.4.729 with it), and on the Mac since 2026-12-28 with his
  yes: its tmux and all 59 sessions kept running, no crash report. Committed at his word 2026-12-28. The Mac's tmux takes the new limit
  when it next starts, at his restart; check the new one's limit after that, read-only. Task note: `tasks/2026-12/2026-12-27_tmux-open-files.md`.

## 2026-12-27 — a terminal's selection reaches every Service

- **His words:** "Just fix it, I'll test it later." Fixed; 0.4.730 on the Mac (read back, no crash report). Committed at his word 2026-12-28.
  He tried a real Service and it works (2026-12-28). Task note: `tasks/2026-12/2026-12-27_services-selection.md`.

## 2026-12-26 — `glass wait` tells pass from fail

- **His words:** "yes, fix pass/fail in glass wait". Built and tested in the VM's real app.
  Task note: `tasks/2026-12/2026-12-26_glass-wait-results.md`.
- **Then:** "let's add perplexity to the detectable agents before we do this". Both are in 0.4.729. Task note: `tasks/2026-12/2026-12-26_perplexity-agent.md`. His word, 2026-12-26: "yes,
  commit, push, and install it on all my devices"; no release.
- **Done, 2026-12-26:** pushed as `256eab91`; 0.4.729 read back on the Mac and the Duo, no new crash reports. The Vision
  Pro got it within 0.4.731 on 2026-12-27. Not yet seen: a real signed-in Perplexity turn.

## 2026-12-25 — 0.4.728 released

- **His words:** "New build now, feature updates, and so on. Update the readme, all docs, and release notes. commit, push,
  and prepare the site update." Task note: `tasks/2026-12/2026-12-25_release-0.4.728.md`.
- **Out, 2026-12-25:** GitHub v0.4.728 (Latest) at `a8842062`, the site and the Mac's update feed (checked live: 116 of 116
  files). TestFlight build 728 for iOS and visionOS is in the Testers group, waiting for Apple's beta review.

## 2026-12-24 — 0.4.728 installed (files selected and deleted in the Editor)

- **0.4.726** built and installed at his word ("build and install it on all my devices", 2026-12-23), which ended "no new
  builds right now". On the Mac and the Duo (11:00) and the headset (14:09), read back, no new crash
  reports, every tmux session attached again. Full unit run before it: 3,857 tests passed.
- **In 0.4.728 (on the Mac, Duo and headset 2026-12-24, read back; `5d5fc031`, pushed; not a release):** the Editor's file list picks several files and deletes them (D128, his request
  2026-12-23): `tasks/2026-12/2026-12-23_editor-file-selection.md`.
- **In 0.4.727 (on the Mac, Duo and headset 2026-12-23, read back; `154e41c0`, pushed; not a release):** his two reports from the Duo on 0.4.726: Active listed an agent's tabs flat in a window
  open on the device itself, and a window's own grid had no filter. Both fixed:
  `tasks/2026-12/2026-12-23_active-subtabs-grid-filter.md`. Open: a tab the device hasn't connected yet says nothing of its
  agent, so Needs You can't count it.
- **In 0.4.726:** the terminal host kept when terminals open together (`c3f5db7c`, pushed) and no black
  blink as a Mac's desktop appears (`7d921f3c`, pushed 2026-12-22). The host fix acts when tmux next starts: the server
  running since 2026-12-18 has no host and can't be given one.
- **In 0.4.726:** Show All Windows filters to All, Needs You or Finished on every platform (D127, his
  "Seems more like a filter, right?"): task note `tasks/2026-12/2026-12-22_show-all-windows-filter.md`. Committed
  `1cf6e15d`, pushed. Not yet looked at on a device: Around You and the Mac's Tab key above all.
- **Documentation** (his "let's take a minute to update all documentation, the readme, and any screen shots that need
  it"): task note `tasks/2026-12/2026-12-22_documentation-0.4.725.md`. The site is not published.

## 2026-12-21 (night): the Magnifier, and Trackpad on the Duo in every pose (0.4.724–0.4.725)

- **His words:** "yes, make Trackpad the Duo default for Desktop ... I'd LOVE a Lupe icon that I can tap that puts a
  magnifier under the mouse cursor as I move it. blur the edges like glass (on iPhone/iPad)."
- Task note: `tasks/2026-12/2026-12-21_desktop-magnifier.md`.
- **His verdict:** "I like it. I'd like a little less glass on the lupe, and a little larger. When switching to the built
  in keyboard, we should either hide the lupe or figure out how to follow the cursor." Done in 0.4.725.
- **Committed** 2026-12-21 at his word ("yes, commit them all"): 0.4.718–0.4.725, pushed 2026-12-21.

## 2026-12-21 (night): a phone shows one of a computer's displays (0.4.723)

- **His words:** "fails... both screens showing at once." A phone starts on the main display, a Displays button switches,
  and the choice is kept. Task note: `tasks/2026-12/2026-12-21_phone-one-display.md`.
- **Answered:** Trackpad as the Duo's default pointer in every pose: yes (0.4.724).

## 2026-12-21 (evening): the Duo's keyboard under a desktop, and a hang (0.4.722)

- **His words:** "It's a regression - the double keyboard/tools row is one example. The app crashed on device."
- **Found:** the lower bar was a terminal's, waiting on the Duo's other page and holding the keyboard; the desktop took
  the keys inside every SwiftUI update; and a Mac's picture made smaller by Automatic ended the session (twice that
  day in the Duo's diagnostics file). Task note: `tasks/2026-12/2026-12-21_duo-keyboard-owner.md`.
- **Not reproduced:** the hang itself (watchdog 0x8BADF00D, in the desktop's taking of the keys inside an update). That
  call no longer runs in an update; watch the Duo's crash reports.
- **Installed:** the Mac and the Duo 17:07; the headset when reachable. Every test passes (task note).
- **Committed** 2026-12-21 with 0.4.718–0.4.725.

## 2026-12-21: Done on every Settings page; Display Windows only where windows open (0.4.721)

- **His words:** after the display-switching check (`tasks/2026-12/2026-12-21_desktop-displays-ios.md`), asked
  whether to fix the two things found on the way: "Both, yes."
- **Changed:** `GlassSettingsSheet` (Done in the environment; `glassSettingsPage(_:)` on every page),
  `GlassSettingsSections.pushList`, the iOS page lists of the Desktop, Database and Terminal sheets;
  `DesktopWindowSettings.offersDisplayWindows` hides Display Windows on the Connection page and All Desktops on a
  phone, and the Connection page with it for an RDP desktop. Help (`desktop-sessions.md`,
  `desktop-display-and-scaling.md`), release notes 0.4.721. `UITests/DesktopDisplaysOnIOSUITests.swift` gains the
  second test.
- **Found:** on the Duo's folded outer screen a page's title and Done are a top bar that scrolls away with the page
  (Back stays in the column beside the time); scrolled back up, Done returns. The system's layout there.
- **Verified:** both tests pass on iPhone, iPad and the Duo folded and open; six breaks caught
  (`<work>/kb-green/displays-breaks2.zsh`). 0.4.721 built for all three platforms; on the Mac and the Duo 15:54 (read
  back, no new crash report); the headset waiting to be reachable (`<work>/install-721-devices.zsh`).
- **Next:** his try on the Duo; the headset install. Committed 2026-12-21.

## 2026-12-20 (evening): an agent's tabs collapse under it (0.4.719–0.4.720, D126)

- **His words:** "We should be able to 'turn up' a tab with kids to simplify the tab display. Like a disclosure." His
  answers: count in place of the line down from the mark, a click at the far left where the status bar is; the count
  pulses; a hidden tab that needs you shows on its own. Task note `tasks/2026-12/2026-12-20_agent-tabs-fold.md`.
- **Changed:** `GlassAgentFold` and friends in `GlassAgentTree.swift` (the family rule moved there as
  `GlassAgentFamily`); the Mac sidebar, Vision Pro's sidebar and the iPhone's tab list; saved with the tab on the Mac
  and in the devices' reopen record.
- **0.4.719 didn't work** (his "doesn't seem to work?", on the Mac): the press never reached the button anywhere; on the
  Mac the bar is outside the row's view; the row's words and Selected also named the fold control (Vision Pro: six
  rows for four). 0.4.720 fixes all three (`GlassAgentFoldClicks` on the Mac). Simulator UI fold tests pass on Vision Pro
  and iPhone; the Mac's click tested in a real offscreen list; breaks caught (16 + 5); `GlassShellTests` 528.
- **Installed:** 0.4.720 on the Mac 17:46 and the Duo 17:47 (read back, no new crash report); the headset was out of
  reach for six hours and is still on an older build.
- **Next:** his try of the click; the headset when in reach (`<work>/install-720-devices.zsh`). Committed 2026-12-21.

## 2026-12-20 (later): an agent's tabs go where it goes (0.4.718, D125)

- **His words:** "If I open a tab with kids in a new window... do the kids follow?!" (they didn't), then "yes, make the
  kids follow everywhere". Task note `tasks/2026-12/2026-12-20_agent-tabs-follow.md`.
- **Changed:** `TerminalAgentFamily`; the Mac's Move Tab to New Window and drags; `TerminalTabMoves.move` and `gather`
  for Vision Pro, iPad and iPhone. 1,738 unit tests; nine breaks caught.
- **Done:** iPhone move UI tests 2 of 2 (iPhone 18 Pro, iOS 27.2); 0.4.718 built for all three, the Mac installed 15:44
  (read back, tmux kept); the Duo (read back). The headset out of reach; its installer waits. Committed 2026-12-21.

## 2026-12-20: a pinch takes the keys on Vision Pro (0.4.717)

- **His words, on the headset:** the green Keys button "doesn't actually light up until I type in a window - which is
  what started the whole feature"; offered a pinch that takes the keys: "On pinch is a great sub". D123 amended.
- **Changed:** `TerminalPinchForKeys`, `ReviewingTerminalView.pinchTakesTheKeys`/`windowBecameKey`/`pressesBegan`.
  Unit tests 10 of 10 (four breaks caught), `GlassTerminalTests` 1,732, simulator ornament 15 and selection 8 pass.
- **Open:** the headset decides the two-window case (the runner can't pinch a second window). Read its file after use:
  "pinch takes the keys", "window became key", "key arrived where the keys weren't known to go". The copy loop
  `<work>/kb-green/copy-headset-log.zsh` copies it (run again; it waits for the headset). 0.4.717 on all three (the
  Mac 12:57, the headset 13:15, the Duo 13:32). Committed with the docs sweep as `c0a4809d` at his "go ahead"
  (2026-12-20); pushed 2026-12-21.

## 2026-12-19 (night, later): agent tabs scattered after a relaunch (0.4.716)

- **His words, with a picture of his Mac window after 0.4.715 installed:** "Why are these all jacked now?!" Each agent's
  tabs under another agent. Task note `tasks/2026-12/2026-12-19_agent-tabs-scattered.md`.
- **Cause:** tmux held four of the window's places twice (a write gave 9 of its 16 sessions places, after 16:56); the
  launch took the machines' order. Who wrote it isn't known (info logs not kept); likely a device holding only 9.
- **Changed:** `TerminalWindowFollowing.writing` (a place for every session kept for a window) and
  `keepingAgentsTogether` on the Mac (following's order, drags, restore). 1,730 unit tests; eleven breaks caught.
- **Done:** 0.4.716 built for all three; the Mac installed 18:56: his window regrouped and tmux's places 0 to 15, unique
  (both read back read-only). The Duo installed 0.4.716 18:57, the headset 19:34 (read back; the headset's one report, 11:26 on 0.4.709, is an
  iconservices fault the app ran through, not a crash).
- **Committed** 0.4.715–0.4.716 as `b1ac90f1` at his word ("yes, commit both", 2026-12-20); pushed 2026-12-21.
- **His look at 0.4.714 on the headset (2026-12-20):** "That green keyboard is amazing."
- **Documentation brought to 0.4.716 (2026-12-20), at his "update all of our documentation, help files, etc.":** the
  release notes' overview (0.4.700 → 0.4.716: Allow Coordination from devices, tabs kept under their agent, the plan
  ring, the green Keys button, eleven moving Focus Mode environments, Vision Pro's dock as a bar, the 2% floor,
  background sync), README, the site's home and Terminal pages, the help index and sync page, SECURITY (the
  device-request trust path), PRIVACY (the key, the coordination label), the App Store description (local only;
  uploading needs his word) and systemPatterns (a section for agent tabs, order, D124, D123). The site builds (9 pages,
  44 help pages, links checked); not published. Uncommitted.
- **Next:** his try of Allow Coordination on the headset (the Mac's AgentTabs log watched: nothing arrived yet); whether to
  close the two phase-2 gaps.

## 2026-12-19 (night): Allow Coordination from Vision Pro, iPad and iPhone (0.4.715, D124)

- **His words, from the headset:** "I can't create a new terminal on [his Mac] and set it to allow agents. In fact I
  can't see that feature at all ... on vision OS to be clear"; then "yes, commit both and build the coordination from
  the headset and ios". 0.4.713–0.4.714 committed `65757dfe` (pushed 2026-12-21). Task note
  `tasks/2026-12/2026-12-19_coordination-from-devices.md`.
- **Built:** the switch in the tab menu and Get Info on visionOS, iPadOS and iOS; a request signed with a key the Mac
  keeps in iCloud Keychain, bound to that run of the Mac's app, run as `glass device` over the tab's SSH connection;
  the Mac takes them one at a time, opens the session if no tab shows it, checks again, signs back what it did, and
  writes `@glass-coordination 1` for listings. Committed `b1ac90f1` (pushed 2026-12-21).
- **Reviewed twice:** Codex (11 findings, 10 changed; its shell failed and it read files with computer use on his
  screen, 17:33-17:46 local; he was told) and a Claude agent reading files only (one more change, the 25 s deadline; the rest are
  D124's known limits, two of them in agent tabs since phase 2).
- **Done locally:** `GlassTerminalTests` 1,723; 19 breaks of the final code caught. Release x3 built; the Mac installed
  18:20 (0.4.715 read back, tmux intact, key log "here", `glass device` refusing two bad requests correctly).
  `install-715-devices.zsh` stopped before installing anything; 0.4.716 went to both devices instead.
- **Next:** his try on the headset; whether to close the two phase-2 gaps (a program running
  `glass` inside an allowed tab's tmux session is taken for it; a dribbling connection holds the socket's queue).

## 2026-12-19 (evening): the Keys button green where typing goes (0.4.714, D123)

- **His words, from the headset:** "Sometime the keyboard still doesn't focus and I end up thrash pinching ... The
  simple solution is to show me when the keyboard is focused"; of the look, "filling the keyboard tools icon green";
  the pinch's Paste/Select/Select All menu: "Keep it". Task note `tasks/2026-12/2026-12-19_vision-keyboard-green.md`.
- **Built and seen in the simulator:** `TerminalKeyboardHolder` (GlassTerminalEmulator), watched from the app's init;
  `TerminalKeysMenu(keyboardOwner:)` on Vision Pro's bar. UI tests pass and bite; unit 8, six breaks.
- **0.4.713 lost Keys after a key chosen from it** (the whole ornament class found it): a bar menu makes its own
  window key, and every Keys button redrew. 0.4.714 observes only the holder; 0.4.713 reached the Mac only.
- **0.4.714 done locally:** ornament class 15 of 15, terminal unit 1,700, Release ×3; `install-714-devices.zsh` running
  (0.4.712's and 0.4.713's stopped). The Mac stays on 0.4.713 while he works on it from the headset.
- **Open question to him:** agent tabs from the headset. Allow Coordination is Mac-only, on local tabs; proposed a
  headset command that asks the Mac's app (over the existing SSH connection) for a local tab with coordination on,
  plus the switch on Mac tabs opened from Active. Not started. When the headset is back: copy its diagnostics
  file for today's thrash ("keyboard taken", "window became key", now "window resigned key"). 0.4.711–0.4.712 committed
  `43c64ff5` (pushed 2026-12-21); 0.4.713 uncommitted.

## 2026-12-19 (evening): a window keeps 2% glass at Glass 0 (0.4.712, D122)

- **His test on the headset (0.4.709):** at Glass 0 "the cursor never enters the terminal window", at 13% "it works
  perfectly"; asked for the lowest, "2%. Users will have to deal", then "Verified. 2% works." 0.4.710's 0.2% paint
  never reached the headset; 0.4.712 replaces it with `GlassWindowGlass.pointerGlass` (2%) where a window takes the
  pointer. Task note `tasks/2026-12/2026-12-02_vision-pointer.md`; help (`site/help/library-settings.md`) says what 0
  draws.
- **Next:** 0.4.712 Release (`<work>/build-712.sh`) and the band UI test (`<work>/pointer-glass0/ui-glass0.zsh`, name
  `floor`), then its bite; the Mac install; `install-712-devices.zsh` (six hours; 0.4.711's installer was stopped).
  Uncommitted: 0.4.711 and 0.4.712.

## 2026-12-19 (late afternoon): Vision Pro's dock, depth only for needs you (0.4.711)

- **His words, from the headset:** "I don't see a pattern in the use of depth. The Connection icon is siginificantly
  smaller than the orb for a machine?"; then "yes, depth only for needs you, Connections same size". D119 amended;
  task note `tasks/2026-12/2026-12-16_vision-dock-column.md`, "Depth only for needs you".
- **Built:** Connections an orb's size; orbs 1.5 points apart and dots 2–3 points off their orb (glass on glass needs
  some, and only depth orders a name over what it crosses); a window that wants you 48 points × scale. Five breaks
  caught; GlassShell 518 pass; before/after pictures from the visionOS 27.2 simulator sent to him.
- **Next:** 0.4.711 Release (`<work>/build-711.sh`); the Mac install; `install-711-devices.zsh` waits six hours for the
  headset and the Duo (both away). Uncommitted (0.4.711 only; 0.4.706–0.4.710 are `cb4f7212`).

## 2026-12-19 (afternoon): a push waits for its syncs; the pointer at Glass 0; SwiftTerm S9 (0.4.710)

- **His words:** "yes, make it wait for the sync. Also the cursor is still trapped in the bottom ornaments … Like quit
  the app frustrating. Please solve this", "this is vision pro the cursor trap"; then "Do you need to enlist
  reviewers? agy, codex? Use what you need!"
- **Push wait:** built and reviewed twice by codex (Agent Room c7cb532c); the full suite found listeners of gone
  libraries holding every later push (fixed: `notices(for:)`); codex found a layout read dropped before its first
  pass (fixed) and a limit counted from its timer (now a deadline). Nine breaks caught. Patterns: `systemPatterns.md`,
  "A silent push waits".
- **Pointer at Glass 0:** a 0.2% paint under every window that takes the pointer. UI test before/after on the visionOS
  27.2 simulator: 0/0 fails, 1/2 passes. Headset unreachable all afternoon: his window's Glass and the pointer on the
  device not seen (`tasks/2026-12/2026-12-02_vision-pointer.md`).
- **Settled in the full suite:** the ten-terminal test now counts dials (it timed a busy main actor); a shell's exit
  status read too early (SwiftTerm **S9**, reviewed by agy, 3f9e647a: the exit handler carries its own process ID,
  the wait is off the main queue; "Exited" for an unknown status). Full suite 4,150 pass before round two.
- **Second rounds (both):** nothing high or medium; every low taken (task note). GlassShell 516, nine breaks again;
  SwiftTerm 91 + 792.
- **Installed:** 0.4.710 Release (`<work>/build-710.sh`) on his Mac 13:33, read back 710, tmux's 24 sessions kept, no
  crash reports. The headset and the Duo unreachable; `install-710-devices.zsh` retries an hour from 13:32.
  **Next:** read that log and the devices' crash reports when they land; his try of the pointer on the headset.
  Committed `cb4f7212` at his "Go ahead and commit" (from the headset, away; pushed 2026-12-21). Next, his: the dock's
  depth has no pattern, and Connections is much smaller than a window's orb (asked him which way).

## 2026-12-19 (morning): the library's lock held across suspension, a crash on the Duo (0.4.709)

- **Task:** `tasks/2026-12/2026-12-19_library-lock-suspension.md`. At his "try now" 0.4.708 went on the Duo (08:44, read
  back). Its crash reports: three 0xdead10cc kills (12-14 on 0.4.700, 12-15 on 0.4.701, 12-18 on 0.4.706), each with a
  library sync inside `HostCatalogStore.transaction`, whose `flock` is in the App Group container; nothing held
  background time, and the silent push handler returns before the sync runs.
- **Built:** `HostCatalogSuspensionGuard` (store asks before the lock, gives back after the unlock; no time in the
  background → no lock, `.suspending`), UIKit's named background task in `GlassShell`, every shell store through
  `catalogStore(at:writerID:)`. The first version captured a nil `UIApplication` (made in the SwiftUI app's `init`) and
  refused every read; the iPhone simulator showed it, fixed before any build left the Mac.
- **Validation:** 2 new tests, 5 breaks each caught (before and after the async change); full suite 4,140 pass; iPhone
  simulator: library loads, 7 named tasks created and 7 ended; visionOS simulator builds. The background path itself is
  shown only by the Duo staying free of these reports.
- **Installed:** 0.4.709 on his Mac (09:11:45), the headset (09:11:47) and the Duo (09:11:52), read back; no new crash
  reports. **Next:** watch for 0xdead10cc on the devices; from 12-18, his look on the headset. Not done, for
  his say: the push handler waiting for its sync. Uncommitted (0.4.706–0.4.709); a commit needs his word.

## 2026-12-18 (night): the dock's Connections alone (0.4.707) and the rest of Focus Mode's list (0.4.708, D121)

- **Dock (`tasks/2026-12/2026-12-16_vision-dock-column.md`, "Connections alone, and staying open"):** his "This is
  messy" picture, his choice "Orb, no panel". Built and in the snapshot `<work>/snap-707`: Connections whole and scaled
  with the bar, no glass while the bar is empty, no second label; Connections stays open when a reopened terminal has
  something to say. The carry test's one-in-five failure was its own (sorting by minY first); it now reads along the
  line: 20 of 20. All 19 dock UI tests pass from the snapshot; 0.4.707 on his Mac and the headset at 22:27, read back.
- **Focus Mode (`tasks/2026-12/2026-12-18_focus-room-effects.md`, D121):** his "Let's add the rest of the list from that
  feature. Separate them in the sector... room effects vs environments"; the jagged rings stay. Built: Paint, Stained
  Glass, Wireframe (drawn on the room), Lava, Quicksilver, Anemone, Bubbles (in it, clear of the windows by
  `FocusWindowsAhead`), Tunnel, Dunes; groups In Your Room / Environments / Yours in Settings and the moon's menu.
  30 unit tests pass, 28 breaks each caught; Focus UI tests pass (the moon's menu lacked headings: fixed); full suite
  4,138 pass after both Focus suites went `nonisolated` (on the main actor they made two network timeout tests run
  over). 0.4.708 on his Mac (22:53) and the headset (22:54), read back; the Duo out of reach for the hour its install
  tried (`<work>/install-708-devices.zsh`, 178 tries to 23:54); on the Duo at his "try now" (12-19 08:44, read back). Docs: release notes 0.4.707–0.4.708, help, PRIVACY, Info.plist's
  Surroundings reason, D120 settled, D121.
- **Next:** his look on the headset (Paint's strength, Wireframe's green, objects beside him rather than ahead); the
  Duo (done 12-19). Uncommitted; a commit needs his word.

## 2026-12-17 (evening): Focus Mode environments that move, Aurora and Contours (0.4.706, D120)

- **Task:** `tasks/2026-12/2026-12-17_focus-live-environments.md`. His "let's experiment with this type of system for
  GTP focus modes", then "One of each" and "Time only". Authorized: the experiment through builds and installs. Not a
  commit.
- **Built:** Aurora (Night Sky with two curtains on their own spheres, turned and brightened every frame) and Contours
  (the room shown through, ARKit's sensed mesh drawn with rings from the head moving outward; world-sensing reason in
  Info.plist). Reduce Motion holds both. Help, release notes 0.4.706, D120.
- **Found in the simulator and fixed:** the rings moved inward (RealityKit's texture offset moves the texture); opening
  straight into Contours opened partway (the scene chose its immersion before it saw the environment; now
  `FocusEnvironmentStage.open`). The simulator draws no `.systemDark` under a mixed space; the dimmed room is for
  the headset.
- **State:** 30 tests, 19 breaks each caught; full suite 4,121 pass. 0.4.706 built for all three; on his Mac and the
  Duo (21:02, read back); the headset on 12-18 at 17:16 (out of reach the night before), read back, no crash report. Documents brought up to date at his ask:
  PRIVACY (Surroundings), README, the site's home and terminal pages, product and system notes, toc. He said no
  pictures yet.
- **Next:** his judgement on the headset (D120's "Not decided"). Commit only at his word.
- **Found, not investigated:** the headset's jetsam report: 0.4.705 at 2.4 GB while suspended (`<work>/headset-crashes/`).
- **Before this, same day:** 0.4.702–0.4.705 and Mermaid 13 committed `da7f342e` and pushed at his word.

## 2026-12-16 (evening): Vision Pro's orb dock rebuilt as a bar of every window (0.4.705, D119)

- **Task:** `tasks/2026-12/2026-12-16_vision-dock-column.md`. Began with his report of a vertical dock whose top stood
  out of sight; the cause was found (visionOS grows a window up from its bar; the dock's own late fit kept as a hand's).
  He then asked for a better design altogether and chose option A, the bar: "Yep, let's see a first." Authorized:
  implementation, tests, builds, installs. Not a commit.
- **Built (Vision Pro only):** `GlassOrbBar` (geometry file): always a row, every window, five sizes (Settings ▸
  Appearance ▸ Orbs ▸ Dock Size), sized by its content (`.contentSize`, the frame outside the look too), up while Into
  the Dock is on, restoration on; a window wanting him forward and full strength. The column, Show Every Window,
  vertical side and hand resize are gone there. The Mac's dock is unchanged. Help, release notes 0.4.705, D119 written.
- **State:** 0.4.705 on his Mac (23:45, read back, no crash or hang) and the Duo (read back 705, no crash). The
  headset took it at 00:58 on 12-17 from the detached `<work>/headset-crash-and-install.zsh` (devicectl "App
  installed"; out of reach again, so not read back; a 23:55 jetsam report, before the install, has the app the
  largest process at 2.4 GB while suspended, not killed: not investigated). Full suite 4,108 pass after fixing Mermaid 13.0.0's acknowledgements (a build's
  pre-action took it; D35's 2026-12-16 note); the installed builds predate that fix. Unit tests pass and bite. Simulator: the bar at each size, its window its size (after a fix: `GlassNativeWindowFrame`
  fills, so visionOS had opened it at 1280 × 720), growth about its middle, a ringing tab's orb forward. The two dock
  UI test classes, 20 tests, all pass after fixing what their first run found: an orb's place lost as its window came
  back (`GlassOrbDockOrder.note`), an end arrow left up over glass (`GlassOrbDockRoom.step/more`), the bar taking
  connection requests and alerts from Connections (`glassCarriesOutRequestsWithoutConnections`, the Duo's gate; the
  last run's reopen goes through it too), and a race in the carry demo. The Mac's dock builds its list the same way
  and would lose places with its Show Every Window on: not changed, to tell him.
- **Committed and pushed 2026-12-17** at his "yes, commit plan limits, etc.!": 0.4.702 (Plan Limits), 0.4.703,
  0.4.704, 0.4.705 and the Mermaid 13.0.0 update. Not released. Told him: "moves forward" is depth, not reordering;
  the Mac dock's order loss with Show Every Window on (not changed).
- **Next (his ask the same message):** "let's experiment with this type of system for GTP focus modes, to!": live
  visionOS effects in the style of a room-sensing visualizer he had researched (effects painted on the room's
  mesh, and fully immersive scenes), for the app's Focus Mode.

## 2026-12-16 (late morning): a window never keeps a session twice (0.4.704)

- **Task:** the second section of `tasks/2026-12/2026-12-16_worker-tab-reused-name.md`. His headset pictures: one
  window's sidebar with each tab twice, and "weird shuffling". From his Mac's tmux (read only): the headset restored
  that window with the copies (they predate this build) and wrote one place per copy, moving tabs on every device.
- **Fix:** `TerminalWindowFollowing` counts a session in two tabs of a window once and names the copies
  (`Plan.extras`, `extraCopies`); `TerminalWorkerFollower.doHere` closes them on every platform, sessions running on;
  `addTmuxSessions` skips a session the window shows. Which path first made the copies isn't proven (headset asleep).
- **State:** APPLY. 4,098 tests (new ones bite, each half broken in turn); 0.4.704 built for all three; on his Mac at
  09:45 (read back, no crash report, no place moved), the headset at 09:46 and the Duo at 09:47 (each read back).
  Uncommitted. Not yet seen: the headset closing its copies once the app is opened. The Mac's order the
  headset wrote at 09:16 stands until he drags that window's three agent tabs back once.

## 2026-12-16 — earlier: an agent's tab opened as it closes another stays under its agent (0.4.703)

- **Task:** `tasks/2026-12/2026-12-16_worker-tab-reused-name.md`. His screenshot: an agent's tab sat below the other
  tabs, away from its agent's; "the top tab spawns a new one and it shows up in the middle or at the bottom".
- **Cause:** the agent's transcript showed `close_tab` and `open_tab` in one step both times; tmux gave the new session
  the closed one's name, and window following (`TerminalWindowFollowing`), knowing sessions by name, took it for the
  closed tab: no place on its session, so put last and never written.
- **Fix:** `State.made` remembers when tmux made each window's sessions; a session listed under a remembered name but
  made at another moment is forgotten for that window first (`forgettingRemade`), so it arrives here and is written
  where it was opened. A refused write rolls `made` back too.
- **State:** DOCS. Two new tests red before, green after; the rollback line bites; 4,095 package tests pass. 0.4.703
  (it carries 0.4.702's uncommitted Plan Limits too) installed at 06:35 on his Mac, the Duo and the headset, each
  read back; no crash report; every tab re-attached in place. Not committed (needs his word); not yet seen live. A read-only recorder of his tmux places runs until about 10:10
  (`<work>/tabs-0516/watch.py`, `stream.log`).

## 2026-12-15 (evening) — earlier: the Coding Agent look rings the agent's plan limits (0.4.702, installed)

- **Task:** `tasks/2026-12/2026-12-15_agent-plan-limits-ring.md`. His idea, mocked up on a private canvas, then "hell
  yes build that": around the agent's mark in the Coding Agent background, a ring of the week's allowance left and a
  thin ring for the 5-hour window, in this Mac's tabs; on by default, **Plan Limits** under Look turns it off; Get
  Info's Plan line from the same reads.
- **How it reads:** each agent's own command, never a login: `claude -p /usage` (safe mode: no MCP servers, no hooks;
  no session kept), Codex's app server `account/rateLimits/read` (input kept open: `GlassSpawn.converse`), `agy usage
  --json` (the group of agy's set model). Every ten minutes while a ring shows, after a turn at most every two.
- **State:** DOCS. New: `AgentPlanLimits.swift`, `macOS/AgentPlanLimitsStore.swift`, `GlassSpawn.converse`, the
  ring in `TerminalAgentBackdrop`, the setting, Get Info, help, RELEASE-NOTES 0.4.702. 4,093 tests pass (25 deliberate
  breaks each caught); live on his Mac all three agents answered. 0.4.702 installed at 21:11 on his Mac, the Duo and
  the headset (read back). Not committed (needs his word); the ring not yet seen on a screen.
- **Noticed:** my probe runs of plain `claude -p /usage` (before safe mode) fired his Claude SessionStart/End hooks,
  which report to Agent Room: a few short "claude" sessions from scratch folders may show there.

## 2026-12-15 — earlier: glass's tools after a lead's review, shipped as 0.4.701 (his "ship it!")

- **Task:** `tasks/2026-12/2026-12-13_agent-tabs-review-fixes.md`. Three changes from a lead agent's review of the tab
  tools: Claude Code's waits run as long as asked (no 240 s steps); the descriptions say results go in files and
  agents start in their own permission mode; `list_tabs` / `glass list` show a Claude Code tab's mode. Found on the
  way and fixed: Claude Code 2.1.346's lower-case folder-trust and question dialogs weren't read as needing you.
- **Verified:** 4,062 tests pass, the new ones shown to bite; the VM end-to-end with real Claude Code 2.1.346 (modes
  listed; a 300 s wait answered once; backgrounded at 120 s and delivered at 300 s interactively).
- **State:** committed and pushed 2026-12-15 at his "ship it!", with RELEASE-NOTES' 0.4.701 entry (it also carries the
  Siri fixes, `a42f29ac`) as `b1c1efbd`. 0.4.701 installed on his Mac and the Duo at 07:00, and on the headset at 15:33
  after a day out of reach (`<work>/install-701-vision-wait.zsh`), each read back. Not released: his call.

## 2026-12-13 — earlier: the package tests clean up after themselves (committed and pushed at his word)

- **Task:** `tasks/2026-12/2026-12-13_tests-clean-up-after-themselves.md`, his "yes fix the tests to clean up".
- **Done:**
  - `TestScratch` (four identical copies) is used by 15 suites.
  - Eleven direct defaults suites now go through `TestDefaults`.
  - The migration suites use a whole UUID.
- **Results:**
  - 4,057 tests pass before and after.
  - The run after the change left only three race folders, which the sweep removes.
  - The sweep was shown to bite.
  - 1,352 old leftovers were removed (logged in `<work>/temp-leaks/`).
- **Next:** nothing pending on this. Optionally, stop the catalog's late transaction from making the race folders.
- **Also 2026-12-12, his word:** `<work>` is mine to maintain. It was cleared of 252.6 GB of build output, leaving
  261 GB free on his disk.

## 2026-12-11 — earlier: Siri fixes 1–4 built, tested, committed and pushed (his "yes commit and push")

- **Task:** `tasks/2026-12/2026-12-10_siri-automation-audit-ios.md`.
- **His word, 2026-12-10:** "yes do 1-4". He also asked for ideas for the 27 releases; ten proposals are in the note,
  and none is approved. On 2026-12-11: "Continue the other Siri work".
- **Done:**
  - What's Open requires unlocking.
  - Names follow Show Machines in Search.
  - A named Spotlight index that is cleared in one call, where the newest update wins.
  - `supportedModes` and `allowedExecutionTargets`.
  - Help, privacy and the settings footer updated.
- **Tests:**
  - 26 unit tests pass and bite.
  - Two App Intents Testing tests pass on the iOS 27.2 simulator, warm and from a cold boot, and bite.
  - The build's metadata confirmed: auth 2, allowedTargets.
  - macOS and visionOS Debug builds succeed, with the same metadata.
- **Not on any device:** he declined. The headset already had 0.4.700 (700); he had thought it was a build behind.
- **Also 2026-12-10/11:** 153 copies of the app were registered with Launch Services, giving 30 Open With rows. They
  are now unregistered, and at his word 102 throwaway copies (19.3 GB) were deleted from `<work>`. Mac builds are
  unregistered after building.
- **Next:**
  - The ideas from the note, when he picks one.
  - A build with these fixes, to TestFlight or a device, only at his word.

## 2026-12-10 — earlier: shipping 0.4.700 (his "release it"), then the audit

- **Task:** `tasks/2026-12/2026-12-10_ship-0.4.700.md`. **Released and checked twice:** the GitHub release, the feed
  and the site (an independent agent agreed on every claim). TestFlight 700 is waiting for Apple's beta review. **Authorized by him** ("release it", after being told the
  Mac download, feed and TestFlight were 0.4.698): commit and push main; the Mac release (notarized, GitHub v0.4.700,
  the feed); TestFlight 700 (What to Test, Testers, beta review); staging the site. The server's provision step is his.
- **Done:**
  - `995b3ec7` (notes, pages) pushed.
  - GitHub v0.4.700 Latest (notarized, downloaded back identical).
  - The feed entry `f7a3a455` (its signature verified, a changed byte fails).
  - Installed on his Mac 16:17 (the release binary, no crash reports, the terminal host kept).
  - TestFlight 700 iOS and visionOS: What to Test, in Testers, WAITING_FOR_REVIEW.
  - Site built at `f7a3a455` and staged, 115 of 115.
- **Waiting:** his provision step, then the live checks and an independent check. Uncommitted: the ship note's
  progress, this file, the index, toc and the audit note.
- **Audit done, his next ask** ("audit our Siri and automation footprint on iOS"):
  `tasks/2026-12/2026-12-10_siri-automation-audit-ios.md`, 13 findings, no code changed; waiting for his choices.

## 2026-12-09 — earlier: dependencies brought current, and macOS 27.3's privacy settings (committed and pushed 2026-12-10)

- **Task:** `tasks/2026-12/2026-12-09_dependencies-and-27.3-permissions.md`, from his "update all dependencies and make
  sure that we're current on Apple's new permissions systems with 27.3b3". **Authorized:** the local work; committing,
  pushing, releasing and publishing the site wait for his word.
- **Done:** 11 remote pins and Sparkle 2.10.1; SwiftTreeSitter 0.10.0 (exact); SwiftTerm S7 (1.21.0's four advisories)
  and S8 (a basic terminal's shell no longer inherits the app's descriptors; found through a failing test, which is
  fixed too); acknowledgements regenerated. On a macOS 27.3 guest: a tab program's folder prompt names Glass Power
  Tools and its grant reaches the program; a folder added by hand in Files & Folders reaches a running tab at once.
  Full Disk Access with a running host and System & App Protection Override were not verified (the VM's VNC frames
  garble). New help page `site/help/terminal-privacy.md` (built, not published).
- **Grammars:** Markdown v0.5.4 and PHP v0.25.2 unmodified, SQL the v0.3.13 build with our leak fix, Swift with three
  upstream scanner fixes, JSON `254c42a`; each fix shown to bite. swift-nio-ssh's baseline commit and Citadel's
  wording corrected.
- **Second models** (his suggestion, through glass tabs and Agent Room project sentry): Codex reviewed S8 three times
  and approved it; Antigravity fact-checked the help page twice and the grammar claims against upstream (all
  confirmed; two wording fixes taken). Codex is reviewing the new tests and scanner backports.
- **Codex's second review** (scanner backports, the SQL `free`, the new tests): approved; its two test gaps fixed and
  proven by forcing plain-text highlighting; three wording fixes. LiveDesktop's pins now match the main package's.
- **Full suite with every change in:** 4,056 pass. **Release builds 0.4.700** succeeded for macOS, iOS and visionOS.
  **Installed on his Mac** 19:19: 0.4.700 read back, the built binary, no crash reports, tmux sessions kept (this
  session's among them: the tabs are tmux, so a Mac install never ends them).
- **Duo and headset:** 0.4.700 installed 19:21, read back from each device.
- **2026-12-10, at his word** ("yes commit and push, publish the site"): the five product pages' device lines say the
  Mac, the Duo and the Vision Pro had 0.4.700 on 2026-12-09. Committed and pushed: `901b71e1` (the work) and
  `18350407` (the device lines). He provisioned the site.
- **Live and checked twice:** 115 of 115 files match the build, with no extra files on the server. An independent
  agent built GitHub's main in a clean copy: 116 of 116 requests matched. The new page is in the index, the sitemap,
  `llms.txt` and search, and its anchors resolve. No "0.4.695" remains. The feed and downloads are still 0.4.698.
- **Waiting for his word:** a release.
- **The 27.3 guest** (`glasspowertools-mac27`, tart) is stopped; it and its 26 GB restore image are still on disk.

## 2026-12-09 — earlier: the tmux check fix, 0.4.699 on his Mac (committed 9a1583ed and pushed)

- **Task:** `tasks/2026-12/2026-12-09_tmux-check-off-the-wait.md`, from his "yes fix it. I see a hang sometimes...
  It's disrptive". **Authorized:** the fix and a Mac install (his standing rule); commit, push and release wait.
- **Done:** `MacTmuxService` finds the server by its socket taking a connection, as tmux's client does, with no wait;
  tmux asked only otherwise, for 1 s; no answer never takes the job out. Service tests pass and bite (five mutations);
  the hang reproduced in the test VM with a stopped server and gone with the fix; full package 4,049 pass (Xcode 27.3,
  its Metal toolchain downloaded today).
- **Installed:** 0.4.699 on his Mac 2026-12-09 11:19, read back, no crash reports, his tmux server and sessions kept;
  the Duo and the headset keep 0.4.698 (nothing changed for them). Next: his hang watcher's log over the coming days.
- **Headset:** 0.4.698 installed 2026-12-09 09:05 at his word. The site still says it has 0.4.695.
- **Committed and pushed** at his word: `9a1583ed`, with the 0.4.698 ship records. Not released.
- **Follow-ups found:** other main-thread tmux calls with no time limit (agent-tab links at launch, a pane's glass
  notice, a new tab's claim), none seen as a long wait yet.

## 2026-12-08 — earlier: 0.4.698 released and live (Mac, feed, site), TestFlight 698 in beta review

- **Task:** `tasks/2026-12/2026-12-08_ship-0.4.698.md`, from his "Looks good. Ship it." and **Full release**.
  **Authorized by him:** commit and push main, the Mac release, TestFlight 698, staging the site; the server's
  provision step is his.
- **Done and checked:** main at `27572b20` (0.4.672–0.4.698), `4998308b` (the feed entry) and `c8485b81` (the
  site's status lines), all pushed. GitHub v0.4.698 Latest with the notarized disk image, zip and checksums,
  downloaded back identical; the feed's EdDSA signature verifies. Installed on his Mac (15:57, the release's binary,
  no crash reports). TestFlight 698 iOS and visionOS VALID, What to Test read back, in Testers, waiting for Apple's
  beta review. Site built at `c8485b81` and staged, 114 of 114 matching. All 4,043 package tests pass after the test
  defaults sweep was fixed (it held the main thread; proven both ways).
- **Live, checked twice:** he provisioned the site; 114 of 114 live files match, the served feed is the committed
  one with its zip and signature verifying, the download links give the release's disk image; an independent agent
  agreed on all eight questions.
- **Found by the check, awaiting his word:** a local pane's view body asks tmux whether its server runs on the main
  thread with no timeout; tmux answered slowly at 16:15 and the app hung 18 s (ship note, Open).
- **Headset:** 0.4.698 installed 2026-12-09 09:05 at his word and read back (it was locked at first; the install
  needs it worn and unlocked). The site still says it has 0.4.695 until the next site publish, at his word.
- **Waiting:** Apple's beta review of TestFlight 698.
- **Uncommitted:** the records after `c8485b81` (the ship note, progress, the index, toc, this file), to go with the
  live check's record at his word.
- **Release worktrees:** `<work>/release-622-tree` (Mac, at `27572b20`; its older copied changes saved in
  `<work>/release-698/release-622-tree-before/`) and `<work>/release-650-tf-tree` (TestFlight, at `27572b20`).

## 2026-12-06 — earlier: 0.4.695 (D46: pinches on a Mac's desktop) on the Mac, Duo and Vision Pro, waiting for his try on the headset; committed in `27572b20` and released in 0.4.698

- **Site and docs brought up to 0.4.695 (2026-12-06, local, not published):** `tasks/2026-12/2026-12-06_site-refresh.md`.
  Privacy and Security pages, the four product pages, 20 help articles, the help index. Open for him: publishing with
  the next release.
- **The site's 48 pictures re-shot (2026-12-06), waiting for his direction:** in `<work>/shots-695/new`,
  shown old beside new on a private contact sheet (artifact) with seven frames marked for him; `site/static/shots`
  untouched until he says which to use. Picture-taking fixes along the way (probe patches only for their test, Finder's
  windows closed in the VM, the demo's Active kept, auto-focus off for the carousel, the shop on the Duo's pages):
  the task note's "Pictures re-shot" section. Raised for him: a dark strip before the fold on the Duo's database page.
  **2026-12-07:** a 49th, new at his word, the Duo half folded like a laptop with the terminal above the fold and the
  keyboard below (`duo-laptop-terminal`), on the sheet for where it goes. Taking it found and fixed the terminal's
  first row going off the top there with the keyboard up (`GlassFoldDeck`; two deck tests extended, each shown to
  bite; deck suite 8/8 on the Duo simulator, whose simulated hardware keyboard is now off). At his word, 0.4.696 on
  his Duo (read back 14:02); the Mac and Vision Pro keep 0.4.695 (the deck is iOS only). His try owed.
  **Then 0.4.697** (his "Bring the top down to the bottom of the curve? ... Yep. Do it."): the laptop desktop starts
  below its band, clear of the corners; floating bars leave the tree while hidden (accessibility's hit test had found
  the library kept under the session). On his Duo (read back 15:11); both desktop takes on the sheet for his choice.
  Open: the library under a Duo session stays in the accessibility tree (Duo note, 2026-12-07 desktop section).
  **Then "try 30"** (in the tree, not installed): the screen at 30 points; the demo desktop is centred in its area, so
  its picture moved 5 points (55 down, against 59). Waiting on his word for the proposal to put an undersized desktop
  at the top in this pose. The never-idle stall investigated, still open (Duo note). Pictures at 30 and 40 on the sheet.
  **Then 0.4.698** (his "yes, put it at the top, keep 30", then "the tab switcher needs to scroll properly" from his
  Duo, open, keyboard up): a picture that doesn't fill the room above the fold sits at the top of it (the surface sized
  to the picture); the phone's tab list takes the popover's room and scrolls (it was held at 560 points). Sheet
  republished with the top-placed takes, the 40-point one removed. Both proven (each test fails without its change);
  on his Duo, read back 20:37; the Mac and Vision Pro keep 0.4.695 (both changes iOS only). His try owed. To ask him:
  with the band shown at 30 it covers the remote's top 10 points. Details: Duo note and tab list note.

- **Scrolling a Mac over Screen Sharing (his "pinch to scroll doesn't work on the mac"):** Apple's scroll message
  moves a real Mac, and the real Mac app sends a trackpad scroll as it (both in the macOS VM). His headset's log: its
  trackpad's scrolls reached the Mac; his pinches were clicks and drags on a Mac. He amended D46 ("the facing palm"
  right-clicks, "pinch, hold, drag is normal"); built as 0.4.695, his try on the headset is the check (read the
  `pinch-*` notes in its Screen Sharing log). Five light terminal hangs on the headset in 0.4.693, unsymbolicated.
  `tasks/2026-12/2026-12-06_screen-sharing-scroll.md`. TestFlight upload of 0.4.694 still waits for his word.

- **A Mac's desktop (2026-12-06, his "why can't we use apple's sharing here?", then "Yep, please, then install the
  latest build on all devices"):** his desktop for a Mac was saved as Remote Desktop and refused ("Check the
  connection"). Built: a refused Remote Desktop asks Screen Sharing's port and offers Use Screen Sharing; a new desktop
  for a Mac starts as Screen Sharing. `tasks/2026-12/2026-12-06_screen-sharing-for-macs.md`. Not answered yet: whether
  to rename `<glass>/memory-bank` so Agent Room's scanner sees the glass repos again.
- **Backlog rechecked against the code (2026-12-06, his "examine each finding against actual code and let's see how
  long the list is"):** `tasks/2026-12/2026-12-06_backlog-recheck.md` is now the status of every item (about 157 open;
  about 20 recorded-open items done or gone; a list of stale records to correct). He suggested Agent Room to track it:
  its GlassPowerTools project exists (scan unreadable since 11-08: the scanner stops at `<glass>` since that
  folder got a `memory-bank` that day; cause in the recheck note, fix his call); nothing written there until he says how.
- **He traded his iPhone for the Duo (owner, 2026-12-05: "iPhone is no more. I traded it for the Duo. So simulators
  only from now on.").** Device installs go to the Duo and the Vision Pro (and the Mac); a plain iPhone is tested in
  simulators only. The entries below that name "his iPhone" are history.

- **0.4.693** (`tasks/2026-12/2026-12-05_iphone-tab-list-tree.md`): his "this needs the heirarchical view like the
  sidebar/ tabs" on the iPhone's flat tab menu; he chose the sidebar's rows. The name opens them in a popover, each
  agent's workers set in under it with the tree's lines; a row's hold for its menu; the name held for the shown tab's.
  Verified on the iPhone and Duo simulators, three breaks caught. Release built for iOS and visionOS, macOS compiled;
  on his Duo at 18:34 (reads back 0.4.693 693, no app crash). The Vision Pro stayed unreachable;
  `tmp/install-when-reachable-693.zsh` installs the built app when it appears (twelve hours) — read its output and the
  version back, then check crash reports. (The iPhone was dropped from it: traded for the Duo.)
- **His Duo's log (2026-12-05):** `log collect` needs a cable and root; he ran a `devicectl` sysdiagnose (it needs a
  person to accept Apple's notice), unpacked in `<work>/duo-device-logs/sysdiagnose-1205-1252/` (personal
  data: delete when he says). No app crash in it; he has not said what he was looking for.

- **0.4.692** (`tasks/2026-12/2026-12-04_new-document-from-the-library.md`): his "there's no GUI way to create a new
  editor. Verify?" — true off the Mac but for Projects' own + — then "do both": the library's + is a menu (Add Host,
  New Document) on iPhone, iPad and Vision Pro, and ⇧⌘E opens a new editor there with a keyboard. The editor's unseen
  key buttons are out of the accessibility tree. Verified on the four simulators, three breaks caught. Release builds
  succeeded. **Installed on his iPhone and Duo at 19:20, read back 692**, by `tmp/install-when-reachable-692.zsh` (all
  three were unreachable when the builds finished). The Vision Pro stayed unreachable for the watcher's three hours:
  install the built app (`tmp/dd-vision/Build/Products/Release-xros`) when it is back, and read it back.
- **Open for him:** the Vision Pro library shows eight of its nine tabs; Projects, the ninth, is missing (since
  Tailscale became a panel). A layout decision for the headset.

- **0.4.691, installed on his iPhone and Duo, read back 691** (same task note, "Both orientations"): his question "The half open pose has two orientations...
  did you test both?" No: half open, the pages suite had run on its side only, the deck suite upright only, the bars
  suite in neither, and no test turns the phone. Found and fixed by turning with a terminal open: the session left
  beside "Nothing Is Open Here" after laptop → book, the library in front after book → laptop (pages now trade roles,
  `GlassPageFocus`); the status bar kept by the waiting page after book → laptop (pages agree on it); the terminal
  and a remote desktop under Back on its side the other way round (`readDeviceInsets`). Two UI tests that passed or
  failed for the wrong pose fixed. Verified so far: unit tests, the turn check (`tmp/duo/turn-check.zsh`), the
  no-keyboard bars test failing with the column fix undone; every suite in every pose (`tmp/duo/matrix.sh`; the
  deck's two hardware-keyboard failures as on d073e035), the bars suite on iPhone 17 Pro and iPad Air, and the
  SwiftPM suite (4,012, all pass). Release builds for iOS, visionOS and macOS succeeded. Seen, not settled: the
  deck's tab picture drawn squashed after one particular first turn (simulator).
- **Open for him:** turn his Duo between book and laptop with a session open; whether the bars should also hide half
  open on its side without a keyboard (they stay, as before).
- **0.4.690** (`tasks/2026-12/2026-12-03_duo-bars-and-pages.md`), his Duo asks of 2026-12-03: bars hide stood like a
  laptop (his "Nice") and with a keyboard on the inner display; side by side the library and what it opens (his
  choice, D93 amended); the right page's terminal fits and scrolls. Found on the way: a floating bar lost
  accessibility's hit test after a hide (grouped), VoiceOver's rows didn't follow a finger scroll, and
  `TerminalCommandSecretsTests.speed` failed beside Release builds (now interleaved). UI suites pass on the Duo
  simulator in every pose except two deck tests that need Device Hub's hardware keyboard off (his to do; they fail
  the same on d073e035); 4,009 unit tests pass. Installed and read back 690 on the Vision Pro, iPhone and Duo at
  about 01:30; the Mac stays 0.4.689 (nothing changes it).
- **Open for him:** try the Duo (laptop pose, pages, the right page's terminal); switch off Device Hub's hardware
  keyboard (Simulator setting) so the two deck tests can run; whether the page handle should hide with the bars.

- **0.4.688** (`tasks/2026-12/2026-12-03_mac-tab-click-focus.md`): a click on a tab in the Mac sidebar gives the
  keyboard to its terminal. Installed on the Mac; headset and iPhone stay on 0.4.687.
- **0.4.689** (`tasks/2026-12/2026-12-03_applescript.md`): his "Can we take AppleScript instructions?", answered
  "Every tab, like Terminal". Terminal's dictionary (`Platforms/macOS/GlassPowerTools.sdef`, `MacScripting.swift`);
  the Apple events entitlement and usage text for scripts run in tabs, as iTerm2 and Ghostty carry. 20 tests, 44
  breaks bite, the suite's 4,003 pass, the macOS VM ran every word (it found and confirmed the fix of a crash when a
  new tab was answered). Installed 12:50, read back 689, no crash report. Help `site/help/terminal-applescript.md`.
- **Open for him:** his first script from his terminal or an agent gets macOS's Automation prompt once.
- Nothing committed, pushed or released; the last release is 0.4.665.

## 2026-12-02: machines-first Active built; the keyboard slide being built by an agent

- **His word:** "yes, build both": (A) the iPhone keyboard slide, termio's way (grid stays the keyboard-hidden one, so
  tmux is never resized; text full size; the drawing moves up just enough to keep the cursor's row and two above it
  over the keyboard and chips; no drag; a hardware keyboard means no slide); (B) machines-first Active, his layout 2.
  0.4.678 isn't live (checked twice), so it stays on his iPhone until these builds; both go on his iPhone and Mac to
  try, nothing released.
- **B built, uncommitted (D118; task note `tasks/2026-12/2026-12-01_iphone-feedback.md` item 7):** Active lists the
  other devices' windows under each machine as the machines confirm them; a Mac's window only while its app runs and
  holds it (`~/Library/Application Support/Glass Power Tools/Open Windows`, read by every listing). Help updated.
  Unit suites pass, seventeen breaks caught, the script checked live on the test VM. Not yet: a real device reading a real
  Mac's file (comes with the install).
- **A in progress:** a background agent in the worktree `<work>/wt-keyboard` (baseline copies in
  `<work>/wt-keyboard-base/`); owned files `SwiftTermHostView.swift`, `SwiftTermScale.swift`,
  `TerminalWindowView.swift`, `UITests/TerminalOnScreenKeyboardUITests.swift`, a new `TerminalKeyboardSlideTests.swift`.
  On its report: review its diff against the baseline, copy into the main tree, verify.
- **0.4.679 on his iPhone (2026-12-02, at his word "ios is back. please deploy there"):** B only, without the keyboard
  slide; the Release build started after the last source edit; installed with devicectl, read back as 0.4.679 (679).
  The keyboard slide goes on as 0.4.680 once merged.
- **Mac 0.4.679 installed (2026-12-02 09:47):** the release clone `<work>/release-622-tree` synced to HEAD + the whole
  working diff + untracked (compared equal), `release-mac.sh 0.4.679 679` notarized and stapled, its appcast entry
  reverted (equal to HEAD), installed detached, read back 0.4.679 (679), no crash report. `Open Windows` written 12 s
  after launch (pid, 3 windows). Nothing pushed, released or deployed.
- **A merged (2026-12-02):** the agent's five files reviewed and copied in (`TerminalWindowView` reindented, code
  unchanged); GlassTerminal and GlassShell suites pass (1,538 / 475), tmux 14/14 before and after. Release notes
  (0.4.680), help (`terminal-sessions.md`, the on-screen keyboard bar), task note item 3, progress updated.
  Keyboard UI suite 4/4 from the main tree. 0.4.680 on his iPhone, read back 0.4.680 (680). For his word: the chips floating over rows below the cursor's margin (D102), the
  status bar's clock white while slid.
- **"It failed" (his screenshot, after a tab closed on the Mac) → 0.4.681, uncommitted:** the Mac window's layout name is
  its given Workgroup name or its first tab's ("not the last"; "Keep the group name"); a set ignores ended terminals
  when taking the window's name; "One window entry" (his choice): a window here that shows all of a window elsewhere
  is listed once as that window, "On Mac · Open here", Show, Detach, its tabs ordinary rows going to theirs. D118
  amended; task note item 7; release notes 0.4.681; help. Suites 1,539 / 478, ten breaks caught, tmux 14/14.
  **Installed 2026-12-02:** iPhone 0.4.681 (devicectl, read back 681); Mac 0.4.681 notarized and stapled, appcast
  entry reverted (equal to HEAD), installed detached 11:54, read back, no crash report, Open Windows rewritten, tmux
  14/14 after. Nothing pushed, released or deployed.
- **Then:** he looks at Active on the phone (the Mac's window named "Local Projects", one entry, Show); still unseen: a
  window closed on the Mac dropping off. Open for his word: the chips over rows below the cursor's margin (D102), the
  white clock while slid. No commit without his word.
- **Vision Pro pointer stuck in the title and ornaments (his ask, 2026-12-02: "fix it, then look through the whole app"),
  in progress, uncommitted:** 0.4.682 (a clear surface behind each plain window + `contentShape` on the sidebar's gap
  and the chips' clearance) did not help: "it still gets stuck … excluded from the main terminal". 0.4.683 added
  `GlassPointerTrace` (GlassConnectionUI; every window's hover, band, view types; `pointer` lines in the diagnostics
  file). His run showed the pointer leaves the terminal window into the title/toolbar/sidebar but never re-enters it
  from them: title → sidebar → library window → terminal. It reaches only what the system knows takes input (ornament
  glass, list rows); the window glass had `allowsHitTesting(false)` since 2026-10-10, and the simulator showed a clear
  `contentShape` takes no system tap while a 1% paint does. **0.4.684 on the headset (read back 684):** the glass takes
  the pointer (`GlassSpatialWindowGlass(takesPointer:)`, the dock opts out). **2026-12-03: "appears to be fixed" on
  0.4.687; the headset's trace agrees.** His Glass is 40%;
  Glass 0 draws no glass, so it still needs an answer (a faint paint: the simulator probe `GlassPointerSurfaceUITests`
  measures how faint). Refresh counts ornament made non-hit-testable. Task note `2026-12-02_vision-pointer.md`; release
  notes 0.4.682–0.4.684 written. Open: Glass 0 (0.2% paint), the UI test's bottom band, the app-wide audit.
- **Mac: a tab clicked in the sidebar gives the keyboard to its terminal (his ask, 2026-12-03: the down arrow meant for
  Claude moved to the next tab), uncommitted:**
  - **Cause:** the sidebar's list takes the keyboard on a click. The terminal took it back only as its view appeared
    (three tries over about 150 ms), and never for the tab already shown.
  - **Fix:** `MacSidebarClickFocus`, a watcher behind the sidebar. For 1.5 s after a plain click it gives the keyboard
    back to the shown tab's terminal whenever the list or nobody holds it. It takes from nothing else, and a name
    field, a key or another click ends it.
  - **Validation:** reproduced and then fixed in the macOS VM (before: clicks on the tab shown failed 2 of 2 and
    clicks on other tabs 1 of 4; after: 0 of 6). Double-click rename still works. 15 tests; all 14 rules bite.
  - Task note `2026-12-03_mac-tab-click-focus.md`.
- **Active device icons (his "Can we just add an 'open on' icon", his choice "Tab rows + icons") → 0.4.685,
  uncommitted:** window rows, "Also in" rows, "Not in a Window" and the one-window entry gone; each session once under
  its machine with an icon per device it's open on (this one in place of "Open here"); "Open <device>'s Window Here" in
  the row's menu; devices publish their kind (`GlassLayoutWindow.deviceKind`). Supersedes the "On Mac" quieter line. D118
  amended; task note `2026-12-02_active-device-icons.md`; help, release notes. Suites 1,539 / 480 passed, five breaks
  caught; seen on the iPhone simulator; `UITests/ActiveDeviceIconsUITests` passes (iOS 27.2 sim) and failed with the row's
  devices and window menu removed. **Installed 2026-12-02 14:10:** Mac, headset and iPhone read back 0.4.685 (685), no
  crash report. His Mac's screenshot ("holy smokes"): every session once under his Mac, laptop, iPhone and Vision Pro
  icons. His tmux 14 → 16: sessions made 14:03 and 14:12, neither by anything run here (tests use their own sockets).
- **Active windows and sets again (his "Window and Set should still be present! … Just which device it's open on is
  the icon use"; his choice "Listed in each" and "NEVER want to see '6 tabs - Terminal on [his Mac]'") → 0.4.686,
  uncommitted:** every window and set holding sessions on a machine is a group under it, this device's own included
  (`GlassActiveGroup`, `GlassActiveLayout.groups`), its device's icon where "On iPhone" was, Open (another device's) or
  Show (this one's); a session in two windows listed in each, none faded; running sessions in none under "Not in a
  Window"; a window named only after its machine goes by its first session's name. Rows carry no device icons; the
  row menu's window items gone. D118's third amendment; task note `2026-12-02_active-windows-and-sets.md`; help
  (`library-connect.md` "Windows and sets, on every device", `terminal-tmux.md`, `library-sync.md`), release notes
  0.4.686. Whole package passed (one stale source check, `GlassWindowShapeTests`, updated for 0.4.684's dock); seven
  breaks each caught, restored tree passes; `UITests/ActiveGroupsUITests` passes on the iPhone 18 Pro sim and failed
  with the groups removed. His tmux 16 → 17 during the run: a glass-N session made 15:46, attached, his own tab.
  **Installed 2026-12-02 16:00:** Mac (running), headset (second try; the first couldn't reach it) and iPhone read
  back 0.4.686 (686); no crash report on the Mac, and none for the app in either device's crash listing. Next: his
  look at it; offer the same naming on the devices' own set titles.
- **His look at 0.4.686 (17:26): "is iPhone out of sync?"** Yes: each device's copy of a window drifts, as following
  (D113 phase 2) is unbuilt. Proposed, waiting for his word: following with the tmux host leading (his "more the tmux
  host leads"): the window kept on the host as session options beside `@glass-name`; plus Active naming windows as
  their devices do, and the machine's line on rows open here. Task note `2026-12-02_active-windows-and-sets.md`, Open.
- **His "Yep, do these" (evening): following, Active's naming and the machine's line → 0.4.687, in progress,
  uncommitted.** Built: the host keeps each session's window (`@glass-window`, `@glass-window-name`; listing fields
  17–18), the planner (`TerminalWindowFollowing`, pure, 20 tests), the pass and its quiet executors on the Mac and off
  it (`TerminalWorkerFollower`, `Request.followTmuxSessions`), each window's `sharedID` published
  (`GlassLayoutWindow.sharedID`), Active merging one window's copies into one group with each device's icon
  (`GlassActiveGroup.devices`, `merging`) and giving a tab open here its machine's line (`lines`). D113 amended
  (phase 2), help (`library-connect.md` "Windows follow each other", `terminal-tmux.md`), release notes 0.4.687.
  Proven: Mac package build; whole suite (1,559 + 483 + the rest) passed but the new Active test, since fixed; 17
  planner rules each caught by a failing test (one test tightened to catch the declined-tab rule). Next: Active's
  mutation run, the live check on the test VM's tmux 3.6, iOS and visionOS compile, install Mac → iPhone → headset.
  Task note `2026-12-02_windows-follow.md`.
- **Following, two independent reviews (night): 17 findings, each checked against the code, fixed.** The executors'
  adds now run directly (`TerminalWorkerFollower.addHere`; `Request.followTmuxSessions` gone), the off-Mac launch moved
  to `TerminalWorkgroupOpening.launch` (`selects:`, `made:`), tabs following brings in only join their session
  (`TerminalTmuxTarget.created`), Vision Pro windows closed by hand rest (`plan(resting:)`), and the planner gained
  pending arrivals, `followedIn`, `sameTmux`, `claimedHere`, `closedElsewhere` and a device-independent tie. Proven:
  iOS and visionOS compile (after one fix), live tmux test on the test VM, 32 planner tests, rules each caught by a
  failing test (17 planner rules before the reviews, the reviews' 15 after them, Active's 8), whole package suite 3,962 passed. A third, narrow review found five more,
  fixed (`movedAwayCopies`, per-window name rule with `State.claiming`, `State.copies`, first look skips `adding`,
  `settled` drops given-up adds); 37 planner rules each fail a test when undone; whole suite 3,966 passed.
  **Installed 22:22: Mac, headset and iPhone read back 0.4.687 (687); no Mac crash report; the Mac kept all 28 of its
  tmux sessions in 4 windows.** Next: his look (iPhone and headset follow once opened and connected). Uncommitted.
- **Linux tmux hosts parked as a future upgrade, B-F58** (his "We really need to get the Apple ecosystem nailed"):
  read-only survey of what is Mac only, Ubuntu 26.04's tmux fixes, a proposed order, in `2026-12-02_linux-hosts.md`.

## 2026-12-01 (later): iPhone and iPad full screen with a hardware keyboard, bars hiding on their own

- **His ask:** "skip antigravity, for now" (VM stopped and reset; agy was never signed in), then: is there a record of
  an earlier ask to auto-hide the interface on iOS with a keyboard attached (none found, every source searched), does
  a multifinger pinch show the exposé view (Mac only), and "work on the new iOS auto-hide features ... make the
  terminal et al take full screen with our interface overlayed on it."
- **Built, uncommitted, simulators only** (`tasks/2026-12/2026-12-01_ios-auto-hiding-bars.md`): `GlassAutoHidingBars`
  in GlassShell; terminal, remote desktop, database and editor on iPhone and iPad. With a hardware keyboard the
  content fills the window, the bars float over it, hide after 2 s, come back on a tap or a pointer move (a desktop:
  pointer at the top or bottom edge); the keyboard accessories are withheld and their tools float with the bars.
  Without one nothing changes. Help: `site/help/library-connect.md` "Full screen with a keyboard on iPhone and iPad".
- **Interpretation to confirm with him:** full screen applies only while a hardware keyboard is connected (without one
  the bars would cover the terminal's rows for good). Files (a sheet) and the in-content tab strips are left as they
  are.
- **His reply mid-work:** "It has the simulator UI... 27.3 hs it." Unclear: likely that the Duo posture controls are
  in the Simulator of Xcode 27.3 (installed as Xcode-beta.app); not acted on. Ask before driving the Simulator's UI on
  his screen.
- **Bites done** (UI and unit, see the task note). **0.4.673 (673)** at his "build to iPhone and iPad": on his iPhone,
  read back; no iPad paired with the Mac, a watcher installs on the first one reachable (12 h).
- **His first look (0.4.673):** on the phone with a keyboard, glass-44 (Codex) lost its input line; tmux showed the
  phone had sized the shared window to 108×4. Not reproduced in the simulator. 0.4.674 on his iPhone: landscape goes
  to the edge away from the camera, and the diagnostics file records sizes; waiting on him to reproduce, then copy the
  file (`devicectl device copy from ... Library/Caches/com.glasspowertools/Diagnostics/screen-sharing.log`).
- **His next feedback** (`tasks/2026-12/2026-12-01_iphone-feedback.md`): six problems tracked. Fixed and on his
  iPhone (0.4.675–0.4.676): full width, the scroll jump as bars came and went, hidden tabs resizing their tmux
  windows. Built by two agents in worktrees and merged: Search in Active (every device) and Mac window names
  elsewhere (works only once `LayoutItem` is deployed to CloudKit production: his call). 0.4.676 (676) on his iPhone,
  read back; the Mac's 0.4.676 built in `<work>/release-622-tree` (given the whole working diff, compared equal),
  notarized, feed entry reverted, no release; installed 13:33 with the detached installer: running, no crash reports,
  tmux 51 clients and 51 sessions before and after. Outputs in `<work>/release-676-local/out`.
  Asked him: when a hardware keyboard sleeps, put the terminal's keyboard away?; on its side, keep the rows under
  iOS's keyboard rather than send tmux 4 rows?; deploy `LayoutItem`?
- **His answers:** (1) "like vision pro ... no on screen keyboard unless I ask for it" — built (0.4.677, on his
  iPhone, read back; the Mac unchanged, stays 0.4.676); (2) asked again, explained: keep the rows under iOS's keyboard
  rather than send tmux 4 rows?; (3) "yes" to deploying `LayoutItem` — done: he signed in, I created it in Development,
  showed the diff (only `LayoutItem` added), he clicked Deploy; Production lists it. (2, again) his "Can we shrink the
  whole terminal (scale it) instead?": possible with D75's kept grid; upright about 55%, on its side about 15% under
  iOS's keyboard; proposed a floor of about half, the rest sliding up under the keyboard; awaiting his word.
- **His word:** "yes, build the scaling with a half-size floor and allow the user to move with tap and drag maybe?"
  Built (0.4.678): the terminal lies under iOS's keyboard (`ignoresSafeArea(.keyboard)` on the iOS terminal surface;
  the bottom bar kept in place unseen while the keyboard's bar has the tools; type-ahead's chips float above the
  keyboard), so its grid is always its whole room's. `TerminalHardwareKeyContainerView` draws it top-aligned in the
  room above the keyboard (and the chips) at the scale that fits, floor 0.5 (`SwiftTermKeyboardScale`); past that its
  foot goes under the keyboard with the cursor's row in sight, a drag at the live bottom of the history moves it, a
  key typed follows the cursor again. Scale (D75) fits into that room too. A first build kept the grid the terminal
  had as the keyboard came: rotating with the keyboard up (iOS hides and shows it) kept 102x8, hence the redesign.
  The Show Keyboard bar alone (a hardware keyboard asleep) also scales it, slightly; with a hardware keyboard
  attached iOS reports a zero-height frame below the screen (his phone's log), so nothing scales.
  Checks: `TerminalOnScreenKeyboardUITests` (3, iPhone 17 Pro Max sim) pass; the rotation test bites (without the
  safe-area line: 102x10 against 102x18); `TerminalKeyboardScaleTests` (5) pass; a drag probe (removed) logged the
  offset moving 65→21 down and 21→55 up with the history at its bottom. Layout sync on the Mac: refusals stopped
  after 15:30 (success isn't logged). Suites: iPhone 35 pass but the three clipboard refusals (environmental); iPad
  Air 13 pass run alone (Get Info is iPhone-only); unit terminal 1,528, shell 466; Mac and visionOS build; tmux 51/51.
  0.4.678 (678) on his iPhone, read back. The Mac stays 0.4.676 (nothing Mac-facing changed since).
- **His word, after using it:** "The sclaing isn't lovely ... revert all of those scaling changes made above and think
  about a new approach", only today's ("not what already existed via toggle/settings"). **Reverted** (task note item
  3): the working tree is back to 0.4.677's keyboard behaviour; D75's Scale untouched; the iOS build succeeds. 0.4.678
  stays on his iPhone until the next approach. A new approach to propose to him, not built.
- **Ghost windows after a crash** (task note item 7): his Mac restarted twice this evening (between 20:38 and 20:52,
  and at 21:04); by its own log the Mac app had closed its published windows by 20:53, so the ghosts are probably
  another device's (the iPhone's sets of tmux sessions the restart ended) or saves that never arrived; not settled
  (the account's records and the phone's sets couldn't be read). His word: "we need to make sure they're short
  lived." A design to put to him: a device's windows listed elsewhere only while it is heard from; each device
  closing everything of its own it no longer has; tabs checked against a machine's fresh session list; no publishing
  under a temporary device id.
- **Next, on his word:** a commit (with 0.4.672's fix and Mermaid 12.4.1).

## 2026-12-01 — glass's tools checked with real models; 0.4.672 local on every device; the fix uncommitted

- **His ask:** "run the agent tool checks in the VM then I'd like a new build for all platforms (local)".
- **Checks** (`tasks/2026-11/2026-11-27_agent-tabs.md`, "Phase 3 with real models"): Codex 0.172 and Pi 1.7 on the
  host's Ollama model called all six tools in an allowed tab; Codex also through its shared service under launchd (a
  server added while it ran reached a new thread; the tab not allowed refused). Pi found a defect: a command given as
  one string was typed as one quoted word. Fixed (uncommitted: `AgentTabsMCP.swift`, `AgentTabsCommand.swift`,
  `MacAgentTabs.swift`, two tests; 1,520 terminal and 448 shell tests pass), checked in the VM.
- **Antigravity:** waiting on his Google sign-in in the VM (still running, its sign-in screen in the allowed tab).
  When done: sign it out (`/logout`), stop the VM, `macvm.sh reset`. Unload the host's Ollama model if still loaded.
- **0.4.672 (672), local, not released:** Mac notarized and installed 06:41 (no crash reports, tmux 61/53 before and
  after); iPhone and Vision Pro installed 06:42, read back. Release notes have 0.4.672.
- **Next, on his word:** commit the fix (and the records); a release ≥ 0.4.672.

## 2026-11-30 — on main after 0.4.665: 0.4.666–0.4.671 (agent tabs' fixes and glass's tools, editor carousels and callouts, the new icon), git-secrets, docs; committed and pushed, not released

- **State:** committed and pushed to main 2026-12-01 at his word ("commit and push... but local builds only... not
  for users"): source only. No release: no feed entry, GitHub release, site deploy or TestFlight; 0.4.665 is still the
  release users have. Local notarized builds 0.4.666–0.4.671; a public release must be numbered above the last one
  installed on his Mac. Each build: the release worktree (`<work>/release-622-tree`, at `1f58a457`) given the whole
  working diff, `release-mac.sh` with the released Xcode, the feed entry reverted, the detached installer.
- **0.4.666–0.4.670** (`tasks/2026-11/2026-11-27_agent-tabs.md`, its last four sections; `2026-11-30_editor-carousel.md`):
  Codex matched by its thread when it runs as a service; carousels and callouts in the editor's preview; one session
  in two tabs refused with advice; answering a worker's prompt isn't taking over; Antigravity reports its state;
  phase 3, glass's tools (`glass mcp`, Settings ▸ Agents Add/Remove for Claude Code, Codex, Antigravity, Pi) and the
  allowed tab's banner. Suites 1,518 terminal, 448 shell, 269 editor. Not verified: a tool call from a signed-in
  Codex, Antigravity or Pi; whether Codex's service picks up a newly added server without a restart.
- **0.4.671, his "replace the current icon everywhere including help and about"** (D116,
  `tasks/2026-11/2026-11-30_new-icon.md`): icon-lab's release synced; the orbs' and site's pictures derived from it.
  0.4.671 (671) notarized and installed on his Mac 23:34 (icon checked in the bundle). The three visionOS layer PNGs
  were committed under their capitalised names by `git mv -f` (git ignores case here; a fresh checkout would fail
  `actool`); every name the catalogs give checked against the commit's index, and the staged catalog compiled by
  `actool` for macOS, visionOS and iOS from a clean export.
- **git-secrets, his "make sure we use gitsecrets"** (D117, rule 68, `tasks/2026-11/2026-11-30_git-secrets.md`):
  installed with Homebrew; this clone's hooks on (commit, message, push); private patterns outside the repository
  (`.private/2026-11-30_git-secrets.md` says where). Tree and main's published history clean.
- **Docs:** README, CONTRIBUTING, AGENTS.md, the home page's agents band, release notes 0.4.666–0.4.671.
- **Next, on his word:** a release (0.4.671 or above: the feed, GitHub, the site, TestFlight). Until then the site
  stays at 0.4.665: its source in the repository has the new icon, the live site doesn't. Offers: Codex, Antigravity and Pi tool calls signed in, in the VM; Antigravity's trust
  prompt signed in; the frametop tab focus bug; D113's CloudKit deploy (his).

## 2026-11-27–28 — Agent tabs, on branch `feat/agent-tabs` (phase 1 built and installed as 0.4.654; phase 2 built, VM-checked)

- **His idea:** an agent in a tab opens tabs, starts other agents and types their instructions into the real terminal
  (never piped), so he can watch the coordination; and each agent tab shows the plan's limits left. His view: study
  what others built and build the best version. 0.4.651–0.4.653 were committed on main first (`a17d0aa1`, his "commit
  them and branch"); the branch starts there.
- **State:** design written for his review (`tasks/2026-11/2026-11-27_agent-tabs.md`), with five open decisions.
  Nothing built. The study of other tools is kept outside the repository.
- **Decided:** off until enabled; the sender line; a tree, one level, workers get no tools; Claude Code's messaging
  socket as an option beside typing; an Agents window (mockup shown, his look pending).
- **Phase 0 (no sign-in) done:** Claude Code in tmux sends no 7501 (tmux answers DA1 first); everything else reaches
  the control client; the paste via tmux works and `#{bracket_paste_flag}` gives readiness; agents' sandboxes block
  tmux and Unix sockets. Details in the task note.
- **Phase 0 signed-in runs done** (Codex and Claude Code; he signed in from his browser; both signed out, VM copy
  wiped, all VMs stopped): delivery works with both, long pastes too; the bracketed-paste flag stays on in dialogs, so
  `send` also needs the agent's state or its composer row and no dialog, and `#{pane_in_mode}` off; Codex's 7501 is
  exact (including `blocked … kind=permission`) and its commands descend from the tab; Claude Code signals nothing in
  tmux but its hooks are exact and carry `TMUX_PANE`; limits are whatever windows each plan reports; agent teams in
  tmux mode split the tab's window and leave `pane-border-status` on. Antigravity run afterwards (Google's
  installer at his word, signed out, copy wiped): delivery the same; silent in tmux; its status-line data carries
  `agent_state` and 5-hour and weekly quota; hooks exist but have no permission event.
- **OpenCode 2.4.2 and Pi 1.7.0 run too** (his "approved"; a local model on his Mac's Ollama, no sign-in; copy wiped,
  model unloaded), with one script for any agent (`agentprobe.sh`, self-tested): both take the paste; OpenCode sends
  7501 in tmux unasked (no `done`: working then idle), Pi with `PI_PROGRAM_STATUS=1` in the tab's environment (incl.
  `blocked`); OpenCode tabs share one background server, so its commands don't descend from their tab (they carry
  `TMUX_PANE` and `OPENCODE_SESSION_ID`) and one tab's reports include another tab's session; tmux `extended-keys on`
  lets Shift-Enter reach Pi as a new line. A blind Enter of mine approved Pi's `rm -rf` dialog (empty test folder) —
  more evidence that `send` must refuse at any dialog. The general pattern (per-agent profile) is in the task note.
- **His answers, late evening:** the mockup is "a great start"; coordination is **per tab** (a switch in Get Info plus
  a checked item in the tab's menu; phase 2) — my earlier "Claude's socket as an option" was a misreading, corrected
  in the task note; "start phase 1".
- **Phase 1 in BUILD** (uncommitted on `feat/agent-tabs`): 1a OSC 7501 records (`TerminalProgramStatus.swift`, wired in
  all three engines), 1b the Mac sidebar's state (needs you orange, Done/Error at the row's end, pulse from the agent's
  word, Get Info State row), 1c `PI_PROGRAM_STATUS=1` in new local tabs, 1d the support query answered (dropped in
  tmux tabs). 89 tests in the 8 affected suites pass; the new ones bite (4 mutations). Xcode's Metal toolchain had to
  be re-downloaded (27B52) before anything built. Then (his "keep building", 2026-11-28): 1e screen rules (Claude
  Code, Antigravity), Dock count and notification for a wait begun out of sight, 1f Codex limits in Get Info
  ("Plan"), the state on every device's lists. 119 tests in 11 suites pass; bite checks for each step; three VM runs
  of the built app (Pi and OpenCode on the host's model; stand-ins for Claude Code and Codex). Installed on his Mac
  and iPhone as 0.4.654 (not released; the headset was unreachable). His screenshot showed a real Claude Code "Done".
- **2026-11-28, his "move these stati to colored bars under the agent's icon":** done — a 3-point bar under the mark
  (needs you orange, done green, error red, taken over grey; working keeps the pulse, no bar — my reading, his to
  change); the words stay in the spoken value and help. **Superseded the same day** ("really busy": a waiting tab said
  so three ways): his pick from six mockups, **a bar at the row's left edge, full colours**, on every platform, and a
  tree of lines from a driver's mark to its workers'. Built (`GlassAttention`, `glassAttentionBar`,
  `MacAgentTreeBranch`): every row and card that glowed for the bell now has the bar; the mark is never recoloured.
  1,449 terminal and 448 shell tests pass (new ones shown to fail when broken); iOS and visionOS compile; VM pictures
  (every state, dark and light, the overview's cards) sent. **0.4.656** installed on his Mac (running, no crash
  reports) and iPhone; the headset unreachable (owed 0.4.653–0.4.656). Not committed.
- **2026-11-28 evening, his first live run** (a driver agent with Claude Code and Codex workers): worked, but an agent
  in a tab older than the setting found no `glass`, and `wait --until done` on Claude Code never returned. His word on
  my two fixes: "Both, A first." Built: Get Info's note with the command's full path for a tab that began before
  agent tabs were on (opened by Allow Coordination from the menu), and Settings' "glass in /usr/local/bin"
  Install…/Remove… (password through osascript; the dialog's heading says "osascript"). `wait` now keeps a tab's
  mark until a wait on it is answered. 1,455 terminal tests; VM-checked end to end (task note, "His first live
  run"). His question on restarts, VM-checked: app quit/reopen keeps workers and their driver working; a Mac restart
  ends every local tab and its agent. 0.4.657 installed on Mac, iPhone and headset. Then his "how many background
  agents … Maybe a badge?": Claude Code's background agents read from its screen (count badge on the mark, the mark
  pulsing, `glass list` and `wait` aware of them), and `glass wait` survives an app restart. 1,460 terminal tests;
  VM pictures sent. 0.4.658 installed. Then "do Codex's background agents too": counted from Codex's own files
  (title → `session_index.jsonl` → sub-agents' session files), VM-checked with a stand-in; 1,465 terminal tests. His
  Vision Pro notes: the dock's lone Connections orb now centred (simulator-checked); workers not opened with their
  driver on other devices — `@glass-driver` proposal awaiting his word. 0.4.659 installed everywhere. Then his "yes,
  build it" (with his design: workers never alone in Active, shown under the lead dimmed and unselectable, linked as the
  tab view): built and VM/simulator-checked (task note, "Workers on every device"); 1,473 terminal and 448 shell tests.
  0.4.660 installed everywhere. Then his "the no subagent claude is broken (not pulsating while working)": Claude
  Code's classic renderer leaves unwritten cells between words, which read as NUL, so its screen never read as working
  (task note, "Claude Code that never pulsed"); fixed in `SwiftTermBufferText`, 1,475 terminal tests. 0.4.661
  installed on Mac, iPhone and headset; on his Mac both Claude Code tabs then read "Working" mid-turn. Then his "the
  window title should take the name of the orchestrating tab or the name assigned": a window holding one lead and its
  workers goes by the lead's name unless the window was named (`GlassTerminalCapability.windowName`; task note, "A
  lead's window takes the lead's name"); 1,476 terminal tests; 0.4.662 installed on Mac, iPhone and headset (no
  crash reports). Then Tailscale (his "This whole system needs attention"; "Just step 1"): no public sign-in exists
  for outside apps; the Tailscale window became the library's Network ▸ Tailscale panel, which sets up (read-only
  OAuth client, or API key) and says each failure with its fix (`tasks/2026-11/2026-11-29_tailscale-panel.md`).
  1,484 terminal, 448 shell tests. 0.4.663 installed on Mac, iPhone and headset (no crash reports). On his Mac the
  old OAuth client was refused, a new one went in through the panel and his tailnet listed (log, 13:14–13:15).
  Not committed. Then iPhone touch-to-copy ("super finicky … shows paste, not copy"): the headset's hold-to-select
  shared with iOS, the keyboard left down, a hold on empty space offers Paste
  (`tasks/2026-11/2026-11-29_iphone-touch-to-copy.md`). iPhone 13/13, iPad 11/11, headset selection 8/8 in
  simulators; each new check shown to fail without its fix. 0.4.664 installed on Mac, iPhone and headset (no crash
  reports). On his iPhone he copied a line of Claude Code's output and pasted it (proven). Not committed.
- **2026-11-29, his "commit it, let's ship this with the new agent tooling labeled as beta and OPTIONAL", "merge into
  main", and the site and help:** release 0.4.665 under way (`tasks/2026-11/2026-11-29_ship-0.4.665.md`). Agent tabs
  labelled beta and optional (Settings, `glass help`, help page, site, notes). His rule that tools show only with both
  switches on: drawn for him (per-tab PATH folders); his decision, leave it as built ("I had assumed that it was an
  MCP/skill"). 1,484 terminal and 448 shell tests pass; the site builds. **0.4.665 shipped:** `ed1f37ca` committed,
  `feat/agent-tabs` merged into main (fast-forward) and pushed; Mac v0.4.665 (notarized, GitHub Latest, downloads
  byte-identical); feed `8f8030f0` pushed; the site live, 112 of 112 files checked, the feed's zip and signature
  verified; TestFlight 665 iOS and visionOS in Testers, waiting for beta review. An independent agent check agreed.
  Installed on his Mac and iPhone; the headset when unlocked.
- **Phase 2, the `glass` command (his "phase 2, the glass command"), built, uncommitted:** Settings ▸ Agents switch
  (off), per-tab Allow Coordination, the socket and the helper answering to `glass`, the six verbs, workers indented
  under their driver, takeover and Hand Back. Seven VM runs found and fixed: PATH, unstarted worker terminals, **a
  message run as shell commands** (send now refuses a shell), a missed fast turn in `wait`, a takeover by focus
  reports, the folder `open` uses. Pi on the host's model drove OpenCode end to end through `glass` unaided. Limit:
  OpenCode's background service outlives `glass close`. Details: the task note, "Phase 2 VM runs". 0.4.655 with all
  of it installed on his Mac and iPhone (headset unreachable); 1,444 terminal tests pass. Next: his try with his own
  agents, his word on the bars, then Codex/Claude Code as workers through `glass`. Nothing committed.

## 2026-11-19–23 — After a restart, tmux tabs came back empty (D111, released in 0.4.622–0.4.623); then Get Info, the Workgroup panel, the dock and drops from a Dock stack (released in 0.4.632)

- **His report:** his Mac ran out of memory and he force-restarted it with ~29 local tabs in tmux (Workgroups' and ad
  hoc, one window of 12–13). Every tab came back an empty shell in `~` under its old session name; closing windows
  left the empties running, so he `exit`ed each. On the iPhone (621), terminals whose names his three new Mac tabs had
  taken stayed, under their old names (a project's name over a new session). His choice for a tab whose session died: "I'd
  rather close it, or rather not reopen it, if it was a tmux session."
- **Built (D111, task note `tasks/2026-11/2026-11-19_restart-tmux-identity.md`):** a session is its name and when tmux
  made it; a terminal that has had a session only rejoins it (`attach-session`), and is gone once it's gone or
  replaced; Active matches by both; a Mac relaunch leaves out tabs (and windows) whose local sessions ended. RELEASE-NOTES
  0.4.622 and `site/help/terminal-tmux.md` written.
- **Checked:** 82 pure tests on his Mac (live ones skip under his tmux); each new piece seen failing without it. In the
  macOS VM: tmux 3.7c's `session_created` and `attach-session` behaviour; an ungraceful VM reboot with three tabs open
  reopened nothing and made nothing; quit and relaunch with tmux running rejoined both tabs. A first VM run found the
  pane view still starting with `new-session -A`; fixed. iPhone and Vision Pro simulator builds pass. VM stopped.
- **Shipped at his "Ship it":** `66c3a29b` pushed; Mac v0.4.622 (notarized, GitHub Latest, downloads byte-identical);
  feed `4b61a63e` pushed; TestFlight 622 iOS and visionOS in Testers, `WAITING_FOR_REVIEW`; the site staged (111/111).
- **Then, before the site went live, his tweak (0.4.623):** say why tabs didn't come back. The Mac's launch alert ("N tabs
  weren't reopened — Your Mac restarted at …", from `kern.boottime` / tmux's start time) and Active's per-machine note
  off the Mac. Seen in the VM after a reboot. 0.4.622 stays on GitHub; the site goes live with 0.4.623.
- **0.4.623 shipped** (Mac v0.4.623, feed `48fd04ed`, site live and checked 111/111 with the feed's signature verified,
  TestFlight 623 both in review); his Mac on 0.4.623 at his word; his kill test gave the notice.
- **Building 0.4.624, his ask:** Get Info for a terminal (a Mac tab's right-click: Get Info… beside the tab, Copy
  tmux Session Name; the same in the tab menus on iPhone, iPad and Vision Pro): session with Copy, machine, when the
  session started, folder, what runs, open elsewhere. Seen in the VM (the panel first hid its last row: a scroll view
  kept the popover's first size; fixed). His thought on pace: ship to users every few days; asked whether to batch
  public releases and make Sparkle install on quit quietly — waiting on his answer.
- **Then (D112, 0.4.625):** Workgroups edited in their panel, saved as you go, no sheet — his ask and choices; checked in
  the VM; task note `tasks/2026-11/2026-11-19_workgroup-panel-editor.md`. His Mac runs 0.4.631 (0.4.624 Get Info; 0.4.625 the panel with tab fields under the list; 0.4.626 each tab in its sheet again, his revision; 0.4.627–0.4.631 the dock after a relaunch: SwiftUI dropped its onChange for windows docked together, `tasks/2026-11/2026-11-19_dock-length-after-relaunch.md`).
  He moved to Xcode-beta 27.3 b2: builds name it in `DEVELOPER_DIR`; releases need a released Xcode.
- **0.4.632 (2026-11-20):** an SVG dropped from the Dock's Downloads stack quit the app on macOS 27.2.1 (a crash
  report and log he pasted): a file promise called in after the drop raises on macOS 27. Drops now read only SwiftUI's
  providers; `tasks/2026-11/2026-11-20_svg-drop-crash.md`. On his Mac since 13:09; his check: a Dock-stack SVG onto a
  terminal. Also, at his word: 10 tmux tests failing since 0.4.622 fixed (their fake hosts now list their sessions).
- **0.4.632 shipped** at his word ("commit and release it", 2026-11-21): 0.4.624–0.4.632 in `9b9a30f2`, Mac v0.4.632,
  feed `a7a9f467`, site live and checked 111/111 with the feed's zip and signature verified, TestFlight 632 both in review.
- **0.4.633 (2026-11-21), his word:** a tmux session's size held until a resize ends (`TmuxResizeHold`), so Claude
  Code, which prints its whole conversation again for each size, leaves one copy per resize; VM: a drag told the
  program 3 sizes before, 1 after. `tasks/2026-11/2026-11-21_tmux-resize-hold.md`. On his Mac, iPhone and headset
  since 15:31.
- **0.4.634 (2026-11-21), his word:** Google's Antigravity CLI (`agy`) gets its mark (`TerminalAgent.antigravity`):
  `agy` (Google's script) and `antigravity` (Homebrew's program behind its `agy` wrapper), never the editor's
  `antigravity` launcher script or `python3 -m antigravity`; Lobe Icons' mark, accent `#0EA5E9`. VM: stand-ins under
  each install's name showed the mark in a tmux tab. `tasks/2026-11/2026-11-21_antigravity-cli-mark.md`. On his Mac,
  iPhone and headset since 18:03.
- **One layout on every device (2026-11-21/22), proposed:** his ask for the same windows and tabs on every device,
  opening by themselves. His decisions: windows from other devices arrive into the dock, closing closes everywhere,
  Reopen Last Closed Window in Active, plain shells shown but never opened elsewhere, the focused terminal sizing tmux
  as now. Plan in five phases in `tasks/2026-11/2026-11-21_shared-layout.md`. His word, 2026-11-22: "fix both
  defects, then start phase 1".
- **0.4.635 (2026-11-22), his word:** Active's D111 "closed, and why" note reaches Active (the registry dropped it);
  Handoff comes back to the session's terminal even when it is down, never a second tab. On his Mac, iPhone and
  headset since 08:05.
- **0.4.636 (2026-11-22), phase 1 of the layout (D113):** each device publishes its terminal windows and tabs to
  CloudKit (zone `GlassLayout`, record type `LayoutItem`); Active lists other devices' under "On <device>"; Settings ▸
  Privacy ▸ Same Windows on Every Device. On his Mac, iPhone and headset since 08:29. Saves are refused until he
  deploys `LayoutItem` to production in CloudKit Console (seen in the Mac's log).
- **0.4.637 (2026-11-22), his report:** the Antigravity mark pulsed while `agy` sat idle. Output counts as work only
  once the screen's text changes (`SwiftTermActivityGate`), so a cursor blinking by redrawing isn't work.
  `tasks/2026-11/2026-11-21_antigravity-cli-mark.md`.
- **0.4.638 (2026-11-22), his report:** a ⇧⌘E editor window couldn't be resized. Every new Mac editor window opened
  at its minimum (SwiftUI's `updateAnimatedWindowSize` as the window is ordered front, set off by the frost's
  constraints with the split view; measured in the VM) and its size was never kept. The window is put back to the size
  it was made at before it is drawn; minimum 480 × 300; the last size kept (B-F45 partly). His second question, what the
  editor lacks, surveyed in the same note: `tasks/2026-11/2026-11-22_editor-window-size.md`.
- **0.4.633–0.4.638 committed and pushed at his word** (2026-11-22: update the memory bank, commit and push). Not a
  release: the Mac's feed and TestFlight stay at 632.
- **Then, his word, the editor's first gaps** (the recommended fixes, checked off as each is completed), all four done
  and installed on his Mac, iPhone and headset: (1) Whole Word in the find bar, 0.4.639; (2) Return keeps the indent,
  indent/outdent, tabs or spaces per file, tab stops, 0.4.640; (3) ⌘/ and the line commands, 0.4.641; (4) autosave
  and recovery, 0.4.642 (a VM crash brought the document back; Quit Without Saving leaving a copy found and fixed
  there). Task note `tasks/2026-11/2026-11-22_editor-first-gaps.md`. **Not committed** (0.4.639–0.4.642).
- **His report, 2026-11-22:** a terminal wouldn't scroll on the iPhone, and ⌘C wouldn't copy from it on the Mac
  (right-click Copy did). It runs Claude Code in its full-screen mode, which takes the mouse. iPhone/iPad sent a
  finger's drag to such a program as a mouse drag; now a swipe turns its wheel, as on the headset (0.4.643; an iPhone
  simulator UI test failed before, passes after). Mac ⌘C explained (the selection is the program's; ⌘ can't reach
  it through tmux 3.8), not changed. Why that tab alone (2026-11-23): it is a Claude Code background session (agent
  view), and Claude Code says those always use its full-screen renderer while attached. His answer: ⌘V pastes after
  a drag (Claude Code's own copy reaches the clipboard), ⌘C still beeps. Task note
  `tasks/2026-11/2026-11-22_terminal-swipe-and-copy.md`.
- **2026-11-23, a report:** Claude Code in a local tmux terminal refused Documents, Desktop and Downloads
  with the switches on, through a quit and reopen. The terminal host (D66) outlives quits and updates; a host from
  before an update fails its static signature check (measured on his Mac: `codesign -vvv +pid` "code or signature
  have been modified"). Unblock: End All Local Terminals. Task note `tasks/2026-11/2026-11-23_tmux-host-after-update.md`.
- **0.4.639–0.4.643 and the memory bank committed at his word** (2026-11-23: update the memory bank, then commit). Not
  pushed.
- **Then, his order (2026-11-23):** reproduced in the macOS VM (SIP turned on first: Cirrus's image ships it off,
  and then nothing is protected): after an update under a running host, Desktop and Downloads refused at once,
  Documents ten minutes on; a fresh host fixed it. Quick fix 0.4.644: the app names such a host at opening (End N
  Terminals / Not Now) and in Settings ▸ Terminal; seen in the VM. Installed on his Mac and iPhone (headset locked);
  his host from 2026-11-19 showed it, he ended the terminals, the new host checks clean. Not committed.
- **0.4.645:** ⌘C after a program that has the mouse copied the drag itself goes through and leaves that copy
  (`MacProgramCopy`); tests seen failing with each piece broken. Installed on his Mac (running, no crash report) and
  iPhone; the headset locked both times. Installing it replaced the 13:58 host again, so the alert asks at every
  update; a lasting fix proposed in the task note. A sidebar test's race settled; a timing-bound network test
  recorded. Not committed.
- **His answer to the alert at every install:** "This is not ok. Every quit CAN NOT DO THIS." So **0.4.646 (D114):**
  the host runs from an APFS clone of the app in Application Support that updates never touch, made and run once at
  launch; proven in the VM with SIP on (after the app was replaced, the folders still open eleven minutes on, where
  the old way lost them). The alert remains only for hosts an earlier build started: once, at the move to 0.4.646.
- **0.4.647:** copies nothing runs from removed at the app's start (each update had left one, the app's full size).
  Installed over his running terminals at 16:53; eleven minutes on, the same 0.4.646-copy host, intact, read all
  three folders.
- **His questions on the copy ("incredibly inefficient": a 229 MB copy and a 35 MB process to carry the app's name):
  0.4.648 (D115, his word: "yes, build 0.4.648 and test it in the VM first"):** the host is a small app inside the
  app (`Glass Power Tools Terminal Host.app`, `GlassTerminalHost` module, the app's bundle ID and signature, no icon),
  copied out as `host-<cdhash>/Glass Power Tools.app` only when its code changes. The app no longer runs as a host.
  VM with SIP on, his builds' signing identity: an update from 0.4.647 left the running terminals and their host
  as they were; the next server ran under the helper (6.8 MB), read the folders granted before with no prompt, and a
  new folder was asked for as “Glass Power Tools”, recorded under the app's ID; an update to a 0.4.649 twin kept
  the same copy and host. Unit tests 23 + terminal suite 1,341 passed. Not committed.
- **0.4.648 installed on his Mac (07:45, 2026-11-24) and the headset;** his running terminals and their 0.4.646-copy
  host untouched and reading all three folders; the helper's 228 KB copy ready. The iPhone was unreachable.
- **His report (2026-11-24): GitHub Copilot's CLI unreadable in a local tmux terminal → 0.4.649**
  (`tasks/2026-11/2026-11-24_copilot-black-text.md`). Copilot asks the terminal its colours; in tmux, tmux answers,
  and tmux 3.4–3.8 answer black for a pane only control-mode clients show (tmux issue 5843, fixed after 3.8), so its
  prose was #000000. The tmux client now reports the theme's colours per pane (`refresh-client -r`, tmux 3.5+). In the
  VM also: Copilot's GitHub Dark turned the glass solid and its reset did nothing; S6 (SwiftTerm) keeps a program's
  background at the view's opacity, and OSC 110/111 now restore the theme. VM before/after measured; tests 1,348
  passed, the new ones seen failing with each fix undone. **Installed 18:08 on his Mac (running 0.4.649, no crash
  reports), the iPhone, and the headset (on a retry after "Connection interrupted").** Not committed.
- **0.4.649 confirmed by him** with Copilot restarted on tmux 3.8: "Yep, looks good!"
- **His ask: Pi's mark → 0.4.650** (`tasks/2026-11/2026-11-24_pi-mark.md`): `TerminalAgent.pi`, told by the program
  name `pi` (Pi is Node and renames itself; tmux says `node`), its npm packages and `~/.pi`; the press-kit badge as
  the mark, #4D9ABF. Agent tests 17 passed, bites seen. **Installed 19:12 on his Mac (running 0.4.650, no crash
  reports) and the iPhone; the headset was unreachable** (on 0.4.649). Not committed.
- Same evening, his Activity Monitor: three visionOS 27.2 simulators idle since 19 and 21 November (two Apple Vision
  Pro, one another project's; only system apps running) were shut down; the app held 30–36% CPU on 0.4.649,
  not yet looked into (offered).
- **His word (2026-11-24, evening): "update the memory bank, commit, and push. Ship it!"** As for 0.4.612 and 0.4.632,
  that is the release: 0.4.644–0.4.650 and the records committed and pushed, then Mac 0.4.650 (notarized, GitHub
  release, feed entry), TestFlight 650 for iOS and visionOS, and the site. README, RELEASE-NOTES ("What it holds"
  and a Mac release line in 0.4.650) and the site's pages at 0.4.650. `release-mac.sh` now checks the terminal host
  (Developer ID, hardened runtime, the app's designated requirement; seen failing three ways). `LayoutItem` is still
  not in CloudKit's production schema, so the layout (0.4.636) stays refused for released copies too (saves back
  off, Settings says so) until his CloudKit Console deploy; left out of the release's highlights.
- **0.4.650 shipped:** `b737ac73` pushed; Mac v0.4.650 (notarized; the helper's first Developer ID build passed;
  GitHub Latest, downloads byte-identical); feed `321f19ff` pushed; TestFlight 650 iOS and visionOS in Testers, both
  approved in beta review; the site live and checked 111/111 with the feed's zip and signature verified. An
  independent agent check agreed. Record: `tasks/2026-11/2026-11-23_tmux-host-after-update.md` (Shipping 0.4.650).
- **His report (2026-11-25), right after:** with a local folder open in the Editor, Open Folder in Editor "from an SSH
  session" only brought that Editor (the window with his files) forward. 0.4.651 logged each step (at the info level
  by mistake, so nothing was kept); on it his second try worked. Cause from the code: a local tab where `ssh` runs
  reports tmux's folder, the Mac one ssh started in, held by the open project. His choices: the window says it is
  connecting and opens offset; a tab running ssh says so and offers the machine's home folder. **0.4.652** built,
  unit-tested with bites, checked in the VM (which caught the joined command line reading `600` as the machine).
  Task note `tasks/2026-11/2026-11-26_editor-from-ssh.md`. Installed on his Mac (08:27, 2026-11-26) and the iPhone;
  headset unreachable. Not committed.
- **His look at 0.4.652 (2026-11-27):** the offer opened the server's home, "not the cwd on the remote". **0.4.653:**
  the server says where the tab's shell is (`TerminalRemoteShellSession`): over the Editor's connection a script lists
  the account's interactive SSH sessions from /proc, the tab's is picked by its connection's port on the Mac, else by
  start time (clocks compared); tmux on the server is asked for its pane. Open Folder in Editor in such a tab goes
  straight there; anything not found opens the home folder, saying why. Unit tests with bites, a live test on the test
  VM (two real sessions, tmux), and the VM app up to the connection (its machine has no SSH record). Installed on his
  Mac (01:21, 2026-11-27), the iPhone later that day; the headset unreachable. Committed on main at his word
  (2026-11-27), not pushed.
- **His look at 0.4.653 (2026-11-27): "It works!"** The shell's folder on his server opened in the Editor.
- **Next:** the headset on 0.4.653 when reachable (the iPhone has it). His terminals move to the helper when they next all end. His look at 0.4.639–0.4.643; his
  look at ⇧⌘E on 0.4.638; his look at `agy` on 0.4.637; his CloudKit Console deploy, then the layout
  seen on two devices, then phase 2; his Dock-stack SVG check on macOS 27; batching releases and quiet Sparkle
  installs, asked; the headset on 0.4.650 when reachable (it has 0.4.649); the app's 30–36% CPU, offered.

## 2026-11-15 (evening) — the iPhone's Active, from his day on the phone (released in 0.4.621)

- **His reports (iPhone, 0.4.619):** Active "doesn't highlight which terminals need attention / have alerts (the orange
  pulse/highlight)"; Active's Select "doesn't work, so i cant select multiple to add to a set"; moving a terminal
  into another set from the name menu "worked, but it crashed", and after it Active's names were "generic …
  session names".
- **Done, tested:** (1) an Active row whose set has a bell unseen: its symbol orange and glowing as a tab's mark is,
  "Bell rang" to VoiceOver (`GlassActiveConnections.swift`; a glow beneath the row, as a sidebar's, lay over the text
  like a highlighter on the iPhone's list, so not that). `UITests/ActiveBellUITests` passes on an iPhone simulator,
  seen failing with the bell unread. The bell demo (`--demo-bell`) is `terminal-tabs`'s, not `terminal`'s. (2) A
  terminal down and not read since it connected (after a relaunch, every iPhone terminal but the one on screen) is
  named by the machine's last listing (`TerminalSession.nameWhileDown`, Models.swift); `TerminalSessionNamesTests.
  downNamedByTheListing`, 4 checks failing without it. Shows once Active has checked the machine.
- **The "crash":** "screen just went black. no controls" — no crash report on the phone; not reproduced
  (`UITests/TerminalMoveOnIPhoneUITests` passes). His word: "Not worried about it. Let's work on the other stuff."
- **Then built (0.4.620, task note `tasks/2026-11/2026-11-15_active-on-the-iphone.md`, D108):** Select chooses
  sets open here and gathers them (Open N Together, Open N as Tabs In); the bell kept on each tmux session
  (`@glass-bell`, the session's own `alert-bell` hook), so Active marks terminals open on the Mac and bells rung
  while the phone was put away. Each piece seen failing; live tmux test; Mac terminal 1,286, shell 428; iPhone UI.
- **Installed everywhere at his word** ("install it everywhere", 2026-11-16 06:17): Mac, iPhone and headset each read
  back 0.4.620 (620); no crash report on the Mac; the Mac reattached its tmux sessions and every `glass-` session
  there carries the `alert-bell` hook (`tmux show-hooks`), none with a bell kept yet. iPhone and Vision Pro
  simulator suites 874 each passed first.
- **His answer:** "it worked" (a Mac bell seen in the phone's Active). Then: the glow differs on iOS, and terminals
  don't show their coding agent as tabs do, "a constant when a terminal icon is shown". Asked, he chose the glow
  beneath every row at the Mac's strength, and the name menu showing the agent's mark, else the dot.
- **Building (0.4.621, D109, task note `tasks/2026-11/2026-11-16_agent-marks-everywhere.md`):** Active's rows draw the
  tabs' mark through `GlassOpenSession.icon` / `GlassRunningSession.icon` (`GlassSessionMarkPlacement`); the listing
  carries each session's command line (`TerminalTmux.programsScript`); every row's bell glows beneath. Then D110
  (2026-11-16): off the Mac, a terminal whose tmux session the listing leaves out closes, and Active's names drop an
  agent's spinner. Live tests now run only in the VM or a simulator (his rule; `LiveTestGuard`).
- **2026-11-18, local builds verified (Codex):** the owner's requested 0.4.621 (621) Release bundles for macOS,
  iOS and visionOS are in `build/0.4.621/`. All three are arm64 with verified signatures. Active now requires a
  complete, readable tmux listing before closing a disconnected tab. iPhone simulator 5 UI tests passed;
  Vision Pro simulator 65 terminal tests and 4 app UI tests passed. See the D109/D110 task note for details.
  The live Sparkle feed was verified at 0.4.619 before staging the new site.
- **2026-11-18, 0.4.621 released and site verified (Codex):** the owner approved the public Mac release, the external TestFlight
  beta on iOS and visionOS, and the website update. Built from clean worktrees at `7b940e5a`. Mac `v0.4.621`
  is public, notarized, stapled and checked by Gatekeeper. All three GitHub assets match the local files;
  the release tag points to the source commit and the Sparkle signature matches the ZIP. Feed `fe00d199`
  is pushed. After provisioning, all 111 public files and the homepage matched the staged build by SHA-256.
  The live Sparkle feed serves 0.4.621 (621) with `Cache-Control: no-cache`, and its ZIP passed length,
  SHA-256 and Ed25519 verification. At submission, App Store Connect reported both iOS and visionOS
  build 621 as valid and waiting for beta review, with What to Test and Testers membership on both.

## 2026-11-15 — shipping 0.4.619 at his word

- **His word:** "Let's ship 0.4.619" (2026-11-15): commit, push, the Mac release, TestFlight 619 and the site, as
  0.4.618 went. Docs at 0.4.619: release notes (the Mac's eleventh release), README, the site's pages (every device
  ran it on 2026-11-14; the home page's orb dock names the setting).
- **Done (2026-11-15):** `3548dea4` pushed. Built from a clean worktree at it (`tmp/release-619-tree`, the 0.4.618
  one moved): notarized, stapled, Gatekeeper-accepted (Notarized Developer ID); GitHub v0.4.619 with dmg, zip and
  checksums, all downloaded back byte-identical, the tag at `3548dea4`; feed committed `9e4d1a23` and pushed. The
  Mac's eleventh release. TestFlight 619 uploaded from `9e4d1a23` (no Xcode sign-in trouble this time), VALID on
  both in about 3 minutes, What to Test set, in Testers, both `WAITING_FOR_REVIEW`. TestFlight 618: approved on
  both. The site built at `9e4d1a23` (111 files) and staged on the server, matching the build file for file.
- **Found while writing the notes:** the npx marks read the command line from the Mac's process table
  (`MacLocalTmux.foregroundArguments`, `TerminalProcessTable`), so they are the Mac's only; Homebrew's Codex name
  is told on every device. RELEASE-NOTES said it for every device; corrected after `9e4d1a23`.
- **Next:** his provisioning of the site, then every live file checked against the build; then the records commit.

## 2026-11-13 — every window in the orb dock (D107, 0.4.619), while 0.4.618 waits on Apple

- **His ask:** "a toggle to allow all windows to show in the dock all the time"; his choices in D107. Built and unit
  tested (each piece seen failing); task note `tasks/2026-11/2026-11-13_orb-dock-every-window.md`. Not committed.
- **Also in 0.4.619:** agents started with npx or `npm exec`, and Homebrew's Codex in tmux, get their marks (task
  note, last section). His screenshot's unmarked-looking row was Codex, marked correctly (tmux `glass-35`).
- **0.4.618 released (Mac, 2026-11-13):** he accepted Apple's agreement; built from a clean worktree at `e418d41b`
  (`tmp/release-618-tree`), so the uncommitted 0.4.619 work stays out. Notarized, stapled, Gatekeeper-accepted;
  GitHub v0.4.618 with dmg, zip and checksums, all downloaded back byte-identical; feed committed `826f0427` and
  pushed; the site built in the worktree, staged from here, provisioned by him ("done"): 111 of 111 live files match,
  feed no-cache with 0.4.618 first, its zip link the same length. The Mac's tenth release.
- **TestFlight 618:** approved on both (read 2026-11-15); What to Test set, in Testers. iOS went first;
  visionOS's upload failed "Failed to Use Accounts … App Store Connect access for the team is required" (Xcode's
  sign-in had lapsed; the API key can't cloud-sign: "Cloud signing permission error"). He signed Xcode in again
  ("signed in, go ahead"); the export of `tmp/release-618-tree/build/testflight/GlassPowerTools-visionOS.xcarchive`
  with `tmp/release-618/ExportOptions-upload.plist` uploaded, processed VALID, and `testflight-618.py --only
  VISION_OS` submitted it. **Lesson:** a lapsed Xcode account shows only at export; the iOS export before it worked.
- **0.4.619 checked (2026-11-13 evening), not committed:** builds for all three with the agent change; suites shell
  426, terminal Mac 1,282, iPhone and Vision Pro simulators 871 each. The history reader's timing test failed once on
  the iPhone simulator (28.2 of 27): its allowance was the Mac's; now per platform, measured, each seen failing with a
  regular expression per entry (task note). The macOS VM: the setting on brings the dock with the open terminal's
  faint orb, a click brings it forward, off hides the dock, put away and back keeps it. Vision Pro simulator: a new
  UI test, passing three times, seen failing twice; the shared simulator was taken over once by another project's
  app (the task note says how to tell). **Installed (read back):** the Mac 0.4.619 (619), 2026-11-13 19:00, no crash
  reports; the iPhone 0.4.619 (619), 20:44; the headset 0.4.619 (619), 2026-11-14 17:06, once it was on (unavailable
  overnight). Next: his word to commit and ship.

## 2026-11-13 — the small defects (B-X11, B-X19, B-X20, B-X24), at his "do the defects"

- **Shipping at his word (2026-11-13):** "Let's ship 0.4.618", with 0.4.617 in it. The Mac release, TestFlight 618
  and the site follow 0.4.616's steps.
  **Done:** committed `e418d41b` and pushed. **Blocked on him:** Apple refuses with "A required agreement is missing or
  has expired" (403) for the notary service and for every App Store Connect read, so `release-mac.sh` stops before
  archiving and TestFlight cannot upload. He accepts it in App Store Connect ▸ Business (account holder). Then:
  `release-mac.sh 0.4.618 618 tmp/release-618/notes.html`, the GitHub release, the feed, TestFlight 618, the site
  (its pages already link v0.4.618: not deployed before the release exists). `release-mac.sh` now prints Apple's
  answer: it called this a missing notary profile (uncommitted).
- **His word:** "do the defects" — the five offered as needing nothing from him. **B-X7 left out, and told to him:**
  the 2× request needs his eyes on the headset ("needs the headset to measure and to judge", 2026-10-13 note), and
  the whole-frame copy (`FrameConverter.copy`, one BGRA copy per frame by design; the whole visible region uploaded
  per new frame) is a performance rework to measure on the headset, not a small fix.
- **Changed (not committed):**
  - B-X19 `SchemaBrowserView.swift`: database and table rows are buttons to assistive technology, the click their
    default action.
  - B-X20 `GlassDatabaseScenes.swift`: `DatabaseWorkspaceNotFoundView`, a database window's size (and glass on
    Vision Pro).
  - B-X11 `Constants.swift` (`DatabaseQueryMenuAvailability`; `canFormat`, `canExplain`), `DatabaseWorkspaceView.swift`,
    `TableDetailView.swift`, `QueryEditorView.swift`: a table tab's Format SQL, Query History and Saved Queries; the
    menu's verbs go to the window's own scope (`databaseQueryMenuScope`), not the session, which a second window on
    the same connection answered too (Execute included).
  - B-X24 `SFTPBrowserView.swift`, `MacTerminalOverview.swift`: Insert Path brings its terminal forward on the Mac;
    `reveal(sessionID:)` also focuses the pane.
  - Tests: `DatabaseQueryMenuTests`, `DatabaseWorkspaceNotFoundTests`, `MacRevealSessionTests`.
- **Validation:** each new test seen failing with its fix out; database suite 357 (25 live skipped); Mac terminal
  1,280, simulators 869 each; the menu, its sheets and the rows' `AXButton` roles seen in the macOS VM. Two windows on
  one connection not exercised. Task note `tasks/2026-11/2026-11-13_small-defects.md`.
- **Built** 0.4.618 (618) for all three. **On his Mac, the headset and the iPhone** 06:53, each read back; the Mac running, no
  crash reports. Every device current.
- **Next:** commit 0.4.617 and 0.4.618 and ship only at his word. He is away from
  the headset (2026-11-13 morning) and was offered the decisions sitting, SSH agent and MFA sign-in, SFTP folders.

## 2026-11-13 — Backlog status taken; in-app feedback set aside

- **His ask:** "What remains from the original task lists?" Every ID in the 2026-10-12 inventory is checked in
  `tasks/2026-11/2026-11-13_backlog-status.md` (the inventory points there). About 36 of 144 done, 20 partly.
- **Set aside at his word:** in-app feedback filed as GitHub issues ("Let's leave the feedback out for now"). Found
  on the way: App Store Connect refuses TestFlight feedback reads with "A required agreement is missing or has
  expired" (FORBIDDEN.REQUIRED_AGREEMENTS_MISSING_OR_EXPIRED); an agreement waits for him under Business.
- **Next:** his pick from the status note; 0.4.617 still uncommitted (below).

## 2026-11-12 — Claude Code from npm gets its agent mark (0.4.617, built, not committed)
- **His word:** "build the fix as 0.4.617", after asking whether agent detection works for local terminals
  outside tmux. Task note `tasks/2026-11/2026-11-12_npm-claude-agent-mark.md`.
- **Changed:** `Sources/GlassTerminal/TerminalAgent.swift` (`agent(named:)` takes `.exe` names; a program run
  from inside an agent's package is that agent, never an interpreter, shell or runner);
  `Tests/GlassTerminalTests/TerminalAgentTests.swift` (`byProgramPath`); `Tests/GlassTerminalTests/macOS/LiveLocalAgentTests.swift`
  (new: `claudeInFront`, `npmClaudeInFront`); `RELEASE-NOTES.md` 0.4.617.
- **Validation:** the new checks fail on the old code, then pass; the interpreter guard's check fails without it;
  the local read's test fails when pointed at the shell. Mac terminal 1,279, iOS and visionOS simulators 869
  each, all passed.
- **Built** 0.4.617 (617) for all three. **On his Mac** 13:36 and **the iPhone** 13:36, read back; the Mac running, no crash reports. **The
  headset** 19:22, the first time it was in reach since 2026-11-10, read back 0.4.617 (617). Every device current.
- **Next:** commit and ship only at his word.

## 2026-11-11 — 0.4.616 shipped (Mac release, TestFlight 616)
- **His word:** "ship it" (2026-11-10), then "Please release this app. i've already given permission." for the
  GitHub release, which the auto-mode classifier had refused as a public surface. Committed `5bc77b45` (0.4.614–0.4.616,
  the help, docs and memory bank) after `0e348599` (0.4.613) and pushed.
- **Mac:** `release-mac.sh 0.4.616 616`: notarized and stapled; GitHub release v0.4.616 (published 2026-11-11) on
  `5bc77b45` with dmg, zip and checksums, all three downloaded back byte-identical to the build, the feed's zip URL
  serving the same length; the feed entry committed after the release. The Mac's ninth release.
- **TestFlight 616** (iOS and visionOS) uploaded, processed in about three minutes, What to Test on both, in Testers
  (read back from the group). Beta review approved the visionOS build by 2026-11-11 midday and the iOS build by
  2026-11-12 morning: both `BETA_APPROVED` with their review submissions APPROVED (read back on 2026-11-12, and
  rechecked by an independent agent), so testers on every platform can install 616.
- **Devices:** the Mac and iPhone on 0.4.616 (616), read back, no crash reports. The headset out of reach since
  2026-11-10 evening, through three 12-hour watches (the last ended 2026-11-12 10:24); a fourth installs it when it
  appears.
- **No Claude mark for Claude Code installed through npm (found 2026-11-12, Mac 0.4.616):** that install's command
  is `…/@anthropic-ai/claude-code/bin/claude.exe` (`npm view @anthropic-ai/claude-code bin`), and run under that
  name, `TerminalAgent.identify` finds no agent, on the command line or as tmux's program name; `claude` is found.
  The process path itself works: `Tests/GlassTerminalTests/macOS/LiveLocalAgentTests.swift` (new, not committed)
  runs zsh in a PTY with the app's integration and `claude` in front, and passes; with the check reading the shell
  instead of the group in front, it fails at its `told` expectation (proven 2026-11-12, source restored). Claude
  Code's `claude bg-spare` runs in a terminal of its own under `claude bg-pty-host`, never in a tab. Fixed in
  0.4.617 at his word (the 2026-11-12 section above).
- **The site:** live with the 0.4.616 pages, help and feed (staged from here, provisioned by him): 111 of 111 live
  files match the build by hash; the feed is served no-cache with 0.4.616 first. Its device sentences say the
  Vision Pro ran 0.4.612.
- **Independent check (2026-11-11):** an agent rechecked from the raw sources: the release assets and the feed's
  zip byte-identical to the build; the feed's EdDSA signature valid against the public key in 0.4.616 and 0.4.612
  (so 0.4.612 accepts the update); the dmg and its app notarized, stapled and accepted by Gatekeeper; local main
  equal to origin/main.
- **Open with him:** his Allow at the notification prompt on his Mac; his headset try of 0.4.611 with the keyboard
  hidden; the iPhone-simulator Tools tap that goes home; line-editing keys with a hardware keyboard on iPad and
  Vision Pro not done.

## 2026-11-10 — moving along the command line as a Mac does (0.4.616, Mac), shipped in 0.4.616
- **His word:** a user asked for editing "like Apple's terminal - holding keys while using arrows"; "Is this already
  a feature?" No: a probe showed ⌥←/⌥→, ⌥⌫ and ⌘⌫ sent nothing and ⌘←/⌘→ moved a word. He chose ⌘←/⌘→ the line's
  start and end. Task note `tasks/2026-11/2026-11-10_mac-line-editing-keys.md`.
- **Built, not committed:** SwiftTerm S5 (`PATCHES.md`), `MacTerminalArrowKeysTests`, help, release notes 0.4.616.
- **His badge report ("didn't clear on view of the window"):** clearing is per terminal, when its tab is in front;
  the bells I rang were in `glass-16` and `glass-17`, whose names other tabs share. He chose to keep it per terminal.
  The VM showed choosing the rung tab clears it (2 → 1 → none).
- **Docs and help (his "update the docs and help with the new features!"):** help for 0.4.613–0.4.616 (lost
  connection, machine out of reach and Tailscale, the Dock count, the line-editing keys; suggestions' ⌘→), the
  registry, README's "What it does", PRIVACY.md's permissions (notifications), decisions D104–D106, release notes.
  The site builds (its address guard refused Tailscale's range written as addresses; reworded). The site's pages
  wait for the next release, as they say 0.4.612.
- **0.4.616:** on the Mac 21:20 and the iPhone 21:20 (read back, no crash reports); the headset unavailable all
  evening, `install-devices-616.zsh` watching.
- **Not committed:** 0.4.614, 0.4.615, 0.4.616 and these docs.

## 2026-11-10 — the Dock counts the terminals that rang out of sight (0.4.615, Mac)
- **His word:** "badges for the number of terminals that need attention … nothing in the dock if the user is on
  another virtual desktop or has windows covered"; then, asked: the permission "at the next launch", and "dock
  count, notification, or both (in settings)". Task note `tasks/2026-11/2026-11-10_dock-bell-count.md`.
- **Built, not committed:** `MacBellBadge.swift` (count, notification, setting), `TerminalBellNotice` hooks, the
  shared notification delegate (`GlassSystemNotifications`), the launch-time ask, Settings ▸ Connections ▸ A bell
  rung out of sight; help, release notes 0.4.615.
- **QA:** unit 7, each piece seen failing; the macOS VM with permission (badge 2 → 1, the banner pictured); Mac
  terminal 1,271, shell, desktop and connection UI suites passing (one test settled: the type-ahead chips' ornament
  recorded as allowed, D102).
- **0.4.615:** on the Mac 20:45 (read back, running, no crash reports) and the iPhone 20:43 (read back, no crash
  logs); the headset unavailable, `install-devices-615.zsh` watching. His Allow at macOS's prompt still to come.
- **Not committed either:** 0.4.614 (the machine out of reach, Tailscale), below.

## 2026-11-10 — a machine out of reach, and Tailscale off (0.4.614)
- **His word:** his MacBook Pro, with dozens of tmux terminals, asleep in his bag: from the iPhone and Vision Pro
  they "try to connect, but time out, some show detached, as if they could be reattached"; and "recognize tailscale
  IP ranges and notify the user (like the last feature) when tailscale is required". Task note
  `tasks/2026-11/2026-11-10_machine-out-of-reach.md`.
- **Built, not committed:** 15 s connects; the pool fails waiting sign-ins with a not-answering one; a window's
  pass stops dialling such a machine (`TerminalMachineReach.swift`); Active forgets a "Detached" it couldn't check;
  the reason kept when auto-reconnect gives up; no per-try banners; `GlassTailscaleReach` (GlassShell) checked
  before dialling in terminals, desktops and direct databases, the panel titled Tailscale Is Off. Help, release
  notes (0.4.614), progress, toc, November index.
- **QA:** unit, each piece seen failing; the real network (ten terminals on an address nothing answers: 15.07 s,
  over 120 s without the pass stop); Mac and package suites; UI 3 on the Vision Pro and iPhone simulators.
- **0.4.614:** built for all three; on the Mac 16:58 (read back, running, no crash reports); on the iPhone 17:49
  when it came back (reads back 0.4.614 (614); none of its 816 crash logs is the app's). The headset was
  unavailable (0.4.613 never reached it either); `install-devices-614.zsh` installs it when reachable.
- **Next:** his try with the laptop in the bag; his other requests.

## 2026-11-10 — a terminal without its connection says so in the window (0.4.613, committed `0e348599`)
- **His word:** "a disconnected terminal shows a red text under the name in the tab, but the window itself still shows
  what looks like a connected window … Dim the window, add a close or reconnect UI to the center of the window." The
  first of "a few user requests to address". Task note `tasks/2026-11/2026-11-10_terminal-connection-lost-panel.md`.
- **Built, not committed:** `TerminalConnectionNotice` (new) and its panel; `TerminalWindowView` dims the text and
  shows it; Close Terminal on the Mac now closes the pane (it disconnected and left a "Connection Failed" pane);
  `--demo-connection-lost` for UI tests; help's "When a terminal loses its connection".
- **QA:** unit 8 of 8 (seen failing), Mac `GlassTerminalTests` 1,257; UI 2 of 2 on the Vision Pro and iPhone
  simulators (seen failing without the panel); the macOS VM. Found and fixed on the way: the iPhone panel's reason
  line not drawn (selectable text), the Mac panel mid grey (now the theme's light or dark).
- **0.4.613:** built for all three; on the Mac 16:08 (read back, running, no crash reports). The iPhone and headset
  were unavailable: a watcher installs each when it is reachable (`<work>/install-devices-613.zsh`).
- **Next after this:** his other user requests.

## 2026-11-09 — 0.4.612 shipped (Mac release, TestFlight 612)
- **His word:** "update the memory bank, docs, help, etc. commit. Ship it!", then "you can run that" for the GitHub
  release, which the auto-mode classifier had refused as a public surface. Committed `abc2cd91` (0.4.611–0.4.612,
  the help, docs and memory bank) and pushed `b28c27aa..abc2cd91`, so 0.4.604–0.4.610 are public too.
- **Mac:** `release-mac.sh 0.4.612 612` (Xcode 27.2, 27B52): notarized and stapled; GitHub release v0.4.612 (Latest)
  on `abc2cd91` with dmg, zip and checksums, the downloads byte-identical to the build and the feed's zip URL serving
  the same file; the feed entry committed after the release. The Mac's eighth release.
- **TestFlight 612** (iOS and visionOS) uploaded, processed in about ten minutes, What to Test on both, in Testers
  (the external group), both `APPROVED` by beta review the same day (read 2026-11-09).
- **The site:** built with the 0.4.612 pages, help and feed; he staged and provisioned it ("done"; the classifier
  refuses the staging write since 2026-11-03): all 111 live files match the build by hash, the feed offers 0.4.612.
- **Checked independently** (an agent, from the raw sources): the release Latest on `abc2cd91`, assets passing their
  checksums, the dmg notarized and stapled, Sparkle's signature valid over the zip, main pushed and clean, both
  TestFlight builds waiting for beta review. One stale line found on the home page: "Coming to the beta with 0.4.574".
  Fixed at his word ("fix the 0.4.574 line"): the Duo section now says "Both are in the beta." (0.4.574's pages and
  0.4.591's full-width desktop are both in approved builds, 603 and 612). Deployed by him the same evening: all 111
  live files match the build by hash.
- **Found before the commit, open:** on the iPhone simulator a first tap on a terminal's Tools sometimes sends the
  app to the home screen while it keeps running (2 of 8 runs at 0.4.612, 3 of 5 at `64b4fa1d`); cause not found
  (`progress.md` Known and open; the folder-button task note). Still open with him: his headset try of 0.4.611 with
  the keyboard hidden, the accept key (→ or Tab), the upstream SwiftTerm issue.

## 2026-11-05 to 2026-11-09 — 0.4.604 (D100) to 0.4.612, shipped as 0.4.612
- **D100** (0.4.604, on all three devices): a machine is the name it was given; a shared address no longer folds two
  machines into one (`tasks/2026-11/2026-11-05_machine-is-its-name.md`). His repair steps and the D27 question are
  with him.
- **SwiftTerm test app** (`2026-11-05_swiftterm-199-test.md`): SwiftTerm draws Vision Pro at 1 pixel a point. He
  asked for options from the simulator rather than a headset run, then chose option 1.
- **D101** (0.4.605; 0.4.606 on all three devices): SwiftTerm 1.20.0 vendored with the scale fixed; Vision Pro draws with Metal
  (`2026-11-05_vision-metal-full-scale.md`). Validation and installs in that note.
- **2026-11-06, his "fixed that." (fix that):** `GlassTerminalTests` builds and passes on the visionOS (738) and iOS
  (737) simulators, as well as the Mac (1,110). Changes are to tests only; the reasons are in the D101 note's last
  section. Two Vision Pro tests skip without an app's window scene; whether to add an app-hosted test target is his
  call.
- **2026-11-06, a user's screen full of zsh prompts after resizing a local tmux tab** (his "resising the window did
  that!"): zsh's resize redraw clears from the top-left corner, and tmux's `scroll-on-clear` copied the prompt into
  the session's history each time; a re-read put the copies in the tab's scrollback and a growing window brought them
  down. Fixed in `TmuxControlClient` (`set-option -wq scroll-on-clear off` on the window it follows), proven in the
  macOS 26 VM with tmux 3.7c, a biting live test, Mac `GlassTerminalTests` 1,111 passing.
  `tasks/2026-11/2026-11-06_tmux-resize-prompt-copies.md`. Also there: **Scale Text did nothing in a local tab in
  tmux** (the same user; he reproduced it on 0.4.606): the pane waits for a size report SwiftTerm sends only for its
  own process. Fixed in `MacLocalProcessDelegateProxy.sizeChanged`; not related to D101 (evidence in the note). One
  defect found and not fixed: a fast drag's race with tmux's answers. **0.4.607 (both fixes and type-ahead)
  installed on the Mac and iPhone at his word, 2026-11-06 22:22**; the headset stays on 0.4.606. His reply on
  Scale: "It used to work with tmux just fine": an independent read of the history was asked for.
- **2026-11-06, IN PROGRESS: type-ahead in terminals (D102),** his "write up the plan, then begin the build of all of
  it". Plan and order of work: `tasks/2026-11/2026-11-06_type-ahead.md` (its Progress section is the checkpoint).
  Helper agents own only their new files (history parsers and secret filter; shell integration scripts and
  installers; common tools' data); this session owns the rest and the memory bank.
- **His "No surprises for users (like not being able to paste an image into the terminal)"** (2026-11-06):
  another program's input is never offered over or kept (the typed-keys fallback needs this Mac's foreground check);
  fish 4's marks; server start-up files only appended to, removed with the editor's verified save, links kept;
  ⌘V of a picture on the Mac goes where a drop goes (it never did anything; an independent search of every ref
  agrees). Mac `GlassTerminalTests` 1,224 passing in 15.5 s after two heavy suites came off the main actor. Live
  against the test VM: install, removal, appended lines and a linked `.bashrc`; the test VM's `.bashrc` checked unchanged.
  The two macOS VMs stopped. **Found by the real app on the Vision Pro simulator:** no SSH terminal ever offered
  anything (type-ahead wired into the local engine's attach only); fixed and tested. Chips moved off the terminal's
  text by his choice: above the keyboard bar on iPhone/iPad, an ornament on Vision Pro (D102 amended). Mac 1,226,
  iPhone sim 832, Vision Pro sim 832, all passing.
- **Committed at his word ("Let's commit here", 2026-11-08), not pushed:** 0.4.604–0.4.609 in one commit on `main`,
  with release notes for each build; scanned first (the test VM's name taken out of the new lines). 0.4.607 installed
  on the Mac and iPhone at his word (2026-11-06); **0.4.608** (type-ahead in
  tabs in tmux, programs on PATH) on both 2026-11-07 00:03, then **0.4.609** (typed paths completed) at 00:41, read
  back on both; the headset stays on 0.4.606. **His word on 0.4.609 (2026-11-07):** "Looks friggin amazing now";
  Scale Text still works in tmux. Push and
  the upstream SwiftTerm issue each wait on his word. Open for him: the accept key (→ as built, or Tab).
- **2026-11-07, his Mac ran out of memory** (swap near full; other apps' processes, not this one, about 1 GB) and the
  app beach-balled from 13:15 until he force quit it; no hang report was written. A hang watcher now runs on his Mac
  (outside the repo, at his ask) and samples the app if its main thread stops answering; its reports sit in the
  working-files folder.
- **2026-11-08, his "yes" to fixing two defects** a review of another terminal's source pointed to (the review is
  kept outside the repo, at his word): **0.4.610** leaves control characters out of every paste and drop (a pasted
  end-of-paste marker had let the rest run as typed), frees closed terminals on iPhone, iPad and Vision Pro
  (SwiftTerm's display link held each view, its `Terminal` and scrollback), and types a dropped file's format or C1
  characters as UTF-8 bytes. Each test seen failing first; `GlassTerminalTests` Mac 1,243, iPhone and Vision Pro
  simulators 845 each, all passing. `tasks/2026-11/2026-11-08_paste-controls-and-closed-terminals.md`.
  Installed and read back on the Mac and iPhone. **Committed at his word ("commit", 2026-11-08) as `383a5379`, not
  pushed.** Then his "push the latest to vision": 0.4.610 built for Vision Pro (Release); the headset was
  unavailable for two hours, then installed at his "vision is up" (2026-11-08 22:59) and read back as 0.4.610. No
  Glass Power Tools crash reports on it; the newest memory and jetsam reports name other processes.
  Then his "get everything committed, the memory bank updated, and all related docs and help": the help's Paste
  (control characters left out) and Drop (`$'…'` names) in `site/help/terminal-sessions.md`, SECURITY.md, D103,
  D102's status, progress rows for 0.4.604–0.4.610 (and 0.4.593–0.4.600 marked released), patterns, techContext's
  display-link fact, the toc's November rows. The site built locally; deploying it waits on his word.
- **2026-11-08 (late), his "I can't scroll to the latest lines... it jumps and stutters"** in a tmux tab with Codex
  at work, on the headset: SwiftTerm's UIKit view kept its row from where the hand let go, so a flick's coast was
  undone by the next output. S4 (`Packages/SwiftTerm/PATCHES.md`), seen failing first (60 rows back); 848 passing on
  the iPhone and Vision Pro simulators. **0.4.611 on the Mac, iPhone and headset, read back.** He said
  showing the system keyboard smoothed it and the hide-keyboard choice brought it back; the fix doesn't explain
  that, so the headset's scroll log lines now carry `top=`, `of=`, `keyboard=` and a `coast ended` line. Next: his
  try with the keyboard hidden, then copy the log
  (`tasks/2026-11/2026-11-08_flick-coast-snaps-back.md`).
- **2026-11-09, his "Where is my folder icon for this connection!?"** on a Mac SSH tab (outside tmux) to an Ubuntu
  server: Open Folder Here read only a bare OSC 7 path, which no shell sends, and Ubuntu's bash sends no OSC 7 (its
  title names the folder). The button is always there now; the folder comes from tmux, OSC 7's URL, or the last
  prompt's title (kept while Codex has the title), else home. Seen failing first; Mac 1,249, simulators 853 each.
  **0.4.612 on the Mac, iPhone and headset, read back.** His "It worked!" on the Mac
  (`tasks/2026-11/2026-11-09_folder-button-every-ssh-terminal.md`).
- **2026-11-09, his "update the memory bank, docs, help, etc. commit. Ship it!"**: the help brought current through
  0.4.612 (Open Folder Here and Open Folder in Editor on every terminal, ⌘V of a picture on the Mac, and type-ahead,
  which the help had never described: Suggestions as you type, and the Settings ▸ Suggestions page); release notes,
  README and the site's pages at 0.4.612, a Suggestions card and limit on the terminal page. Committed with 0.4.611
  and 0.4.612; then shipped as 0.4.603 was: push, the Mac's eighth release, TestFlight 612, the site staged.

## 2026-11-05 — 0.4.603 shipped (Mac release, TestFlight 603)
- **His word:** "go ahead, ship it". Committed `af5257e5` (0.4.601–0.4.603) and pushed; `release-mac.sh 0.4.603 603`
  (Xcode 27.2): notarized and stapled; GitHub release v0.4.603 (Latest) with dmg, zip and checksums, downloads
  byte-identical to the build; the feed entry committed `9a648f14` and pushed. README, site status lines (Vision Pro in
  the beta since 574, not "to follow"), release notes and help name 0.4.603. All three devices on 0.4.603, read back.
- **TestFlight 603** (after he signed Xcode in again; the first export failed "App Store Connect access … required"):
  uploaded for iOS and visionOS, both VALID, encryption answered by Info.plist, What to Test written, both in Testers,
  both submitted for beta review (WAITING_FOR_REVIEW).
- **Site live (2026-11-05):** he staged and provisioned; all 111 live files match `_site` by hash, the feed offers
  0.4.603, and its zip answers 200 at the release's size.
- **Next:** TestFlight 603's beta review (iOS and visionOS waiting); his headset check of the liquid orbs, the kept
  dock length and On-Screen Keyboard.

## 2026-11-05 — earlier: the dock keeps a hand's length; On-Screen Keyboard (0.4.603)
- 0.4.602 (Vision Pro, installed): the drop-shaped glass broke into white shards on the headset after a scroll (his
  pictures); visionOS keeps the system's circle of glass, the whole orb stretched to the drop's oval.
- 0.4.603: Settings ▸ Terminal ▸ On-Screen Keyboard (Automatic / Only When Asked; he chose a setting); the dock keeps
  the length a hand gives it as its longest, to whole orbs, on both docks. Unit tests bitten; Vision UI tests running;
  then the Mac in the VM, then builds and installs. Task note `2026-11/2026-11-05_dock-length-keyboard.md`.

## 2026-11-05 — earlier: the orbs as liquid (0.4.601)
- His "actual liquid effects with metal ... a snap to wobble jelly feel" (choices: Metal shaders with Apple's glass,
  drops falling into a busy orb, a wave through the row). Drops' physics in `GlassOrbJelly` (tested, each check seen
  failing); a SwiftUI layer shader for the ripples; the glass in the drop's shape; the Mac dock's panel springs.
  Filmed in the Vision simulator and the macOS VM; liquid costs about 3–5 % of a core in the VM. Package 3,364.
  0.4.592–0.4.600 committed at his word (`5ebfd0be`, not pushed); 0.4.601 uncommitted. Task note
  `2026-11/2026-11-05_liquid-orbs.md`.

## 2026-11-05 — earlier: the dock a row or a column; Focus Mode the app's (0.4.600)
- His dock ask (choices: scroll along it, fit the orbs, both docks): `GlassOrbLine` replaces the wrapping flow on Vision
  Pro and the Mac; Settings ▸ Appearance ▸ Orbs ▸ Dock; a hand resize springs back; a re-docked window goes back into
  its row. His Focus ask: Focus Mode no longer closes as a terminal's view goes away (docking), closes itself after the
  last terminal; one environment for the app (This Window's gone). Unit and 11 Vision UI tests pass (the Focus one fails
  with the old closing); macOS VM checked. 0.4.600 on all three, read back. Uncommitted (0.4.592–0.4.600). Task note
  `2026-11/2026-11-05_dock-orientation-focus-app.md`.

## 2026-11-05 — earlier: no mini keyboard on Vision Pro with a hardware keyboard (0.4.599, on all three)
- His "yes, hide the mini keyboard": `GlassSystemKeyboard`; terminals and remote desktops give an empty input view while
  a hardware keyboard is connected; Keys ▸ Show/Hide Keyboard for dictation and emoji (desktop: Type Text…). Seen in
  the simulator; Magic Keyboard typing on the headset unproven. Package tests 3,353. 0.4.599 read back on all three.
  Task note `2026-11/2026-11-03_vision-keyboard-bar.md`.

## 2026-11-05 — earlier: Files keeps its size; Fine Position in every moon (0.4.598, on all three)
- His "remember the user's preference for sizing. It opens a little too wide now": `SFTPBrowserWindowSize`, the size a
  Files window is left at opens the next, 960 × 500 first; `defaultSize` found to override the placement's size, so
  removed. His "The fine tune option is not in my moon?": each terminal's view kept its own Focus Mode flag; every
  moon now follows the app's one Focus Mode (UI test fails without, passes with). Package tests 3,350 pass. 0.4.598
  installed and read back on the Mac (no new crash reports), iPhone and headset. Uncommitted. Task notes `2026-11-05_vision-files-rows.md`,
  `2026-11-05_focus-moon-fine-position.md`.
- Still waiting on him: the mini keyboard (hide while a hardware keyboard is connected?).

## 2026-11-05 — earlier: Vision Pro Files shows the names (0.4.597, on all three)
- His photo: the Files window from a terminal's folder button, every name "…". Now 1100 wide; `SFTPFileRowLayout` gives
  way (permissions, then the buttons into a ⋯ menu, then the date); folders' and files' columns in line. Tested
  (bites), checked in the visionOS simulator at 1100 and 760; package tests 3,347 pass. **0.4.597 installed and read
  back on the Mac, iPhone and headset.** Uncommitted, with 0.4.592–0.4.596. Task note
  `tasks/2026-11/2026-11-05_vision-files-rows.md`.

## 2026-11-04 — earlier (before his reboot)
- **Uncommitted in the tree:** 0.4.592 (Vision repaint band + draw counts), 0.4.593 (the bell notice), 0.4.594–0.4.596
  (the Editor's undo, Edit menu, iPad/Vision keys). Nothing committed or pushed since 2147bcc5; each on his word.
- **Installed:** 0.4.596 on all three, read back (iPhone and headset 2026-11-05); since then 0.4.597 (above). Release
  builds ready in `<work>/dd-vision` and `dd-ios-dev`; install and read back when he says they're awake.
- **Waiting on him:** (1) the keyboard question — build "hide the mini keyboard while a hardware keyboard is
  connected" (an empty input view; probed in the visionOS simulator, unproven on the headset) for terminals and the
  RDP desktop, plus a "has the keyboard" mark per window? Editor too? Task note
  `tasks/2026-11/2026-11-03_vision-keyboard-bar.md`. (2) Headset tries of 0.4.596's editor keys (⌘G/⌘E/⌥⌘F),
  Transformations, Settings ▸ Editor ▸ Spelling and Substitutions. (3) Offered, not asked: a "Shade" immersive dimmer
  (`.preferredSurroundingsEffect(.dim(intensity:))`) for a bright room.
- **Open:** Vision typing unseen until a resize — read the headset's file (`drawn whole`/`drawn in part`) next time.
- The bell notice was seen working on the headset (his photo, "bad ass": a dock tab icon orange).

## 2026-11-03 — earlier: the Editor first class like TextEdit (0.4.594 undo, 0.4.595 the Edit menu, 0.4.596 iPad/Vision)
- Undo/redo on every platform; the Mac's Edit menu as TextEdit's (Find and Replace…, Use Selection for Find, Jump to
  Selection, Paste and Match Style, Spelling and Grammar, Substitutions, Transformations, Speech); Replace in the find
  bar. Tested (bite), checked in the VM. Then 0.4.596: iPad, iPhone and Vision Pro key commands (⌥⌘F, ⌘G, ⇧⌘G, ⌘E,
  ⌘J, ⌥⌘L, text size), Transformations in the selection menu, Settings ▸ Editor ▸ Spelling and Substitutions; iPad
  UI test with real keys passes (bites); the Vision runner can't send SwiftUI shortcuts, so the find keys are for the
  headset. Mac on 0.4.596. Uncommitted. Task note `tasks/2026-11/2026-11-03_editor-undo.md`.

## 2026-11-03 — earlier: a terminal's bell marked in orange until seen (0.4.593)
- **His ask:** an indicator when a terminal rings its bell: orange icon for the tab when its window is in the dock,
  orange glow under the tab when it's visible but not selected; exposé and coverflow my call (tiles glow beneath;
  Vision Pro's carousel lights the tile's edge). Built on every platform, tested (bites), seen in the visionOS
  simulator and the macOS VM. 0.4.593 building for Mac, iPhone, Vision Pro, to install. Uncommitted. Task note
  `tasks/2026-11/2026-11-03_terminal-bell-notice.md`.

## 2026-11-03 — earlier: Vision Pro typing unseen until a resize (open; 0.4.592 on the headset)
- **His report:** typing in a restored terminal on Vision Pro doesn't show until the window is resized. A misplaced
  repaint band was found and fixed (`TerminalRepaintBand.rect(screenTop:)`, tested, bites), but 0.4.592's counts show
  the headset redraws the whole terminal for every band (288 draws, none in part), so it isn't the cause. His
  "typing shows now" was on 0.4.591 by the file's times. **Open:** the next occurrence, read from the file
  (`drawn whole`/`drawn in part` beside keys and line repaints). Uncommitted. Task note
  `tasks/2026-11/2026-11-03_vision-typing-unseen.md`.

## 2026-11-03 — earlier: the Duo's desktop gets the top half's full width, below a band (0.4.591)
- **Latest:** his "the curve eating the top of the screen": his choice, a 40-pt band with small glass controls inset
  by `containerCornerInsets`, the remote screen full width below it. Built, tested (bites), the site picture taken
  again; committed and pushed (2147bcc5). 0.4.591 (with the band) installed and read back on Vision Pro and his
  iPhone (an 18 Pro Max, renamed so today). **Site live** after he staged and provisioned it: all 111 files match the
  build.
- **His ask**, with a photo of another app: "How are they getting a full screen on the top for the desktop?"
  Answered (Sill read from source, Headroom from coverage): no status bar or bar over the picture, and the Mac's
  picture shaped to the half. His choice: "yes, do the bars first".
- **Built:** stood like a laptop, the desktop hides the status bar and its bar; Back, Settings, Clipboard and ⚡ in the
  strip under the fold (`GlassFoldDeck` `back:`, `GlassActiveConnectionsBolt` shared with the toolbar). Help and
  release notes 0.4.591. Task note `tasks/2026-11/2026-11-03_duo-desktop-top-half.md`.
- **Checked:** new Duo UI test passes, seen failing without each half; five other deck tests pass; the two
  keyboard-switch tests fail identically on the code before the change (the simulator has a hardware keyboard on
  since today's fresh boot; Device Hub's switch isn't scriptable). Not installed anywhere (no physical Duo known).
- **Open for him:** a Mac's shape in the half (High Performance following the fold, or a one-window mode); the
  library under an in-page desktop is in the accessibility tree (found, not changed).
- **Then his "site screen shots … updated and pushed. The new coverflow view for terminals too!" and "install on
  Vision and iPhone now":** the Duo laptop picture taken again (the demo desktop can now resize, DEBUG flag), the
  carousel on the home and terminal pages (Mac from the VM, Vision Pro from the simulator). 0.4.591 Release built
  for iPhone and Vision Pro; both devices were unavailable to devicectl, so not installed yet
  (`<work>/install-591.sh` installs and reads back). Commit and push at his word; the site deploy
  needs his staging on the host.

## 2026-11-03 — the overview and carousel off the Mac (D99)
- **His report** on his iPhone and headset (both 0.4.583, read back): "both seem to be missing coverflow and the new
  expose" — D96/D97 were Mac-only. **His choices:** a Terminal View button on iPhone and iPad (Tabs, Grid,
  Carousel); on Vision Pro the carousel in real depth. Plan in D99 and
  `tasks/2026-11/2026-11-03_overview-everywhere.md`.
- **Built (0.4.590, uncommitted):** the carousel, grid, navigation and find shared in GlassShell; Terminal View at the
  top left on iPhone and iPad; Vision Pro's overview redrawn as Show All Windows and its carousel in depth (content
  behind a window's plane draws, measured). The Mac's carousel runs on the shared row, checked in the VM. Tests
  1099/391/56; new tests seen failing. Simulators: iPhone, iPad, Vision Pro. The build took Mermaid 12.3.0 (its
  pre-action), acknowledgements regenerated.
- **0.4.590 installed and read back** on the Mac (running, no new crash report), iPhone and Vision Pro.
- **Next:** his look on the phone and headset (depth tuned from the simulator only). Commit, push and TestFlight at
  his word. Still open: D98's frosted look, the dock's first-drag offset, his 0.4.576 headset check.

## 2026-11-03 — Mac 0.4.589 released
- **His word:** "this is fine. ship it." on 0.4.589, then "approved." for the release run. Committed and pushed
  (c869a828, 0.4.577–0.4.589).
- **Mac 0.4.589 released**, the Mac's sixth: `Tools/Release/release-mac.sh` with Xcode 27.2 (27B52); app and disk
  image notarized and stapled (`spctl`: Notarized Developer ID); GitHub release v0.4.589 (Latest, tag at c869a828)
  with the dmg, zip and checksums, the downloads byte-identical to the build; the feed entry in
  `site/static/appcast.xml`. README, the site's downloads and status lines, and the release notes name 0.4.589. The
  help's Mac dock section corrected (Connections is the icon in a drop of glass, not on a white circle) and says what
  Glass and Material do and why the dock looks frosted.
- **Site live (2026-11-03):** he staged the build and ran provision (the classifier refused my staging write to the
  server); the feed offers 0.4.589, its zip link answers 200 at the release's size, and all 108 live files match the
  build by hash.
- **Next:** not in "ship it", each on his word: TestFlight
  for iPhone, iPad and Vision Pro (574 there; 0.4.589 builds for both); the App Store Connect description. Still
  open: his choice for the frosted look (D98), the dock's first-drag 15 pt offset, his headset check of 0.4.576.

## 2026-11-02 — the orb dock on the Mac (D95)
- **His ask:** "We should consider a dock on Mac, exactly like visionOS for the same reason!" Asked, he chose: the orb
  button docks a window (⌘M stays the Mac's), where the dock floats a setting, Connections in the dock.
- **Built, uncommitted (0.4.577)** (`tasks/2026-11/2026-11-02_mac-orb-dock.md`): the orb's face shared with Vision
  Pro; `GlassMacOrbDock.swift` (model, panel, dock, orbs); the button in every Mac window; Settings ▸ Appearance ▸
  Orbs. A docked window is hidden (`orderOut`), never closed. Checked in the macOS VM (four defects found there and
  fixed); unit tests 9, each seen failing.
- **0.4.577** on the Mac, Vision Pro and iPhone, read back; package tests 3,313 pass.
- **0.4.578** (his ask from his screenshot): the Connections orb as on Vision Pro (white circle, ⚡ count on the rim,
  level with the other orbs); the band across the dock's top gone. Checked in the VM, dark and light. On all three,
  read back 0.4.578.
- **0.4.579 (Mac)**: the dock only as big as its orbs, even edges, no bar (an empty part moves it), names above it
  (his choice), beside a tall one. On the Mac, read back.
- **0.4.580 (all three)**: his ask, "the vision pro 'circle' icon … should be the standard here, not the two arrows"
  for Desktop, Database and Editor on every platform: Shrink to Orb is `circle.circle` everywhere
  (`GlassSessionOrbButton.symbolName`, also the Vision Pro terminal's view menu). Seen in the macOS VM (terminal and
  database toolbars) and the Vision Pro simulator (database and one-tab terminal bars). Mac and iPhone read back
  0.4.580; **the headset was away ("vision pro isn't going to be right now"): it is still on 0.4.578**, its 0.4.580
  build is in `tmp/dd-vision`.
- **0.4.581 (Mac, iPhone)**: his asks: the Mac dock grows from Connections ("the root position"); the "odd corner
  display" was frost rounded at 24 over paint the window shapes more tightly (no border was added): the frost takes
  the paint's radius; and a scroller the Mac showed anyway (`.never`, found in the VM). Tests: shell 385,
  connection UI 67, layers 53; VM checked. Mac and iPhone read back 0.4.581; **the headset is still on 0.4.578**
  (0.4.581 built in `tmp/dd-vision`). `swift test` here needs a `--scratch-path` in the working-files folder (`spm-probe`): the
  repo's `.build` holds the Metal toolchain's old mount path.
- **0.4.582 (Mac)**: his ask, the dock "should also spring back to the shape that shows all of the orbs": it springs
  back on release even when its shape is unchanged; a resized dock is as tall as all its rows (screen-limited).
  VM before/after; shell tests 386. On the Mac, read back.
- **0.4.583 (all three; D96)**: his ask, the window's overview "the same UI as the app's version", and asked, he chose:
  no carousel on Mac or Vision Pro, the overview inside the window, its tabs only. Also ⌫ in Show All Windows' find,
  and a racing sync-notice test settled. Tests 1086/386/67; VM and Vision Pro simulator checked. **Mac, iPhone and
  Vision Pro read back 0.4.583** (`tasks/2026-11/2026-11-02_window-overview.md`).
- **0.4.584 (Mac; D97)**: the carousel back as an album view in the window's overview (his "i dare you"); the
  front holds 3 s under Auto-focus. Tests 1093/386; VM checked. On the Mac, read back. **Proposed next (his question,
  answered yes): one session tile in GlassShell for every overview, All Windows, the Vision Pro grid and the orb.**
- **0.4.585 (Mac)**: the carousel's neighbours stand clear of the front (his screenshot showed them tucked under,
  showing through the glass). On the Mac, read back.
- **0.4.586 (Mac)**: the carousel's side tabs face the middle, as Apple's (they faced out). On the Mac, read back.
- **0.4.587 (Mac)**: the carousel's front larger (the row grows into the window); a sidebar test's bare wait settled.
  On the Mac, read back.
- **0.4.588 (Mac; D98)**: his ask, the dock "use a liquid texture like Apple's", drops not grey discs, Connections
  the same: Apple's Liquid Glass slab (`GlassLiquidSurface`), clear drops, the icon's layers in Connections' drop,
  dots budding, a non-blocking resize, the agent marks' breathing by `phaseAnimator`. **Found: macOS draws Liquid Glass
  clear only in the key window; the never-key dock is frosted** (26.6 in the VM, 27.2 in his screenshots); no public
  switch (D98 lists what was tried and others' reports). On the Mac, read back.
- **0.4.589 (Mac)**: his screenshot of 0.4.588's hover jump and a dark crescent: the `GlassEffectContainer` removed
  (it re-grew drops on hover and hid the count), rows laid out at the width the dock grows to, end arrows after the
  size settles. Filmed at 60 fps in the VM (`vm-liquid-video.zsh`, working-files folder). Tests 1094/387/56.
  (`tasks/2026-11/2026-11-02_liquid-dock.md`)
- **Next:** his choice for the frosted look (D98 Open); the dock's first drag from its top strip lands 15 pt off
  (found, not fixed). Commit, push and TestFlight on his word. His check of 0.4.576's reconnect on the headset is still
  open.

## 2026-11-01 (night): Vision Pro terminals come back when their window is shown
- **His report:** "I'd named a window [name], but both connections show 'disconnected' and didn't reconnect when I
  opened it" (and "still concerned about the dock, active connections, and reliability").
- **Found and fixed** (`tasks/2026-11/2026-11-01_terminals-back-when-shown.md`): on Vision Pro nothing
  connected a down terminal as its window was shown; Active skipped relaunched windows' terminals; a shell that
  ended in the dock left its tab. Now `connectShownTerminals` (on appear, tab chosen, grown from the orb, app back)
  with the existing connect-on-show; `shellEnded`; connection diagnostics in the headset's file. Help and release
  notes 0.4.576. Package tests: one existing Active test updated to the narrowed slot rule; all pass.
- **0.4.576** installed and read back on the Mac, iPhone and Vision Pro (no new Mac crash reports). **Committed and
  pushed at his word** (2026-11-02, "commit and push 0.4.576").
- **Next:** his check on the headset (a window's tabs reconnect as it is shown; if one still says Disconnected, copy
  the headset's diagnostics file, which now has connection lines). TestFlight 576 on his word.

## 2026-11-01 (evening): TestFlight 574, the beta by invitation, both Finder Quick Actions
- **Committed and pushed at his word** ("commit and push, then spin up a TestFlight"): e139efc0, the Duo and D94.
  **0.4.574** uploaded for iOS and visionOS, What to Test written, in Testers, submitted for Beta App Review
  (`tasks/2026-10/2026-10-31_external-testflight.md`, "Review and invite-only").
- **Invite only, at his word:** the Testers public link is off; the site and README say "a beta by invitation"
  with Request beta access (an email). Testers are invited by email, each at his word.
- **Finder Quick Actions** (`tasks/2026-11/2026-11-01_finder-quick-actions.md`): Window Here was installed but off
  on his Mac (turned on); Tab Here added as a second extension (`GlassPowerToolsQuickTab`), **0.4.575** on the Mac
  only, installed and read back, both on. The help says how to turn one on.
- **His word for the above:** "deploy and push": 4542eb77 pushed, the site deployed (he ran provision), 108 live
  files match by hash.
- **Mac 0.4.575 released at his word** ("ship 0.4.575 for the Mac"): `Tools/Release/release-mac.sh` with Xcode 27.2
  (27B52); app and disk image notarized and stapled; GitHub release v0.4.575 (Latest, tag at 4542eb77) with the dmg,
  zip and checksums, the downloads matching the build; the feed entry in `site/static/appcast.xml`. The site carries
  the feed: live once he runs provision.
- **Next:** when visionOS 569/574 pass review, update "Vision Pro to follow"; invite testers by email at his word;
  the 12 Duo App Store screenshots at his word; the Finder toolbar
  extension is still off on his Mac (his choice).

## 2026-11-01 — the site deployed, the Duo finished, databases and desktops in Workgroups
- **Site deployed at his word** ("deploy the site"; he ran the provision step): 108 live files match the build of
  `c6f9560d` by hash; the old `mac-*`, `ipad-landscape` and `iphone-terminal` pictures 404.
- **"finish the duo, then workgroups … reuse is essential. DRY, and KISS"** — built; committed in e139efc0:
  - Duo finish (`tasks/2026-10/2026-10-31_duo-deck-plan.md` step 9): Apple's resizability findings settled (the
    database's idiom checks ask `GlassWindowPresentation.canOpenWindows`; the terminal's short-window rule by size);
    All Windows over two pages opens on the page in use, with Show on the Other Page on a card
    (`GlassShowOnOtherPageButton`, shared with Active); the desktop deck's main-thread spin (a measured frame
    flipping in its 14th digit) fixed by `glassGlobalFrame`, which ignores changes under half a point (deck and
    terminal); Split View not reachable in the simulator (recorded).
  - Workgroups (D94, `tasks/2026-11/2026-11-01_workgroup-services.md`): `LayoutPreset.services`, opened through the
    one funnel `TerminalConnectFlow.openWorkgroup` with the shell's Connect via Favorites' service description; one
    already open is shown. Editor and detail sections. Favorites, Active and the library now share one rule for a
    service named by default (`GlassShellHost.namesOnlyByDefault`).
  - Tests: DuoPagesUITests 7 (two new), WorkgroupServicesUITests 1, WorkgroupServicesTests 4, the fold and naming
    unit tests; each new one seen failing with its piece broken. Help (`terminal-workgroups.md`), README, release
    notes (0.4.574).
  - 0.4.574 built for all three from settled sources (hash unchanged across the run), installed and read back on
    the Mac (no new crash reports), the iPhone and the Vision Pro. Package tests 3,300 pass; DuoDeckUITests 6 and
    DuoPagesUITests 7 pass on the Duo simulator; WorkgroupServicesUITests on the iPhone 18 Pro Max simulator.
- The orb-dock/grid embedding of a desktop in a workgroup is not built (KISS).

## 2026-10-31 — RESUME HERE: the first external TestFlight, Xcode 27.2, Show All Windows on the site
- **TestFlight (his "spin up the first actual test flight"):** 0.4.569 (569) uploaded for iPhone, iPad and Vision Pro
  with the released Xcode 27.2; What to Test on both builds; both in the external Testers group (public link, 100);
  review contact set; **both submitted for Beta App Review** (`WAITING_FOR_BETA_REVIEW`). App Privacy "Data Not
  Collected", published by him. `tasks/2026-10/2026-10-31_external-testflight.md`.
- **Xcode 27.2 (27B52) is the only Xcode:** old runtimes, simulators, device support and derived data removed; the
  screenshot scripts take the newest runtime's simulator (techContext, "Xcode 27.2 released").
- **The Mac's Show All Windows** pictured on the home and terminal pages and in the README (`site_shots.sh
  all-windows`); links, paths and log previews added to the home page, README, App Store description and What to
  Test. Committed and pushed at his word, with the site's deployment asked for in the same breath.
- **The iPhone Duo (D93, approved: "go with your recommendations"):** a deck below the fold for every tool, and two
  services side by side held like a book; plan in `tasks/2026-10/2026-10-31_duo-deck-plan.md`, nothing built.
- **The Mac's 0.4.569 release (his word, "Release 0.4.569"):** the docs audit found the site and help describing
  0.4.549–0.4.569 while the Mac download was 0.4.548. Release notes brought to 0.4.569; site, README, help, privacy
  date, App Store description and building guide corrected from an independent audit.
- **0.4.570 on all three devices (installed and read back, not committed):** Settings on Vision Pro is a sidebar list
  (the tab ornament held eight of ten pages and dropped Editor and About; `testEverySettingsPageCanBeReached`
  failed before, passes after); a terminal tab has Close Tab in its menu and a disconnected terminal Close Terminal
  in its tools menu (the owner had two disconnected tabs with no way to close them;
  `testATabClosesFromItsSidebarRow`). `testAppearanceMaterialPersistsAcrossRelaunch` skips on visionOS, which has
  had no Material picker since 2026-10-10.
- **Now (his word, "Build the duo features next"):** D93. Built 2026-10-31, uncommitted: steps 0, 1, 3–6 (the deck below
  the fold for every tool) and step 2 (two pages held like a book: any two tools side by side, one session per page,
  Connect/Show on the Other Page, desktop and editor inside their page on the Duo). Evidence and tests in the task note.
  0.4.572 built for all three from settled code (source hash unchanged across the build); installed and read back
  on the Mac (no new crash reports), the Vision Pro and the iPhone (after he unlocked it).
  Then (his "keep building", 2026-10-31 night): step 7 (Use Both Pages, Swap Pages) and, at his choice after
  DuoScreen, the desktop's own keyboard and trackpad at once below the fold; help, README, release notes (0.4.573)
  and the memory bank updated. 0.4.573 built from settled code (source hash unchanged across the build), installed
  and read back on the Mac (no new crash reports), the Vision Pro and the iPhone. Package tests 3,294 pass;
  DuoPagesUITests 5 and DuoDeckUITests 6 pass on the Duo simulator. Committed and pushed at his word (23114fd1).
- **Then (his "keep going, then commit and push when done"):** step 8. Apple's own product bezels for every device
  picture but Vision Pro's (his choices: Duo bezel; "iPhone, iPad and Mac"; he accepted Apple's Design Resources
  licence for the four bezels): the Duo composites through PhotoCraft's CLI (installed, MCP registered here), the
  iPad, iPhone and Mac pictures through `Tools/Screenshots/bezel.py`; the Mac's VM screen now a 14-inch MacBook Pro's.
  A home-page "iPhone Duo" section; `THIRD-PARTY-NOTICES.md` notes the frames are Apple's. App Store Duo screenshots
  prepared outside the repository (upload at his word). Apple's resizability check: findings in the task note.
  Pushed (`c6f9560d`). The site deployed at his word on 2026-11-01 ("deploy the site"; he ran the provision step):
  all 108 live files match the build by hash, the old `mac-*`/`ipad-landscape`/`iphone-terminal` pictures 404.
  Next: the resizability findings as their own tested pass; the system's Split View and Open on the Other Page from
  Show All Windows and a session's own menu, unchecked on the Duo (Swap Pages has `testSwapPages`, passing).

## 2026-10-28/29 — git first class (0.4.549) and the headset's stalls (0.4.550), uncommitted
- **Git, end to end, in the editor** (his "build git now, end to end, first class (doff viewer, all of it!)"): built,
  tested, installed as 0.4.549 on all three; nothing committed or pushed. `tasks/2026-10/2026-10-28_git-first-class.md`.
  Not yet seen: his look on the Mac, a server project, the iPhone and headset layouts.
- **Then on the headset (0.4.549), his "the settings menu is moving again, I can't choose Settings … about a .5
  second delay for every keypress":** the bar redraws as often as on 0.4.544, when Settings last worked (about twice a
  second), so not the 0.4.539 storm; a launch check that takes 45 ms took 13.7 s. Instruments, sysdiagnose and
  screenshots all fail over the network. Suspect: the Terminal Themes library (new in 0.4.546) listed iCloud's folder
  of 148 on the main thread, two iCloud questions a file, once per scheme read and per iCloud notice. 0.4.550 lists it
  off the main thread and in batches, and writes main-thread stalls to the diagnostics file. Next: his try, then the
  file copied off the headset. `tasks/2026-10/2026-10-29_headset-stalls.md`.
- **Mac terminal toolbar (0.4.555), his "these do the same thing, yes? And shouldn't they be the lightning bolt?!
  Move split pane into the gear menu":** the window's globe and each pane's server rack both opened Connections. Now
  one ⚡ in the window's toolbar (Connections forward, else opened, then Active); the panes' bars have none. The split
  button left the toolbar; Split Right and Split Down are in each pane's gear menu, local and SSH
  (`MacPaneSplitActions`, `MacWorkspaceCommands.swift`), worded as the Terminal menu's, with no key equivalents.
  Then his "the universal Active icon is the bolt": the terminal bar's last server-rack Connections (iPhone/iPad, drawn
  only for a terminal standing alone, which none is: workgroups pass `ownsSessionLifecycle: false` and carry the ⚡)
  is the ⚡ too. I had told him iPhone/iPad still showed the server rack; they did not.
  Built for all three; Mac and iPhone run 0.4.555 (read back, no new Mac crash report). Headset held on 0.4.554 for
  his typing test; install 0.4.555 there after the diagnostics file is pulled.
- **Then "Open folder in editor fails on mac right now" (0.4.556):** only terminal windows were open. A folder in a
  saved editor project (and every remote folder) opens through `GlassEditorRuntime.present`, a request that a
  presenter must answer; the Connections window, editor windows and the Files window carry one, terminal windows did
  not, so the editor window was made and never shown. `GlassTerminalScenes`' accessory (`windowAccessory`, was
  `filesWindowAccessory`) now goes on the Mac's terminal windows and the headset's too. His try is the check.
  **He confirmed it: "That worked."**
- **Then (0.4.557) his "wrap long lines setting doesn't seem to apply to the diff views", "no view … to show only
  changed files in the file sidebar", and a focus ring on the editor's sidebar button ("why is this outlined"):**
  - His GlassPowerTools editor window keeps Wrap Long Lines off (This Window); diffs always wrapped. `GlassEditorDiffBody`
    takes `wraps` (the window's text configuration) from Changes, History and stashes; off, each hunk's lines are one
    line apiece in a sideways scroll under its bar (`GlassEditorSidewaysScroll`; side by side as two columns). Test
    `unwrappedLinesAreGroupedUnderTheirOwnHunk`. The conflict view still always wraps.
  - Show Only Changed Files: a button beside the branch at the tree's foot (repositories only). The tree keeps changed
    files and the folders holding them, all open unless closed in that mode (read as they show); inside a folder git
    calls untracked as a whole, everything shows; the Filter field still applies; "No Changed Files" when none. The
    phone's folder screens filter the same way.
  - The ring: his Mac has keyboard navigation on (`AppleKeyboardUIMode` 2) and nothing in an editor window took focus,
    so AppKit gave it to the sidebar button. The file list now takes default focus on the Mac.
  Built for all three; `swift test --filter GlassEditorGitReadingTests` 20 of 20, and the new test bit (grouping broken:
  3 failures; file restored byte for byte). Mac and iPhone run 0.4.557 (read back, no new Mac crash report); headset
  still 0.4.554 for the typing test. None of the three seen on a screen yet: his look on the Mac is the check.
- **Then (0.4.558) his "you should! Yes!" to four more states in the tree:** (1) Show Only Changed Files draws deleted
  files and wholly deleted folders, struck through with D; a press shows Changes (phone: a deleted folder's files
  under its name); (2) a folder holding a conflict gets a red dot; (3) the tree's mark says staging: a filled badge
  when staged, plus a dot when changed again since (Changes keeps the plain letter); (4) `.gitignore`d files and
  folders dim to half, from `git status --ignored=matching` (folders once; nothing measurable on this repo; Git 2.16
  now the stated minimum). Renamed and copied files say where from. The untracked-whole-folder special case was
  wrong (status uses `--untracked-files=all`) and is gone. 64 git tests pass; the two new ones bit (8 failures when
  broken, files restored byte for byte).
  Built for all three; Mac and iPhone run 0.4.558 (read back, no new Mac crash report). Headset still 0.4.554 for
  the typing test (0.4.558 ready for it). Not yet seen on a screen: his look is the check.
- **Then the ring again (0.4.559, Mac only), on the overview's first Recently Edited button:** how it got focus is not
  known (the app's focus was in a terminal by the time it was asked). The file list now takes focus again whenever no
  file is open (`onChange` of `selectedDocument == nil`), as well as when the window opens. If the sidebar is hidden
  the overview's buttons are all there is to hold it. Mac runs 0.4.559; iPhone 0.4.558; headset 0.4.554. If he sees
  it again, ask what he did just before.
- **Then (0.4.560) his "Let's give the editor a proper preview in expose mode":** an editor window's card is the file in
  front as the window draws it (gutter, canvas, scroll position): `GlassEditorModel.previewImage` gives the last picture
  and draws the next just after (the terminal's pattern after the headset's AttributeGraph aborts); each engine sets
  `previewDrawer` (AppKit `displayIgnoringOpacity`, UIKit `drawHierarchy`). No file open: symbol and name as before.
  The Mac overview's window tiles now re-read pictures each second in a task (desktops move live). The orb dock and
  switcher read the same picture, so editor orbs show text on the headset. Test "the preview is drawn after it is
  asked for…" bit (no ink when the draw was removed); AppKit backend 32/32. Mac and iPhone run 0.4.560.
- **His question, "I wonder if the grid and carousel modes are as useful … given that expose mode is so good?":** my
  recommendation, awaiting his word: drop the Mac's Terminal Overview (toolbar button, ⌥⌘G grid, ⌥⇧⌘G carousel —
  Show All Windows is a superset and drags tabs between windows); drop the headset's carousel; keep the headset's grid
  until the sidebar or All Windows can reorder tabs by dragging (the grid's cards are the only drag-to-reorder there).
- **Then (0.4.561) his "stretch wide to fill the card, and show the sidebar too if open!"** (his screenshot showed the
  0.4.560 picture working; the one before was taken before it drew): the card is the whole editor window — its frame
  view on the Mac (the content view alone left a blank band under the toolbar; probe pictures in
  `<work>/probe-560`), `drawHierarchy` of the window on iPad and iPhone — filling the card from the top
  (`GlassEditorWindowPicture.swift`, `GlassEditorPictureWindowReader`). The headset keeps the file's own picture: its
  window shrinks into an orb, so a window picture would be the orb. Desktops still fit whole. Test
  `theWholeWindowIsDrawnJustAfterItIsAsked` bit. He asked what Terminal Overview is: the 2×2 toolbar button (grid or
  carousel of one window's tabs); the cut is still his to approve.
  Built for all three; Mac and iPhone run 0.4.561 (read back, no new Mac crash report); headset 0.4.554.
- **Then his side-by-side (0.4.562, Mac only): the card's file list was empty.** macOS 26 holds a sidebar inside an
  `NSGlassEffectView`; `cacheDisplay` of the window, of the glass's content view, and `CALayer.render` all leave its
  rows out (probes in `<work>/probe-560`), while the `NSTableView` drawn by itself draws them. The
  picture is the window, then every list inside glass drawn in at its visible rect. Test
  `theSidebarsRowsAreInThePicture` (checks alpha: glass is not drawn, so empty is clear) bit when the lists were left out.
  Mac runs 0.4.562 (read back, no new crash report); iPhone 0.4.561; headset 0.4.554.
- **Then "The search bar is bright, but the preview works now!" (0.4.563, Mac only):** the sidebar's Filter field
  draws its glass as solid white in a bitmap (measured: opaque white, alone or in the window). The picture clears its
  place, paints a faint capsule (white 10% on dark, black 6% on light) and draws the field's magnifier and placeholder,
  which draw themselves. Test `theFilterFieldIsNotASolidWhiteBar` bit; checked by eye over dark grey.
  Mac runs 0.4.563 (read back, no new crash report); iPhone 0.4.561; headset 0.4.554.
- **Then (0.4.564) his "Let's improve the data detectors" — a `.log` "Should tail the output", which other dev
  extensions aren't handled, ".ts too?", "Open in Preview" for what Preview opens, and the focus ring on the
  preview popover's folder button:**
  - `TerminalLogFile` (GlassTerminalEmulator): log, out, err, stdout, stderr, output, trace, and rotated `x.log.1` /
    `x.log.2026-10-29`. A log's link menu leads with Watch Log File; its hover preview shows its last 64 KB, held at
    the bottom and re-read each second (`GlassEditorLogTail`, via `GlassTerminalRuntime.namesLog` → the editor's
    `GlassEditorQuickPreview(tails:)`); from a server only its last 256 KB is fetched, whatever its size; the popover
    bar has Watch Log File for a log (Mac and headset).
  - Open in Preview (Mac): menu and popover, when Launch Services says Preview opens the extension (`MacPreviewApp`);
    a host's file is copied to the caches first and kept.
  - The popover's bar buttons are `.focusable(false)` on the Mac: any key closes the popover, so they could never be
    reached by keyboard, and the first took focus with keyboard navigation on.
  - His `.log` hovers: path resolved; the app's log showed popovers opening, so it showed the file from its top.
  - `.ts` was already detected and previewed (JavaScript grammar; bytes beat the MPEG-TS type).
  - Tests: link menu order, Open in Preview, log names, the log's end; each bit when broken.
  - Built for all three; Mac and iPhone run 0.4.564 (read back, no new Mac crash report); headset 0.4.554.
  - Offered, not done: map `.env/.envrc`→bash, `.ini/.cfg/.conf`→TOML, `.jsonl`→JSON, C++/Obj-C→C, Dockerfile/
    Makefile→bash on existing grammars; real grammars (CSS/SCSS, Ruby, Java/Kotlin, TypeScript, diff) as a larger job.
- **Then "a . or a ; seem to prevent display" (0.4.565):** probed SwiftTerm's implicit links: a path's trailing `.`
  `;` `?` `!` came with it (`mac-check.log.`, `run.sh;`, `app.ts:12:3.`), so no file had that name. Quotes, brackets
  and commas were already left out. `TerminalLinkTarget.withoutClosingPunctuation` strips `.,;:!?` from a path's end
  (keeping a folder's own `.` and `..`) before its line and column go. Test bit. SwiftTerm's hover underline still
  covers the punctuation (its own drawing).
  Built for all three; Mac, iPhone and headset run 0.4.565 (read back; the headset at his "vision pro is up").
- **His "Any reason we don't ship this now?" (2026-10-29 afternoon):** every package suite run (19 targets): all pass
  after one expectation updated to the log-first menu (`MacTerminalContextMenuTests`; GlassTerminalTests 1062 pass);
  GlassEditorUIKitTests have no macOS cases. tmux changed during the run: seven `glass-N` sessions made at 14:27 by
  SSH logins (the headset reattaching), not by tests, which use their own sockets. Two private test fixtures made
  neutral (a machine's name and a path of his replaced with made-up ones); the picture tests' windows
  moved off screen. Not done, awaiting his "ship it": release notes for 0.4.550–0.4.565, commit, dry run, notarize,
  push, GitHub release, site. Headset/TestFlight held: the stall is open and the Diagnostics switches are in Settings.
- **Then "it still happens. Every letter affects the screen" (headset 0.4.565; 0.4.566 for it):** the diagnostics file
  (`<work>/headset-diag/screen-sharing-1431.log`) gave the reason: every key a whole repaint, "every
  line", ~one per key (e.g. keys 26 → 130 whole repaints in 5 s). Cause, read in SwiftTerm 1.20: `endSynchronizedOutput`
  calls `refresh(startRow: 0, endRow: rows - 1)`, and Claude Code wraps each frame (each typed letter's) in a
  synchronized update (DEC 2026); SwiftTerm keeps only a start/end range, so the true rows are lost. Fix in our view:
  `TerminalRowFingerprints` + `TerminalRowFingerprint` (each cell's character, width, attribute, payload) — of the rows
  named, only those whose fingerprint changed are repainted; none changed, none repainted ("skipped (unchanged)" in the
  counts). Whole as before: no rows named, a selection change (flag), scrolled back, `updateFullScreen` (end = rows: a
  theme), a new width or cell height. Test reproduces it in SwiftTerm (a 2026 frame adding one letter: rows 0–7
  named, row 2 changed); the band and fingerprint tests bit. Upstream: SwiftTerm should keep the batch's own range
  at the end of a synchronized update — a PR to offer, at his word.
  He still sees a painting flicker on the headset; two A/B tries asked of him (Scale Text off; Glass 0), unanswered.
- **Then the "Not in a window" sessions and workgroups across machines (D91, 0.4.567), his "end the six empty
  sessions, Build 1 to 6 and check the rest of the app for others":** the six ended (all idle zsh in `~`). A Mac
  terminal now records its Mac; every other device (another Mac too) opens it there on its own session; one set of
  tmux names per machine; renames followed; a relaunch off the Mac never makes a session. Tests bit; full suites run.
  `tasks/2026-10/2026-10-30_workgroup-machines.md`. An agent is sweeping the rest of the app for single-Mac
  assumptions (read-only); its findings go to him, nothing built from them yet. Next: install 0.4.567, his try on the
  headset (open a Mac workgroup: it should join the Mac's sessions, no sheet).
  0.4.567 is on all three (the Mac at his word); the Mac recorded itself on its four open workgroups at once.
- **Then "fix the SSH key one first" (0.4.568):** a key change wrote the device's whole key list to the Keychain
  and deleted every record not in it — and the list is read once per launch, so a key imported on another device
  since lost its record. Now each change writes and deletes only its own records. Same task note. The sweep's other
  findings (local-folder projects with no machine, SQLite paths, loopback addresses, …) wait for his choice.
  0.4.568 (with a test-isolation fix to the library's remote-change listener) is on all three, read back; no new
  crash reports. Committed at his word (`0440f3f0`), not pushed.
- **Then the site's pictures (his "go ahead with all three": the dock, the new editor, databases):** Vision Pro
  pictures of Git in the editor and of the orb dock made from new demo surfaces and placed on the home and editor
  pages (not deployed, not committed). Then, Parallels quit at his word, the Mac pictures: Git in the editor and SQL
  from a terminal (dark and light), on the editor and databases pages. Parallels was not the cause: the main
  screenshot VM no longer boots (a copy of the clean one does, at once), so the shots came from
  `glasspowertools-mac26-run`. Not deployed, not committed. `tasks/2026-10/2026-10-30_site-pictures-git-dock.md`.
- **Then whole screens on Apple's wallpaper (his "yes to all three", and "I'd love it if we could shoot all of these
  with the default Apple background visible"):** the main VM recreated from clean (boots). Every main Mac picture
  retaken as the whole 1504 × 940 screen: macOS 27's default wallpaper, the menu bar, 9:41. The demo library is
  lived-in (nine machines, four collections, a month of use), and no window has an empty column (terminal sidebar
  closed, the editor's `Sources` open). The iPad library is landscape (`ipad-landscape.webp`, through a UI test
  that turns the simulator). Pages and CSS updated; `build_site.py` passes; previewed dark and light. Open: his word
  on the pictures, then commit and deploy (his yes was "when you're happy with the pictures"); his choice on the
  library's "Not synced on this build" footer and on the terminal looks' gallery (still cut-out windows).
  `--demo-close-connections` left no window at all on the Mac (not understood; the Mac shots minimise Connections).
- **Then his five asks (same afternoon):** the iCloud footer says what to do (**Sign in to iCloud to sync**, grey;
  red only for a failure; **On this device only** for a build without iCloud), with tests seen to bite; looks kept,
  Blueprint added to the terminal page; Focus Mode pictures in his Loft (its digital clock above the window, his ask)
  and Ridge Studio, through a new DEBUG `--demo-nudge`; and a docs pass from an audit: the help (terminal pages, orb
  dock, workgroups across machines, Git marks, log following, pasting pictures, living rooms and how to make a room,
  the new sync words), the site pages, README, PRIVACY and SECURITY (the Mac's git reaching remotes). Shell tests 373
  pass. Not committed, not deployed: his word on the pictures and the text.
- **Then the room format (2026-10-31):** explored how someone using Apple's tools would build a Focus Mode room
  (Reality Composer Pro 3, `realitytool`, Apple's samples, a compiled test room); written up as his doc, approved as a
  direction ("go ahead"), recorded as D92 with the plan in `tasks/2026-10/2026-10-31_room-format.md`. The help's
  "Make a room of your own" is held until version 1 ("hold the how-to"); the help says what a room does. Then
  "commit the rest": all of the 10-30/31 work committed (not pushed, not deployed). **Next:** D92's step 1 (play
  Apple's components) when he says; his open choices: Reality Composer Pro 3 here, the plugin's licence, a Feedback
  report.
- **Then (2026-10-31, after pushing `2fcad522`):** the site's dock picture retaken as he uses it ("the terminal above
  with tabs open and the full dock below"; DEBUG `--demo-dock-below`, a tabbed demo terminal whose first tab draws
  btop); the site rebuilt and staged on the server, **his provision command still to run**. Then the diagnostics
  hidden until shown (hold the version in Settings ▸ About; a Debugging section in a terminal window's settings):
  **0.4.569** built and installed on the Mac, headset and iPhone, each read back 0.4.569; no new Mac crash reports.
  Not committed: the dock picture and 0.4.569's changes, awaiting his word.

## 2026-10-27 — the orb dock's ninth to thirteenth rounds, the terminal redraw storm, and living rooms committed and pushed (0.4.535–0.4.541)
- **Pushed 2026-10-27 at his word ("push it"):** eight commits, `dcad5dcb`…`61a3bd0f` (0.4.495–0.4.541), each scanned for
  private names and addresses first. Then, at his word, the tests' private-range example addresses (`10.x`) became
  documentation-range ones (`198.51.100.x`, which no test there used), except where a test needs an address on the
  local network (the Local Network checks: `10.0.0.20`, `10.20.30.40`, beside `172.16.x` and `192.168.x`); and this
  block's "not pushed" was put right.
- **Committed 2026-10-27 at his word ("Commit this and update the memory bank"):** the dock's ninth round
  (0.4.535: orbs that wrap, names that turn, a scroll that always scrolls, Connections larger with a hold menu, windows
  beside a tall dock, docked pictures across a relaunch, Auto-focus on Activity on by default) and tenth (0.4.536: the
  crash on a vertical resize, the snap to whole rows, the hold menu that never opened, the tall dock's side from Focus
  Mode's head or a setting). Mac, iPhone and headset run 0.4.537, each read back.
- **Then "just crashed on the headset" (0.4.536), built as 0.4.537, committed at his word:** every app crash on the headset
  since 0.4.508 (seven) is one: a terminal's picture drawn inside a SwiftUI body (All Windows' cards, a window's orb,
  the dock) laid its window out inside SwiftUI's update. `SwiftTermHostModel.previewImage` now gives the last picture
  and draws the next just after. Not reproducible in the simulator; the headset is the check. Eleventh round in the
  task note.
- **Then "end arrows" and a docked window hidden by the snap, built as 0.4.538:** arrows at the dock's
  ends where there is more (a pinch scrolls a row); an orb docked below the rows shown grows the dock to its row (up to
  three) or is scrolled to. Twelfth round in the task note.
- **Then two more, built as 0.4.539:** a name opening left across a docked orb's ring no longer runs
  under the dots it crosses (they clear while it is open; thirteenth round in the orb-dock note); and "the hyper
  refresh is back and the gear no longer works": a terminal window was drawn again whenever a different terminal in it
  printed (the bar about 40 times a second on his headset), now watched apart from the window's body, with the front
  terminal keeping its place while it prints (`2026-10-25_terminal-tools-menu-busy.md`, 2026-10-27). Likely the same
  storm as the CPU-use report below (Core Animation's commits on the main thread); not checked against it.
- **And a diagram's mark, after 0.4.539 (not on devices yet):** the UI suite around the redraw fix found
  `testADiagramHasAMarkThatShowsIt` failing with and without it: a diagram printed before its window opened was never
  looked for. `SwiftTermHostModel.flushPending` looks once queued output lands; the test passes.
- **0.4.538, 0.4.539 and the diagram fix committed 2026-10-27 at his word ("commit this and update the memory bank").**
- **Then living rooms (D89), 0.4.540, committed at his word:** the GlassSpaceMaker session's handoff built
  (a room's motion, a clock on the headset's time, sound from `<Room>.sounds/`, Room Sound); the fixed loft put in
  his iCloud Environments; on the headset: "holy shit it works~!!!". Mac, iPhone and headset run 0.4.540, each read
  back. `tasks/2026-10/2026-10-27_living-rooms-handoff.md`.
- **Rain Garden (2026-10-28, the GlassSpaceMaker session):** a second room, `RainGarden.usdz` + `RainGarden.sounds/` + `RainGarden.events/`, in iCloud Environments beside the loft; rain, drips and ripples are blend-shape animations, the first thing to confirm on the headset. Section at the end of `tasks/2026-10/2026-10-27_living-rooms-handoff.md`.
- **The gear confirmed fixed on the headset** (the owner, after 0.4.540–0.4.541: "the gear menu was indeed fixed as of
  the last build"): the redraw storm fix of 0.4.539 holds.
- **Then (2026-10-28), committed and pushed at his word ("commit and push, then build the nudge pad"):** Focus Mode lands only on the floor (0.4.543; `2026-10-26_focus-environments.md`,
  "Floor only"); push, pull and fetch in the editor (0.4.544; `2026-10-23_editor-git.md`, the last section). **Next, his
  choice:** a nudge pad and slide by hand for fine positioning in Focus Mode (same environments note). Open: his "the
  vision pro didn't connect when the app restarted" after 0.4.543's install; the headset's log shows ten terminals
  coming back at 06:25 and 06:30 UTC and nothing about connecting; he moved on ("GREAT!") before saying what didn't.
- **Parked (2026-10-28): the family's icons in one style** — mockups only, nothing changed in any project
  (`tasks/2026-10/2026-10-28_icon-suite-exploration.md`). Resume with his choice of direction.
- **Then (2026-10-28) the Mac's third release, 0.4.548** (his "build and deploy the Mac version"; 0.4.547 built,
  committed and pushed, then withdrawn unpublished for the Files window's empty-folder gap, his "option 2"):
  `tasks/2026-10/2026-10-28_release-0.4.548.md`. **Released** (0dd4983d): GitHub v0.4.548 (Latest, downloads match
  their checksums) and the site live (94 files match; the feed offers 548). TestFlight's external testing is drafted
  and waits on his details and word.
- **Then (2026-10-28) Terminal color schemes, 0.4.546 (Mac read back; headset and iPhone installing as they wake), not committed (D90):**
  a user's 148 Terminal profiles "first class": iCloud Drive ▸ Terminal Themes, Choose Theme (Settings ▸ Terminal ▸
  Theme ▸ Choose…), This Window, Open With. `tasks/2026-10/2026-10-28_terminal-schemes.md`. His "highlight/text
  customization": the theme always had them (Themes editor); schemes bring theirs, and Copy to Your Themes makes one
  editable. Not drawn: a bold colour (SwiftTerm has none). Storage and the honoured background are D90's choices,
  awaiting his word.
- **Then (2026-10-28) Fine Position, 0.4.545 on all three devices (read back), not committed:** the nudge pad from
  the moon's hold menu, and two defects found on the way: 0.4.543's floor-only refused every floor in the loft and
  Rain Garden (it measured from their skies' bottoms, kilometres down), and a room's raised floor was undone by any
  start. `2026-10-26_focus-environments.md`, "Fine Position". Next: his word on the headset; slide by hand.
- **Then (2026-10-28) a menu in the empty space of a Vision Pro terminal sidebar, 0.4.542 on all three devices (read back), committed and pushed (64d9045d):** held, what
  the bar's + offers (`tasks/2026-10/2026-10-28_vision-sidebar-empty-menu.md`). On the way: the runner's holds at a
  point of an ornament miss; tests hold elements.
- **Then phase 3 ("go ahead with phase 3"), 0.4.541 on all three devices (read back), committed at his word:** a digital clock and date panel at a `clock_digital`
  Xform, and events from `<Room>.events/events.json` shown now and then at `event_<name>` anchors (the contract is in
  the handoff note's "Phase 3, as built"). Seen in the simulator's test room; the loft has neither yet, the asset
  side's to add.
- **Next, his to try on the headset:** the gear with several agents at work; a docked orb's names at the dock's
  right edge; hold Connections (the menu); resize the dock tall and wide several times (the
  crash; no automated test reaches it); let go of a resize (the snap; whether visionOS reports the hand on the corner,
  `isInteractivelyResizing`, is unmeasured on the device); Windows From a Tall Dock; carry an orb; docked pictures
  after a relaunch.
- **Open:** a CPU-use report on 0.4.534 from the headset (60% over 150 s, Core Animation's commit on the main thread),
  not looked into (two more since, on 0.4.536 and 0.4.538, before the redraw fix); the tools menu, fixed in 0.4.539. Task note `tasks/2026-10/2026-10-25_orb-dock.md`.

## 2026-10-26: Focus Mode environments (D89), the tools menu on the headset (solved 2026-10-27, 0.4.539)
- **Windows come back as they were left, and the dock's shape and look (his asks while testing 0.4.533), 0.4.534:**
  a terminal window in the dock, standing as its orb, or open; Connections back in the dock unless it is showing a
  question; the dock resizable (taller than wide, a column; size kept) with its own Opacity and Glass starting with
  Appearance (his choices). Simulator: 11 orb and relaunch UI tests pass, each new one seen failing with its change
  out. The headset is his: a relaunch with docked windows, a corner drag, the Dock sliders. The dock now paints
  Appearance's glass and Opacity by default (0% of both makes it clear). `tasks/2026-10/2026-10-25_orb-dock.md`,
  seventh and eighth rounds.
- **Focus Mode environments on Vision Pro (D89), built:** a library of environments — Dimmed Room (default, as
  before), Night Sky, Dusk, Grid and Studio drawn in code, and his own 3D rooms and 360° photos in iCloud Drive ▸ Glass
  Power Tools ▸ Environments (Settings ▸ Terminal ▸ Focus Mode; This Window; the moon's pinch-and-hold menu). Vision Pro
  only (his word); a Mac manages the folder in Finder. Unit and UI tests pass; seen in the simulator; the headset and
  iCloud not yet. Proposed to him, not built: live data in environments; Sketchfab (now KitBash's) or another
  catalogue. `tasks/2026-10/2026-10-26_focus-environments.md`.
- **Open Immersed** (his ask, 2026-10-26 afternoon): a toggle in Settings ▸ Terminal ▸ Focus Mode, off by default; on,
  Focus Mode opens fully immersed and the Crown still dials it back. Built, tested (unit, UI, simulator captures; each
  seen failing with its break), 0.4.531.
- **Try Out, fits, and Mirador's teleport inside** (his "Yes, build all three", 2026-10-26): built and tested in the
  simulator (unit, UI, captures; breaks caught); the headset not yet. Task note has the details and what isn't seen.
- **Living rooms (2026-10-27), built at his "get're done" as 0.4.540 (on all three devices, read back), seen working on
  his headset ("holy shit it works~!!!"), committed at his word:** a room's own motion plays, a `clock`
  keeps the headset's time, a `<Room>.sounds/` folder plays, Room Sound in Settings (D89). Seen in the simulator on
  `AnimTest.usdz` and the loft. The loft's clock hands first sat between its dial and the wall; the asset session moved
  them in front (21:34), and that loft, with its sounds, is in his iCloud Environments.
  `tasks/2026-10/2026-10-27_living-rooms-handoff.md`, "Built".
- **Orb dock, sixth round (0.4.532):** his "We lost hover/view focus on the terminal/service icons … only show a stub":
  the fifth round's name layer reverted; the dot opens itself again, as in 0.4.527; overlaps ordered by depth.
  `tasks/2026-10/2026-10-25_orb-dock.md`. The headset is his to confirm.
- **Tools menu on Vision Pro: still fails on the headset in 0.4.527** ("I still can't select an item"). 0.4.528 writes
  the menu's openings and choices, the bar's redraws and the terminal's keyboard focus into the diagnostics file; next
  is one try from him, with the time, then the file copied off the headset. `tasks/2026-10/2026-10-25_terminal-tools-menu-busy.md`.
- **Orb dock (D88, fifth round):** open names are a layer in front of every dot and orb, so the next orb's dot no longer
  covers them; circles at rest; his order by hold and carry. `tasks/2026-10/2026-10-25_orb-dock.md`.
- **Diagram mark on Vision Pro** fixed: it was missing from accessibility (glass instead of a material behind it).
- **A pasted picture** goes to the host (0.4.526; he pastes his captures that way).
- **Committed 2026-10-26 at his word ("Commit now, update all of the memory bank files"): 0.4.523–0.4.534**, the
  orb dock's eight rounds, Focus Mode environments, the paste and tools-menu work and the test fixes. Not pushed;
  pushing needs his word. Never `git checkout` a file here: restore from saved copies (one line of
  `MacLocalTerminalPaneView.swift` was lost that way on 2026-10-26 and put back).
- **His asks with the commit, built as 0.4.535 (2026-10-26/27), committed 2026-10-27:** orbs that wrap to the dock's shape;
  names opening left near its right edge; a quick pinch-drag always scrolls (the hold that carries is UIKit's on the
  dock's window); Connections a third larger, set apart, with a hold menu (favorites, recents, Dock Settings); windows
  from a tall dock beside it, away from where the head turned; docked pictures kept across a relaunch (his "window
  previews didn't load in the dock on open"); Auto-focus on Activity on by default (his "enable focus on motion by
  default"). `tasks/2026-10/2026-10-25_orb-dock.md`, ninth round.
- **His report on 0.4.535 (2026-10-27), built as 0.4.536, committed 2026-10-27:** no menu on a held Connections (real: a
  `.contextMenu` on that button never opens; now a menu whose pinch is its primary action; the runner *can* hold, and
  the 10-26 note blaming it was wrong); "snaps to the shape of the visible icons" (he chose the nearest whole rows:
  `GlassOrbFlow.snapped`, once visionOS says the hand let go); a crash on the first vertical resize (ARKit asserts when
  a stopped provider is run again; `GlassHeadTracker` now makes a new one each run, and the dock runs none — the
  headset's report confirms it: ARKit's exception in `ARKitSession.run` from the dock's tall task). Head direction
  is ARKit's only in a Full Space, so a tall dock's side is Focus Mode's head when it runs, else Settings ▸ Appearance
  ▸ Orbs ▸ Windows From a Tall Dock (his choice). Tenth round in the task note.

## 2026-10-25 — the orb dock (D88)
Building D88 (`tasks/2026-10/2026-10-25_orb-dock.md`): Vision Pro orbs gathered in a dock, Settings ▸ Appearance ▸
Orbs. Terminal windows dock as their own orbs; databases, desktops and library editors as one orb per machine; an
editor opened from a terminal on that terminal's ring; the machine's services, Editor included, on the ring; the
water drop going in. Simulator: 5 of 5 orb tests and 5 service tests pass; shell and editor packages pass. His first look
(0.4.523) revised it (D88): only open services, machine orbs, half the spacing, colours; window names and Move
Tab To's docked windows added. 0.4.524 on the Mac (running, no crash report), iPhone and Vision Pro. Not committed. Also uncommitted: two audit test fixes (the
delete test's re-read behind the Duo's keyboard; `typeKey` for visionOS), found after the 03a86e9c commit; the
Duo rerun passed 9 of 11 before them, the iPhone 11 of 11.

## 2026-10-21 — RESUME HERE

Committed at his word: through 0.4.505 on 2026-10-21 (`dcad5dcb`), and everything after it, through the
test audit, with 0.4.522 on 2026-10-25. Not pushed. The "not committed" notes below predate those commits.
- **App Store Connect and TestFlight** (his "pull france for now and get these builds into testflight"):
  - `ITSAppUsesNonExemptEncryption = NO` is in `App/Info.plist` and `Platforms/macOS/Info.plist`: standard algorithms
    need only the French declaration, and only for sale in France (`Documentation/AppStore/README.md`).
  - Builds 491, 493 and 494 were answered through the API.
  - An internal TestFlight group, "Internal", gets every build, and he is invited.
  - Availability has never been set, so France is not on. When it is set, leave France off (no ANSSI declaration
    yet) and China mainland too (it needs an ICP number).
  - The app's icon in App Store Connect is blank, though both builds carry it. No build is attached to either 1.0
    version, and there is Apple's Icon Composer overview bug. Attaching a build is offered, not done.
- **More looks, Vision Pro Keys, the Duo half open** (`2026-10-21_looks-duo-keys.md`):
  - **Looks:** Coding Agent (the agent's mark and AutoPaper's smoke in its colour), Aurora, Starfield, Blueprint.
  - **Vision Pro:** a Keys menu in the terminal's bar. visionOS shows apps no keyboard accessory.
  - **Duo laptop pose:** the terminal above the fold, its bar in the strip below.
  - **Duo book pose:** controls off the fold.
  - Verified on the Duo and visionOS simulators and in the VM. Four new pictures; help, README and release notes
    updated.
  - Built as 0.4.495 for the devices. Installed and read back on the iPhone and the Mac (the Mac at 13:18, on
    the second try: the first quit request went unanswered). The Vision Pro was locked, so its version is
    unread. No new crash reports. Not committed.
- **0.4.496 (not committed):**
  - **iPhone crash fixed** (his report: "iPhone instacrashes when trying to launch a terminal from Active"). Three
    identical reports on 0.4.495: SIGSEGV on the main thread's stack guard, in `TerminalWindowView.terminalSurface`,
    deep in Swift's type decoder. The Duo layout's modifiers deepened one view type that also nested the canvas; the
    phone's smaller main-thread stack overflowed building it, under the deeper stack of opening from Active. Fixed by
    erasing types (`AnyView`): the iPhone layout is `phoneFoldLayout`, and the canvas and both bars are erased in it.
    Simulators never showed it. Installed on the iPhone (reads 0.4.496); his retry is the proof, still pending.
  - **A Workgroup's look:** the Workgroup editor has Look and Text (`TerminalLooksSettingsView`, with a `subject`).
    Made by hand over another, the look shown is the one saved. Test `editorSavesTheChosenLook` (seen failing with the
    rule broken). Help (`terminal-workgroups.md`, `terminal-looks.md`) and release notes updated.
  - **0.4.497 (iPhone only):** his "the folder icon in the tools on iphone in terminal [has no] label ... the whole
    gear is missing". The iPhone/iPad Tools menu draws the bar's items as rows; the folder, Connections and New
    Tab rows were bare symbols, and Settings was the last row of Session inside Tools. Now each says its name
    (`toolLabel`), Settings is its own row with the gear, and Session has `ellipsis.circle` there (bars on Mac and
    Vision Pro unchanged). `GlassTerminalToolsIPhoneUITests` (iOS 27.2 simulator): failed before, passes;
    pictures in the working-files folder: tools-iphone-1021. Installed on the iPhone (reads 0.4.497). No iPhone crash
    reports since 13:31.
  - **0.4.498:** his "Active works, yes! Open Folder in Editor doesn't though." On iPhone the terminal takes the
    library's place (`GlassTerminalBootstrap`'s router), and the editor's bootstrap, nested inside it, went too:
    the request was made and nothing showed it. `mainContent` now has the editor's bootstrap outermost (the editor
    needs nothing of the others); its back button says where it returns (`present(_:returningTo:)`, "Terminal"
    from a terminal). `testOpenFolderInEditorShowsTheEditor` failed with the old nesting ("the editor never
    appeared") and passes. On the iPhone (0.4.498); Mac and Vision Pro 0.4.498 building.
  - **0.4.499:** (1) a picture's Blur (his "It doesn't blur so much as well... i dunno"): 30 × Blur points smeared
    the picture by a tenth (seen on the iPhone 27.2 simulator over a test pattern, the working-files folder: blur-1021);
    now `TerminalBackdropView.pictureBlurRadius` = 30 × Blur³. Test `pictureBlurRamp` failed with the old line.
    (2) His "a right click ... in the empty space in the left sidebar ... a 'new terminal' option that mimics the
    top toolbar": the Mac sidebar's empty-space menu (the list's context menu with no selection) shows the +
    menu's items (`newTabMenuItems`, shared). Not driven on the Mac (no mouse automation there); his right-click is
    the check. iPad's sidebar is the system's TabView sidebar: no empty-space menu was added there.
  - **Vision Pro sidebar (in progress, 2026-10-21):** his "Go ahead, sidebar from two terminals ... instead of a
    generic terminal icon, we replace it with the running agent and color it ... then pulse it". HIG read on
    Apple's pages (DevTools): tab bars are for an app's sections; sidebars for collections; visionOS windows
    widen for a sidebar; a drag carrying a user activity opens a window in empty space. Apple's split view was
    tried first and dropped: visionOS draws glass behind every column, so even a one-terminal window was
    frosted at Blur 0 (simulator captures, the working-files folder: vision-sidebar-1021). A hand-made frosted column
    came next (0.4.500), until his "don't we use Apple's chrome in the database manager and in the Editor?": since
    W33 those use `GlassSpatialSplitView`. Now (0.4.501) `VisionTerminalSidebarLayout` is `GlassSpatialSplitView` +
    `glassSpatialColumn(workgroup.name)` + `glassSpatialList`, the sidebar on the window's glass (clear at Glass 0,
    as the database is), and `glassAdditiveSidebar` (new, GlassShell, `GlassWindowSizer`) widens/narrows the window
    by 360 pt as the second terminal comes/goes. Rows
    `VisionTerminalSidebarRow` (name, where it is, `TerminalTabMark`), pinch-and-hold = `tabActions`, drag =
    `TerminalTabDrag` (Transferable + NSUserActivity `com.glasspowertools.terminal-tab`, claimed by the
    terminal window group; `VisionTerminalDropWindow` moves the terminal in). The title drag uses it too.
    `TerminalTabMark` (agent mark in its colour, pulsing) also replaces the Mac sidebar's shimmer. To check on
    the headset: pinch-and-hold vs drag, tear-off into space, the window widening, Scale Text's held shape.
  - **Mermaid in terminals (his "an inline diagram icon would be amazing. let's"):** `TerminalDiagramFinder`
    (GlassTerminalEmulator, pure; 7 tests, two seen failing with rules broken) finds diagrams in the screen's rows
    (`SwiftTermBufferText.screenRows`, wrapped rows joined), kept in `SwiftTermHostModel.diagrams` (its own
    @Observable, so only the marks redraw), refreshed as output settles, on scroll and on resize.
    `TerminalDiagramMarks` overlays a mark after each diagram's first line (SSH panes and Mac local panes); it
    opens `GlassTerminalRuntime.diagramView` = `GlassEditorDiagramView` (the Markdown preview's page and bundled
    Mermaid, fitted to the view) in a popover (an iPhone sheet with Done). Demo surface `terminal-diagram`.
    UI tests on iPhone and the headset simulator. The text is never changed. Not seen on the Mac yet.
  - **Join Wrapped Lines and whitespace (his "it's like we need to process the white space too, right?"):** his pasted
    diagram had two statements on one line because the joiner read "same indent as the line above" as a
    continuation, and the widest statement looked as if it reached the margin. `TerminalWrappedPaste` now never
    joins a Mermaid diagram's lines (`TerminalDiagramFinder`) and treats a no-bullet line deeper than its
    paragraph's text as code. 3 new tests (17 in the suite), each seen failing with its rule off. 0.4.503.
  - **Headset bar, orb and sidebar look (0.4.505):** his "the sidebar isn't right ... Why can't we use apple's real
    sidebar", then his choices ("Ours, in its own glass"; Font Size and AI Assistant into Tools). Done:
    `GlassSpatialSplitView(sidebarHasGlass:)` draws the sidebar as its own rounded glass panel, inset 8 pt, corners
    concentric with the window's (visionOS draws glass in an `UnevenRoundedRectangle` as a square, measured);
    a Sidebar toggle first in the bar (`visionTerminalSidebar`, additive: the window narrows/widens); a pinch on
    Terminal View shrinks to the orb (held: Tabs/Grid/Carousel/Orb); the orb's ring dots 48 pt with
    `TerminalSessionMark` (agent, colour, pulse) via `GlassSessionOrbTab.icon`; Font Size and AI Assistant in Tools
    on visionOS. 12 headset UI tests pass (new: toggle, pinch → orb, Font Size in Tools). Captures in
    the working-files folder: vision-sidebar-1021 (panel-*). Bar: 9 controls now.
  - **Show All Windows by hand on Vision Pro (his "go! build both with the switch"):** research first (Apple's HIG
    on Apple's pages: two-handed pinch together/apart is the standard Zoom gesture; custom gestures supplement, never
    replace; "ARKit data is available only when your app presents a Full Space and other apps are hidden"; sci-fi:
    Shedroff & Noessel's seven recurring gestures, g-speak). Built (`GlassAllWindowsAround.swift`, GlassShell):
    `GlassPinchSteps` (in/deeper/out, once per gesture; 5 tests, seen failing); `glassShowAllWindowsPinch()` on
    terminal and desktop windows (in opens the window or the arc per Settings ▸ Appearance ▸ Show All Windows ▸
    Pinch In Opens; deeper goes around); the All Windows window's Around You button and pinch; the arc
    (`GlassAllWindowsAroundView`, a mixed `ImmersiveSpace` "all-windows-around", RealityView attachments on a
    head anchor, a group per machine, the room dimmed) with In a Window / Done and pinch out; Focus Mode's space
    steps aside and returns (`glassImmersiveSpacePresence`). XCUITest has no pinch on visionOS and can't tap
    buttons in an immersive attachment: the way back is tested through `--demo-all-windows-around-back`. The
    two-handed pinch itself is unproven until the headset. Captures: working-files folder, around-1021.
  - **"The host library could not be read … hosts.json … permission" on the headset (0.4.507):** the library is
    complete-protected; a re-read while the headset was off (locked) was refused, and `load()` took that for a
    missing App Group and moved the session to the app's private copy (there since 9/16; sync had filled it, so
    nothing looked lost — compared with the Mac's that night: same 25 records). Now locked means read again on
    unlock, no alert, no switch (`GlassShellModel.response`, `protectedDataBecameAvailable`, wired in the App).
    3 tests, seen failing without the check.
  - His question, answered: how a Workgroup's window is told from a window with tabs today (Mac: the sidebar icons'
    colour only; iPad: the sidebar's section heading; iPhone and Vision Pro: nothing in the window).
- **2026-10-22, the headset sidebar and new windows' size** (his "The terminal still resizes when you hide or show
  the tabs. The terminal content should not move or redraw", then "new windows aren't respecting the settings for
  width and height by character … essentially portrait shaped … or square"):
  - 0.4.508 had held the terminal's width while the window widened, but visionOS resizes a window about its centre
    (no app can move one), so the terminal still shifted; and the narrowing on hide applied to windows never
    widened, and visionOS opens new windows at the size it last gave one, so windows came up square or tall.
  - **Sidebar is now an ornament** (`VisionTerminalSidebarLayout`: `.ornament(attachmentAnchor: .scene(.leading),
    contentAlignment: .trailing)`, its own glass, the window's height). The window never resizes for it. The
    `sidebarHasGlass` option of `GlassSpatialSplitView` and the headset `glassAdditiveSidebar` path were removed.
  - **New windows fit their grid as they open**, as a Mac window does: `TerminalWindowOpeningFit` (once per window,
    3 asks at most, the grid first given: Settings' for a new terminal, its own for a moved one) →
    `SwiftTermHostModel.fitVisionWindowToTerminalGrid` → the UIKit container's `fitWindow` (chrome kept, the
    terminal's part made `SwiftTermScaleLayout.contentSize`; under Scale the kept grid becomes that one and ⌘0's
    sizing applies) via `requestGeometryUpdate(.Vision(size:))`. The session still takes every measured grid (the
    system may not resize). 4 unit tests, seen failing with the once/first-grid rules off. A UI-test mark
    `terminal-grid-<c>x<r>` (DEBUG, visionOS). Help (terminal-sessions, terminal-settings) and release notes updated.
  - Found on the simulator: the window picks its shown terminal in `onAppear`, after the terminals first measure, so
    the fit is given to every terminal in the window and asks once per measured grid (5 unit tests). The request is
    honoured: 1200×800 → 1173×773 in under 1.5 s, the grid 123×41 → 120×40 (probe logs, since removed; one notice
    line `event=fit-window` stays). Under Scale the first layout overwrote the kept grid the fit set from inside
    SwiftTerm's report, so that branch now runs after the layout pass. The grid mark is set from SwiftTerm's
    `sizeChanged` (a mark made in the container's layout showed the grid before). UI tests: new window 120×40 passes;
    sidebar toggle leaves grid and frame unchanged passes; Scale Text toggle passes; Scale new window 120×40 passes.
    Bites: the new-window tests failed (123×41) before each fix; the sidebar test fails with the sidebar put back in
    the window (120×40 → 155×40 on hiding it). **0.4.509 installed and read back on the Mac (running), Vision Pro and
    iPhone**; no new Mac crash reports. Not committed.
- **2026-10-22, "hover / context previews aren't working over ssh?"** (device not stated; previews exist only on the
  Mac, D76). Live on the test VM (`LivePathPreviewTests`, new, gated): `TerminalSession.locate` finds absolute, `~/` and
  tmux-relative paths. Relative paths in an SSH shell *not* in tmux can't resolve unless the shell reports its folder
  (OSC 7), which stock remote shells don't. The server half was never seen end to end (d733b3c: "his to try").
  Added `sh.glas` / `path-preview` log lines with a public reason at every stopping point (previewer not wired, pane
  gone, no session, no folder/home, command failed, not on host, SFTP unavailable, stat/open/read failed, too large,
  pointer moved on) so his next try says where it stops: `/usr/bin/log show --predicate 'subsystem == "sh.glas" AND
  category == "path-preview"'`.
- **2026-10-22, the headset, continued** (his "two handed pinch resizes the window", "switch it to the lightning bolt
  and send it to active", "put the tab bar on the same plane as the terminal window, and put only a few pixels
  between them", "drag tabs to reorder should work, too. doens't."):
  - The two-handed pinch is gone from terminal, desktop and All Windows windows (visionOS resizes a window with it);
    the arc keeps its pinch out. The ⚡ held opens All Windows where Settings ▸ Appearance ▸ Show All Windows ▸ Opens
    says (In a Window / Around You; was "Pinch In Opens").
  - The headset terminal's bar: Connections became the ⚡ (`GlassActiveConnectionsButton`, id
    `terminal-active-connections`): Connections on Active; held, All Windows. Orb UI tests moved to it.
  - The sidebar ornament pushed back onto the window's plane (`ornamentDepth` 109.5, measured with an immersive space
    open: window z −2720.8, ornament −2515.6 at 1.874 units/pt; after, −2720.75), 4 pt from the window's edge.
    Rows still select by pinch (UI test).
  - Reorder: the sidebar is our own rows now (ScrollView + buttons, tinted when shown, hover highlight), not a
    `List` — a List takes no drop of its own rows (Apple's forums; tried onMove and the ForEach drop too). Not proven:
    XCUITest on the visionOS simulator never starts a SwiftUI drag (a log in `onDrag` never printed, with the
    context menu, without it, and with `draggable`); the hold opens the row's menu. His to try on 0.4.510.
- **Wrapping in every headset tmux window on 0.4.509** (his screenshot, then "It's all windows in vision pro now").
  tmux on his Mac: glass-2's window 127×53 (the headset client's size, `window-size latest`), while the headset
  showed ~174 columns — Claude Code drawn for 127 into a wider screen, leftovers beyond. Other sessions alike (97×32,
  113×46, 133×48 at tmux). Cause not found: the opening fit (window resized just after open) or the Mac app's
  relaunch at the 0.4.509 install (all its control clients re-attached 01:07). **The opening fit is left out of
  0.4.510** (environment not passed; type and unit tests kept; its two UI tests skip). Next: reproduce with a real
  tmux session on the test VM from the visionOS simulator (`GlassTerminalUITests` adds a host with the key; tmux must
  be turned on after a first connection finds it).
- **The wrapping, found (his "still messed up ... big time. Please review the code that you used to try and force
  sizes")** — the Mac too. The control-mode client (D83) drew a pane at its own terminal's size whatever tmux's was;
  with the Mac and the headset on one session, tmux (`window-size latest`) sizes the window to the client that last
  switched to the session (measured on a private tmux 3.8 server: the other client's typing, `refresh-client -C`
  and new sizes don't take it back; `switch-client -t %pane` does). Installs relaunch an app, which re-attaches
  (and takes) every session; today's headset resizes (0.4.508's width hold, 0.4.509's fit) added to it.
  Fixed: `TmuxControlClient.paneSize` (from the pane read and `%layout-change`, `TmuxLayout.size(ofPane:in:)`),
  `.paneSize` action → `SwiftTermHostModel.showTmuxPane` → both containers lay the terminal out at the pane's grid,
  top left, scaled down only to fit (`paneGrid`, `naturalGrid`); `claim(natural:)` on a keystroke while the size is
  another's: `refresh-client -C own ; switch-client -t %pane`. Tests: 3 client unit tests (seen failing with layouts
  ignored), live two-client test on this Mac's tmux (`LiveTmuxControlTests.twoClients`), `MacTmuxPaneSizeTests` (a
  real pane's `stty size`, seen failing with the layout off); tmux/scale suites 263 pass. Help terminal-tmux.
- **Unwound (his "both of the windows without vision equivalents are fixed sized. Can we just unwind all of the
  changes this session having to do with this part of the code"), 0.4.512:** 0.4.511's pane-size display and claim
  showed sessions with no headset client at a fixed size on the Mac, and he wanted the sizing back as it was. Removed:
  `TmuxControlClient` (paneSize, claim, layouts), `SwiftTermScale.swift`, `Models.swift` and the two tmux test files
  restored from HEAD; `TerminalWindowOpeningFit` (0.4.509) and its tests, `fitVisionWindowToTerminalGrid`/`fitWindow`,
  `showTmuxPane`/`naturalGrid`/`paneGrid` and `MacTmuxPaneSizeTests` deleted; help terminal-tmux and Initial
  Terminal Size, and the release notes, back. Kept: the sidebar ornament (depth corrected to 15.3 pt: 109.5 stood it
  "pretty far behind" on the headset), ⚡, Quick Look, previews, reorder rows, the DEBUG grid mark for the sidebar
  test.
- **The focus claim (his "yes, do the focus claim. The old way drew lines and patterns in the terminal if the focused
  verion was smaller"), 0.4.513:** `TmuxControlClient` keeps the window's size from `%layout-change`
  (`TmuxLayout.windowSize`) and `claim()` sends `switch-client -t %pane` when it isn't this client's (once a layout);
  its own switch's `%session-changed` (same `$id`) no longer re-reads the pane (tmux sends one on every switch,
  measured). Called from `SwiftTermHostModel.onTerminalFocused`: the model's `focus()` succeeding, a Mac window
  becoming key with the terminal first responder (SwiftTerm's Mac `becomeFirstResponder` isn't overridable), a UIKit
  terminal becoming first responder or its window key, and every keystroke (`writeInput`, the Mac local engine's
  `sendUserInput`). No drawing changes; a one-device session never claims (no other size). Tests: 2 client unit
  tests and `LiveTmuxControlTests.twoClients` (this Mac's tmux), each seen failing with the claim off; tmux suites
  pass (`MacLocalPaneScaleTests` failed once under the parallel suite, passes alone twice). Help terminal-tmux.
- **What changed, answered (his "What else changed? What are we missing?"):** tmux processes on his Mac: the app's
  local panes are `tmux -u -C` clients over pipes (re-attached 04:35:32 by the 0.4.513 install), the headset's are
  `tmux -u -CC` over SSH (04:41); the server (`--tmux-host`, `tmux -u -D`) since 10-21 17:29. Nothing in the tmux
  path changed since 10-20 (git). The difference is D83 itself: before it tmux drew each client's screen and marked
  the space past a smaller window (his "lines and patterns"); since, the app draws, and the device not in front drew
  output for another width. Today's resizes and installs only moved the size more often.
- **The dotted fix (his "dotted"), 0.4.514:** `TmuxControlAction.showGrid(columns:rows:own:)` — tmux's window size
  (from `%layout-change`, and read back with `display-message` after every size sent, so a one-device session is
  never taken for another's while tmux catches up) against the size this terminal last sent. Hosts resize only
  SwiftTerm's `Terminal` (`showTmuxGrid`), never the frame, so SwiftTerm still reports its real size on every frame
  change (no lock, the 0.4.511 failure); `TmuxUnusedAreaView` dots the rest. Tests: one-device never told a grid
  (failed first against the stale-window flaw), another client's size shown and own size still sent, live two-client
  terminal at 127 then 166 after the claim; each seen failing with the grid off. Mac suites 258 pass.
- **MySQL on Web won't connect (Mac, 05:05):** the host tunnel opened (local port 57814, SSH leg fine; no tmux in
  that path — `openPortForward` is a bare `SSHTransport` forward), then "Connecting to MySQL" and nothing logged;
  the listener stays open with nothing connected. Last success Oct 5. He: "I don't see anything", and DBeaver
  connects "same setup" (no DBeaver connection to Web's address is saved, so which address DBeaver used is unknown).
  **Measured, 0.4.515:** through a tunnel to a port nothing listens on (the test VM, port 9) the server refuses in
  57 ms (`NIOSSHError.channelSetupRejected: Reason: 2 Connection refused`), the tunnel closes the local socket at
  once, and mysql-nio's connect never returns: `MySQLConnectionHandler.channelInactive` fails only queued commands,
  never the handshake's `done` promise (fork pinned in Package.swift; a fix there needs his word, it is his GitHub).
  **Fixed in the app:** `SSHTunnel.refusal` (the server's words; logged at error level, was debug) →
  `GlassHostPortForward.refusal` → `DatabaseSessionManager.connectWatched` gives up at once on a refusal or after
  `connectTimeout` (30 s), closing a connection that arrives late; `DatabaseConnectAbandoned` worded in
  `DatabaseConnectionFailure` (nothing listening on the machine → enter the Database address; prohibited →
  AllowTcpForwarding; timed out). Tests: `DatabaseConnectWatchTests` (incl. real mysql-nio against a server that
  hangs up before its greeting) and the live `mysqlTunnelToNothingFails` (0.2 s; 40 s hang before); the four
  behaviour tests each fail with the watch off. His retry on 0.4.515 showed the new message at once; re-entering the
  Database address connected (10:16). **The address had been lost from the saved record** (his "the setup lost the IP").
- **Lost address → whole-list saves, 0.4.516.** Measured in tests, not traced to the one occurrence (no write history
  is kept; Web's database service was added 10-05 07:48, the field shipped 10-05 08:16, last connect 10-05):
  `GlassServiceRecords.replaceAll` wrote every record that differed from the store, so a save of anything (a
  "last connected" stamp) put back each held copy — older than another device's edit, or without a field the
  build didn't know — and deleted records added since the last read (the B-X14 guard never held: the database
  and terminal read the whole list again before or after each save, which reset `shown`). Fix:
  `replaceAll(with:changedFrom:)` writes only the difference from the base; the database and terminal keep
  `persisted` (last read or written) and pass it via `saveChanges`; the terminal's readback checks only what it
  wrote; the desktop passes the list it loaded; the shell re-reads capabilities after a sync applies records.
  Tests (each failed first, or with the base ignored): `DatabaseRecordsFromElsewhereTests`,
  `ServerRecordsFromElsewhereTests`, `GlassServiceRecordsChangedFromTests`, `GlassSyncRereadTests`, the desktop's
  `stampingOneDesktopKeepsAnotherDesktopsUnknownField`. Shell/terminal/database/desktop/SSH suites: 2,001 pass.
  Devices on builds before 516 still save whole lists.
- **Connection Details show where the tunnel goes, 0.4.517 (his "yes, show where the tunnel really goes").** The
  overview's Endpoint was `host:port`, the machine's own address, even for a tunnel on to a Database address — so
  the lost address could not be seen there. One rule now, `DatabaseConnectionConfig.reachedHost` (the address
  `forwardProvider` aims at; nil = the machine's loopback), feeds `endpointDescription` ("198.51.100.12:13306", or
  "Port N on this machine"), the tunnel's aim, and both failure wordings. The Tunnel row names the machine a
  tunnel goes through (`runtime.tunnelAccess` choices, as the setup sheet finds it); it said "this machine's" for
  both routes. Test `endpointIsWhereTheConnectionEnds` failed 3 ways on the old wording; database suite 350 pass.
  Installed on the Mac (running, no crash report). Vision Pro and iPhone were "unavailable" to devicectl (error
  4016) at 16:25 and stay on 516; install 517 there when they are reachable (the builds are in tmp/dd-*).
- **⌘F in the editor (his "How is there no Find in the Editor? Command F should always Find right?").** Two defects:
  the editor never published `\.glassFindItem`, so the shell's Edit ▸ Find ▸ Find…/⌘G/⇧⌘G were disabled in its
  windows (its find bar was ⌥⌘F in the Editor menu, and `MenuBarPlacementTests` pinned the terminal as the only
  publisher); and the find bar and Go to Line set `model.selectedRange`, which neither engine watched, so nothing on
  screen moved (reproduced in a scratch engine test). Fix: `GlassEditorModel.reveal` + `revealRequest` (the
  `keyboardRequest` pattern), watched by both engines; UIKit scrolls to `firstRect`/`caretRect`, because
  `scrollRangeToVisible` did nothing for text TextKit 2 had not laid out (measured on the simulator); the editor
  publishes `findItem` (`presentFind`, `findAgain`), the find field takes the keyboard on each request
  (`findFocusRequest`); the toolbar Find off the Mac presents rather than toggles; Editor ▸ Find in Document (⌥⌘F)
  removed. Tests, each shown failing without its fix: AppKit `revealReachesTheView`, `revealScrollsToAFarMatch`;
  UIKit (simulator) `UIKitRevealTests` ×2; `findShowsTheBarAndFindAgainRevealsTheNextMatch`; the publisher guard.
  Suites pass: shell 356, editor UI 119, editor core 174, editor 318, database 350, UIKit editor 7. Checked in the
  macOS VM's running app: Find… enabled on ⌘F, the find field focused, Return selected match 1 of 13 (line 3), ⌘G/⇧⌘G
  stepped between matches. 0.4.518 built: on the iPhone; the Mac's quit was cancelled ("User canceled", the install
  waited 10 minutes and left 517 running); the Vision Pro was unreachable again.
- **Quick Look on the headset (his "add Quick Look on the headset - even it if has to be a mouse hover"):**
  `VisionTerminalPathPreviewer` (popover, the shared `TerminalPreviewBar`), Quick Look first in a held path's menu,
  a trackpad/mouse pointer resting 0.6 s (`UIHoverGestureRecognizer`), Space under Mouseover + Space; the file via
  `TerminalSession.locate` + `TerminalRemotePreview.fetch` (wired in `TerminalPathActions.install` on visionOS);
  Show previews in Settings and This Window on visionOS. Demo `terminal-path`, UI test `testQuickLookOnAHeldPath`.
- **Built 2026-10-26 (D89): Focus Mode environments** — per window over the app's setting: his own USDZ
  room or 360° picture, and a Sketchfab browser (rooms/environments filters). Sketchfab's terms (read on their
  developer pages): downloads need each person signed in by OAuth 2.0 in the app; the app is registered by
  contacting Sketchfab (name, grant type, redirect URI — no custom schemes; an https or localhost one); USDZ is one
  of the formats; every model shows its license, author and link, and Sketchfab is credited. His answers
  (2026-10-22): draft the registration request (drafted for him to send; the redirect page on the site doesn't exist
  yet), keep environments in iCloud, 360° photos too. Not started: the tmux sizing trouble took over that day.
- **Git and diffs in the editor (his "We really, really need git support and diffs in the editor now... see this
  instead of having to open Zed"), 2026-10-23** (`tasks/2026-10/2026-10-23_editor-git.md`). He withdrew the iOS
  Files report ("files works now, focus on git"). Built, read-only: the real `git` where the folder is (the Mac's
  own; a server's over the project's SSH connection, on every device; Citadel F12 for exit status and stderr);
  a Changes tab (every changed file's lines since HEAD, new files whole, a line opens its file); tree marks and
  folder dots; the footer's branch button; the overview's git row; Text ▸ Show Changes (⌃⇧G). Tests: editor 187,
  Citadel exec 12, terminal listers 11, shell 356, SSH 86. The VM had no network (host bridge never made), so the
  window was drawn offscreen instead, which caught blank rows (fixed). Next steps he may want: gutter marks in the
  text, stage/commit. 0.4.519 installed on the Mac (running, no crash report) and the iPhone; the Vision Pro was
  unreachable (4016). Not committed.
- **Then gutter marks and stage/commit (his "add gutter marks and stage/commit too")**, same task note: marks
  beside the numbers compare the buffer with HEAD as you type (`LineChanges`, Myers; `GlassEditorLineMarker`);
  Changes gains a box per file, Stage All, a message and Commit/Commit All (⌘↩), and asks before committing files
  staged outside a subfolder project. Tests: core 328, UI 120, editor 195 (new suites shown failing when broken).
  0.4.520 on the Mac (running, no crash report) and the iPhone; Vision Pro unreachable (4016). Not committed.
  Not done: hunk staging/revert, marks with line numbers hidden, push/pull.
- **A dropped terminal listed once in Active (his iPhone picture: each dropped tmux tab was listed twice), 2026-10-24**
  (`tasks/2026-10/2026-10-24_active-dropped-tabs.md`; his "yes!" to the proposal and to Detach showing the session
  at once). A down terminal holds its session (`GlassRunningSession.isHeldHere`, `listedRunningSessions`), its row
  says what the machine said (`tmuxWhileDown`) or that the session ended, and choosing it reconnects
  (`Request.reconnect`). New tests shown failing when broken. 0.4.521 building for all three. Not committed.
- **Test audit (his "make sure those are found and settled properly … verify that all of our tests are useful and
  work"), 2026-10-24** (`tasks/2026-10/2026-10-24_test-audit.md`). The "load" failures were the terminal suite
  blocking the main actor. Six product defects found and fixed, each with a test shown failing without it:
  blocked signals inherited by what the app spawns (`GlassSpawn`), SQLite Cancel/timeout lost before a statement
  runs, MySQL backslashes in default literals, RDPKit dropping a server's reason when it hangs up straight after,
  and, from the iPhone UI run, the paste review wider than the phone and VoiceOver's terminal lines stale after a
  resize. Package: 3,113 tests pass in three full runs (2–2.5 min), plus RDPKit 1,030, Citadel 62 and
  swift-nio-ssh 367. UI tests compile for macOS and iOS. Final runs on the latest build (2026-10-25): iPhone 72
  pass / 6 fail, folded Duo 71 / 7, no skips. The first re-run of those suites still failed seven (the text
  helper skipped Select All when the value equalled the prompt; the tag tap; the terminal's typing raced D44's
  tmux offer, and its echo check could not fail). Fixed since, each shown failing without its fix. **VoiceOver
  (his "check the VoiceOver thing too")**: the real VoiceOver runs in the iOS 27.1 simulator (task note has how);
  the tag field's input had the whole row, chips included, as its accessibility frame (outline, touch, and an
  activation point on Lab's remove button). Fixed in `GlassTagField` (the row's tap gesture moved to a
  background), verified with VoiceOver; a tag-suite check covers it. The database suite on iOS had never got
  past text entry; taken through every iPhone step (hidden tabs' controls, Run behind the keyboard, Select All in
  the editor, the schema list a level back, the row's "…" menu). Full iPhone run: 78 tests, 0 fail, 2 skip; the
  skips (foreign-key follow) were a Mac-only lookup, fixed: Follow Reference now runs and passes on the iPhone on
  both engines (first time seen working in the UI), and fails when the composite pairing is transposed. Full
  folded-Duo run: 67 pass, 11 fail. Product defect found and fixed: a ⚡ under a sheet answered a hold (All
  Windows over Add Host, on both phones; `GlassAllWindowsPull.isOnProbe` now takes only the frontmost
  presented screen's ⚡); new test fails without it on both phones. The rest: the Duo's sheet bar leaving after
  a password (decision 8), so Save is tapped by `tapUntilSheetCloses`. Second full Duo run: 79, 75 pass, 4 fail,
  all the grid reader walking rows the keyboard covered (fixed: `serverRows` puts the keyboard away). Second
  iPhone run: database tests failed in Set Up on iOS's Allow Paste prompt for the Mac's clipboard (fixed:
  `UITestClipboard` taps Allow Paste; proven on the Duo) and, after a Don't Allow, the guard emptied the clipboard
  (fixed: `Refused` when the read is empty but the types are not; proven by a deleted probe). iPhone run: 79, 74
  pass, 5 fail (all the prompt). Mac compile of every changed file: passes. Running: the database, terminal and
  paste suites with the final code on the Duo then the iPhone (`fix-{duo,iphone}.log`, `dd-ios-fix`). Not run: the iPad on the latest
  build, the unfolded Duo, the Mac. Open for the
  owner: the decisions list in the task note, plus the tag draft split proposal. Not committed.

## 2026-10-20


**Shipping** (his "Ship it!"; all three steps, his choice; the Mac at 0.4.491): `2026-10-20_first-mac-release.md`.
- Pushed (ee8a8007..7f824f86). TestFlight 0.4.491 (491) uploaded for iPhone/iPad and Vision Pro.
- Site and help brought current with D83–D87 and the release (his ask), with six looks pictures from the VM (his
  "We need screens for the new terminal themes!"). Not yet committed or deployed.
- **Released:** Mac 0.4.491 is on GitHub (v0.4.491, notarized dmg and zip) and in the live feed. The site is live (90
  files checked). Its docs, pictures and feed are not committed yet.
- **0.4.492, built at his word** ("fix that, and also allow a right on the folder icon…";
  `2026-10-20_after-the-release.md`):
  - Scale Text on local tabs.
  - Open Folder in Editor (the machine's project that holds the folder, else a new editor). On the Mac it's in the gear
    menu, beside a plain folder button that stays inline; any menu on the button splits the bar. The local gear menu
    no longer repeats the toolbar (0.4.494, his choice).
  - iCloud's signed-out words.
  - **Released at his word** ("commit, push, and ship"):
    - 0.4.494 on GitHub (v0.4.494, notarized; downloads match their checksums).
    - TestFlight 494 for iPhone/iPad and Vision Pro.
    - The feed offers 494 over 491.
    - The site is live (90 files checked).
    - 0.4.493 went to TestFlight only.
  - On the Mac and iPhone (494). The Vision Pro is unreachable (still 0.4.481).

**Committed at his word** ("commit."); pushed with the ship. 0.4.491 is on the Mac and iPhone; the Vision Pro unreachable.
- **Time in use (D87):** the overview counted only library Connects, not his days of tmux. Each minute with input or
  output now counts for its machine and kind, a Mac tab's local shells included, synced per day. The chart opens on
  hours. Built and tested; 0.4.490 (`2026-10-20_time-in-use.md`). Counting connects from every path is deferred.
- **A new tmux tab's cursor a row above its prompt** (his screenshot): the restore counted the cursor from the top
  in a terminal taller than the pane; a resize during the start and font size changes never reached tmux. Fixed and
  tested; 0.4.491 (`2026-10-19_tmux-scrollback.md`).

**Committed at his word** ("update the memory bank, then commit what we have, And yes, build it"); not pushed. 0.4.487
is on the Mac and iPhone; the Vision Pro has been unreachable since 0.4.481.
- **Terminal looks (D84)**, an experiment he loved: backgrounds, phosphor palettes, glow, readability guard;
  installed (`2026-10-20_terminal-looks.md`).
- **SQL from a terminal (D85)**, Mac right-click into the query editor (`2026-10-20_sql-detector.md`).
- **Tab tooltips:** each Mac tab row names its tmux session.
- **Closing stays as it is:** closing a tmux tab detaches (his word: "Leave it exactly as it is today").
- **D86, This Mac knows its own library machine:** built and committed (`2026-10-20_this-mac-link.md`). His Mac
  linked itself by host key; Active lists each session once; no Screen Sharing to itself. Still SSH: Basic Terminal,
  the palette's "without tmux", workgroups.
- **Open:**
  - the SQL round trip against a real database;
  - the looks on iPhone, iPad and Vision Pro;
  - iOS and visionOS terminal pictures without the look;
  - the paste UI test;
  - TestFlight for these builds, on his word.

## 2026-10-19

**Committed at his word** ("update the memory bank and commit"); not pushed. 0.4.483 is on the Mac and iPhone; the
Vision Pro was unreachable and still has 0.4.481. Next, his: "I have a fun exploration next."
- **Today's work:** the largest text sizes, part two (`2026-10-19_large-text.md`); a wrapped paste joined again
  (`2026-10-19_wrapped-paste.md`); the Mac Terminal Overview's "open elsewhere" ghosts; tmux tabs as control-mode
  clients (D83), and the slow reattach 0.4.482 showed, fixed in 0.4.483 (`2026-10-19_tmux-scrollback.md`).
- **Measured, nothing changed:** Metal against Core Graphics on the Mac; Core Graphics kept (`techContext.md`,
  Terminal renderer; the benchmark is in the working-files folder, outside the repo).
- **Open:**
  - `TerminalPasteUITests` fails: on iPhone, step 2's review never appears; on iPad, step 3.
  - The iPad terminal-size UI test's measure is unreliable.
  - `LiveTmuxTests.claimedSessionSeesWhatATypedOneSees`: PATH differs on the Linux test VM.
  - The app's interface against tmux not yet seen on the iPhone.
  - The weekly dependency check fails on SwiftTerm 1.99 (an API port, later).
  - TestFlight for 0.4.483 waits on his word.

## 2026-10-18

**His ask:** "I'd like the vision pro screen shots to have 78% transparency with about 50% medium glass. close the
connections window so users can see why this was built. Do the same for Mac and let's get all 4 services for each
visionOS and macOS. Don't forget session tranfer with tmux and workgroups that restore after a quit!" Then: "we can't
claim vision pro first and feature a mac interface instead above the fold", and "run btop or something for the
terminal examples". Asked which "78% transparency" meant, with a side-by-side: **Opacity 78%** (Glass 50%, Medium).
- **The pictures:** Vision Pro (simulator) terminal, database, desktop, editor with Connections closed, plus Active
  (tmux sessions to pick up) and a workgroup; the Mac (VM) the same services, Active and the library (all four at once
  was taken, then dropped: it repeated the four service pictures); the iPhone's terminal; every terminal running a btop-style screen drawn for its window's size. All DEBUG-only
  demo code (`App/GlassDemoMode.swift`, `App/GlassDemoBtop.swift`); nothing shipped changed, so no new build.
- **The site:** the Vision Pro terminal above the fold; Vision Pro first with its other three services; "Pick up where
  you left off" (Active, workgroups); the Mac's four services; the library under Why one app; iPad and
  iPhone. Service pages each gain their Vision Pro picture; the terminal page, Active on the Mac. Live at glasspowertools.com since 2026-10-18; security reports go to the owner's
  email until the repository is public (his choice).
- **Tried and dropped:** four windows at once in the visionOS simulator (techContext, "The macOS screenshot VM").
- **A crash found on the way, fixed in 0.4.476** (5c567dd): the database window's policy re-set unchanged window
  properties on every update, and one notice crashed a hosting view mid-teardown (the VM's diagram picture).
  0.4.476 is on the Mac, the iPhone and the headset (each reads it; no new Mac crash reports).

## 2026-10-17 (night)

**His ask:** "remove the gray line in database and desktop windows too - take a look at the AudioPaper site, and glass
project, and autopaper and update this site to that aesthetic. screenshots and all using the new sandbox". (AutoPaper is
the owner's own site project; "the new sandbox" is Glass Project's headless macOS VM.) Done, committed:
- **The gray line (929a183, 0.4.475):** the database window's sidebar edge as the terminal's; the desktop window's
  hairline (down its leading edge, as it has no sidebar) hidden. Tests fail without; the VM pictures show only the
  system glass sidebar's own rim, as in a terminal window (`techContext.md`, "The macOS screenshot VM").
  **Installs:** Mac read 0.4.475 and runs, no new crash reports; iPhone and headset unreachable twice (CoreDevice
  4016, asleep or locked) — install 0.4.475 when they're awake (`build-install.zsh`'s two devicectl lines).
- **The site in the family's look**, with the real app in pictures (Mac windows from the VM in dark and light; Vision
  Pro, iPad and iPhone from the simulators). The VM tooling is in `Tools/Screenshots/macvm/`, documented in
  BUILDING. Kept from ours: ⌘K help search, the appearance button, the help's sidebar. Not deployed (his step).
- **Left as they are, his to judge:** the library's sidebar footer says "Not synced on this build" in the Mac
  pictures (true of the VM build); the hero buttons are How to use it / Why one app / Security, with no download (not
  released).

## 2026-10-17 (evening)

**Since the afternoon, all committed:**
- **All Windows in light mode on iPhone** (his screenshot; chosen: "Cards in the terminal's colors"): a terminal's
  card is drawn on its theme's canvas, as the iPhone window's opaque page is, with name, × and mark in the theme's
  light or dark (cdb160b, `GlassOpenSession.backdrop`). Simulator captures in the working files' `captures/
  all-windows-light/`. 0.4.473 on all three.
- **D81 — Your Library counts connections on all devices** ("totals, then a way to choose which device"; "use the
  device name, not the product. I might have two vision pros"; "When the Active connections refreshes on iCloud
  maybe?"). Daily counts per device through iCloud KVS, All Devices then a menu by name, Settings ▸ General ▸ This
  Device (93d857a). What travels wasn't chosen by him; the smaller (counts, no times) was taken — say so.
  **Device names:** iPhone/iPad/Vision Pro report only "iPhone"/"Apple Vision Pro" without Apple's
  user-assigned-device-name entitlement; requesting it is his step (the App ID's capabilities); until then he names
  each device in Settings. **0.4.474 on all three** (Mac read 0.4.474 and runs; no new crash reports).
- **The "build" demo machine, fixed at his word (e980fcb):** `load()`'s second caller went on with a half-seeded
  UI-test catalog and set `isLoaded`; the seeding is now a task every load awaits (DEBUG only; release builds
  unchanged, so no device install). Two simulator launches: build 44, "189 connections on 3 devices".

## 2026-10-17 (afternoon)

**The owner asked:** "make sure that the memory bank, release notes, README, and the site/help are current. If you
need to, scan the codebase and compare it to the existing docs!" Done, checked against the code by three agents
(help: terminal and library; help: databases, desktops and editor; the memory bank's core files) and the
coordinator; every changed claim re-read in the code. The site builds (7 pages, 39 help pages, links checked).
- **New:** `RELEASE-NOTES.md` (there were none): what the first release holds, recent builds by date, known limits.
- **Brought current:** README (since 2026-09-30), SECURITY (model links, the Mac's sandboxed extensions), BUILDING
  (the extensions), CONTRIBUTING (help and release notes with a visible change), all 39 help pages and 6 site pages
  (build 0.4.471), systemPatterns/techContext/productContext/projectbrief through D78 (the Mac terminal draws with
  Core Graphics, not Metal; drifted citations fixed), toc and the October index, progress.
- **Rule 61:** home paths removed from notes, a source comment and a test fixture (`GlassPathHeaderTests`, 12 pass).

**Then, at his word ("yes, fix both"), both fixed and committed:**
1. **D79 (d61271a):** a deleted set-up machine and a removed service stay that way across devices. The fix differs
   from the one first proposed: a fold's tombstone names no services and `deleteHost`'s keeps them, so a service a
   tombstone names isn't revived, and nothing is revived past a record's own live, newer copy (which also fixed
   Remove Service, undone the same way). Merge +5 and model +2 tests fail on the old merge; shell 314.
2. **D80 (eaa59a6):** unsaved editor changes are asked about before a Mac window closes (document by document),
   before a quit, and before Active, All Windows or the Mac overview end the session; iPad and Vision Pro keep a
   dismissed window's changes in Active. `GlassWindowCloseGate` is new (rule 62 exception). Connection UI 53,
   terminal 876, shell 315, editor 171; tmux unchanged. **His to try:** close a Mac editor window with two edited
   documents; quit with one.

**Still for the owner (in `progress.md`, Known and open):**
3. The release script checks only the widget extension; the inert File Provider extension ships in Mac builds.
4. Smaller: Mac local terminals don't scale; server files over 64 MB can't open; wording defects listed there.
5. Two rules proposed by the audit (measure window behaviour in a SwiftUI window scene, not a plain `NSWindow`; test
   on the newest simulator runtime) — his to adopt.

**Installs:** 0.4.472 on all three (Mac read 0.4.472 and is running, no new crash reports since 2026-10-13; iPhone and
Vision Pro installed 15:31).

**Still open from the morning:** the 6 pt strip (read his toggles' log first); the no-line edge for the database and
desktop windows (offered).

## 2026-10-17 (morning)

**From his screen recording of 0.4.467** (his typed answer to the open toolbar question: "keep the + and title
fixed"), all committed (55a80b9, 46cf403, ba19154):
- **Reverted at noon (1534ece, 0.4.470):** "+" and the title held still — he saw the space it leaves and said "It
  moves anyway... let's close the space." "+" slides with the sidebar again. What it was:
- **"+" and the title stay put** as a terminal window's sidebar opens and closes: an empty toolbar item before "+"
  holds the room the window's and sidebar's buttons take with it closed, as wide as the sidebar shows (room read
  from the toolbar, 132 pt on macOS 27.2). Open, there is that gap after the sidebar's button. Left: a ≤30 pt dip for
  two frames at the start of opening and end of closing (a toolbar item is never under 36 pt).
- **The see-through frame on every opening is gone:** AppKit draws the window mid-opening with the sidebar laid out
  at full width but not yet slid in; the titlebar material now holds its edge until the change is announced (KVO
  `.prior`).
- W19's SSH naming test waited for nothing; it now waits for the repository note it counts (failed twice in full
  runs, passed alone).
Evidence and the scene probe: `tasks/2026-10/2026-10-16_additive-sidebars.md` (2026-10-17 section).

- **Then the gray line at the sidebar's edge** ("That's what we need to eliminate"): AppKit's split divider (a
  half-point line) and our hairline. In the terminal window both are gone (a100d04): the divider transparent (hidden,
  AppKit shows it again), still draggable. The database and desktop windows keep theirs — not asked; offer.

**Suites:** connection UI 51, terminal 874, shell 307; tmux unchanged; screen unlocked.
- **Open: a 6 pt see-through strip** between sidebar and terminal as the sidebar opens — "it's what causes the shift"
  (his screenshot). Likely the column ends ~6 pt wider than the terminal held in it; the probe can't reproduce it.
  0.4.471 logs each move (`com.glasspowertools`/`sidebar`): read his toggles before changing anything. Task note,
  last section.

**Installs:** 0.4.471 on all three (Mac read 0.4.471, no new crash reports; iPhone; headset at 12:01 once awake).
**His to try:** the sidebar's edge without a line; everything listed below for 0.4.467.
**Open offer:** the same no-line edge for the database and desktop windows.

## 2026-10-16 (evening)

**Since the afternoon, all committed:**
- **D77 — a Mac terminal window's sidebar adds to the window.** Rebuilt twice for his snaps; the app moves the
  window itself (AppKit doesn't for a SwiftUI window scene), following the sidebar's net state, reading its width as
  it starts and settling to where it ends; the terminal column holds its width meanwhile. He confirmed on 0.4.466:
  "Works now, smooth both ways." His follow-up: only the toolbar's "+" and title move (≈132 pt) — offered: keep them
  fixed (a gap when open), centre the title, or leave as Finder/Mail do. **Unanswered.**
  `tasks/2026-10/2026-10-16_additive-sidebars.md`.
- **D78 — 3D models everywhere files open** (asked first; all four recommendations taken). RealityKit on Mac,
  iPhone, iPad (AR Quick Look on touch); `Model3D` and Apple's Quick Look volume on Vision Pro; model links open in
  3D. Seen on both simulators and a Mac probe; his devices to try (`--demo-open editor-model`).
  `tasks/2026-10/2026-10-16_3d-models.md`.
- **A dropped screenshot that "just disappears":** the file arrived and nothing was typed, silently. A pending paste
  review no longer turns everything away; every drop step is logged. `tasks/2026-10/2026-10-16_drop-typing.md`.
- **D75 on iPad:** ⌘+ grows a scaled window, sharp scaled text (simulator).

**Backlog candidate (measured, not changed):** the editor loads syntax grammars (`GrammarRegistry.load`) on the
main actor — ten seconds at a time across the editor's tests in a debug build — so a person's first file in a new
language stalls the interface. Its read tests' budget was raised to 20 s (they failed at the day's starting commit
too).

**Seen in full terminal runs, intermittent, not from today's changes:** W19's tmux naming test, the iCloud push
cancellation test, `controllerOwnedLocalPTYSurvivesHostReconstructionUntilExplicitClose` (each once in several runs,
the Mac busy). Locked screens fail the file-protection and window tests: check the working files' `locked`.

**Installs:** 0.4.467 on the Mac, iPhone and Vision Pro (all three read it, 20:25; no new crash reports). His to
try: models (a `.usdz` from the web, or `--demo-open editor-model`), the sidebar, a screenshot dragged into a terminal
(if it vanishes again, the `terminal-drop` log says why).

## 2026-10-16 (afternoon)

**D75 built: a terminal scales as well as resizes.** Settled with the owner first: Vision Pro, Mac and iPad; a setting
and a bar button; the grid the terminal has when Scale turns on; the window held to its shape. Commits 394fb47 (engine,
setting, button), 3feb28a (window shape, ⌘+/⌘−), 2914f3f (visionOS UI test). **0.4.463 is on the Mac and iPhone**;
the headset was asleep at install (CoreDevice 4016), and `install-headset-when-awake.zsh 463` waits for it — check its
version first. **For him to try on 0.4.463:** Scale Text (`aspectratio`) in a
terminal window's bar, then resize the window; ⌘+/⌘−/⌘0 under Scale size the window. On the headset this is the first
run of the UIKit scaler, which no test covers. Detail and limits: `tasks/2026-10/2026-10-16_terminal-resize-and-scale.md`.

**Still his to try from before:** headset selection (copy the headset log after), hover/Space previews on the Mac,
trackpad selection on the headset.

**Next candidates:** remembering the kept grid with the window across relaunches (D75 "Later").

## 2026-10-16 (~10:30)

Welcome back. Everything is committed; nothing is pushed. **0.4.462 is on the Mac, iPhone and Vision Pro** (all three
read it; no new crash reports since 2026-10-13).

**First, the owner's priority — D75, a terminal that scales as well as resizes:** "I may want a 120 x 40 terminal, but
with a much smaller window. Today that resize adjusts the 120 x 40, now just the window." Read
`tasks/2026-10/2026-10-16_terminal-resize-and-scale.md` (what the code does today, open questions, a likely shape),
then **restate it and ask** which platforms first and how the choice is made, before building.

**Since the last resume (detail in `tasks/2026-10/2026-10-14_all-windows-mac-layout-headset.md`, from "~06:50"):**
- **Headset selection:** his "it immediately unselects" was tmux 3.8 turning its mouse on by default (a pinch-drag
  became tmux's yellow selection; nothing scrolled); his headset log confirmed it. A pinch-drag now scrolls whatever
  tmux says; `~/.tmux.conf` on his Mac turns the mouse off. Then, to Apple's pattern: a hold selects the word, an end of
  a selection drags with no hold, a trackpad click-drag selects. **His to try on 0.4.462**; every gesture logs its time
  and movement — copy the log off the headset after (headset-diagnostics memory).
- **iPhone:** the tab switcher was invisible in light mode (black on black) — fixed; All Windows lists every tab of a
  window, waiting ones too. The desktop shows one bar at a time with the keyboard up, one line of status, a readable
  light-mode title.
- **Mac:** file previews over a terminal (D76): Quick Look in a path's menu; Show previews Never / Mouseover (default)
  / Mouseover + Space; local and server files, recognised from their bytes, code highlighted in the editor's view, a
  bar with Open in Editor. Hover keeps it open while the pointer is in it.
- **Installs:** the Mac install script had waited on the app's `--tmux-host` process; fixed. Working files live in
  the working files (`README.md` there): `build-install.zsh <patch>`, `install-devices.zsh`,
  `install-headset-when-awake.zsh`, `vision-test.zsh`, `ios-test.zsh`, `capture-on.zsh`. Next build: `build-install.zsh 463`.

**Open:** the orb's pulse not yet seen on a device; a desktop orb's shape hold after a round trip shows only on the
headset; the Files shelf's corners; the headset's trackpad selection and hover previews are untested by him.

## 2026-10-15 (~07:10) to 2026-10-16 (~10:25)

The owner, back on the headset at 0.4.453: "selecting text is still broken wholly in the terminal in visionOS with
tmux for sure, how do I see the orb on desktop? Fix all of the things! BTW, the small names still don't align
correctly around the orb." All built, committed (532a9d8, 30d6ca6, 0c07f12) and on the headset; nothing pushed.
Evidence: `tasks/2026-10/2026-10-14_all-windows-mac-layout-headset.md`, section "~06:50".

**State:** 0.4.454 on the Vision Pro and iPhone. The Mac's quit was cancelled at the app's question, so the Mac is on
0.4.453 (nothing in 0.4.454 changes the Mac's behaviour). No new crash reports.

**Done:**
- **2026-10-16 10:25 — 0.4.462 on all three** (the headset caught up from 0.4.454: today's selection gestures,
  tmux-mouse scrolling, iPhone tabs and desktop bars are all on it now). Next: his headset try of selection, then copy
  its log (`headset-diagnostics` memory).
- **2026-10-16 late morning — file previews over a Mac terminal** (d733b3c, 0.4.460 on the Mac and iPhone): Quick
  Look on a path's menu; Show previews Never / Mouseover (default) / Mouseover + Space; local and server files. His to
  try: hovering, Space, Markdown and a server's image.
- **2026-10-16 morning — selection as Apple's text does** (f2fde40, 0.4.459 on the Mac and iPhone; **the headset was
  asleep: install it with `install-devices.zsh 459`**). Hold selects the word; drag an end with no hold; trackpad
  click-drag selects. His headset log had shown no hold at all and every drag a scroll. Next: his try on the headset,
  then copy the log (each gesture now logs its time and movement from touch-down).
- **Night — the iPhone desktop's two bars** (f1ee5ba, 0.4.457): the status bar steps aside while the keyboard's bar is
  up, and fits one line on a phone. 0.4.457 on the Vision Pro and iPhone; the Mac reads 0.4.453. The desktop's
  light-mode title now reads (d1198cb). **0.4.458 on the Mac, Vision Pro and iPhone.** The Mac installs had all failed
  since 14:36: the install script's running check matched the app's `--tmux-host` process; fixed in
  the working files' `install-mac2.zsh` (see the agent's private notes on builds).
- **Evening — iPhone tabs** (ce2dbf6, 3e101b8, 0.4.456): the title's tab switcher was invisible in light mode (black
  on the terminal's black) and now reads; All Windows shows every tab of a window, those waiting to connect too.
  0.4.456 on the Vision Pro and iPhone; the Mac is still 0.4.453 (its quit question unanswered twice).
- **Later — tmux 3.8 has the mouse on by default** (2975ace, 0.4.455): that was his "immediately unselects" (tmux's
  yellow selection, cleared on letting go) and his "can't scroll at all". On Vision Pro a pinch-drag now scrolls
  whatever tmux's mouse setting. iPhone/iPad likely need the same; not yet looked at. Detail: the task note's
  "afternoon" section. **0.4.455 is on the Vision Pro and iPhone**; the Mac stays on 0.4.453 (its quit went unanswered).
  The headset's log confirmed the cause (tmux had the mouse; pinch-drags went to it as drags). `~/.tmux.conf` on this
  Mac now turns the mouse off.
  With this Mac's tmux mouse turned off (at his word; until tmux restarts), he confirmed selection works.
- **Selection with tmux:** the owner (later, 0.4.454): "I don't [use mouse mode]. I just can't select text. It
  immediately unselects." The simulator can't reproduce it: with the terminal focused as a real session's is (the
  visionOS keyboard up), a double-pinched word in the tmux demo stays highlighted through redraws (captured). His
  headset log is the next evidence. A drifting hold no longer turns into tmux's drag when tmux has the mouse, and a pinch
  clears a selection. Both are shown and proven on the simulator. **But** this Mac's tmux has the mouse off, so his
  failure may be something else. **Next:** once he has tried a hold and a double pinch in a tmux terminal, copy
  `Library/Caches/com.glasspowertools/Diagnostics/screen-sharing.log` off the headset (headset-diagnostics memory)
  and read its `terminal-selection` lines: every hold, pinch, recognizer and selection change, with no text.
- **Orb names** are as wide as their words and sit against their dots (captured with ten).
- **Database and editor orbs** show the window as it looked when it shrank.
- **A desktop's shape** is asked for again once it grows back from its orb (the simulator can't show the hold
  itself).
- **Files' corners** are clipped to the window.
- **Desktop orb, his question:** Shrink to Orb is the first button in a desktop window's bottom bar (Vision Pro only).

**For him to try:** select in a tmux terminal (then the log copy above); names around a ring; a database or editor
orb; a desktop's orb, then resize it after it grows back (should keep the display's shape); the pulse; the held +
and the toggle's held menu; a hold on a path.

**How we work** is unchanged (see below). **Working files now live in a folder beside the repository, outside `/tmp`** (the owner's choice,
after a /tmp cleanup took the scratchpad): `build-install.zsh 455` builds and installs the next version;
`vision-test.zsh <log> <Class/test…>` runs visionOS UI tests; `capture-on.zsh "<log text>" <png>`; its `README.md`
lists them. Derived data and package checkouts are there too.

## 2026-10-14 (~22:15) — the day closed

Welcome back. It was a long, good day with the owner at the Mac and his iPhone, testing as each build landed, and it
ended on "Really nice. The open is ssmoooooth." He asked to compact here. Everything is committed (the last code
commit is d580ee0), nothing is pushed, the tree is clean.

**State:** 0.4.444 on the Mac, iPhone (22:10) and Vision Pro (installed when he put it on, after the close;
`devicectl device info apps` reads 0.4.444). Today's headset work (the ⚡ hold sheet, Siri's Show All Windows) is on
the headset now but not yet seen by him. No crash reports since 2026-10-13 18:47.

**What today built** (detail and evidence: `tasks/2026-10/2026-10-14_all-windows-agents-clipboard.md`; commits say why):
- **All Windows off the Mac.** iPhone/iPad: pull down from any top bar's empty space, or hold ⚡ — a glass pane of
  live sessions as cards (`GlassAllWindowsPane`, `GlassShowAllWindowsOverview`), terminal pictures via `drawHierarchy`
  (Metal defeats `layer.render`), velocity springs, rubber-band, frosted backdrop, a toss up closes it. Vision Pro:
  hold ⚡ → a sheet on Connections. Siri/Shortcuts: "Show all windows in Glass Power Tools". The Mac is unchanged.
- **28 AI agents marked** (`TerminalAgent`): Lobe Icons marks as SVG (Mac) and as an asset catalog (elsewhere); told by
  program, script, Python module, runner (`uvx`, `npx`, `uv run`…), shell launcher, or install folder (`.hermes`).
  Hermes confirmed on his machine ("nice!").
- **Desktop clipboard works both ways with GNOME** ("this is magic"): RDPKit stopped counting clipboard packets
  against the graphics negotiation (4499937), and **Sync Automatically** sits atop the Clipboard menu.
- **Command Palette**: every service ("Connect: Desktop on …"), the terminal's commands, projects, folders, saved
  queries, running tmux, from any window. **Terminal right-click on a link or path**: Open Link, Open in Editor, Show
  in Finder/Files, Watch Log File, Copy. ⌘↩ sends a reviewed paste.

**Waiting on him** (his to try; none blocks work):
- The pane's slow push and toss on his phone (0.4.444) — the jitter and "clear acrylic copy" were fixed and recorded
  steady on the 27.2 simulator; the shadow fix before it did not change what he saw.
- Not yet seen by him: Sync Automatically, the palette's new lists, the path menu's Open in Editor / Show in Finder,
  ⌘↩ in the paste review, the headset parts.

**How we work** (each learned the hard way; memories hold the rest):
- **Test iPhone changes on his iOS (27.2)**: my simulator "GPT iPhone 17 Pro Max 27.2". A hold that
  passed on 26.5 did nothing on his phone. `GlassAllWindowsPaneUITests` (5) drive the pane; `--demo-open terminal`
  gives a terminal with no server. Record motion with `simctl io … recordVideo` and read frames with ffmpeg.
- Prove each test fails without its fix; compare `tmux list-sessions` md5 around terminal tests; check
  `CGSSessionScreenIsLocked` before blaming a red suite.
- Rule 61: never his machine, tab, window or workgroup names in the repo — his screenshots carry several.
- Builds: `sed 's/444/445/g' $SP/build-install-444.zsh > $SP/build-install-445.zsh` (and `build-444.zsh`), run in the
  background, then read the version from `/Applications/Glass Power Tools.app` and check DiagnosticReports.
- Restate an ambiguous ask before building (he dictates); "keep the current system on mac" meant the Mac only.

**Open for an agent:** B-X7 (needs the headset). Phase 5's File Provider domain trial waits for him. The older test
list follows below.

## 2026-10-13 (~19:35) — the owner's test list

**State:** 0.4.409 on the Mac, Vision Pro and iPhone (19:31); no new crash reports since 18:47 (fixed); working
tree clean; everything committed, nothing pushed. The owner is out and will test when back. **His instruction:
"Go ahead with 5"**: the File Provider spike.

**Built today under D72** (plan: `tasks/2026-10/2026-10-13_system-integration-plan.md`; patterns in
`systemPatterns.md` "The system's ways in"; facts in `techContext.md` "System integration facts"):
- **Phase 1:** entities, ten intents, App Shortcuts, `GlassWindowOpener`, and the Machine widget.
- **Phase 2:** Finder Services, Open With a folder or `.command` file, the Dock menu, `ssh://`, a Finder Sync
  toolbar button, and a Quick Action.
- **Phase 3:**
  - Send Files to a Machine (Shortcuts).
  - Drag a terminal or desktop out into its own window (Vision Pro, and iPad for desktops).
  - Handoff, continuing a terminal in its tmux session.
  - **The Mac share extension** (the owner chose "1 mac only").
- **Phase 4:** controls, opt-in search (Settings ▸ Privacy), and the "What's Open" snippet.
- **Mac extension targets in the hand-written project:** Finder, QuickActions and Share. Add more with
  `$SP/add_mac_extension.py <hexpair> <Target> <Folder> <entitlements> "<display>" <bundle-suffix>`.

**Owner reports today, all fixed:**
- Open With brought up a Connections window: the Mac now takes opens in its app delegate.
- Handoff made a new tmux session: it now attaches by name.
- Handoff missed the open tab: it now finds this Mac's local tab, via `SSHHostKeyIdentity`.
- Two Quick Look crashes (fixed 0.4.398 and 0.4.408).

**Owner to test when back:**
1. Handoff from the iPhone into a tmux session on this Mac (0.4.409).
2. Services, the Quick Action, the toolbar button (switch it on in System Settings ▸ General ▸ Login Items &
   Extensions), and the Dock menu.
3. Share ▸ Send to a Machine, and Send Files from Shortcuts. Neither has sent to a real machine yet.
4. Siri and Spotlight phrases; controls; the Machine widget.
5. Vision Pro: drag a Terminal or Desktop row out of a host's detail into the room.
6. The opt-in search setting.

**Phase 5 spike, done as far as it can go unattended (22:10; `tasks/2026-10/2026-10-13_file-provider-spike.md`):**
- A macOS File Provider extension (`GlassPowerToolsFiles`) links the SSH stack (31 MB) and signs with the Keychain
  group through the team profile. Pinned-only trust and SFTP reading already exist.
- **The owner's call:** register one test-VM domain with him present, to prove it at run time, then decide on
  read-only browsing per machine.
- The target is inert (no domain) and embedded in Mac builds. Nothing from the spike has been installed.

**Phase 5 (original plan):** a spike, read-only. Present a machine's SFTP home as a location in the Finder and Files
sidebars with an `NSFileProviderReplicatedExtension` (macOS 11, iOS 16, visionOS 1; a visionOS App Store block
is reported, forum 802442).
- **Measure first:** can a sandboxed File Provider extension reach the SSH stack and the Keychain access group,
  and enumerate one folder?
- **Hard questions:** credentials in the extension (unavoidable here); host trust cannot be prompted inside the
  extension, so only already-pinned keys are accepted; sync semantics.
- **Deliver:** a written spike note with measurements and a recommendation, and a Mac-only proof of concept
  behind a debug flag if it works. Nothing is shipped as working until the owner has seen it.

**Standing:**
- "Go with your recommendations, commit each piece as it lands"; install Mac builds when ready.
- Build and install with `$SP/build-install-4NN.zsh` (copy the last one with `sed`).
- Prove each test fails without its fix; compare `tmux list-sessions` md5 before and after terminal tests.
- Rule 61: never write the owner's machine or tab names.
- `$SP` = the session scratchpad.

## 2026-10-13 (~16:15) — where things stand

**State:** **0.4.402 on the Mac, Vision Pro and iPhone** (14:05); no new crash reports; working tree clean;
everything committed, nothing pushed. The day's record, with every commit and its evidence, is
`tasks/2026-10/2026-10-13_owner-testing-day.md`. Decisions: D24 amended (the library keeps UIKit's sidebar toggle
on iPhone and iPad), D69 (tunnels keep their own SSH connections), D70 (a connection belongs to its controller,
never to a view's task), D71 (the app's own Light, Dark or System).

**Authorization in force today:** "go with your recommendations, commit each piece as it lands"; Mac builds
installed when ready unless the owner says he is working (he accepted every install today); iPhone and Vision Pro
installed with them to keep one build everywhere.

**Confirmed by the owner today:**
- 0.4.402: the lighter Show All Windows blur, Settings ▸ Appearance ▸ System/Light/Dark and the palette in the
  windows' glass: "Yeah, this looks good."
- Square SSH panes where they fill the tab (0.4.399).
- "+" ▸ New Terminal on connects (0.4.400: "it works"). It had failed twice with a `CancellationError`, because the
  connection ran in a view's task: first the placeholder's, then the pane's. D70 records the rule.

**Built today, not yet confirmed on a device:**
- Headset: held delete and arrows repeat; pinch and hold, then drag, selects.
- Desktops on phones and iPad: the system's unavailable view; sessions in place on phones; an iPad window's bar
  and Close.
- Show All Windows across every kind of window, with Blur previews. The toggle sat on the terminal's Connections
  page, where the owner could not find it; it moved to Settings ▸ Appearance ▸ Show All Windows at his word (0.4.401).
  He loved the blur but found it too strong; it went from 5 to 1.5 pt, so lines show and letters do not (0.4.402).
- **App appearance (D71, 0.4.402):** Settings ▸ Appearance ▸ System, Light or Dark, on the Mac, iPhone and iPad.
  The command palette now has the windows' glass and no white list.
- One Command Palette.
- The Quick Look crash fix.
- Database connect errors: the shared Local Network rule; PostgreSQL in the server's words.

**Waiting on the owner:**
- B-X27: the protection class for files written while the Mac may be locked. Recommended complete-unless-open
  for recordings and downloads.
- Unfold the Duo simulator for the tour re-run (content margin; the unfolded-window and "N Views Open" items).
- B-X10/B-X11: a design call.
- B-X4: Mac drag-select in tmux history.
- Headset input to try on the device.
- B-V4 two-device run; B-R1–R7; B-Q28.
- A desktop's clipboard: Share clipboard is off by default per Desktop service, as he was told.

**Next (the owner, 16:10): system integration** — "Let's get a finder integration going … they should be available on
all of the platforms that support them. App intents, all of the modern stuff … Be sure visionOS is well represented!"
(his screenshot: Finder's Services submenu with other apps' New Tab/Window Here and Open in). Plan:
`tasks/2026-10/2026-10-13_system-integration-plan.md`. **Approved (D72): "Do all of the things."**
- **Phase 1 done, 0.4.403 on all three (16:52):**
  - Entities for machines, services and workgroups, read from the widget snapshot.
  - Ten intents and seven App Shortcuts; the built metadata was checked.
  - `GlassWindowOpener`, which every kind of window registers. Requests used to run only from the Connections
    window, so a widget's Connect waited with only terminal windows open.
  - A configurable Machine widget.
  - Not yet seen by the owner.
- **Phase 2 (the Finder) built, 0.4.404:**
  - Services (Tab Here, Window Here, Open in), declared as Ghostty, iTerm2 and CotEditor declare theirs.
  - Open With a folder or a `.command` file, a drop on the Dock icon, and the Dock menu.
  - `ssh://` links: a saved machine connects; another fills in the new-server form.
  - A Finder Sync toolbar button and a Quick Action, as two new macOS extension targets
    (`GlassPowerToolsFinder`, `GlassPowerToolsQuickActions`). They hand off through `GlassExternalRequests`.
  - The owner's report "Open with opens a new connections window" is fixed: the Mac takes opened URLs in its
    app delegate.
  - **To verify on the owner's Mac:**
    - Services show without being switched on.
    - The toolbar button after it is switched on.
    - The Quick Action.
    - A sandboxed extension waking the app.
  - **Release script:** it must sign the two new extensions with Developer ID (B-R2).
- **Phase 3 built (0.4.405–0.4.406):**
  - Send Files to a Machine, a Shortcuts action, so it reaches the share sheet through a shortcut. It uses the
    W14 never-replace upload and a shared `openSFTPConnection`. Not yet sent to a real machine.
  - Drag a terminal or desktop out of a host's detail into its own window: Vision Pro (in the room) and iPad
    (desktops). A dragged `NSUserActivity` is claimed with `handlesExternalEvents`; a headset terminal reserves a
    workgroup.
  - Handoff for the terminal, database or desktop in front. The activity carries only the endpoint, and the Mac
    takes it in the app delegate.
  - **Share extension, the Mac only (the owner chose "1 mac only"), 0.4.407:** Share ▸ Send to a Machine. The
    extension copies the files into the App Group and opens the app, which sends them and shows an alert. No
    credentials ever enter the extension.
  - **Handoff fixed (0.4.407).** The owner, continuing an iPhone terminal on the Mac: "it opened a new terminal
    window, with tmux, in my home directory … left a detached tmux session in Active". Now the activity names
    the tmux session. The receiving device brings forward the tab showing that session, even a background tab,
    or attaches to it by name, never a new session. The owner's leftover detached session is his to End in
    Active.
  - **Handoff of this Mac's own session (0.4.409).** The owner, on 0.4.407: "It found the right tmux session,
    but created a new window and tab when the tab with that session was already open". The phone was SSH'd into
    this Mac; the log showed a new SSH route at the hand-off. Now, when the machine named is this Mac (a pinned
    host key matches this Mac's own, via `SSHHostKeyIdentity` in GlasSecretStore, shared with the editor), its
    local tab comes forward, or a local terminal attaches. This relies on the iPhone's pin of the Mac's key
    having synced by iCloud Keychain; without it, it falls back to SSH.
  - **A second Quick Look crash (0.4.406, 18:47), fixed in 0.4.408:** SwiftUI's dismantle closed a `QLPreviewView`
    that had already closed itself on leaving its window, and Quick Look aborted on the second close.
    Reproduced in a separate process: both teardown orders abort by default and survive with
    `shouldCloseWithWindow = false`, which is now set.
- **Phase 4 built (0.4.406):**
  - Controls on the Mac 26, iPhone and iPad: Open Terminal on a chosen machine, Active Connections, and New
    Terminal Window on the Mac.
  - Machines and workgroups in search, **off until Settings ▸ Privacy ▸ Show Machines in Search**.
  - "What's open in Glass Power Tools?" answered in place with a card.
- **Phase 5 next:** a spike of the File Provider (machines in the Finder and Files sidebars), read-only first.
  Then the owner's devices check all of the above.

**Then, for an agent:** tier 3 from the inventory's section 0: B-X2 with B-Q11, B-X6 with B-F32, B-X7, and
B-X22's second half. Also the database's own `databaseSidebarChrome()`, which still removes the toggle off the
Mac (D24's amendment).

**Rule 61:** the messages of 998a225 and 1da944b quote two of the owner's names. They are left under his earlier
ruling (no history rewrite for messages); files were neutralised. Never quote his tab, host or machine names in
code, notes or messages: use "an SSH tab of the owner's" or "a desktop".

## 2026-10-12 (late) — before the second compaction: the iPhone Duo on its simulator

**Installed: 0.4.391 on Mac, iPhone and Vision Pro** (with the swift-nio-ssh CVE fix). Committed since, not yet
built for devices: swift-log 1.16.1 / swift-nio 2.104.0, the fold-aware window gate, the alignment work below. HEAD =
this notes commit; nothing pushed. (Corrected 2026-10-13: the README space and `testArrowKeysReachTheTerminal` were
not the owner's — the test was an agent's probe, 2026-10-11 — and both were discarded at his word.)

- **Duo simulator works here:** iOS 27.1 runtime downloaded (`xcodebuild -downloadPlatform iOS -buildVersion 27.1`);
  Xcode 27.2 beta's own runtime cannot run a Duo. Simulator **"Duo probe"** (`828A54FB-…`, iOS 27.1); Device Hub's pose
  buttons (folded / half / open, along the bottom) appeared after the owner updated Components. `XCUIScreen.main` is the
  *outer* display — capture `app.windows.firstMatch.screenshot()` (it comes out rotated: rotate −90°).
- **Measured on it:** a Duo reports `supportsMultipleScenes` yes + phone idiom, folded and unfolded; folded (466 pt,
  compact) a scene request *succeeds* and covers the library with no way back but the switcher → gate = scenes AND (not a
  phone OR regular width) (fac5ead, rule 43). Unfolded is regular width (two columns).
- **Alignment (owner: "fix the header and content alignments across the app for Duo", then chose the large-title
  line):** Your Library raised to All Connections' line (132007c); detail columns via `glassDetailColumnTitle`
  (GlassConnectionUI; host detail uses it; iOS 27 puts detail titles in the toolbar row and `.toolbar(removing: .title)`
  does not remove it, so the modifier owns the navigation title). **Unverified:** the 12-pt content margin (needs an
  unfolded run). Other detail panels (Workgroups, SSH Keys, Collections, Active) not yet given the modifier.
- **Done after the compaction — Active's empty detail** (owner: "Terminal > [machines with terminals], Database >
  […]"): the Mac, an iPad in landscape and the headset all showed the same "Nothing Is Open". Now the detail page lists
  the library's machines under Terminal, Database, Desktop (setup tab order); a row connects that service; on a compact
  stack the same sections follow "Nothing Is Open" in the list (`GlassActiveLauncher.swift`, `glassLibraryIsStacked` —
  an iPad's list column is compact in landscape too, so the width class could not decide). Seen on the folded Duo and an
  iPad Pro 11-inch landscape; the Mac not yet on screen (comes with 0.4.392).
- **Seen on the Duo, to fix:** ~~two "Tools" buttons in a folded terminal~~ and ~~the bottom bar white under a black
  terminal~~ — fixed 2026-10-13 (the keyboard accessory reports itself on screen; the terminal paints under it; seen on
  the Duo). Still open: unfolded, a connection opened as its own window that took the screen (needs the unfolded Duo);
  folded, the system's "N Views Open" chip covers the start of the library's large title — it is iOS's own chrome (not
  in our code; nothing published about it): compare an Apple app with several windows on the Duo before changing ours.
- **0.4.392 (2026-10-13 ~00:00):** built for all three from a53f2e3 (the Duo work, Active's machines, the terminal
  fix, the workgroup titles); **Mac installed**; iPhone and Vision Pro were locked, and a retry loop in the session
  scratchpad installs each when it unlocks. The tree-sitter match limit landed after this build: it goes in the next.
- **Scratch and Windows 11 are in the Duo probe's library** (added by a temporary UI test, not committed). How to reach
  both machines is in the agent memory runbook (`test-machines-runbook`): Parallels VMs; Windows account `gptrdp`,
  password reset per need into a 0700 file, never printed; tunnels on port 2223 (Citadel's tests bound 2222 until 2026-10-24; they take a free port now).
- **Temporary UI tests** (tour + demo) live only in the scratchpad (`GlassTerminalUITests.tour.swift`) — swap in to
  run, restore after, never commit. (The "owner-backup" copy beside it held an agent's probe, discarded 2026-10-13.)
- **Done 2026-10-13:** workgroup details use `glassDetailColumnTitle` (host, keys, projects already had it through
  `GlassLibraryDetail`); tier 3's tree-sitter overflow — the highlight cursor's match limit, not vendoring.
- **Next:** unfold the Duo and re-run the tour (content margin; host detail, Active, Settings, Workgroups) — the owner
  was asked to unfold it; the two Duo items left above; tier 3 from B-X5 (shared SSH connection loss).

## 2026-10-12 — end of the session (before a compaction)

**Installed: 0.4.391 on Mac, iPhone and Vision Pro** (with the CVE fix; the Mac at the owner's word, 20:32). 0.4.391
predates the swift-log/nio bump; the next build carries it. Nothing pushed. (A one-space README edit and an
uncommitted agent probe, `testArrowKeysReachTheTerminal`, were wrongly called the owner's here; both discarded at
his word, 2026-10-13.) **Next: the owner brings a new list after the compaction.**

Shipped today, each committed with its evidence (task notes: `2026-10-12_tmux-under-launchd.md`,
`2026-10-12_widgets-machines-and-active.md`):
- **D66, local tmux in a background Glass Power Tools process.** A Force Quit of an app run from a pane ended every
  local terminal: the panes shared a resource coalition whose app had quit (reproduced with a probe and the owner's
  Dock clicks). launchd now runs the app's own executable as `--tmux-host`, which starts tmux, so panes keep the app's
  privacy permissions; `exit-empty` is turned on so tmux and the host end with the last session; Settings ▸ Terminal ▸
  tmux shows it and can end it. **The owner's own server (started 00:44) predates D66** and keeps running as before
  until it ends (a reboot, or End All Local Terminals).
- **Rule 63 leak fixed (8ce39c3):** test windows' panes attached with this Mac's tmux and made six sessions on the
  owner's server. Every tmux call now goes through `MacLocalTmux.server`; stand-ins name an inert tmux.
- **D67, Basic terminals:** any terminal can be opened outside tmux (File ▸ New Basic Terminal Tab ⌃⌘T; "+" ▸ New
  Terminal, New Basic Terminal, New Terminal on ▸ every host by machine name; Connect Saved Host's "Open without
  tmux"; Basic Terminal beside Files on a host on every device; palette). The local tmux toggle moved to Settings ▸
  Terminal ▸ tmux.
- **D68, widgets:** Machines and Active on iPhone/iPad, Vision Pro and now the Mac, from a snapshot the app writes,
  taps as App Intents. On the Mac the snapshot is in a team-prefixed App Group (the wildcard-signed extension could not
  be given `group.sh.glas.shared`). The owner sees correct counts on the Mac; iPhone and headset not yet reported.
- **Editor:** a project's SFTP connection reopens itself when dropped (fc7653e; live test kills a real connection);
  Wrap Long Lines off works on iPhone/iPad/Vision Pro (8b444a9; simulator tests in `GlassEditorUIKitTests`).
- **iPhone:** tapping a workgroup opens its detail (276117e).
- **The busy tab's light:** the activity wave became a soft cloud of light sweeping the row (d45529e, the owner's
  choices at each step).
- Overnight (before the session's first compaction): arrow keys as priority commands, the desktop Keys menu, arrow pad
  and iPhone keyboard bar, the thinned desktop toolbar, push pacing, High Performance mode (D65).

**Open:** D46 pinch gestures (asked "Shall I build it?", unanswered); High Performance tried with a real Mac; the W39
orb on the headset; Bonjour availability (owner's call); widgets placed and tapped on iPhone and Vision Pro; the next
Mac release must sign the widget with Developer ID (see `Tools/Release/release-mac.sh`). **Rule 61:** the messages of
fc7653e, 47b7df8 and 107f1be quote the owner's machine and host names (the code and tests were neutralised). The owner:
leave them, no history rewrite for them, rule 61 unchanged — "just keep moving forward". No IP address of his is in
any file or commit message (scanned 2026-10-12). **Docs (2908a18, the site commit
after it):** release script checks the Mac widget before notarizing (never run; the Developer ID export may need a
profile for `<bundle id>.widgets`); BUILDING.md and SECURITY.md current; site and help current, three stale desktop
claims corrected. **Done after the compaction (the owner's first ask):** the VNC setup warning follows the user name (262ba7a): with a
Mac user name it says a Mac is encrypted after sign-in and other servers protect only the password; without one it
keeps the orange warning and names adding the Mac's user name as the fix. Help page `desktop-add-service.md` matches.
**Then the backlog inventory** (`tasks/2026-10/2026-10-12_backlog-inventory.md`): every open item, with IDs, including
the original apps' lists that never came forward. **Its section 0 is the order of importance** (the owner asked for
it): tier 1 protects machines and data (B-X1 FIFO/huge local reads on the main actor, B-X9 save race, B-X21 Citadel
writer, B-X3 key substitution, B-X14 silent record loss, B-X8 regex hang); tier 2 is dated or release-gating (B-F44
iPhone Duo 10-23, B-H9 dependency failures, B-X25 sleep/wake, stale docs, B-V4 two-device acceptance). Work from it.
**Tier 1 done** (the owner: "knock out all of 1"): B-X1 e56a57f, B-X9 b90327f, B-X21 f2c1950 (Citadel C12), B-X3
9d4fc68, B-X14 77e5523, B-X8 aaf3799, B-X23 (all three devices on 0.4.390). Each test was shown failing without its
fix. B-X1's "FIFO hangs" was wrong (Foundation refuses at once, as "no permission"); B-X3 was worse than listed (a key
not yet synced was swapped too).
**Tier 2 local work done** (`tasks/2026-10/2026-10-12_backlog-tier-2.md`): CVE-2026-43798 in swift-nio-ssh fixed first
(2ddc207, critical, found by the advisory scan); B-X25 wake (fd729b1), B-F44 Duo (aa06f51), B-H1–H4 docs (2aed1f7),
DOMPurify record (b29917a), swift-log/nio taken and the full suite passing (B-H9, B-T5). **Waiting on the owner:**
B-V4 two-device run (checklist in the note), B-T8's device QA, B-R7 a lawyer, B-Q28 SwiftTerm v1.99 (recommend stay on
1.20), the release path B-R1–B-R6, and the Mac install. **Next after that: tier 3**, with the tree-sitter overflow crash
added (vendor 0.25.10 with the fix backported; no SwiftTreeSitter release reaches 0.26).

## 2026-10-11 (late night) — High Performance built; quality-switch crash fixed

**Installed: 0.4.367 on Mac, Vision Pro and iPhone** (19:58–20:05; headset and iPhone were locked, not launched).
Since 93d5f88: High Performance mode (6211b12, f53eb38, 963d0de, 02453cc, fabb375, c2ed00c — D65), the Quality-change
decode crash on the hotspot (1f2a01c). **Next:** owner tries High Performance on the headset (Desktop window settings ▸
Mac Screen Sharing ▸ High Performance, then reconnect) with the Mac at hand; first pull the headset log and read
`event=hp-decoder-check`; then the `hp-*` / `media-*` lines of a session. Then: live resize of the virtual display,
two virtual displays, the W39 orb check on the headset, scroll/clipboard check.

## 2026-10-11 (night) — after the compaction

**Installed: Mac 0.4.364; Vision Pro + iPhone still 0.4.361** (off-network all evening; install 0.4.364 when `devicectl`
shows them, then verify the W39 orb). Since d495e42: **8b9f39d** Automatic quality watches lateness (slow updates, TCP
queueing over base RTT; a Mac's Automatic stops at Balanced; W36 scale refusal only for the Mac's own ending, 10 min);
**e5912f5** availability dots skip connected services and probe VNC every 10 min (a probe launches the Mac's
screensharingd + agent for 15 s). Details in the screen-sharing task note. Next: devices → install + orb + headset log
(look for `event=automatic`, `roundTripMs`, `queuedMs`, `server-scale`); then High Performance mode behind a switch
(probe first); owner to try Automatic on the hotspot and scroll/clipboard on the Mac.

## 2026-10-11 (evening) — where things stand

**HEAD = this notes commit (after 7fc7be3). Installed: 0.4.362 on the Mac; 0.4.361 on Vision Pro and iPhone** (they were
off-network for 0.4.362 — install it when reachable). Full story: `tasks/2026-10/2026-10-11_apple-screen-sharing-protocol.md`.
- **Screen sharing speaks Apple's revision (003.889)** on account connections to a Mac: record layer (encrypted after
  sign-in — 3.8 never was), arming `AutoFrameBufferUpdate` at 0 after each layout (pictures come only by pushes on 889;
  33,333 starved/blackened display 2), ViewerInfo required (without it the Mac hangs), Apple pointer shapes, pointer
  echoes ignored within 1 s of a local move, scroll by distance (0x17), clipboard via Apple pasteboard (0x15/0x0b/0x1f),
  3.8 fallback if the prelude fails. Per-display connections off (a Mac serves one scale at a time); a scaled Mac is
  asked for the whole framebuffer (region requests broke its scaled readback). Fast native ZRLE path; renderer uploads
  only its window's region on new frames. A Mac never reports its own mouse to a controlling viewer (PointerPos −232
  tried; matches codevisor/Jump/Splashtop).
- **Orb (W39, c23a6b6):** the Connections window becomes its orb in place (pushWindow broke after force-quit). UI 9/9 on
  simulator; NOT yet on the headset. If the orb jumps when it comes forward, drop the openWindow in `becomeOrb`.
- **Hotspot test (owner in his car, 380/52):** Balanced at full Retina = 64–74 Mbit/s from the Mac, seconds of lag
  (cellular queueing + the Mac reads input only between pushes). Data Saver (16-bit) "much more responsive"; Lowest
  "somewhat useful". No SetServerScaling was sent all session — probably `scalingRefusals` from a test session.
- **Next:** (1) install 0.4.362, verify orb; pull the headset log (server-scale-refused? flow on the hotspot);
  (2) latency-aware Automatic quality; make the W36 scale refusal less blunt; (3) Service Availability probe: skip hosts
  with a live session, lighter check for a Mac's 5900 (each connect starts screensharingd + agent, once a minute all day);
  (4) High Performance mode (HEVC media stream, virtual displays, AAC-ELD) from remotex `vnc_apple_media.rs` (clone in
  the scratchpad `ext/remotex`), behind a switch, probe first; (5) owner to verify scroll and clipboard with the Mac.
  Older open items: drag-select past the screen in tmux (Select All takes history, ec226f9); light/dark theme pair;
  title capsule sizes; SSH new tabs in the remote folder (the test VM only).

## 2026-10-11 (midday) — where things stand

**HEAD = latest notes commit after 5651ae3. Installed: 0.4.350 on Mac, Vision Pro and iPhone.** Two-display screen sharing
works (D61); W38 (D64) adds Retina at 1x / Keep Display Proportions / pointer. **Open bug, top priority:** on the headset
the main connection fails 0.9 s after SetServerScaling 0.5 with "The ZRLE rectangle has trailing data" (log via
VNCDiagnostics, fetched with devicectl — see the task note); the failure then wrongly disables the Apple layout. Then:
drag-select can't reach tmux history in Mac local terminals; the Mac sends no cursor messages to our RFB 3.8 client
(pointer likely drawn into the picture); open questions (light/dark theme pair, title capsule sizes, SSH new tabs in
the remote folder). Probe outputs/logs live only in the scratchpad (`.gitignore` covers Tests/LiveDesktop/*.txt,
*.logarchive).

## 2026-10-11 (morning) — where things stand

**HEAD 606c174+notes.** Installed: **0.4.349 on Mac, Vision Pro and iPhone** (11:45). Since the evening: W34 orb fix (a display
window's ⚡ opened a second Connections window), W35 appearance audit (D63 proposed: no colorScheme light mode on Vision
Pro), UI-test isolation (`GlassUITestRun`), right-click Copy fixed (NSObject `perform(_:)` collision), probe with a
hidden password prompt, W36 Apple display layout (1101+1105) — **owner: "Dual screen works!!!"**, W37 new local terminals
start in the current folder, W38 Retina at 1x / Keep Display Proportions / the Mac's pointer (D64).
**Waiting on the owner:** `Tests/LiveDesktop/.build/release/GlassVNCProbe 127.0.0.1 5900 <user> - --retina-1x
--second-session --cursor 20`, then `--display <retina id> --retina-1x --pointer-check`.
**Open questions for him:** a light/dark terminal theme pair (D63 plan item 1); title capsule sizes (terminal ≈29 pt vs
desktop ≈37 pt); SSH new tabs in the remote folder (testable on the test VM).

## 2026-10-10 (evening) — where things stand

**Committed today, after the 0.4.336 install:** 6eafdfd (D59, Vision Pro terminal fully clear: plain window drawing
Apple's glass at its Glass), c981da3 (W26, combine one-terminal windows: Move Tab To in the tools menu, draggable title),
aa9f9fe (W27, This Window: ↺ beside changed settings, Opacity/Glass/Material, one sheet), 3c3661d (W28/D60, shared
window glass; remote desktop fully clear; split-view windows paint only their content), f213d4a (W29, Connections idle
orb with the Active count), 928baaa (one Connections window on visionOS), ed8f09e (tunnel-hop test coin toss fixed),
2b4f75f (W30/D61, a window per remote display, region-limited fetching, Quality and the Connection page).
**Installed:** iPhone and Vision Pro 0.4.336; Mac 0.4.329. The owner is away from the devices (remote); install the
current HEAD on both when reachable, the Mac at his word.
**Validation limits:** the Mac's screen was locked for the last three commits: every touched suite passes except the Mac
title-bar layout test (`workspaceUsesNativeTitle`), which fails the same way on pre-merge code while locked — rerun
unlocked. W30 is unverified against a real Mac; his checklist is in the task note (2026-10-08 plan note, W30 entry).
**Owner's open choices:** database split view vs own glass (`DatabaseSpatialLayout.ownGlass`); desktop canvas corners
rounded vs square; desktop default Glass 25% vs 100%; the no-split treatment for Connections/editor/Files.

## 2026-10-09 — where things stand

**Installed:** Mac **0.4.326** (2026-10-09 23:43: everything through W15; 4 windows reopened, 16/16 sessions, no
crash). Before that 0.4.320 (13:10: closed-window crash fix, Active count at launch, terminal right-click menu). Earlier: all three on 0.4.328 (00:08) (a28dc68: Active
names a Connect workgroup's row by its terminal; 54a66d5: Active asks nothing until the library has loaded; d5b7d2f:
Open Folder Here opens the shell's folder in Files, not home; 1c7c65c: Open in Editor on the folder button's pinch and
hold and in the tools menu). The Mac has none of these since 0.4.320 (its 0.4.322 is
built in `$SP/dd-mac`), to install at the owner's word (he was working).
W15 merged (`6394fc6`, D55): tab groups back after a relaunch on Vision Pro, iPad and iPhone; tabs move between
Vision Pro windows by dragging grid cards or Move Tab To ▸. ef88118: a terminal's selection lasts through output.
W17 merged (`f70da14`): the editor on Vision Pro — its toolbar (was on the split view, which visionOS does not
draw), Markdown preview reachable, Projects + ▸ New Document / Open…, rule 64 deferrals for the editor view and SQL focus.
W16 merged (`02711b3`): visionOS `.plain` windows paint in the window shape (46 pt; 24 pt inset card,
`GlassWindowShape`); Files names its folder in the system window title with an ancestors menu. W20 merged (`d274577`, D57): a terminal window owns its look; local tab gear opens Terminal Settings.
**iPhone and Vision Pro on 0.4.336** (W22–W25 per-window settings for terminal, editor, database and desktop windows;
Apple's window back with nested corners), Mac on 0.4.329. **Next round, first: full transparency on visionOS
terminals was lost with Apple's default window (cfd5094) — see the task note's last entry.**
**All three on 0.4.329** (2026-10-10 09:36: W18 settings sync, W19 Mac names, W20 window look, W21 SSH limits). Mac:
4 windows reopened, 16/16 sessions, no crash; no settings-sync failure logged after relaunch (first time since 09-27);
pool log lines (`sh.glas`/`ssh`) present.
**Owner (2026-10-10 ~00:35): "install all three when W21 lands"** — Mac, iPhone and Vision Pro, one build with W18 + W21.
W18 merged (`6293e69`, D56): settings sync was blocked since 09-27 by a duplicate built-in theme when combining with
an older writer's copy; fixed. The first launch with it applies iCloud's frozen terminal preferences once more. W19 merged (`1e80498`): Mac tabs follow names given elsewhere; Mac SSH tabs in tmux show the program title.
W16 (agent `w16-vision-framing`): dark square corners on visionOS `.plain` windows (Files first) and the Files
window's header to match the Mac's modern one. W17 (agent `w17-vision-editor`): the editor fully working on visionOS.
W15 (agent `w15-vision-windows`, worktree): Vision Pro/iPad tab groups back on relaunch; moving tabs between windows
on Vision Pro by drag and drop in the grid view (owner's idea), with Move to New Window / Move to ▸ menus as fallback.
The Mac reopened its 4 listed windows once (`Reopen: 4 listed … 4 reopening`; later asks "already taken"), 15 of 15
tmux sessions attached, no crash. Places were not yet recorded by the 0.4.317 that quit, so positions come back from
the next quit on. Everything committed; nothing pushed. Current task note:
`tasks/2026-10/2026-10-08_find-tabs-tmux-workgroups-editor-plan.md` (W1–W14; backlog at its end).

Earlier, 2026-10-08: Mac 0.4.308, iPhone and Vision Pro 0.4.305.
**The owner works in Claude Code inside a local tmux tab in the app** (`glass-1`): a Mac install no
longer ends the session, and the app reopens tmux windows after a quit. **Standing permission: install
Mac builds as soon as they are built** (detached installer); iPhone and Vision Pro on the owner's word.

Built and committed 2026-10-07 → 08 (task note `tasks/2026-10/2026-10-07_terminal-tabs-and-local-tmux.md`):
- Library rows keep one height in every list; Workgroups use the shared row.
- Mac tabs: named after what runs in them (program title, else a folder other than home, else the
  workgroup, the tmux session as Active shows it, or the shell); rename by double-click, Return, the
  menu or the window title; an activity wave; Finder drops type escaped paths; **drag tabs between
  windows** (drop anywhere on the window; a window whose last tab leaves closes) or within one to
  reorder.
- **D47 local terminals in tmux:** a Mac setting; tabs reattach after a quit or install; closing
  detaches; Active lists This Mac's sessions (open, take over, end); scrolling scrolls tmux's history.
- **D48 SwiftTerm 1.20** (answers XTVERSION, so Claude Code draws in whole frames) and a weekly
  dependency check (`Tools/Packages/check-updates.py`, LaunchAgent). xcodebuild needs
  `-skipPackagePluginValidation`.
- Local shells get the Mac's environment and `TERM_PROGRAM=GlassPowerTools`.
- Scrolling in tmux over SSH on every device (Mac scroll events; a pan on iPhone, iPad and Vision Pro).
- A new SSH terminal never joins a running tmux session by guess (list retried; unlisted names high).
- Vision Pro: the Connections window is a value-keyed window group (a saved-session pair made every
  launch fatal).
- **D49 favourites** and **D51 workgroups** sync across devices.
- Help and the site describe all of it.

Earlier in October, each in `tasks/2026-10/README.md`: D44 tmux on servers and Active's running
sessions, desktop passwords kept through merges, connected dots, iPhone landscape, D45 a database
through another machine, RDP bandwidth reports, the bolt on the right, trackpad scrolling on desktops.

**In progress (2026-10-08, owner's go: recommendations taken, commit each piece as it lands, do not relaunch or install the Mac app until the owner says — it is in use):** eight reports — terminal find, the local
folder button, "+" opening a blank panel, Connect always new, workgroups and tmux, a second editor,
⌘O for folders, a dragged tab copying its tmux session. Plan, root causes, five parallel workstreams,
and decisions: `tasks/2026-10/2026-10-08_find-tabs-tmux-workgroups-editor-plan.md`. Found on the way:
D51's `modifiedAt` is never saved (`Models.swift:2338`); tmux runs without a UTF-8 locale, which turns its listings into "no sessions" (the folder button opening Home, Connect joining `glass-1`, an empty This Mac in Active). Owner's answers and the revised plan are in the note.

**Open, owner's call:**
- **Vision Pro SwiftUI layout crash** while a terminal shows this Mac's tmux session running Claude
  Code (Release builds only; an ASan debug build did not crash in 20+ minutes; xrOS 27.2 beta).
- **Active on the headset does not list the Mac until connected**, and **why a new SSH terminal
  dropped into `glass-1`**: cause found on 2026-10-08. tmux run without a UTF-8 locale (SSH exec on
  a macOS host, and the Mac app itself) prints its listing's tabs as `_`, and the listing reads that
  as "no sessions". Fix planned as W0 in the 2026-10-08 plan note.
- **D50 (Proposed):** reach This Mac's terminals from other devices — needs the owner's OK to add a
  key to `~/.ssh/authorized_keys`.
- **D46 (Proposed): palm-up pinch-drag = scroll, pinch-and-hold = right-click on Vision Pro.**
  Measured: palm direction is the pinch pose's `up` (right hand) / `−up` (left), z toward the viewer;
  away ≈ −0.8, toward +0.68 (right) / +0.40 (left); threshold +0.2. The pose comes only from a SwiftUI
  `SpatialEventGesture`, which takes all input and carries no mouse buttons, so the trackpad's
  two-finger right-click would be lost. Proposed fix: switch between a hands mode and a trackpad
  mode on what is in use. Pending: does trackpad hover still reach UIKit while the gesture is on?
- The slow production query (100 rows, 9.5 s): our tunnel and MySQL path measured fast on the test VM
  (50 MB of rows in 0.2 s); the owner was given two queries to split data volume from the server.
- Vision Pro tab bars expanding together across windows; release steps (Sparkle key, Developer ID
  profile, site deploy, scrub, history rewrite and first push — owner's word only).

**Headset connection:** it was unreachable for days because a full-tunnel VPN on the Mac blocked local
network discovery; once LAN access was allowed it appeared. Installing over a running app on the
headset does not restart it — relaunch with `devicectl device process launch --terminate-existing`.

## Paused 2026-09-28 (evening) — where to pick up

All work below is committed locally (nothing pushed). Mac 0.4.266, iPhone 0.4.249, Vision Pro 0.4.254
(the headset was unreachable; its next build must be cut fresh — 0.4.264 predates Mac glass).
Detail: `tasks/2026-09/2026-09-27_glassdt-parity-audit.md` (desktop parity, sync repairs, list sweep).

**Next, in the owner's order when they return:**
1. **visionOS unwind, pass 2** — **approved (D40), narrowed 2026-09-28:** all window transparency stays; only list formats and non-Glass custom chrome change; database: only the results tool bar (in progress: icon buttons + More menu). Owner's direction (2026-09-28):
   *leave it to Apple to define what spatial is best.* The list rows are done (`glassSpatialList`,
   `glassSpatialListRow`; rows never add gaze highlight or padding). Still ours: `GlassSpatialMetrics`
   type/size scale (24 uses), custom window frames (`GlassNativeWindowFrame`, `GlassCanvasBackdrop`,
   `GlassLayeredWindow`/`Panel`, 8 `.windowStyle(.plain)` scenes), 4 hand-built ornaments, 7 custom
   glass backgrounds, the split Connect capsule. Keep: terminal/desktop transparency and the desktop's
   colour key, and the desktop control bar. Proposed order: library window first, judged on the headset.
2. **Stats in the empty library detail** (total machines, services per machine, connection timeline,
   availability) and **status dots as an option** — **approved (D41): counts + timeline from
   on-device history; dots a setting, off by default, TCP connect only.**
3. **Richer clipboard** — **approved (D42), in order:** RDP text/rich text/images, RDP files,
   Files (SFTP) ⌘C/⌘V and drag with Finder, VNC Extended Clipboard.
4. Desktops in Active "a little wonky" — cause not yet described by the owner.

**2026-09-29 (Mac 0.4.253, committed):** database results bar as icon buttons + a More menu (not the
iPhone's pager); "Statement Completed" fills the pane so the pager stays at its foot; the Mac gutter's
offset is a view conversion (the SQL pane's "1" sat a line low); a sync request arriving mid-pass
waits for the pass; ⌘W → Discard on an editor's last document hides the window at once and closes it
once the sheet has gone — the owner confirmed it on the Mac. Flaky only in full-suite runs, not
investigated (terminal, outside the owner's scope): `macImportedThemeAndPortableAppearanceApplyAfterICloudMerge`,
`abandonedStartupCommandTicketExpires`; both pass alone.

**2026-09-29, headset round (Vision Pro 0.4.254):** the editor's panel has square corners; Files hides
its selection circles until Select… or a swipe (as on iOS); the library's iCloud row is plain text
with only the cloud as a button. **Open:** looking at one window's tab bar expanded the library's and
the database table's tab bars too (owner's capture). Nothing documented explains it (HIG says a tab
bar expands for its own window). Proposed, awaiting the owner's go: the database table's
Data/Structure/DDL/Indexes/Foreign Keys as a segmented control on visionOS, leaving the library as
the only tab bar; test with the windows apart to tell our setup from a visionOS bug. Also open: the
remote desktop is slow on the headset (connecting vs live session not yet described).

**2026-09-30:** D43 schema diagram built (task note `2026-09-30_schema-diagram.md`); one
Connections window on visionOS; every ⚡ opens Active; five help pages corrected; README and the
databases page list the diagram. Committed on the owner's word.

**Backlog run, 2026-09-30 (owner: "create a plan and build your list"):** all eleven items built and
committed — see `tasks/2026-09/2026-09-30_backlog-run.md` for each commit and its evidence. Owed: an
install on the Mac and headset, RDP autodetect against Windows, Open With from the Finder.

**After the run (owner on the Mac, 0.4.265–0.4.266):** Settings on the Mac sizes itself to its tabs
(Editor was lost in the toolbar's overflow); desktop glass (Opacity, Background Frost) now on the
Mac too — glassDT had it on the headset only. README and the desktops page list both, with adaptive
streaming.

**Before letting any device with an old install sync:** dry-run the Mac first
(`GLASS_SYNC_DRY_RUN=1`, see the audit note's sync sections).

## Open questions for the owner

- Delete the legacy `SFTPRemoteEditorView` sheet? (Recommended.)
- Behaviour and design findings from the help audit, not changed: the widget reads data the app no
  longer writes (fix or drop for 1.0?); local editor projects sync to devices that cannot open them;
  the Editor off the Mac has no Find, no way to close a lone document, no blank editor; the database settings page may be unreachable (the desktop's is fixed); the database "Rows per page" field does nothing; the terminal
  password, trusted host keys, imported-desktop mobility, Rows per page, the database settings page
  and the editor's Find/close were fixed on 2026-09-30.

## Working rules that matter right now

- Privacy (rule 61): no real machine names, addresses, device identifiers, hosting details or code
  names in tracked files.
- Every shortcut has one owner (D37, rule 60); read the running app's menu bar after changing one.
- Prove a test fails without its fix before trusting it.
- After `swift package update`, run `Tools/Packages/sync-xcode-pins.py`; `PackagePinAgreementTests`
  fails if Xcode's pins and the package's differ.
