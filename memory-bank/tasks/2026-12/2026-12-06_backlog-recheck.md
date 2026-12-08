# Backlog recheck against the code — 2026-12-06

- **Asked (the owner, 2026-12-06):** "That seems a little out of date. Please examine each finding against actual code
  and let's see how long the list is. We should consider using agent rooms to track this."
- **Method:** seven read-only agents, one slice each (decisions and release; defects; terminal features; database
  features; desktop, editor and shell features; checks, tests and housekeeping; everything opened since 2026-11-27),
  against the working tree: d073e035 plus the uncommitted 0.4.672–0.4.693. Claude re-read two or three findings per
  slice in the code; all held (marked ✓ below). Nothing built or run; what a device does was not checked.
- **This replaces the statuses in `../2026-11/2026-11-13_backlog-status.md`.** The order of importance is still
  section 0 of `../2026-10/2026-10-12_backlog-inventory.md`.
- **Tracking:** Agent Room already has a GlassPowerTools project: one task copied from activeContext on 2026-11-03,
  its scan "unreadable" since 2026-11-08. Cause (checked 2026-12-06): the scanner that feeds Agent Room counts a
  folder with a `memory-bank` as a project and looks no deeper; `<glass>/memory-bank` (the outside studies)
  was made on 2026-11-08, two minutes after the last good scan, so every repo under `<glass>` dropped out.
  Its own discovery, run read-only, finds only `<glass>`. Not fixed; the owner's call. Nothing written
  there; how to load this list is the owner's call.

## How long the list is

| Kind | Items | Notes |
|---|---|---|
| His decisions and actions | 34 | four likely close in one conversation (B-Q14, B-Q15, B-Q19, B-Q25) |
| His device, host or eyes | 22 | B-V1–B-V5 hold 52 unrecorded sub-checks |
| Defects ours to fix | 25 | about 19 small |
| Unfinished work ours to do | 23 | D113 phases 3–5, tests, CI, cleanup |
| Features not started or partly built | 50 | none of the database, desktop or SSH sign-in features moved since 10-12 |
| Unclear | 3 | |
| **Total** | **about 157** | the records also hold about 20 items that are done or gone (below) |

## Closed by this check (records still show them open)

- `configurations(ofKind:)` logs undecodable records (77e55235); only `configuration(_:for:)` (`GlassServiceStore.swift:60-63`) still uses a silent `try?`.
- The Mac local terminal scales (D75 gap) ✓ `MacLocalTerminalPaneView.swift:214-217` (ff46dcd3).
- The database Tunnel row names another machine's tunnel correctly (`DatabaseDetailView.swift:231,369-376`).
- B-Q2 superseded by D86/D91 (D50 still headed Proposed).
- B-F14 Tailscale: committed in ed1f37ca, released 0.4.665, seen against his tailnet in 0.4.663.
- Ghost windows: built as D118 (`GlassActiveLayout.swift:8-16`, `MacAppPresence.swift`).
- `LayoutItem` deployed to CloudKit production 2026-12-01 (his click, `2026-12-01_iphone-feedback.md` item 6).
- Active names windows as their devices do (`GlassActiveLayout.swift:189-198,230-233`).
- AppleScript built; only his first script's Automation prompt remains (nothing for us).
- Codex and Pi tool calls; Pi's one-string command fixed (uncommitted, `AgentTabsMCP.swift:281`).
- The keyboard approach after the scaling revert (the slide); the phone shrinking a shared tmux window to 108×4.
- A device reading the Mac's Open Windows file, Mac window names on a second device (his 0.4.680 screenshot).
- "Full screen only with a hardware keyboard": superseded by the laptop-pose rule he approved.
- 0.4.692 on the headset: superseded by 0.4.693 (watcher running).
- D66 in daily use (the launchd host on his Mac since 11-19); the Duo's unfolded tour (simulator, 10-18).
- The Duo simulator's lost first key: worked around in the test.

## His decisions and actions (34)

| Item | What | Evidence now |
|---|---|---|
| B-Q1 | D46 pinch gestures on headset desktops | **Decided and built later the same day** (0.4.695, his amendment: palm toward right-clicks, pinch-hold-drag drags, pinch-drag scrolls); his try on the headset owed (`2026-12-06_screen-sharing-scroll.md`) |
| B-Q4 | D63 light/dark on Vision Pro; Canvas Material shown there | `SettingsView.swift:957` |
| B-Q5 | Bonjour `_rfb._tcp` availability | nothing in code |
| B-Q6 | New SSH tab starts in the remote folder | `MacLocalTerminalStart.swift:102` |
| B-Q8 | Desktop corners; default Glass 25% | `DesktopWindowSettings.swift:198`; `DesktopSessionView.swift:185` |
| B-Q11 | Delete the legacy `SFTPRemoteEditorView` | fallback only (`SFTPBrowserView.swift:803,2887-2907`) |
| B-Q12 | Unopenable editor projects: hide or keep | `GlassEditorProjectsPanel.swift:253,274-293` |
| B-Q13 | Headset table sub-tabs: segmented control; Feedback | `TableDetailView.swift:243-262` |
| B-Q14 | "Desktops in Active wonky" | likely stale: Active rebuilt (D113, D118) |
| B-Q15 | "Settings not saved" on a new server | likely stale: never reproduced |
| B-Q16 | Restored SQL draft notice; audit PK values | `DatabaseWorkspaceView.swift:511-540` |
| B-Q17 | File ▸ Save beside Close | ✓ beside New on purpose: the only group that reaches the menu (`GlassShellFileCommands.swift:109-114`) |
| B-Q19 | "Paste Text" in the context menu | D103 made every paste plain text; may answer it |
| B-Q20 | D29 Uninstall… | Proposed, not approved; no code |
| B-Q21 | `.vnc` as its own service kind | now a production schema change (`HostProfile.swift:18-19`) |
| B-Q22 | RD Gateway (with B-F37) | `RDPFileImporter.swift:69,205` refuses |
| B-Q25 | SFTP ideas to make editing shine | never written down |
| B-Q26 | Absorbed packages' repositories | public, not archived, no redirect (with B-R8) |
| B-R7 | App Store submission; the lawyer's licensing answers | TestFlight through 665; no App Store version has a build |
| B-R8 | Archive the old repositories | not archived; glas.sh draft PR #36 open |
| B-R9 | Upstream contributions | nothing sent |
| Files extension | Keep the inert File Provider spike or remove it | ✓ embedded (`project.pbxproj:28,106`), in every Mac release; nothing calls `NSFileProviderManager` |
| B-X10 | Database breadcrumb follows previews | `DatabaseWorkspaceView.swift:108-110` |
| B-X27 | Protection class for files written while the Mac is locked | `SessionRecorder.swift:505`, `SFTPBrowserView.swift:4535`, `TerminalCommandHistory.swift:235` |
| Projects tab | Vision Pro library column shows 8 of 9 tabs | `GlassConnectionLibrary.swift:435-463` |
| Duo bars | Hide half open on its side without a keyboard? | `GlassAutoHidingBars.swift:72-74` |
| Duo handle | Page handle hides with the bars? | `GlassLibraryPages.swift:386-396` |
| Slide chips | Type-ahead chips over rows below the cursor's margin (D102) | `SwiftTermScale.swift:88-123` |
| Slide clock | Status bar clock white while slid | `TerminalWindowView.swift:1146` |
| B-F58 | Linux hosts and agent tabs on servers: order, trust | parked: "Apple ecosystem first" |
| Commit | Everything since d073e035 (136 files); a release above 0.4.693 | `git status` |
| Updates | Batch releases; Sparkle installing quietly on quit (asked 11-19) | `GlassShellUpdates.swift:45-70` |
| Sysdiagnose | Delete the Duo's sysdiagnose (personal data) | `<work>/duo-device-logs/` |
| Agents | An Agents window and status-line helper; Claude Code agent teams as our tabs | no code; both his call to build |

Clarifications inside features (his word decides scope): B-F15 "swipe" (carousel and tree switcher built);
B-F28 "run script" (Run All Statements exists, `Constants.swift:650` ✓); B-F30 "log viewer" (the Mutation Log
viewer exists); B-F46 Close Project (left out by design since 09-17); B-F52 "a more playful Active".

## His device, host or eyes (22)

B-Q7 title ornament sizes (headset); B-Q10 editor size and Opacity-0 colour (headset); 0.4.693 on the headset
(watcher waits for it); the Duo in hand (laptop pose, pages, book↔laptop turns with a session open); Device Hub's
hardware keyboard off so two deck tests run; a window closed on the Mac dropping off the Duo's Active; windows
following (D113 phase 2, built) — his look; Antigravity signed in (parked); Glass 0 pointer surface (0.2% paint,
`GlassSpatialWindowGlass.swift:134` ✓ draws nothing at 0); the app-wide pointer audit (schema volume, library and
database tab-bar ornaments); the squashed deck tab picture (simulator, one turn); B-X6 RDP colour in motion (his
GNOME host); B-X12 grid rows over the results header; B-X16 lost tab records (never recurred); B-X17 "display index
not found" (macOS's agent, not our code); B-X26 first headset terminal window small; the 6 pt see-through strip;
B-V1 Vision Pro (10 of 17 unrecorded), B-V2 iPhone/iPad now Duo or simulator (5 of 9), B-V3 Mac (11 of 15; later the same day Apple scroll (0x17) was shown to move a real Mac, the macOS VM standing in, not his iMac), B-V4
cross-device sync (5 of 6), B-V5 servers (21 of 22).

## Defects ours to fix (25)

| Item | Evidence now | Size |
|---|---|---|
| B-X7 Vision Pro RDP asks 2× pixels; whole-frame copy | `DisplayGeometry.swift:105`; `GlassRDPSession.swift:350-376` | 2×: small; copy: large |
| B-X15 FocusedValue warning at Mac launch (status note said "probably gone") | system log 12-02, 12-03 | medium |
| B-X21 S6/S7 credentials not zeroed; Keychain read before the host key | `SSHTransport.swift:279`; Citadel `SSHAuthenticationMethod.swift:34` | medium (Citadel) |
| Phone database tabs lost on leave/return (D31) | `DatabaseWorkspaceView.swift:219,258` | medium |
| 64 MB server file: message blames a missing Terminal service | `GlassTerminalCapability.swift:1738-1740`; `GlassCapability.swift:231-232` | small (message) |
| The limit shown as "67.1 MB" | `GlassEditorViewer.swift:89-95` | small |
| Bare dotfiles get no Shell colour | `GlassEditorUI/Shared/GlassEditorModel.swift:249-252` | small |
| A timed-out regex says "Invalid pattern" | `GlassEditorWorkspaceView.swift:1268-1272` | small |
| Database reconnect errors skip the plain-words rewrite | `DatabaseSessionManager.swift:502-506` | small |
| Desktop size message lacks the pixel total | `DesktopServiceDraft.swift:165-169` | small |
| A missing file reported as "is a folder" | `GlassEditorWorkspace.swift:372-379` | small |
| F2/F4 sent as characters to RDP (scancodes exist) | ✓ 118 and 120 missing from `MacKeyboardMapping.swift:240-249` | small |
| Jump-host progress and reconnect lines go to `session.output`, which no view reads | `SSHConnection.swift:278,372-376` | small |
| A service row's More menu is always empty | `GlassShellLibraryView.swift:583-595`; `GlassTerminalLibraryEntries.swift:65` | small |
| The Add sheet's title follows the first kind | `GlassShellSetup.swift:106` | small |
| Delete Workgroup says "this device" though it syncs | `TerminalWorkgroupsView.swift:116` | small |
| "Reset them in Settings", but nothing calls `resetPreferences()` | `GlassShellPreferences.swift:115` | small |
| Vision Pro's empty Collections says "in its details" | `GlassConnectionLibrary.swift:504` | small |
| `configuration(_:for:)` still skips silently | `GlassServiceStore.swift:60-63` | small |
| The iPhone simulator's Tools tap goes to the home screen | cause never found | ? |
| Editor ⌘E / ⌥⌘F don't land on visionOS | `GlassEditorWorkspaceView.swift:1766-1773` | small–medium |
| The Mac sidebar keeps the keyboard after a rename | ✓ `MacWorkspaceView.swift:947-951` never refocuses | small |
| The held tab-name menu follows the phone's light or dark | `VisionTerminalWorkgroupView.swift:1248-1279` | small |
| A device's own set titles fall back to "Terminal on <machine>" | `GlassTerminalCapability.swift:1197-1206` | small |
| `list_tabs` says busy/unknown where `wait` says idle; OpenCode's service outlives `glass close` | `MacAgentTabs.swift:398` | small each |

## Unfinished work ours to do (23)

- **B-Q18** glassDT parity: VNC still shows Desktop size (`DesktopServiceFields.swift:145`); the session window's
  placement beside the library on visionOS (the status note counted 2b4f75f0, which places display windows only);
  ⌘K/⌘O/⌘T into a desktop (no `performKeyEquivalent`); the default-name collision.
- **Release script:** apply the widget's sandbox and App Group checks to every `.appex` (`release-mac.sh:115,130-151`).
- **Pointer:** the UI test's bottom band and the probes in the harness; then remove `GlassPointerTrace` (untracked file,
  `App/GlassPowerToolsApp.swift:71`).
- **Reruns:** the iPad's floating desktop status row after the grouping fix; the keyboard slide on iPad, Duo, dark, Scale;
  Active search on Mac and Vision Pro; Projects' + on the Mac; the Vision Pro tab sidebar.
- **D113:** phase 2's remainder (others' windows into the dock); phase 3 (close everywhere, Reopen Last Closed Window);
  phase 4 (databases and desktops in the layout; B-F13's remainder); phase 5 (Handoff brings the window forward); the
  following limits (name lost if quit within ~16 s; resting Vision Pro window id; a Mac reached by another address).
- **Tests:** B-T1 glassDT's 14 UI tests and a parity sweep; B-T2 a full visionOS UI run (search test skipped,
  `GlassShellLibraryUITests.swift:457` ✓); B-T3 the Mac UI tests run; B-T4 the weekly checks fail 6–8 timing tests in
  every candidate (11-23, 11-30), so every update reads FAILED; B-T6 the security pass; B-T7 CI (`.github/` holds only
  `FUNDING.yml` ✓); B-T8 release QA (Instruments, IME, TLS failures, OS 26.0); B-T9 the grammar C-scanner review.
- **Housekeeping:** B-H5 legacy names and dead code (`createSFTPSession(sharing:)` has no caller ✓,
  `ConnectionEditor`, `HostCatalogDeletionOutbox`, 17 old loggers, 20 `glassdb.` keys; 827 `macWorkspaceRestoration.*`
  keys in his preferences, up from 743); B-H6 five tile views, the RDPKit README, `ConnectionPreflight.swift` (7,092
  lines); B-H7 test leftovers; B-H8 swift-crypto 5 is now ours to take (postgres-nio 1.33.2+ allows it; our mysql-nio
  fork, vendored Citadel and swift-nio-ssh cap it), tree-sitter 0.27 still waits on SwiftTreeSitter.

## Features (50)

| ID | Asked | Verdict | Left | Size |
|---|---|---|---|---|
| B-F1 | SSH agent sign-in and forwarding | open | all (✓ throws at `SSHCredentials.swift:97`) | large |
| B-F2 | Keyboard-interactive (MFA), certificates | open | both; certificates easier | large |
| B-F3 | ECDSA keys from a file | open | parse to the existing P-256 path (✓ `SSHPublicKeys.swift:37`) | small |
| B-F4 | Use a key from disk on this device | open | all | medium |
| B-F5 | SFTP folders: upload, download, drop, non-empty delete | open | recursive transfers and delete | medium |
| B-F6 | Saved port forwards; ssh_config Match/Include | open | both | medium |
| B-F7 | Recordings: player, export, retention | open | all three | medium |
| B-F8 | OSC 133 command blocks, exit marks | partly | visible blocks, marks, jump between prompts | medium |
| B-F9 | Apple Intelligence over session data | open | bounded explain-selection tools | medium |
| B-F10 | Ring storage, disk history, benchmarks | partly | disk history, benchmark matrix | large |
| B-F11 | Terminal conformance corpus | open | all | medium–large |
| B-F12 | Engine evaluation (libghostty) | partly | libghostty never evaluated | medium |
| B-F15 | iPhone swipe switcher; Zellij | partly | swipe between tabs; Zellij | small / large |
| B-F16 | Workgroup display and frame; idle policy | partly | Workgroup placement; idle hide off the key window | medium |
| B-F17 | Apple Intelligence over a database | open | investigation loop, dialect, schema context | large |
| B-F18 | A million rows, keyset paging | open | virtual columns, keyset paging, benchmarks | large |
| B-F19 | Spreadsheet grid editing | partly | inline edits, staged panel with SQL, fill, raw WHERE | large |
| B-F20 | Transactions, badge, close warning | open | all | medium |
| B-F21 | Multiple results, find/replace, completion, lint | open | all four | large |
| B-F22 | Visual Explain | open | plan tree, costs, warnings | medium |
| B-F23 | Streaming and whole-database export, upsert | open | all | large |
| B-F24 | Create/rename/drop; views, functions, triggers | open | all | large |
| B-F25 | Server admin and dashboard | open | all | large |
| B-F26 | Schema compare, backup/restore, test data | open | all | large |
| B-F27 | Saved queries: folders, tags, sync | open | all (✓ `Models.swift:515-530`) | medium |
| B-F28 | SQL from the editor, Mutation Log, Cancel warning | open | editor run, log, warning | medium |
| B-F29 | iPad menus, drag and drop, inspector | partly | menus, drag, inspector, phone tabs | medium–large |
| B-F30 | Client-certificate TLS, duplicate connection, paste adds rows | open | all | medium–large |
| B-F31 | Remote wallpaper for the mask | open | all | medium |
| B-F33 | Actual Pixels; resize by reconnecting | open | both | medium |
| B-F34 | VNC/RDP through SSH, encryption indicator, VeNCrypt | open | all | large |
| B-F35 | RDP file clipboard; VNC extended clipboard | open | wire RDPKit's handlers; VNC | large |
| B-F36 | Live resize, second display, H.264 fallback | open | all three | large |
| B-F37 | RDP breadth (monitors, devices, Gateway, `.rdp` type) | open | all | large |
| B-F38 | Desktop windows restored; Domain; VNC forward; multi-display | open | all four (✓ `GlassDesktopScenes.swift:49,75`) | medium |
| B-F39 | VMs and containers as desktops; Observe | open | all | large |
| B-F40 | A desktop in the terminal window's grid | open | non-terminal panes | large |
| B-F41 | Remote `rg`, server LSP, consent | partly | search, LSP, allowlist | large |
| B-F42 | tree-sitter injections; TypeScript; CSS, Dockerfile, nginx | open | all | medium–large |
| B-F43 | Highlighting off the main thread; measurements | open | background parse, numbers | medium–large |
| B-F45 | Each editor window remembers its size | partly | per window or project; iPad, Vision Pro | small |
| B-F46 | Synced prefs, preview following, UTF-32, ignore list | partly | sync, preview, UTF-32, user ignore list | medium |
| B-F47 | Editor accessibility, Look to Scroll, gutter, ambient | partly | M-8 gutter, Look to Scroll, ambient light | medium |
| B-F49 | Palette off the Mac; typo tolerance | open | all (✓ `#if os(macOS)`, `GlassCommandPalette.swift:22`) | medium–large |
| B-F50 | Resizable, remembered sidebars on iPad and Vision Pro | open | resize and remember | medium |
| B-F51 | Detach a key; type the name to delete one in use | open | both | small |
| B-F52 | Files on This Mac, rename This Mac, service tags, export | partly | four pieces | medium |
| B-F53 | D40 visionOS unwind | open | 34 `GlassSpatialMetrics` uses; Canvas Material (with B-Q4) | medium |
| B-F54 | Six promo-video ideas | open | all six | small each |
| B-F56 | Cross-device credential lifecycle | partly | rotation, revocation, recovery, account switch | large |

## Unclear (3)

A tab-focus bug offered on 11-30 (maybe 0.4.688's click-focus fix); the two intermittent terminal tests (probably
settled by the 10-24 audit; the iCloud-merge theme test unchanged); B-X24's two never-reproduced reports.

## Records to correct

- `progress.md` "Known and open": the three fixed items above; Active "skips without asking" (it now says why);
  the intermittent tests; the release-script bullet ("before the first release": the extension has shipped in every
  Mac release) and its line numbers; eleven drifted line citations (listed in the defects agent's report: 1242/1345 →
  1738, 194 → 231, 976 → 1268, 91 → 89, 194 → `GlassEditorUI/Shared/GlassEditorModel.swift:249`, 435 → 502,
  353 → 372, 540 → 583, 113 → 116, 88 → 115, 489 → 504); F2/F4 (scancodes exist; the always-scancode list omits them).
- `progress.md:71`, D113's heading, `activeContext.md:550`: `LayoutItem` is deployed.
- `progress.md:224,227-229`, `techContext.md:379,387-388`, `activeContext.md:6,30,32`: releases have shipped since
  0.4.491 (17 Mac releases to 0.4.665).
- `techContext.md:420`, `activeContext.md:25`, the status note's B-H8: swift-crypto 5 is no longer blocked upstream.
- `progress.md` "Not verified": D66, the Duo tour and the headset's version are settled; "UI tests cannot reach a
  desktop" (a demo desktop exists) and SwiftTerm 1.18 are out of date; `progress.md:83` W15 was seen on the headset.
- `activeContext.md:284` (Antigravity waits on his sign-in): line 211's "skip antigravity, for now" is later.
- The status note: B-F14, B-F13 (now D113/D118), B-F16 (the Vision Pro focus part is done), B-F29 (missed 23114fd1),
  B-Q18 (counted display-window placement as session-window placement), B-X15 ("probably gone": still logged).
- D50 still headed Proposed.

## Not checked

Anything a device, host or his eyes must show; CloudKit's production schema; App Store Connect's live state; the
`.claude/worktrees/` copies (45 worktrees, about 47 `worktree-agent-*` branches, not judged); whether the weekly
timing failures also happen on the current pins.
