# The terminal host stops when several local terminals start tmux at once

2026-12-21. The owner asked whether a daemon manages tmux; the host (D66, D115) was missing on his Mac while tmux ran,
and he asked why ("yes, find out why the helper stopped"). Then the fix, at his word ("I do, yes, then test it!"); no app build or install.

## Observed on the Mac
- tmux ran as the host starts it (`tmux -u -D`), parent 1, every session alive. No host process, and launchd had no
  `com.glasspowertools.tmux` job. The job file and tmux's socket were written in the same second.
- `exit-empty` was on, which the host sets once the first session exists: a host had got as far as waiting on tmux.
- macOS held tmux, and each shell sampled, responsible for itself, not Glass Power Tools.
- No command that ends the host in the 232 agent transcripts changed since 2026-12-17. The system log kept nothing about the job.

## Cause (reproduced)
`MacTmuxService.ensureServer` checks for a server, then takes the job out (`launchctl bootout`), writes it and loads it,
with nothing keeping two callers apart; `confirmed` guards only a timestamp. Terminals reopening together all see no
server. A later caller's `bootout` ends the host the first one started. The job has `AbandonProcessGroup`, so tmux
stays. The replacement host's own `tmux -D` finds the socket taken and ends, and the host with it.

A probe compiled from `MacTmuxService.swift`, `MacTmuxHostCopy.swift` and GlassTerminalHost, private socket and label
(`<work>/host-race`), rounds in which tmux was left without its host:

| Callers | macOS 26 VM | macOS 27.3 VM |
|---|---|---|
| 1 | 0 of 4 | 0 of 3 |
| 2 together | 6 of 6 | 5 of 5 |
| 2, 8 ms apart | 0 of 5 | not run |
| 8 together | 6 of 6 | 5 of 5 |
| 8, 15 ms apart | 6 of 6 | 5 of 5 |
| 30 together | 4 of 5 | not run |
| 50, 4 ms apart | 4 of 4 | 3 of 3 |
| 8, one at a time (a lock) | 0 of 6 | 0 of 5 |

No session was lost in any round.

## Not explained
In both VMs the job was left loaded and stopped; on the Mac it was not loaded at all. When the host ended there is not
known. The race is the likely cause, not a proven one for that launch.

## Fixed (2026-12-21, committed, pushed 2026-12-21; in 0.4.726, 2026-12-23)
- `MacTmuxService.ensureServer`: a caller that finds no server takes a turn (`turn`), looks again, and only then takes
  the job out and loads it. A running server is still found without a turn.
- Callers waiting while a start fails take that failure (`failed`), so many terminals don't each wait out 3 seconds.
- `stopServer` takes the same turn.
- Tests: `together` and `togetherRefused` in `MacTmuxServiceTests`. No turns, no second look and an unshared failure
  each fail at least one. Full unit suite passes. The suite's live launchd test skips inside the owner's tmux.
- The probe rebuilt from the fixed source, macOS 27.3 VM: the host kept in 29 of 29 rounds (1, 2, 8 and 50 callers);
  the old code beside it lost it in 3 of 3. Not rerun on macOS 26, and not tried in the whole app.
- A server already without its host can't be given one; it gets one when tmux next starts under a build with the fix.
