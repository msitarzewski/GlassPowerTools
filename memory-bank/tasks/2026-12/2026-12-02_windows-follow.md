# Windows follow each other, kept on the tmux host (D113 phase 2) — 2026-12-02

**Owner:** the coordinating agent. **Authorization:** the owner, 2026-12-02, after his "is iPhone out of sync? … note
how each device is separate?" and "Less than Mac leads, but more the tmux host leads", of the list offered him: "Yep, do
these": windows following each other across his Mac, iPhone and headset with his Mac's tmux keeping the windows; Active
naming each window as its own device does, and the machine's line on rows open here; and the Vision Pro pointer's
check. Linux hosts stay a future upgrade (B-F58, `2026-12-02_linux-hosts.md`).

## Plan

**The host keeps each window.** Every Glass tab in tmux is a session; the window it is in is kept on the session as user
options beside `@glass-name`: `@glass-window` = `<window id>:<place>` (or `none`: closed out of every window), and
`@glass-window-name` = the name the window was given (unset for none). Every device's listing reads both
(`TerminalTmux.listFormat`), the Mac's own included. A window's id is the one every copy of it shares: the window it
was first kept as.

**Each device follows** (`TerminalWorkerFollower`'s pass, one listing a machine every few seconds, over a terminal
already connected): for each of its windows, what it holds now, what the host says, and what the two last agreed on.
- Changed here since they agreed (a tab added, moved in, closed, the tabs reordered, the window renamed): written to
  the host. A tab closed here is closed out of the window everywhere (D113: "Closing a tab … closes it everywhere"; its
  session keeps running, under "Not in a Window"); a tab moved to another window here is that window's.
- Changed on the host (another device did it): done here, quietly — never bringing a window forward or switching the
  tab shown: tabs added, tabs closed (detached), reordered, renamed.
- Nothing agreed yet (a launch): the host's word wins; a session no window has yet is kept as this window's, by the
  machine's own Glass (a Mac's local sessions) at once, by another device only once nothing has claimed it for a while
  and only if the host runs no Glass of its own.
- A machine that didn't answer changes nothing for its sessions. Tabs not in tmux are left as they are.
- Not in this build: a window from another device opening here by itself (it stays in Active with Open); closing a
  window everywhere and Reopen Last Closed Window (phase 3). Closing a window here leaves it open on the others.

**Active**: one group for a window open on several devices, with each device's icon; its name the window's; a session
open here in a group says its machine's line (folder · branch · used), not this device's tab's.

## Built (0.4.687, in progress)

- **The host's words** (`TerminalTmux.swift`): `@glass-window` = `<window id lowercased>:<place>` or `none`, and
  `@glass-window-name`, read by `listFormat` (now 20 fields; fields 17–18) into `Session.window` / `windowName`.
  `WindowPlace` (`.window(id, place:)`, `.noWindow` — not `.none`, which an optional place reads as nil),
  `WindowKeep`, `windowArguments` (argv; a claim is `if-shell -F '#{?@glass-window,0,1}'` so it sets only where none
  was, for names safe inside if-shell's command), `windowCommand` (`sh -c`, ends `echo __glass_windows_kept__`).
- **The planner** (`TerminalWindowFollowing.swift`, pure): per window here, what it holds, what the machines keep and
  what the two last agreed. Changed here (a tab arrived since the last pass and wasn't brought by following; closed
  and in no other window here; reordered; renamed) → the whole window written. Changed there → done here: closed
  (kept in another window or `none`), brought in, reordered, renamed. A launch (first pass) takes the machines' word.
  Claims (a session in no window): this Mac's own tmux at once; a session made in the last 2 min at once; otherwise
  after 30 s, or 2 min where the machine's own Glass runs (`app.isRunning`), always set-if-unset, and nothing is
  agreed until the next pass reads which window won. A brought tab waits 60 s, then is declined for 10 min. A refused
  write restores the window's agreed base and what it had seen, so it is found and written again. A machine that
  doesn't answer keeps its sessions' agreed places. Two windows here as one: at a launch the second is left
  unfollowed; later (Move to New Window) it is its own window.
- **The pass** (`TerminalWorkerFollower`): one listing a machine every 8 s serves both agent workers and windows;
  gated on Same Windows on Every Device, `layoutReady` / `hasSettled`, not while quitting. Writes: the Mac's own tmux
  by argv (`MacLocalTmux.Server.keepWindows`), a server over a connected terminal (`runTmuxCommand`, marker checked).
  Done here quietly: Mac (`MacWorkspacePreviewRegistry.Following`: add with `selects: false`, close as Close Tab,
  `removePane` for a split tab's pane, `arrangeTabs`, `followedName`), elsewhere (`closeSession(inWorkgroup:)`,
  `moveSession`, `renameWorkgroup`); adds through `Request.followTmuxSessions` (no window forward, the tab shown
  stays, failures logged).

## Active: one window on several devices, and the machine's line

- Each window publishes the window it is (`GlassLayoutSnapshot.Window.sharedID` → `GlassLayoutWindow.sharedID`,
  optional, schema 1; republished when it changes). The follower's `sharedWindows` is observed (`@Observable`, the rest
  `@ObservationIgnored`), so the layout republishes when a window is first agreed.
- `GlassActiveLayout.groups`: a window whose `sharedID` is already listed under a machine is taken into that group
  (`GlassActiveGroup.merging`): each device's icon (`devices`), the rows it holds that the first doesn't, the union of
  what Open opens, this device's own entry. Here first, then Macs, so the name is this device's, else a Mac's.
- A tab open here carries its machine's line for its session (`GlassActiveGroup.lines`, by `GlassOpenSession.id`):
  `GlassActiveSessionRow(line:)` shows it instead of the tab's own ("Connects when opened"); VoiceOver says it too.
- The group header draws an icon per device; VoiceOver: "Window on this MacBook Pro, Workshop, and Vision Pro".
  Search finds a group by any device it's open on.

## Validation

- **Planner, 20 tests** (`TerminalWindowFollowingTests`: a simulated host taking `windowArguments` as tmux does,
  `onlyIfUnset` honoured, refusing on demand; devices passing in turn). 17 rules each undone and seen failing
  (`<work>/follow-mutations/run.sh`, results.txt): the first run had one rule no test caught (a declined
  tab asked for again in the same pass), the test tightened; one mutation wouldn't build (a `|` in the rule split the
  script's fields), rewritten; both then bit. Sources restored, no residue.
- **Active, 3 tests** (merged groups, publishing `sharedID` with an earlier build's record reading, search by any
  device). 8 rules undone and seen failing (`active.sh`, active-results.txt). Sources restored.
- **Whole package:** everything passed (1,559 + 483 + the other bundles) except the first draft of the merged-groups
  test, which keyed the line by row id where the view looks by session id; the code was changed to key by session id.
- **Live, the test VM's tmux 3.6 over SSH** (`LiveTmuxTests.windowsKeptOnTheHost`): kept and read back through
  the listing's fields 17–18, a name with `; ` inside and `;` at its end; a claim through `if-shell -F` set only where
  unset; `none` taking the name away. **Found:** a run naming a session that ended since the listing exits 1: tmux
  stops at that command (what follows isn't kept) and `execute` throws rather than returning without the marker. The
  app's write already reads a throw as refused (`try?` → not kept), so `settled` restores and the next pass writes
  again from a listing without it; the test now says so. The suite's other live tests left a `gpt-live-` session on
  the test VM at each run (the kill was a deferred task racing the connection's close); the control-mode test now ends
  its session before closing. The test VM was left with no tmux server.
- His tmux: 18 sessions before the whole-package run and after.

## Independent review of the executors, and what changed (2026-12-02, evening)

An independent read-only review (code, not conclusions, handed over) traced ten findings; each was checked against the
code here before acting:
1. **A tab opened while its machine didn't answer was closed** once it did (its arrival used up by `lastSeen`): opening
   a detached session from Active into a new window on a phone, the tab still connecting. Now an arrival not yet
   looked at waits (`State.arrivals`); a window nothing in which was there before it arrived is new at a collision.
2. **An agent's worker could be brought twice** (the worker follower's request and following's add in one pass): the
   workers being brought count as being added (`follow(bringing:)`).
3. **A quiet add on iPad or Vision Pro showed each added tab** (`appendSession` selected it), then put back a tab read
   before the awaits: `appendSession(selects:)`; the launch moved to `TerminalWorkgroupOpening.launch` (from the
   Connections page) and the phone's slots put the shown tab back at once.
4. **Following's adds went through the app's requests, which only a focused Connections page takes**: on the Mac they
   waited until the library window was focused, then could repeat. Now done directly (`TerminalWorkerFollower.addHere`),
   skipping any already in the window; the request case `followTmuxSessions` and `addTmuxSessions(quietly:)` are gone.
5. **A session in two windows on one device** was taken from the first by the second; and at a launch a copy holding
   one of a window's tabs could take the window and close a tab. Now such a session follows in one window only
   (the one it is kept for), and of two windows the one holding more of a window's sessions is it.
6. **Two saved entries reaching one tmux** (or a Mac's own tmux and its SSH entry) listed each session twice, and the
   copy was brought in: a session kept there is one session (`sameTmux`: some session on both by name, each made at
   the same second).
7. **Two devices' claims crossing** could close a tab on both: a session kept for this window's own id, which the
   window no longer is, is this device's claim and is written as the window, not closed.
8. **A Vision Pro window closed by hand kept following** (its workgroup stays for Active): left out.
9. **The Mac's window name came from its first named tab**, so a reorder elsewhere renamed it, and a name removed
   elsewhere came back: following names it from its first follow on (`followName`).
10. The gates (quitting, the setting) are checked again before anything is done here; a refused write also restores
    what was being brought in. Closing the last tab of a window closes the window, and so only on that device: as
    designed, said in the help.

**After the review:** 27 planner tests (7 new, one per finding the planner can show) pass; 9 more rules undone and
seen failing (`review.sh`, review-results.txt): the first run left one uncaught (an arrival looked at is done with),
the test tightened to say what is held while the machine is away and dropped once looked at, then it bit. The
terminal bundle passed (1,567). Release builds 0.4.687: macOS built; iOS and visionOS first failed
(`capability.settingsManager` is the runtime's), fixed, then built. Not covered by a unit test: the executors
(`addHere`, the name latch, the gates, the workers' seeding), which the second review reads.

## Second independent review, and what changed (2026-12-02, night)

Seven more, each checked against the code before acting:
1. **A Vision Pro window closed by hand and opened again undid what other devices did meanwhile**: left out, it lost
   what following knew, so back, every tab read as opened here and was written over the host. Now such a window rests
   (`plan(resting:)`): its state is kept, and back it is as it was.
2. **A copy window could take a session another device moved**: Shop here let it go, then the copy holding it read it
   as arrived and wrote it as its own. A session following closed in another window here hasn't arrived in a copy
   (`closedElsewhere`); the copy lets it go and the window it is in now brings it. (The reviewer's other suggestion,
   every tab seen, was tried and dropped: it broke a session closed by hand in Shop staying in the copy's window.)
3. **An agent's worker brought twice** when following brought driver and worker behind: on the Mac a pane not started
   isn't a terminal yet, so the worker read as missing and the request brought a second, window forward. The Mac's
   held panes now include those not started (by intent), and a worker following is bringing or connecting isn't asked
   for.
4. **Following's tabs made an ended session again**: a tab brought in behind, its session `exit`ed elsewhere before it
   was shown, made a new empty one, claimed and spread. Its tab now knows when the session was made
   (`TerminalTmuxTarget.created`, the Mac pane's intent; `launch`/`makeSlots(made:)` off the Mac): it only joins.
5. **A refused write lost this pass's adds** (`settled` put back the earlier set): merged.
6. **Two devices' crossed claims could stay split** when their tabs were in different orders: the tie in
   `derivedWindow` went to the first tab's window; now to the lesser id, the same on every device. The device whose
   own id wins still closes the other's claimed tab once and brings it back the next pass (known).
7. A slow connection (iPad, Vision Pro) outliving the 60 s add window read as opened here: sessions still connecting
   stay being brought in (`launching`). And at a Mac relaunch a name another device removed came back (the Mac took
   its tabs' name): at a launch a window the machines keep has their name, none included.

**After the second review:** 32 planner tests and the open-together suite pass (35); 15 rules undone and each seen
failing (`review.sh`, review2-results.txt): one first ran against text the merge had replaced, pointed at the merge,
then bit. One test's fixture changed with the tie rule (`aCopyHoldingOneOfAWindowsTabsCantTakeItAtALaunch`: the copy's
other window given a greater id, so the copy's tie still goes to Shop and the test still says what it is for). The
whole package suite passed, 3,962 tests; his tmux session count the same before and after. A whole-suite run straight
after the first mutation script once tested a mutated build (the script left the last mutation built): the scripts now
rebuild from the restored tree at their end.

## Third independent review (narrow: the second round's changes), and what changed

Found sound: the tie rule, and tabs only joining (joinsOnly takes the join-only attach, matched by name and creation;
existing callers unchanged). Five more, each traced here before acting:
1. **A window back from resting could keep a stale copy**: while it rested, another window here took one of its tabs
   (the Mac moved it); back, that tab followed in the other window and the copy stayed, then blocked the other
   window's close being written and was read as arrived, undoing the move. An agreed session now followed in another
   window here and kept for it is closed in this one (`movedAwayCopies`).
2. **A first look brought in what was being brought already** (an agent's workers; tabs still connecting): the
   first-look branch now skips `adding`, as the agreed one did.
3. **The launch name rule held only when the window's machines answered the very first pass**, which off the Mac
   they rarely do (a terminal must be connected): now per window. At any first look of a window the machines keep,
   nothing done to it here, their name wins, none included, unless the window's own claim is being read back
   (`State.claiming`: claims don't carry the name, which is written once agreed). Known: a window claimed and quit
   within those two passes (about 16 s) comes back without its name.
4. **`closedElsewhere` applied to any window**: a tab opened from Active within the pass after following closed it in
   another window would have been closed. Now only a copy held at the last pass (`State.copies`).
5. **A refused write kept given-up adds forever**: `settled` keeps only those younger than the settle time
   (`Plan.now`).
Known, not changed: while a Vision Pro window rests, its id isn't reserved; one opened from Active meanwhile can be
that window, and the rested one, back, is then a copy left as it is.

**After the third review:** 39 tests pass (following and open-together); every planner rule undone fails a test on
the final code: the reviews' 20 (review3-results.txt) and the first 17 again (results-2.txt; four repointed at lines
the reviews rewrote, then each bit). Whole package suite 3,966 passed, his tmux session count unchanged across it.
Release 0.4.687 built for all three (executables newer than the last source change; the planner compiled in each log).

**Installed 2026-12-02 22:22:** Mac (running 0.4.687 (687)), headset and iPhone read back 0.4.687 (687); no crash
report on the Mac. The Mac's first passes: "kept 28 session(s)" (its claims), then 26 (the agreed windows with their
names), then quiet. Read-only count on its tmux: all 28 sessions kept, in 4 windows, 3 of them named; none unset.

## Validation (still to do)
The iPhone and headset following the Mac once opened (their passes need a terminal connected to the Mac), and his
look: a tab added, closed, moved and reordered on one device showing on the others within about ten seconds, and
Active listing each window once with each device's icon.
