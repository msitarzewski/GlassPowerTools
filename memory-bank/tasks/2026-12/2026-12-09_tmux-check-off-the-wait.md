# The tmux server check no longer waits on a busy server (2026-12-09)

## Ask
The independent check of 0.4.698 found the first 0.4.698 instance on his Mac stopped responding for 18 s at 16:15 on
12-08 ([ship note](2026-12-08_ship-0.4.698.md), Open). Told what it was, his word: "yes fix it. I see a hang
sometimes... I think this is it. It's disrptive to the workflow :)".

- **Owner:** this session. **Authorized:** the fix, its tests and records; a Mac build installs when ready (his
  standing rule). Commit, push and release wait for his word.
- **Files:** `Sources/GlassTerminal/macOS/MacTmuxService.swift`, `Tests/GlassTerminalTests/macOS/MacTmuxServiceTests.swift`.

## What it was
A local pane's view builds its process configuration in `body` (`MacLocalTerminalPaneView.localConfiguration` →
`MacLocalTerminalConfiguration.resolve`), and `resolve` has the server run under launchd first
(`server.ensureRunning` → `MacTmuxService.ensureDefaultServer` → `ensureServer` → `serverRunning`), which ran
`tmux -N list-sessions` on the main thread through `MacLocalTmux.run` → `GlassSpawn.output`, with no time limit
(`timeout: nil`). A ten-second confirmation limited how often, not how long. tmux answers when its server takes its
turn; a busy server (agents writing a lot of output) kept the app waiting.

**Evidence, all 101 samples the hang watcher took on his Mac from 2026-11-08 to 12-08**
(`<work>/hang-watch/spawn-callers.py`): main-thread time inside a program the app ran and waited for was this check in
16 hangs, 1,308 samples in all, among them 536 samples on 12-02 (18% of that hang) and 700 on 12-08 (54%). The only
other caller was `MacAgentTabs.recordLinks` at launch (40 samples in two hangs).

## Reuse and the standard it follows
tmux's own client decides whether a server runs by connecting to its socket: only a refused or missing socket starts
one (tmux 3.8 `client.c` `client_connect`, read from the 3.8 tag). A listening socket takes a connection whether or not
the server gets to it, since the kernel queues it. The socket's path follows tmux 3.8's `main` and `make_label`
(`tmux.c`): `-S`; else, with no `-L`, `TMUX` up to its first comma; else the first of `$TMUX_TMPDIR` and `/tmp` that
`realpath` resolves, `tmux-<uid>/`, and `-L`'s label or `default` (`TMUX_SOCK` is `"$TMUX_TMPDIR:" _PATH_TMP`,
`tmux.h`). Source fetched to `<work>/tmux-src-3.8/`.

## The change
- `MacTmuxService.serverState` → `ServerState` `.running` / `.absent` / `.unanswered`: a socket that takes a
  connection is a running server, with no program run and no wait (`acceptsConnection(socket:)`, `socketPath`).
  Otherwise tmux is asked as before, for at most `answerTimeout` (1 s) (`askServer`, `GlassSpawn.run` with a timeout).
- `ensureServer` leaves an unanswered server alone (`Outcome.unanswered`): no job written, no `launchctl bootout`. A
  bootout ends a running server and every session in it (the live test's "Taken away, the job's server ends with it"),
  so a slow answer must never read as none. `ensureDefaultServer` counts it as confirmed, so it isn't asked again
  for ten seconds.
- `serverRunning` is now `serverState == .running` (the live tests' waits).
- Notices: tmux saying its server runs while its socket took no connection (the path not where expected), and tmux
  not answering in time.

## Checks
- `MacTmuxServiceTests`: 9 pass, the live one skipped on his Mac (`LiveTestGuard`). New: a connecting socket
  is a running server with neither tmux nor launchctl run; an unanswered server is left alone; the socket path against
  tmux 3.8's rules (links in `/tmp` and `TMUX_TMPDIR` resolved); a real listening socket that never accepts takes
  connections at once, and refuses once closed, missing, a plain file, too long or empty; tmux's own answer with fake
  `tmux` scripts (status 0, status 1, silent past the limit, missing); a busy server (listening, never answering) found
  running at once though the stand-in tmux would wait 30 s.
- **Each bites** (`<work>/tmux-check/bite.py`, source restored and hash-checked): the socket shortcut dropped, an
  unanswered server taken for none, the time limit dropped (0.4.698's behaviour), `realpath` dropped, a socket file
  taken for a server: each fails the tests named for it.
- **The real app in the test VM** (`<work>/tmux-check/hang-vm.zsh`, tmux 3.8, local tabs in tmux under launchd): the
  VM's server stopped with SIGSTOP (it takes connections and never answers), the window resized so the pane's view is
  drawn again, the app pinged as the hang watcher pings it (an Apple Event, 3 s).
  - Before (the VM build of 12-06, whose `MacTmuxService.swift` and `GlassSpawn.swift` are 0.4.698's): six pings
    stuck over 30 s; sampled, 100% of the main thread in `serverRunning` → `GlassSpawn.run` → `read`, from
    `MacLocalTerminalPaneView.localConfiguration`, the stack of his 12-08 hang; answering again in 0.02 s once resumed.
  - After (built from this change, the new strings found in the binary): six pings answered in 0.01 to 0.02 s with
    the server stopped; the same server process and both sessions afterwards; launchd's job unchanged.
  - No server: the VM's server ended; the app started one under launchd ("started under launchd"), a new tab
    attached to it, the app answering throughout.
- Full package (`swift test --disable-keychain --scratch-path <work>/spm-probe`, Xcode 27.3): **4,049 pass**, none
  fail (the 4,043 of the 0.4.698 run and the six new), 141 s; the terminal target's 1,619 in 23 s.

## Observed, not changed
- With the server ended, a closing pane's view ran the check within seconds and started a new server before any new
  tab asked (the VM, 12-09). Not new: the check has always started a server it finds absent.
- Other main-thread tmux calls with no time limit, none of them in the samples as a long wait: `MacAgentTabs.recordLinks`
  at launch (two per worker tab, 15 and 60 s after launch), `MacAgentTabs.lacksCommand` from a pane's notice (only
  while the `glass` command isn't installed, cached per session), and a new tab's `MacLocalTmux.allocateName`
  (listing and claim). Each would wait on a busy server too.
- macOS wrote five CPU reports for the app (12-03 three, 12-06, 12-08), main-thread layout in their sparse stacks.

## Toolchain
Xcode changed overnight: `/Applications/Xcode.app` is 27.3 (27C47), Xcode-beta is gone, and 27.3's Metal toolchain
was not installed (SwiftTerm's shader failed to build); downloaded with `xcodebuild -downloadComponent MetalToolchain`
(27C47, 839 MB).

## State
DOCS. **0.4.699 on his Mac** (the Mac alone; the change is macOS code): Release from the working tree with Xcode 27.3,
the fix's strings in the binary, installed 11:19 and read back 0.4.699 (699), the installed executable the built one;
no crash reports; his tmux server the same process as before (started 12-08 20:15), all six windows reopened; no
notice from the check as they reattached, so it found his server by its socket, at the path tmux uses. The hang
watcher watches it. The Duo and the headset keep 0.4.698. Uncommitted: the fix, its tests and these records.
