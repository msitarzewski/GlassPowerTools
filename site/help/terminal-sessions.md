# Work in a terminal

This page covers terminal windows and tabs, the window's sidebar on Mac and Vision Pro and its list of tabs on iPhone, moving tabs between windows, what comes back after a relaunch, Show All Windows, the session's tools menu, Focus Mode on Vision Pro and its rooms, text size, scaling the text with the window, search, pasting text, pictures and files, the Mac's right-click menu, opening SQL in the SQL editor, links and paths, previewing a file over the terminal, seeing a Mermaid diagram a program printed, selecting on Vision Pro, dropping files, the on-screen keyboard bar, snippets, recording, and the Mac's local shell.

## Windows and tabs

**On Vision Pro:** each connection opens a terminal window. To add a terminal to the same window, press ⌘T or choose **New Terminal Tab** (the plus button), then pick a saved host. Pinch and hold the plus button instead for a menu of your saved servers: each has **New Terminal**, then, under **Running**, the terminals running there in tmux that aren't open here, with where each one is. The one you choose opens as a tab of this window.

With two or more terminals, the window gets a sidebar, as a Mac window does, in its own glass, on the same plane as the window, a few points from its left edge: the window's name at the top, then a row for each terminal with its name and, under it, where it is (its repository and branch, its machine, and **in tmux** when it's kept there). Each row's symbol is the coding agent running in that terminal, in the agent's colour, or a terminal; it pulses while the terminal prints. Pinch a row to show its terminal. Pinch and hold a row for **Get Info…** (its tmux session and the rest; see [Keep terminals running with tmux](terminal-tmux.md#see-a-terminals-session)), **Copy tmux Session Name**, **Rename Tab…**, the moves below and **Close Tab**; a terminal in tmux leaves its session running, and one connected outside tmux asks first. Pinch and hold the sidebar's empty space, below the rows, for the plus button's menu of saved servers, with **New Terminal Tab…** at the top. When the window is back to one terminal, the sidebar goes. **Sidebar**, first in the window's bar, hides the sidebar and shows it again. The sidebar is outside the window, so showing or hiding it doesn't change the window's size, and the terminal doesn't move or change its rows and columns. The **Terminal View** button beside it shrinks the window into its orb when you pinch it. Pinch and hold it to choose a layout instead: **Tabs**, **Grid**, **Carousel** or **Orb** (see [Shrink a session window to an orb on Vision Pro](library-connect.md#shrink-a-session-window-to-an-orb-on-vision-pro)). **Grid** shows the window's terminals the way **Show All Windows** shows every window's: a live picture of each, the coding agent running in it, and its name and where it is, under the window's name. **Carousel** puts one terminal in front, standing out of the window toward you, with the rest turned toward it on either side, out into the room, like an album view; pinch and drag along the row to move it, pinch a terminal beside the front to bring it forward, and pinch the front to open it. In either, **Find** narrows them by name or folder, and **Previous** and **Next**, then **Open Terminal**, return to a terminal's tab; with a keyboard, the arrow keys, Return and Esc do the same. Grid or Carousel is kept on this Vision Pro. With **Auto-focus on activity** on for the window, Grid and Carousel bring forward the terminal that is printing (see [Give a terminal window its own settings](terminal-settings.md#give-a-terminal-window-its-own-settings)).

To move a terminal to another window, pinch and hold its row in the sidebar, or its picture in **Grid** or **Carousel**, and choose **Move Tab to New Window** (when the window has other tabs), or **Move Tab To** and then the window. **Move Tab To** lists the terminal windows that are open, named as **Active** names them. The terminal's tools menu (the gear button in its bottom bar) has **Move Tab To** too, with **New Window** at the top of its list when the window has other tabs. You can also drag a row from the sidebar, or the terminal's name at the top of its window, onto another terminal window: dropped on a row in that window's sidebar it takes that row's place, and anywhere else it goes after the last tab. Dragged onto another row in the same sidebar, it moves there. Let go in empty space instead, and it opens in a window of its own where you let go, still running. Both work with only one terminal in the window, so to put two windows together, drag one window's name onto the other, or choose **Move Tab To** in its tools menu. Letting go over its own window leaves it where it was. In **Grid** you can also drag a terminal's picture onto another terminal window: dropped on a picture in that window's grid, it takes that one's place; dropped anywhere else on the window, it goes after the last tab. Dragging it onto another in the same grid moves it there. A moved terminal keeps running, with its connection, its tmux session and its name, and a window whose last tab leaves closes. A coding agent's terminal takes the terminals its agent opened with it, right after it, when the window it goes to has room for them all; one of those, moved on its own, goes alone.

**On Mac:** terminals open in a terminal window with tabs. Each tab can be split into panes.

| Action | Where | Shortcut |
|---|---|---|
| New tab with a shell on this Mac, in tmux when that's on | **New Terminal Tab** (the plus button) | ⌘T |
| New tab with a shell on this Mac outside tmux | **New Basic Terminal Tab** | ⌃⌘T |
| New tab on the same machine | **New Tab on alpha**, with the machine's name | ⇧⌘T |
| New window | **New Terminal Window** | ⌘N in a terminal window |
| Split with a local shell | **Split Right**, **Split Down**, in the **Terminal** menu and the pane's tools menu | ⌘D, ⇧⌘D |
| Split with a saved host | **Connect Saved Host…** or **Connect Saved Host in Split…** | ⌥⌘T |
| Next pane | **Focus Next Pane** | ⌥⌘] |
| Close pane | **Close Pane** | ⌥⌘W |
| Close tab | | ⌘W |
| Move the selected tabs to a new window | **Move Tab to New Window**, or right-click the tabs | |
| Go to tab 1–9 | | ⌘1–⌘9 |
| This window's tabs, live | **View ▸ Terminal Overview**, or **Terminal Overview** in the toolbar | ⌥⌘G |
| Every window, and every terminal tab, at once | **Window ▸ Show All Windows** | ⇧⌘\ |
| Find in the focused pane | **Edit ▸ Find ▸ Find…**, **Find Next**, **Find Previous** | ⌘F, ⌘G, ⇧⌘G |

**Terminal Overview** shows this window's tabs the way **Show All Windows** shows every window's: a live picture of each, the coding agent running in it, a wave along the bottom while it prints, and its name and folder when you point at it or select it. At the top, choose what to show: **All**, **Needs You** or **Finished**, each with how many it has (see [Show only what needs you](library-connect.md#show-only-what-needs-you)); Tab goes to the next choice and Shift-Tab to the one before. Type to find a tab by name or folder (⌫ takes back a letter), move with the arrow keys, press Return or click a tab to open it, and press Esc or click beside the tabs to go back. In a window opened from a Workgroup, **All tabs** and **This workgroup** choose which tabs it shows. **Grid** and **Carousel**, under the tabs, choose how they stand. **Carousel** puts one tab in front, large, with the rest turned toward it on either side and reflected below, like an album view: swipe on a trackpad, drag, scroll or press the arrow keys to move along the row, click a tab beside the front to bring it forward, and click the front or press Return to open it. Your choice is kept on this Mac. With **Auto-focus on activity**, the tab printing is selected as it prints (in **Carousel**, the tab in front stays at least three seconds before the next one printing comes forward), so the overview can stay up as a live wall: after a few seconds without the pointer or a key, its controls and the window's toolbar fade away until you move. **Show All Windows** ▸ **Blur previews** softens its pictures too.

The plus button opens a new tab as ⌘T does. Its menu has **New Terminal**; **New Basic Terminal**, a shell on this Mac outside tmux (see [Open a terminal without tmux](terminal-tmux.md#open-a-terminal-without-tmux)); and **New Terminal on**, which lists every saved host with a Terminal service by its machine's name and opens a tab there, in tmux when that host keeps its terminals in tmux. A host with terminals running there in tmux is a submenu instead: **New Terminal**, then, under **Running**, each of its running terminals that no tab shows, with where it is and when it was last used. **Running on This Mac** lists this Mac's own tmux sessions that no tab shows. The running terminal you choose opens as a tab of this window, attached to its session. A Terminal service you gave a name of its own shows it after the machine's, for example **alpha — Admin shell**, and two that would still read the same show their user names, for example **alpha (root)** and **alpha (ann)**. **Connect Saved Host…** and the command palette name them the same way.

**Active Connections** (⚡) in the window's toolbar brings the Connections window forward, open on **Active** (see [Connect and switch between sessions](library-connect.md)). The window has one; its panes have none of their own.

The window's sidebar lists its tabs. Opening it, with the sidebar button at the top left of the window, makes the window wider by the sidebar's width, toward the left, and closing it makes the window narrower again. The terminal keeps its size, so its rows and columns don't change, and it stays where it is unless the window is at the edge of the screen. In full screen, or when the screen has no room for the wider window, the sidebar takes its room from the terminal instead. **Terminal Overview** hides the sidebar without changing the window's size.

A new local tab, window or split opened while a local terminal is in front starts in the folder that terminal is in, as Terminal.app's Same Working Directory does; opened from anywhere else, or when that folder no longer exists, it starts in your home folder, or in the working directory set in Settings.

A tab is named after what is running in it: the title a program set (Claude Code's task, the file open in vim), else the Git repository it is in, else the folder it is in. In your home folder it takes its Workgroup's name, or, in tmux, its session's name as **Active** shows it (**Terminal 1**), or else the shell's. Below the name: where it is, and **in tmux** when it is kept in tmux. In a Git repository, where it is reads as the repository and branch, then the folder inside the repository, for example **app · main · Sources**. A long branch name is shortened in the middle. After you switch branches in it, the tab shows the new branch within a few seconds, or within about 15 seconds over SSH. On a machine you reach over SSH, that machine's `git` is asked; without `git` there, the tab shows the folder as before. Over SSH the repository and branch come before the machine's address. In tmux, over SSH too, the title, folder and name come from the tmux session, so the tab, **Active** and your other devices call the terminal the same; a name given on another device shows in the tab while it is open (see [Keep terminals running with tmux](terminal-tmux.md)).

Click a tab to show it. Its terminal takes the keyboard, so what you type, the arrow keys included, goes to the terminal, not to the list of tabs. To work with several tabs at once, ⌘-click them in the sidebar, or ⇧-click to select a range; the window shows the tab you clicked last, and the keyboard stays with the sidebar. Right-click the selection for **Move 3 Tabs to New Window** (with however many you chose), which opens one window holding them in their order, still running, or **Close 3 Tabs**, which asks first under the same rules as closing one. **Move Tab to New Window**, in the **Terminal** menu and under **Tab Actions** in the toolbar, moves the selected tabs too; when they are every tab in the window, that window closes. To bring windows together, drag a tab from the sidebar onto another terminal window, anywhere on it, sidebar open or not: it moves there with its terminals still running, and a window whose last tab leaves closes. A coding agent's tab takes the tabs its agent opened with it, right after it, whether you drag it or choose **Move Tab to New Window** (which then says how many tabs move, for example **Move 3 Tabs to New Window**); a tab the agent opened, moved on its own, goes alone. Click at the far left of an agent's tab, where its state bar is, to collapse the tabs its agent opened under it (see [Let agents work in tabs](terminal-agent-tabs.md#what-you-see)). Dropped on the other window's sidebar, it lands where you drop it; dragging a tab within the sidebar reorders it. Double-click a tab, or right-click it, to rename it. Each tab's symbol is the coding agent running in it, in the agent's colour, or a terminal; it pulses while a terminal in the tab prints: while what it shows changes, not while a program only redraws it, as one blinking its cursor does. Right-click the sidebar's empty space, below the tabs, for the same choices as the **+** button in the toolbar: **New Terminal**, **New Basic Terminal**, the terminals running on this Mac, and **New Terminal on** a saved host. Hold the pointer over a tab for what is in it: for each of its terminals, its tmux session and machine (or **On this Mac, not in tmux**), what is running in it, and the folder, for example **tmux session glass-24 on this Mac** and **Codex in ~/src/shop**. Closing a tab that has an SSH session, a recording, a connection in progress or running commands asks first. A terminal kept in tmux doesn't count: closing it leaves it running, and **Active** lists it (see [Keep terminals running with tmux](terminal-tmux.md)). A Mac's local terminals kept in tmux work the same way, listed under This Mac. Closing a tab never changes a saved Workgroup.

**On iPad and iPhone:** the plus button (**New Terminal Tab**) adds a terminal to the current set. Touch and hold it for the menu of saved servers and their running terminals described for Vision Pro above; the one you choose joins this set. iPad shows the terminals as tabs. On iPhone, tap the terminal's name at the top for the set's terminals, listed as the sidebar on Vision Pro lists them: each with its name, where it is, and the mark of the coding agent running in it, else a terminal, which pulses while it prints. A terminal an agent opened is set in under the one that opened it, joined to it by a line (see [Let agents work in tabs](terminal-agent-tabs.md)). Tap a row to show that terminal, or touch and hold it for its menu: **Get Info…**, **Rename Tab…**, **Move Tab To** and **Close Tab**. Touching and holding the name itself offers the menu of the terminal on screen.

With two or more terminals, **Terminal View**, at the top left beside the back button, chooses **Tabs**, **Grid** or **Carousel**. **Grid** shows the terminals the way **All Windows** shows every window's: a picture of each, its name and where it is, under the set's name. **Carousel** puts one in front, large, with the rest turned toward it on either side and reflected below, like an album view: swipe along the row, tap one beside the front to bring it forward, and tap the front to open it. In either, tap a terminal to open it and tap beside them to go back; the search field at the top narrows them by name or folder, and with a keyboard the arrow keys, Return and Esc work as on a Mac. Touch and hold one for its tab's menu. A terminal draws its picture only while it is on screen, so the others show the picture they had when you last left them, and one you haven't opened yet shows a terminal symbol. Under the search field, choose what to show: **All**, **Needs You** or **Finished**, each with how many it has (see [Show only what needs you](library-connect.md#show-only-what-needs-you)). A terminal that hasn't connected yet on this device is only in **All**, since the device doesn't know yet what its agent is doing. Grid or Carousel is kept on this device. To move a terminal into another open set, open the tools menu (**Tools** ▸ **Session**) or touch and hold its tab in the sidebar on iPad, or its row in the list the name at the top opens on iPhone, and choose **Move Tab To**, then the set. On iPad, **Move Tab to New Window** (in the tools menu, **Move Tab To** ▸ **New Window**) opens it in a window of its own (when the set has other terminals). The terminal keeps running; a set whose last terminal leaves closes, and the screen shows the set it went to.

**After a relaunch on Vision Pro, iPad and iPhone** (the app quit, crashed or was updated), the terminal windows and sets you had open come back once the library has loaded: their terminals in the same order, the same one selected, with their names and the window's own settings. Each terminal kept in tmux goes back into its own session, with everything still running there (see [Keep terminals running with tmux](terminal-tmux.md)). A session that ended while the app was away isn't made again: its terminal closes when it finds the session gone, or when **Active** checks the machine, as it would after `exit`. Any other terminal in it comes back as a new terminal on the same machine; what was running in it is gone. A window or set comes back only when a terminal in it is kept in tmux.

- **On Vision Pro** each window comes back as you left it: open, in the orb dock, or standing as its orb, at the size it had (see [Shrink a session window to an orb on Vision Pro](library-connect.md#shrink-a-session-window-to-an-orb-on-vision-pro) and [Gather orbs in a dock on Vision Pro](library-connect.md#gather-orbs-in-a-dock-on-vision-pro)). Every terminal in it connects. A window you closed doesn't come back; its terminals keep running, and **Active** lists them.
- **On iPad and iPhone** the set that was on screen is shown again, and only its terminal on screen connects; the others connect when you switch to them, and the other sets are in **Active**.
- A set whose last terminal ended, or that you closed in **Active**, doesn't come back. A terminal on a machine you removed, or one that allows legacy algorithms (which asks each time), is left out, and a message says so.
- Your saved Workgroups are never changed by this.

**On Vision Pro, iPad and iPhone**, a terminal is named the way the Mac names its tabs: the name you gave it, else the title its program set, else its Git repository, else its folder, else its server. For a terminal kept in tmux, these come from its tmux session, so a name you give a tab on your Mac shows on your other devices too, without reconnecting. In a repository, the repository and branch come before the machine's address. To rename a terminal, touch and hold its tab (on Vision Pro, pinch and hold its row in the sidebar or its card in **Grid**; on iPhone, its row in the list the name at the top opens, or the name itself), and choose **Rename Tab…**. Leave the name blank, or choose **Use Automatic Name**, to go back to the automatic name. A terminal kept in tmux keeps the name on its session, so every device shows it.

## When a terminal rings its bell

Programs ring the terminal's bell to ask for you: a coding agent waiting for an answer, a long command finished. When that happens in a terminal you're not looking at, its tab stays marked in orange until you go to it:

- **A tab in an open window** has an orange bar at the left edge of its row in the sidebar (Vision Pro and Mac). On iPhone, the name at the top has the bar while another terminal in the set rang, and that terminal's row has it in the list the name opens; on iPad, the tab's symbol becomes an orange bell.
- **Active**: the row of the window it is in has the bar, as a tab's row does in the sidebar. A terminal kept in tmux also keeps its bell on its tmux session, so **Active** on your other devices marks it too, a terminal open on your Mac included, and so does a terminal that rang while your iPhone was put away. **Active** shows it as of its last check of the machine (**Check Machines**, or pull down on iPhone and iPad, checks again), and it goes once you look at that terminal on any of your devices.
- **A window in the orb dock, or shrunk into its orb**: that tab's icon on the orb glows orange behind it. A window with one terminal, whose orb has no tab icons around it, gets an orange rim.
- **Show All Windows, Grid, Carousel and Terminal Overview**: the terminal's picture has the bar at its left edge.
- **On Mac, wherever its window is**, on another desktop, covered by other windows or minimized: the app's icon in the Dock counts the terminals that rang, a notification says which ("*name* rang its bell"), or both. Choose which in Settings ▸ **Connections**, under **A bell rung out of sight**; the count is the default. The count and the notification go once you look at the terminal, and clicking the notification brings that terminal forward. macOS shows them only while Glass Power Tools is allowed notifications, with badges for the count: the app asks once, as it starts, and the choice is then in System Settings ▸ Notifications.

Choosing the tab clears it. A bell in the terminal you're looking at leaves nothing behind, and the mark appears whether or not **Bell enabled** plays a sound (see [Terminal settings](terminal-settings.md)).

## A coding agent's state

A terminal running a coding agent shows what the agent is doing, everywhere a bell shows, with bars of other colours. Codex, OpenCode, Pi and Antigravity's CLI say so themselves. For Claude Code, the terminal reads it from its screen, and for Perplexity from the title it sets.

- **Working**: the agent's mark pulses. A number on the mark counts the background agents it has at work: Claude Code's background agents, and Codex's sub-agents in the Mac's own terminals.
- **Needs you** (a permission, a question, a login): an orange bar. On Mac, a wait that begins out of sight is counted on the Dock icon, or notified, as a bell is.
- **Done**: a green bar, when it finished while you weren't looking.
- **Error**: a red bar.

Each bar stays until you look at that terminal. When a tab has more than one, the bar shows the most urgent: needs you, then an error, a bell, done. **Get Info** shows the agent's **State** too, and for Codex on a Mac, what its plan has left (**Plan**), read from Codex's own files on that Mac. Pi reports its state when `PI_PROGRAM_STATUS=1` is set, and Antigravity's CLI when `AGY_CLI_OSC7501=on` is, which the Mac's own terminals do for you. In a Mac terminal opened before that was set, the app answers Antigravity's CLI when it starts, and it reports all the same. Perplexity's title says its state unless you turned titles off in it (`/config title off`).

## When a terminal loses its connection

When an SSH terminal's connection drops, its text dims and a panel in the middle of the terminal says **Connection Lost** and why; one that couldn't connect says **Couldn't Connect**. **Reconnect** connects it again where it is, and **Close Terminal** closes it (on Mac its pane, and the tab with its last). The dimmed text stays there to read, scroll and copy.

With **Auto-reconnect on disconnect** on (see [Terminal settings](terminal-settings.md#connections)), the panel shows a spinner and each try, up to five, and **Cancel Reconnect** stops trying. A terminal kept in tmux comes back to its tmux session as it was (see [Keep terminals running with tmux](terminal-tmux.md)).

A machine that doesn't answer, such as a laptop asleep in a bag, is said to be one: "*name* didn't answer. It may be asleep, or off the network." The app waits 15 seconds for an answer. When one terminal finds its machine not answering, that machine's other terminals in the window say so at once rather than each waiting in turn, and Active stops showing them as **Detached**, since it couldn't check.

**Tailscale.** A machine at a Tailscale address (one from 100.64 to 100.127, Tailscale's IPv6 addresses starting fd7a:115c:a1e0, or a name ending in .ts.net) can be reached only while Tailscale is on this device. With it off, the terminal says **Tailscale Is Off** at once, rather than after a wait. Turn on Tailscale, then choose **Reconnect**. Databases and remote desktops at those addresses say the same. This needs nothing set up; it is separate from the Tailscale device list in Settings (see [Terminal settings](terminal-settings.md#tailscale)).

## Show All Windows

See every terminal window and its tabs, with every other window you have open, at once, as live pictures, and go straight to one. **On Mac** press ⇧⌘\, or pinch in on a terminal or remote desktop window; **on iPad and iPhone** pull down from the bar at the top of the screen, or touch and hold ⚡; **on Vision Pro** pinch and hold ⚡, and choose **Around You** to stand the pictures around you. On the Mac you can also drag a terminal's picture onto another window's group to move that tab there. See [See everything open with Show All Windows](library-connect.md#see-everything-open-with-show-all-windows).

## The session's tools menu

Each SSH terminal has a tools menu: the gear button in its toolbar on Mac, or in its bottom bar on Vision Pro. It holds **Search**, **Clear**, **Open Folder in Editor** (it opens the machine's project whose folder is the shell's, or holds it, or else the folder as a project in the Editor; your home folder when the shell doesn't say where it is), **Snippets**, **Start Recording…**, **Recordings**, on Mac **Split Right** and **Split Down** (a shell on this Mac beside or below this pane, as ⌘D and ⇧⌘D open), **Duplicate Session**, on Vision Pro and iPad **Move Tab To** when there is somewhere to move it (see [Windows and tabs](#windows-and-tabs)), **Reconnect**, **Disconnect** (**Detach** for a terminal kept in tmux; **Close Terminal** for one whose connection has ended), and **Settings**: **This Window** for the window's own settings, **All Terminals** for the settings every terminal shares (see [Give a terminal window its own settings](terminal-settings.md#give-a-terminal-window-its-own-settings)), and the session's port forwards.

**On iPhone and iPad:** the tools menu and the buttons below are in **Tools**, at the bottom of the terminal and on the bar above the on-screen keyboard. **Settings** is a row of its own there, and the rest of the tools menu is under **Session**. **On iPhone held sideways**, **Tools** is in the top bar beside **+** and ⚡, so the terminal gets the whole height.

Beside the tools menu:

- **Open Folder Here** opens the folder the shell is in, in the file browser. In tmux it asks tmux. Otherwise it takes the folder the shell reports, or else the one its prompt puts in the window's title, as bash does on Ubuntu, Debian, Fedora and Arch, even while a program such as Codex has the title. A shell that says neither opens the browser at your home folder. **On Vision Pro**, pinch and hold it for **Open in Files** and **Open in Editor**; **on Mac**, **Open Folder in Editor** is in the tools menu. **Open in Editor** opens that machine's project whose folder is the shell's, or holds it, and otherwise opens the folder as a project in the Editor.
- **Scale Text**, **on Vision Pro, Mac and iPad**: see [Scale the text with the window](#scale-the-text-with-the-window).
- **Focus Mode**. **On Vision Pro** it surrounds you with an environment: the room dimmed, a built-in, or a 3D room or 360° photo of your own; see [Focus Mode on Vision Pro](#focus-mode-on-vision-pro). **On Mac** it makes the window full screen.
- **AI Assistant**, when Apple Intelligence is available (**on Vision Pro**, in the tools menu). It suggests a command from a description; **Review & Run** shows the exact command and asks before sending it. When a command fails, it can explain the error and suggest a fix; a fix that is advice rather than a command is shown to read, with nothing to run. If the suggestions keep coming, for example while a test run prints "failed" on purpose, open the menu beside the suggestion's close button: **Pause in This Terminal** stops them in this terminal until it closes, and **Turn Off Error Suggestions** stops them everywhere, until you turn **Suggest fixes for errors** back on in **Settings** ▸ **Connections**.

## Focus Mode on Vision Pro

The moon in a terminal window's bar opens Focus Mode around you, and closes it. Focus Mode is one for the app: it stays open as windows go into the dock and come back, the moon of every terminal window is filled while it is open and closes it, and it closes by itself when you close your last terminal. Pinch and hold the moon to choose what surrounds you; choosing one opens Focus Mode if it isn't open. While Focus Mode is open, the same menu has **Fine Position…**.

**Settings** ▸ **Terminal** ▸ **Focus Mode** (**All Terminals** in a terminal window's settings) chooses for every window. It lists them in three groups, as the moon's menu does:

- **In Your Room** keeps the room you're in around you, dimmed: **Dimmed Room** alone (the starting setting), or with something drawn on it or standing in it: **Contours**, **Paint**, **Stained Glass**, **Wireframe**, **Lava**, **Quicksilver**, **Anemone** and **Bubbles**.
- **Environments** put a world in its place: **Night Sky**, **Dusk**, **Grid** and **Studio**, and three that move, **Aurora**, **Tunnel** and **Dunes**.
- **Yours** are your own 3D rooms and 360° photos.

The ones that move are described in [Ones that move](#ones-that-move). The moon's menu chooses the same setting. With **Sync terminal settings** on, the choice for every window, **Open Immersed** and **Room Sound** are the same on each of your Vision Pros; your other devices never change them.

- **Add Environment…** adds a 3D room (USDZ or Reality) or a 360° photo, a picture twice as wide as it is tall, from Files; you can also drop one on the list. Each is checked first, and one that can't be added says why: a picture that isn't twice as wide as it is tall, say, or a file named like a 3D file that isn't one inside.
- Yours are kept in **iCloud Drive ▸ Glass Power Tools ▸ Environments**, so a file put there from your Mac or iPhone appears on your Vision Pro too. Without iCloud Drive, the ones you add stay on this Vision Pro. One still in iCloud downloads when you choose it.
- Pinch and hold one of yours to delete it, from iCloud Drive and every device that shares it.
- A 3D file smaller than a room, under 2.5 m across, stands on the floor ahead of you instead of around you. **Try Out and Fit…** can make it bigger.
- **Open Immersed** opens Focus Mode all the way around you instead of partway; the Digital Crown still brings your room back.
- **Room Sound** is how loud a room's own sounds are (see [A room's own life](#a-rooms-own-life)).
- **Try Out and Fit…**, below the list for a chosen 3D room, or in a room's pinch-and-hold menu, opens it around you with a window to fit it: **Its numbers are in** (a room that's far too big or small usually has the wrong units), its **Size**, from ¼× to 4×, its **Floor**, raised or lowered, and **Start Here** for where you begin. Until you choose **Start Here**, you start at the file's own camera, or in the middle of the room. **Done** keeps the fit beside the file, for every Vision Pro.

### Ones that move

These move slowly by themselves. With **Reduce Motion** on, they hold still.

**In your room**, dimmed behind them:

- **Contours**: rings of light, centred where your head is as it opens, lie across your walls, floor and furniture and move slowly outward.
- **Paint**: slow swirls of colour washed over your walls, floor and furniture, two coats flowing different ways.
- **Stained Glass**: the coloured light of two arched windows, as from a high window behind you, falls on the wall ahead and the floor. It sways a little as the sun moves, and brightens and dims as clouds pass.
- **Wireframe**: your room drawn in green lines, with characters falling down every wall around you.
- **Lava**: glowing blobs rising and sinking slowly either side of you, stretching as they go.
- **Quicksilver**: a ball of liquid metal floating to your right, its surface always moving, mirroring the room, with droplets circling it.
- **Anemone**: a neon sea anemone standing on the floor ahead, its tentacles swaying in a current.
- **Bubbles**: soap bubbles rising round you, catching colours, gone at the top.

These open with your room showing, not partway, and the Digital Crown doesn't dial them. They are placed by where you are and which way you face as Focus Mode opens, and nothing comes between you and your windows: what floats keeps to your sides, and the anemone stays below your windows, smaller when you sit.

**Contours**, **Paint**, **Stained Glass** and **Wireframe** draw on your room, so Vision Pro has to sense its shape: the first time you choose one, it asks to access your surroundings. What it senses stays on your Vision Pro. If you said no, turn on **Glass Power Tools** in **Settings** ▸ **Privacy & Security** ▸ **Surroundings**, then choose it again. What they draw fills in as Vision Pro senses more of the room, so look around.

**In a world of their own:**

- **Aurora** is **Night Sky** with northern lights: two curtains of green and violet light that drift slowly around the sky and brighten and fade.
- **Tunnel**: rings of light arch over you, one after another into the distance, toward a glow at the far end. Pulses of light run along them toward you, and beams turn slowly along the walls.
- **Dunes**: a desert under a low sun. The sand is flat where you stand and rises into dunes that cast long shadows; ripples drift across the sand at your feet, and a haze of dust goes slowly round the horizon.

### Move about inside

In a 3D room, and in **Night Sky**, **Dusk**, **Grid**, **Studio** and **Aurora**, you can move about. A 360° photo, **Tunnel** and **Dunes** stay where they are.

- **Go somewhere:** look down at the floor where you want to go and pinch. A green target shows; move your hand the way you want to face, then let go. Raise your hand to cancel. Only the floor can be landed on: pinching a desk's top, a shelf or a step shows the target grey, and nothing happens.
- **Turn:** pinch the sky or a wall and swing your hand left or right to turn 45°.
- **Fine Position…**, from the moon's menu while one of your 3D rooms is open, opens a small window beside you: the arrows step you 2 cm the way you face, the corners turn you 1°, and **Room Height** raises or lowers the room 1 cm, for lining a room's desk up with yours. Hold a button to keep going. It shows how far you are from where the room starts you. **Keep This Spot** makes where you stand, facing the way you face, where the room starts you on every Vision Pro. The room's height is kept as you change it.

### A room's own life

A 3D room can bring more with it, and Focus Mode plays it:

- **What moves in it**, such as traffic, birds or water, plays round and round, from a different point each time you open the room, so what passes now and then comes when it will. With **Reduce Motion** on, the room stands still.
- **A wall clock** in it keeps your Vision Pro's time, with Reduce Motion on too.
- **A digital clock and date**, where the room has a place for one: the time, as your Vision Pro writes it, with the weekday and date under it.
- **Sounds** the room brings with it. Some come from a place in the room, some fill it, and some play now and then. **Room Sound**, in **Settings** ▸ **Terminal** ▸ **Focus Mode**, sets how loud they are, from silent to full; it starts at 70%. Sounds play with Reduce Motion on.
- **Events** now and then, such as a flock crossing the sky or an airship passing far off. None happen with Reduce Motion on.

Sounds or events still on their way from iCloud are left out this time; they're there the next time you open the room.

## Text size

Make the text larger or smaller, or reset it, from the menus below; on Mac and Vision Pro with a keyboard, press ⌘+, ⌘- or ⌘0. This changes the current terminal only.

- **On Mac:** **Terminal** ▸ **Increase Font Size**, **Decrease Font Size** and **Reset Font Size**.
- **On Vision Pro:** **Font Size** ▸ **Increase**, **Decrease** and **Reset**, in the tools menu (the gear button in the window's bar).
- **On iPad and iPhone:** **Tools** ▸ **Font Size** ▸ **Increase**, **Decrease** and **Reset**.

The largest size in Settings is 28 points. **On iPhone, iPad and Vision Pro**, the terminal's text also grows with the system's text size while **Scale with System Text Size** is on in **Settings** ▸ **Terminal**; see [Terminal settings](terminal-settings.md#terminal).

In a window that scales its text, these size the window instead; see below.

## Scale the text with the window

Making a terminal window smaller normally gives the terminal fewer rows and columns, and the program in it redraws to fit. With **Scale Text**, the terminal keeps its rows and columns, and its text grows and shrinks with the window instead: a terminal of 120 columns and 40 rows stays 120 × 40 in a small window.

**On Vision Pro, Mac and iPad**, choose **Scale Text** in the terminal window's bar: **on Vision Pro** in the bar below the window, **on Mac** in the toolbar, and **on iPad** in **Tools**. Choose it again to turn it off. It changes this window only. To have every window scale, set **When a window is resized** to **Scale the Text** in **Settings** ▸ **Terminal**; see [Terminal settings](terminal-settings.md#terminal). iPhone has no Scale Text: its terminal fills the screen.

While a window scales:

- The terminal keeps the rows and columns it had when you turned Scale on. A window that opens scaling keeps the ones it opens with; **on Mac**, that is the size a new terminal opens at: **Initial Terminal Size** in Settings, or the Terminal service's own **Columns** and **Rows**.
- The program in the terminal isn't told the window changed size, so it doesn't redraw.
- **On Vision Pro and Mac**, the window keeps the terminal's shape as you resize it. **On Mac**, a window split into panes doesn't: each pane scales into its own part. **On iPad**, a window can be any shape, and the text is centred in it.
- The text size commands size the window instead. **On Vision Pro and Mac**, ⌘+ and ⌘- make the window a tenth larger or smaller, and ⌘0 sizes it so the text is at its font's own size; **on Mac** they do nothing in full screen. **On iPad**, **Increase** makes the window larger, and **Reset** does when the text is smaller than its font's own size; **Decrease** does nothing, because iPadOS doesn't let an app make a window smaller.
- Changing the font size in Settings shows no change: the window sets the text's size.

Turning Scale off gives the terminal the rows and columns that fit the window, and the program redraws.

**On Mac**, Scale applies to terminals on this Mac too, tmux tabs included.

> [!NOTE]
> On iPad, Scale has been tried only in Apple's iPad simulator so far.

## Suggestions as you type

At a shell prompt, the terminal offers the rest of the command you're typing.

- **On Mac**, the rest is drawn in grey after the cursor. At the end of the line, → or ⌘→ takes all of it and ⌥→ its next word. Typing on leaves it alone; nothing reaches the shell until you take it.
- **On iPhone and iPad**, up to three suggestions stand in a row above the keyboard's bar while the keyboard is up. Tap one to type the rest of it.
- **On Vision Pro**, the same row stands under the window's bar, for the terminal in front.

They come from the commands you've run on that machine (those you run often, lately or in the same folder first), your snippets, your library (machine names after `ssh` and `scp`, database names after `psql` and `mysql`), the folder you're in (Git branches, package scripts, `make` and `just` targets, file names), the subcommands and options of common tools such as `git`, `docker` and `npm`, the programs on the machine, and words printed above the prompt. A path completes as you type it: `cd ~/Software/gl` offers the folders in `~/Software` whose names start with `gl`, each with its slash, so the next level follows at once. After `cd` only folders are offered, and a hidden name waits until you type its dot. On a server, the names come over the terminal's SFTP connection.

Nothing is offered in a program that fills the screen, such as `vim` or `less`, at a password prompt, or when the terminal can't tell what's on the line. When zsh-autosuggestions or fish draws its own grey text, the app's stands aside.

**The terminal has to know where the prompt is.** A terminal on this Mac needs nothing. A terminal on a server needs the shell integration on that machine: in **Settings** ▸ **Suggestions**, under **Shell integration on your machines**, choose **Install** beside the machine while a terminal is connected to it. It adds one line to `~/.zshrc`, `~/.bashrc` or fish's `config.fish`, and a script in `~/.config/glasspowertools`; **Remove** takes both out. Terminals opened afterwards are followed. A shell already marked by iTerm2's, VS Code's or Ghostty's integration needs nothing more.

The commands you run are kept on this device only, never synced, up to 5,000 for each machine, and never one that looks like it carries a password or token, or that you typed with a space first. **Settings** ▸ **Suggestions** turns suggestions or any of their sources off, reads a machine's own shell history in, and forgets what's kept; see [Suggestions](terminal-settings.md#suggestions).

## Search

Choose **Search** from the tools menu, or press ⌘F (on Mac, **Edit ▸ Find ▸ Find…**; on iPad and Vision Pro, with a hardware keyboard). Type, then press Return: the first match is the newest, and each Return goes on to an older one. The arrows step to older and newer matches, the bar shows how many there are, and Escape closes it. **On Mac**, ⌘G (**Find Next**) and ⇧⌘G (**Find Previous**) step older and newer too, and with the bar closed they open it with the last word searched for.

In a terminal kept in tmux, the terminal holds the session's history, so text that has scrolled away is found there too. With tmux older than 3.2, tmux searches its own history instead, and closing the bar returns to the live prompt. In a program that fills the screen, such as `less` or `vim`, only what's on screen can be searched: use the program's own search.

## Paste

Pasting a single short line sends it straight away. Text with more than one line, or longer than 4,096 bytes, opens **Review Terminal Paste** first. Edit it if needed, then choose **Paste**, or press ⌘↩ with a keyboard (Return adds a new line to the text). Clipboards larger than 262,144 bytes are refused. If a review is still waiting when you paste or drop something else, the newer text takes its place.

A paste is text, never keys. Control characters in it, such as Escape or Control-O, are left out, as xterm leaves them out; tabs and line breaks go through. Text copied from a web page can hide characters like these where you can't see them, and the terminal would take them as keys you pressed: one can end the paste early, so that what follows runs as if you had typed it. To send Escape or a Control key, press it, or use the keys on [the on-screen keyboard bar](#the-on-screen-keyboard-bar).

Text copied from a program that wraps its lines to the window, such as an AI coding agent's reply, has a line break wherever the window ended, and the terminal would send each break as Return. When a paste looks wrapped like that, the review offers **Join Wrapped Lines**, which puts each paragraph back on one line, and says the width it was wrapped at and how many lines become how many. It is on to start with, and the review remembers whether you left it on. While it is on, a paste that joins to a single short line is sent straight away, with no review. Only lines under a bullet or an indent are joined, so commands, code blocks, tables and a line ending in `\` stay as they are. Lines indented deeper than the text around them are code, as an agent sets code under its reply, and keep their line breaks, as does every line of a Mermaid diagram. Turning it on or off replaces the text in the review, so make your edits after choosing.

**On iPhone, iPad and Vision Pro**, pasting a picture, such as a screenshot or a photo, or a file such as a PDF, sends it to the terminal's machine and types its path at the cursor, as dropping it does (see [Drop files on a terminal](#drop-files-on-a-terminal)). It goes into `~/.cache/glass-power-tools/dropped/`, in a folder for the day; a picture with no name of its own is called `Pasted`, for example `Pasted.png`. Nothing is run: press Return yourself.

**On Mac**, ⌘V with a picture on the clipboard, such as a screenshot or an image copied from Preview, Safari or Photos, types a picture's path in the same way: in a local terminal it is saved on this Mac first, and in an SSH terminal it is uploaded to the drop folder on the machine. A program such as Claude Code takes the typed path as the picture. When the clipboard holds text beside the picture, as Excel, Numbers and Word copy it, the text is pasted. To send a file, drag it onto the terminal.

## Move along the line you're typing (Mac)

The keys that move through text everywhere on a Mac move through the command you're typing, as in Apple's Terminal:

- **⌥←** and **⌥→** move back and forward a word.
- **⌘←** and **⌘→** go to the start and end of the line.
- **⌥⌫** deletes the word before the cursor, and **⌥⌦** (fn-⌥-Delete on a laptop) the word after it.
- **⌘⌫** deletes back to the start of the line. In zsh it clears the whole line.
- **⌥-click** on the line you're typing puts the cursor there. It works across a line that wraps onto the next row, but not in a full-screen program such as vim, or in one that uses the mouse.

They send what bash, zsh and most command-line programs take for these moves (⌥← and ⌥→ the same as Esc B and Esc F, ⌘← and ⌘→ the same as ⌃A and ⌃E).

## Right-click in a terminal (Mac)

Right-click, or Control-click, in a terminal for **Look Up**, **Copy**, **Paste** and **Select All**. The selected text also works with **Services**. Right-clicking a word outside the selection selects that word first; right-clicking inside the selection keeps it. **Paste** goes through the same review as ⌘V. On SQL, the menu starts with **Open in SQL Editor**; see below.

### Copying from a program that uses the mouse (Mac)

A program that takes the mouse, such as Claude Code in its full-screen mode, makes its own selection when you drag, and some, Claude Code among them, copy it as you let go. ⌘V then pastes it, and ⌘C has nothing more to do: it goes through quietly, as long as nothing else has been copied since. A program that doesn't copy by itself leaves ⌘C with nothing to copy. To select with the terminal instead, hold **Shift** while you drag (unless the program asks for Shift too); ⌘C then copies that selection as usual. A program on another machine can't reach this Mac's clipboard, so there Shift-drag is the way.

## Open SQL in the SQL editor (Mac)

**On Mac**, right-click a SQL statement a terminal shows, such as a query in a log or one an AI agent wrote, and choose **Open in SQL Editor**. The whole statement is selected first, up to its `;` or the next blank line, so you can see what will be taken; a selection you right-click inside is used as it is, when it is SQL.

- When the terminal's machine has one database service, the item names it underneath.
- When it has several, **Open in SQL Editor** is a menu of them.
- When it has none, the item is dimmed and says **No database on this machine**.

The databases offered are the machine's own Database services and those reached through its SSH connection (see [Encryption and the SSH tunnel](database-encryption-and-tunnel.md)); for a local terminal, those of **This Mac**.

The statement opens in a new SQL document on that database, **never run**: run it yourself when you've read it. If the database isn't connected, it connects first. When the statement names a table the server has, that table opens beside the SQL, and its database becomes the active one. See [Write and run SQL](database-sql-editor.md).

## Links and paths

**On Mac**, right-click a web address or a path the terminal shows, and the menu starts with what can be done with it. **On Vision Pro**, pinch and hold on it and let go without moving for the same actions.

- On a web address: **Open Link**, which asks before opening it in your browser, and **Copy Link**. **Open Link** is offered only for an `http` or `https` address with no user name or password in it.
- On a web address of a 3D model, one ending in `.usdz`, `.usd`, `.usda`, `.usdc` or `.reality`, the question's button is **Open in 3D**. The model is downloaded, up to 512 MB, and shown here in 3D: **on Mac** in the Editor, **on iPhone and iPad** in AR Quick Look, and **on Vision Pro** in Quick Look, where you can walk around it. (Quick Look opens USDZ and Reality files; any other USD file is shown in the Editor instead.) **Downloading 3D model…** shows while it comes. A file that turns out not to be a model is not kept, and **Couldn't Open the Model** says why.
- On a path: **Quick Look** on Mac and Vision Pro (see [Preview a file over the terminal](#preview-a-file-over-the-terminal)); **Open in Editor**, which opens a file as a tab or a folder as a project, on the machine the path is on; **on Mac**, **Open in Preview** for a file the Mac's Preview opens, such as a picture or a PDF, copied from the server first when it is on one; **Show in Finder** for a path on this Mac, or **Show in Files** for a path on a server, which opens the file browser at its folder; **Watch Log File**; and **Copy Path**.
- On a log file, **Watch Log File** comes first, after **Quick Look**. A log is a file whose name ends in `.log`, `.out`, `.err`, `.stdout`, `.stderr`, `.output` or `.trace`, or in one of those and then a number or a date, as a rotated log's does (`app.log.1`).

A path is read on the machine that printed it: from the shell's current folder when it is relative, and `~` as that machine's home folder. A `:line:column` after it is left off, and so is a `.`, `,`, `;`, `:`, `!` or `?` that ends it, as at the end of a sentence. A path that isn't there beeps.

**Watch Log File** opens a new tab in the same window, on the same machine, that follows the file with `tail -F`: new lines appear as they are written, and it keeps following when the log is rotated, or waits for a file that isn't there yet. The tab is named after the file. It runs outside tmux, so closing the tab ends it.

## Preview a file over the terminal

**On Mac and Vision Pro**, the file a path names can show in a popover over the terminal. What it is comes from its contents, not its name, so text shows as text whatever the file is called:

- Code and other text: in the editor's own view, highlighted as the editor highlights its language, with line numbers, and read-only.
- Markdown (with its diagrams), HTML, SVG and CSV: as the editor previews them.
- Pictures, PDFs, video, audio and documents: as Quick Look shows them.
- 3D models (USDZ, USD and Reality files): in 3D, turned with the pointer.
- A log file, named as in [Links and paths](#links-and-paths), that holds text: its end, the last 64 KB, with the newest lines at the bottom. For a log on this Mac, the preview reads it again each second, so new lines appear as they are written. From a server, the preview shows the end as it was when the preview opened; to follow it, choose **Watch Log File**.

A bar across the top names the file and has **Show in Finder**, or **Show in Files** for a file on a server; **Watch Log File** for a log; **on Mac**, **Open in Preview** for a file Preview opens; and **Open in Editor**, to change it. A file on a server is copied to this device for the preview, up to 32 MB; of a log, only its last 256 KB is copied, however large it is. The copy is removed when the preview closes; one opened with **Open in Preview** stays in the app's caches folder. A folder has no preview.

- Choose **Quick Look** from a path's right-click menu, or **on Vision Pro** pinch and hold the path and choose **Quick Look**.
- Or set **Show previews** in **Settings** ▸ **Terminal**:
  - **Mouseover**, the starting setting: rest the pointer on a path, and the preview opens after a moment. Move into it to scroll or click; it closes once the pointer has left both the path and the preview.
  - **Mouseover + Space**: put the pointer on a path and press Space; Space again or Escape closes it. On a web address, Space asks whether to open it, as a ⌘-click does. Anywhere else, Space types a space.
  - **Never**: only **Quick Look** shows a preview.

A window can have its own **Show previews** in its settings, under **This Window**. A click, scrolling or typing in the terminal closes the preview.

**On Vision Pro**, **Mouseover** and **Mouseover + Space** work with a trackpad's or a mouse's pointer; resting your eyes on a path doesn't open it, because visionOS doesn't tell apps where you look. Pinch anywhere outside the preview to close it.

## See a Mermaid diagram a program printed

Some programs print a Mermaid diagram as text when they can't draw it in a terminal; Claude Code, for example, says "This Mermaid diagram uses features the terminal renderer doesn't support" and prints its source. The terminal puts a diagram button just after the diagram's first line. Click it, or on Vision Pro pinch it, to see the diagram drawn, over the terminal, as the editor draws a Mermaid diagram in Markdown. **On iPhone** it opens as a sheet. A diagram Mermaid can't read says why there.

The button appears once the program has finished printing, and moves with the diagram as the terminal scrolls. The program's text isn't changed. A diagram is recognised by its first line (`flowchart LR`, `sequenceDiagram` and Mermaid's other diagram types) or a ```` ```mermaid ```` block, and runs on while its lines are indented further or read as Mermaid; a long line the terminal wrapped is put back together first.

## Select text on iPhone and iPad

These work as selecting text does in Apple's own apps:

- Touch and hold a word to select it. Keep holding and drag to select more, a word at a time. Letting go offers **Copy**.
- Double-tap a word to select it, or triple-tap a line, with **Copy** offered.
- Drag either end of a selection to make it longer or shorter.
- Touch and hold where there's no text for **Paste** and **Select All**.
- Touch and hold a link or a path for its actions (see [Links and paths](#links-and-paths)).
- All of these work even when the program in the terminal takes the mouse, such as Claude Code in its full-screen mode, `vim`, or tmux drawing the screen itself. A selection stays while the program redraws around it.
- Selecting doesn't bring up the keyboard, so the terminal keeps its size and the selection its place. A tap clears a selection. With nothing selected, a tap brings up the keyboard.
- **On iPad with a trackpad**, double-click a word to select it, in a program that takes the mouse too. A click and a drag work as they did.

## Select text on Vision Pro

These work as selecting text does in Apple's own apps:

- Pinch twice quickly to select a word, or three times to select a line, with **Copy** offered.
- Pinch and hold on a word to select it. Keep holding and drag to select more, a word at a time. Letting go offers **Copy**.
- Pinch and drag either end of a selection to make it longer or shorter. A pinch-and-drag that starts anywhere else scrolls.
- **With a trackpad:** click and drag to select, as on a Mac; double-click a word or triple-click a line; scroll with two fingers; click with two fingers for a menu with **Copy**, or a link's actions.
- All of these work even when the program in the terminal takes the mouse, as `vim` and `htop` can, and as tmux does with its mouse mode on when it draws the screen itself (older than 3.2, or started by you in a basic terminal). A selection stays while the program redraws around it.
- A single pinch clears a selection. With nothing selected, a single pinch goes to the program.
- A pinch-and-drag up or down scrolls: in a terminal kept in tmux, its history; in a program that takes the mouse, such as `vim` or `htop`, as its scroll wheel would. It never starts tmux's own selection, the yellow one, which tmux copies to its own buffer and clears when you let go.
- Pinch and hold on a link or a path, and let go without moving, for its actions (see [Links and paths](#links-and-paths)).

## Drop files on a terminal

Drag files onto a terminal to type their paths at the cursor, ready for the program that reads them, such as Claude Code. The paths are escaped for the shell and separated by spaces, with a space after the last. A name with a line break, a control character or an invisible formatting mark in it, such as a right-to-left mark, is typed in `$'…'` quotes, which zsh and bash read back as the file's real name. Nothing is run: press Return yourself.

- **On Mac, in a local terminal:** each file types its own path, a folder too, whether it comes from the Finder or from a stack in the Dock. A screenshot dragged from its thumbnail, an image dragged from a browser, or a file another app hands over as you drag it is saved in the app's caches first and types that path. If what was dropped can't be read, or its paths can't be typed, the Mac beeps.
- **In an SSH terminal, on every platform:** the shell is on the host, so the files are uploaded there first, into `~/.cache/glass-power-tools/dropped/` in a folder for the day, and their paths on the host are typed. This works with files from Files or the Finder, photos from Photos, and files from other apps. A photo in HEIC is uploaded as a JPEG, which more tools can read; other files go as they are. If a name is taken, the file gets a number, for example `photo-2.jpg`. Nothing is ever uploaded into the shell's current folder.

While files upload, the terminal's corner shows their progress; its × cancels, and a cancelled drop types nothing. A file that doesn't arrive types nothing either, and the corner says why and what to do. A terminal that isn't connected refuses the drop.

The day folders are cleared once they're more than a week old, the first time you drop something on each connection. Only that drop folder is touched. To keep a dropped file, move it somewhere else on the host.

In an SSH terminal, folders can't be dropped; drop the files inside them.

## The on-screen keyboard bar

**On iPad and iPhone**, the bar above the on-screen keyboard has:

- the cursor pad: drag it to move the cursor.
- **Terminal Keys**: **Escape**, **Tab**, **Control for Next Key**, and **Function Keys** F1–F12.
- **Dismiss Keyboard**.

**When the on-screen keyboard comes up on iPad and iPhone**, the terminal keeps its rows, columns and text size, so the program in it, and tmux, never see a new size. It slides up instead, only as far as keeps the line with the cursor, and the two lines under it, above the keyboard and the suggestions on it. When the cursor is high on the screen, nothing moves. While you are scrolled back through the history, what you are reading stays put as output comes. Rows that slid above the top come back when you put the keyboard away. With **Scale the Text** chosen (**Resizing**, on iPad), the terminal is scaled to fit above the keyboard instead. With a keyboard connected, nothing slides.

**On iPhone Duo, half open and standing like a small laptop**, the terminal fills the top half and the bar moves below the fold, between the fold and the keys: the keyboard button, **Tools** with the cursor pad, and **Keys**, which adds the arrow keys under **Navigation**. The bar at the top goes after two seconds with nothing touched, as with a keyboard connected (see [Full screen with a keyboard on iPhone and iPad](library-connect.md#full-screen-with-a-keyboard-on-iphone-and-ipad)), and the terminal keeps its rows and columns as it comes and goes. Tap the top half to bring it back; typing, and anything else below the fold, never does. With VoiceOver or Switch Control on, it stays. Folding it half open brings up the keyboard. With the keyboard up, the keyboard button is **Tabs**: it puts the keyboard away and shows the window's tabs below the fold as live pictures. Tap one to bring it up, or **New Terminal Tab** to open another. With two tabs, the other one fills the space, so a log you are following stays in sight. **Show Keyboard** brings the keyboard back. Put away, the keyboard stays away until you ask for it, and unfolding leaves it as it was. Held half open like a book, the bar's controls sit beside the fold rather than on it; to put a terminal and another session side by side, see [Two at once on iPhone Duo](library-connect.md#two-at-once-on-iphone-duo).

**On Vision Pro**, the on-screen keyboard has no bar for apps, so the same keys are in the terminal window's bar, under **Keys**: **Escape**, **Tab**, **Control for Next Key**, the arrow keys under **Navigation**, and **Function Keys** F1–F12. Use it when no keyboard is paired.

**With a keyboard connected to Vision Pro**, the small on-screen keyboard (suggestions and the dictation microphone) no longer comes up when you type in a terminal. To dictate or pick an emoji, choose **Keys** > **Show Keyboard**; **Keys** > **Hide Keyboard** puts it away again.

**Which window you're typing into, on Vision Pro:** the terminal window your typing goes to has its **Keys** button green, its keyboard filled in. Only one window's is green at a time: the one whose terminal you last pinched or typed in. A pinch on a terminal your typing doesn't go to gives it the keyboard and turns its **Keys** green, before you type; that pinch only does that (and clears a selection), so a second pinch is the one that clicks, opens a link or brings up **Paste**. If **Keys** still stays plain, the pinch couldn't give it the keyboard; your next pinch there is an ordinary one, and the one after asks again. When you move to another app's window, the green may stay on the terminal you left. While a menu from the window's bar is open, **Keys** is plain, since typing would go to the menu; it turns green again when the menu closes.

**With a keyboard connected to iPhone or iPad**, no on-screen keyboard comes up either. To dictate or pick an emoji, choose **Keys** > **Show Keyboard**. With VoiceOver or Switch Control on, the bars don't float over the terminal, and **Show Keyboard** is also the keyboard button at the left of the bar at the foot of the screen.

**When a keyboard goes to sleep, is turned off or goes out of reach**, the on-screen keyboard doesn't come up by itself over the terminal you were typing in. Tap the terminal (on Vision Pro, pinch it), or choose **Show Keyboard**, to bring it up.

**To keep the on-screen keyboard away with no keyboard connected too**, set **Settings** ▸ **Terminal** ▸ **On-Screen Keyboard** to **Only When Asked**. Tapping or pinching a terminal then gives it your typing without bringing up the keyboard; **Show Keyboard** brings it up, and **Keys** > **Hide Keyboard** puts it away.

## Snippets

Choose **Snippets** from the tools menu and pick one. Its command runs at once. To create snippets, see [Terminal settings, themes and snippets](terminal-settings.md).

## Record a session

1. Choose **Start Recording…**.
2. Choose **Record Output Only**, or **Record Output and Keyboard Input**.

> [!WARNING]
> Keyboard input can include passwords and tokens. Record input only when you need it.

While input is recorded, the terminal shows **INPUT REC**. Choose **Stop Recording** to finish. **Recordings** lists saved recordings, where you can delete them.

## The Mac's local shell

**On Mac:** choose **Local Terminal** in the library toolbar, or **Connect** on this Mac's **Local Shell** service. While local terminals are kept in tmux, **File** ▸ **New Basic Terminal Tab** (⌃⌘T) opens one outside it; see [Open a terminal without tmux](terminal-tmux.md#open-a-terminal-without-tmux). A local pane's tools menu adds **New Local Terminal Window** and, after the shell exits, **Restart**. Its **Settings** opens the same Terminal Settings as an SSH terminal's, without port forwarding. **Open Folder Here** opens the shell's directory in Finder. **Open Folder in Editor**, in the tools menu, opens the project on this Mac whose folder is the shell's, or holds it, and otherwise the folder in a new Editor window. While `ssh` runs in a local terminal, its shell is on the other machine. When that machine is in your library, **Open Folder in Editor** opens the folder the shell is in there: the Editor asks the machine, over its own connection, which of its shells is this terminal's and where it is, or where tmux's pane is when the shell runs tmux. This needs a Linux machine, and the terminal signed in as the same account as the machine's Terminal service; otherwise, or with `mosh`, the Editor opens your home folder there and says why. **Open Folder Here** says the folder is on the other machine, where Finder can't open it, and offers **Open the Folder in Editor**. When the machine isn't in your library, both say so instead of opening a folder on this Mac. A local terminal starts with your Mac's environment, as Terminal.app's do (so `ssh` finds your agent), and tells programs it is Glass Power Tools through `TERM_PROGRAM`.

**Secure Keyboard Entry**, in the toolbar and the **Terminal** menu, stops other apps from reading what you type in the focused terminal.

iPad, iPhone and Vision Pro have no local shell.
