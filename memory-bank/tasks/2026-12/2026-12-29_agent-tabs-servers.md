# Agent tabs on servers

**Asked for:** 2026-12-29. He opened a terminal on his Linux server, in tmux, and couldn't use glass's tabs there. Told why
(agent tabs were a Mac's own local terminals only; servers were phase 4 of `../2026-11/2026-11-27_agent-tabs.md`), and that
the app, not the machine an agent runs on, opens the tabs, he chose: "yes, build both, Mac to server first".
**State:** both parts built and tested as 0.4.733. On the Duo and, at his word, the Mac (2026-12-30, read back, no crash reports);
the Vision Pro wasn't reachable. Committed at his word 2026-12-30. Not on any real server: his own is his to turn on.

## What was agreed (D129)
1. **Mac to server.** An agent in an allowed tab on the Mac opens and drives tabs on a server. Each server is off until the
   person allows it.
2. **Server to itself.** An agent in an allowed tab on a server opens and drives tabs on that server only. The `glass` script
   reaches the server when the person allows a tab there. No port is opened.
3. **Never** a server to the Mac, or to another server.
The Mac's app first; Vision Pro, iPad and iPhone after.

## How a tab on a server is driven
- The tab is an ordinary SSH tab, kept in tmux there even where the server's own setting is off. Its agent's state, turns and
  permission mode come from its output, as a local tab's do (`SwiftTermHostModel` is the same for both).
- tmux is asked over the tab's own connection (`TerminalSession.runTmuxCommand`). Text and Enter go through the tab's own
  terminal, never in a command's arguments, which other accounts on a server can read.
- A dropped connection is not an ended tab. `wait` keeps waiting; the other verbs say so and do nothing.
- Session names are only unique on their machine: a caller on this Mac is only ever looked for among this Mac's tabs.
- Whether a command there still runs is asked of its terminal: whose turn it is on the tty (`/proc/PID/stat`, else `ps`),
  since a server's shell seldom marks its commands and BusyBox's `ps` can't say (`MacAgentTabServers.shellInFrontCommand`).

## How a server's own `glass` asks (`TerminalAgentRequests`)
- Allow Coordination on a server's tab puts a POSIX `sh` script at `~/.local/bin/glass` (`~/.glass/bin` if another `glass` is
  there), marks the session as listened to (`@glass-app`), and shows the words for the agent across the tab's top.
- The script leaves its words in a tmux buffer and sets the session option `@glass-request`. The tab's control-mode client
  watches that option, takes the buffer once (whoever sets `@glass-took-<id>` with `set-option -o`), and answers in another
  buffer. `@glass-app` holds this run of the app and its tmux client's process, by which a waiting script tells that the app
  has gone. The app looks every 15 seconds whether a script that waits still runs, and ends the wait when it doesn't.
- The request belongs to the tab it was heard on, whatever it says of itself. It reaches only tabs that tab opened there.
  `--on`, `servers` and a file of this Mac's are refused.

## Found while testing, and fixed
- `--file` from a server would have read this Mac's disk. The script reads the file where it runs.
- On Alpine a finished command was never noticed (BusyBox `ps`).
- **In the app (macOS VM):** a command over before `wait` was asked held it for its full half hour, where the shell doesn't
  report ends. A tab only just opened counted as working, so `--until idle` could answer before an agent had begun; it is
  `starting` now. Get Info offered this Mac's PATH setting for a server's tab. Settings' server rows were jammed under their
  heading, and their switches had no name for VoiceOver.

## Reviewed, and fixed (2026-12-30)
A separate agent read the server-to-app boundary. It found no way from a server to the Mac's tabs, files or commands. Each
finding was checked against the code, fixed, and given a test proven to fail without the fix:
- Two ways to crash the app from there: a request claiming as many words as an integer holds, and `--timeout inf`.
- **A message could reach the login shell.** A terminal back from a dropped connection counted as on its session while the
  machine's sessions were still being listed. What an agent types now goes only into the tmux session.
- Turned off (the tab, the server, agent tabs) while a message or a new tab waited, it was typed all the same. Asked again now
  right before anything is typed, the Enter included.
- A `glass wait` killed by an agent's time limit went on in the app, held one of the tab's sixteen places, and was the one told of
  the end. True on the Mac as well. A script waited for good once the app had quit.
- An answer written to a connection already dead was lost: said again once the terminal is back.
- The switch followed a tab to another machine as its terminals changed; a server saved with a new address opened tabs there for
  an agent on the old one; two allowed tabs on one session were told apart by chance.
- The script couldn't be installed for a fish account: `TerminalTmux.quoted`, quoted twice, put a backslash before a quote.
- A script killed before its request was taken left it to be done hours later. Thrown away after three minutes.

**Found by the live tests that followed: tmux 3.2 and older delete the newest buffer when told to delete one that is gone.** About
one in ten pairs of commands at once lost an answer on Ubuntu 22.04, and what the person had copied in tmux there could have
gone too. A buffer is now filled and deleted in one step, so it is always there.

Also: a tab whose driving tab was closed said "driven by Its Tab" and offered "Hand Back to Its Tab"; it says neither now.

## Checked
- **Suites:** all 19 bundles, 4,337 tests, run whole twice. Every deliberate break is caught: part 1's 20, part 2's 36, `wait`'s 3 and the review's 35. A few weren't at
  first: one broke nothing (the quoting had a rule it didn't need, now gone), and some tests didn't reach the moment they were
  for. One test failed only in a whole run: it had shortened the script's 20 seconds for being taken to about one.
- **Live, both parts:** Ubuntu 24.04 (tmux 3.4), Ubuntu 22.04 (3.2a, bash and fish accounts), Debian 12 (3.3a), Alpine (3.8a), in
  throwaway containers on this Mac's loopback; and macOS (3.8a), the throwaway VM as the server. Each run: 15 pairs of commands
  at once, a wait killed outright, and the person's own tmux buffer still there after.
- **A real agent on a server:** Claude Code 2.1.358 in the allowed tab on the Ubuntu container (its API a stand-in) opened a second
  Claude Code beside itself, listed it (idle, its permission mode), sent it a message, waited until it was done, read it and
  closed it. The sidebar drew it under the first, with its state. Done again on the finished build, with two commands at once
  and the refusals; nothing was left in tmux.
- **The app itself, in the macOS VM, against the Ubuntu container:** trust and connect, Allow Coordination on the server's tab,
  the strip and Get Info, the script put there; from inside it: open, list, wait, close, and the refusals. From a tab on the
  Mac: `servers`, `open --on`, list, read, close, and a wait held across a dropped connection, answered a second after its
  25-second command ended. For this the Debug build has `--demo-open ssh` with `--ui-testing-ssh-login`, its password and trusted
  key in memory, since the VM's unsigned build has no Keychain group.
- **Not checked:** Codex on a server; the owner's own server; two Macs with the same session allowed (whichever hears a request
  first answers it); anything on a second Mac.

## Limits, said in the help
- A server's tab opened by an agent shows as an ordinary tab on the other devices.
- The Mac's app has to be running and connected. The headset, iPad and iPhone can't do this part yet.
- On a server there is the command, not the MCP tools.
- How a command ended is known only where the server's shell marks its commands; one over within a moment is told in up to 20
  seconds.

## Test machines
The Linux test VM couldn't start (its virtual machine app's licence isn't valid), so throwaway Linux containers on this Mac's
loopback stood in, with the macOS VM for the app itself. No real server.

## Noticed, not changed
- On tmux before 3.7, after a reconnect the terminal doesn't know a program there had asked for bracketed paste
  (`TmuxPaneRestore`), so a person's own multi-line paste arrives unmarked until the program asks again.
