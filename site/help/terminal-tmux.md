# Keep terminals running with tmux

With **Keep Sessions Running with tmux** on, each terminal you open on a machine runs inside its own tmux session there. The work keeps going when the connection drops, when the app is suspended, or when you close the terminal, and you can pick it up again from **Active** on any of your devices.

The machine needs tmux installed (for example `sudo apt install tmux`, or `brew install tmux` on a Mac). Each time a terminal connects, Glass Power Tools checks whether the machine has it.

## Turn it on

The first time you connect to a machine that has tmux, the terminal asks **Keep Terminals Running with tmux?** Choose **Turn On**, or **Not Now**. Either answer is remembered on all your devices, so you're asked once. With **Turn On**, the next terminal you open there runs in tmux; the one you're in is left as it is.

To change it later:

1. In the library, select the host and edit its **Terminal** service.
2. Under **Advanced**, turn **Keep Sessions Running with tmux** on or off.
3. Save.

The switch can only be turned on once a connection has found tmux on the machine. Before the first connection it says to connect once; if tmux wasn't there, it says to install it and connect again. The setting belongs to that one Terminal service, and it syncs to your other devices with the rest of the library.

## What changes when you connect

- Each terminal gets its own session on the machine: **Terminal 1**, **Terminal 2**, and so on (named `glass-1`, `glass-2` in tmux). Open as many terminals on the machine as you like; each one is separate.
- If the connection drops, **Reconnect**, the automatic reconnect, or choosing the terminal in **Active** goes back into the same session, with everything still running.
- Closing the terminal leaves its session running on the machine, so closing it, its window, or quitting doesn't ask first (unless other terminals there would stop). To end it, end it from **Active** (below), or type `exit` in it.
- In **Active**, a terminal in tmux says **in tmux** under its name, and swiping it offers **Detach** rather than **Close**. Its tools menu says **Detach** rather than **Disconnect**. Afterwards **Active** lists it under the machine as **Detached**.
- **Open Folder Here** and the **AI Assistant** ask tmux which folder the shell is in, so they follow your `cd` inside tmux too.
- With tmux older than 3.2, detaching from tmux yourself (its prefix key, then **d**) closes the terminal and leaves the session running. From 3.2 on, close the tab or choose **Detach** instead (see [The terminal keeps the whole session](#the-terminal-keeps-the-whole-session)).
- A Workgroup remembers each terminal's session and opens on it again. Its startup command runs only when the session is new, never into one still running. A Workgroup's Mac terminals open on their Mac's own sessions from your other devices too. See [Save and open terminal Workgroups](terminal-workgroups.md) and [Mac terminals open on their Mac](terminal-workgroups.md#mac-terminals-open-on-their-mac).
- A new terminal never takes a session a saved Workgroup keeps on that machine.
- **On Vision Pro, iPad and iPhone**, after the app quits, crashes or is updated, the terminal windows and sets holding terminals in tmux come back, each terminal on its own session (see [Work in a terminal](terminal-sessions.md#windows-and-tabs)). A session that ended while the app was away isn't made again: its terminal closes when it finds the session gone, as it would after `exit`. Opening a Workgroup yourself still makes its ended sessions again.
- **A terminal only ever goes back to its own session.** Once a terminal has been in a session, reconnecting or relaunching joins that session again and never starts one in its place. If the session has ended, the terminal closes. That includes a session ended by the machine restarting. A new session that later took the same name, as new terminals take the first free `glass-` number, belongs to the terminal that made it, not to the one that had the name before. When terminals close this way, **Active** says so under their machine, with why (tmux was restarted there, isn't running, or the sessions were ended), until you dismiss it. On the Mac, local tabs whose sessions ended are said as the app opens instead.

If the machine doesn't have tmux, the terminal says so and opens an ordinary shell instead.

## The terminal keeps the whole session

With tmux 3.2 or later on the machine, a terminal joins its session as tmux's control-mode client, as iTerm2's tmux integration does: tmux passes on everything the program in the session writes, and the terminal draws it itself. So a terminal in tmux behaves like any other terminal:

- It keeps the session's history. When it opens on a session that was already running, it reads back what the session printed before, so you can scroll up to it, on any of your devices. Nothing is skipped when a program prints faster than the screen can redraw.
- Scrolling, **Search** and **Select All** use that history, and a drag selects through a scroll.
- A program that uses the mouse, such as `vim` or `htop`, gets it, whatever tmux's own mouse setting says.
- tmux draws no status line. The tab's name says which session it is, and **on Mac** holding the pointer over a tab in the sidebar shows its session, machine, program and folder (see [Windows and tabs](terminal-sessions.md#windows-and-tabs)).
- Every key goes to the program, tmux's prefix key included: tmux's own key bindings aren't used. To leave the session running, close the tab or choose **Detach**.
- One pane of the session is shown: the one that is active. Splits and windows another tmux client makes in the session aren't shown.
- A program that asks the terminal for its colours, as GitHub Copilot's CLI does to pick a light or dark look, is told the theme's text and background colours. tmux answers for the terminal, and with tmux 3.5 or later the terminal gives it those colours; tmux 3.4 tells programs the text and background are both black.
- The session's rows and columns follow the terminal's once a resize ends. While you drag a window's edge, the session keeps its size, so a program that prints its whole screen again for each new size, as Claude Code does, prints it once. For a session open in more than one place, see [One session in several places](#one-session-in-several-places).

With tmux older than 3.2, the terminal attaches as an ordinary tmux client, as it always did: tmux draws the screen and keeps the history (see [Scroll back](#scroll-back)), and its prefix key and status line work as usual.

## Open a terminal without tmux

For a quick shell that ends when you close it, open a **basic terminal**: one outside tmux, even where terminals are kept in tmux.

- **On a machine that keeps its terminals in tmux, on every device:** select the host in the library and, in its details, choose **Open** (play symbol) on the **Basic Terminal** row below **Files**. On a machine that doesn't, **Connect** already opens a shell outside tmux.
- **On Mac, over SSH:** in **Connect Saved Host…** (⌥⌘T), turn on **Open without tmux** before you choose the host, or, in the command palette (⇧⌘P), choose **Connect to alpha without tmux**, with the machine's name in place of alpha.
- **On Mac, a local terminal:** choose **File** ▸ **New Basic Terminal Tab** (⌃⌘T), or **New Basic Terminal** in the plus button's menu. It starts in the folder of the local terminal in front, as ⌘T's tab does. An empty tab offers **Basic Local Terminal** while local terminals are kept in tmux, and the command palette has **Open Basic Local Terminal**.

A basic terminal is never given a tmux session, and never asks whether to use tmux. Closing it, or quitting the app, ends what is running in it. It stays basic: when its window comes back after a relaunch it comes back as a new basic terminal, and a Workgroup saved with it opens it outside tmux again, on every device.

## Scroll back

Scroll back over a terminal in tmux as over any terminal: two fingers on a trackpad, a mouse wheel, a finger on iPad and iPhone, or pinch and drag on Vision Pro. With tmux 3.2 or later, the terminal scrolls through the session's history, which it keeps itself (see [The terminal keeps the whole session](#the-terminal-keeps-the-whole-session)).

A program that takes the mouse, such as Claude Code in its full-screen mode, `vim` or `htop`, does its own scrolling. The same gestures turn its scroll wheel: a swipe up or down with a finger on iPad and iPhone, or pinch and drag on Vision Pro. A tap still clicks in it.

With tmux older than 3.2, tmux keeps the history, so scrolling scrolls tmux's history view. Scroll back to the bottom, or press **q**, to return to typing. While you are scrolled back, keys go to tmux's history view rather than to the program.

## One session in several places

A session can be open in more than one place at once: on your Mac and your Vision Pro, say. Both show the same screen, and typing in either goes to the same program. tmux gives a session one size: the terminal in front takes it, when you select its tab, come back to its window or type in it, and the program redraws for that device. The other device shows the session at that size, from the top left, with dots in the space past it, as tmux marks it, until you use it there. Choosing the session in **Active** (or **Open Here** in its menu) joins whoever is already there; **Take Over** disconnects them first.

## Pick up a session from Active

**Active** lists, under each machine, the tmux sessions running there. A session is called what its tab would be called: the name you gave the tab, else the title its program set, else the Git repository it's in, else the folder it's in, else **Terminal 1**, **Terminal 2** and so on. Under the name is where it is (the repository and branch, or else the folder) unless the name already says it. A session open in a window, on this device or another, is listed under that window, with that device's icon on the window; see [Windows and sets, on every device](library-connect.md#windows-and-sets-on-every-device). The others are listed under **Not in a Window**, where the line says how each is open:

- **Detached**: nobody is attached. It may be one you closed, one from a dropped connection, or one you started on another device.
- **Open elsewhere**: something is attached that shares no windows, such as a terminal outside Glass Power Tools.

A session listed under one of this device's windows is open here: choosing it brings its tab forward.

A terminal this device has open over SSH is listed with the open sessions instead, so nothing appears twice. That holds after its connection drops, as an iPhone's do while it's put away: the terminal's row then says **Disconnected** and what the machine last said of its session (where it is, whether it's open elsewhere, when it was used). Choosing it reconnects to the session. On iPhone, iPad and Vision Pro, a terminal whose session **Active** finds has ended closes, and a window left with no terminal closes with it; a machine **Active** couldn't check closes nothing. A Workgroup's terminal that hasn't connected yet stays, and starts its session again when you open it. On a Mac, the row says the session has ended. Choosing it closes the terminal, because nothing is left to go back to; no new session is started in its place. Swipe it to **Detach** and the session is listed under the machine straight away. Your own tmux sessions, with names you gave them, are listed too.

Choose a session to open it here. To use it here and disconnect everyone else, right-click it (touch and hold on touch devices) and choose **Take Over**.

To add a session to a terminal window you already have open, right-click it (touch and hold on touch devices, pinch and hold on Vision Pro) and choose **Open as Tab In**, then the window. It joins that window as one more tab, and the window comes forward on it. The menu lists the terminal windows open here that have room for another tab, by the names **Active** and **Show All Windows** give them. If the window closed before you chose, the session opens in a new window instead.

**Active** checks your machines when it appears. To check again, choose **Check Machines** in its toolbar, or pull down the list on iPhone and iPad. Only machines with the setting on are checked, and only those that can sign in without asking. A machine that wasn't checked says why under its name, for example **Not checked: signing in would need your password.** Save the password, or connect to the machine once (to trust its host key), and check again.

## Open several together

To open several running sessions at once, choose them in **Active** and open them together, a terminal for each, the way **Move 3 Tabs to New Window** gathers tabs. They can be on different machines.

- **On Mac:** ⌘-click the sessions, or ⇧-click to choose a range. Then choose **Open 3 in New Window** in the toolbar (with however many you chose), or right-click one of them and choose it there. They open in one new window, a tab for each. A click with neither key held still opens one session at once.
- **On Vision Pro:** choose **Select** at the top of **Active**, tap each session you want, then choose **Open 3 in New Window** at the bottom. They open as one workgroup window with a terminal for each. **Done** leaves without opening anything.
- **On iPad and iPhone:** the same, with **Open 3 Together**. They open as one workgroup, in place of the library as a terminal does. On iPhone only the terminal on screen connects, and each of the others connects when you switch to it.

To add them to a terminal window you already have open instead, choose **Open 3 as Tabs In**, beside the button that opens them or in a chosen session's menu, then the window. They join it as tabs, in order.

**On iPhone, iPad and Vision Pro**, terminal windows already open on the device can be chosen too, to gather them into one. Choose **Select**, tap each window and any running sessions, then:

- **Open 3 Together** moves the terminals of the windows you chose into the first of them, after its own, and opens the running sessions there too. The windows they left close; the terminals keep running.
- **Open 3 as Tabs In**, then a window, moves them all into that window instead. With one window chosen, this moves its terminals into another.

A window holds up to 32 terminals: any that don't fit stay where they were, and **Active** says which.

They open in the order **Active** lists them, each on its own session, joining whoever is already there. A session already open here, listed under one of this device's windows, stays where it is and isn't counted. A machine that allows legacy SSH algorithms is left out, because it asks before each connection: open its sessions one at a time. Nothing is saved as a workgroup.

## Names travel with the session

When you rename a tab that runs in tmux, on any of your devices, its session keeps the name. **Active** on each of your devices lists the session by that name, and a tab that opens the session later takes the name too. A terminal that already has the session open shows the new name without reopening it: on Vision Pro, iPad and iPhone, and in an SSH tab on a Mac, the next time something happens in that terminal; in a Mac's local tab, the next time something happens in any of the Mac's local terminals. **Use Automatic Name** removes the name from the session as well, and those tabs go back to their automatic names.

When a tab on a Mac opens a session that has a different name from the tab, the session's name wins: it was given on another device while the tab was closed. A session with no name is given the tab's, for example when you renamed the tab while its connection was down.

A session also keeps the window it's in, its place there and the window's name, so a window open on several of your devices stays the same on each; see [Windows follow each other](library-connect.md#windows-follow-each-other).

A session also keeps the repository and branch its tab last showed, so **Active** on your other devices lists them too. If the branch changes while no tab shows the session, other devices show the old branch until a tab shows it again. On the Mac itself, **Active** reads the repository and branch of each of the Mac's own sessions from its folder each time it checks.

## See a terminal's session

To see which tmux session a terminal is in, right-click its tab in a Mac window's sidebar and choose **Get Info…**. On iPhone, iPad and Vision Pro, touch and hold the tab (on iPhone, its row in the list the name at the top opens, or the name itself) and choose **Get Info…**. For each terminal in the tab it shows:

- **Session**: the tmux session's name, with a button that copies it.
- **Machine**: this Mac, or the machine the terminal is on.
- **Session started**: when tmux made the session.
- **Folder** and **Running**: where the terminal is, and the coding agent or program in front.
- **Open**: whether the session is open only here or somewhere else too, on another device or in another window.

**Copy tmux Session Name**, in the same menu, copies the name without opening Get Info. On a Mac, pointing at a tab in the sidebar also shows its session's name.

## End a session

In **Active**, swipe left on a running session and choose **End**, or right-click it and choose **End Session…**. Everything running in it stops, on every device.

To end several, choose them as you would to open them together (above), then right-click one and choose **End 3 Sessions…** on a Mac, or choose **End 3 Sessions…** at the bottom on iPhone, iPad and Vision Pro. It asks once for all of them. A session that couldn't be ended is named afterwards, with why.

## Local terminals on a Mac

A Mac's own terminals can be kept in tmux too, so quitting, updating or force quitting Glass Power Tools doesn't stop what's running in them: a build, a server, a long command.

1. Install tmux, for example `brew install tmux`.
2. Open Settings, choose **Terminal**, and under **tmux** turn on **Keep local terminals running with tmux**. Until the Mac has tmux, the switch is off and says how to install it.

Each local terminal you open afterwards runs in its own tmux session on the Mac. To open one outside tmux, see [Open a terminal without tmux](#open-a-terminal-without-tmux).

- **Quit** the app and the sessions keep running. When it opens again, each tab picks up where it was. Windows of SSH terminals in tmux come back too, each terminal on its own session.
- **Restart the Mac**, or end tmux some other way, and its sessions end with it, along with whatever was running in them. When the app opens again, a tab whose session has ended doesn't come back, and neither does a window left with no tab. Nothing is started again in its place. The app says how many tabs it left closed and why: the Mac restarted (and when), tmux was restarted, tmux isn't running, or the sessions were ended. It also names the Workgroups they came from. Open a Workgroup to start its terminals again, with their folders and startup commands.
- **Close** a tab, a pane or a window and its session keeps running, as for a terminal in tmux on any other machine. Its tools menu says **Detach** rather than **Disconnect**.
- **Active** lists the Mac's sessions under **This Mac**, each under the window whose tab shows it, and choosing one brings its tab forward. Open the others again, take one over from another terminal, or end one (swipe left and choose **End**, or right-click and choose **End Session…**). Typing `exit` in the session ends it too.
- The tab's name follows the program's title, the repository and the folder you `cd` into, as it does without tmux. A Mac's SSH tabs in tmux do the same, from the session on the other machine.

### Running in the background

The Mac's local terminals in tmux run in a background Glass Power Tools process, not in the app itself. Quitting, updating or force quitting the app leaves them running, and so does force quitting another app you started from one of them. The background process has no Dock icon and isn't listed in **Force Quit Applications**. It stops by itself when the last of these terminals ends.

Under **tmux** in Settings ▸ **Terminal**, **Running in the background** shows **Running, 7 terminals** (with however many there are), or **Not running**. **End All Local Terminals…** asks first, then ends tmux on the Mac and every session in it, with whatever they are running, and their tabs close. That includes any tmux sessions you started yourself in another terminal app, because they share the Mac's tmux.

If tmux was already running when you turned the setting on or updated the app, for example one you started in another terminal app, Glass Power Tools uses it as it is. The background process starts with the next tmux: after the Mac restarts, or after **End All Local Terminals…**.

The background process is a small app inside Glass Power Tools, a few hundred kilobytes, and runs from a copy of it kept in the app's folder in Application Support, which updates never touch. macOS knows it as Glass Power Tools: programs in these terminals keep the app's permissions for your Documents, Desktop and Downloads folders through quits and updates, and macOS asks for a folder in the app's name. See [Let terminals reach protected folders and apps](terminal-privacy.md). The copy changes only when the small app does, which most updates don't. After an update that changes it, the copy your running terminals use stays until they end; it is removed after that, when the app next opens or a new terminal starts, and copies nothing uses are removed whenever the app opens.

Versions 0.4.646 and 0.4.647 ran the background process from a copy of the whole app. Terminals they started keep running after an update, as they are, with their permissions; the next terminals start in the small app, and the whole copy is removed once they end.

Terminals started by version 0.4.645 or earlier ran the app itself, and an update left them refused those folders ("Operation not permitted"), even with the app's switch on in Privacy & Security. If Glass Power Tools finds such terminals when it opens, it says so once and offers to end them, and **Running in the background** says so too. Once they end, the next terminal starts in the small app, and that doesn't happen again.

To reach these sessions from another device, turn on **Remote Login** on the Mac (System Settings, **General**, **Sharing**) and add the Mac to the library with a Terminal service that keeps sessions running with tmux. **Active** on your other devices then lists the Mac's sessions like any machine's. On the Mac itself, **Active** recognizes that machine as this Mac and lists its sessions once, under **This Mac**, and its Terminal opens a local terminal rather than connecting to itself (see [When a machine in your library is this Mac](library-browse.md#when-a-machine-in-your-library-is-this-mac)).
