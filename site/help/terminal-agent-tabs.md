# Let agents work in tabs (beta)

> [!NOTE]
> Agent tabs are a **beta**, and **optional**. They're off until you turn them on in Settings, and even then they work only in tabs you allow one at a time. Nothing is added to an agent's tools, settings or instructions. An agent uses the `glass` command only when you, or instructions you give it, tell it to.

With agent tabs on, an AI coding agent in one of your Mac's terminal tabs can open tabs beside it, start other agents in them and type its instructions into them. All of it happens in the real terminal, where you can watch. A message arrives as a paste would, after a line saying which tab sent it, and you can take a tab over at any time by typing in it.

## What you need

- **A Mac.** The agent that drives other tabs, and the tabs it opens, are the Mac's own local terminals. Your other devices show them (see [On your other devices](#on-your-other-devices)).
- **Local terminals kept in tmux:** in Settings, choose **Terminal** and, under **tmux**, turn on **Keep local terminals running with tmux** (see [Keep terminals running with tmux](terminal-tmux.md)).
- **An agent that runs in a terminal**, such as Claude Code, Codex, OpenCode, Pi or Antigravity's CLI.

## Turn it on

1. Open Settings, choose **Connections**, and under **Agents** turn on **Let agents open and drive tabs**.
2. Open a new local terminal tab. Tabs that were already open don't have `glass` by name; see [Tabs opened before you turned it on](#tabs-opened-before-you-turned-it-on).
3. Allow the tab: right-click it in the sidebar and choose **Allow Coordination**, or choose **Get Info…** and turn on **Coordination**. Both are the same setting, kept with the tab.
4. Start your agent in that tab and tell it what to do with `glass`, for example: *"Run `glass help`. Then open a tab running Codex, ask it to review the change in this folder, wait until it's done and tell me what it found."*

**Allow Coordination** appears only while agent tabs are on, and never on a tab an agent opened or a tab connected to another machine.

## The glass command

`glass help` prints this list. Each tab an agent opens has a short handle, such as `wk7p2`, which only the tab that opened it can use.

| Command | What it does |
|---|---|
| `glass open [--agent NAME] [--cwd DIR] [--name NAME] [-- COMMAND…]` | Opens a new tab right after this one, in the folder `glass` runs in (or `--cwd`), and starts the agent or command in it. Prints the new tab's handle. |
| `glass list` | The tabs this one opened: handle, name, agent and state, with background agents at work. |
| `glass send HANDLE TEXT` | Types `TEXT` into that tab and presses Enter, once the agent there is at rest. `--file FILE` or `-` sends a file or what comes in on standard input; `--no-submit` leaves Enter unpressed. |
| `glass read HANDLE [--lines N]` | What that tab's screen shows: its last 60 lines, or `N`. |
| `glass wait HANDLE… [--until needs-input\|idle\|done\|exited\|any] [--timeout SECONDS]` | Waits until one of the tabs gets there and says which and how. A turn that began and ended since the last message was sent still counts. Waits up to 30 minutes unless told otherwise. |
| `glass close HANDLE` | Ends that tab and what runs in it. |

What `glass send` types arrives as one paste, after a line such as *From Claude Code in tab ‘review’:*, followed by one Enter. It's never typed twice.

## What you see

- **In the sidebar**, a tab an agent opened sits right below the tab that opened it, indented, with **driven by** and that tab's name under its own, and a line joining their marks.
- **Each tab's state** shows as a bar at the row's left edge: orange when its agent needs you (a permission, a question, a login), green when it finished while you weren't looking, red for an error, grey while you've taken it over. A pulsing mark means the agent is working. A number on the mark counts the background agents it has at work (Claude Code's background agents, Codex's sub-agents). See [A coding agent's state](terminal-sessions.md#a-coding-agents-state).
- **Get Info** shows each terminal's **State**, and for Codex, what its plan has left (**Plan**).
- A window holding one lead and the tabs it opened takes the lead's name, unless you named the window.

## Take over and hand back

Typing in a tab an agent opened takes it over: its bar turns grey, and the agent that opened it can't send to it, so your typing and its messages never mix. Choosing the tab, scrolling or clicking in it doesn't take it over. To give it back, right-click the tab and choose **Hand Back to** *name*.

## What an agent can't do

These keep mistakes from happening:

- **Type into a tab that isn't ready.** `glass send` waits up to two minutes for the agent there to come to rest, and then sends nothing and says why. It never types into a permission prompt or a question on the screen, since those are yours to answer, or at a shell prompt, where the message would run as commands.
- **Drive tabs it didn't open**, or see any others. `glass list` shows only its own.
- **Go more than one level deep.** A tab an agent opened can't open or drive tabs itself.
- **Open more than eight tabs** from one tab at a time.
- **Reach other machines.** Only this Mac's local terminals in tmux, never SSH tabs.

They aren't a wall against a program that sets out to misbehave: anything running as you could reach tmux directly. Allow coordination only in tabs whose agent you'd let type in your terminals.

## Tabs opened before you turned it on

A tab gets `glass` on its PATH when it starts. A program's PATH can't change while it runs, so a tab opened before agent tabs were on doesn't find `glass` by name. Allowing such a tab opens its **Get Info**, which shows the command's full path with **Copy**. Give its agent that path, or open a new tab.

To have `glass` by name in every tab, old or new, go to Settings ▸ **Connections** ▸ **Agents** and choose **Install…** beside **glass in /usr/local/bin**. It asks for your password when that folder is the system's. This puts `glass` on the PATH of every terminal on the Mac, but only an allowed tab can use it. **Remove…** takes it away. Something else named `glass` there is never touched.

## Agents in a sandbox

Some agents run their commands in a sandbox that keeps them from reaching other programs. `glass` talks to the app, so such an agent may need your approval to run it outside the sandbox. If `glass` says Glass Power Tools isn't answering while the app is running with agent tabs on, check the agent's sandbox or permission settings.

## After a quit, an update or a restart

- **Quitting or updating the app** leaves the tabs running in tmux. When it opens again, each tab comes back under the tab that opened it, and the lead can send to it, wait on it and read it as before. A tab's state shows again once its agent next reports. A `glass wait` under way waits up to a minute for the app to come back, then carries on.
- **Restarting the Mac** ends its tmux sessions, and every local tab and its agent with them. The app says how many tabs weren't reopened. Nothing starts the agents again.

## On your other devices

The tabs are tmux sessions on your Mac, so Active on your iPhone, iPad, Vision Pro or another Mac lists them. A tab an agent opened is listed under the tab that opened it, dimmed. Choosing either opens them together, on the one you chose. A lead open on another device brings its tabs along as they're opened. Driving tabs with `glass` works only on the Mac where they run.

## Turn it off

Turn off **Let agents open and drive tabs**. The app stops answering `glass`, and **Allow Coordination** disappears from tab menus. Tabs that are open stay open, with their agents running, as ordinary tabs.
