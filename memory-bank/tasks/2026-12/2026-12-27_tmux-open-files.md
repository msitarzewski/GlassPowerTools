# tmux ran out of open files, and terminals closed without a word

**Asked, 2026-12-27:** many sessions opened from the Vision Pro closed at once; "What are the limits here?", then "fix it
correctly - I'll have to restart soon enough and it can take place then."
**State:** 0.4.731, tested; on the Duo and Vision Pro (2026-12-27) and the Mac (2026-12-28, its tmux and all 59 sessions kept running); committed at the owner's word 2026-12-28. The Mac's tmux takes the new limit when it next starts.

## What happened
- A window of 24 terminals opened on the headset. SSH was sound; one terminal reached tmux, 23 closed over 90 seconds.
  Their sessions were all still running.
- The Mac's tmux server had 254 files open. launchd starts a job with a soft limit of 256, and nothing raised it. A session
  shown by one client costs four, each further client three: about 62 sessions on one device fill it.
- A full server takes no client and makes no session: each try ends "server exited unexpectedly" while the server runs.
  Reproduced in the macOS 26 VM (tmux 3.8a) at 62 sessions. The limit of the owner's own server is inferred from its count
  and launchd's default, not read.
- The attach line is `exec`ed, so a refused attach ends the shell, and Glass took that for an `exit`.

## What changed
- `GlassTerminalHost/OpenFileLimit.swift`: the terminal host raises its limit to 10,240 before it starts tmux; the app does
  at its start too, for a tmux it starts itself. A server keeps the limit it was started with, so this acts when tmux next
  starts.
- `Models.swift`, `endedBeforeAttaching`: a shell that ends before tmux has put the client on its session is no exit. The
  terminal stays, titled "Couldn't Open in tmux", with what to do and Reconnect. It closes only if the machine lists its
  session as ended. A new one's session is made at Reconnect if it wasn't before.
- `tmuxSessionGone`: only a complete list is proof, and "no server" must be said twice, a second apart.
- Active: a listing with no answer in time says so, instead of "the connection failed"; one tmux won't give says why it may be.

## Proof
- Unit tests, each proven by breaking its part. The turned-away test feeds the bytes a full tmux sent in the VM.
- The live tmux tests (skipped inside the owner's tmux) in the VM: 20 pass; with the raise taken out, the new one fails.
- The shipped hosts in the VM, started at 256 files, two clients a session: 0.4.730's stopped at 37 sessions and took 2 of
  24 more clients; 0.4.731's held 110 (776 files) and took all 24. A server with 1,167 files still attached and echoed.

## Not done or seen
- The new panel in the running app against a full tmux: only its state and words are tested.
- Terminals in tmux without control mode (tmux before 3.2, or the setting off) can't tell a refusal from an exit, and close.
- A startup command waiting when its new terminal is turned away isn't sent again at Reconnect.
- Active's "the connection failed" that evening: a slow answer is the likely cause, not proven.
