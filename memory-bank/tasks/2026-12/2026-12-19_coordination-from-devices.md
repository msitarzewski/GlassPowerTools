# Allow Coordination from Vision Pro, iPad and iPhone (D124)

**Date:** 2026-12-19 · **Owner:** Claude (Opus 5.5) · **State:** QA (built, unit-tested; not yet on a device)

## Objective and authorization

The owner, on the headset: "I can't create a new terminal on [his Mac] and set it to allow agents. In fact I can't see
that feature at all ... on vision OS to be clear." Allow Coordination existed only on the Mac's own local tabs. Offered
the same switch on the headset and iPhone, with each request signed by a key the Mac keeps in iCloud Keychain, so an
agent on the Mac cannot allow itself: "yes, commit both and build the coordination from the headset and ios" (the
commit was of 0.4.713–0.4.714, `65757dfe`; this work was committed with 0.4.716 as `b1ac90f1`, pushed 2026-12-21).

## Reuse

- The switch and Get Info row: the Mac's `MacWorkspaceView` tab menu order and `TerminalSessionInfoView(coordination:)`,
  which already rendered "Coordination: Allowed"; now passed from `VisionTerminalWorkgroupView` too.
- Transport: the tab's own SSH connection (`TerminalSession.runTmuxCommand`, now with a timeout argument), as listings
  and Get Info's "ask the machine" use.
- The Mac's end: the `glass` helper and its socket (`AgentTabs`, `MacAgentTabsServer`), one more verb, `device`.
- Opening a session on the Mac: `TerminalRunningSessions`' `.addTmuxSessions(_:toWindow:)` / `.openTmuxSessions`, as
  Active's Open does; the window by D113's `@glass-window` and `TerminalWorkerFollower.sharedWindow(of:)`.
- Whether the Mac's app runs: D118's Open Windows file, read by every listing (`Machine.keepsItsOwn`).
- The key: `GlasSecretStore`'s `KeychainOperations` with `KeychainManager.config` (iCloud-synchronized, the app's
  access group).

## Changed files

- New `Sources/GlassTerminal/TerminalCoordinationGrant.swift`: the signed request, nonces, the key.
- New `Sources/GlassTerminal/TerminalCoordinationAsk.swift`: the device's request and its answer in words.
- `Sources/GlassTerminalHost/AgentTabsCommand.swift`: `glass device <signed>`; prints the reply as JSON (sorted keys)
  or `__glass_unanswered__`, always exit 0.
- `Sources/GlassTerminal/macOS/MacAgentTabs.swift`: `fromDevice`, `openForDevice`, `recordCoordination`; the key made
  at server start (logged: "The key for other devices' requests: here").
- `Sources/GlassTerminal/macOS/MacWorkspaceController.swift`: a role change tells `coordinationChanged` (set at launch
  in `glas_shApp.swift`), which writes `@glass-coordination` on the tab's sessions; the launch loop writes all.
- `Sources/GlassTerminal/TerminalTmux.swift`: the listing's `__glass_coordinating__` lines; `Session.coordinates`.
- `Sources/GlassTerminal/TerminalWorkerFollower.swift`: which machines run the app, which sessions are allowed there,
  what was asked from here and not yet answered.
- `Sources/GlassTerminal/VisionTerminalWorkgroupView.swift`: the switch, Get Info's binding, the alert.
- `Sources/GlassTerminal/Models.swift`: `runTmuxCommand(timeoutSeconds:)` (30 s for this request).
- `Sources/GlassTerminal/macOS/MacAppPresence.swift`: remembers this Mac's device id, which with the process names the
  run of the app a request is for; `TerminalWindowFollowing.Machine.appRun` carries it to the follower.
- Tests: new `TerminalCoordinationGrantTests` (13); `MacAgentTabsTests` +10 (the Mac's side, `glass device`, and the deadline).
- Docs: `site/help/terminal-agent-tabs.md` (new section), `RELEASE-NOTES.md` 0.4.715, D124.

## Codex's review and what changed (2026-12-19)

Read-only (`<work>/reviews/codex-coordination-devices.md`). No forgery; the lifecycle around the signature was weak:

| Finding | Change |
|---|---|
| H1 a relaunch forgets spent requests | each request names the Mac app's run (`<device id>/<pid>`, from Open Windows); another run refuses it |
| H2 a stop overtaken by an allow still opening | the Mac takes device requests one at a time, in order (`fromDevice`'s chained task) |
| H3 nothing checked after the wait for a tab | agent tabs on, the same session, exactly one tab, checked again before the role is set |
| H4 a missing creation time accepted | required in the grant; the switch waits until the terminal knows it |
| H5 not bound to one Mac | the run includes the Mac's device id |
| M1 any `ok` believed | the Mac answers with an HMAC over what it did (`proof`); the device needs it for "done" |
| M2 crossing requests from the switch | the switch takes no second request while one is on its way |
| M3 a closed tab's late answer | not changed: it updates the follower's cache by name, which the next listing (8 s) replaces |
| M4 any marker value counted | only `1` |
| L1 nonce kept a second short | kept through twice the lifetime plus a second |
| L2 size measured after splitting | measured first; split at most twice |

Codex's shell would not start in that run, and it fell back to its computer-use tool, reading the files in Finder's
Quick Look on the owner's Mac. A second review of the changes was done by a Claude agent restricted to file reads:
the changes hold (M1 and M4 partly, H1 see below); new, and changed: a Mac that took more than 25 s leaves the tab as
it was (`deviceDeadline`, under the device's 30 s). Recorded in D124 as known limits, not changed: a process id coming
back after the app is killed (the same reach as rewriting the app's saved windows, where tab roles are kept); a stand-in
`glass` refusing in its own words and unsetting the marker; stops as strict as allows; one key for requests and
answers. Outside D124 (agent tabs since phase 2): a program running `glass` inside an allowed tab's tmux session is
taken for that tab; a connection dribbling bytes holds the socket's queue.

## Validation

- `swift test` (macOS): the coordination, agent tabs and listing suites 143 pass; the whole `GlassTerminalTests` 1,723
  with the deadline (its own break, the check removed, caught).
- Breaks, each run against `TerminalCoordinationGrantTests`, `MacAgentTabsTests` and `AgentTabsCommandTests`, each
  caught, the file restored and compared byte for byte (`<work>/kb-green/coord-breaks-2.zsh`, `-3.zsh`): the signature
  check, the time window, the nonce, the worker refusal, the kept window, a missing key replaced, the marker counting any
  value, the run check, the one-at-a-time turns, each of the three checks after the wait, the first creation-time check
  (caught once a test asked that a session made again is never opened), the device's proof check, a proof that leaves
  out allow, and the nonce kept a second short. Before the review: the same first eight, and the command's quoting in a
  real `sh` (an extra argument; no word from a helper too old).
- Release builds 0.4.715 for visionOS, iOS and macOS: see the status lines below.

## Limits and what is not yet seen

- iCloud Keychain carrying the key from the Mac to the headset and the Duo: only on his devices.
- The whole round trip (the headset's switch, the Mac opening the window and allowing the tab, the agent's tabs
  arriving on the headset): only on his devices.
- The request is visible in the Mac's process list while it runs; taken once, and refused by another run, it can only
  do what the person asked. A program of the person's own on the Mac can already rewrite the app's saved windows, or
  unset the display marker, so the key keeps `glass` from being the way in, not more (D124).

## Status

- Release 0.4.715 built for visionOS, iOS and macOS (the Mac once more for the deadline, Mac-only code). Installed on
  the Mac 18:20 (read back 0.4.715, no crash reports, the tmux server and its 31 sessions intact); its log: "The key
  for other devices' requests: here". The installed `glass device` answered two requests the app must refuse (an
  unreadable one, and one signed with another key) with the right words: the helper, the socket, the app and its
  Keychain read all work on the Mac.
- 0.4.715 never reached the devices; 0.4.716 (this work and the agent-tab order fix) did: the Duo 18:57, the headset
  19:34.
- Next: his try on the headset (a terminal on the Mac, Allow Coordination in its menu); if the device says it has no
  key, iCloud Keychain hasn't brought it yet. Committed with 0.4.716 as `b1ac90f1` at his word (2026-12-20), pushed 2026-12-21.
