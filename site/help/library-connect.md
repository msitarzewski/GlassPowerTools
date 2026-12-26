# Connect and switch between sessions

You start a session from a host in the library, and you return to any open session from **Active** or **Show All Windows**. This page covers the Connect controls, which service a host opens, the Mac's Command Palette, how to search, switch to or close open sessions, and shrinking windows into orbs on Vision Pro, where they stand or together in a dock.

## Connect from the host list

Each host row has a Connect control at its trailing edge.

- **A host with one service** shows a single **Connect** button (play symbol). It opens that service.
- **A host with several services** shows a split button. The play half opens every service on the host. The chevron half opens a menu of the host's services; choose one to open only that service. The chevron is its own button on every device: click it, tap it or pinch it on Vision Pro.
- **This device** with several services shows one button with a play symbol and a chevron. It always opens the menu, because opening every local service at once is rarely what you want.

## Connect from a host's details

Select the host. Under **Services**, choose **Connect** (play symbol) beside the service you want. This is the most precise way to connect, because each button names its service.

## Connect with the keyboard or the host's menu

- **On Mac:** double-click a host.
- With a keyboard on any device, select a host and press Return.
- Right-click a host, or touch and hold it (pinch and hold on Vision Pro), and choose **Connect**.

Each of these opens one service: the one you last chose on that host, from its details or the chevron menu, or the first service if you have not chosen one yet. It is remembered when you choose it, even if that attempt doesn't connect. The play half of the split button opens every service and changes nothing here. The host's details show which one under **Connect opens**.

The host's **Last connected** time and its place in **Recent** change only when a session actually connects. A failed or cancelled attempt does not count.

## Connect from the Command Palette (Mac)

Press ⇧⌘P, or choose **Glass Power Tools** ▸ **Command Palette…**, from any window, and type to narrow the list. Return opens what is selected. The palette lists:

- **Connect:** every service of every machine, for example **Connect: Terminal on alpha**, **Connect: Desktop on alpha** or **Connect: MySQL on alpha**. It connects as the library's **Connect** does.
- **Open Project:** each editor project, and **Open Folder:** each folder in **Favorites**, opened as **Favorites** opens them.
- **Open Query:** each saved database query, opened in a new SQL tab. It is not run.
- **Attach:** each tmux session running on your machines that no window here shows, opened as **Active** opens it.
- The terminal's commands, whatever window is in front: **New Connection** (the terminal's own **Add Server** form, for a machine reached over SSH), **Open Local Terminal**, **Open Basic Local Terminal**, **Workgroups**, **Tailscale**, **Open Files on alpha** for each machine, **Connect to alpha without tmux** for each machine that keeps its terminals in tmux, and **Open** followed by each Workgroup's name.
- The commands of the window in front, and the menu bar's, with their shortcuts.

A command that needs the library window opens it first when it isn't open. Type `connect:` first to list only the **Connect** entries. Commands you ran recently come first.

## Connect from a widget

The **Machines** widget has a button for each service of your favorite and recent machines, and the **Machine** widget for each service of the one machine you choose; choose one to connect. The **Active** widget opens **Active**. See [Widgets](library-widgets.md).

## Connect with Siri, Shortcuts and the system

Siri, the Shortcuts app, Spotlight, Control Center, Handoff, `ssh://` links and, on the Mac, the Finder and the Dock can open your machines' services too. See [Siri, Shortcuts and the rest of the system](library-siri-and-system.md).

## See what is open

**Active** lists every open session: terminals, databases, remote desktops and editor windows.

- **On Vision Pro:** choose the **Active** tab beside the library window.
- **On Mac, iPad and iPhone:** choose **Active** in the sidebar's **Library** section. The number beside it is how many sessions **Active** lists: those open on this device, and the tmux sessions running on your machines when **Active** last checked.

Sessions are grouped under the host they belong to, with a count for each host. A host whose Terminal service keeps sessions running with tmux also lists the tmux sessions running there, by the names their tabs have, and a host **Active** couldn't check says why; see [Keep terminals running with tmux](terminal-tmux.md). Sessions that belong to no host in the library are grouped under **Elsewhere**. A terminal running an AI coding agent shows the agent's mark, as its tab does: for a window, the agent in the terminal it shows; for a tmux session, the agent running there when **Active** last checked the machine. Collapse a host's group with its disclosure arrow. When nothing is open, **Active** says **Nothing Is Open** and lists your machines under **Terminal**, **Database** and **Desktop**; choose one to connect to that service.

### Windows and sets, on every device

Under each host, **Active** lists every window and set that has sessions on that host: this device's own and your other devices' (a set is a group of tabs on iPhone or iPad, which have no windows). Each shows its name and an icon for the device it's open on: a Mac, an iPad, an iPhone or a Vision Pro. Its sessions are listed under it. A tab a coding agent opened is set in under that agent's, joined to it by a line, as in the window's own list of tabs. A session open in two windows, such as one on your Mac and one on your Vision Pro, is listed under each. A window with tabs on two hosts is listed under both, with that host's sessions under each. This device's windows come first, then your other devices', Macs first, then iPads, iPhones and Vision Pros. VoiceOver says the window's name, then where it is, such as "Window on Studio Mac".

A window or set goes by the name you gave it. One named only after its host, such as **Terminal on alpha**, goes by the name of its first session instead.

Your other devices' windows show what your machines say each time **Active** checks them, not what a device last said:

- **A tab kept in tmux** is listed only while its session still runs on its machine.
- **A window on a Mac** is listed only while Glass Power Tools runs on that Mac with the window open, as the Mac itself says when **Active** checks it. A window you close, or one left behind by a quit, a crash or a restart, leaves the list on every device at its next check. For this, the Mac must be in your library, with its Terminal service keeping sessions running with tmux.
- **Windows on Vision Pro and sets on iPhone and iPad**, and windows on a Mac **Active** can't check, are listed by their tabs: while any of their tmux sessions runs.
- **A host Active couldn't check** lists none of your other devices' windows, and says when it last answered, if it answered earlier.

**Open**, beside another device's window, opens every tmux session it holds here, together in one window, a tab each, on every host it has tabs on. **Show**, beside one of this device's, switches to it. A set on this iPhone or iPad ends from its swipe or its menu, as its row did.

Sessions running on a host and in no window are listed after its windows, under **Not in a Window**. There, **Detached** means a session is open nowhere, and **Open elsewhere** means something is attached that shares no windows, such as a terminal outside Glass Power Tools or a device with **Same Windows on Every Device** turned off.

A tab on another device that isn't in tmux is listed in its window only while its Mac says that window is open, with **Not in tmux · Opens only on** that device, because only that device can show what runs in it.

A window open on several of your devices is listed once, with an icon for each device it's open on. It goes by the name it has on this device, else on your Mac. A session in it that's open here shows the same line as on its machine: where it is, such as its repository and branch.

### Windows follow each other

A window open on two or more of your devices is the same window on each. Make a change on one device and, within about ten seconds, your other devices make it too, without bringing the window forward or changing the tab you're looking at:

- **Add a tab**, or move one in from another window, and it's added on your other devices. A window that's full there leaves it out.
- **Close a tab**, and it's closed in that window on every device. Its tmux session keeps running: **Active** lists it under **Not in a Window**.
- **Reorder the tabs**, and they're reordered everywhere.
- **Rename a window or set** on Vision Pro, iPad or iPhone, and it has that name in **Active** on every device and on your other iPhone, iPad and Vision Pro. A Mac's window keeps its own title, the tab it shows, as it always has.

Closing a whole window closes it only on that device, and so does closing its last tab, which closes the window. A window from another device doesn't open by itself: open it from **Active**. On Vision Pro, a window you close stops following while it's closed; open it again and it catches up with what changed meanwhile. A session open in two windows on the same device follows in one of them; the other is left as it is. A tab brought in from another device only joins its session: if the session ends before you look at the tab, the tab closes rather than starting a new one.

Each window is kept on the machine where its tabs' tmux sessions run, with those sessions, so every device that asks the machine what runs there reads the same window. Your Mac keeps the windows of its own terminals this way. A device follows a machine while one of its terminals is connected to it; one that isn't catches up when it next connects, and a device opening after being away takes the windows as the machine has them. Only tabs kept in tmux follow: a basic terminal stays on its own device. Turn this off with **Same Windows on Every Device** in **Settings** ▸ **Privacy**.

**On Vision Pro, iPad and iPhone**, a window of two or more terminals that you haven't named, and that one of these windows shows all of, goes by that window's name: for example, terminals you opened from your Mac's tmux sessions take the name their window has on your Mac, in **Active**, **Move Tab To**, Show All Windows and on its orb. A window holding a coding agent and the terminals it opened keeps the agent's terminal's name. To leave a device's windows out, turn off **Same Windows on Every Device** on that device, in **Settings** ▸ **Privacy**; its windows leave the list on your other devices, and theirs leave its **Active**.

### Search Active

With many sessions open, type in the **Search sessions** field and **Active** shows only the sessions that match, narrowing as you type.

- **On Mac:** the field is in the window's toolbar, where **Search connections...** is when the library shows hosts.
- **On iPad:** the field is under the **Active** title. In a window as narrow as an iPhone, it is at the bottom of the screen, as on iPhone.
- **On iPhone:** the field is at the bottom of the screen.
- **On Vision Pro:** the field is under the **Active** title, at the top of the list.

A session matches when each word you type is found in its name, the line under its name, its window's name or one of its tabs' names, the name of the window or set it's listed in and of that one's device, its host's name or other names (**Also known as**), or the program or AI coding agent running in it. `codex` shows the sessions running Codex, `claude` those running Claude Code, `alpha codex` those running Codex on alpha, and `ipad` the sets on your iPad with everything in them. Upper and lower case do not matter. For a tmux session, what runs in it is what the machine said when **Active** last checked it. Typing a host's name shows everything on that host, and only then the host's notes, such as why it couldn't be checked. Windows open on your other devices are found by the device's name, the window's name, and their tabs' names and machines.

While you search, a host whose group you collapsed opens to show what was found; it is collapsed again when you clear the search. When nothing matches, **Active** says **No Results**. Clear the field to see everything again.

To open or end several of the sessions found, choose **Select**, or on Mac ⌘-click or ⇧-click them. Only sessions you can see stay chosen: a chosen session that a search hides is no longer chosen, so **Open** and **End** never reach one you can't see. On iPhone the bar with **Open** and **End** takes the search field's place while you choose; choose **Done** to bring the field back with what you typed.

## Switch to a session

Choose a session in **Active** to switch to it. The open session comes back to the screen; a second session is not opened. You can also right-click the session, or touch and hold it, and choose **Switch To**.

Sessions running on your machines can be chosen several at a time and opened together, and on iPhone, iPad and Vision Pro terminal windows open on the device can be gathered into one; see [Open several together](terminal-tmux.md#open-several-together).

A terminal that rang its bell where you couldn't see it has its row in **Active** glowing orange beneath, until you look at it; see [When a terminal rings its bell](terminal-sessions.md#when-a-terminal-rings-its-bell).

## Get to Active from anywhere

Every session has **Active Connections** (⚡) at the right end of its top toolbar, and the library has one too.

- **On Vision Pro, Mac and iPad:** ⚡ brings the library window forward and opens **Active**. **On Vision Pro** there is only ever one library window, a desktop's ⚡ is last in its control bar, and a terminal's is in the bar below its window.
- **On iPhone:** ⚡ leaves the session screen and opens **Active** in the library.
- **On iPhone, iPad and Vision Pro:** touch and hold ⚡ (pinch and hold on Vision Pro) for **All Windows**. **On Mac**, **Show All Windows** is beside ⚡. See [See everything open with Show All Windows](#see-everything-open-with-show-all-windows).

## See everything open with Show All Windows

**Show All Windows** shows what you have open as pictures, all at once, so you can go straight to one: terminals, Files windows, databases, remote desktops and the editor.

To open it:

- **On Mac:** press ⇧⌘\, or choose **Window** ▸ **Show All Windows**, from any window, Connections included. **Show All Windows** is also in each window's toolbar: beside ⚡ in a session's window, and after **Local Terminal** in Connections. On a terminal or remote desktop window, you can pinch in with two fingers; pinch out to close it again.
- **On iPad and iPhone:** pull down from an empty part of the bar at the top of the screen (not on a button or a search field), or touch and hold ⚡. It slides down as a pane of glass over what you were doing.
- **On Vision Pro:** pinch and hold ⚡, in Connections or in a terminal's, database's, desktop's or editor's bar. It opens as a window of its own, which you can make as large as the work needs; the pictures grow with it, or around you if you've chosen that (see [Around you on Vision Pro](#around-you-on-vision-pro)). A pinch with both hands on a window resizes it: that gesture is visionOS's own.
- **With Siri or Shortcuts**, on any device: say "Show all windows in Glass Power Tools", or use the **Show All Windows** action.

### Show only what needs you

At the top, on every device, choose what to show. Each choice says how many it has:

- **All**: everything open.
- **Needs You**: only terminals that are waiting for you: an agent with a question, a permission or a login (an orange bar), one that stopped with an error (red), or a terminal that rang its bell.
- **Finished**: only terminals whose agent finished while you weren't looking (a green bar).

The pictures stay in their groups and in the same order. They come and go as their terminals change, and a terminal leaves once you've looked at it. Searching works within your choice. It starts at **All** each time you open it; on Vision Pro your choice comes with you between the window and Around You.

### On Mac

The screen dims, and the windows are laid out the way Mission Control shows them. Each terminal window becomes a group, named like its window, with a live picture of each tab. Busy tabs show the same sweep of light as in the sidebar. The other windows follow in a group for each kind, **Files**, **Databases**, **Desktops** and **Editor**, each window with its picture, or its symbol when it has none.

In it:

- Click a picture, or select it and press Return, to bring its window forward, on that tab for a terminal.
- Use the arrow keys to move between pictures, across groups.
- Press Tab to go through **All**, **Needs You** and **Finished**, and Shift-Tab to go back.
- Type to show only those whose name, folder, repository or branch contains what you type. Delete removes the last letter.
- Hover over a terminal to see its name and where it is: its repository and branch, or its folder.
- Drag a terminal onto another window's group to move that tab there. Its terminals keep running, and a window whose last tab leaves closes.
- Press Escape, or click outside the groups, to close it.

**Not in a window** lists this Mac's tmux sessions that no tab is showing, the same ones **Active** lists under This Mac. **Reopen** opens one in a new terminal window. The group appears only when there are such sessions.

A terminal that has not drawn anything yet says **Waiting for terminal preview…** until it does.

### On iPhone, iPad and Vision Pro

What is connected appears as cards, with editor windows while they are open, grouped under the machine each is on, and laid out the way the Mac lays them out: every card the same size, as large as fits. Each tab of a terminal window has a card of its own. A card shows its session's picture, taken again every second while the card is on screen, with its name and where it is across the bottom. A terminal's picture is live while the terminal is on screen somewhere (on Vision Pro, in any window); one that isn't, such as a terminal in another set on iPhone, shows the last picture it drew. **On iPhone and iPad**, a terminal that waits to connect until you switch to it, such as one in a set that came back after a relaunch, has a card too, saying **Connects when opened**; choosing it goes to that terminal and connects it.

- Choose a card to go to that session. **On iPhone and iPad** the screen you were on is left, and the session comes back; **on Vision Pro** its window comes to you, and **All Windows** closes.
- The × in a card's corner closes that session, as **Close** in **Active** does. A terminal kept in tmux is detached instead and keeps running.
- Search with the field at the top. A machine's name keeps everything on it; a session's name, or where it is, keeps that session.
- Choose **Done** to close it. **On iPhone and iPad** you can also tap below the pane, or push the bar at its bottom edge up.

When nothing is connected, it says **Nothing Is Open**. Sessions running on your machines with no window here are in **Active** instead.

### Around you on Vision Pro

Show All Windows can also stand around you. Other apps step out of the room, which dims a little, and the same cards stand in an arc at arm's length where you were looking, a group for each machine.

- From the window, choose **Around You**.
- Look at a card and pinch to go to that window: the room comes back, and the window comes to you.
- **In a Window**, below the cards, or a pinch out with both hands, goes back to the window. **Done** goes back to where you were.
- To have ⚡ open it around you straight away, set **Settings** ▸ **Appearance** ▸ **Show All Windows** ▸ **Opens** to **Around You**.

Your own Glass Power Tools windows stay where they are behind the cards; visionOS doesn't let an app move or hide its windows, so the cards are their live pictures. If Focus Mode's environment is up, it steps aside while the cards are around you and comes back after. Around You needs no permission.

### AI agents and private pictures

A terminal running an AI coding agent shows the agent's mark, faint, in the middle of its picture, on every device. The agent is told by the program running in the terminal: on any machine when the terminal is kept in tmux, and in a Mac's local terminals. Outside tmux on another machine, only Claude Code is recognized, by the title it sets. The mark is a hint, not a guarantee. The agents recognized are Claude Code, Codex, opencode, Gemini CLI, Cursor Agent, GitHub Copilot, Qwen Code, Kimi, OpenClaw, Hermes Agent, Mistral Vibe, DeepSeek Harness, ZCode, Amp, Goose, Cline, Kilo Code, OpenHands, Grok CLI, Kiro, Trae Agent, Qoder, Aider, Crush, Droid, Auggie, Plandex, iFlow CLI, Antigravity CLI, Pi and Perplexity. The marks are their owners' trademarks, shown only to say which tool is running.

**On Mac**, **Settings** ▸ **Appearance** ▸ **Show All Windows** ▸ **Blur previews** softens what each picture shows, so a screenshot of it can be shared. Lines keep their shape, but the letters can't be read; names stay sharp. It is kept on this Mac.

The pictures are only pictures: nothing is typed into a session, and no window changes size.

## Close a session

In **Active**, swipe left on a session and choose **Close**, or right-click it (touch and hold on touch devices) and choose **Close**.

A terminal kept in tmux says so under its name, and its action is **Detach** instead: it leaves the session running on the machine, where **Active** then lists it as **Detached**.

## Full screen with a keyboard on iPhone and iPad

While a hardware keyboard is connected, such as a Magic Keyboard, a terminal, database, remote desktop or editor fills the whole screen. Its bars float over it and fade away two seconds after you last touch the screen. Typing doesn't bring them back.

- Tap anywhere, or move the pointer, and the bars come back over what you were looking at. The tap still does what it does there.
- The bars stay while your finger is on the screen, while the pointer rests on one, and while a sheet is open over the session.
- On a remote desktop the pointer is the remote computer's, so only moving it to the top or bottom edge of the screen brings the bars back. A tap with your finger brings them back anywhere.
- A terminal keeps its rows and columns as the bars come and go, and a remote desktop isn't resized. The keys the on-screen keyboard's bar would hold (**Tools**, the arrow pad and **Keys**) float at the bottom with the other bars.
- With VoiceOver or Switch Control on, the bars always stay. Without a hardware keyboard, nothing changes, except on an iPhone Duo stood like a laptop.

**On iPhone Duo**, with a keyboard, the same happens on the inner screen: upright, on a page beside the library, where the session fills its page, and across both pages. Stood like a small laptop, the bars hide this way with or without a keyboard, because its keys are in the lower half: a session's bars, and a remote desktop's band above its screen, go after two seconds, and a terminal keeps its rows and columns as they come and go. Only a tap, or a pointer moved, on the upper half brings them back; typing on the keys or moving the trackpad below the fold never does. See [Two at once on iPhone Duo](#two-at-once-on-iphone-duo).

## Two at once on iPhone Duo

Held half open like a book, or open flat on its side, iPhone Duo's inner screen shows two pages, one each side of the fold. The first page keeps the library; the second shows what you open from it, and says **Nothing Is Open Here** while nothing is open there. A session on either page has its own back button and ⚡. Put a terminal beside the library, or a terminal on one page and a database on the other.

- What you open from the library goes to the second page while neither page shows anything. Once the second page shows something, what you open next opens over the library on the first page, with Back leading to the library.
- To open something on the other page, touch and hold a machine in the library and choose **Connect on the Other Page**; or in the menu beside **Connect**, choose **On the Other Page** and then a service. In **Active**, or on a card in **All Windows**, touch and hold a session and choose **Show on the Other Page**. The other page first puts away what it was showing, as its back button would: a terminal, database or editor stays open in **Active**, and a remote desktop is closed.
- A session is on one page at a time. Choose it on the other page and it moves there; the page it left goes back to the library, or, on the second page, to **Nothing Is Open Here**.
- Each page has three dots at its top, above its bar. Touch them for:
  - **Use Both Pages:** this page spreads across the whole screen, for one session on its own: a remote desktop across both halves, a terminal twice as wide, the library's list beside a machine's details, the editor's files beside the code, or a database's tables beside the query and its results. The other page waits underneath, with what it was showing. **Use Two Pages**, from the same dots, brings it back.
  - **Swap Pages:** the two pages trade sides, each keeping what it shows.
- Folded, upright, or stood like a small laptop, one page fills the screen: the one you were using, unless it shows only the library while the other page shows a session, which then fills it instead. The other page keeps what it shows. Open the phone like a book again and both pages come back; a session open over the library, with nothing on the other page, goes beside the library, which stays on its side.

## Bring the library back on Vision Pro

When you leave the library window alone, it gets out of the way. After two minutes with no tap, scroll or typing in it, while another of the app's windows is open, it shrinks into a small glass orb in the same place. The orb shows the app's icon, and on its rim ⚡ and the number of sessions **Active** lists, when there are any.

- Look at the orb: it grows a little and shows **Connections** beneath it.
- Tap it (look and pinch) to bring the library window back where it was, at the size it was, showing what it showed before.
- ⚡ in a session also brings the library window back, and the orb goes.

The library window keeps its size while it is the only window open, while a sheet, alert or menu is open over it, while you are typing in it, and while a connection you started from it is still connecting. To wait longer, or never shrink, change **Settings** ▸ **General** ▸ **Shrink Connections when idle**; see [Settings](library-settings.md#general). When orbs gather in a dock, the library window goes into the dock instead; see [Gather orbs in a dock on Vision Pro](#gather-orbs-in-a-dock-on-vision-pro).

> [!NOTE]
> Vision Pro does not tell apps where you are looking, so looking at the orb shows its name and a tap brings the window back. With **Dwell Control** on (**Settings** ▸ **Accessibility** ▸ **Interaction** ▸ **Dwell Control**), holding your gaze on the orb taps it.

If you close the library window while nothing else is open, the orb takes its place. Tap it to open the library again. Close the orb too to leave nothing open. If you close your last session window, the library opens again.

## Shrink a session window to an orb on Vision Pro

A terminal, remote desktop, database or editor window can shrink into a small glass orb where it stands, and grow back when you want it, the way the library window does. Its session keeps running while it is an orb: terminals stay connected, and so does a desktop. To gather orbs in one place instead, see [Gather orbs in a dock on Vision Pro](#gather-orbs-in-a-dock-on-vision-pro).

- Choose **Shrink to Orb**, first in the window's bottom bar. A terminal window with two or more terminals has the **Terminal View** button instead: pinch it.
- The orb is a glass sphere with the session's live picture in it: the terminal in front, or the desktop's screen. A database or editor window shows itself as it looked when it shrank.
- Look at the orb: it grows a little and shows the window's name below it.
- Pinch the orb, or its name, to bring the window back where it was, at the size it was.

A terminal window's terminals sit around its orb as glass dots, up to 12, each showing what its row in the sidebar shows: the coding agent running in it, in the agent's colour, or a terminal, pulsing while it prints. Look at a dot to see that terminal's picture in the orb and its name beside the dot; you can look across to the name to read it. Pinch the dot, or the name, to bring the window back with that terminal in front.

When the window has **Auto-focus on activity** on, drops fall into the orb while a terminal in it prints: rings of ripples spread across its picture. The orb shows the terminal that printed last. See [Give a terminal window its own settings](terminal-settings.md#give-a-terminal-window-its-own-settings). With **Reduce Motion** or **Low Power Mode** on, the orb stays still and its rim glows instead.

A terminal window standing as its orb when the app quits stands as its orb again after a relaunch.

## Gather orbs in a dock on Vision Pro

Orbs can gather in one place instead of standing where their windows were: a dock, a bar with an orb for every window, so you can see at a glance which one needs you. To turn it on, set **Settings** ▸ **Appearance** ▸ **Orbs** ▸ **Shrink to Orb** to **Into the Dock**; see [Orbs on Vision Pro](library-settings.md#orbs-on-vision-pro). The dock opens as you choose it, and from then on whenever the app starts.

With it on:

- **Every window is in the dock.** A window you've put away has its orb at full strength; a window that's open has its orb there too, fainter. When a terminal in a window needs you, say an agent waiting on an answer, its tab lights on the orb's ring and the orb comes forward out of the row, at full strength, in its own place: the only thing in the dock that stands forward.
- **Shrink to Orb** closes the window into the dock: it gathers into a drop that lands there as its orb, squashing and wobbling like jelly until it settles. Its session keeps running: terminals stay connected, and so do databases and desktops.
- The orbs slide over to make room, and the landing goes along them as a wave of wobble, smaller in each one further on. A window closing does the same as the gap closes, and so does an orb you move to another place.
- The library window, left alone, goes into the dock too, instead of shrinking where it is.
- **Connections** is at the start of the dock, the size of a window's orb: the app's icon, with ⚡ and the number of open sessions on its rim. Each terminal window has an orb of its own, with its terminals as dots around it. Databases, remote desktops and editors are gathered by machine: one orb for each machine with any of them open, with a dot for each. An editor opened from a terminal is a dot on that terminal's orb.
- Look at a dot to see its name beside it.

The dock stays open while **Shrink to Orb** is set to **Into the Dock**, even with every window open, so it stays where you put it. Move it by its bar like any other window; visionOS keeps it there, and you can lock it in place in your room as you can any window. Set **Shrink to Orb** back to **Where the Window Is** and it closes once nothing is put away in it.

### Bring a window back from the dock

- Pinch a put-away window's orb to bring the window back, at the size it had; pinch an open window's orb to bring that window to the front. On a terminal's orb, pinch a dot to bring the window back with that terminal in front. On a machine's orb, pinch a dot to bring back that one window, or the orb to bring back all of them.
- Pinch **Connections** to bring the library window back.
- **Active**, **Show All Windows** and the library bring a docked window back too.

A window comes back above the dock. visionOS doesn't let an app put a window back where it stood.

### Connect from the dock

Pinch and hold **Connections** in the dock for a menu:

- **Favorites**: your favorite machines.
- **Recent**: the five machines you connected to most recently, other than your favorites.
- **Dock Settings**: opens **Settings** on **Appearance**.

Choose a machine to connect to it. A machine with several services lists them, for example **Terminal on alpha**. The window that opens comes out by the dock.

### Arrange the dock

- **Move an orb:** pinch and hold it until it lifts, then move your hand. Let go over another orb to put it in that orb's place; over **Connections**, it goes first; past the last orb, last. Each orb keeps its place on this device, so a window that leaves the dock comes back to the same place.
- **Scroll:** pinch and move at once, without holding.
- **Size:** **Settings** ▸ **Appearance** ▸ **Orbs** ▸ **Dock Size** has five sizes, from half to the full size of an orb. It starts at the middle one. The dock is always one row, and always as long as its orbs: it grows to the right and shrinks back as windows open and close, with nothing to resize.

When there are more orbs than fit, about six at the full size and more at the smaller ones, the dock scrolls, and an arrow at its end says so; pinch the arrow to scroll an orb that way. A window docked out of sight is scrolled to.

### After a relaunch

A terminal window in the dock when the app quits is in the dock again after a relaunch. Its orb shows the picture the window had as it docked until the terminal draws again. The picture is kept on this device, and deleted when the window leaves the dock or its session ends.

Connections, left in the dock, goes back into it once the terminals that came back have connected or given up, unless it is asking you something then, such as a password.

## Put windows in the orb dock on Mac

A window can go into the orb dock with its sessions still running, and come back with one click. The dock is a strip of Apple's Liquid Glass, with orbs of the same glass, that floats over your windows, no bigger than its orbs, as the dock does on Vision Pro: each orb shows its window's live picture, and its terminals' coding agents in their colours.

- Choose **Shrink to Orb** in the window's toolbar, beside **Show All Windows**. The window fades out and its orb lands in the dock, squashing and wobbling like jelly, while the dock's glass stretches a little past its new size and springs back; the other orbs feel the landing in turn. The window isn't closed: terminals stay connected, and so do databases and desktops.
- While a terminal in the window prints, drops fall into its orb, as on Vision Pro: rings of ripples spread across its picture. A window opened from a saved Workgroup does this when the Workgroup has **Auto-focus on activity** on. With **Reduce Motion** or **Low Power Mode** on, the orbs stay still and a busy orb's rim glows instead.
- ⌘M still minimizes a window to the Mac's Dock, as in any app.
- **Shrink to Orb** in the Connections window's toolbar puts Connections in the dock too. **Connections** is always first in the dock, a little larger than the rest: the app's icon in a drop of glass, with ⚡ and the number of open sessions on its rim.
- Each terminal window has an orb of its own showing the tab in front, with its tabs as dots around it. Each dot shows what the tab's row in the sidebar shows: the coding agent running in it, in the agent's colour, or a terminal, pulsing while it prints.
- Databases, remote desktops and editors are gathered by machine: one orb for each machine with any of them open, docked or not, with a dot for each.
- Point at an orb to see its window's name just above the dock, as the Mac's Dock names its icons; when the dock is taller than it is wide, the name shows beside it. Point at a dot to see its name the same way and its picture in the orb.

The dock goes away when no window is in it and Connections is out of it, unless it shows every window.

To keep every open window in the dock, not only the ones put away, turn on **Show Every Window in the Dock** in **Settings** ▸ **Appearance** ▸ **Orbs**. Each open terminal window then has its orb there too, fainter than the windows put away, and the dock stays up. Click an open window's orb to bring that window to the front, or a dot to bring it forward on that tab; a machine's orb is fainter while none of its windows is put away.

### Bring a window back from the dock on Mac

- Click an orb to bring its window back where it was, at the size it had. On a terminal window's orb, click a dot to bring the window back with that tab in front. On a machine's orb, click a dot to bring back that one window, or the orb to bring back all of them.
- Click **Connections** to bring the library window back. Clicking the app's icon in the Mac's Dock, with no window on screen, brings it back too.
- **Active** and **Show All Windows** bring a docked window back too. A docked window isn't listed in the **Window** menu.

### Arrange the dock on Mac

- **Move the dock:** drag any empty part of it, between or around the orbs.
- **Where it grows:** from **Connections**, which stays where you put it. As orbs come, a horizontal dock reaches further to its right, and grows taller evenly above and below it when an orb has a ring of dots; a vertical dock reaches further down. As orbs go, it shrinks back to Connections. Near the edge of the screen, the dock moves only as far as it must to stay on screen, and comes back once it's smaller.
- **Move an orb:** drag it onto another orb to put it in that orb's place. Dropped on **Connections**, it goes first; past the last orb, it goes last. Each orb keeps its place on this Mac.
- **Row or column:** **Settings** ▸ **Appearance** ▸ **Orbs** ▸ **Dock** makes it **Horizontal** (the starting setting) or **Vertical**. A row scrolls past about seven orbs, a column past the screen's height, with an arrow at the end where there's more. **Drag the dock's edge** to make it longer or shorter: when you let go, it keeps that length as its longest, to the nearest whole orb (drag past the middle of the next orb to show it), and springs back to one orb thick. A row and a column each keep their own. After a relaunch the dock comes back at that length, or shorter when fewer orbs need it, and your drag takes even while it is still growing to its orbs. A vertical dock grows down from **Connections**, so drag its bottom edge.
- **Connect:** right-click **Connections** for **Favorites**, **Recent** and **Dock Settings…**, as on Vision Pro.

Where the dock floats is a setting: above this app's windows, or above every window. See [Orbs on Mac](library-settings.md#orbs-on-mac).

### After a relaunch on Mac

A terminal window in the dock when the app quits is in the dock again after a relaunch, and so is Connections. Databases, desktops and editors aren't reopened when the app starts, so they aren't put back.
