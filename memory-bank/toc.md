# Glass Power Tools Memory Bank

Created 2026-09-10; curated 2026-09-27 for publication. Aggregate owner: the coordinating agent.

Read [AGENTS.md](../AGENTS.md), then [active context](activeContext.md) and [progress](progress.md).
All four capabilities and the shell are built; the project is in release preparation. The three
source applications are obsolete and no longer compile.

| Note | Purpose |
|---|---|
| [Project brief](projectbrief.md) | Scope, the decision to merge, and what the product is |
| [Product context](productContext.md) | The host-centric model and the interface it implies |
| [System patterns](systemPatterns.md) | Module boundaries as intended and as built, the reuse inventory, who owns each key, and the patterns through D89 |
| [Technical context](techContext.md) | Measured sizes, dependencies, targets and identities, the toolchain, and platform facts through D89 |
| [Active context](activeContext.md) | Current state, authorization, the release checklist and open questions |
| [Progress](progress.md) | What is built, how each part is verified, what is not verified, and what is open |
| [Project rules](projectRules.md) | Rules specific to this merge |
| [Decisions](decisions.md) | Decisions with status and provenance |
| [Merge plan](tasks/2026-09/2026-09-10_merge-plan.md) | The staged plan, its risks and open questions |
| [Stage 1 — shell](tasks/2026-09/2026-09-10_stage-1-shell.md) | The detailed plan for the first build: pre-steps, reuse, breakdown, decisions |
| [Stage 2/3 groundwork](tasks/2026-09/2026-09-10_stage-2-3-groundwork.md) | Dependency maps of glas.sh and glassdb, measured pin skew, the one-module carve proposal |
| [Stage 2 — SSH engine and terminal](tasks/2026-09/2026-09-10_stage-2-ssh-terminal.md) | Module layout, engine API contract, integration contract, ownership, parity checklist |
| [Stage 2 close-out review](tasks/2026-09/2026-09-10_stage-2-closeout-review.md) | Read-only review: parity reachability, TODO/stub scan, security spot-check, dead code; cleanup queued to W4 |
| [Shell tags](tasks/2026-09/2026-09-10_shell-tags.md) | W5: shared `GlassTagField` token editor and the system-wide tag vocabulary replacing comma-separated entry |
| [Host address](tasks/2026-09/2026-09-10_host-address.md) | W6: the machine address lives on the host record; services inherit it; capability hooks and terminal form changes |
| [Service setup and key window](tasks/2026-09/2026-09-11_service-setup-and-key-window.md) | W7: address gate before service setup, Add SSH Key sheet per rule 15, Services row overflow |
| [Row connect and icons](tasks/2026-09/2026-09-11_row-connect-and-icons.md) | W9: wordless split connect control, row cleanup, Heroicons circle-stack, Delete relocation, detail action bar |
| [App icon](tasks/2026-09/2026-09-11_app-icon.md) | Icon Composer document, per-appearance artwork, what the CLI can and cannot verify |
| [Stage 3 plan](tasks/2026-09/2026-09-12_stage-3-database-plan.md) | The Database capability, planned from a full survey of glassdb; supersedes the 2026-09-10 draft |
| [Stage 3 — kit move](tasks/2026-09/2026-09-12_stage-3-kit-move.md) | The engine moved as `Sources/GlassDBKit` minus its tunnel manager; the swift-crypto conflict dissolved with it |
| [Stage 3 — floor sweep](tasks/2026-09/2026-09-12_stage-3-floor-sweep.md) | Exactly one API above the floor, at macOS 26.1 not 27.0; the floor stays 26.0 (D12) |
| [Stage 3 — shell forward](tasks/2026-09/2026-09-12_stage-3-shell-forward.md) | D7: a capability borrows the host's SSH forward without importing the one that owns it |
| [Stage 3 — the capability](tasks/2026-09/2026-09-12_stage-3-capability.md) | glassdb's app files as `Sources/GlassDatabase`; the Database tab; D14's trust prompt; D15's read-only guard; two PostgreSQL FK defects found live |
| [Stage 3 — VM databases](tasks/2026-09/2026-09-12_stage-3-vm-databases.md) | Real MySQL 8.4.11 and PostgreSQL 18.6; least-privilege users; **read this before grepping the error log** |
| [Stage 3 — the local host](tasks/2026-09/2026-09-12_stage-3-local-host.md) | D8: "This Mac" as a real host; connectAll picker-only; four corrections to the plan |
| [SSH forward: server-first bytes](tasks/2026-09/2026-09-12_ssh-forward-server-first.md) | A real defect every test passed. MySQL's greeting dropped before the channel was wrapped; three refuted hypotheses recorded |
| [SQL drafts](tasks/2026-09/2026-09-12_sql-drafts.md) | R1: durable per-connection drafts; query history's shape reused, its medium rejected |
| [Rows and audit](tasks/2026-09/2026-09-12_rows-and-audit.md) | R2–R4: deletion proven live, foreign keys failing closed, the audit viewer |
| [Certificate trust](tasks/2026-09/2026-09-12_certificate-trust.md) | R7/D13: CA-only as a named mode, proven at the capability level |
| [UI and validation from use](tasks/2026-09/2026-09-12_ui-and-validation.md) | Builds 0.3.56–0.3.67: canvas border, Paint Theme removed, service tabs, colour swatches, record-editor validation, the `tinyint` data-loss bug |
| [Stage 3 — database (superseded draft)](tasks/2026-09/2026-09-10_stage-3-database.md) | Predates the setup sheet, the draft contract and the address-on-the-host rule. **Superseded by the plan above** |
| [Stage 4 — desktop](tasks/2026-09/2026-09-10_stage-4-desktop.md) | glassDT engines and Core/UI moved; pairing machinery deleted; validation ledger |
| [Stage 3.5 — continuity](tasks/2026-09/2026-09-13_stage-3.5-continuity.md) | D18–D22: credentials and the host catalog travel; the device checklist no test can replace |
| [GlasSecretStore absorbed](tasks/2026-09/2026-09-13_secretstore-absorbed.md) | The package moved in-repo, and the host-trust defect that answering "should pins sync?" exposed (D23) |
| [visionOS design pass](tasks/2026-09/2026-09-13_visionos-design-pass.md) | Native HIG on the Glass language; the two places the app was painting over the platform; how to actually get a capture |
| [Test pollution](tasks/2026-09/2026-09-13_test-pollution.md) | UI tests wrote into the real saved-server list; where the Mac's store actually lives, and the abandoned defaults suites still to sweep |
| [Stage 4 — live hosts](tasks/2026-09/2026-09-14_stage-4-live-hosts.md) | The first real Windows RDP session, TigerVNC 1.15.0, and the Apple Screen Sharing result that closed two Stage 4.5 items |
| [Connections do not sync](tasks/2026-09/2026-09-14_connection-records-do-not-sync.md) | The diagnosis behind "CloudKit isn't working", three options, and the wrong first diagnosis kept in place |
| [D26 — keys first class](tasks/2026-09/2026-09-14_d26-keys-first-class.md) | Keys outlive connections and get their own manager; device-bound means absent elsewhere; publish redacts and apply re-attaches |
| [The remaining work](tasks/2026-09/2026-09-14_remaining-work-plan.md) | **The plan for everything left**: D26 stages 1–5, Stage 4 W3–W6, Stage 4.5, carried items, Stages 5–6, with reuse anchors and precise edits |
| [D27 and D28 planned](tasks/2026-09/2026-09-14_d27-d28-plan.md) | Every record-creating surface enumerated; the two live D27 targets, the unreferenced `RDPFileImporter`, and the normaliser that silently re-attaches a key |
| [Stage 5.2 — the editor and the family](tasks/2026-09/2026-09-16_editor-stage-5.2-plan.md) | The editor's seven corrections: the database's tree and tabs as the template, the library's toolbar, Projects as a Workgroups-style panel, and the remote reader last |
| [The editor, round two](tasks/2026-09/2026-09-17_editor-round-two.md) | Seven corrections from the 0.4.143 test pass: the whole tab clickable, the rule through the strip, the gear into Settings, Open that takes a folder, ⌘W on the tab, a remembered frame, language in the footer |
| [The gutter, Projects, and the editor's remote half](tasks/2026-09/2026-09-17_gutter-and-stage-c.md) | The gutter stops being an `NSRulerView`; Projects become a persisted, synced library panel and the editor's entry point on iOS and visionOS; stages C and D, one file-access seam for both machines, the verified remote write proven against a real server, and three windows that opened nothing on an iPhone |
| [The terminal configuration the Mac deleted](tasks/2026-09/2026-09-17_terminal-configuration-loss.md) | A service that synced without its settings: `replaceAll` reconciling the catalog to a stale in-memory list, why the desktop was unaffected, and the error message whose only working action was the destructive one |
| [The editor on a phone](tasks/2026-09/2026-09-17_editor-on-a-phone.md) | Four iPhone-only defects behind one report, none in the editor's text view, and the simulator walkthrough that found them — including the fixture traps that cost an evening |
| [Finding your way around on iOS](tasks/2026-09/2026-09-18_ios-navigation-plan.md) | **The plan, with A, B and C built**: opening a folder lands on its files, file browsing stops being modal, one header that says where you are (SFTP included), and a session switcher for a phone that has no way between open connections — plus everything carried |
| [The iOS round, day two](tasks/2026-09/2026-09-19_ios-round-two.md) | 0.4.177–0.4.184: the provisional tab, HTML, the keyboard, and the database's collapse to its sidebar — plus the typed-path regression and what Xcode 27.2 broke |
| [iPhone Duo](tasks/2026-09/2026-09-20_iphone-duo.md) | Ships 23 October: two sessions on one phone at last, a size class that changes on a hinge, and the window gate that may refuse the one iPhone where a second window works |
| [Charts on macOS 27.2](tasks/2026-09/2026-09-21_charts-on-macos-27-2.md) | The overview's names overlapped their bars after the OS beta moved a categorical axis label to the band's top edge; names are annotations now, found with a headless `ImageRenderer` probe (`Tools/ChartProbe`) |
| [Duplicated services](tasks/2026-09/2026-09-21_duplicate-services.md) | Eleven Linux server records on the phone, two fully configured, grouped into one row showing the union; the two-part fix, the second being the D26 migration |
| [Active and the ⚡](tasks/2026-09/2026-09-21_active-and-the-bolt.md) | The library's fourth category and the one control in every toolbar that reaches it; the morning's switcher replaced (D33) |
| [Disconnect in the workspace](tasks/2026-09/2026-09-22_disconnect-in-the-workspace.md) | Closing the last database workspace window ends the session; the phone keeps ⋯ Disconnect |
| [Desktop window and login size](tasks/2026-09/2026-09-22_desktop-window-and-login-size.md) | The thumbnail window, and following a server that resizes itself after login |
| [Viewers and Preview](tasks/2026-09/2026-09-23_viewers-and-preview.md) | D35: images and media as themselves; Markdown with Mermaid, HTML, SVG, CSV previews; the large-file fixes |
| [Text engine research](tasks/2026-09/2026-09-23_text-engine-research.md) | The state of the art in Mac editors, measured; D36's TextKit 1 backend |
| [The grid's scroll cost](tasks/2026-09/2026-09-23_grid-scroll-cost.md) | The database grid measured at 120 Hz; option 1 partly built |
| [Editor: Save, ⇧⌘E, ⌘W](tasks/2026-09/2026-09-25_editor-save-and-new-window.md) | D37's shell-owned ⌘S, the Mac Save panel, a blank document on ⇧⌘E, ⌘W closing the window |
| [Documentation and site plan](tasks/2026-09/2026-09-25_documentation-and-site-plan.md) | The vision → audit → help → sites plan; Anomalous's help and AudioPaper's site as models; glasspowertools.com |
| [Licensing and acknowledgements](tasks/2026-09/2026-09-26_licensing-and-acknowledgements.md) | Corrected notices, the generated licence folder and in-app Acknowledgements, the Mermaid licence gate |
| [Dependencies and the audit's fixes](tasks/2026-09/2026-09-27_release-audit-fixes.md) | What moved and what is blocked upstream; each public-release audit finding, its fix and its proof |
| [Help, site and updates](tasks/2026-09/2026-09-27_help-site-and-updates.md) | 35 help pages audited from the code, glasspowertools.com and its generator, Sparkle and the release script, and the defects the audit found |
| [September tasks](tasks/2026-09/README.md) | Monthly index |
| [tmux sessions (D44)](tasks/2026-10/2026-10-01_tmux-sessions.md) | Per-server tmux, reattach, Active's running sessions, the availability check and one-time offer |
| [iPhone landscape and AI fixes](tasks/2026-10/2026-10-04_iphone-landscape-and-ai-fixes.md) | The landscape terminal, AI answers that are advice, menu icons, tests that wait on events |
| [A database through another machine (D45)](tasks/2026-10/2026-10-05_db-through-another-machine.md) | Reaching a database through another host's SSH, and a database address through its own machine |
| [RDP session bandwidth](tasks/2026-10/2026-10-05_rdp-session-bandwidth.md) | 0 bytes reported to Windows; fixed and verified live |
| [Vision Pro input and the scroll edge](tasks/2026-10/2026-10-06_visionos-input-and-scroll-edge.md) | Trackpad scrolling, the bolt on the right, pinch-pose measurements for D46 |
| [Terminal tabs and local tmux (D47)](tasks/2026-10/2026-10-07_terminal-tabs-and-local-tmux.md) | Tab names, rename, the activity wave, drags between windows, local terminals in tmux, favourites and workgroups sync |
| [Plan: find, tabs, tmux names, workgroups, editor](tasks/2026-10/2026-10-08_find-tabs-tmux-workgroups-editor-plan.md) | Eight owner reports, root causes and five workstreams (W1–W14) |
| [Apple Screen Sharing](tasks/2026-10/2026-10-11_apple-screen-sharing-protocol.md) | RFB 003.889 and its record layer, Quality, High Performance (D65), the hotspot findings |
| [tmux under launchd, Basic terminals (D66, D67)](tasks/2026-10/2026-10-12_tmux-under-launchd.md) | The coalition a Force Quit ends, the app as tmux host, the test leak onto the owner's server, terminals outside tmux |
| [Widgets: Machines and Active (D68)](tasks/2026-10/2026-10-12_widgets-machines-and-active.md) | A snapshot the app writes, App Intents for taps, the Mac's App Group |
| [October tasks](tasks/2026-10/README.md) | Monthly index: tmux (D44), database through another machine (D45), RDP bandwidth, iPhone landscape, Vision Pro input (D46 proposed), terminal windows, settings and glass (D54–D60, D62, D63), remote displays and Apple's Screen Sharing (D61, D64, D65), tmux under launchd (D66, D67), widgets (D68), the owner's testing days (D69–D71), system integration and favorites (D72, D73), All Windows and orbs (D74), scaling, previews, sidebars and 3D models (D75–D78), deletions that stay deleted, unsaved changes asked about, counts from every device, GPLv3 (D79–D82), tmux history (D83), looks (D84), SQL from a terminal (D85), This Mac (D86), time in use (D87), the orb dock (D88), Focus Mode environments (D89) |
| [Backlog inventory, 2026-10-12](tasks/2026-10/2026-10-12_backlog-inventory.md) | Every open decision, release step, defect, feature, owed check and limit, including what the original apps and absorbed packages never carried forward; IDs to pick by |
| [Backlog tier 2, 2026-10-12](tasks/2026-10/2026-10-12_backlog-tier-2.md) | The CVE fix, wake liveness, iPhone Duo, licensing research and lawyer questions, the two-device checklist |
| [Backlog status, 2026-11-13](tasks/2026-11/2026-11-13_backlog-status.md) | Every inventory ID checked against the code and commits a month on: what is done, partly done, open, or waiting on him |
| [The small defects, 2026-11-13](tasks/2026-11/2026-11-13_small-defects.md) | B-X11, B-X19, B-X20, B-X24 in 0.4.618; why B-X7 waits |
| [Active on the iPhone, 2026-11-15](tasks/2026-11/2026-11-15_active-on-the-iphone.md) | Active's bell, kept on the tmux session for every device (D108); gathering sets with Select; names after a relaunch |
| [Agents' marks everywhere, 2026-11-16](tasks/2026-11/2026-11-16_agent-marks-everywhere.md) | A terminal's icon is its agent's mark in Active and the iPhone's name menu (D109); the listing's command lines; every row's bell beneath |
| [After a restart, 2026-11-19](tasks/2026-11/2026-11-19_restart-tmux-identity.md) | A terminal only rejoins its own tmux session (name and creation time); a relaunch leaves out tabs whose sessions ended (D111) |
| [Workgroups in their panel, 2026-11-19](tasks/2026-11/2026-11-19_workgroup-panel-editor.md) | Get Info for a terminal (0.4.624); Workgroups edited in their panel, saved as you go (D112, 0.4.625) |
| [One layout on every device, 2026-11-21](tasks/2026-11/2026-11-21_shared-layout.md) | The same windows and tabs on every device (D113): the plan in five phases; phase 1, published and listed in Active (0.4.636); two defects fixed on the way (0.4.635) |
| [The editor's first gaps, 2026-11-22](tasks/2026-11/2026-11-22_editor-first-gaps.md) | Whole Word, indentation (detected per file, tab stops), ⌘/ and the line commands, autosave and recovery (0.4.639–0.4.642) |
| [Editor window size, 2026-11-22](tasks/2026-11/2026-11-22_editor-window-size.md) | Why a new Mac editor window opened at its minimum (SwiftUI, set off by the frost's constraints), its size kept (0.4.638); the editor's gaps surveyed |
| [The terminal host after an update, 2026-11-23](tasks/2026-11/2026-11-23_tmux-host-after-update.md) | Why local terminals lost Documents, Desktop and Downloads after an update; the host named (0.4.644), its own copy (D114), then a small helper app with the app's identity (D115, 0.4.648); the release script's helper check |
| [Copilot's replies in black, 2026-11-24](tasks/2026-11/2026-11-24_copilot-black-text.md) | tmux answers programs' colour questions, black in 3.4–3.8 for control-mode panes; the theme's colours told per pane, a program's colours kept off the glass (0.4.649) |
| [Pi's mark, 2026-11-24](tasks/2026-11/2026-11-24_pi-mark.md) | Pi told by its renamed process, packages and install folder; the press-kit badge as its mark (0.4.650) |
| [Every window in the orb dock, 2026-11-13](tasks/2026-11/2026-11-13_orb-dock-every-window.md) | D107 in 0.4.619; npx agent marks; the history timing test per platform; the visionOS runner's 60 s wait and a shared simulator |
| [The owner testing, 2026-10-13](tasks/2026-10/2026-10-13_owner-testing-day.md) | Duo, headset input, desktops on phones, Show All Windows, one Command Palette, the Quick Look crash, SSH panes in terminal windows (D70), database errors measured, tunnels kept apart (D69) |
| [Plan: system integration, 2026-10-13](tasks/2026-10/2026-10-13_system-integration-plan.md) | The Finder (Services, Quick Actions, Finder Sync), App Intents and entities, Share, drag-out windows, Handoff, Controls, search, snippets, File Provider — by platform, Vision Pro included (D72) |
| [Spike: machines in the Finder and Files](tasks/2026-10/2026-10-13_file-provider-spike.md) | D72 phase 5: a File Provider extension can reach the SSH stack and the Keychain; the inert `GlassPowerToolsFiles` target; registering a domain waits for the owner |
| [Tier 3, the evening of 2026-10-13](tasks/2026-10/2026-10-13_tier-3-evening.md) | B-X2 (the editor looks again when its window comes forward), B-X22 (this Mac's projects from the disk), B-F32 (a Graphics choice per Desktop service) |
| [All Windows everywhere, agents, clipboard](tasks/2026-10/2026-10-14_all-windows-agents-clipboard.md) | All Windows on iPhone, iPad and Vision Pro; AI agents marked; the desktop clipboard both ways; the Command Palette's services and lists; the terminal's link and path menu |
| [All Windows as the Mac lays it out; the headset](tasks/2026-10/2026-10-14_all-windows-mac-layout-headset.md) | A card per tab grouped by machine; orbs (D74); headset selection and tmux 3.8's mouse; Open as Tab In; file previews over a Mac terminal (D76); iPhone tabs and desktop bars — 2026-10-14 to 16 |
| [A terminal that resizes, and one that scales (D75)](tasks/2026-10/2026-10-16_terminal-resize-and-scale.md) | When Resized, Scale Text, the grid kept and the drawing scaled, the window held to its shape, ⌘+/⌘−/⌘0 |
| [A terminal window's sidebar adds to the window (D77)](tasks/2026-10/2026-10-16_additive-sidebars.md) | The app moves the window for its sidebar; the titlebar material's opening frame; no line at the edge; the toolbar hold built and reverted; the open 6 pt strip and its log |
| [3D models (D78)](tasks/2026-10/2026-10-16_3d-models.md) | USDZ, USD and Reality files wherever files open: RealityKit, AR Quick Look, `Model3D` and Quick Look's volume on Vision Pro |
| [A dropped screenshot that disappeared](tasks/2026-10/2026-10-16_drop-typing.md) | A waiting paste review turned drops away silently; every drop step logged |
| [The App Store listing](tasks/2026-10/2026-10-18_app-store-listing.md) | Listing text, App Store Connect answers, privacy and support pages, the privacy manifest, store screenshots, TestFlight |
| [The iPhone Duo, day one](tasks/2026-10/2026-10-18_duo-day-one.md) | Every page folded and unfolded on the Duo simulator; six problems found and fixed |
| [Accessibility audit](tasks/2026-10/2026-10-18_accessibility-audit.md) | The App Store's accessibility labels: what the app can claim, five naming fixes |
| [The largest text sizes](tasks/2026-10/2026-10-19_large-text.md) | Rows that stack, bars with the Large Content Viewer; the terminal's 28 pt, text following the system size |
| [A wrapped paste joined again](tasks/2026-10/2026-10-19_wrapped-paste.md) | Detecting text a terminal program wrapped, "Join Wrapped Lines", when the review is skipped |
| [tmux tabs keep their own history (D83)](tasks/2026-10/2026-10-19_tmux-scrollback.md) | Route A and why it lost lines, tmux's control mode as iTerm2 does it, the pipes for local panes, the O(n²) reattach |
| [Terminal looks (D84)](tasks/2026-10/2026-10-20_terminal-looks.md) | Backgrounds behind the text, glowing palettes, motion that follows activity, the ground rules |
| [SQL from a terminal (D85)](tasks/2026-10/2026-10-20_sql-detector.md) | Right-click on SQL, the machine's databases, the table found on the server |
| [This Mac knows its library record (D86)](tasks/2026-10/2026-10-20_this-mac-link.md) | Recognising the device's own machine in the synced library, and what the link changes |
| [Ship it: the first Mac release](tasks/2026-10/2026-10-20_first-mac-release.md) | 0.4.491 to TestFlight, the repository public, the site and help brought current |
| [After the first release](tasks/2026-10/2026-10-20_after-the-release.md) | Scale Text on the Mac's own terminals, the folder button's Open in Editor, iCloud's signed-out words |
| [Your Library counts time in use (D87)](tasks/2026-10/2026-10-20_time-in-use.md) | Minutes with input or output, per device and merged, instead of one per Connect |
| [More looks, the Duo half open, Keys on Vision Pro](tasks/2026-10/2026-10-21_looks-duo-keys.md) | Agent, Aurora, Starfield and Blueprint looks; the Duo's half-open poses; the key manager on the headset |
| [Git and diffs in the editor](tasks/2026-10/2026-10-23_editor-git.md) | Changes, diffs and commits in the editor's projects |
| [A dropped terminal is listed once in Active](tasks/2026-10/2026-10-24_active-dropped-tabs.md) | One row per tmux session; a dropped tab's row says what the machine said |
| [Test audit](tasks/2026-10/2026-10-24_test-audit.md) | Every failing test found and settled, checks that could not fail fixed or deleted, each kept test seen biting |
| [Orbs gather in a dock (D88)](tasks/2026-10/2026-10-25_orb-dock.md) | Thirteen rounds: the dock, machine orbs, names over everything, a kept order, windows back as left, a resizable dock with its own look, orbs that wrap and a dock that snaps, Connections' hold menu, a tall dock's side, the resize crash, the picture crash behind every headset crash since 0.4.508, arrows at the dock's ends, names that turn left no longer covered |
| [A picture pasted in a terminal](tasks/2026-10/2026-10-25_terminal-paste-picture.md) | A pasted image goes to the machine on Vision Pro |
| [The tools menu while agents work](tasks/2026-10/2026-10-25_terminal-tools-menu-busy.md) | The gear menu on a busy terminal on the headset: the window was drawn again whenever another of its terminals printed; fixed in 0.4.539, confirmed on the headset |
| [Focus Mode environments (D89)](tasks/2026-10/2026-10-26_focus-environments.md) | Built-in and your own environments, Open Immersed, Try Out with fits, and Mirador's teleport inside |
| [Living rooms: the loft and the host hook](tasks/2026-10/2026-10-27_living-rooms-handoff.md) | The GlassSpaceMaker session's handoff and what was built from it: a room's motion, a clock on the headset's time, sound from a folder beside the file, Room Sound; seen working on the headset |
| [A menu in a Vision Pro terminal sidebar's empty space](tasks/2026-10/2026-10-28_vision-sidebar-empty-menu.md) | Held below the rows, what the bar's + offers, as on the Mac; the runner's coordinate holds in ornaments miss |
| [Git in the editor, end to end](tasks/2026-10/2026-10-28_git-first-class.md) | Changes, staging, commit, history, branches, stashes, conflicts and references, on every platform |
| [Icon suite exploration](tasks/2026-10/2026-10-28_icon-suite-exploration.md) | Parked: colour directions for the family's icons |
| [The headset's stalls](tasks/2026-10/2026-10-29_headset-stalls.md) | Half-second keystrokes on the headset: the Terminal Themes folder read on the main thread |
| [Workgroups across machines (D91), and the rest of the app for more than one Mac](tasks/2026-10/2026-10-30_workgroup-machines.md) | Mac terminals belong to their Mac; SSH key records kept across devices; the sweep's other findings |
| [The site's pictures: Git, the dock, SQL](tasks/2026-10/2026-10-30_site-pictures-git-dock.md) | Demo surfaces for Git in the editor and the orb dock; Vision Pro pictures and pages; the Mac's wait on the VM |
| [November's index](tasks/2026-11/README.md) | Each November task in order, with its builds, his words and its state |
| [Databases and desktops in Workgroups](tasks/2026-11/2026-11-01_workgroup-services.md) | D94: a workgroup opens a machine's database and desktop services as well as its terminals |
| [Finder Quick Actions](tasks/2026-11/2026-11-01_finder-quick-actions.md) | New Glass Power Tools Window Here turned on, Tab Here added beside it (0.4.575) |
| [Vision Pro: a window's terminals come back when it is shown](tasks/2026-11/2026-11-01_terminals-back-when-shown.md) | Down terminals reconnect as their window is shown; Active reconnects relaunched windows' terminals (0.4.576) |
| [The orb dock on the Mac](tasks/2026-11/2026-11-02_mac-orb-dock.md) | D95: Shrink to Orb hides a window into a floating dock of orbs, Connections first |
| [A window's overview as Show All Windows](tasks/2026-11/2026-11-02_window-overview.md) | D96 and D97: the overview inside the window, the carousel as an album view on the Mac |
| [The Mac's orb dock in Liquid Glass](tasks/2026-11/2026-11-02_liquid-dock.md) | D98: Apple's glass slab and drops; Liquid Glass is clear only in the key window |
| [Overview and carousel on iPhone, iPad and Vision Pro](tasks/2026-11/2026-11-03_overview-everywhere.md) | D99: a Terminal View button on iPhone and iPad, real depth on Vision Pro |
| [iPhone Duo stood like a laptop](tasks/2026-11/2026-11-03_duo-desktop-top-half.md) | The remote desktop takes the whole top half; the bars below the fold |
| [Vision Pro: typing unseen until a resize](tasks/2026-11/2026-11-03_vision-typing-unseen.md) | The repaint band measured from the wrong top, fixed and counted; not the cause, still open |
| [A bell rung out of sight](tasks/2026-11/2026-11-03_terminal-bell-notice.md) | The tab marked in orange in the dock, on orbs, in rows and tiles until seen (0.4.593) |
| [Undo and the Edit menu in the Editor](tasks/2026-11/2026-11-03_editor-undo.md) | ⌘Z reaches the Editor's one undo; the Mac's Edit menu as TextEdit's; iPad and Vision Pro keys (0.4.594–0.4.596) |
| [Vision Pro: the keyboard's window and the mini keyboard](tasks/2026-11/2026-11-03_vision-keyboard-bar.md) | No API names the window typed into; the mini keyboard hidden while a hardware keyboard is connected (0.4.599) |
| [Vision Pro: the Files window shows the names](tasks/2026-11/2026-11-05_vision-files-rows.md) | 1100 wide; the row gives way, columns in line (0.4.597) |
| [Vision Pro: Fine Position in every moon](tasks/2026-11/2026-11-05_focus-moon-fine-position.md) | Every moon follows the app's one Focus Mode; Files keeps its size (0.4.598) |
| [The dock a row or a column; Focus Mode the app's](tasks/2026-11/2026-11-05_dock-orientation-focus-app.md) | `GlassOrbLine` on both docks; one environment for the app (0.4.600) |
| [The orbs as liquid](tasks/2026-11/2026-11-05_liquid-orbs.md) | Drop physics, a ripple shader, Apple's glass in the drop's shape (0.4.601) |
| [The dock keeps its length; the keyboard only when asked](tasks/2026-11/2026-11-05_dock-length-keyboard.md) | The On-Screen Keyboard setting; Vision Pro's glass the system's circle again (0.4.602–0.4.603, shipped) |
| [SwiftTerm 1.99.2 tested](tasks/2026-11/2026-11-05_swiftterm-199-test.md) | Doesn't build against our code; the test app found Vision Pro drawn at one pixel a point |
| [A machine is its name](tasks/2026-11/2026-11-05_machine-is-its-name.md) | D100: records group by name only; a shared address or alias joins nothing (0.4.604) |
| [Vision Pro draws with Metal at its own scale](tasks/2026-11/2026-11-05_vision-metal-full-scale.md) | D101: SwiftTerm 1.20.0 vendored with its patches; `GlassTerminalTests` on the iPhone and Vision Pro simulators |
| [A resize leaves a copy of zsh's prompt in tmux](tasks/2026-11/2026-11-06_tmux-resize-prompt-copies.md) | tmux's `scroll-on-clear` off for the followed window; Scale Text in a local tab in tmux |
| [Type-ahead in terminals](tasks/2026-11/2026-11-06_type-ahead.md) | D102: the plan, its sources, the line from shell integration or echoed keys, chips and grey text (0.4.607–0.4.609) |
| [A paste is text; a closed terminal is freed](tasks/2026-11/2026-11-08_paste-controls-and-closed-terminals.md) | D103: control characters left out of pastes; SwiftTerm's display link released; dropped names' format characters (0.4.610) |
| [A flick's coast was undone by the next output](tasks/2026-11/2026-11-08_flick-coast-snaps-back.md) | SwiftTerm S4: a coast keeps its place while output arrives on iPhone, iPad and Vision Pro (0.4.611) |
| [The folder button on every SSH terminal](tasks/2026-11/2026-11-09_folder-button-every-ssh-terminal.md) | Open Folder Here always there; the folder from tmux, OSC 7's URL or the prompt's title, else home; the help brought current; 0.4.612 shipped (Mac release, TestFlight 612) |
| [A terminal without its connection says so in the window](tasks/2026-11/2026-11-10_terminal-connection-lost-panel.md) | Dimmed text and a panel with Reconnect and Close Terminal (Connection Lost, Couldn't Connect, auto-reconnect's tries); Close Terminal closes the Mac's pane; 0.4.613; shipped in 0.4.616 (Mac release, TestFlight 616) |
| [A machine out of reach, and Tailscale off](tasks/2026-11/2026-11-10_machine-out-of-reach.md) | A laptop asleep with dozens of tmux terminals: 15 s connects, shared not-answering failures, passes that stop, no stale "Detached"; tailnet hosts with Tailscale off said at once (terminal, desktop, database); 0.4.614 |
| [The Dock counts the terminals that rang out of sight](tasks/2026-11/2026-11-10_dock-bell-count.md) | Dock count, notification or both (his choice, in Settings); the notification permission asked at launch; 0.4.615 |
| [Moving along the command line as a Mac moves along text](tasks/2026-11/2026-11-10_mac-line-editing-keys.md) | ⌥/⌘ arrows, ⌥⌫/⌥⌦/⌘⌫ and ⌥-click on the Mac (SwiftTerm S5); before, ⌥ arrows sent nothing; 0.4.616 |
| [Claude Code from npm gets its agent mark](tasks/2026-11/2026-11-12_npm-claude-agent-mark.md) | npm's program is `bin/claude.exe`; `.exe` names and a program inside an agent's package are told; local terminals read correctly all along (live PTY test); 0.4.617 |
| [Agent tabs](tasks/2026-11/2026-11-27_agent-tabs.md) | An agent in a tab opens tabs, starts other agents and types to them (beta on the Mac): the study, phases 0–3 (state on tabs, the `glass` command, glass's tools as an MCP server, the allowed tab's banner), every VM run and fix; 0.4.654–0.4.670 |
| [The new icon, everywhere](tasks/2026-11/2026-11-30_new-icon.md) | icon-lab's suite release in the app, the Connections orbs, the site and help (D116); the case-only rename a commit must carry; 0.4.671 |
| [git-secrets](tasks/2026-11/2026-11-30_git-secrets.md) | Commit, message and push checks, public patterns here and private ones outside, `.gitallowed`, the bite checks and the history scan (D117, rule 68) |
| [December's index](tasks/2026-12/README.md) | Each December task in order, with its builds, his words and its state |
| [iPhone and iPad full screen with a keyboard](tasks/2026-12/2026-12-01_ios-auto-hiding-bars.md) | With a hardware keyboard a session fills the screen and its bars float over it, hiding after 2 s; a tap or a pointer brings them back (`GlassAutoHidingBars`); the pinch is the Mac's only |
| [Shipping 0.4.698](tasks/2026-12/2026-12-08_ship-0.4.698.md) | The Mac's eighteenth release, TestFlight 698 and the re-shot site: the release texts, the privacy scrub, the test sweep that held the main thread, the checks on every artifact |
| [The tmux check stops waiting](tasks/2026-12/2026-12-09_tmux-check-off-the-wait.md) | The hang he kept seeing: a pane's view asked tmux on the main thread with no limit; now the socket answers, as tmux's client decides it; the VM reproduction before and after, the bites, the follow-ups |
| [Dependencies and macOS 27.3's privacy settings](tasks/2026-12/2026-12-09_dependencies-and-27.3-permissions.md) | Every pin and vendored grammar against upstream, SwiftTerm's four advisories (S7) and a clean start for basic shells (S8), what 27.3 changed and what was verified on a 27.3 guest, the help page, the reviews by Codex and Antigravity |
| [Shipping 0.4.700](tasks/2026-12/2026-12-10_ship-0.4.700.md) | The Mac's nineteenth release and TestFlight 700: the release texts, the builds, the checks on every artifact |
| [Siri and automation on iOS](tasks/2026-12/2026-12-10_siri-automation-audit-ios.md) | Everything the app offers Siri, Shortcuts, Spotlight, widgets, Controls and Handoff, against Apple's iOS 26–27.3 documentation: 13 findings; fixes 1–4 made (What's Open needs unlocking, names follow Show Machines in Search, a named Spotlight index, execution targets), the App Intents Testing tests, Spotlight's late answers after a boot, and ten proposals for the 27 releases |
| [glass's tools after a lead's review](tasks/2026-12/2026-12-13_agent-tabs-review-fixes.md) | A lead agent's review of the tab tools: Claude Code's waits as long as asked (its background move and 28-hour limit), a worker's permission mode in `list_tabs`, the tools' words on results files and modes, Claude Code 2.1.346's footers and lower-case dialogs recorded in the VM, the end-to-end runs |
| [The package tests clean up after themselves](tasks/2026-12/2026-12-13_tests-clean-up-after-themselves.md) | Folders and defaults suites the tests left behind: `TestScratch` (removed when a test ends, earlier runs swept; the catalog's late lock), direct suites through `TestDefaults`, the counts before and after, and the sweep shown to bite |
| [Plan Limits on the Coding Agent look](tasks/2026-12/2026-12-15_agent-plan-limits-ring.md) | A ring of the agent's plan limits around its mark, read from each agent's own CLI; Get Info's Plan line (0.4.702) |
| [An agent's tab keeps its place](tasks/2026-12/2026-12-16_worker-tab-reused-name.md) | A tab opened as an agent closes another stays under its agent: following goes by when tmux made each session, not only its name (0.4.703) |
| [Vision Pro's orb dock as a bar (D119)](tasks/2026-12/2026-12-16_vision-dock-column.md) | Why the column climbed out of view; the bar of every window, five sizes, sized by its content, up while Into the Dock is on (0.4.705) |
| [Focus Mode environments that move (D120)](tasks/2026-12/2026-12-17_focus-live-environments.md) | Aurora and Contours, an experiment: motion without shaders on visionOS, the room sensed by ARKit, the immersion each opens with, what the simulator showed and can't (0.4.706) |
| [Focus Mode: the rest of the list, grouped (D121)](tasks/2026-12/2026-12-18_focus-room-effects.md) | Paint, Stained Glass, Wireframe on the room; Lava, Quicksilver, Anemone, Bubbles in it, clear of the windows (`FocusWindowsAhead`); Tunnel and Dunes; In Your Room / Environments / Yours (0.4.708) |
| [The library's lock across suspension](tasks/2026-12/2026-12-19_library-lock-suspension.md) | Three closures of the app on the Duo for holding a file lock as iOS suspended it; background time is held across the lock (0.4.709) |
| [The green Keys button (D123)](tasks/2026-12/2026-12-19_vision-keyboard-green.md) | Vision Pro shows which window typing goes to, and a pinch gives a terminal the keys (0.4.713, 0.4.717) |
| [Allow Coordination from other devices (D124)](tasks/2026-12/2026-12-19_coordination-from-devices.md) | The Mac's switch from Vision Pro, iPad and iPhone, each request signed (0.4.715) |
| [Agent tabs scattered after a relaunch](tasks/2026-12/2026-12-19_agent-tabs-scattered.md) | Two sessions in one window place; the tabs kept after their agent (0.4.716) |
| [An agent's tabs go where it goes (D125)](tasks/2026-12/2026-12-20_agent-tabs-follow.md) | Moving the lead to another window takes the tabs its agent opened (0.4.718) |
| [An agent's tabs collapse under it (D126)](tasks/2026-12/2026-12-20_agent-tabs-fold.md) | The count in place of the connector, what still shows, and why the first click did nothing (0.4.719–0.4.720) |
| [A desktop's displays on iPhone, Duo and iPad](tasks/2026-12/2026-12-21_desktop-displays-ios.md) | Done on every page of Settings; Display Windows only where windows open (0.4.721) |
| [The Duo's keyboard under a desktop](tasks/2026-12/2026-12-21_duo-keyboard-owner.md) | A hidden terminal holding the keys, a hang not reproduced, a Mac session lost to a change of scale (0.4.722) |
| [One of a computer's displays at a time on a phone](tasks/2026-12/2026-12-21_phone-one-display.md) | The main display first, the Displays button, the choice kept (0.4.723) |
| [The Magnifier, and Trackpad on the Duo](tasks/2026-12/2026-12-21_desktop-magnifier.md) | A glass lens on the remote pointer, from the remote's own pixels (0.4.724–0.4.725) |
| [The terminal host stops when terminals open together](tasks/2026-12/2026-12-21_terminal-host-race.md) | The race, reproduced in VMs, and the turns that end it (0.4.726) |
| [A black blink as a Mac's desktop appears](tasks/2026-12/2026-12-22_desktop-first-flash.md) | A resized picture held until it is painted (0.4.726) |
| [Documentation and pictures to 0.4.725](tasks/2026-12/2026-12-22_documentation-0.4.725.md) | What was checked, corrected and photographed again, and what was left |
| [Show All Windows: All, Needs You, Finished](tasks/2026-12/2026-12-22_show-all-windows-filter.md) | One filter on every platform's Show All Windows (D127; 0.4.726) |
| [Active's sub-tabs, and the filter in a window's overview](tasks/2026-12/2026-12-23_active-subtabs-grid-filter.md) | An agent's tabs under it in this device's own windows; All, Needs You, Finished in Grid and Carousel (0.4.727) |
| [Choosing several files in the Editor, and deleting them](tasks/2026-12/2026-12-23_editor-file-selection.md) | ⌘- and ⇧-click, Select, Move to Trash with undo, deleting on servers (D128) |
| [0.4.728 as the Mac's release, and the Get page](tasks/2026-12/2026-12-25_release-0.4.728.md) | The site's Get page, every document at 0.4.728, the release build |
| [`glass wait` tells pass from fail](tasks/2026-12/2026-12-26_glass-wait-results.md) | Exit statuses for commands and agents, unknown never a pass; what the VM run found |
| [Perplexity among the recognised agents](tasks/2026-12/2026-12-26_perplexity-agent.md) | Its mark, and its state read from its title; what it reports and when |
| [A terminal's selection reaches every Service](tasks/2026-12/2026-12-27_services-selection.md) | AppKit's two names for text, and why a Service was sent nothing |
| [tmux ran out of open files](tasks/2026-12/2026-12-27_tmux-open-files.md) | the limits on terminals, why 23 closed at once, and what a full tmux says |
| [Tabs whose sessions ended stayed](tasks/2026-12/2026-12-28_ended-tabs-stay.md) | why only the tab in front heard its shell end, and who closes a tab now |
| [Agent tabs on servers](tasks/2026-12/2026-12-29_agent-tabs-servers.md) | An agent on the Mac drives tabs on servers he allows; one on a server drives tabs there only (D129, 0.4.733); the review and what it changed |

The sibling directories named below sit beside this repository. `../GlassEditorKit` was **absorbed on 2026-09-14**
— it was already in production behind the SQL, record and SFTP editors, so it was never a future
capability. `../GlassConnectionKit` was **absorbed on
2026-09-14** and is now a historical record like the rest. `../glas.sh`, `../glassdb`, `../glassDT` and `../GlasSecretStore` are
obsolete and do not compile — a historical record to read, never something to keep building.
GlasSecretStore was absorbed into `Sources/GlasSecretStore` on 2026-09-13. Two further siblings are **not** inputs:
`../docs` holds two July 2026 security audit reports of glas.sh and glassdb; every finding in them
is closed (see [technical context](techContext.md)). A stale copy of glassdb was archived to
`../glassdb-connection-library.zip` and removed on 2026-09-10. The full layout is in [technical context](techContext.md).

**Examples, not machines.** Examples and test fixtures use neutral values — `alpha`, `bravo`,
`shop`, `example.com` names and addresses reserved for documentation (`192.0.2.x`, `203.0.113.x`) —
that stand for nothing real. No real machine names, addresses, device identifiers, database names
or hosting details are written into this repository (`projectRules.md`, rule 61).

Operational transitions are recorded in `.brain/sessions.jsonl` at the project root, which is local
and git-ignored.
