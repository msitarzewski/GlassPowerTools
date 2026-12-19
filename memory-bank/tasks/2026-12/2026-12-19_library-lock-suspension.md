# The host library's lock held across suspension (0xdead10cc on the Duo) — 2026-12-19, 0.4.709

## Task
- **Found:** installing 0.4.708 on the Duo at his "try now" (08:44), its crash reports were read as the install
  procedure asks. One was new to the records: `Glass Power Tools-2026-12-18-095805.ips`, 0.4.706, `EXC_CRASH SIGKILL`,
  termination namespace RUNNINGBOARD, code 3735883980 = **0xdead10cc**. The two older reports still on the Duo were
  the same: 12-14 04:31 (0.4.700, the released build) and 12-15 13:32 (0.4.701). Copies in `<work>/duo-crash-1218/`.
- **What 0xdead10cc means:** the system ended the app because it was being suspended while holding a file lock in a
  shared (App Group) container. Apple's remedy: hold background time (`beginBackgroundTask`) across the lock.
- **Where:** in every report one thread is inside `HostCatalogStore.transaction`, from `GlassShellModel
  .synchronizeCatalogOnce` (through `merge` on 12-14 and 12-15, `snapshot` on 12-18). `transaction` takes an
  exclusive `flock` on `hosts.json.lock`, in the App Group container (`group.sh.glas.shared/GlassHostCatalog/`), for
  every read and write. Nothing in the app held background time. The silent push handler
  (`GlassPushDelegate.didReceiveRemoteNotification`) returns `.newData` as soon as it has posted the notice, so the
  sync it starts runs while iOS is putting the app away; when the suspension lands inside `transaction`, the app dies.
  The main thread in each report is idle in its run loop: the app was in the background.
- **Authorization:** his "try now" was for the Duo's install; the fix is within the standing authorization for
  defects found while testing (local edits, tests, builds, installs). Not committed.

## What changed
- `Sources/GlassHostCatalog/HostCatalogStore.swift`: `HostCatalogSuspensionGuard` (a `begin(reason) async ->
  give-back?` closure) and `HostCatalogError.suspending`. `transaction` asks the guard **before** opening the lock file
  and gives the time back **after** the unlock and close (its `defer` declared first, so it runs last). When the guard
  answers nil, no lock is taken and `.suspending` is thrown. The store's operations became `async` (the guard asks on
  the main thread); callers already awaited them, being an actor's.
- `Sources/GlassShell/GlassCatalogSuspensionGuard.swift` (new, UIKit only): `HostCatalogSuspensionGuard.application`,
  a named background task ("Glass Power Tools host library") begun on the main actor and ended once, by whichever comes
  first, the store's give-back or the system's expiration. A refusal (`.invalid`) is honoured only in the background;
  in front the app goes ahead (it is not suspended there).
- `Sources/GlassShell/GlassShellModel.swift`: every store the shell makes comes from `catalogStore(at:writerID:)`, with
  the guard on iOS and visionOS and none on macOS; `.suspending`'s message: "The host library was left as it was
  because the app was going to the background. Open the app and try again."
- `Tests/GlassHostCatalogTests/HostCatalogSuspensionTests.swift` (new, 2 tests).
- `RELEASE-NOTES.md`: 0.4.709.

## Found and fixed on the way
- **The first guard broke the library outright.** It captured `UIApplication.shared` when the store was made; the
  model is made in the SwiftUI app's `init`, before UIKit makes the application, so every call went to nil and came
  back 0 (`.invalid`) and every read was refused. The iPhone simulator showed it at once: "The host library could not
  be read: … going to the background" over an empty library (picture `<work>/suspension-sim/launch-small.png`). The
  unit tests could not see it (no UIKit in the package tests). Fixed by looking the application up on the main actor
  at each request, and by honouring a refusal only in the background. Recorded in the guard's doc comment.
- The compiler (Xcode 27 toolchain) failed with "failed to produce diagnostic" on a long closure and on a ternary
  choosing `nil` or `{}` for an optional `@Sendable` closure; split into named functions and a named no-op.

## Validation
- **Unit:** `HostCatalogSuspensionTests` — each read and write asks for time with the lock free and gives it back with
  the lock free, a throwing one too (a recorder that tries the lock file with `LOCK_NB` at both moments); a refused
  hold takes no lock (no lock file, no library file made) and leaves the library's bytes as they were. Five breaks,
  each caught, before and after the async change (`<work>/bite-suspension/bite.py`): guard after the lock, give-back
  before the unlock, refusal ignored, guard never asked, give-back skipped when the body throws. All 24 catalog tests
  pass; **full package suite 4,140 pass, 0 fail** (`<work>/full-suite-709.log`).
- **iPhone simulator (iPhone Duo, iOS 27.2, Debug):** the library loads; the system log shows seven background tasks
  named "Glass Power Tools host library" created and seven ended, about a millisecond each, no refusals, no ends of an
  unknown task, no 30-second warnings. visionOS simulator build succeeds.
- **Not shown:** the background path itself (a transaction while the app is being suspended). The simulator has no
  iCloud account, so a sync stops before it reads the library. The proof is the Duo staying free of 0xdead10cc
  reports from 0.4.709 on.

## Builds and installs
- 0.4.709 Release for visionOS, iOS and macOS (`<work>/build-709.sh`, snapshot `<work>/snap-709`, the fix checked in
  it): all three succeeded. His Mac 09:11:45, read back 0.4.709 and running, no crash report, build copies out of
  Launch Services (3 removed). The headset 09:11:47 and the Duo 09:11:52, both read back 0.4.709 709; the device
  install now lists each device's crash reports (`<work>/install-709-devices.zsh`): none on the headset, only the
  three above on the Duo.

## The push waits for its sync (his word, 2026-12-19 11:4x: "yes, make it wait for the sync")
- **Before:** the push handler returned as soon as it had posted the notice, so a background sync was usually put away
  mid-way and finished when the app next ran (safe since 0.4.709's guard, but late).
- **Now:** `GlassPushDelegate` (iOS, visionOS) awaits `GlassRemoteChangeReceiver.handleRemoteNotification(_:
  waitingUpTo: pushWaitLimit)` — 25 s, inside the 30 s the system gives a silent push — and answers `.newData` after.
  The notice carries a `GlassRemoteChangeDelivery`; every listener holds it from the moment it is posted and releases
  it when done with it (synced, or passed over as another library's). The holds are taken **inside `post`**, by a
  synchronous observer (`GlassRemoteChangeReceiver.notices()`, an `AsyncStream` fed by `addObserver(queue: nil)`),
  replacing `NotificationCenter.notifications(named:)` in both listeners (the library's sync and the layout's): a
  listener still in an earlier sync would take the push's notice late, and the push would find nobody holding it.
  The limit starts once the push is waiting, so it can't pass before there is a wait. The Mac's handler is unchanged
  (posts and returns). Logged: how long the push waited, or that its syncs were still running at the limit.
- **Unchanged on purpose:** a push that launches the app from nothing arrives before the listeners exist (they start
  after the subscription is confirmed), so it does nothing, as before; the library loads and syncs when a window opens.
  Starting a sync before the library has loaded wasn't something to change without a reason.
- **Tests** (`GlassRemoteChangeTests`, 9 at first, 11 after the next item; a backend whose fetch can be held shut): the push waits until the
  sync it started has finished; a push that comes during a sync waits for that sync and its own (fetches +2); a push
  stops waiting at its limit (watched, not trusted to end); a notice for another library is let go of at once; a
  delivery counts its holds, a limit already passed, a release too many. **Five breaks, each caught**
  (`<work>/bite-push-wait/bite.py`, files restored byte for byte, restored run passes): the push answers at once; the
  hold taken by the listener rather than inside `post`; released before the sync; a passed-over notice never
  released; a limit that never ends a wait. The first round missed two (`run1/`): the hold-in-listener break (the
  listener won the race; the mid-sync test was added for it) and the endless wait, which hung the run under
  `.timeLimit` instead of failing (a continuation ignores cancellation; the waits are now watched with a deadline).
- **The full suite found a defect the target alone didn't** (2026-12-19): "A push waits until the sync it started has
  finished" failed in every GlassShell run (3 of 3) once other tests' libraries had come and gone: its notice was
  "held by 2 of 3". A listener whose library was gone returned from its loop and left its stream behind, and the stream's
  observer went on holding **every later push** until the limit. In the app, a window's library that closes would have
  made each later push wait out the 25 s. Now `notices(for: owner)` holds only for notices the owner acts on (its own,
  or every library's), ends at the next notice once the owner is gone, and the listener releases what is queued until
  it ends (`continue`, not `return`). New tests: a library that's gone holds no push; pushes queued as their library
  goes are let go (the second one is the one a stopped listener would hold). The test's barrier now waits for the
  model's own delivery to finish rather than counting posts, which waited for good on notices posted before the
  listener started. **Six breaks, each caught** (`run4/`; the sixth, the listener stopping when its library is gone,
  missed in `run3/` until the queued-pushes test). GlassShell: 513 tests pass, twice.

## The rest of the full suite (failures are never load)
- **"ten terminals on a machine nothing answers, the real way"** failed at 26.4 s against a 25 s bound (15.2 s alone).
  A sample of the test process (`<work>/terminal-stall/sample-early.txt`) showed no stall but a busy main thread: 474
  of 720 samples in other tests' main-actor code, most of the rest in Core Animation flushing their hosting views, and
  1052 of 1691 tests finishing at about 11 s. The pass waits its turn on the main actor before it dials, and the clock
  counted the queue. The test now counts what it claims: one terminal dialled (a dialling terminal records
  `lastConnectionDiagnostics`; `takeFailure(from:)` doesn't). Broken so every terminal dials: "10 of the ten dialled,
  in 150 s", fails (`reach-bite.py`). Eight GlassTerminal runs in a row: 1691 pass each time.
- **`exitedLocalPTYRestartsInTheExistingTerminal`** failed now and then (once here, once in an earlier log, otherwise
  0.3 s): a shell that exited 7 read as another status. Cause in SwiftTerm, fixed as **S9** (`Packages/SwiftTerm/
  PATCHES.md`): the exit event can come before the child can be collected (6 in 18,000 under load,
  `<work>/terminal-stall/note-exit-probe.swift`), and `waitpid(WNOHANG)`'s empty answer was reported as status 0 — a
  clean exit, so a killed shell could close its pane — with the child unreaped. `LocalProcessExitStatusTests` (5);
  three breaks each fail (`s9-bite.py`). SwiftTerm's whole suite: 91 XCTest and 788 Swift Testing pass.
- **Second-model reviews** (his offer, 2026-12-19; findings in `<work>/reviews/`).
  - **codex, the push wait** (Agent Room c7cb532c): no critical or high. Fixed: (M) a read asked for just before a
    layout pass began was dropped (`GlassLayoutSync.synchronize` cleared the request as its first pass began, so a
    push could be let go with no layout read; the library's sync is safe, every pass of it reads); (M) the limit
    counted from when its timer task ran, now a deadline taken as the push arrives (`finish(by:)`; no break for it,
    it needs a late timer); (L) the layout listener's release had no test (`GatedLayoutBackend`); (L) the
    other-library test passed with a hold let go of on taking (now `holds == 0` at once, and an exact fetch count).
    Left: (L) a listener outlives a gone model until the next notice: the app makes one model for its life. Nine
    breaks, each caught.
  - **agy, S9** (3f9e647a): (H) the exit handler read `shellPid` when it fired: end of file, then a restart, then the
    first process's exit event, read the second (running) process; with the blocking wait that would have held the
    main queue until it exited. Fixed: the handler carries its own process ID, cancels its own source, reports only
    for the current process. (M) the blocking wait ran on the main queue: now on a utility queue, back to report.
    (L) "Starting" shown for an ended process with no status, and Reattach hidden: `hasExited`,
    `MacLocalTerminalStatus` (two breaks caught). (L) 0 or -1 never waited on. Tests rewritten (9; five breaks
    caught). Left: (M) the host reaping without cancelling the monitor could meet a reused process ID: the stale
    monitor fires on the next main-queue turn and finds nothing; reuse in that turn needs the ID space to wrap.
  - **Second rounds, both: no high or medium.** codex (lows, all taken): the layout test could pass on the
    library's hold (now an addressed notice with both gates shut: 2 holds, the library's opened first, 1 hold left
    while the layout reads); gates reopened by `defer`; the first-pass test counts passes too (one pass, not two); two
    waits on one delivery tested; `finish(by:)` documented as saying which came first, the last release or the
    timer. agy: the end-to-end exit test is macOS only (Linux makes no exit source); a cleanup wait retries EINTR;
    the background hop, the weak capture and the self-cancel checked sound (agy ran them on this toolchain).
    After: GlassShell 516 pass, nine breaks caught again (`run6/`); SwiftTerm 91 XCTest and 792 Swift Testing pass.

## Status
On his Mac, the Duo and the headset as 0.4.709. Uncommitted, not released. Watch: any new 0xdead10cc report on the
Duo or the headset.

0.4.710 (the push wait, S9, the status words and the reach test, with the pointer from `2026-12-02_vision-pointer.md`):
on his Mac 13:33, read back 710, tmux's 24 sessions kept, no crash reports. The Duo and the headset were unreachable;
`<work>/install-710-devices.zsh` retries for an hour. On a device the push wait is not yet seen.
