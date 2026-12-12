# Siri and automation on iOS: an audit (2026-12-10)

**Ask, his words:** "then next I want to audit our Siri and automation footprint on iOS" (after "release it").
**Owner:** this session. **Authorized:** the audit (reading, building, tests, records). No code was changed.
**Scope:** iPhone and iPad. The code is shared, so Vision Pro and the Mac are noted where a finding reaches them.

## How it was done
- Read every source that reaches Siri, Shortcuts, Spotlight, widgets, Controls and Handoff:
  - `Sources/GlassWidgetData/` (`GlassAppIntents`, `GlassAppEntities`, `GlassWidgetIntents`, `GlassActiveSnippet`,
    `GlassSpotlight`);
  - `App/GlassPowerToolsShortcuts.swift` and `App/GlassWidgetBridge.swift`;
  - `Widgets/`, `Sources/GlassShell/GlassHandoff.swift`, `App/Info.plist`;
  - D72 and its plan, `tasks/2026-10/2026-10-13_system-integration-plan.md`.
- Read the App Intents metadata Xcode wrote into the 0.4.700 builds (`Metadata.appintents/extract.actionsdata`).
- Ran `GlassWidgetDataTests`: 25 tests in 6 suites pass, on macOS.
- Apple's current position: a research agent read the documentation's JSON, the WWDC22–26 transcripts, the HIG, the
  App Review Guidelines and the 26.x/27.x release notes (`<work>/siri-audit/apple-current.md`, every source URL).
  The claims a finding below rests on were re-read here from Apple's pages: `openAppWhenRun`, `supportedModes`,
  `IntentExecutionTargets`, `IndexedEntity`, the named index, `authenticationPolicy`'s default, and App Shortcuts'
  training-data note.
- **Not done:** nothing was run through Siri, Shortcuts or Spotlight, in a simulator or on a device. Finding 5 says
  why no harness can do it today. Nothing below claims runtime behaviour that was not seen; where it is inferred from
  code and Apple's documentation, it says so.

## What the app offers on iPhone and iPad today
| Surface | What | Where |
|---|---|---|
| App Intents | 16 actions, 4 of them hidden from Shortcuts:<br>- visible: Open Terminal, Open Desktop, Open Service, Show Machine, Open Workgroup, Open Saved Query (never run), Open in Editor, Send Files to a Machine, Show Active Connections, Show All Windows, What's Open (answered in place with a card);<br>- hidden: widget and control configuration, plus the widgets' two string-parameter taps | `GlassWidgetData` |
| Entities | Machine, Service, Workgroup, Saved Query: `EntityStringQuery` over the widgets' snapshot (names, kinds of service, ids; no address, user or credential) | `GlassAppEntities.swift` |
| App Shortcuts | 9 with phrases (10 on the Mac, with New Terminal); names refreshed by `updateAppShortcutParameters()` whenever the snapshot changes | `GlassPowerToolsShortcuts.swift`, `GlassWidgetBridge.write` |
| Spotlight | Machines and Workgroups as `IndexedEntity`, off until Settings ▸ Privacy ▸ Show Machines in Search; the default index | `GlassSpotlight.swift` |
| Widgets | Machines, Machine (configurable), Active; Home Screen and Lock Screen sizes; taps run intents | `Widgets/` |
| Controls | Open Terminal (choose a machine), Active Connections: Control Center, Lock Screen, Action button | `Widgets/GlassControls.swift` |
| Handoff | The session in front, by service id and tmux name; not eligible for search or prediction | `GlassHandoff.swift` |
| Links | `ssh://`; file types for the editor and Terminal profiles | `App/Info.plist` |
| Not present on iOS | No share extension (the Mac's only, D72), no File Provider, no Focus filter, no Live Activity, no Siri donations, no Apple Intelligence schemas or onscreen awareness | |

Every intent opens what it names the way the library's Connect does, so host trust and sign-in are asked as usual.
A saved query is opened, never run. This holds by design, and the unit tests check the request each intent posts.

## Findings, most important first
1. **"What's Open" answers on a locked iPhone.** No intent sets `authenticationPolicy`, and Apple's default "allows
   the intent to run without authentication, including when the device is locked". The intents that open the app need
   an unlock anyway, but What's Open doesn't open it: asked on a locked phone, Siri would say how much is open and
   running and show the machines' names (inferred from Apple's documentation and the code; not tried).
   - **Fix:** `authenticationPolicy = .requiresAuthentication` on What's Open at least.
   - **Weigh against:** his own Lock Screen widgets may already show the same names, by his choice.
2. **Machine, workgroup and query names reach Siri even with Show Machines in Search off.**
   - `GlassWidgetBridge.write` calls `updateAppShortcutParameters()` whenever the snapshot changes, with every machine,
     service, workgroup and saved query as a parameter value.
   - Apple's App Shortcuts page: "Apple may extract anonymized App Shortcuts data such as localized phrases, display
     representation values, and the title and description of related intents" for model training. The display
     representation values here are the names.
   - D72's Q4 kept names out of the system's index until switched on, but these names reach Siri regardless.
     `PRIVACY.md` and the Siri help page say nothing about it.
   - **Choose one:** gate the parameter refresh on the same setting (phrases without a name still work; Siri asks
     which one), or say it in `PRIVACY.md` and the help.
3. **Spotlight uses the default index.** Apple: "use a named CSSearchableIndex … Use the default index only for
   prototyping and testing your code during development"; for sensitive data, `CSSearchableIndex(name:protectionClass:)`.
   **Fix:** a named index (and, when the setting is turned off, deleting the entities from that index), with a
   protection class.
4. **`openAppWhenRun` is deprecated (iOS 26) on every opening intent.**
   - The replacement is `supportedModes`. Apple: setting it to true "generates an error if the app intent runs in an
     app extension".
   - Every intent is also compiled into the widget extension (its metadata lists all 16).
   - Since iOS 27, the system may run an intent shared through a package in any of the app's targets, unless
     `allowedExecutionTargets` (27.0) says otherwise.
   - Our intents hand their work to `GlassWidgetRequests`, which only the app's process answers: run in the extension,
     a request would wait for a handler that never comes. Not seen; inferred from the code and Apple's text.
   - **Fix:** `supportedModes` (`.foreground(.immediate)` for those that open something), and the app as the
     execution target for every intent whose work is the app's.
5. **Nothing tests an intent end to end.**
   - The 25 unit tests check the request each intent posts, but not that Siri, Shortcuts or a widget reach the app.
   - The app starts its intent bridge only outside UI test runs (`GlassPowerToolsApp.swift:694`), and seeds a library
     only inside them (`--ui-testing-seed-hosts`, DEBUG), so no UI test can run one.
   - The records show no run of Siri, Shortcuts, Spotlight or the controls on an iPhone or iPad. Siri's Show All
     Windows went onto the headset on 2026-10-14, "not yet seen by him". D72's plan said nothing would be claimed
     working until seen.
   - **Options:**
     - Apple's App Intents Testing framework (27.0), which runs intents in tests;
     - a UI test mode that seeds the library and keeps the bridge on;
     - a pass on his iPhone Duo.
6. **What's Open doesn't say how old its answer is.**
   - On iPhone the snapshot is written only while the app runs, so after the app is closed Siri reports the last counts
     as if current.
   - The Active widget already says "Updated … ago".
   - **Fix:** say "as of …" when the snapshot is older than a minute or two.
7. **Its card is the pre-26 kind** (`ShowsSnippetView`). iOS 26's interactive snippets (`SnippetIntent`) can carry
   buttons that run intents in place. D72's phase 4 planned Active as one, with Disconnect buttons; it wasn't built.
8. **Nothing for Apple Intelligence.**
   - No app schema domain fits a terminal, database or desktop client.
   - Two pieces do apply:
     - iOS 27's `.system.open` and `.system.searchInApp`, which any app may adopt ("Open alpha", "Find alpha");
     - onscreen awareness, which names the machine on screen to Siri through the session's `NSUserActivity`
       (`appEntityIdentifier`, iOS 18.2).
   - iOS 27.3's Siri AI Developer Preview (tool intents, app skills) works only in development builds and for internal
     TestFlight testers. Apple: "Adding any tool intent to your app makes your App Shortcuts unavailable to Siri."
     Worth a spike later, not a release.
9. **Little for shortcuts to build with.**
   - No action returns machines, services or sessions as values ("Get Machines", "Get Active Sessions"), and there is
     no Disconnect. Entities carry no `@Property`, so a shortcut can't read a machine's name or kinds.
   - No Focus filter (D72's optional piece), no Live Activity.
   - There is no "run a command on a machine" action. No record says whether that is a decision; it would need one,
     since a shortcut could then act on a server unattended.
10. **No Siri suggestions from use.** Connecting from the library donates nothing (`IntentDonationManager`), so Siri
    can't suggest "Connect to alpha" at the usual time. This has the same privacy trade as finding 2.
11. **Room for App Shortcuts:** 9 of Apple's 10 on iPhone, iPad and Vision Pro, and the Mac at 10. A new one on the
    Mac means dropping one.
12. **Leftovers:** the widgets still use two hidden string-parameter intents (Connect to a Service, Show a Machine).
    D72's plan said the entity intents would replace them. Harmless.
13. **The Mac, outside this audit's scope:** the help says the phrases work "on every device", while Apple's HIG says
    "App Shortcuts aren't supported in macOS" (actions are, in Shortcuts and, since 26, Spotlight). To check on his
    Mac before the help is changed.

## What is sound
- Metadata only:
  - no address, user name or credential reaches Siri, Shortcuts, Spotlight or the widgets;
  - saved queries are never run, and never sent as SQL;
  - Handoff carries a service id and a tmux name.
- Search is opt-in and clears when turned off. Handoff activities are kept out of search and prediction, as Apple
  advises when App Intents are used.
- Every opening intent goes through Connect, so host trust is never skipped. Errors say the fix ("alpha has no
  Desktop service. Add one to it in Glass Power Tools.").
- An `OpenIntent` exists for each indexed entity type, as Apple asks.

## Proposed order (each needs his word)
1. Findings 1–3 (lock screen, names reaching Siri, the named index): small, privacy, a decision each.
2. Finding 4 (`supportedModes`, execution targets) with finding 5's tests, so the change is proven.
3. Finding 6, then 7 (an interactive Active card).
4. Findings 9 and 10, and the Apple Intelligence pieces in 8, as a design question for him.

## Implemented: fixes 1–4 (his "yes do 1-4", 2026-12-10), uncommitted
1. **What's Open requires unlocking.** `authenticationPolicy = .requiresLocalDeviceAuthentication`
   (`GlassActiveSnippet.swift`). The build's metadata reads auth 2; 0.4.700 read 0.
2. **Names follow Show Machines in Search.**
   - The snapshot carries `showsNamesInSearch`. While it is off, the four queries' `suggestedEntities()` offer
     nothing, so no names reach Siri's phrases.
   - `GlassMachineOptions` keeps the widget, control and Send Files pickers full.
   - Phrases without a name, with Siri asking "Which machine?".
   - The cost: while it is off, the Shortcuts editor's pickers for the App Shortcut intents start empty, with search.
3. **A named Spotlight index.**
   - `com.glasspowertools.library` with `.complete` protection. The default index's old entries are retired at start.
   - Turning it off clears the index with one `deleteAllSearchableItems()`, and the newest update wins (below).
4. **Where intents run.** `supportedModes = .foreground(.immediate)` in place of `openAppWhenRun`, and
   `allowedExecutionTargets = .main` on 27.
   - The metadata shows `allowedTargets [{type: 1}]` on every opening intent.
   - Xcode writes `openAppWhenRun=True` for any foreground mode, 0.4.700 included, so that flag tells nothing.

The help pages, the privacy policy and the settings footer say the same.

**Tests**
- **Unit:** `GlassWidgetDataTests`, 26 pass. `namesFollowTheSetting` bites, failing under each of three mutations.
- **End to end:** `UITests/SiriAndShortcutsUITests`, using App Intents Testing on the iOS 27.2 simulator
  (`<work>/siri-audit/run-ios-intents.sh`).
  - `testIntentsAreCarriedOutInTheApp`:
    - Show Machine shows bravo's address.
    - Open Desktop's error says "no Desktop service".
    - Show Active opens Active.
    - Open Terminal, run while Active is in front, gets the terminal's answer "Terminal on bravo has no saved
      terminal configuration". Seeded services are links with no saved settings.
  - `testNamesReachSiriAndSpotlightOnlyWithShowMachinesInSearch`:
    - Off: no suggestions and an empty Spotlight.
    - On: two suggestions, and bravo in Spotlight.
    - Off again: both empty.
- **Both bite** (`<work>/siri-audit/bite-ui.sh`):
  - With Open Terminal doing nothing, the test fails at the terminal step.
  - With "off" not clearing, it fails with "Spotlight empty once it is off again, not within 90 s".

**What the runs found**
- **First run:**
  - My test looked for `terminal-` identifiers, which no terminal has.
  - An async `tearDown` that called terminate hung for five hours; that `tearDown` is removed.
- **Second run:** the last step failed on a cold-booted simulator; Spotlight was not empty 30 s after "off".
  - Step logging (`sh.glas` `search`) then showed Spotlight answering the app's index calls 20–44 s late after a
    cold boot, four of them at once.
  - **Fix:** one Spotlight call to clear the index, in place of two App Intents calls awaited in turn. Because late
    answers can arrive together, the newest update wins, so a late "on" cannot undo a newer "off".
  - The Spotlight waits in the test are now 90 s.
- **Third to sixth runs:** passed, both warm and from a cold boot.

**Not verified**
- Siri's spoken phrases.
- Whether the widget picker honours `optionsProvider`.
- What's Open's unlock prompt on a device; only the metadata shows it.

## Possibilities on the 27 releases (proposals, his ask)
His words: "I really want to dig in to the possibilities here. You know the product, what are some incredibly
innovative ways to use the featureset with Apple xOS 27?" **Proposals only**, none approved. Each names the 26/27 APIs
it would use (sources in `<work>/siri-audit/apple-current.md`) and its catch.
1. **Agents on the Lock Screen.**
   - What: a Live Activity per agent tab (Claude Code, Codex) while it works. It becomes "needs you" with Allow /
     Open buttons (`LiveActivityIntent`; on macOS from 27.3, in the menu bar).
   - 27.3's Siri preview takes requests without the app's name while a Live Activity is active ("tell it yes").
   - Catch: updating it while the phone app sleeps needs a push. There is no push server; the Mac, which already
     watches tmux, could relay through the CloudKit records Same Windows uses. Silent pushes are best effort.
2. **A voice remote for agents.**
   - What: "What's the agent on build asking?" answers with an interactive snippet (`SnippetIntent`, iOS 26): the
     tab's last lines (tmux capture, as Active reads sessions) with Yes / Always / No buttons that type the answer
     into that session.
   - Catch: typing into a shell from Siri needs confirmation, an unlocked device and agent tabs only.
3. **"What does this error mean?"**
   - What: the terminal or result grid in front tells Siri what it shows (`appEntityIdentifier` and `Transferable`
     text; 27.3 extends onscreen context to custom entities). Siri, Apple Intelligence or ChatGPT can explain it,
     chart it or send it on.
   - Catch: screen contents leave the app only when he asks about them, and leave the device with ChatGPT.
4. **Shortcuts as runbooks.**
   - Actions that return data: Get Machines (entities with `@Property`: kinds, collections, last connected, running
     sessions), Get Active Sessions, Read Tab, Run Saved Query read-only, Disconnect, and possibly Run Command on
     Machine.
   - With Use Model (on-device or Private Cloud Compute) and the Mac's personal automations (macOS 26): "each
     morning, check disk on Production and summarize anything over 80%".
   - Catch: a command action lets a shortcut act on servers unattended. It is his decision (per-machine opt-in,
     confirmation, host trust never skipped).
5. **Incident in one tap.** iOS 27's notification automation: an alert from a monitoring app opens the Incident
   workgroup or the named machine's terminal. With Get Machines plus Use Model, the shortcut finds the host in the
   alert's text. Catch: how that trigger runs (confirmation, which apps) to be seen on a device.
6. **The Duo opens to the desk.** 27.2's "iPhone opened or closed" automation: opening the Duo opens his workgroup,
   or this Mac's windows through Same Windows on Every Device.
7. **Point at a machine.**
   - Visual intelligence's semantic content search (`IntentValueQuery`, `SemanticContentDescriptor`; Mac from 27):
     camera or screenshot of a server label, a Pi's sticker, or a screen showing a host name or address → "Connect
     to pi".
   - Catch: the matching is ours (OCR the descriptor's pixels, match names and addresses). Quality to be measured.
8. **Ask your history.**
   - `SpotlightSearchTool` (27) gives the on-device database assistant's model the app's own protected index. "When
     did I last restart nginx on alpha?", "which query did I use for late orders?"
   - Draws on command history and saved queries, which are on-device today. Opt-in, `.complete` protection,
     on-device model only.
9. **Open and Find without the app's name.**
   - What: `.system.open` and `.system.searchInApp` (27.0), the only schemas any app may adopt ("Open alpha", "Find
     build").
   - Entity card snippets (27.3) for a machine: services, what's running, Connect.
   - Focus filters: Work shows Production; Sleep quiets bells except the build machine's "needs you".
10. **Siri AI app skills** (27.3 preview: `SKILL.md` per skill, tool intents). A "deploy check" skill: open the
    workgroup, run the read-only query, summarize. Catch: development builds and internal TestFlight only, and any
    tool intent takes App Shortcuts away from Siri. A spike, not a release.

## State
DOCS (2026-12-11): fixes 1–4 done and tested; see "Implemented" above.
- **Seventh run (final code):** both tests pass; the intents test took 15.5 s and the names test 27.4 s.
- **Unit tests:** 26 pass.
- **macOS and visionOS:** Debug builds succeed (`<work>/siri-audit/build-mac-vision.sh`), and their metadata matches
  iOS: What's Open auth 2, allowedTargets on the opening intents. The Mac build was unregistered from Launch Services
  afterwards.
- **Devices:** none. He declined; the headset already had 0.4.700 (700).

**Committed and pushed at his word** ("yes commit and push", 2026-12-11), with this note and the 0.4.700 ship
note's live checks.

**Next**
- He may pick among the ten proposals.
- Ship it in a build only at his word; no device has it.
- Not verified: Siri's spoken phrases, the widget picker on a device, and What's Open's unlock prompt on a device.
