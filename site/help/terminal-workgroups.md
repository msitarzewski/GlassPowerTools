# Save and open terminal Workgroups

A Workgroup is a saved set of terminal tabs, each with a connection and an optional startup command, and of databases and remote desktops, that you open together. This page covers finding Workgroups, creating and editing them, and what happens when you open one.

## Find your Workgroups

Workgroups are in the library's sidebar, beside Collections, under **Workgroups**. Select one to see its terminals and startup commands.

**On a Mac**, **Window** > **Workgroups** (or **Library** > **Workgroups…**) brings the Connections window forward with Workgroups selected. **On Vision Pro**, **Library** > **Workgroups…** does the same.

Use **Search workgroups...** to filter the list. A Workgroup's menu (right-click, or touch and hold) offers **Open**, **Duplicate**, **Add Favorite** (or **Remove Favorite**) and **Delete…**.

> [!NOTE]
> **Delete…** asks you to confirm. With **Sync terminal settings** on, deleting a Workgroup removes it from your other devices too, although the question speaks only of this device. The connections in it are not affected.

## Workgroups on all your devices

With **Sync terminal settings** on (Settings ▸ **Terminal** ▸ **Edit Theme**, under **iCloud Sync**), a Workgroup you create, edit or delete on one device does the same on your others. If it changes on two devices, the most recent change wins. When you last opened a Workgroup, and the replacements a device remembers for its Mac terminals, stay on that device.

## Create a Workgroup

- **Everywhere:** choose the plus button (**New workgroup**) above the list. A Workgroup named **New Workgroup** appears, with one terminal, a local shell on a Mac or your first saved connection elsewhere, and its name selected in the panel: type its name, then set it up there (see [Edit a Workgroup](#edit-a-workgroup)). With no Workgroup selected, **New Workgroup** in the panel does the same. **Duplicate**, in a Workgroup's menu, makes a copy the same way, whose terminals open sessions of their own.
- **On Vision Pro, iPad and iPhone:** to capture the SSH terminals you have open now, choose the button beside the plus button (**Save current SSH sessions as workgroup**). Each terminal in tmux is saved with its session.
- **On Mac:** arrange tabs and split panes in a terminal window, then choose **Save Workspace as Workgroup…** in its toolbar. This saves the window's tabs, its split layout, the tmux session each terminal is in, which Mac its local tabs run on (see [Mac terminals open on their Mac](#mac-terminals-open-on-their-mac)), and the window's own settings (see [Give a terminal window its own settings](terminal-settings.md#give-a-terminal-window-its-own-settings)), which the Workgroup opens with on every device. The library opens on the new Workgroup, ready to rename. If a Workgroup already has the window's name, choose **Replace** to update it, on all your devices, or **Keep Both**. To rebuild a Workgroup from a window, arrange the window and save it under the Workgroup's name.

A Workgroup holds up to 32 terminals and 16 databases and desktops. It needs at least one of either.

> [!IMPORTANT]
> Startup commands are saved with the Workgroup. Do not put passwords or tokens in them.

## Open a Workgroup

Select it and choose **Open Workgroup**, or choose **Open** in its menu. **On Mac**, the command palette also lists each Workgroup as **Open** followed by its name.

Each terminal runs its startup command once, after it connects and its host key is checked, without waiting for the others. With tmux, it runs only when the terminal's session is new (see below).

If the Workgroup is already open on this device, its window or terminals come forward instead of opening a second time.

- **On Vision Pro:** the terminals open as tabs in one terminal window. If a connection needs a password, you are asked for it before anything opens.
- **On Mac:** the Workgroup opens in a terminal window with its tabs and split layout, in the view you chose with **Open in**. A pane that cannot connect shows **Connection Failed** with **Enter Password…** (when a password is missing), **Reconnect**, **Connections** and **Close Pane**. The Workgroup's detail shows its running tabs under **Running terminals**.
- **On iPad:** the terminals open together in place of the library, after asking for any missing password. The list's **Live Terminals** section shows open Workgroups; **Resume Terminal** returns to one.
- **On iPhone:** after asking for any missing password, the Workgroup opens on its first terminal, and only that one connects. Tap the name at the top and choose another to connect it: each is named by its tab's label or the terminal's own name, or else by its place and its Terminal service's name, for example **Terminal 2 · Terminal on alpha**, and one that isn't connected says so under its name. Terminals you have opened stay connected. After the app has been in the background, only the terminal on screen reconnects; the others reconnect when you choose them.

If some terminals cannot open, the others still do, and a message lists what failed and why.

## Databases and desktops in a Workgroup

A Workgroup can open databases and remote desktops from your library with its terminals, or on their own: the database and dashboards you watch while a deploy runs, say. Add them in the Workgroup's panel under **Databases and Desktops**; each is listed by its machine and kind, as in Favorites, and **Remove** takes it out.

When you open the Workgroup, each opens as **Connect** opens it from your library, asking for a password if it needs one: in a window of its own on a Mac, iPad and Vision Pro, and on iPhone in place, with the terminals in front and the rest in **Active**. One already open comes forward instead of connecting again. One you have since removed from your library is skipped, and a message says so.

Saving a Mac window over a Workgroup with **Replace** keeps the Workgroup's databases and desktops.

## Workgroups and tmux

When a terminal's machine keeps sessions running with tmux, the Workgroup remembers that terminal's session (see [Keep terminals running with tmux](terminal-tmux.md)).

- **Opening it again** attaches each terminal to its own session, so everything you left running is there. Nothing is typed into a session that is still running.
- **A session that has ended** is started again under the same name, and only then does the tab's startup command run.
- **A terminal without a session yet** gets a new one the first time the Workgroup opens, and the Workgroup keeps it from then on, on all your devices.
- **On another device**, the Workgroup joins the same sessions, as a second screen on the same work. Its Mac terminals do too, on their Mac (see below).
- Each machine has one set of tmux session names, however a Workgroup reaches it: as a Mac's own terminal or over SSH. New terminals you open on a machine never take a session a Workgroup keeps there.
- **A session renamed in tmux** while a terminal shows it, for example with `tmux rename-session`, stays the Workgroup's: the Workgroup keeps it under its new name.
- **A basic terminal**, one opened outside tmux, is saved as one, and opens outside tmux again on every device (see [Open a terminal without tmux](terminal-tmux.md#open-a-terminal-without-tmux)).

In a tab's sheet, **tmux session** shows the session a tab opens on. **Start a New One** gives the tab a new session next time; the old one keeps running, and **Active** lists it.

## Mac terminals open on their Mac

A Workgroup's local tabs are terminals on a Mac, and each one records which Mac. A Mac records itself when it saves the Workgroup or opens those tabs, once it is linked to its own machine in your library (see [When a machine in your library is this Mac](library-browse.md#when-a-machine-in-your-library-is-this-mac)).

- **On that Mac**, they open as local tabs. An SSH tab to that Mac's own machine opens as a local tab there too, instead of connecting to itself.
- **On every other device**, another Mac included, each opens over SSH to that Mac, through its Terminal service in your library, and joins its own tmux session there: the same one the Mac's tab shows. Nothing is typed into a session that is running. One that has ended is made again on that Mac, in the terminal's folder, and only then does its startup command run. A basic terminal starts a new shell there, in its folder.

The Mac is reached over SSH, so it needs **Remote Login** on, as for picking up its sessions from **Active** (see [Local terminals on a Mac](terminal-tmux.md#local-terminals-on-a-mac)).

## Open a Mac Workgroup on Vision Pro, iPad or iPhone

Local terminals run only on a Mac. Most open on their Mac, as above. **Use SSH Instead of Local** appears first only when this device can't open one there: its Mac isn't in your library on this device, or no Mac has recorded itself on it yet. The sheet lists only those terminals.

1. For each, pick a connection in **Use SSH connection**, or leave **Skip this terminal**.
2. **Remote directory (blank uses SSH default)** starts as the terminal's folder on the Mac, when it has one; change it if the work is somewhere else on that machine. Optionally change the **Startup command (optional)**.
3. Turn on **Remember replacements on this device** to offer the same choices next time. They are not synced.
4. Choose **Open Workgroup**.

Your saved Workgroup and its Mac terminals are not changed.

## Edit a Workgroup

Select it: the panel beside the list is where you change it. Every change is saved as you make it, on all your devices; on a Mac, **Edit** ▸ **Undo** (⌘Z) takes it back. A change waits while something is missing, such as a name or a tab's connection; the panel says what, and the Workgroup keeps what it had until then.

1. Type its **Name** at the top, and choose a **Color**.
2. **On Mac:** choose how it opens with **Open in**: **Tabs**, or **Grid** for its **Terminal Overview**. **Auto-focus on activity** follows new output while you view the overview; it does not switch tabs. A Workgroup saved to open in the carousel, which is gone, opens in the grid. On Vision Pro, a window opened from the Workgroup follows its **Auto-focus on activity** too, until you change the window's own (see [Give a terminal window its own settings](terminal-settings.md#give-a-terminal-window-its-own-settings)).
3. Under **Tabs**, choose the plus button (**Add Tab**) for each terminal. To change a tab, double-click it, or select it and choose the pencil (**Edit Tab**), on a Mac; tap it elsewhere. Each tab opens in its own sheet, and **Add** or **Save** there changes the Workgroup:
   - **Type**: **SSH** or, on Mac, **Local**.
   - **Connection**: the saved connection to open, for an SSH tab.
   - **Label**: an optional name for the tab.
   - **Startup command**: an optional command to run once after the tab connects, for example `cd /srv/shop && git status`.
   - For a local tab: **Shell** and **Working directory**, or leave them empty to use the app's defaults.
4. To reorder tabs on Mac, drag them, or use **Move Up** and **Move Down** in a tab's menu; the minus button, **Delete Tab** in its menu, or Delete removes the one selected. Elsewhere, swipe a tab to delete it.
5. Optionally, choose **Add Database or Desktop** under **Databases and Desktops** for each database or remote desktop from your library to open with it (see [Databases and desktops in a Workgroup](#databases-and-desktops-in-a-workgroup)).
6. Optionally, give it a look under **Look** and **Text**: choose **Start From** ▸ **Choose a Look**, or set each part, as in a window's own settings (see [Backgrounds and glowing text](terminal-looks.md)). Every window the Workgroup opens starts with it, on all your devices. A picture you choose stays on this device; your others show the look without it.

A new look applies the next time you open the Workgroup. A window already open keeps its own until you change it in **This Window**.

A Workgroup saved from a Mac window keeps its split layout. You can edit each terminal's settings anywhere, but to add, remove or rearrange its panes, open it on a Mac, change the window, and save the workspace again.

Closing a tab in an open Workgroup never changes the saved Workgroup.
