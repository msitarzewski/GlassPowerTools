# The website brought up to 0.4.695 — 2026-12-06

- **Asked (the owner, 2026-12-06):** "udpate the relevant memory bank and docs, please. We haven't touched the website
  in a while. I'd imagine it's pretty stale at this point?!"
- **Owner:** Claude (coordinator): `site/pages/*`, `PRIVACY.md`, `SECURITY.md`, `site/help/registry.json`, the four
  desktop help articles. Two workers, one each: the terminal help articles (`terminal-sessions`, `-tmux`,
  `-workgroups`, `-settings`, `-agent-tabs`) and the library and editor ones (`editor-opening`, `library-add-host`,
  `-browse`, `-connect`, `-settings`, `-siri-and-system`).
- **Authorization:** local edits to docs and the site's source. Not publishing: the site goes live only with the next
  release and at his word (publishing it now would describe what 0.4.665 doesn't have; the tree already held
  d073e035's unreleased icon and agents band).

## How stale it was (read-only audit, then spot-checked)

- The live site is the 0.4.665 publish of 2026-11-30: a local build differs in 55 of 113 files
  (`<work>/check-live-site.py`). Help was kept current build by build; product pages, pictures and the
  privacy and security pages had fallen behind, some of it already for 0.4.665.
- Spot-checked by Claude and held: the pages' "ran 0.4.619 on 2026-11-14" lines against index's 0.4.665;
  `library-settings.md` lacking **Same Windows on Every Device** (`GlassShellSettingsView.swift:500`); iPhone's "menu
  at the top" in three articles; the address probe (`Sources/VNCKit/RFBServerProbe.swift`) missing from "What leaves
  your devices".

## Changed

- `PRIVACY.md` (dated 6 December 2026): open windows in the private iCloud database while Same Windows is on; color
  schemes and environments in iCloud Drive; labels kept as tmux options on your machines (`TerminalTmux.swift:225-252`)
  and the Mac's Open Windows file read over SSH; on the device only, shell commands for suggestions and the editor's
  unsaved copies; Active's SSH checks; the desktop address check (reads the greeting, sends nothing); Automation (a
  program in a tab counts as the app; the app sends no Apple events of its own — its only `osascript` is the
  administrator prompt, `MacGlassCommandInstall.swift:137-153`); the administrator password for **Install…**.
- `SECURITY.md`: the windows in CloudKit; the address check; a new section "Scripts and agents on the Mac"
  (AppleScript and its log, the Apple Events entitlement — a resource-access entitlement, so "no runtime exceptions"
  stays true — and agent tabs: Add writes glass's tools by the agent's own `mcp add`, only on Add there or on a tab's
  notice, `MacGlassAgentTools.swift:8-10,69-78`; the worker-prompts rule is an instruction to the agent, not a lock,
  `AgentTabsMCP.swift:192`).
- `site/pages/desktops.html`: a Mac recognised as Screen Sharing (0.4.694); cards for a window per display, High
  Performance, and a Mac is a Mac; Vision Pro pinches (0.4.695); full screen with a keyboard and the Duo laptop; RDP's
  UDP line made RDP's.
- `site/pages/terminal.html`: Active's windows with device icons, search, windows following across devices
  (0.4.676, 0.4.685–0.4.687); the Mac's orb dock, folder in the file browser or Editor, AppleScript; iPhone and iPad's
  keyboard sliding, full screen, touch and hold to copy, the tab tree; agent tabs: glass's tools, answering a worker
  doesn't take it over; an AppleScript help card.
- `site/pages/editor.html`: an Editing card (released 0.4.594–0.4.642 features), Git's merges and diff viewer,
  carousels and callouts, recovery of unsaved changes, New Document and ⇧⌘E (0.4.692), default text editor.
- `site/pages/index.html`: Active's caption, Tailscale in the library card, AppleScript, the Duo's one library
  (0.4.690), the address check and Active in "What leaves your devices".
- `site/help/registry.json`: summaries for agent tabs, library settings, desktop sessions and desktop on Vision Pro.
- Desktop help: see `2026-12-06_screen-sharing-scroll.md` § Help.

## At the release (not before)

- Version and date strings: `index.html` (download links, facts line, the "ran 0.4.665 on 2026-11-29" line, status
  note), each page's status note and "On each device" intro (`terminal`, `databases`, `desktops`, `editor`; they say
  0.4.619 on 2026-11-14), `why.html` (release and the claims' check dates), README's badge and line.
- Publish, then check every file with `check-live-site.py` (the hosting memory has the steps; his word first).

## Pictures (his call; not done)

Behind the released app already: `vision-terminal` (the hero: old Shrink to Orb symbol, no Keys), `vision-database`,
`vision-desktop`, `vision-editor` (2026-10-18), `vision-workgroups` (shows the startup plan's Edit, gone since
0.4.626), `macbook-library-*` and `ipad-landscape-bezel` (no Network ▸ Tailscale), every `macbook-*` (before the Mac's
orb dock and state bars), `iphone-terminal-bezel` (20-point margins, 4 since 0.4.675). Behind the next release:
`vision-active` and `macbook-active-*` (the old Active). Used by no page: `mac-look-agent` (README only), `mac-look-aurora`, `mac-look-starfield`. Re-shooting
means the macOS VM and the simulators with the workup scripts (`<work>/workup`), in the site's look
(memory: site pictures' look).

- Workers' help edits (each with code evidence in their reports; two claims re-read by Claude and held:
  `TerminalWindowView.swift:586-591` withholds the keyboard button while bars float, the iPhone row menu's labels at
  `VisionTerminalWorkgroupView.swift:616-643`; the library's + is `Label("Add", systemImage: "plus")`,
  `GlassShellLibraryView.swift:240-261`): `terminal-sessions` (iPhone's tab list, Move and Rename from it, the bell on
  its row, the Duo laptop's hiding top bar, Show Keyboard with a keyboard), `terminal-tmux`, `terminal-workgroups`,
  `terminal-settings` (Agents' Add/Remove), `terminal-agent-tabs` (`open_tab` one line, Not found and Add Again, other
  devices' trees), `editor-opening` and `library-add-host` and `library-browse` (the + menu), `library-connect` (the
  Duo's one library, full screen on the Duo), `library-settings` (Same Windows), `library-siri-and-system` (AppleScript).
- Claude: `library-sync.md` gains the tmux labels row; the window labels are written only while Same Windows is on
  (`TerminalWorkerFollower.swift:60,82,119-120`), the rest always. Registry summaries for nine articles, written back
  in the file's one-line-per-page layout.

## Pictures re-shot for a contact sheet (2026-12-06, in progress)

- **Asked (the owner):** "re-shoot the pictures but before you add them, create a contact sheet so I can guide the
  production?" Taken into `<work>/shots-695/new` (`SHOTS_OUT`, added to `site_shots.sh` and
  `device_shots.sh`); `site/static/shots` untouched until he says which to use.
- Builds of 0.4.695's tree: Debug for the iOS and visionOS simulators, the Mac app for the screenshot VM. The Mac ran
  in `glasspowertools-mac26` (1512 × 982), not its `-run` copy (1920 × 1200, refused by `site_shots.sh`).
- **What the first pass showed, and the fixes** (picture-taking code; nothing a person sees changes):
  - A white square inside every headset window's leading edge: `GlassPointerSurfaceTestTaps`'s opaque probe patch,
    drawn in every `--ui-testing` run, which the pictures are. Now only with `--ui-testing-pointer-probes`, passed
    by `GlassPointerSurfaceUITests` alone (`Sources/GlassLayers/GlassSpatialWindowGlass.swift`).
  - Finder's Downloads and Recents windows behind the glass in every Mac picture: `site_shots.sh` closes Finder's
    windows (through System Events; Finder refuses Apple events from SSH's session) before each launch.
  - The Mac's Active empty: the library's first check of the machines began before the demo gave Active its
    sessions, and its empty answer from made-up addresses replaced them on return (the demo log: 3 given, 0 kept
    8 s later). `refreshRunningSessions` now checks again after its answer, DEBUG only
    (`GlassActiveConnections.swift`); after it, 4 kept on 3 machines. A `demo` log line stays in
    `demoRunningSessions` for the next picture that comes out wrong.
  - The headset carousel with the monitor in front, not the middle agent: auto-focus on activity brought the
    monitor's redraw forward as the overview opened (it did not on the first pass). `demoOpenOverview` turns it off
    for that window (`VisionTerminalWorkgroupView.swift`).
  - The dock high on the right with its terminal above the view, once; right on the next run. The dock's placement
    is now logged in screenshot runs (`GlassOrbDock.swift`, "dock opens with … open").
  - The Duo's two pages showed the database as a two-row stand-in: `shoot.sh` put the made-up shop in place only for
    `database*`, `diagram`, `workspace` and `dock`; `pages` now too.
- **All 48 re-shot** (12 Vision Pro, 22 Mac, 10 looks, iPad, iPhone, two Duo). The Duo's two from the Duo probe
  simulator (book pose: Partially Open; laptop pose: one Rotate Right; returned to Open after) and Apple's partly open
  Duo bezels by PhotoCraft's CLI, as on 2026-10-31.
- **The contact sheet:** a private artifact page (old beside new, where each is used, its caption, a note; Use new /
  Keep old / Shoot again and notes per frame, kept in his browser, Copy my notes to paste back). Built by
  `<work>/shots-695/sheet.py` from `notes.json`; published from a copy in `.scratch/contact-sheet`
  (ignored), since the publisher attaches only files under the working folder. Seven frames marked for him:
  `vision-active` and `macbook-active-*` (the next release's Active), `mac-look-aurora` and `-starfield` (used
  nowhere), the Duo laptop (bar hidden, as 0.4.690 has it, or a take with it showing), and the Duo book: **the
  database's tabs, editor and table stop about a fifth of the left page short of the fold, a dark strip, while its
  toolbar reaches it** — a layout question for him before that picture is used.
- **A new picture, `duo-laptop-terminal` (2026-12-07).** His word on the sheet: "Love these. Lets show a 1/2 fold
  terminal view on iPhone Duo. LOVE this view." Read as the laptop pose (the desktop picture's): the monitor (`btop`
  surface) above the fold, the on-screen keyboard below, Tools, the cursor pad and Keys in the strip. Taken with
  `DEMO_ARGS="--demo-keyboard --demo-hardware-keyboard off"` once the simulator's hardware keyboard was off, framed in
  Apple's partly open Duo bezel (`duo_bezels_695.py duo-laptop-terminal`), added to the sheet as a new frame flagged
  "where should it go?" (republished privately). Taking it found the terminal's first row going off the top with the
  keyboard up, fixed (`2026-12-03_duo-bars-and-pages.md`, 2026-12-07 section); the picture is from the fixed build.
- **The laptop desktop re-shot (2026-12-07, 0.4.697's layout).** At his word the remote screen starts below its band,
  clear of the corners. `duo-laptop-desktop-full-top` is now that layout with the band hidden (8 s); a second take,
  `duo-laptop-desktop-band-shown` (5.6 s), has the band's controls, as the page's caption ("its controls small above
  it") and the site's current picture have them. Both on the sheet for his choice (`duo-desktop-band.zsh`).

- **His verdict on the sheet (2026-12-07, evening):** "New images are good. If I had one preference it would be to make
  the vision pro windows a little less transparent. It's difficult to see the text in the white on black windows. The
  rest are fine." The headset pictures are at Opacity 78% (his 2026-10-18 choice, `--demo-glass 0.78,0.5,thin` in
  `device_shots.sh`, `site_shots.sh`, `store_shots.sh`): in the terminal picture the room's shelves and lamp show
  behind the process list. The terminal and database shot at 78%, 86% and 92% (Glass 50% Medium unchanged) for him to
  choose the amount (`<work>/shots-695/glass-levels.zsh`). Shown close-ups of the process list and the
  results grid at each (mean brightness there 88/73/57 and 83/68/53), **he chose 86%**. `device_shots.sh` and
  `store_shots.sh` now set `--demo-glass 0.86,0.5,thin` for Vision Pro (the only pictures that use it there);
  `site_shots.sh` (the Mac) keeps 0.78. Every headset picture re-shot at 86% (`fourth.zsh`, the same 0.4.695
  visionOS build; the 78% takes kept in `shots-695/before-86`). All twelve looked at: the same scenes, darker glass;
  the loft's clock reads 10:55 PM (its city is night at any hour). Sheet republished privately with them.

## State

Done locally (2026-12-06): `build_site.py` 9 pages and 43 help pages; every link and anchor in the 53 built pages
resolves; git-secrets clean; no private names. Not published, not committed. Waiting on: the release (version strings
above), his word to publish, his call on the pictures (the contact sheet: `site/static/shots` untouched until he
says which to use).
