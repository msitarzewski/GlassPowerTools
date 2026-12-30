# Let agents work in tabs (beta)

> [!NOTE]
> Agent tabs are a **beta**, and **optional**. They're off until you turn them on in Settings, and even then they work only in tabs you allow one at a time. Nothing is added to an agent unless you add glass's tools to it (see [glass's tools](#glasss-tools)); without them, an agent uses the `glass` command only when you, or instructions you give it, tell it to.

With agent tabs on, an AI coding agent in one of your Mac's terminal tabs can open tabs beside it, start other agents in them and type its instructions into them. All of it happens in the real terminal, where you can watch. A message arrives as a paste would, after a line saying which tab sent it, and you can take a tab over at any time by typing in it.

## What you need

- **A Mac.** The agent that drives other tabs, and the tabs it opens, are in Glass Power Tools on the Mac: in the Mac's own local terminals, or on your servers if you allow it (see [Tabs on your servers](#tabs-on-your-servers)). Your other devices show them, and can allow a tab there too (see [Allow a tab from Vision Pro, iPad or iPhone](#allow-a-tab-from-vision-pro-ipad-or-iphone)).
- **Local terminals kept in tmux:** in Settings, choose **Terminal** and, under **tmux**, turn on **Keep local terminals running with tmux** (see [Keep terminals running with tmux](terminal-tmux.md)).
- **An agent that runs in a terminal**, such as Claude Code, Codex, OpenCode, Pi, Perplexity or Antigravity's CLI.

## Turn it on

1. Open Settings, choose **Connections**, and under **Agents** turn on **Let agents open and drive tabs**.
2. Below it, choose **Add** beside each agent you use: Claude Code, Codex, Antigravity CLI, Pi. This gives the agent glass's tools (see [glass's tools](#glasss-tools)).
3. Allow a tab: right-click it in the sidebar and choose **Allow Coordination**, or choose **Get Info…** and turn on **Coordination**. Both are the same setting, kept with the tab.
4. Start your agent in that tab, or start it again if it was already running there, and tell it what to do, for example: *"Open a tab running Codex, ask it to review the change in this folder, wait until it's done and tell me what it found."*

On the Mac, **Allow Coordination** appears only while agent tabs are on, and never on a tab an agent opened, or one whose terminals are on more than one machine. If the agent in an allowed tab can't use glass yet, the tab says so across its top, and what to do (see [When a tab can't use glass](#when-a-tab-cant-use-glass)).

## Tabs on your servers

There are two ways, each off until you turn it on. Both need tmux 3.2 or later on the server.

### An agent on your Mac, tabs on a server

1. In Settings ▸ **Connections** ▸ **Agents**, open **Servers agents may use** and turn on each server you want.
2. In a tab you allow, tell your agent which one, for example: *"Open a tab on alpha, run the tests there and tell me how they went."*

It opens an ordinary SSH tab next to the agent's own, connected as you connect, and kept in tmux there. The agent uses the server's name in your library, or its address if two share a name. A server you haven't turned on can't be used, and the agent isn't told it's there. Turn a server off again and nothing more can be typed or read in the tabs already open on it.

If the server's identity has to be checked first, that question is yours: the tab stays open for you to answer.

### An agent on a server, tabs on that same server

Right-click the server's tab and choose **Allow Coordination**, or use **Get Info…**. Glass Power Tools then puts a small script, `glass`, in your account's own folder there, and a strip across the top of the tab gives you the words to tell your agent: *"Run ~/.local/bin/glass help, and use it for this."* **Copy** copies them, and **Get Info** keeps the path.

- **Only that server.** An agent there can open and drive tabs on that server and nowhere else: never on your Mac, and never on another server.
- **The app does the work.** The script opens nothing itself. It asks Glass Power Tools through the tab's own tmux session, so it works only while that tab is connected to the app on your Mac. No port is opened.
- **Anyone who can sign in as you there can use it too** while the tab is allowed. They could already type into your tmux sessions, and `glass` gives them no more than that server.
- **A message on the command line can be seen while it's sent.** Other people with accounts on that server can read the words after `glass send HANDLE` in its list of running programs. What comes from `--file` or `-` can't be read there.
- **It stops waiting if the app goes.** If you quit Glass Power Tools, a `glass` still waiting there gives up after about 10 minutes and says so. A dropped connection that comes back doesn't end it.
- **One tab for each session.** If two allowed tabs show the same tmux session, `glass` can't tell which is asking and says so. Close one; the session keeps running.
- **The switch is for that machine.** If the tab's terminals come to be on another machine, it's off there until you turn it on again.
- **Nothing is put on a server until you allow a tab there.** To take the script away, delete `~/.local/bin/glass`. (If you already have another program called `glass` there, yours is left alone and the script goes in `~/.glass/bin`.)
- **Codex's background service** runs every tab's commands in one place, so `glass` can't tell which tab is asking. Start Codex there with `codex --no-daemon`.

### What's different on a server

- **A dropped connection isn't an end.** `glass wait` keeps waiting while the tab reconnects, and says so if it can't.
- **Pass or fail is known only if the server's shell marks its commands** (OSC 133). Without that, a finished command says `exited, status unknown`. One that is over within a moment can take `glass wait` up to 20 seconds to tell from one that hasn't started.
- **On your other devices**, a tab on a server shows as an ordinary tab, not under the one that opened it.

## Allow a tab from Vision Pro, iPad or iPhone

A terminal on your Mac kept in tmux has the same switch on your other devices: in its tab's menu choose **Allow Coordination**, or choose **Get Info…** and turn on **Coordination**. The Mac's app does the allowing, and its own tab shows the change. Turning it off works the same way.

- **A terminal no tab on the Mac shows yet**, such as one you just opened from Vision Pro, is opened on the Mac first: in the Mac's window that goes with yours, or else in a new window, which then follows yours. The tabs its agent opens arrive in your window as they open.
- **The switch appears** on a terminal kept in tmux on a Mac where Glass Power Tools is open, never on a tab an agent opened.
- **On the Mac,** Glass Power Tools must be open with **Let agents open and drive tabs** on.
- **iCloud Keychain** must be on for the Mac and the device. The Mac's app keeps a key there, and your other devices sign each request with it, so nothing running on the Mac, an agent included, can allow a tab by itself. The key reaches your other devices within a few minutes of the app first opening on the Mac with agent tabs on.
- **Each request counts once**, within five minutes of being made, and only for the Mac and the run of Glass Power Tools there it was made for, so the clocks of both should be right (they are when set automatically). If the app on the Mac has just started again, wait a few seconds and try again.
- **Only the Mac says it was done.** The Mac signs its answer with the same key, and an answer without that signature is shown as one that can't be trusted. Between requests, the switch shows what the Mac's app last noted on the terminal, which other programs on the Mac could change; the switch in the Mac's own tab menu is the final word.

When it can't be done, an alert says why and what to do.

## The glass command

`glass help` prints this list. Each tab an agent opens has a short handle, such as `wk7p2`, which only the tab that opened it can use.

| Command | What it does |
|---|---|
| `glass open [--on SERVER] [--agent NAME] [--cwd DIR] [--name NAME] [-- COMMAND…]` | Opens a new tab right after this one, in the folder `glass` runs in (or `--cwd`), and starts the agent or command in it. Prints the new tab's handle. With `--on`, the tab is on that server, and `--cwd` is a folder there. |
| `glass servers` | The servers you let agents on this Mac use. |
| `glass list` | The tabs this one opened: handle, name, agent and state, with background agents at work, for Claude Code its permission mode as its screen shows it, such as `auto` or `manual`, and the server a tab is on. |
| `glass send HANDLE TEXT` | Types `TEXT` into that tab and presses Enter, once the agent there is at rest. `--file FILE` or `-` sends a file or what comes in on standard input; `--no-submit` leaves Enter unpressed. |
| `glass read HANDLE [--lines N]` | What that tab's screen shows: its last 60 lines, or `N`. |
| `glass wait HANDLE… [--until needs-input\|idle\|done\|exited\|any] [--timeout SECONDS]` | Waits until one of the tabs gets there and says which and how, with [pass or fail](#pass-or-fail) where it can tell. A turn that began and ended since the last message was sent still counts. Waits up to 30 minutes unless told otherwise. |
| `glass close HANDLE` | Ends that tab and what runs in it. |

On a server, `glass` has the same commands, without `--on` and `servers`.

What `glass send` types arrives as one paste, after a line such as *From Claude Code in tab ‘review’:*, followed by one Enter. It's never typed twice.

## Pass or fail

To run a command rather than an agent and learn how it went, open it in a tab and wait until it has exited:

```
tab=$(glass open -- make test)
glass wait "$tab" --until exited
```

`glass wait` prints the command's exit status, and ends with a status of its own that a script can test:

| It prints | It ends with | What it means |
|---|---|---|
| `wk7p2: exited, status 0` | 0 | The command passed. |
| `wk7p2: exited, status 2` | 3 | The command failed, here with status 2. |
| `wk7p2: failed: no quota left` | 3 | The agent in the tab stopped with an error. |
| `wk7p2: exited, status unknown` | 4 | It ended, and how wasn't heard. Look at the tab: this is never a pass. |
| *Timed out waiting…*, or why it was refused | 1 | It isn't there yet, or `glass` couldn't ask. |

- **Use `--until exited` for a command.** Without it, a command that goes quiet for a moment can answer `idle` while it still runs.
- **An agent that says it's done ends with 0.** That means its turn is over, not that its work is right.
- **The result is the command's the tab was opened with**, even if you type another there later.
- **The status comes from the shell.** zsh, the Mac's own, gives it without any setup, in tabs opened since the app's shell integration was on. With another shell, the status is unknown unless that shell marks its commands (OSC 133).

## glass's tools

The same commands come as tools an agent sees whenever it starts: `open_tab`, `list_tabs`, `list_servers`, `send_to_tab`, `read_tab`, `wait_for_tabs` and `close_tab`. With them, an agent knows it can open and drive tabs without being told about glass, in any tab you allow, however long ago the tab was opened.

- **Adding them:** Settings ▸ **Connections** ▸ **Agents** lists Claude Code, Codex, Antigravity CLI and Pi, each with **Add** or **Remove**. Glass Power Tools uses each agent's own `mcp add` command, which gives the agent the `glass mcp` server by its full path. Nothing else in the agent's settings changes. An agent that isn't on this Mac says **Not found**; one that already has another server named glass offers **Add Again**, which puts glass's in its place. An allowed tab whose agent doesn't have the tools offers **Add glass's Tools** too.
- **An agent reads them when it starts.** One that was already running doesn't have them until you quit it and start it again.
- **They do nothing elsewhere.** In a tab you haven't allowed, or with agent tabs turned off, each tool says why and does nothing.
- **A command can be one line.** When an agent gives `open_tab` its command as one line of text, such as `npm run dev`, rather than word by word, the new tab runs it as that command line. A full path to a program, spaces and all, is still run as that program. A command of more than one line is refused before any tab opens, with what to do instead: open the tab, then send it the lines with `send_to_tab`.
- **A long wait.** In Claude Code, `wait_for_tabs` waits as long as it was asked: after two minutes Claude Code moves the wait to the background and carries on, and the agent hears the answer when it comes. Other agents give each tool call only so long, so there a long wait comes in steps: `wait_for_tabs` answers *still waiting* before that limit and the agent asks again.
- **An agent starts in its own permission mode.** A new tab's agent runs in whatever mode its own settings give it, which may let it run commands without asking you. `list_tabs` shows a Claude Code tab's mode. To have an agent ask you before it acts, tell the lead to start it that way, for example with `claude --permission-mode manual`.
- **Results go in files.** A tab's screen is its agent's interface, which folds long output away, so `read_tab` shows where an agent is rather than everything it found. Ask the agent in the tab to write its results to a file, and the lead reads the file.
- **OpenCode** keeps the `glass` command: run as its background service, it starts tools there for every tab alike, so they can't tell which tab is asking.

## What you see

- **In the sidebar**, a tab an agent opened sits right below the tab that opened it, indented, with **driven by** and that tab's name under its own, and a line joining their marks. They stay together: drag the agent's tab and its tabs come with it, and a tab it opened can be dragged only among them. Moved to another window, by dragging or with **Move Tab to New Window**, the agent's tab takes its tabs too, on your Mac and on Vision Pro, iPad and iPhone; a tab it opened, moved on its own, goes alone.
- **Collapse an agent's tabs** to keep a long sidebar short: click at the far left of the agent's row, where its state bar is, or just under its mark. The tabs it opened fold away under it, and the number hidden takes the place of the line down from its mark, pulsing while one of them works. The agent's bar then shows what matters most among them, such as red for an error or green when one finished. A hidden tab that needs you shows under its agent on its own until you answer it, and the tab you're in stays in sight. Click the same place again, or choose **Expand the Tabs It Opened** from the agent's menu, to show them. On Vision Pro a pinch there does it, and on iPhone a tap in the tab list. The window remembers, and a collapsed agent moved to another window stays collapsed.
- **Each tab's state** shows as a bar at the row's left edge: orange when its agent needs you (a permission, a question, a login), green when it finished while you weren't looking, red for an error, grey while you've taken it over. A pulsing mark means the agent is working. A number on the mark counts the background agents it has at work (Claude Code's background agents, Codex's sub-agents). See [A coding agent's state](terminal-sessions.md#a-coding-agents-state).
- **Get Info** shows each terminal's **State**, and for Codex, what its plan has left (**Plan**).
- A window holding one lead and the tabs it opened takes the lead's name, unless you named the window.

## Take over and hand back

Typing in a tab an agent opened takes it over: its bar turns grey, and the agent that opened it can't send to it, so your typing and its messages never mix. Choosing the tab, scrolling or clicking in it doesn't take it over. To give it back, right-click the tab and choose **Hand Back to** *name*: the name you gave the tab that opened it, or else the agent in it, such as **Hand Back to Codex**.

Answering the agent doesn't take the tab over either. While the tab's bar is orange (its agent is asking you to trust a folder, allow a command or answer a question), your keys answer it and the tab stays with the agent that opened it, which can send to it again once its agent is back at its prompt. `glass` never answers those itself.

## What an agent can't do

These keep mistakes from happening:

- **Type into a tab that isn't ready.** `glass send` waits up to two minutes for the agent there to come to rest, and then sends nothing and says why. It never types into a permission prompt or a question on the screen, since those are yours to answer, or at a shell prompt, where the message would run as commands.
- **Drive tabs it didn't open**, or see any others. `glass list` shows only its own.
- **Go more than one level deep.** A tab an agent opened can't open or drive tabs itself.
- **Open more than eight tabs** from one tab at a time.
- **Reach a machine you haven't allowed.** From your Mac, only the servers you turned on. From a server, only that server, never your Mac.
- **Guess which tab is asking.** When two tabs show the same tmux session, `glass` says so and does nothing until you close one of them. The session keeps running.

They aren't a wall against a program that sets out to misbehave: anything running as you could reach tmux directly. Allow coordination only in tabs whose agent you'd let type in your terminals.

## When a tab can't use glass

Tabs, their shells and their agents can run for days, and each learns what it can do only as it starts. So when you allow a tab whose agent can't use glass yet, a strip across the top of the tab says why and what to do:

- **The agent doesn't have glass's tools:** choose **Add glass's Tools** there, or **Add** in Settings.
- **The agent started before its tools were added:** quit it and start it again in that tab. The strip goes away once it has.
- **The agent doesn't take glass's tools (OpenCode, say) and the tab was opened before agent tabs were on:** open a new tab for it, or see below.

**Dismiss** hides the strip until the agent in that tab next starts.

## Tabs opened before you turned it on

An agent with glass's tools doesn't need this: they work in any allowed tab. For the `glass` command, a tab gets it on its PATH when it starts. A program's PATH can't change while it runs, so a tab opened before agent tabs were on doesn't find `glass` by name. Its **Get Info** shows the command's full path with **Copy**. Give its agent that path, or open a new tab.

To have `glass` by name in every tab, old or new, go to Settings ▸ **Connections** ▸ **Agents** and choose **Install…** beside **glass in /usr/local/bin**. It asks for your password when that folder is the system's. This puts `glass` on the PATH of every terminal on the Mac, but only an allowed tab can use it. **Remove…** takes it away. Something else named `glass` there is never touched.

## Agents in a sandbox

Some agents run their commands in a sandbox that keeps them from reaching other programs. glass's tools aren't commands: the agent starts their server itself, outside its sandbox, so they need no exception. The `glass` command talks to the app, so an agent that runs it in a sandbox may need your approval to run it outside. If `glass` says Glass Power Tools isn't answering while the app is running with agent tabs on, check the agent's sandbox or permission settings.

## Codex's background service

When Codex's background service is running (Codex's remote control keeps it running, for example), every Codex on the Mac runs its commands, and starts its tools, there rather than in its own tab. `glass` then finds the tab by the thread's name in the title Codex shows on it. So:

- **The thread's name is what counts.** Codex names a new thread a moment into its first request, and `glass` waits up to 30 seconds for the name. If two Codex tabs show threads of the same name, give one another name with `/rename` in Codex. If the same thread is open in two tabs, each running its own Codex, a new name shows in both: close the tab you don't need (its session keeps running in **Active**), or quit Codex in it.
- **Use glass's tools**, or run `glass` by its full path, shown in the tab's **Get Info**, or install it in /usr/local/bin (see [Tabs opened before you turned it on](#tabs-opened-before-you-turned-it-on)). The service's commands don't have the tab's PATH.
- To keep a Codex out of the service, start it with `codex --no-daemon`. Its commands then run in its tab like any other agent's.

## After a quit, an update or a restart

- **Quitting or updating the app** leaves the tabs running in tmux. When it opens again, each tab comes back under the tab that opened it, and the lead can send to it, wait on it and read it as before. A tab's state shows again once its agent next reports. A `glass wait` under way waits up to a minute for the app to come back, then carries on.
- **Restarting the Mac** ends its tmux sessions, and every local tab and its agent with them. The app says how many tabs weren't reopened. Nothing starts the agents again.

## On your other devices

The tabs are tmux sessions on your Mac, so Active on your iPhone, iPad, Vision Pro or another Mac lists them (see [Windows and sets, on every device](library-connect.md#windows-and-sets-on-every-device)). A tab an agent opened is listed under the tab that opened it, dimmed. Choosing either opens them together, on the one you chose; **Open** beside the Mac's window opens the whole window here. A lead open on another device brings its tabs along as they're opened. There, the sidebar on a Mac or Vision Pro, and on iPhone the list of tabs the name at the top opens, set each tab an agent opened in under the tab that opened it, and on iPhone and Vision Pro VoiceOver says which tab that is. Driving tabs with `glass` works only on the Mac where they run; allowing a tab to do it works from any of them (see [Allow a tab from Vision Pro, iPad or iPhone](#allow-a-tab-from-vision-pro-ipad-or-iphone)).

## Turn it off

Turn off **Let agents open and drive tabs**. The app stops answering `glass` and its tools, and **Allow Coordination** disappears from tab menus. Tabs that are open stay open, with their agents running, as ordinary tabs. On a server, `glass` then says agent tabs are off. To take glass's tools out of an agent too, choose **Remove** beside it in the same place.
