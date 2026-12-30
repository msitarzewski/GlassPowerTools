# Release notes

The Mac app's first release was 0.4.491 (20 October 2026), and the latest is 0.4.728 (25 December 2026): a download from
[glasspowertools.com](https://glasspowertools.com), signed with a Developer ID, notarized by Apple, and
updated through Sparkle. iPhone, iPad and Vision Pro builds go to a TestFlight beta by invitation; their
first App Store release will be 1.0, and the Mac will be 1.0 then too. Builds are numbered 0.4.*n* until
then. These notes say what the app holds and what changed in each build, and are kept current as the
work lands. What is verified, and how, is in [memory-bank/progress.md](memory-bank/progress.md).

## What it holds (0.4.728)

### One library of machines
- Every machine you work on, once, with its services — Terminal, Database, Desktop — and Connect
  choosing among them. Favorites (machines, services, projects, workgroups and folders), collections,
  tags, other names, search, and an overview of what is reachable.
- Your Library shows the time you spend on each machine: every minute with typing or output counts,
  per machine and kind of service, added up across your devices, with the connections you made beside
  it.
- On a Mac, the library's record of that same Mac is recognised (by its SSH host key, or you say so):
  its Terminal opens a local shell, its databases are the Mac's own, and its sessions are listed once.
- Active lists what runs in tmux on your machines, on every device: under each machine, window by window, with an
  icon for each device a window is open on, and the sessions in no window; a search narrows it as you type. A window
  open on two of your devices is the same window on each, its tabs added, closed and moved on one following on the
  others. Show All Windows lays out every window and tab as cards, grouped by machine, with live pictures, and
  keeps only what needs you, or only what has finished, if you choose; so does a window's own overview.
- The library, favorites, workgroups and projects sync through iCloud; credentials and trusted host
  keys through iCloud Keychain. Keys made in the Secure Enclave stay on their device. On iPhone, iPad and Vision
  Pro a change from another device is fetched and saved while the app is in the background.
- Your Tailscale tailnet's machines, listed in the library under Network ▸ Tailscale and set up there with a
  read-only OAuth client or an API key, to connect to or save.

### Terminal
- SSH with host-key pinning, password and key sign-in (including Secure Enclave keys), jump hosts,
  port forwarding (local, remote, SOCKS5) and an SFTP file browser. A local shell on the Mac.
- Terminals kept in tmux, on servers and on the Mac, so they outlive the app and the device: pick a
  session up from Active on another device, or add it to a window as a tab. Basic terminals outside
  tmux when you want one. With tmux 3.2 or later the terminal keeps every line itself: its whole
  history, a drag that selects through a scroll, and the mouse for full-screen programs. A terminal only
  goes back to its own session; one whose session ended, as a restart ends them, doesn't come back empty,
  and the app says why.
- Looks for a terminal window: a picture behind the text, Digital Rain that quickens while the
  terminal prints, a Synthwave horizon or a phosphor screen; green or amber phosphor text, a glow, and
  Vaporwave's colours, on the Mac, iPad and Vision Pro. Readability keeps the text legible over any
  of them. The Coding Agent look shows the agent each terminal runs in its own colour, and on the Mac a ring
  around Claude Code's, Codex's or Antigravity's mark fills with how much of its plan is left this week (and in
  the 5-hour window where the plan has one; Antigravity's, the allowance of the model it uses), asked of each
  agent's own command, never with your sign-in. **Plan Limits** turns it off.
- On the Mac, right-click SQL a terminal printed and open it in the query editor on that machine's
  database, not yet run, with the table it names opened beside it.
- A terminal's folder button opens the shell's folder in the Finder (or Files, on another machine) or
  in the Editor: the project that holds it, or a new window.
- Windows with tabs and splits, named by what runs in them (repository and branch included), themes,
  workgroups, a window's own look and settings, find, paste review, snippets and recording. Windows
  and their tabs come back after a relaunch on every device.
- Suggestions as you type at a shell prompt: grey text on the Mac, a row of choices above the keyboard on
  iPhone and iPad and under the window on Vision Pro. They come from the commands you've run on that machine,
  your snippets and library, the folder you're in (paths complete as you type them), common tools and the
  machine's programs. What you run is kept on the device, never synced, never what looks like a password.
- A terminal that loses its connection says so in the window: its text dims under a panel with the reason,
  Reconnect and Close Terminal. A machine that doesn't answer, asleep or away, is found out once for all its
  terminals, in 15 seconds; one at a Tailscale address while Tailscale is off on the device is said at once.
- On the Mac, the Dock icon counts the terminals whose bell rang out of sight (on another desktop, covered,
  minimized), with a notification naming one if you choose; and ⌥ and ⌘ with the arrows and Delete, and ⌥-click,
  move along the command line as in Apple's Terminal.
- Terminals that scale as well as resize: Scale Text keeps the rows and columns and scales the text,
  and ⌘+, ⌘− and ⌘0 size the window. Text up to
  28 points; on iPhone, iPad and Vision Pro it can follow the system's text size.
- On the Mac and Vision Pro, a file whose path a terminal prints previews over the terminal, a log's
  end included, and Watch Log File follows a log in a new tab; files dropped on a terminal have their
  paths typed, and on a server they are uploaded first. AI coding agents are
  recognised on tabs and cards, Pi and Antigravity's CLI among them, and on every device their tab says what they
  are doing: the mark pulses while one works, with a count of its background agents, and a bar at the row's edge says
  when it needs you, finished or hit an error.
- **Agent tabs, a beta on the Mac, optional and off until you turn it on:** an agent in a tab you allow opens tabs
  beside it with the `glass` command, starts other agents in them and types into them, in the real terminal, where
  you watch. Typing in such a tab takes it over until you hand it back; the tabs an agent opened stay right under
  it, in its window on the Mac and on every device, go where it goes, and collapse under it with a click at its row's
  leading edge, its row then counting them. Nothing is added to an agent's tools unless you choose **Add**
  for it in Settings, which gives that agent glass's tools of its own. Its tabs can be on a server you turn on for
  agents, and an agent in a tab you allow on a server opens tabs on that server only. An agent waits on its tabs as long as you
  ask, sees a Claude Code tab's permission mode, and is told to have results written to files.
- **Allow Coordination from Vision Pro, iPad or iPhone:** a terminal kept in tmux on a Mac where the app is open has
  the Mac's switch in its tab's menu and in Get Info, so you can start an agent on the Mac from the headset or your
  phone and watch the tabs it opens arrive beside yours. The Mac opens a tab for that terminal if it has none. Each
  request is signed with a key the Mac's app keeps in iCloud Keychain, and the Mac signs its answer, so nothing
  running on the Mac can allow a tab by itself and the switch shows what the Mac really did.
- On the Mac, scripts written for Terminal's AppleScript run here with the application's name changed, and a program
  in a tab can ask macOS to control other apps.
- On iPhone and iPad, with a hardware keyboard the session fills the screen and its bars fade as you type; the
  on-screen keyboard slides the terminal up rather than shrinking it, and comes up only when you ask for it. On iPhone,
  the name at the top lists the window's tabs as the sidebar does.
- Selecting text as in Apple's own apps on iPhone, iPad and Vision Pro: touch and hold (or pinch and hold) a word,
  double and triple taps, the selection's ends dragged, and Copy offered, even in a program that takes the mouse.
- On Vision Pro, a pinch gives a terminal the keyboard, and the terminal window your typing goes to has its **Keys**
  button filled in and green, every other window's plain, so you see where typing will go before you type.
- On the Mac, local terminals in tmux run in a small background app inside Glass Power Tools, so they keep the
  app's permissions for Documents, Desktop and Downloads through updates. A program that asks the terminal its
  colours gets the theme's, in tmux too, and its own colours never cover the glass.
- A workgroup's terminals on a Mac belong to that Mac: every other device, another Mac too, opens
  them there over SSH, on their own tmux sessions. A workgroup can open databases and remote desktops
  from the library too, with its terminals or on their own, and is edited where it is shown, saved as you go.
- Get Info for a terminal says its tmux session, with a button to copy its name, and its machine, when the
  session started, its folder, what runs there and whether it is open elsewhere too.
- Color schemes from macOS Terminal profiles, any number, kept in iCloud Drive for every device and
  chosen with a preview of each, for every terminal or one window.
- On Vision Pro, Focus Mode surrounds you with a built-in environment or your own 3D room or 360°
  photo, which you can walk about in, with a room's own motion, clocks and sounds. Eleven built-ins move by
  themselves: in your own room, dimmed, **Contours**, **Paint**, **Stained Glass**, **Wireframe**, **Lava**,
  **Quicksilver**, **Anemone** and **Bubbles**; as worlds of their own, **Aurora**, **Tunnel** and **Dunes**. They
  hold still with Reduce Motion.
- A terminal that rings its bell while you're not looking stays marked in orange until you go to it.

### Databases
- MySQL, PostgreSQL and SQLite: browse, filter and edit rows with a review before every write,
  follow foreign keys, change structure, export, and see a live diagram of every table and key — in
  three dimensions on Vision Pro.
- Write and explain queries, keep query history with literals redacted, and ask the on-device
  assistant for SQL and fixes.
- Reach a database directly with TLS, through its machine's SSH connection, or through another
  machine; or mark it read-only.

### Remote desktops
- RDP and VNC, including Apple's own Screen Sharing protocol, which is encrypted after you sign in
  to a Mac with a Mac account. A Mac is recognised as one: a new desktop for it starts as Screen Sharing, and one
  saved as Remote Desktop offers to switch. On Vision Pro, a pinch-drag scrolls a Mac's screen.
- The remote resolution follows the window; a window per remote display; Quality you can set, or
  Automatic, which follows the link's lateness; audio; a shared clipboard both ways, with formatting
  and images; see-through glass on the Mac and Vision Pro.
- On iPhone and iPad, a **Magnifier** keeps a round glass lens on the pointer, showing the screen under it two and a
  half times larger. An iPhone shows one of a computer's displays at a time, the main one first, with a **Displays**
  button to change it, and moves the pointer as a trackpad does, an iPhone Duo in every pose.

### Editor
- Files on this device or on a server, projects with a file tree, syntax highlighting, and previews
  for Markdown (with Mermaid diagrams, carousels and GitHub's callouts), HTML, SVG and CSV. Images, PDFs, video, audio and 3D models
  open as themselves. On the Mac it can be your default text editor. Undo and redo, Find and Replace
  (whole words too), Transformations and the spelling switches TextEdit has, with the same keys on iPad, iPhone
  and Vision Pro.
- Several files chosen at once in a project (⌘-click and ⇧-click on a Mac, **Select** elsewhere) and deleted together:
  to the Trash on a Mac, with undo; after a question on a server, iPhone, iPad and Vision Pro.
- Return keeps the indent; indent and outdent, tabs or spaces file by file; ⌘/ comments lines out; line commands
  (move, duplicate, delete, join, sort). Unsaved changes come back after the app closes unexpectedly.
- Git, on this Mac or on a server over the project's SSH connection: Source Control with a diff
  viewer (unified or side by side, changed words highlighted, 3 or 10 lines of context or the whole
  file, whitespace ignored), staging a file, a hunk or chosen lines, discarding, commit and amend,
  pull, push and fetch, the history with its graph, branches, stashes and tags, merges, rebases,
  cherry-picks, reverts and resets, a conflict resolver, Blame and a file's history, Clone, and change
  marks beside the lines.

### Across the system
- Widgets (Machines, Machine, Active), Siri and Shortcuts, Spotlight, Controls, Handoff and
  `ssh://` links. On the Mac: the Finder's Services, toolbar button and Quick Actions, Share ▸ Send to
  a Machine, Open With and the Dock menu.
- Light, Dark or System for the whole app on the Mac, iPhone and iPad; window opacity and glass
  everywhere (on Vision Pro never below 2% where a window takes the pointer, so a trackpad's pointer can move in
  at Glass 0); and session windows that shrink into an orb, whose orbs are drops of liquid that wobble as windows
  land and leave, with drops falling into a busy one. On the Mac they go into a dock of Liquid Glass, a row or a
  column as long as you make it, which can show every open terminal window too. On Vision Pro they stand where
  they were or go into one dock: a bar with an orb for every window, open ones fainter, that grows and shrinks by
  itself and stays where you put it; a window that needs you, such as an agent waiting on an answer, is the only
  one that comes forward.
- On an iPhone Duo, one library across both pages, opened flat or like a book; stood half open like a laptop, each
  tool keeps its work above the fold, with the keyboard, keys and a trackpad below and its bars hiding.

### Known limits
- The Mac app runs outside App Sandbox (a terminal cannot work inside it), so it will be distributed
  directly, signed and notarized, not through the Mac App Store. See [SECURITY.md](SECURITY.md).
- VNC without a Mac account is not encrypted after sign-in.
- A file on a server larger than 64 MB can't be opened in the Editor.
- What has not been verified on a device or against a real server is listed under "Not verified" and
  "Known and open" in [progress.md](memory-bank/progress.md).

## Recent builds

### 0.4.733 (30 December 2026)
- **Agent tabs reach your servers.** An agent in a tab you allow on the Mac can open and drive tabs on a server, over SSH and
  in tmux: `glass open --on alpha`, or its `open_tab` tool. Every server is off until you turn it on in Settings ▸
  Connections ▸ Agents, under **Servers agents may use**.
- **Agents on a server can open tabs there too.** Allow Coordination is now in the menu of a server's tab. Turning it on
  puts a small `glass` script in your account there, and the tab gives you the words for your agent. An agent on a server
  reaches that server only, never your Mac or another server.
- `glass list` shows the server each tab is on, and `glass servers` the ones allowed.
- Turning Allow Coordination or agent tabs off now also stops a message still waiting to be typed.
- A `glass wait` that an agent's own time limit cut off no longer goes on in the app, where it could keep the next wait from
  hearing that a command had ended.
- A tab whose lead was closed no longer says "driven by Its Tab".

### 0.4.732 (28 December 2026)
- **A tab goes when its terminal ends, even behind another tab.** On a Mac or an iPhone showing another machine's terminals,
  a tab whose session was ended there, by an agent closing its tabs, say, stayed in the list with nothing to press. A dropped
  connection still keeps its tab, with Reconnect.
- On a Mac, a window goes with its last tab when an agent closes that tab, and Close in Active no longer leaves an empty tab.

### 0.4.731 (27 December 2026)
- **A Mac holds far more terminals at once.** Its tmux could open 256 files, about 62 sessions shown on one device; past
  that, new terminals and other devices were turned away. Now 10,240. It takes effect when tmux next starts, after
  the Mac restarts, say.
- **A terminal tmux turns away stays and says so.** It closed without a word, as if you had typed `exit`, though its session was
  still running. Now it says what happened, with Reconnect. Terminals on tmux older than 3.2 still close.
- Active says when a machine took too long to answer, rather than that the connection failed.

### 0.4.730 (27 December 2026)
- **Services get the text selected in a terminal.** On a Mac, a Service that another app adds to the Services menu could be
  offered for a terminal's selection and then be sent nothing. It now gets the text.

### 0.4.729 (26 December 2026)
- **Perplexity is recognised.** A terminal running Perplexity's CLI shows its mark, in its own colour with the Coding
  Agent look, and its tab says when it is working, needs you, is done or failed, on every device.
- **`glass wait` says whether a command passed.** It gives the exit status of the command a tab was opened with, says when
  an agent stopped with an error, and ends with a status of its own that a script can test: 0 for a pass, 3 for a failure,
  4 when the result isn't known.
- **`glass wait` no longer takes a running shell script for one that has ended,** or a tab just opened for one that has
  finished.

### 0.4.728 (24 December 2026)
- **Mac release, 25 December 2026.** Includes everything since 0.4.700: agent tabs that move and fold together, Allow
  Coordination from Vision Pro, iPad and iPhone, Plan Limits, Show All Windows' Needs You and Finished, choosing and
  deleting several files in the Editor, and a remote Mac's desktop without the black blink.
- **Choose several files in the Editor's file list, and delete them.** On a Mac, ⌘-click adds a file and ⇧-click takes
  everything between; **Move to Trash** (⌘⌫) is in the File menu and the files' own menu, and ⌘Z puts them back. On
  iPhone, iPad and Vision Pro, choose **Select** under the files, then the trash button. A server and those devices have
  no Trash, so there it asks first. A file with unsaved changes is asked about everywhere.

### 0.4.727 (23 December 2026)
- **Active shows an agent's tabs under it in this device's own windows too.** The tabs a coding agent opened were set in
  under it only in windows open on your other devices; in a window open here they were listed flat.
- **All, Needs You and Finished in a window's own overview.** Grid and Carousel, and the Mac's Terminal Overview, have the
  filter Show All Windows has; on Mac, Tab switches between them. A tab your iPhone, iPad or Vision Pro hasn't connected
  yet says nothing of its agent, so it is only in All.

### 0.4.726 (23 December 2026)
- **Show All Windows: see only what needs you.** Choose **All**, **Needs You** or **Finished** at the top, each with its
  count. Needs You keeps the terminals waiting for you: an agent's question, an error or a bell. Finished keeps the ones
  whose agent is done. On Mac, iPhone, iPad and Vision Pro, Around You included; on Mac, Tab switches between them.
- **Remote desktops: no black blink as a Mac's desktop appears.** Just after connecting, the app asks a Mac with a
  Retina display for a smaller picture, and showed that picture blank until the Mac had painted it. Now the last
  picture stays up until the new one is whole. The same goes for any later change of size over VNC, on every device.
- **Mac: opening several local terminals at once no longer stops the background app that keeps them.** Terminals
  reopening together could each try to start it, and stop the one already running. The terminals kept running, but
  without it macOS no longer gave the programs in them Glass Power Tools' permissions, such as for Documents.

### 0.4.725 (21 December 2026)
- **iPhone and iPad: a larger, clearer Magnifier.** The lens is about a quarter larger, and only its outer edge is glass.
  It steps aside while you type on the device's own keyboard, and comes back when you move the pointer or put the
  keyboard away.

### 0.4.724 (21 December 2026)
- **iPhone and iPad: a Magnifier for remote desktops.** The magnifying glass beside the arrow pad puts a round glass lens
  on the pointer, which follows it and shows the screen under it two and a half times larger, in the remote computer's
  own detail. It is in the bar above the keyboard and below an iPhone Duo's fold too.
- **iPhone Duo: Trackpad in every pose.** With a desktop across both pages, the Duo pressed the remote screen where you
  touched it, as an iPad does. Dragging now moves the pointer, further the faster you drag, as on one page. A desktop you gave its own
  Pointer setting keeps it.

### 0.4.723 (21 December 2026)
- **iPhone and iPhone Duo: a computer's displays one at a time.** A Mac with two displays filled the screen with both,
  side by side and small. A desktop now starts on the main display.
- **iPhone and iPhone Duo: a Displays button** beside Settings in the desktop's controls, when the computer has more
  than one: Main Display, Display 2 or All Displays.
- **The display you choose is remembered** for that desktop on this device. It went back to all of them at every
  connection. (With A Window for Each Display, the desktop's own window still starts on the main one.)

### 0.4.722 (21 December 2026)
- **iPhone Duo: the keyboard belongs to what you see.** A terminal on the page waiting behind a remote desktop kept the
  keyboard, or took it back: its bar showed under the desktop's own row of the same controls, and what you typed went
  to the terminal. Out of sight, a terminal, a desktop, a query or a file being edited now has no keyboard.
- **iPhone Duo, side by side: tap a page and the keyboard goes there and stays.** A desktop whose keyboard was up took
  it back from a terminal at its next picture.
- **A remote desktop asks for the keyboard once, when you do.** It asked again at every update of the screen while it
  didn't have it, which was where the app was when iOS closed it for not answering.
- **A Mac's screen stays connected when Quality ▸ Automatic makes the picture smaller.** Parts of the picture sent
  just before the change arrived after it, in the old size; they were taken for an error, and the session ended with
  "The server sent a rectangle outside the framebuffer."

### 0.4.721 (21 December 2026)
- **iPhone and iPad: Done on every page of a window's Settings.** Desktop, Terminal, Database and Editor Settings open
  on a list of pages; a page you open from it had only Back, so closing Settings from This Window took Back, then
  Done. Every page has Done now, as Settings for the app already did.
- **iPhone: no Display Windows.** **A Window for Each Display** opens a window per display of a computer, and an
  iPhone has one window, so the choice did nothing there. It is offered on Mac, Apple Vision Pro and iPad only, in
  **Desktop Settings** ▸ **Connection** and **Settings** ▸ **Desktops**. **Show**, in **This Window** ▸ **Displays**,
  still chooses which display a phone's window shows.

### 0.4.720 (20 December 2026)
- **Collapsing an agent's tabs works.** In 0.4.719 a click at the row's leading edge, or under its mark, did nothing:
  the click went past the control on every platform, and on the Mac the status bar sits in the sidebar's margin,
  where the row took no clicks at all. Now a click anywhere from the sidebar's edge to the agent's mark, or under the
  mark, collapses or expands the tabs it opened, without selecting the row. A click there with ⌘, ⇧ or ⌃ still
  selects or opens the menu as before.

### 0.4.719 (20 December 2026)
- **Agent tabs: an agent's tabs collapse under it.** Click at the far left of an agent's row in the sidebar, where its
  status bar is, or under its mark, and the tabs its agent opened fold away under it; click there again, or choose
  **Expand the Tabs It Opened** from its menu, to show them. Collapsed, the number of tabs hidden takes the place of
  the line down from its mark, and pulses while one of them works; the agent's status bar shows what matters most
  among them, red for an error or green for done. A hidden tab that needs you shows under its agent on its own, and
  folds away again once answered, and the tab you're in stays in sight. The Mac sidebar, Vision Pro's sidebar and the
  iPhone's tab list all do this; each window remembers it, and a collapsed agent moved to another window arrives
  collapsed.

### 0.4.718 (20 December 2026)
- **Agent tabs: an agent's tabs go where it goes.** Moving a coding agent's tab to another window, with Move Tab to
  New Window or by dragging it onto another window, takes the tabs its agent opened with it, right after it, on the
  Mac and on Vision Pro, iPad and iPhone. On the Mac the menu says how many tabs move. A tab the agent opened, moved on
  its own, still goes alone. On Vision Pro, iPad and iPhone, a window without room for them all takes the agent's
  terminal alone, as before.

### 0.4.717 (20 December 2026)
- **Vision Pro: a pinch gives a terminal the keyboard, and its Keys button turns green as you pinch.** The green Keys
  button came on only once you typed: a terminal you had typed in before still held its own window's keyboard, so
  pinching it asked visionOS for nothing. Now a pinch on a terminal your typing doesn't go to asks for the keyboard,
  and the button turns green before you type. That pinch only takes
  the keyboard (and clears a selection): it doesn't click in the program, open a link or bring up Paste; the next
  pinch does. If the keyboard can't be moved, the pinch after it is an ordinary one, so pinches are never all taken.

### 0.4.716 (19 December 2026)
- **Agent tabs: an agent's tabs stay right under it.** A Mac window could come back from a relaunch with each agent's
  tabs under another agent. A window's order is kept on its tmux sessions, and a device that held only some of a
  window's terminals wrote places for those alone, so the rest kept old places and two terminals shared one. The Mac
  took that order as it opened. Now a window that writes its order keeps a place for every terminal in it, the ones it
  doesn't show included, and a Mac window keeps each agent's tabs after the agent's own tab, whatever order arrives,
  when you drag an agent's tab, and as it opens. A window that came back scattered puts itself right at its next
  launch.

### 0.4.715 (19 December 2026)
- **Vision Pro, iPad and iPhone: Allow Coordination for a terminal on your Mac.** A terminal kept in tmux on a Mac
  where Glass Power Tools is open has the Mac's switch in its tab's menu and in Get Info. Turned on, the Mac's app
  allows its own tab on that terminal, and opens one first if it has none, such as for a terminal you just opened
  from Vision Pro, in the Mac's window that goes with yours or a new one that follows it. The tabs the agent opens
  then arrive beside yours as they open. Turning it off works the same way.
- The Mac's app keeps a key in iCloud Keychain, and your other devices sign each request with it, so nothing running
  on the Mac, an agent included, can allow a tab by itself. A request counts once, within five minutes, and only for
  the Mac and the run of the app it was made for; the Mac signs its answer too, so the switch shows what the Mac really
  did. When it can't be done, an alert says why and what to do: open the app on the Mac, turn agent tabs on there,
  update it, or wait for iCloud Keychain to bring the key. The Mac needs 0.4.715 as well.

### 0.4.714 (19 December 2026)
- **Vision Pro: the terminal window your typing goes to has a green Keys button.** Its keyboard icon, in the bar
  below the window, is filled in and green in that one window, the one whose terminal you last pinched or typed in,
  and plain in every other. If you pinch a terminal and its Keys button stays plain, the pinch didn't give it the
  keyboard: pinch again, without guessing. When you move to another app's window, the green may stay on the terminal
  you left.
- While a menu from the window's bar is open, its Keys button is plain: typing would go to the menu. It turns green
  again when the menu closes. (0.4.713, built earlier the same day, could lose the Keys button after a key chosen
  from it; it went to no device.)

### 0.4.712 (19 December 2026)
- **Vision Pro: at Glass 0 a window keeps a trace of its glass, 2%, so a trackpad's or mouse's pointer can move into
  it.** With no glass at all, the pointer never entered a terminal window; at 2% it does. The **Glass** slider still
  reads 0%. The orb dock, which the pointer doesn't need to cross, is still completely clear at 0%. This replaces
  0.4.710's invisible paint, which never reached the headset: the glass is what was seen to work.

### 0.4.711 (19 December 2026)
- **Vision Pro's dock: only a window that needs you comes forward, and Connections is the size of the other orbs.**
  The dock used depth in several small ways at once: each orb stood a little in front of the next, and each orb's
  dots stood well in front of it, so the bar looked uneven with no pattern to it. Now every orb, Connections
  included, stands on the dock's one plane, and a window that wants you is the only thing that comes forward. Open
  names still lie over the dots and orbs they cross. **Connections**, drawn at three quarters of an orb since
  0.4.705, is now as large as a window's orb.

### 0.4.710 (19 December 2026)
- **Vision Pro: a window with its Glass off gives a trackpad's or mouse's pointer a way back from its bottom bar.**
  With **Glass** at 0 a window drew no glass at all, so between its content and its bars there was nothing for the
  pointer to move onto, and once it went down into the bar it stayed there (seen in a Screen Sharing window set
  fully clear). Every window now has a surface under its content that the pointer moves over at any Glass, too faint
  to see.
- **iPhone, iPad and Vision Pro: a change from another device is synced while the app is in the background.** When
  iCloud wakes the app to say your library or your open windows changed, the app now finishes fetching and saving
  the change before it goes back to sleep (it has up to 30 seconds), instead of finishing it the next time you open
  the app.
- **Mac: a local terminal's shell is said to have ended as it did.** Now and then a shell's exit was read before the
  system had finished with it, and taken as a normal exit: a shell that was killed could close its terminal as
  though you had typed `exit`. A terminal that ends with no status known now says **Exited**, not **Starting**, and a
  tmux one offers **Reattach**.

### 0.4.709 (19 December 2026)
- **iPhone, iPad and Vision Pro: the app is no longer ended in the background while it syncs your library.** When
  your library changed on another device, the app could be woken to fetch the change and put away again while it was
  still reading or saving the library on this one; the system then ended it, and the next time you opened the app it
  started from scratch. The app now keeps itself awake for the moment it has the library open, and if the system
  won't allow that, it leaves the library until you next open the app.

### 0.4.708 (18 December 2026)
- **Vision Pro: nine more Focus Mode environments that move, listed in groups.** **Settings** ▸ **Terminal** ▸
  **Focus Mode** and the moon's menu now group them: **In Your Room** keeps your room around you, dimmed, and draws on
  it or puts something in it; **Environments** put a world in its place; your own files are under **Yours**.
- In your room: **Paint**, slow swirls of colour washed over your walls, floor and furniture. **Stained Glass**, the
  coloured light of two arched windows falling on the wall ahead and the floor, swaying a little as the sun moves.
  **Wireframe**, your room drawn in green lines, with characters falling down every wall. **Lava**, glowing blobs rising
  and sinking either side of you. **Quicksilver**, a ball of liquid metal floating to your right, mirroring the room,
  with droplets circling it. **Anemone**, a neon sea anemone on the floor ahead, swaying in a current. **Bubbles**, soap
  bubbles rising round you. Paint, Stained Glass and Wireframe draw on your room, so, like Contours, they ask once to
  access your surroundings. Nothing comes between you and your windows: what floats keeps to your sides, and the
  anemone stays below them, smaller when you sit.
- Environments: **Tunnel**, rings of light arching over you into the distance, pulses running along them toward you.
  **Dunes**, a desert under a low sun, the dunes casting long shadows, ripples drifting across the sand at your feet
  and a haze of dust going round the horizon.
- All of them move by time alone and hold still with **Reduce Motion**.

### 0.4.707 (18 December 2026)
- **Vision Pro: Connections alone in the orb dock is its orb, with no panel around it.** With nothing put away, the
  dock was a dark glass square around a small button whose name was cut short, with a second label, "Open
  Connections", beneath it. Now the dock draws no glass until a window goes in, so Connections stands alone as its
  own orb where you put the dock. Its name shows whole, once, when you look at it, at every **Dock Size**.
- **Vision Pro: Connections stays open when a terminal from your last session can't come back.** As the app opens,
  Connections goes into the orb dock once your last session's windows are back. A terminal that couldn't reconnect
  said why on Connections a moment after it had gone, so the message went into the dock with it. Now Connections
  stays open when there is something to say.

### 0.4.706 (17 December 2026)
- **Vision Pro: two Focus Mode environments that move, an experiment.** **Aurora** is Night Sky with northern
  lights: two curtains of green and violet that drift slowly round the sky and brighten and fade. **Contours** draws
  on your own room instead of replacing it: rings of light, centred where your head is, lie across your walls, floor
  and furniture and move slowly outward, the room dimmed behind them. To draw on the room, Vision Pro senses its
  shape, so Contours asks once to access your surroundings; what it senses stays on the Vision Pro. Both move by time
  alone and hold still with **Reduce Motion**. Choose them in **Settings** ▸ **Terminal** ▸ **Focus Mode** or the
  moon's menu.

### 0.4.705 (16 December 2026)
- **Vision Pro: the orb dock is a bar of every window, to see at a glance which one needs you.** It had to be resized
  by hand as windows came, a vertical dock could grow its top out of sight, it was large, and it closed when the last
  window came out and came back somewhere else. With **Shrink to Orb** set to **Into the Dock**, the dock now opens
  with the app and stays open, so visionOS keeps it where you put it, and you can lock it in your room. It is always
  one row, as long as its orbs, growing and shrinking by itself, and scrolls past about six. Every window has its orb:
  a window put away at full strength, an open one fainter, and one with a terminal that needs you, such as an agent
  waiting on an answer, comes forward out of the row, at full strength, in its own place. **Dock Size** in **Settings**
  ▸ **Appearance** ▸ **Orbs** has five sizes, half to whole, the middle to start. Connections is a small button at the
  bar's start. Each orb keeps its place as its window goes in and out, and what a connection asks or says (a password,
  a failure) appears on Connections while it is open, never over the bar. **Dock** (horizontal or vertical), **Show
  Every Window in the Dock** and **Windows From a Vertical Dock** are gone on Vision Pro; the Mac's dock is unchanged.
- **The editor's diagrams use Mermaid 13.0.0**, a new design: dark mode draws in navy rather than gray, and a label
  written as HTML shows as written. **Acknowledgements** lists the code Mermaid 13 carries from other projects (d3's
  layouts, venn.js, fmin, ZenUML), as its own notices name it.

### 0.4.704 (16 December 2026)
- **Windows that follow each other: a window never keeps a terminal twice.** A Vision Pro window could come back
  from a relaunch holding most of its terminals twice, and the order it wrote moved the tabs on every device, an
  agent's tabs to the bottom. Following now counts a terminal shown in two tabs of one window once, keeping it in
  the first one's place, and closes the copy; its tmux session runs on. **Open as Tab In**, which also brings an
  agent's tabs to the window showing it, no longer opens a terminal the window already shows.

### 0.4.703 (16 December 2026)
- **Agent tabs: a tab an agent opens stays under the agent's tab when it replaces one.** An agent that closed one of
  its tabs and opened another in the same step saw the new tab jump to the bottom of the window, or below others,
  because the new terminal had the name of the one just closed. Windows that follow each other knew terminals by name
  alone, so they took the new tab for the closed one with no place of its own. They now also go by when each
  terminal was made, so the new tab stays where it opened, after its agent's tab and the other tabs that agent opened.

### 0.4.702 (15 December 2026)
- **The Coding Agent background shows how much of the agent's plan is left.** On a Mac, around the mark of Claude
  Code, Codex or Antigravity in this Mac's terminals, a ring fills with the share of the week left, and a thin ring
  inside it with the 5-hour window where the plan has one; Antigravity's is the allowance of the model it is set to.
  Each agent is asked by its own command (`claude /usage`, Codex's app server, `agy usage`), never with your sign-in,
  every ten minutes while a ring shows and after a turn. **Plan Limits** under **Look** turns it off. Get Info's
  **Plan** line now says the same for all three.

### 0.4.701 (15 December 2026)
- **Agent tabs: a long wait comes back once in Claude Code.** An agent waiting on the tabs it opened got "still
  waiting" every four minutes and had to ask again. In Claude Code, `wait_for_tabs` now waits as long as it was asked:
  after two minutes Claude Code moves the wait to the background and carries on, and the agent hears the answer when
  it comes. Other agents still wait in steps, within their own time limits.
- **Agent tabs: `glass list` and `list_tabs` show a Claude Code tab's permission mode**, as its screen shows it:
  `manual`, `auto`, `acceptEdits`, `plan`, `dontAsk` or `bypassPermissions`. Claude Code started with no mode set now
  starts in auto mode, which acts without asking; the tools tell an agent how to start one that asks first.
- **Agent tabs: results go in files.** A tab's screen folds long output away, so the tools now tell an agent to ask
  the agent in a tab to write its results to a file, and to read the file.
- **Claude Code's dialogs need you again.** Claude Code 2.1.346 writes its folder-trust and question dialogs in lower
  case, which the app didn't recognise: those tabs showed as idle, with no bar, and text sent to one could land in the
  dialog. They show as needing you again, and an agent can't type into them while they wait for you.
- **iPhone and iPad: Siri and Spotlight.** What's Open asks for an unlocked device before it answers. Machine and
  workgroup names reach Siri, Shortcuts' suggestions and Spotlight only while Show Machines in Search is on, and
  Spotlight drops them as soon as it goes off.

### 0.4.700 (9 December 2026)
- **Mac release, 10 December 2026.** Includes 0.4.699 and 0.4.700. On iPhone, iPad and Vision Pro, 0.4.700 is in
  TestFlight.
- **A terminal stands up to hostile output.** A program or server could make it crash or hang with malformed images
  or a window-size request, fill memory with status requests or image sizes, read past the end of a line while the
  window narrowed, or draw an image with no limit on its size. The maintainers of SwiftTerm, the terminal the app is
  built on, fixed these four problems on 1 December, and their fixes are here too.
- **On the Mac, a basic terminal starts its shell clean.** A shell in a terminal outside tmux inherited the app's
  open files and connections. Among them were the other basic terminals' own ends, through which a program in one
  could have read another's output or typed into it. Now the shell gets only its own terminal, and signals as a new
  program expects them.
- **Syntax highlighting.** JSON numbers written like `1e+5` are numbers. PHP's heredocs and nowdocs follow
  tree-sitter-php 0.25.2. A Swift file that ends exactly in `#if`, `#else`, `#elseif` or `#endif` no longer makes the
  highlighter read past its end. In SQL, the names given in `PIVOT`, `UNPIVOT` and renamed columns are coloured, and a
  dollar-quoted string no longer leaks memory. Markdown's grammar is at 0.5.4.
- **New help: [Let terminals reach protected folders and apps](https://glasspowertools.com/help/terminal-privacy.html).**
  Programs in a Mac's local terminals use Glass Power Tools' permissions. The page covers what macOS asks about, and
  on macOS 27.3 giving a terminal one protected folder instead of Full Disk Access. It also covers Full Disk Access
  with tmux, and System & App Protection Override.
- Sparkle 2.10.1, SwiftNIO 2.106 and the other packages brought current.

### 0.4.699 (9 December 2026, Mac)
- **The app no longer stops responding while tmux is slow to answer.** Each local terminal asked tmux whether its
  server was running, and waited for the answer with no time limit, so a busy server froze the whole app for as long
  as it took: once for 18 seconds. Now the app sees the server's socket take a connection, as tmux itself does, with
  no wait. Only when nothing answers there does it ask tmux, for at most a second. An unanswered question never ends
  the server or its sessions.

### 0.4.698 (8 December 2026)
- **Mac release, 8 December 2026.** Includes everything since 0.4.665: glass's tools for agents and Codex as a
  background service (0.4.666–0.4.672), carousels and callouts in the editor's preview (0.4.667), a new icon (0.4.671),
  Active by window with device icons and search, and windows that follow each other across your devices
  (0.4.676–0.4.687), AppleScript (0.4.689), a Mac's desktop recognised as Screen Sharing (0.4.694), and on iPhone,
  iPad, iPhone Duo and Vision Pro everything from 0.4.673 to this.
- **Stood like a laptop, a remote desktop sits right under the screen's curve.** It starts 30 points down instead of
  40. A desktop that doesn't fill the room above the fold, such as a Mac over Screen Sharing that keeps its own size,
  now sits at the top of that room with the spare black below it by the hinge; it used to be centred, with half the
  black above it. Touches and the pointer land where it is drawn.
- **The tab list scrolls to every tab with the keyboard up.** With more tabs than the room above the keyboard holds,
  the list ran past the edges of its popover: its first and last tabs were cut off, and scrolling couldn't reach them.
  It now fits the room it gets and scrolls through all of them.

### 0.4.697 (7 December 2026, iPhone Duo)
- **Stood like a laptop, a remote desktop starts below the screen's rounded corners.** It ran up to the very top,
  where the corners cut off the ends of the desktop's own top bar: a Mac's Apple menu and Control Center, a
  maximized Windows app's close button, Linux's Activities. It now starts just below the strip with Back and the
  desktop's controls, full width from there to the fold. The controls still hide after two seconds and come back
  with a tap, leaving the strip black.

### 0.4.696 (7 December 2026, iPhone Duo)
- **Stood like a laptop with the keyboard up, the terminal keeps its first row.** Two seconds after a terminal opened,
  as the bars hid, the whole terminal moved up and its first row went off the top of the screen. It now runs from the
  top to the fold, keyboard or not, and keeps its rows and columns as the keyboard comes and goes.

### 0.4.695 (6 December 2026, Vision Pro)
- **Pinch and drag scrolls a Mac.** On a Mac's desktop (Screen Sharing), a pinch moved the mouse with its button down,
  so a pinch-drag selected text or moved a window instead of scrolling. Now a quick pinch clicks, a pinch-drag scrolls
  what you pinched over with the content following your hand, and a pinch held still for half a second then moved is
  a mouse drag, to select text or move a window. A pinch with your palm turned toward you right-clicks. A trackpad
  paired to the headset works as before, its right click included. Remote Desktop is unchanged: Windows takes a pinch
  as a touch and scrolls with it itself.

### 0.4.694 (6 December 2026)
- **A Mac's desktop says it's a Mac.** A desktop saved as Remote Desktop for a Mac failed with "Check the connection
  and try again", though nothing was wrong with the connection: a Mac doesn't serve Remote Desktop. Now, when the
  machine refuses Remote Desktop, the app looks for Screen Sharing on it, and if it finds it, says so with **Use
  Screen Sharing**, which switches the desktop to Screen Sharing (same account and password) and connects again. A Mac
  signs you in with your Mac account, as Apple's Screen Sharing does; the "VNC viewers may control screen with
  password" setting can stay off.
- **A new desktop for a Mac starts as Screen Sharing.** Adding a desktop asks the machine's address, once you stop
  typing, whether it is a Mac sharing its screen; if it is, the form picks Screen Sharing and says why. A protocol you
  pick yourself is never changed.

### 0.4.693 (5 December 2026, iPhone and Vision Pro)
- **The iPhone's tabs as the sidebar shows them.** The name at the top of a terminal opens its window's tabs as the
  sidebar's rows: each agent's workers set in under it and joined by the tree's lines, where each tab is under its
  name, and the bar of what it wants. Before, it was a flat menu. Tap a row to show that tab; hold it for its menu
  (Get Info, Rename, Move, Close). Holding the name still offers the menu of the tab on screen. The list is in the
  terminal's own light or dark.
- **VoiceOver says which agent a worker belongs to,** in that list and in the Vision Pro's tab sidebar, where only the
  indent showed it.

### 0.4.692 (4 December 2026, iPhone, iPad and Vision Pro)
- **A new document from the library's +.** On iPhone, iPad and Vision Pro the + beside Settings is now a menu: Add
  Host, then New Document, which opens the Editor on an empty, unsaved document. Before, a blank document was behind
  Projects' own +, a screen away.
- **⇧⌘E opens a new editor with a hardware keyboard,** as File ▸ New Editor Window does on the Mac: from the library,
  and from an editor window of its own.
- **The editor's unseen key buttons are out of the accessibility tree.** Find and Replace, Go to Line, the text size
  keys and the rest were in it as buttons of no size, where VoiceOver could come to them; their keys still work.

### 0.4.691 (4 December 2026, iPhone Duo)
- **Turning an iPhone Duo between a book and a laptop keeps what you opened in front.** Opened stood like a laptop
  and turned on its side, a session went to the first page beside "Nothing Is Open Here", the library out of sight;
  it now goes beside the library, which stays where it was. Turned back, the library had filled the window and the
  session waited out of sight; the session now fills it.
- **Stood like a laptop after a turn, the terminal starts at the top.** iOS's status bar stayed and the terminal
  was five rows short.
- **On its side the other way round, nothing runs under Back.** The terminal and a remote desktop went under the
  column iOS keeps at the side for the status bar and the bar's buttons.

### 0.4.690 (4 December 2026, iPhone, iPad and Vision Pro)
- **An iPhone Duo stood like a laptop hides the bars.** A terminal's bars and a remote desktop's band above its screen
  go after two seconds, as with a hardware keyboard, and the terminal keeps its rows and columns as they come and go. A
  tap on the upper half brings them back; typing on the keys or moving the trackpad below the fold never does.
- **With a hardware keyboard, the Duo's inner display hides the bars too,** upright, beside the library, or across
  both halves, and the terminal's columns no longer change as iOS's column at the side comes and goes with them.
- **Open flat or like a book, one library.** The first page keeps the library and the second shows what you open from
  it, saying so while nothing is open there. A second session opens over the library, Back leading to it.
- **A terminal on the Duo's second page fits it and scrolls with a finger.** It was wider and taller than its page,
  its input line cut off.
- **VoiceOver reads the lines a finger scrolled to** in a terminal, not those shown before the scroll (iPhone, iPad
  and Vision Pro).
- **A bar that floats over a session keeps its buttons reachable by accessibility** after hiding and coming back:
  the remote screen under it had taken their place.

### 0.4.689 (3 December 2026)
- **AppleScript, in Terminal's words.** A script written for Terminal runs in Glass Power Tools with the application's
  name changed: `do script` types into a tab and presses Return, `do script in new tab` opens a tab running a command,
  and a tab's `custom title`, `contents`, `history`, `busy`, `processes` and `tty` read as Terminal's do. A window's
  `selected tab`, `bounds` and `index` work too. Every terminal tab is reachable, this Mac's and those connected to
  other machines, once macOS has allowed the app sending the script; each `do script` is logged with that app's name.
  A tab whose closing would stop what runs in it isn't closed by a script. See
  [Script terminals with AppleScript](site/help/terminal-applescript.md).
- **Scripts run in a tab can ask to control apps.** A program in a terminal tab, such as a coding agent's `osascript`,
  counts as Glass Power Tools to macOS, which now lets it ask to control another app, or this one, as iTerm2 and
  Ghostty do: the app carries Apple's Apple events entitlement and says why it asks.

### 0.4.688 (3 December 2026)
- **Clicking a tab in a Mac terminal window's sidebar gives the keyboard to its terminal.** The sidebar sometimes
  kept it, and always did after a click on the tab already shown. The arrow keys then moved to the next tab instead
  of reaching the program, such as when answering a coding agent. ⌘-click and ⇧-click still leave the keyboard
  with the sidebar, and a double-click still renames the tab.

### 0.4.687 (2 December 2026)
- **Windows follow each other across your devices.** A window open on your Mac and your iPhone or Vision Pro is the
  same window on each: add a tab, close one, move one between windows or reorder them on one device, and within about
  ten seconds the others do too, without bringing the window forward or changing the tab you're looking at. Renaming a
  set on iPhone, iPad or Vision Pro renames it on the others and in **Active** everywhere. Closing a whole window
  closes it only there, and a window from another device still opens only from **Active**. Each window is kept on the
  machine its tabs' tmux sessions run on, with the sessions, so every device reads the same one; a device that was
  away takes the windows as the machine has them when it opens. Only tabs kept in tmux follow. **Same Windows on Every
  Device** in **Settings** ▸ **Privacy** turns it off.
- **Active lists a window open on several devices once,** with an icon for each, by the name it has here (else on
  your Mac). A session in one of this device's windows shows the line its machine gives it, such as its repository
  and branch, instead of **Connects when opened**.

### 0.4.686 (2 December 2026)
- **Active lists windows and sets again, each with its device's icon.** Under each host, every window and set that
  has sessions there, this device's own included, shows its name and an icon for the device it's open on (a Mac, an
  iPad, an iPhone or a Vision Pro) where **On iPhone** was written, with its sessions under it. A session in two
  windows is listed under each, and none is faded. Sessions in no window follow under **Not in a Window**, saying
  **Detached** or **Open elsewhere**. A window named only after its host (**Terminal on alpha**) goes by its first
  session's name. **Open** beside another device's window opens its sessions here together; **Show** beside one of
  this device's switches to it. Search finds a window by its name or its device's (`ipad`), with everything in it.
  Rows no longer carry device icons, and the **Open … Window Here** menu item is gone: **Open** does that.

### 0.4.685 (2 December 2026)
- **Active shows an icon for each device a session is open on,** a Mac, an iPad, an iPhone or a Vision Pro, this one
  included, instead of listing each device's windows as rows of their own over faded copies of their tabs. Each session
  is listed once, under its host. Its line says **Detached** when it's open nowhere, and **Open elsewhere** only when
  something no icon stands for is attached, such as a terminal outside Glass Power Tools; **Open here** is this device's
  icon now. VoiceOver says the devices' names, and search finds a session by them (`ipad`). To open another device's
  whole window here, right-click a session in it, or touch and hold it, and choose **Open Studio Mac's Window Here**.
  Each device says what kind it is with its windows; one on an earlier build is known by its name.

### 0.4.684 (2 December 2026, Vision Pro)
- **A trackpad's or mouse's pointer crosses a window's edges to its title and toolbar.** It stopped at the edge of the
  terminal and stayed in the title or the toolbar once there, because the window's glass took no input, and visionOS
  moves the pointer only onto what does. The glass now takes it, in every window with Glass above 0, and does nothing
  with it; a tap on a terminal is still the terminal's.

### 0.4.683 (2 December 2026, Vision Pro)
- **The diagnostics file says where the pointer goes:** each window it enters and leaves, which edge of it, and the kind
  of view under it, never what's in it.

### 0.4.682 (2 December 2026, Vision Pro)
- A surface around each window's content for the pointer to cross. It didn't help; 0.4.684 replaced it.

### 0.4.681 (2 December 2026)
- **A window from your Mac is listed once on a device that has it open.** Open a Mac's window on iPhone, iPad or Vision
  Pro (**Open** beside it in **Active**), and **Active** there lists it once, by its name on the Mac: **On Mac · Open
  here**, with **Show** to go to it. Its tabs are no longer faded; choose one to go to that tab. Swipe the window, or
  touch and hold it, to detach it here. Before, the device's own window was listed above it too, as "Terminal on" the
  host and how many terminals it had in tmux.
- **A Mac's window goes by the name you gave it, or its first tab's,** on your other devices, not by the tab selected
  on the Mac: other devices saw it renamed with each click there, and after a tab closed.
- **A window that shows a Mac's window keeps the Mac window's name after a tab closes on the Mac.** A terminal whose
  session has ended no longer counts as one the Mac's window must show.

### 0.4.680 (2 December 2026)
- **The on-screen keyboard slides the terminal up instead of shrinking it,** on iPhone and iPad. The terminal keeps its
  rows, columns and text size as the keyboard comes and goes, so the program in it, and tmux, never see a new size: a
  coding agent doesn't redraw its whole screen each time, and other devices showing the same tmux session aren't
  resized each time either. It moves up only as far as keeps the cursor's line, and the two lines under it, above the
  keyboard and the suggestions on it; a cursor high on the screen moves nothing. Put the keyboard away to see the rest.
  With a keyboard connected, nothing slides.

### 0.4.679 (2 December 2026)
- **Active shows what's really open on your other devices, as your machines say.** Windows open on your other devices
  are listed under the hosts they have tabs on, with their tabs in order, instead of under each device's name as it last
  said. A tab kept in tmux is listed only while its session still runs on its machine, and a window on a Mac only while
  Glass Power Tools runs there with that window open: a window closed, or left behind by a quit, a crash or a restart,
  is gone from every device at **Active**'s next check, not whenever that device next runs. A window with tabs on two
  hosts is listed under both (**On Mac · 2 more tabs on alpha**), and **Open** opens all its sessions together. A host
  that can't be checked says when it last answered.

### 0.4.677 (1 December 2026)
- **No on-screen keyboard unless you ask for it,** on iPhone and iPad as on Vision Pro. When a keyboard goes to sleep,
  is turned off or goes out of reach, the on-screen keyboard no longer comes up by itself over the terminal you were
  typing in (on an iPhone on its side it left four rows): tap the terminal, or choose Show Keyboard, the keyboard
  button at the left of the bar at the foot of the screen. Settings ▸ Terminal ▸ On-Screen Keyboard (Automatic or
  Only When Asked) is on iPhone and iPad too, and Keys ▸ Show Keyboard and Hide Keyboard.

### 0.4.676 (1 December 2026)
- **Search Active.** On Mac, iPhone, iPad and Vision Pro, a search field narrows Active as you type: every word must
  be found in a session's name, its window's or tabs' names, its machine's names, or the program or coding agent
  running in it (`alpha codex`). Collapsed machines open to show what was found, and a chosen session that a search
  hides is no longer chosen.
- **A window keeps its Mac name on your other devices.** Terminals opened together from a Mac's tmux sessions take the
  name their window has on the Mac, rather than "Terminal on" the Mac, once the shared layout reaches iCloud.

### 0.4.675 (1 December 2026)
- **An iPhone's terminal goes to the glass.** Four points at each side instead of twenty, and on its side it keeps
  clear of the camera only on the camera's side, with a keyboard or without one.
- **Scrolling stays put as the bars come and go.** With a keyboard, the bars showing over a terminal moved its text
  down three rows and back up as they hid, so scrolling while output arrived jumped.
- **A tab out of sight keeps its size when the keyboard comes up.** On iPhone it shrank too, and told its tmux session,
  which the Mac may share, its few rows.

### 0.4.674 (1 December 2026)
- **An iPhone on its side, full width.** With a keyboard connected, a session on an iPhone held sideways keeps clear
  of the camera only on the camera's side and goes to the edge of the screen on the other, swapping sides as the phone
  turns: a terminal gains columns.
- On iPhone and iPad the diagnostics file also notes a terminal's sizes, the keyboard's room and the bars hiding
  (sizes and states only, never text), for when a terminal's size goes wrong.

### 0.4.673 (1 December 2026)
- **Full screen with a keyboard on iPhone and iPad.** While a hardware keyboard is connected, a terminal, database,
  remote desktop or editor fills the whole screen, and its bars float over it in glass and fade two seconds after you
  last touch the screen. A tap, or a pointer moved, brings them back; typing doesn't. On a remote desktop, where the
  pointer is the remote computer's, it brings them back at the top or bottom edge. A terminal keeps its rows and
  columns as the bars come and go, and a remote desktop isn't resized. The keyboard bar's tools (Tools, the arrow
  pad, Keys) float with the other bars. With VoiceOver or Switch Control on, or without a keyboard, the bars stay.
- The editor's diagrams use Mermaid 12.4.1.

### 0.4.672 (1 December 2026)
- **An agent's command written as one line runs.** When an agent gives `open_tab` its command as one string ("sleep
  300", "npm run dev") rather than word by word, the new tab runs it as that command line; it used to be typed as one
  quoted word, and the tab said "command not found". A program whose path has a space in it is still run as that
  program, and a command of more than one line is refused, with what to do instead, before any tab opens.

### 0.4.671 (30 November 2026)
- **A new icon.** A hex nut with a dial for its face, three red marks and DEV on it: dark on a light plate, or light
  on a dark one in dark mode, and on Vision Pro a silver nut on red glass in a silver ring. It is the app's icon on
  every device, and it shows on the Connections orb (in the Mac's dock and on Vision Pro), in Settings ▸ About on the
  Mac, and on the website and its help.

### 0.4.670 (30 November 2026)
- **Agents get glass as tools of their own.** Settings ▸ Connections ▸ Agents lists Claude Code, Codex, Antigravity
  and Pi, each with **Add** and **Remove**. Add gives that agent glass's tools (an MCP server) by the agent's own
  `mcp add`, naming glass inside the app, so the agent can open, list, send to, read, wait for and close tabs with no
  `glass` command on its PATH and nothing outside its sandbox. Outside a tab you allowed, every tool refuses and says
  why. Nothing is added to an agent until you choose Add. OpenCode keeps the `glass` command: its background service
  starts tools for every tab alike, so they couldn't tell which tab is asking.
- **A tab that can't use glass says so.** In a tab with **Allow Coordination** on, a banner across the top says when
  its agent can't open or drive tabs yet: with **Add glass's Tools** when the agent doesn't have them, or, when the
  agent started before they were added, that it needs quitting and starting again in that tab. It goes once the agent
  can use them; **Dismiss** hides it until the agent next starts. Allowing an older tab no longer opens its Get Info.
- **A long wait answers in time.** An agent gives each tool only so long, so `wait_for_tabs` says "still waiting"
  before that and the agent asks again.

### 0.4.669 (30 November 2026)
- **Answering a worker's question doesn't take its tab over.** Keys typed while a tab an agent opened needs you (a
  folder-trust prompt, a sign-in) answer it and leave it with its lead; typing at any other time still takes it over.
- **Antigravity says what it's doing on its tab.** New tabs turn its report on (`AGY_CLI_OSC7501=on`), and an
  Antigravity in an older tab is answered when it asks, so its tab shows it working, waiting for you or done. Its
  folder-trust question is read from its screen too.
- **Hand Back names the lead** by the lead tab's own name, or its agent ("Hand Back to Codex"), not its whole title.

### 0.4.668 (30 November 2026)
- **An agent whose session is open in two tabs is told so.** When two tabs show the session asking glass for
  something, glass refuses and says to close the ones you don't need (the session keeps running), where it used to
  take the first. For Codex it also says when two tabs each run the same thread, or two threads share a name
  (`/rename` one).

### 0.4.667 (30 November 2026)
- **Carousels and callouts in the editor's Markdown preview.** A ````carousel block, as Antigravity writes them
  with `<!-- slide -->` between slides, shows as slides side by side that scroll a slide at a time, the next one
  showing at the edge. GitHub's `> [!NOTE]`, `[!TIP]`, `[!IMPORTANT]`, `[!WARNING]` and `[!CAUTION]` quotes show as
  callouts in their colours.

### 0.4.666 (30 November 2026)
- **Codex in an allowed tab works when Codex runs as a background service.** With Codex's desktop app keeping one
  service for every Codex, glass took Codex's commands for the tab the service began in, and refused them. Codex is
  now matched to its tab by its thread (the tab whose title names it), waiting for a new thread's name.

### 0.4.665 (29 November 2026)
- **Mac release, 29 November 2026.** Includes everything since 0.4.650: Open Folder in Editor from a tab running ssh
  (0.4.651–0.4.653), a coding agent's state on its tab (0.4.654–0.4.662), agent tabs in beta (0.4.655 on), Tailscale
  in the library (0.4.663), touch and hold to copy on iPhone and iPad (0.4.664) and this.
- **Agent tabs are labelled a beta, and optional.** Settings ▸ Connections ▸ Agents marks **Let agents open and drive
  tabs** as a beta, and says it stays off until you turn it on and adds nothing to an agent's tools. `glass help`
  says so too. The help has a page for it: *Let agents work in tabs*.
- Mermaid diagrams use Mermaid 12.4.0.

### 0.4.664 (29 November 2026)
- **Touch and hold to copy works on iPhone and iPad.** A touch and hold opened a menu of Select, Select All and Paste
  with nothing selected, a finger that moved a little scrolled instead, and in a program that takes the mouse, such as
  Claude Code in its full-screen mode or tmux, a double tap went to the program and selected nothing. Now, as on
  Vision Pro and in Apple's own apps: touch and hold a word to select it, keep holding and drag for more, and let go
  for **Copy**; double-tap a word or triple-tap a line; drag either end of a selection. Selecting doesn't bring up the
  keyboard, which would shrink the terminal and make the program redraw over the selection; a tap clears it. A touch
  and hold where there's no text offers **Paste** and **Select All**, and one on a link offers its actions.
- **On iPad with a trackpad**, a double-click selects a word in the terminal, in a program that takes the mouse too,
  as on Vision Pro.

### 0.4.663 (29 November 2026)
- **Tailscale is set up and listed in the library**, under **Network** ▸ **Tailscale**, on every device, where it was
  a window reachable only once Settings held credentials. With nothing set up, the panel is the setup page: what it's
  for, and a read-only OAuth client made on Tailscale's Trust credentials page (or an API key) pasted in. Each failure
  is said in plain words with what fixes it (a credential Tailscale refused, no network), where any failure used to
  say "No API key found"; a machine is online when it is connected to Tailscale now, or says when it was last seen.
  Settings keeps the tailnet's name and says where the rest went.

### 0.4.662 (29 November 2026)
- **A window holding an agent and the tabs it opened takes the agent's tab's name** in Active, its orb, Show All
  Windows and the sidebar's heading on iPhone, iPad and Vision Pro, unless you named the window. It used to keep the
  machine's name it was opened with.

### 0.4.661 (29 November 2026)
- **Claude Code reads as working in its classic screen.** With Claude Code's `"tui": "default"` setting, its footer
  leaves the cells between its words unwritten, and those read as nothing at all, so its tab never pulsed and always
  read as done. Rows are now read as they show.

### 0.4.660 (28 November 2026)
- **The tabs an agent opened are listed under it on every device.** Active lists them dimmed under the tab whose agent
  opened them, never on their own; choosing one opens them together, on the one you chose. A lead open on another
  device brings its tabs along as they're opened, and the Vision Pro and Mac sidebars draw them as a tree.

### 0.4.659 (28 November 2026)
- **Codex's sub-agents are counted on its mark**, as Claude Code's background agents are, read from Codex's own files
  on the Mac.
- **On Vision Pro, the Connections orb alone in the dock sits in its middle**, not in the corner.

### 0.4.658 (28 November 2026)
- **A number on a coding agent's mark counts its background agents at work**, and the mark keeps pulsing while they
  work, though the agent itself waits at its prompt. From Claude Code's screen.
- **`glass wait` lasts through an app update.** A wait cut off by the app quitting waits up to a minute for it to come
  back and carries on.

### 0.4.657 (28 November 2026)
- **A tab opened before agent tabs were on gets glass's full path.** Allowing it opens its Get Info, which shows the
  path with **Copy**. Or Settings ▸ Connections ▸ Agents puts `glass` in /usr/local/bin, on every terminal's PATH.
- **`glass wait --until done` returns after a wait that timed out**, where it could wait on and on.

### 0.4.656 (28 November 2026)
- **A tab's state is a bar at the left edge of its row or card, on every device:** orange when its agent needs you or
  its bell rang, green when it finished, red for an error, grey when you took it over. It replaces the orange glow
  beneath a row and the agent's mark turned orange; the mark only pulses, while the agent works. Where the system draws
  the tab (iPad's tab bar, the iPhone's menu), a symbol in the colour stands in.

### 0.4.655 (28 November 2026)
- **Agent tabs, a beta on the Mac.** With **Let agents open and drive tabs** on in Settings (it is off until you turn
  it on) and **Allow Coordination** on for a tab, an agent there runs `glass` to open tabs right after it, start other
  agents in them, type into them, wait for them and read them. Only into an agent at rest: never into a permission
  prompt or question, or at a shell prompt. One level, eight tabs at most, this Mac's local terminals in tmux only.
  Typing in a tab an agent opened takes it over until **Hand Back**.

### 0.4.654 (28 November 2026)
- **A coding agent's state shows on its tab.** Codex, OpenCode and Pi say what they're doing; Claude Code's and
  Antigravity's CLI's state is read from their screens. The Mac's sidebar marked a tab that needs you, finished or hit
  an error (from 0.4.656, a bar), Get Info shows its **State**, and a wait that begins out of sight is counted on the
  Dock icon or notified, as a bell is. For Codex, Get Info also shows what its plan has left (**Plan**). The Mac's own
  terminals set `PI_PROGRAM_STATUS=1`, which Pi needs before it reports.

### 0.4.653 (27 November 2026)
- **Open Folder in Editor in a tab running ssh opens the folder the shell is in on the server**, not its home
  folder. The Mac can't see that folder, so the Editor asks the server over its own connection which of its shells is
  this tab's (by the connection's port on the Mac, or else by when it started) and which folder that shell, or tmux
  running in it, is in. If it can't tell (a server other than Linux, a tab signed in as another account, a shell
  started with mosh), it opens the home folder there and says why. Open Folder Here in such a tab offers the same.

### 0.4.652 (26 November 2026)
- **Open Folder in Editor in a tab running ssh says where the folder is.** In a local terminal where you'd typed
  `ssh` (or `mosh`), the shell is on the other machine, but the folder the Mac had for the tab was the one `ssh` was
  started in, on the Mac. Open Folder in Editor opened that, so an Editor window already showing it just came
  forward. Now Open Folder in Editor and Open Folder Here say the tab is connected to that machine, and when it's in
  your library they offer to open its home folder in the Editor.
- **An Editor window connecting to a server says so.** Until the connection is made it shows **Opening “app” on
  alpha…** (or **the home folder**), and says why if it can't connect; it used to show nothing.
- **On Mac, a new Editor window opens below and to the right of the one in front**, even when a terminal window is
  the one in front, where it could open exactly over another Editor window.

### 0.4.651 (25 November 2026)
- The Editor's opening of folders and projects is logged, step by step, for finding out why one didn't open.

### 0.4.650 (24 November 2026)
- **Mac release, 24 November 2026.** Includes everything since 0.4.632: Claude Code's conversation kept once through
  a resize (0.4.633), the Editor's indenting, comments, line commands and recovery (0.4.639–0.4.642), local terminals
  keeping their folder permissions through updates (0.4.644–0.4.648), Copilot's colours in tmux (0.4.649) and this.
- **Pi gets its mark.** A terminal running Pi, the coding agent from pi.dev, shows Pi's mark, in its blue, wherever
  other coding agents show theirs: the sidebar, tabs, Show All Windows and the Coding Agent look. Pi runs as
  Node and renames itself `pi`, and that is how it is told. npm's unrelated `pi` package and scripts called `pi.py`
  are not mistaken for it.

### 0.4.649 (24 November 2026)
- **GitHub Copilot's replies are readable in tmux.** A program can ask the terminal for its text and background
  colours, and in tmux it is tmux that answers. tmux 3.4 to 3.8 answer black for both when the terminal is this
  app (a tmux bug, fixed after 3.8), so Copilot's CLI wrote its replies in black on the dark glass. The app now
  tells tmux its theme's colours for each terminal (tmux 3.5 and later), and programs there get the right answer.
- **A program's colours no longer cover the glass, and go when it does.** Copilot sets GitHub's own background
  and text colours as it starts, and the terminal turned solid; when it quit and asked for the terminal's colours
  back, nothing changed. A program's background now keeps the terminal's transparency, and its request for the
  terminal's own colours puts the theme's back.

### 0.4.648 (24 November 2026)
- **Local terminals run in a small background app, not a copy of the whole app.** The background process that keeps
  a Mac's tmux terminals running is now a few hundred kilobytes, inside Glass Power Tools, where it was a copy of the
  whole app (229 MB) and took several times the memory. macOS knows it as Glass Power Tools, so its terminals keep
  the app's permissions for Documents, Desktop and Downloads, and a folder it asks for is asked for in the app's
  name. It is copied out of the app only when its own code changes, so most updates leave it as it was. Terminals
  running when you update keep running as they are; the next set of terminals starts in the small app, and the
  earlier copy is removed once nothing uses it.

### 0.4.647 (23 November 2026)
- **The terminal host's earlier copies are removed at the app's start.** A host keeps the copy of the app it runs
  from; once an update replaces the app, that copy holds the earlier build on disk alone. Copies nothing runs from
  were removed only when a new set of terminals started, so terminals kept across several updates left one copy
  each, the app's full size. Now each start removes every copy no running program uses, and keeps the one the
  running host does until its terminals end.

### 0.4.646 (23 November 2026)
- **Local terminals keep their folder permissions through updates.** On a Mac, terminals in tmux run in a
  background process that outlives quits and updates; it ran the app itself, so an update replaced it underneath,
  macOS stopped recognizing it, and its terminals were refused Documents, Desktop and Downloads. It now runs from
  its own copy of the app, which updates never touch, so its terminals keep their sessions and their permissions.
  The copy is a clone where the Mac's disk allows, taking no space until the app changes. Terminals started by an
  earlier version are named once at opening, with the offer to end them, and then no more.

### 0.4.645 (23 November 2026)
- **⌘C no longer beeps after a program copied your drag, on the Mac.** In Claude Code's full-screen mode, a drag
  is Claude Code's selection, and it copies it as you let go; the terminal had nothing selected, so ⌘C beeped
  though ⌘V pasted. Now, when a program that has the mouse puts your drag on the clipboard, ⌘C goes through and
  leaves that copy there. Where nothing was copied, ⌘C still has nothing to copy; Shift-drag selects with the
  terminal.

### 0.4.644 (23 November 2026)
- **Terminals from before an update are named, with the way out.** On a Mac, local terminals in tmux run in a
  background Glass Power Tools process that keeps going through an update, still the version from before it. macOS
  then no longer recognizes it, and programs in those terminals, or in any opened before they end, can be refused
  Documents, Desktop and Downloads even with the app's permission on. Quitting and reopening didn't help, since the
  process outlives the app. Now, when the app opens after an update and finds such terminals, it says so and offers
  to end them; Settings ▸ Terminal says so too. The next terminal starts afresh.

### 0.4.643 (22 November 2026)
- **A swipe scrolls a program that takes the mouse, on iPhone and iPad.** In Claude Code's full-screen mode, `vim`,
  `htop` or anything else that asks for the mouse, a swipe up or down turns its scroll wheel, as pinch-and-drag
  does on Vision Pro. It was sent as a mouse drag, which such a program takes as selecting, and nothing scrolled.
  A tap still clicks, and on iPad a trackpad's or mouse's click-and-drag is still the program's.

### 0.4.642 (22 November 2026)
- **Unsaved changes survive the app closing unexpectedly.** While an Editor document has unsaved changes, a copy of its
  text is kept on this device. After a crash, or iPhone, iPad or Vision Pro closing the app in the background, the next
  launch brings the documents back in their windows, still unsaved, and says which. A file comes back with your changes
  over it, so Undo returns to what's on disk; one that's gone or was on another machine comes back untitled. Saving,
  closing without saving and **Quit Without Saving** let the copy go.

### 0.4.641 (22 November 2026)
- **Comment lines out with ⌘/.** In the Editor, by the file's language: `//`, `#` or `--` at the lines' shallowest
  indent, and back in when they're all commented; HTML, XML and Markdown wrap them in `<!-- -->`.
- **Line commands.** **Move Lines Up** and **Down** (⌃⌘↑, ⌃⌘↓), **Duplicate Lines**, **Delete Lines** (⇧⌘K), **Join
  Lines** and **Sort Lines**, in the Mac's Text menu, on a keyboard elsewhere, and in the selection menu under **Lines**
  on iPad, iPhone and Vision Pro. Each undoes on its own.

### 0.4.640 (22 November 2026)
- **Return keeps the indent.** In the Editor, a new line starts where the one above did; after an opening `{`, `[` or
  `(` in code it starts a level deeper, and a closing bracket right after the cursor moves to a line of its own.
  Python and YAML go deeper after a `:`.
- **Indent and outdent.** Tab over selected lines indents them and ⇧Tab outdents them; on Mac, **Text** ▸ **Indent**
  (⌘]) and **Outdent** (⌘[). On iPad, iPhone and Vision Pro the same keys work with a keyboard, and the selection menu
  has **Lines** ▸ **Indent** and **Outdent**. Each undoes on its own.
- **Tabs or spaces, file by file.** The Editor reads how a file indents when it opens and keeps to it: Tab types spaces
  to the next stop in a file indented with spaces, and a tab in one indented with tabs. Tabs line up at their width
  (they were drawn at 28-point stops). The status bar shows **Spaces: 4** or **Tab Width: 4** and changes it for that
  file; Settings ▸ Editor ▸ **Indentation** sets the default.

### 0.4.639 (22 November 2026)
- **Find whole words.** The Editor's find bar has a third switch, **ab** underlined: with it on, *red* is found, counted
  and replaced only as a word of its own, not inside *bored* or *reddish*.

### 0.4.638 (22 November 2026)
- **Editor windows can be made smaller, and open at a useful size.** On Mac, every new editor window opened at its
  smallest, 820 × 520 points, so it could only be made larger. It opens at 1100 × 720 now, and can be made as small as
  480 points wide and 300 points of text high.
- **The next editor window opens at the size you left the last one.** The size was meant to be remembered and never
  was; it is now, after the app quits too.

### 0.4.637 (22 November 2026)
- **A blinking cursor isn't work.** A tab's mark pulsed for any output, and an idle Antigravity CLI redraws its cursor
  about twice a second, so its mark never stopped. A terminal now counts as working only while what it shows changes
  (new text, a spinner's next frame, lines scrolling); a program only redrawing what's there doesn't count. The same
  goes for the library's time in use, which an idle terminal blinking its cursor counted too.

### 0.4.636 (22 November 2026)
- **Active lists what your other devices have open.** Each device keeps its terminal windows and their tabs in your
  private iCloud database, and **Active** on the others lists them under **On** and the device's name: every window,
  its tabs, each tab's machine and whether it's kept in tmux. Only names travel, never what's in a terminal. The
  first step toward the same windows on every device; nothing opens by itself yet. **Same Windows on Every Device**,
  in **Settings** ▸ **Privacy**, is on unless turned off.

### 0.4.635 (22 November 2026)
- **Active says when terminals closed because their sessions ended.** Since 0.4.623 a terminal whose tmux session
  had ended closed, and Active was meant to say so under its machine, with why; the note never reached Active. It
  does now, on every device, the Mac's SSH tabs included.
- **Handoff comes back to the terminal already in the session.** Continuing a terminal on an iPhone, iPad or Vision
  Pro whose own terminal in that tmux session wasn't connected (not shown yet after a relaunch, or dropped while the
  device was put away) opened a second terminal in the same session. It now shows that terminal, which connects.

### 0.4.634 (21 November 2026)
- **Google's Antigravity CLI gets its mark.** A terminal running `agy` shows Antigravity's mark wherever other coding
  agents show theirs, whether it was installed with Google's script or with Homebrew, whose `agy` runs a program
  called `antigravity`. The Antigravity editor's own `antigravity` command is not mistaken for it.

### 0.4.633 (21 November 2026)
- **Resizing a window leaves one copy of Claude Code's conversation in a tmux terminal, not several.** Each size a
  session is given makes Claude Code print its whole conversation again, and the copy before stays above it, its
  lines cut where they no longer fit. Dragging a window's edge gave the session a size at every step. Now the session
  gets the new size once, when the resize ends; until then it keeps the one it had.

### 0.4.632 (20 November 2026)
- **Mac release, 21 November 2026.** Includes Get Info (0.4.624), Workgroups edited in their panel (0.4.626), the
  orb dock after a relaunch (0.4.631) and this.
- **Dropping a file from a Dock stack onto a Mac terminal no longer quits the app.** On macOS 27, a file an app
  hands over only as you drop it, as a stack in the Dock does, could make the app quit as it arrived; on macOS 26
  nothing was typed. It now types the file's path. A file dragged from a Dock stack types its own path, never that
  of a file dragged earlier, and a drop that can't be read beeps instead of doing nothing. Files dropped into the
  Files browser are read the same way.

### 0.4.631 (19 November 2026)
- **The Mac's orb dock shows every window in it after a relaunch.** With several windows put back into the dock at
  once, it could stay the size of the first few, the rest out of sight, and a drag to give it room sprang back to
  them until another window docked. It now fits every window put back in it, and comes back at the length you last
  dragged it to, or shorter when fewer orbs need it. Dragging its edge takes effect at once, even while the dock is
  still growing, and only your own drag changes the length it keeps.

### 0.4.626 (19 November 2026)
- **Workgroups are edited in their panel, with no sheet.** Select a Workgroup and change it where it is shown: its
  name, color, how it opens, its tabs (each in its own sheet, from the plus button or the pencil beside the list), its databases and
  desktops, and its look. Every change is saved as you make it, on all your devices, and ⌘Z undoes it on a Mac. The
  plus button, **Duplicate** and a window's **Save Workspace as Workgroup…** make the Workgroup at once and show it
  there, ready to name.

### 0.4.624 (19 November 2026)
- **Get Info for a terminal.** Right-click a tab in a Mac window's sidebar and choose **Get Info…**. Beside the tab,
  it shows each terminal's tmux session, with a button to copy its name. It also shows the machine, when the session
  was started, the folder, what is running there, and whether the session is open somewhere else too. **Copy tmux
  Session Name** sits in the same menu. On iPhone, iPad and Vision Pro, the same two items are in each terminal's tab
  menu.

### 0.4.623 (19 November 2026)
- **Mac release, 19 November 2026.**
- **When terminals don't come back, the app says why.** On the Mac, when the app opens and leaves tabs closed because
  their tmux sessions have ended, it says how many, and why: the Mac restarted at a given time (from when it last
  started), tmux was restarted (from when tmux started), tmux isn't running, or the sessions were ended. It also names
  the Workgroups to open to start them again. On iPhone, iPad and Vision Pro, **Active** says the same under the
  machine when terminals close because their sessions there have ended, until you dismiss it.

### 0.4.622 (19 November 2026)
- **Mac release, 19 November 2026.**
- **After the Mac restarts, its terminals in tmux don't come back empty.** Restarting the Mac ends its tmux sessions
  and everything running in them. Before, each tab came back anyway as an empty shell in your home folder, under its
  old session name, and closing those windows left that many empty sessions running. Now a tab whose session has
  ended doesn't come back, and neither does a window left with no tab. Open a Workgroup to start its terminals again.
- **A terminal only goes back to its own session.** Each terminal remembers when tmux made its session as well as the
  session's name. Reconnecting or relaunching joins that session and never starts a new one in its place. If it has
  ended, the terminal closes, on every device. A new session that has since taken the same name is treated as a
  different session. Before, after a restart, the iPhone's terminals stayed in **Active** with their old names over
  new sessions on the Mac that had taken those names, and opening one joined the wrong session.

### 0.4.621 (16 November 2026)
- **Mac release, 18 November 2026.** Includes the Active updates from 0.4.620 and 0.4.621.
- **Active shows each terminal's coding agent, as its tab does.** A window's row shows the mark of the agent running
  in the terminal it shows, in the agent's colour, pulsing while it works; a session running on a machine shows its
  agent as of Active's last check of that machine, including Claude Code installed with its own installer, which tmux
  names only by its version number. On iPhone, the menu of a window's terminals shows each one's agent too.
- **A bell glows beneath Active's row**, as it does beneath a tab in the Mac's sidebar, rather than turning the icon
  orange, which Claude Code's mark already is. The glow beneath a row is now as faint on iPhone, iPad and Vision Pro
  as on the Mac.
- **A terminal whose tmux session has ended closes** on iPhone, iPad and Vision Pro, as a Mac's tab already does, and
  a window left with no terminal closes with it. Before, each stayed in **Active** as the machine's name, saying "its
  tmux session has ended", one row per terminal, closed one at a time. Active closes a terminal only after a
  complete check confirms its session is gone.
- **Names in Active leave out the spinner** Claude Code turns at the start of its title, which the iPhone drew as a
  green emoji; the agent's mark beside the name says the same.

### 0.4.620 (15 November 2026)
- **Active shows which terminals rang their bell.** A window whose terminal rang its bell where you couldn't see it
  has its symbol in orange in **Active**, as its tab is marked. A terminal kept in tmux keeps its bell on its tmux
  session too, so every device's **Active** marks it: one open on your Mac, and one that rang while your iPhone was
  put away, whose tab is marked once it connects again. It goes once you look at that terminal on any device.
- **Gather windows into one from Active**, on iPhone, iPad and Vision Pro. **Select** now chooses terminal windows
  open on the device as well as sessions running on your machines. **Open 3 Together** moves the chosen windows'
  terminals into the first of them, still running, and opens the running sessions there; **Open 3 as Tabs In** puts
  them all in a window you choose. Before, Select chose only sessions running on the machine, so on an iPhone whose
  terminals were all open it chose nothing.
- **Terminals are named after a relaunch.** On iPhone, iPad and Vision Pro, a terminal waiting to reconnect after the
  app relaunched was named after its machine ("Terminal on alpha") until it connected. It now takes the name its
  tmux session has, from Active's last check of the machine.

### 0.4.619 (13 November 2026)
- **0.4.619 is the Mac's eleventh release** (15 November 2026), through Sparkle; TestFlight build 619 for iPhone,
  iPad and Vision Pro.
- **Every window in the orb dock, if you like.** Settings ▸ Appearance ▸ Orbs ▸ **Show Every Window in the Dock** puts
  every open terminal window's orb in the dock, not only the ones put away, on the Mac and on Vision Pro (with Into
  the Dock). The orbs of windows put away stay at full strength and open windows' are fainter; click or pinch an
  open window's orb to bring it to the front. The dock stays up while it's on, from the moment the app starts. Off
  until you turn it on.
- **Coding agents started with npx get their marks on the Mac.** npm's `npx` runs as a script of its own, so
  `npx @openai/codex` or `npx @anthropic-ai/claude-code` showed no mark; nor did `npm exec`. Now the agent after the
  runner is the one marked, in the Mac's own terminals and in tmux on the Mac. And Homebrew's Codex in tmux, which
  tmux names `codex-aarch64-apple-darwin`, is marked on every device.

### 0.4.618 (13 November 2026)
- **0.4.618 is the Mac's tenth release**, through Sparkle, with 0.4.617 below; TestFlight build 618 for iPhone, iPad
  and Vision Pro.
- **A table tab's Query menu works on the Mac.** Format SQL, Query History and Saved Queries were dimmed on a table
  tab, though its SQL pane runs queries as a SQL document does. Now they format that pane and fill it from your
  history or saved queries. Explain Plan stays a SQL document's. And the menu answers only its own window: with two
  windows on one connection, Run Statement on a table tab ran in both.
- **The schema sidebar works with VoiceOver.** A database or table there is a button to VoiceOver and other
  assistive technology, and activating it shows its statistics, as a click does. Before, VoiceOver read it as text
  and could only open it in a tab.
- **Insert Path goes back to the terminal on the Mac.** After Files types the paths into its terminal, that
  terminal's window comes forward on its tab, with the pane they went into focused, as it does on iPhone, iPad
  and Vision Pro.
- **A database window with nothing to show keeps its size.** One opened with no database in it, such as from a
  window's tab bar, could be made a sliver; it now keeps a database window's size, with its own glass on Vision Pro.

### 0.4.617 (12 November 2026)
- **Claude Code installed through npm gets its mark.** That install's program is `claude.exe`, inside the
  `@anthropic-ai/claude-code` package. When it ran under that name, its terminal showed no mark: not on the tab,
  not in Show All Windows, not as the Coding Agent background. Now the name and the package both mean Claude Code,
  in a Mac's own terminals and in tmux on any machine.

### 0.4.616 (10 November 2026)
- **0.4.616 is the Mac's ninth release**, through Sparkle, with everything since 0.4.612 below; TestFlight build
  616 for iPhone, iPad and Vision Pro.
- **Moving along the line you're typing, as in Apple's Terminal.** ⌥← and ⌥→ move a word, ⌘← and ⌘→ go to the
  start and end of the line, ⌥⌫ and ⌥⌦ delete a word, and ⌘⌫ deletes back to the start of the line. Before,
  ⌥←, ⌥→, ⌥⌫ and ⌘⌫ did nothing and ⌘← and ⌘→ moved a word. ⌥-click on the line puts the cursor there.
  They work the same in a coding agent that asked for the newer keyboard protocol. With a suggestion showing,
  ⌘→ takes all of it.

### 0.4.615 (10 November 2026, Mac)
- **The Dock icon counts the terminals that rang their bell where you can't see them.** The orange glow on a tab
  and the orange tab on an orb are no help when the window is on another desktop or covered. Now the app's icon in
  the Dock counts those terminals, a notification says which ("*bravo* rang its bell"), or both: choose under
  Settings ▸ Connections, **A bell rung out of sight**; the count is the default. Both go once you look at the
  terminal, and clicking the notification brings it forward.
- **The app asks for notifications once, as it starts.** macOS draws a Dock badge only for an app allowed
  notifications with badges, so the count needs it too. After that the choice is in System Settings ▸ Notifications.

### 0.4.614 (10 November 2026)
- **A machine that is asleep or away is found out once, not once per terminal.** With dozens of terminals kept in
  tmux on a laptop that went into a bag, every one of them on iPhone, iPad and Vision Pro waited out a 30-second
  connect of its own, one after another: a window of thirty took a quarter of an hour to give up. Now:
  - The app waits 15 seconds for a machine to answer, not 30.
  - Terminals waiting for their turn to sign in take the answer the first ones got.
  - A window's terminals stop dialling a machine once one of them finds it not answering.
  - The terminal says "*name* didn't answer. It may be asleep, or off the network." When auto-reconnect gives
    up, it keeps that reason rather than only "Reconnect failed after 5 attempts".
  - Active no longer shows a session on such a machine as **Detached**, as if it could be reattached, from what it
    knew before: it says it couldn't check, and why.
  - The **Connection Error** banners that repeated the panel's words at every try are gone.
- **Tailscale off, said at once.** A machine at a Tailscale address (100.64.0.0/10, fd7a:115c:a1e0::/48, or a
  .ts.net name) can't be reached while Tailscale is off on this device. Before, the connection simply timed out.
  Now terminals, remote desktops and databases reached directly say **Tailscale Is Off**, "*name* is on your tailnet,
  and Tailscale is off on this iPhone. Turn it on, then try again.", without trying. Auto-reconnect stops there
  too, as no try can reach the machine until Tailscale is on. Nothing needs setting up: it is separate from the
  Tailscale device list. A Tailscale IPv6 address is no longer taken for the local network.

### 0.4.613 (10 November 2026)
- **A terminal that loses its connection says so in the window.** Only the red line under its tab's name said so,
  and the terminal still looked connected. Now its text dims and a panel in the middle says **Connection Lost**
  and why (**Couldn't Connect** for one that never connected), with **Reconnect** and **Close Terminal**. While
  auto-reconnect works it shows each try, up to five, and **Cancel Reconnect**. The dimmed text stays there to
  read, scroll and copy. On the Mac and iPhone the panel takes the terminal theme's light or dark; on Vision Pro
  it is the system's glass.
- **Close Terminal closes a disconnected terminal on the Mac.** From the tools menu it disconnected instead, and
  the pane stayed, saying the session had ended. It now closes the pane, and the tab with its last.

### 0.4.612 (9 November 2026)
- **0.4.612 is the Mac's eighth release**, through Sparkle, with everything since 0.4.603 below; TestFlight build
  612 for iPhone, iPad and Vision Pro.
- **Every SSH terminal has its folder button.** Open Folder Here showed only on terminals kept in tmux: it
  took the folder a shell reports in a form no shell uses, and bash on most Linux servers reports none at all. It
  is there on every SSH terminal now, and opens the folder the shell reports, or else the one its prompt names in
  the title (as Ubuntu's, Debian's, Fedora's and Arch's do), even while a program such as Codex has the title.
  A shell that names no folder opens Files at home.

### 0.4.611 (8 November 2026)
- **Scrolling a busy terminal stays where you leave it, on iPhone, iPad and Vision Pro.** In a terminal printing all
  the time, such as one with a coding agent at work, a flick's coast was undone by the next output: the view jumped
  back to where your finger or hand let go, so the latest lines were out of reach unless you dragged the whole way.

### 0.4.610 (8 November 2026)
- **A paste is text, never keys.** Control characters are left out of everything you paste or drop into a
  terminal, as xterm does: only tab, newline and return go through. Text copied from a web page could hide the
  sequence that ends a paste, and whatever followed it then ran as if typed; a hidden Ctrl-O in a single line
  could run it in bash without the paste review.
- **Closed terminals free their memory on iPhone, iPad and Vision Pro.** Each terminal you closed had kept its
  screen and its whole scrollback until the app quit.
- **Dropped files with unusual names.** A file whose name holds an invisible formatting character, such as a
  right-to-left mark, is typed so the shell reads back its real name.

### 0.4.609 (7 November 2026)
- **Typed paths complete.** `cd ~/Software/gl` offers the folders in `~/Software` that start with `gl` as you type,
  and so do full paths (`/usr/lo…`) and paths from the folder you're in (`src/li…`). After `cd` only folders are
  offered, each with its slash, so the next level follows at once; other commands are offered files too. In a
  terminal on a server the names come over its SFTP connection. A hidden name waits until its dot is typed, as in
  zsh, so `cd ` no longer offers `.git/` first.

### 0.4.608 (7 November 2026)
- **Suggestions in a Mac tab in tmux.** A local tab in tmux offers suggestions as a tab outside tmux does: the shell
  integration reaches a new tmux session (tmux 3.2 or later), and the app tells the shell's own prompt from a program
  running in the pane, so nothing is offered over that program's input.
- **The programs on the machine.** A command's first word, and the word after `|`, `;`, `&&`, `sudo` and the like, is
  completed from the programs in the machine's usual program folders and the shell's own commands. A tool the app
  knows comes before the rest, and a command you've run comes before both. **Settings** ▸ **Suggestions** ▸
  **Programs on the machine** turns it off.

### 0.4.607 (6 November 2026)
- **Type-ahead in terminals.** At a shell prompt the terminal offers the rest of the command: grey text after the
  cursor on the Mac (→ at the end of the line takes it all, ⌥→ one word); up to three chips above the keyboard bar on
  iPhone and iPad, and in an ornament on Vision Pro, a tap typing the rest. Suggestions come from what you've run on
  that machine, your snippets, the folder you're in (branches, package scripts, make and just targets, file names) and
  common tools' commands and options. Nothing is offered in a full-screen program such as vim or less, at a password
  prompt, or when the line can't be read with confidence, and a command carrying a password or token is never kept.
  **Settings** ▸ **Suggestions** turns each source on or off, forgets a machine's history, imports a server's shell
  history, and installs or removes the shell integration on your machines. When zsh-autosuggestions or fish draws
  its own grey text, the app's stands aside. The chips were checked in the iPhone and Vision Pro simulators.
- **Resizing a tab in tmux no longer fills it with copies of the prompt.** zsh redraws its prompt by clearing the
  screen, and tmux kept each cleared screen in the history, where a growing window brought the copies back down.
- **Scale Text works in a Mac tab in tmux.** It did nothing there.
- **⌘V pastes a picture into a Mac terminal**, as dropping it does: a screenshot or a copied image is saved to the
  drop folder (on the server, for an SSH terminal) and its path typed. It pasted nothing. Text copied beside a
  picture still pastes as text.

### 0.4.605 and 0.4.606 (5 November 2026)
- **Vision Pro draws terminals with Metal, sharp at the headset's scale.** SwiftTerm drew at one pixel a point on
  visionOS. The app now carries its own copy of SwiftTerm 1.20.0 with that fixed (each change listed in
  `Packages/SwiftTerm/PATCHES.md`), and Metal drawing is the default on Vision Pro. Checked in the Vision Pro
  simulator.

### 0.4.604 (5 November 2026)
- **A machine is the name you gave it.** Two machines at one address, such as two sites on one server, stay two
  machines. They were folded into one on every device, the newer one's terminals and files moved onto the other and
  the newer one deleted.

### 0.4.603 (5 November 2026)
- **0.4.603 is the Mac's seventh release**, through Sparkle, with everything since 0.4.589 below; TestFlight build
  603 for iPhone, iPad and Vision Pro.
- **The dock keeps the length you give it**, on Vision Pro and the Mac. It scrolled past a longest of its own (about
  six orbs in a row on Vision Pro, seven on the Mac), and a hand's resize sprang back. Now resize it longer to show one
  more orb, or shorter to show fewer: when you let go it keeps that length as its longest, to the nearest whole orb,
  and goes back to one orb thick. It still fits its orbs within it, shorter with fewer, scrolling past it with more. A
  row and a column each keep their own.
- **On Vision Pro, Settings ▸ Terminal ▸ On-Screen Keyboard**: **Automatic**, as before, or **Only When Asked**, where
  the system keyboard no longer comes up under a terminal you pinch, connected keyboard or not, until **Keys** >
  **Show Keyboard**; **Hide Keyboard** puts it away. The headset hadn't reported a connected keyboard, so the whole
  keyboard came up under every terminal.

### 0.4.602 (5 November 2026, Vision Pro)
- **The orbs' glass is whole again on Vision Pro.** In 0.4.601 each orb's glass took the drop's shape, and on the
  headset it broke into white shards after a scroll of the dock, on every orb, in a row or a column. The glass is the
  system's own circle again; the whole orb squashes and stretches as it lands and as the wave passes, and the ripples
  stay in its picture. The Mac, where the glass held, keeps the drop's shape.

### 0.4.601 (5 November 2026)
- **The orbs are drops of liquid**, on Vision Pro and the Mac. A window landing in the dock squashes as it lands and
  wobbles like jelly until it settles, and the orbs beside it feel it in turn, a wave of wobble along the row or
  column that is smaller in each orb further on; one leaving does the same as the gap closes. The others slide over
  with a spring. On the Mac the dock's glass stretches a little past its new size and springs back. The wobble is a
  drop's own: an oval, three lobes, four, each ringing faster and dying sooner than the last, the drop keeping its
  size. On the Mac, Apple's glass takes the drop's shape, so it goes on bending what lies behind it as it wobbles.
- **A busy orb has drops falling into it** where its window asks for activity to show: rings of ripples spread across
  its picture, bending it as water does, with light catching the rings; on the Mac the rim trembles as each reaches it.
  This replaces the white ring that went out from the orb. Drawn by a Metal shader, and only while something moves.
  With **Reduce Motion** or **Low Power Mode** on, the orbs stay round and a busy orb's rim glows instead.

### 0.4.600 (5 November 2026)
- **The orb dock is a row or a column**, on Vision Pro and the Mac: **Settings** ▸ **Appearance** ▸ **Orbs** ▸
  **Dock**, **Horizontal** or **Vertical**. It grows and shrinks along it as windows come and go, and scrolls past
  about six orbs in a row (seven on the Mac) or four in a column (the screen's height on the Mac), with arrows at the
  ends. A window brought back from the dock and docked again goes back into the same row; it could land on a new one,
  as the dock kept a size it had been given and wrapped its orbs into it. Resized by hand, the dock goes back to
  fitting its orbs; **Fit Dock to Its Orbs** is gone. A vertical dock sends windows back beside it, as a tall one did.
- **Focus Mode is the app's on Vision Pro.** It stays open as windows go into the dock and come back (it closed as a
  terminal's view went away), and it closes by itself once the last terminal closes. Its environment is one for the
  app: the moon's menu sets **Settings** ▸ **Terminal** ▸ **Focus Mode**'s, and **This Window** no longer has its own.

### 0.4.599 (5 November 2026)
- **No mini keyboard on Vision Pro while a keyboard is connected.** With a Magic Keyboard (or any) connected, a
  terminal or a remote desktop takes your typing without visionOS's small on-screen keyboard floating by the window.
  For dictation or emoji, **Keys** > **Show Keyboard** in a terminal brings it back until **Hide Keyboard**; in a
  remote desktop, **Keys** > **Type Text…**. With no keyboard connected, the on-screen keyboard comes up as before.
  Seen in the Vision Pro simulator; typing with a Magic Keyboard is still to be tried on the headset.

### 0.4.598 (5 November 2026)
- **Files on Vision Pro keeps your size.** A Files window opens at the size you last left one at, on that Vision Pro;
  until you resize one, at 960 points wide (1,100 was a little too wide), still enough for every column and the names.
- **The moon offers Fine Position whenever Focus Mode is open.** Focus Mode is one for the app, but each terminal in
  a window kept its own note of whether it had opened it: on another terminal of the window, or another window, the
  moon read closed, its menu had no **Fine Position…**, and a pinch tried to open Focus Mode again. Every moon now
  follows Focus Mode itself: filled while it is open, **Fine Position…** in its menu, a pinch closes it.

### 0.4.597 (5 November 2026)
- **Files on Vision Pro shows the names.** The window opens wider (1,100 points instead of 700), where every file's
  name, size, date and permissions fit beside its buttons; at 700 the names were cut to "…". Made narrower, a row gives
  way to keep the name readable: **Permissions** goes first, then **Edit**, **Get Info** and **Download** fold into
  one ⋯ menu, then the date. Long names are shortened in the middle, keeping the extension. Folders' sizes and dates
  now line up with the files'. Checked in the Vision Pro simulator at both widths.

### 0.4.596 (3 November 2026)
- **The Editor with a keyboard on iPad, iPhone and Vision Pro:** **Find and Replace…** (⌥⌘F), **Find Next** (⌘G),
  **Find Previous** (⇧⌘G), **Use Selection for Find** (⌘E), **Jump to Selection** (⌘J), **Go to Line** (⌥⌘L) and the
  text size keys (⌘+, ⌘−, ⌘0), as the Mac's menus have them. Checked with key presses on the iPad simulator; on
  Vision Pro ⌘Z and ⇧⌘Z were checked the same way, and the other keys are still to be tried on the headset.
- **Transformations off the Mac:** select text and open its menu for **Make Upper Case**, **Make Lower Case** and
  **Capitalize**, each undone on its own (**Undo Change Case**); on the Mac, Edit ▸ Transformations now undoes the same.
- **Settings ▸ Editor ▸ Spelling and Substitutions**, on every device: check spelling while typing, correct
  automatically, smart quotes, smart dashes, smart copy/paste (and on the Mac grammar, links, data detectors and text
  replacement). Off until turned on; never in a database's SQL editor.

### 0.4.595 (3 November 2026)
- **The Editor's Edit menu on the Mac is TextEdit's.** Edit ▸ Find adds **Find and Replace…** (⌥⌘F), **Use
  Selection for Find** (⌘E) and **Jump to Selection** (⌘J), and the menu adds **Paste and Match Style** (⌥⇧⌘V),
  **Spelling and Grammar**, **Substitutions**, **Transformations** (Make Upper Case, Make Lower Case, Capitalize) and
  **Speech**. Spelling and substitutions stay off until you turn them on, apply to every Editor window, and never to
  a database's SQL editor.
- **Replace in the find bar** replaces the selected match and moves to the next, beside **All**; each undoes on its own
  (**Undo Replace**).

### 0.4.594 (3 November 2026)
- **Undo and redo in the Editor.** **Edit ▸ Undo** (⌘Z) and **Redo** (⇧⌘Z) were grey and did nothing in the
  Editor on the Mac, and on iPad, iPhone and Vision Pro neither ⌘Z nor the system's undo did anything. Now each takes
  back or brings back the last change, and the menu names it, as TextEdit does: **Undo Typing**, **Undo Paste**,
  **Undo Cut**. On iPad, iPhone and Vision Pro the system's own ways to undo (the keyboard's undo and redo buttons, the
  three-finger swipe, shaking iPhone) now reach the same undo; checked in tests on the simulator, not yet on a device.
  A cut now undoes on its own, rather than with the deletions beside it.

### 0.4.593 (3 November 2026)
- **A terminal that rings its bell while you're not looking at it stays marked in orange until you go to it**, on
  every device. A tab in an open window glows orange beneath its row; a window in the orb dock, or shrunk into its
  orb, turns that tab's icon orange (a window with one terminal gets an orange rim); **Show All Windows**, **Grid**
  and **Terminal Overview** glow beneath its picture, and **Carousel** lights its picture's edge. On iPhone the name
  at the top glows and the terminal shows a bell in the menu; on iPad its tab's symbol becomes an orange bell. A bell
  in the terminal in front leaves nothing behind, and the mark shows whether or not the bell plays a sound.

### 0.4.592 (3 November 2026, Vision Pro)
- **Vision Pro: a changed line is asked to be repainted where the terminal draws it, also when the terminal has fewer
  rows than its window** (a terminal kept in tmux and open on another device too, shown at that device's size).
  Before, the request named rows above it. Nothing changes on screen: the headset redraws the whole terminal for
  each request. Typing in a restored terminal that stays out of sight until the window is resized is not explained
  by this and is still open; the headset's diagnostics now record whether each terminal drew, to catch it next time.

### 0.4.591 (3 November 2026)
- **iPhone Duo stood like a small laptop: the remote desktop has the top half's full width.** It runs from just
  below the screen's rounded corners down to the fold, so they no longer cut off its menu bar or a window's close
  button. There is no status bar; the back button, the desktop's name, **Settings**, **Clipboard** and ⚡ are small
  glass controls in the band above it, kept as far from the corners as the system asks. A desktop that can change
  its size (Windows, most Linux desktops) is resized to fill the space; a Mac's screen keeps its shape.

### 0.4.590 (3 November 2026)
- **A window's overview and its carousel on iPhone, iPad and Vision Pro** (D99), as on the Mac. **Terminal View**
  chooses **Tabs**, **Grid** or **Carousel**: on iPhone and iPad at the top left, beside the back button; on Vision
  Pro in the window's bar, where it was. **Grid** draws the terminals as All Windows does — a picture of each, its
  coding agent's mark, its name and where it is — under the window's name, with a field to find one by name or
  folder, and the arrow keys, Return and Esc with a keyboard. **Carousel** is the Mac's album view; on Vision Pro it
  stands in real depth, the front out of the window toward you and the rest turned on either side, out into the room.
  Grid or Carousel is kept for the device. Off the Mac a terminal draws only while on screen, so the others show
  their last picture, and one not opened yet its symbol.
- **iPhone: the name at the top no longer runs under the buttons.** A long one, such as a coding agent's, now ends in
  "…" between the two sides.
- **Mermaid 12.3.0** draws diagrams (12.2.0 before), taken by the build as every build does; its packages' licences
  are in Acknowledgements.

### 0.4.589 (2 November 2026, Mac)
- **0.4.589 is the Mac's sixth release**, through Sparkle. iPhone, iPad and Vision Pro stay at TestFlight build 574.
- **The orb dock's drops behave again**: pointing at an orb no longer makes its drops shrink to a speck and grow back,
  the count on Connections shows again (it was hidden under the glass, a dark crescent below the circle), and a dot
  grows in place when you point at it.
- **The dock grows without a stumble**: Connections stays put and no "more below" arrow flashes while the dock widens
  for an orb that came; for a moment its orbs had wrapped into a column.

### 0.4.588 (2 November 2026, Mac)
- **The orb dock is Apple's Liquid Glass**: the dock is a slab of Apple's clear glass, its orbs and their dots are
  drops of the same glass instead of grey discs, and Connections is the app's icon floating in a drop instead of on a
  white circle. The dock's Glass, Material and Opacity still set it: Material Light to Heavy is the clear glass,
  dimmed a little more behind it as it gets heavier, and Max the frostier glass. macOS draws Liquid Glass clear only
  in the window you are working in and frosts it in every other, so the dock looks frosted while you work elsewhere.
- **Dots bud out of their orb** as it lands in the dock.
- **Smoother motion**: the dock grows and shrinks alongside its orbs' own animations; it held them still until it
  had finished. A coding agent's mark breathes as a smooth animation instead of being redrawn 30 times a second.

### 0.4.587 (2 November 2026, Mac)
- **The carousel's front tab is larger**: the row grows into the window, keeping room for the neighbours' outer
  edges and letting the reflection fade out behind the name. It had kept little more than half the height it was
  given, about a third of a window.

### 0.4.586 (2 November 2026, Mac)
- **The carousel's side tabs face the middle**, as Apple's album view turns its covers: each outer edge comes toward
  you and each inner edge goes back. They had faced out.

### 0.4.585 (2 November 2026, Mac)
- **The carousel's front tab stands clear of its neighbours.** The first tab either side tucked under it, and
  through a glass terminal showed as dark bands down its edges; now each starts just past the front's edge.

### 0.4.584 (2 November 2026, Mac)
- **The carousel is back on the Mac, as an album view** (D97). In a window's Terminal Overview, **Carousel** beside
  **Grid** puts one tab in front, large, with the rest turned toward it and stacked close on either side, each
  reflected on the floor, its name below. Its tiles are Show All Windows' — the live picture, the coding agent's
  mark, the wave while it prints. A trackpad swipe moves the row with your fingers, momentum and all; a drag, the
  scroll wheel or the arrow keys step it; a click on a tab beside the front brings it forward; Return or a click on
  the front opens it. Each tab travels through the middle as the row flows. With Auto-focus on activity, the front
  holds for three seconds before the next tab printing comes forward. Reduce Motion slides the row without turning.

### 0.4.583 (2 November 2026)
- **A terminal window's overview looks like Show All Windows** (D96), inside the window, with this window's tabs:
  a live tile per tab with its coding agent's mark, a wave while it prints, its name and folder on hover or
  selection; type to find, the arrow keys, Return to open, Esc or a click beside the tabs to go back. All tabs or
  This workgroup, and Auto-focus on activity, stay: with its controls fading after a few idle seconds, it can stand
  as a live wall. Blur previews softens it too. The card-size slider and the cards of sessions open elsewhere are
  gone: Show All Windows has everything.
- **No more carousel**, on the Mac or Vision Pro. The Mac's Terminal Carousel (⌥⇧⌘G) is gone, and Terminal Grid is
  **Terminal Overview** on ⌥⌘G; Vision Pro's Terminal View menu has Tabs, Grid and Orb. A Workgroup saved to open in
  the carousel opens in the grid.
- **⌫ takes back a letter** of what you typed in Show All Windows, as it now does in a window's overview: it did
  nothing.

### 0.4.582 (2 November 2026, Mac)
- **The Mac's orb dock springs back to show every orb** when you let go of a resize: as wide as you made it, and
  exactly as tall as its rows, however tall or short you dragged it. Dragged taller than its orbs, it used to stay
  that way, empty below them; made shorter, it hid rows to scroll to. Only a dock taller than the screen scrolls now.

### 0.4.581 (2 November 2026)
- **The Mac's orb dock grows from Connections**, which stays where you put it: orbs reach further to its right, a
  taller row grows evenly above and below it, a second row goes below, and the dock shrinks back to it as orbs go.
  It used to keep the middle of its bottom edge, so Connections slid left with every orb.
- **No dark crescents in a window's corners.** The frost was always rounded at 24 points, whatever the window's
  own corners, so a window rounded more tightly, such as the Mac's orb dock, showed its paint bare in each corner
  as a dark edge. The frost now takes the window's own shape.
- **The Mac's orb dock no longer stacks its orbs under a scroll bar** with a mouse attached: the Mac showed the
  dock's hidden scroller anyway, and it took the orbs' width as the dock grew.
### 0.4.580 (2 November 2026)
- **Shrink to Orb is a circle**, the orb's own glyph, everywhere a window becomes one: on the Mac in every
  window's toolbar, and on Vision Pro in the bars of desktops, databases and editors, as a terminal's view menu
  already had it. The two arrows were also the sign for Active's Take Over.
### 0.4.579 (2 November 2026, Mac)
- **The Mac's orb dock is only as big as its orbs**, the same distance from them on every side, with no bar under
  them: drag any empty part of it to move it. Pointing at an orb names it just above the dock, as the Mac's Dock
  names its icons (beside the dock when it stands taller than wide), so every name, Connections' too, is on one line.
### 0.4.578 (2 November 2026)
- **The Mac dock's Connections orb is Vision Pro's**: the app's icon on a white circle, ⚡ and Active's count on its
  rim, its middle level with the other orbs'. The band across the dock's top is gone: the dock painted a title
  bar's material it has no title for.
### 0.4.577 (2 November 2026)
- **The orb dock on the Mac** (D95), as on Vision Pro: **Shrink to Orb**, in every window's toolbar beside Show All
  Windows, puts the window in a dock of glass orbs that floats over your windows, its sessions still running. Each
  terminal window's orb shows the tab in front, with its tabs as dots around it, each with its coding agent in its
  colour; databases, desktops and editors gather on their machine's orb; Connections is first, with Active's count.
  Click an orb to bring its window back, a dot for that tab; drag an orb onto another to move it; resize the dock to
  make it a row or a column. Unlike Vision Pro, the window is only hidden, so nothing reconnects when it comes back.
  Settings ▸ Appearance ▸ Orbs: the dock above this app's windows, or above all windows, and its own Opacity and Glass.
  ⌘M still minimizes to the Mac's Dock.
### 0.4.576 (1 November 2026)
- **Vision Pro: a window's terminals come back when it is shown.** A terminal that was down stayed "Disconnected" when
  its window was opened, brought out of the dock or grown back from its orb: one whose connection was lost while the
  app was away, one whose five tries ran out, or one that didn't connect after a relaunch. Each now connects again as
  its window is shown, and when you come back to the app; one you disconnected yourself stays as it is. A terminal
  whose shell ended while its window was in the dock closes as the window opens, instead of staying behind with no
  way back. Choosing a relaunched window's terminal in Active or the dock reconnects it too.
- **A terminal that can't connect as it is shown says why** (every device), instead of only "Disconnected".
- **Vision Pro's diagnostics file records each terminal's connection** — connected, lost, retrying, given up, ended,
  disconnected by hand — with no names, addresses or text, so the next "why is it disconnected?" has an answer.
### 0.4.575 (1 November 2026)
- **0.4.575 is the Mac's fifth release**, through Sparkle. iPhone, iPad and Vision Pro stay at TestFlight build 574.
- **New Glass Power Tools Tab Here is a Finder Quick Action too** (Mac), beside Window Here: right-click a folder
  and it is under Quick Actions, and in the Finder's preview pane. If either is missing, turn it on in Quick Actions ▸
  Customize….
### 0.4.574 (1 November 2026)
- **Databases and remote desktops in Workgroups.** A Workgroup can now open databases and remote desktops from
  your library with its terminals, or on their own. Add them in the Workgroup's editor under Databases and
  Desktops; each opens as Connect opens it, and one already open comes forward instead of connecting again.
- **Favorites name a service by its machine** when its name says nothing more ("Database on alpha" is shown as
  alpha, Database).
- **The iPhone Duo:** a card chosen in Show All Windows, held like a book, opens on the page you are using, and a
  card's menu has Show on the Other Page. Stood like a laptop, a remote desktop could freeze the app as it opened;
  it no longer does.
- **Any short window:** a terminal moves Tools to its top bar when there is no height to spare, on any device, not
  only an iPhone on its side; a database's Disconnect and window settings follow whether it opened in a window.
### 0.4.573 (31 October 2026)
- **A remote desktop on the iPhone Duo, stood like a laptop: a keyboard and a trackpad at once.** Below the fold, the
  desktop's own keyboard sends each key as the remote computer's keyboard would, so shortcuts work: ctrl, alt and win
  (ctrl, opt and ⌘ on a Mac) held for the next key, fn for F1–F12 and Home, End, Page Up and Page Down, and Delete and
  the arrows repeating while held. Under it, three shortcut buttons (Copy, Undo and Select All to start; touch and
  hold one, then type the keys you want), Escape, and the trackpad. The iPhone's keyboard, for text and dictation, is
  the switch in the strip.
- **Use Both Pages and Swap Pages,** held like a book. Three dots above each page: Use Both Pages spreads one page
  across the screen for a session on its own — a remote desktop across both halves, a terminal twice as wide, a list
  beside its details — with the other page waiting underneath; Swap Pages trades their sides.
### 0.4.572 (31 October 2026)
- **The iPhone Duo, held like a book: two pages.** Held like a book, or open flat on its side, the inner display
  shows two pages, one each side of the fold, and each page is the phone as it is: a library, and whatever it
  opens, with its own back button. A terminal on the left and a database on the right, or any two.
  - What you open goes to the page you last touched. **Connect on the Other Page** (a machine's menu), **On the
    Other Page** (Connect's menu) and **Show on the Other Page** (a session's menu in Active) open it beside you.
  - A session is on one page at a time: chosen on the other page, it moves there, and the page it left goes back
    to its library.
  - A remote desktop and the editor open inside their page, as a terminal and a database do. Folded, the page
    you were using fills the screen, and it is still there, as it was, when you unfold.
- **A terminal on one side of the fold is that side's width.** Its text ran past both edges.
### 0.4.571 (31 October 2026)
- **The iPhone Duo, stood like a laptop.** Each tool keeps its work above the fold and puts a deck below it: a
  strip of keys just under the fold, then the keyboard or the tool's own panel, with a switch between them. A fresh
  fold brings the keyboard up once; put away, it stays away, and unfolding puts it back as it was.
  - **Remote desktop:** the remote screen above the fold, sized to it, and a **trackpad** below, which the fold
    brings up: one finger moves the pointer, a tap clicks, tap and drag drags, two fingers scroll or tap for a right
    click, and a click is felt. The strip has Keys and the arrow pad.
  - **Terminal:** the terminal above, Tools, the arrow pad and Keys in the strip, and with the keyboard away the
    window's **tabs as live pictures** below. With two tabs the other fills the panel, so a log stays in sight.
  - **Editor:** the code above; Tab, brackets and quotes, the arrows, Undo, Redo and Find in the strip; the file's
    preview below. A fold closes the project's files, which covered the strip.
  - **Database:** the query and its results above; Run, Explain and SQL's keys in the strip; the selected row,
    in the record editor, below.
- **A remote desktop's keyboard has no suggestions row,** as a terminal's has none.
- **Settings on Vision Pro lists its pages down the window's left side**, as the system's Settings does.
  Its tabs had room for only as many pages as the window was tall, and left Editor and About out.
- **A terminal tab can always be closed.** On Vision Pro, iPad and iPhone a tab's own menu has **Close Tab**,
  and a terminal whose connection has ended offers **Close Terminal** in its tools menu, where Detach was
  greyed out. A disconnected tab had no way to go.
### 0.4.549 – 0.4.569 (28 – 31 October 2026)
- **0.4.569 is the Mac's fourth release**, through Sparkle. Build 569 is also the first TestFlight build
  for testers outside the team, waiting for Apple's Beta App Review.
- **Git, end to end.** The Changes tab became **Source Control**: Changes, History, Branches, Stashes
  and Tags, on a Mac and, for a project on a server, on iPhone, iPad and Vision Pro too.
  - **A diff viewer.** Unified or side by side (unified when the window is narrow), the words that
    changed inside a line highlighted, 3 or 10 lines around each change or the whole file, and
    whitespace ignored when you ask.
  - **Stage a hunk, or single lines.** Each hunk has Stage, Unstage and Discard; choose line numbers
    to act on those lines only. What is staged is listed apart from what isn't. Discard a file's
    changes, or all of them (each asks first), and Amend the last commit.
  - **History** with the lines of its branches and merges, the branches and tags at each commit, and
    each commit's message and changes; from a commit, a branch or tag, check out, cherry-pick,
    revert, reset (soft, mixed or hard), copy, or open it on GitHub.
  - **Branches**, here and on each remote: switch, track a remote's branch, merge, rebase, make,
    rename, push, delete (asking again for one whose commits would be lost), open on GitHub, and begin
    a pull request. **Stashes** with their changes (apply, pop, drop), and **Tags** (make, push,
    delete).
  - **Merges and rebases that stop.** A bar says what is under way, with Continue, Skip and Abort, and
    a resolver puts each conflict's two sides beside each other: ours, theirs, or both.
  - **Blame** and a file's **History**, from the file list or the Mac's new Git menu, which also has
    each part of Source Control, Pull, Push, Fetch, New Branch… and Stash Changes….
  - **Clone**: File ▸ Clone Repository… on a Mac, or Clone Repository Here… on any folder in a
    project, on this Mac or on a server.
  - Open files a checkout, a merge, a stash or a discard changed are read again; one with unsaved
    edits keeps them, and saving it asks which version to keep.
  - Change marks beside the lines stay, in a narrow strip, with line numbers turned off.
  - Diffs follow Wrap Long Lines, and Show Only Changed Files narrows a project's files. The file tree
    strikes through deleted files and marks conflicted, staged and ignored ones, and says where a
    renamed file came from. Git 2.16 or later is needed.
- **Workgroups across Macs (0.4.567).** A workgroup's local terminals record their Mac. Every other
  device, another Mac too, opens them there over SSH on their own tmux sessions, made again in their
  folder only if they ended. An SSH terminal to a Mac's own record opens on that Mac as a local tab.
- **Logs and paths.** A log file's path leads its menu with **Watch Log File**, which follows it in a
  new tab. A log on the Mac previews its end and keeps up as it grows. **Open in Preview** on the Mac
  opens a picture or a PDF a terminal names, and a path's closing punctuation is left off.
- **The Mac's terminal toolbar (0.4.555).** One ⚡ for Active takes the place of the globe and the
  panes' server racks; Split Right and Split Down are in each pane's gear menu. Open Folder in Editor
  works from a terminal window.
- **Faster terminals.** Only the rows that changed are drawn again, and the Terminal Themes folder is
  read away from the main thread (0.4.550): on Vision Pro, keystrokes had been waiting half a second.
- **Editor windows as pictures** in Show All Windows and the switcher, sidebar and all.
- **SSH key records kept across devices (0.4.568).** A change to the keys on one device writes and
  deletes only its own records; it had been removing records another device made.
- **iCloud's footer says what to do:** "Sign in to iCloud to sync" or "Check iCloud to sync", in grey;
  red only for a sync that failed.
- **Vision Pro's diagnostics (0.4.569)** are hidden until you hold the version line in Settings ▸
  About; holding it again hides them.

### 0.4.495 – 0.4.548 (21 – 28 October 2026)
- **0.4.548 is the Mac's third release**, through Sparkle.
- **A Files window opened on an empty folder is painted all over.** On a Mac, a Files window that opened
  on an empty folder, or on one it couldn't reach, drew only its message in the middle, as tall as its
  words, with clear glass above and below where the window should be. It fills the window now.
- **Terminal color schemes.** Bring in macOS Terminal profiles — `.terminal` files, or a folder of
  them, as color-scheme collections come — and choose among them in a terminal's Settings ▸ All
  Terminals ▸ Theme ▸ **Choose…**, where each is drawn small in its own colors: its background, text, a
  highlighted word and its sixteen colors. They're kept in iCloud Drive ▸ Glass Power Tools ▸
  Terminal Themes, so every device has them, and Files and the Finder can add more. This Window can
  use one for one window, and the choice for all terminals syncs. A scheme brings its background,
  text, selection, cursor and sixteen colors, read on every device as Terminal reads them; your font
  stays. Copy to Your Themes makes one an ordinary theme to change. Open With Glass Power Tools on a
  `.terminal` file, AirDrop or Files adds it, and one file on its own becomes the scheme in use. A
  profile's bold-text color is not drawn: the terminal draws bold in the text's color, or bright.
- **Pull, Push and Fetch in the editor.** Changes shows Pull and Push with how many commits each
  would move, and Fetch; a branch the remote doesn't have yet offers **Publish Branch**. The branch
  button at the foot of the file list shows ↑ and ↓ counts, with the same on a right-click or a
  hold. A pull only ever moves the branch forward, and open files it changed are read again unless
  they hold unsaved edits. When git refuses — the remote has moved on, the key or the host isn't set
  up, there's no remote — it says what to do. A project on a server pulls and pushes there.
- **The orb dock on Vision Pro.** With Settings ▸ Appearance ▸ Orbs ▸ Shrink to Orb set to Into the
  Dock, a window shrunk to its orb falls into one dock you can move and resize, beside Connections'
  orb; terminals, databases, desktops and editors keep running while docked. A pinch brings a window
  back where it was. Orbs wrap in rows or stand in a column, names turn to stay clear of their
  neighbours, arrows show more to scroll to, and an orb held can be carried to another place.
- **Focus Mode environments on Vision Pro.** Focus Mode can surround you with a built-in — Night Sky,
  Dusk, Grid, Studio — or your own 3D room or 360° photo, kept in iCloud Drive ▸ Glass Power Tools ▸
  Environments, for every window or one (This Window, or a pinch and hold on the moon). **Open
  Immersed** opens it all the way round. **Try Out** fits a room: what its numbers are in, its size,
  its floor, where you start. Inside, look down and pinch the floor to go there, choosing your facing
  with your hand; pinch the sky to turn. Only the floor is landed on, never a desk's top. **Fine
  Position**, from the moon's menu, steps you 2 cm and turns you 1° at a time and raises or lowers the
  room a centimetre, held to keep going, and keeps your spot as the room's start. A room can bring
  its own life: what moves in it, a clock on the headset's time, a digital clock and date, sounds
  beside it (Room Sound sets how loud), and things that happen now and then.
- **A picture pasted in a terminal goes to the machine.** On iPhone, iPad and Vision Pro a picture
  or a file on the clipboard is copied to the machine and its path typed, as a dropped one is.
- **Vision Pro's terminal windows stay responsive while agents work.** A window was drawn again
  whenever any of its terminals printed, many times a second with a few coding agents at work, and
  its tools menu stopped answering. The front terminal now keeps its place while it prints, and
  the menu is rebuilt only when what it shows changes.
- **Every headset crash since 0.4.508 is fixed.** All seven were a terminal's picture — for All
  Windows' cards, an orb, the dock — drawn while SwiftUI was updating; it's drawn just after now.
- **A menu in the empty space of a Vision Pro terminal sidebar**, held: what the bar's + offers, as a
  Mac sidebar's right-click does.
- **Four more terminal looks.** **Coding Agent** shows the agent each terminal is running, Claude
  Code, Codex, Gemini CLI or another, behind its text in the agent's own colour: a smoke drifts and
  the mark breathes while the agent works; when it stops and waits for you, the mark holds still and
  glows. **Aurora** and **Starfield** move faster while the terminal prints (the stars streak into
  warp); **Blueprint** is a still drafting grid with white-blue text. A glow can take the agent's
  colour too.
- **A Workgroup's look.** Creating or editing a Workgroup now offers Look and Text, as a window's
  own settings do, so every window it opens starts with that look, on every device, iPhone included.
  Before, a Workgroup had a look only when saved from a Mac window that had one.
- **Settings in Tools on iPhone and iPad.** A terminal's Tools menu has Settings as a row of its own;
  it was the last row of the Session menu inside it. Open Folder Here, Connections and New Terminal
  Tab say what they are there; they were bare symbols.
- **Open Folder in Editor from an iPhone terminal** opens the editor over the terminal, and its back
  button returns to the terminal. Before, it did nothing.
- **Join Wrapped Lines leaves code alone.** Lines indented deeper than the text around them, and a
  Mermaid diagram's lines, keep their breaks: a diagram copied from Claude came back with two of its
  statements on one line, because the widest of them looked as if it reached the margin.
- **Mermaid diagrams in terminals.** A diagram a program prints as text, as Claude Code does when it
  can't draw one, gets a button after its first line that shows it drawn over the terminal, on the
  Mac, iPad, iPhone and Vision Pro.
- **A sidebar for Vision Pro's terminal windows.** From the second terminal on, a window lists its
  terminals in a sidebar, as a Mac window does, in its own glass on the window's plane, a few points
  from its left edge: each row with its name and where it is. Showing or hiding it leaves the window's
  size alone, so the terminal doesn't move or change its rows and columns. Pinch and hold a row for its
  menu, or drag it onto another window, onto another row, or into empty space for a window of its own;
  a terminal's name at the top drags the same way. Apple's tab bar, which held the tabs before, showed
  only identical symbols until looked at.
- **A tmux session open on the Mac and the headset follows the one in front.** tmux gives a session one
  size, the size of the device that attached last, and the other device drew the program's lines at its
  own width, broken and run together. Now a terminal takes the session's size when you select its tab,
  come back to its window or type in it, and the program redraws for that device; the other device
  shows the session at that size, with dots in the space past it, as tmux marks it.
- **Quick Look on Vision Pro.** Pinch and hold a path a terminal printed and choose Quick Look: the file,
  copied from the server, shows over the terminal as on the Mac, with Open in Editor and Show in Files.
  With a trackpad or mouse, resting the pointer on a path shows it too (Show previews in Settings ▸
  Terminal and in a window's settings), or Space does under Mouseover + Space.
- **No "host library could not be read" after taking the headset off.** The library is locked with the
  device; a read while it was locked was taken for a build without its shared storage. Now the app reads
  it again as the device unlocks, and says nothing.
- **Show All Windows around you on Vision Pro.** Pinch and hold ⚡ for All Windows; choose Around You,
  or set Settings ▸ Appearance ▸ Show All Windows ▸ Opens to Around You, and the same cards stand in an
  arc around you while other apps step out of the room. In a Window, or a pinch out with both hands,
  steps back. A two-handed pinch on a window is visionOS's resize, so it isn't used to open it.
- **⚡ in Vision Pro's terminal bar.** It takes the place of Connections: a pinch opens Connections on
  Active, and a pinch held shows every window, as ⚡ does in other windows.
- **Vision Pro's terminal bar, tidied.** **Sidebar** shows and hides a window's sidebar; a pinch on
  **Terminal View** shrinks the window to its orb (held, it lists the layouts); Font Size and the AI
  Assistant are in the tools menu. The orb's ring has larger dots, each showing its terminal's agent.
- **Tabs show their coding agent.** On the Mac and Vision Pro, a tab's symbol is the agent running
  in it, in the agent's colour, pulsing while it works; it replaces the wave under a busy Mac tab.
- **A picture's Blur works along the whole slider.** It blurred the picture away within the first tenth
  and changed nothing after; now it softens gradually, to the same full blur at Soft.
- **New terminals from the Mac sidebar.** Right-click the sidebar's empty space for the toolbar's +
  menu: New Terminal, New Basic Terminal, running terminals, and New Terminal on a host.
- **iPhone Duo, half open.** Stood up like a small laptop, the terminal takes the top half and its
  bar sits below the fold, above the keyboard's keys: the keyboard button, Tools with the cursor pad,
  and Keys. Before, the bar sat above the fold and took rows from the terminal. Held like a book,
  the controls keep off the fold.
- **Keys on Vision Pro.** A terminal's bar has a Keys menu: Escape, Tab, Control for the next key,
  the arrows and F1–F12, for when no keyboard is paired. The headset shows apps no keyboard
  accessory, which is where iPhone and iPad keep these.
- **A database that won't connect says why.** When the machine a database is tunnelled through finds
  nothing listening, the message says so at once, and where to enter another address if the
  database runs elsewhere. Any connect that hasn't finished after 30 seconds now stops and says so.
  Before, a MySQL connect through such a tunnel waited for ever and showed nothing.
- **Saved connections changed on another device stay changed.** Saving a terminal, database or
  remote desktop on one device wrote back its copy of every other one of that kind. A copy older
  than an edit made elsewhere went back over it: a database lost the address it is reached at. A
  connection added on another device could be deleted by the next "last connected" stamp, and a
  field from a newer build was dropped. Now a save writes only what was changed on that device,
  and the lists are read again whenever iCloud brings changes while the app is open.
- **A database's Connection Details show where the tunnel goes.** The Endpoint was the machine's
  own address even when the tunnel goes on to a Database address beyond it, so a lost address
  could not be seen there. It now shows the Database address, or "on this machine" when there is
  none, and the Tunnel row names the machine a tunnel goes through instead of always saying
  "this machine".
- **⌘F finds in the editor.** Edit ▸ Find ▸ Find…, Find Next (⌘G) and Find Previous (⇧⌘G) were
  greyed out in an editor window, whose find bar was on ⌥⌘F in the Editor menu. They search the
  document now, and Find puts the cursor in the find field. A match found, and a line gone to,
  is now selected and scrolled to: until now the find bar and Go to Line moved a selection the
  text never showed, on every device.
- **Git in the editor.** A project in a git repository shows its branch at the foot of the file list,
  with how many files differ from the last commit, and the tree marks each changed file (M, A, D, R,
  U for new) and every folder holding one. The branch opens **Changes**: every changed file's lines
  since the last commit in one scroll, numbered old and new, as `git diff HEAD` has them, new files
  whole. A line opens its file there. Changes keeps itself current while it is open, and every
  project's git is asked again when its window comes forward and after a save. On the Mac it is
  Text ▸ Show Changes (⌃⇧G). It runs the git where the folder is: the Mac's own, or the server's over
  the project's SSH connection, so a project on a server shows its changes on an iPhone, iPad or
  Vision Pro too. Folders on an iPhone, iPad or Vision Pro have no git to run.
- **Change marks and committing.** An open file in a git project marks its lines beside the
  numbers: green where lines were added since the last commit, amber where they changed, a red
  wedge where lines were removed. The marks follow what you type, before you save, and clear when
  the change is committed. In **Changes**, each file has a box that stages it for the next commit
  or takes it back out (a dash means part of it is staged), and **Stage All** does every file. Write
  a message above them and choose **Commit** (⌘↩); with nothing staged the button is **Commit
  All** and stages everything listed first. Folders that are repositories of their own are never
  staged. A project below its repository's root asks before committing files staged outside its
  folder, which Changes doesn't list. When git refuses — no name and email set, a hook that
  stopped the commit, another git command holding the repository — Changes says why and what to do.
- **A dropped terminal is listed once in Active.** When a terminal in tmux lost its connection, as an
  iPhone's do while it's put away, Active listed it twice: the terminal, Disconnected, and its
  session again below it, Open elsewhere, where choosing it opened a second terminal on the same
  session. Now the terminal's row stands for the session and says what the machine said of it —
  where it is, whether it's open elsewhere, when it was used — or that it has ended. Choosing it
  reconnects to the session. Swipe it to **Detach** and the session is listed under the machine
  straight away.
- **A remote desktop that ends the session says why.** A server ending a session sends its reason and
  hangs up; when the reason arrived while the app was still drawing the picture before it, it was
  dropped, and the session read as closed normally. The reason is kept now, so "logged on elsewhere"
  or "disconnected by an administrator" is what you're told.
- **tmux on the Mac can be stopped.** A tmux server the app started on the Mac inherited blocked
  signals from the thread that started it, and ignored `kill-server` and the signal the Mac sends
  to end a process. What the app starts on the Mac now gets every signal, as from a Terminal window.
- **Cancel and the time limit stop any SQLite query.** SQLite's interrupt reaches only a statement
  that is running, so a Cancel, or the query time limit, that came while a query was being prepared
  or between its statements was lost, and the query ran on. Both now stop it wherever it is.
- **Reviewing a paste works on an iPhone.** The sheet that asks before a multi-line paste is sent was
  laid out for a Mac's minimum width, wider than the phone: its sides were cut off, with Cancel,
  Paste and Join Wrapped Lines past the edges. It fits the screen now.
- **VoiceOver reads the lines a terminal shows after it changes size.** After a larger text size or
  a rotation, VoiceOver kept the old size's lines until the terminal printed something.
- **A text default with a backslash survives on MySQL.** MySQL reads `\` in a quoted value as an
  escape, so a column default holding a Windows path or a pattern lost or changed its backslashes
  when set from the table's structure. They are doubled for MySQL now; PostgreSQL is unchanged.
- **Holding a sheet over ⚡ is holding the sheet.** On an iPhone, a press held on a sheet such as Add
  Host, at the spot where the library's ⚡ lay underneath, opened All Windows over the sheet. On the
  iPhone Duo's outer display the sheet's title bar lies right there. Only a ⚡ on the screen in front
  answers a hold now.
- **VoiceOver finds a tag field's text box.** On iPhone and iPad VoiceOver outlined a host's tags as
  the text box, and a double tap could land on a tag's remove button instead. The text box is its
  own element again.

### 0.4.492 – 0.4.494 (20 October 2026)
- **0.4.494 is the Mac's second release**, through Sparkle, and TestFlight build 494.
- **Scale Text on the Mac's own terminals**, tmux tabs included. A local tab ignored Scale Text: the
  view that draws it never had the part that keeps the rows and columns. Now the bar's Scale Text and
  ⌘+, ⌘− and ⌘0 work there as on a terminal on another machine.
- **Open Folder in Editor** in a Mac terminal's tools menu, the Mac's own terminals included (before,
  only on other machines'). It opens the project on that machine whose folder is the shell's, or holds
  it; otherwise the folder, in a new Editor window on this Mac or as a project on another machine.
  Vision Pro's pinch and hold on the folder button does the same.
- **A local terminal's tools menu no longer repeats the toolbar**: Connections, AI Assistant, Open
  Folder Here, Focus Mode and Scale Text are the buttons beside it.
- **Not signed in to iCloud says so.** A Mac without an Apple Account showed "iCloud sync failed" and
  CloudKit's own words; the library now says iCloud is unavailable and to sign in.

### 0.4.481 – 0.4.491 (19 – 20 October 2026)
- **0.4.491 is the first Mac release.** The same build went to TestFlight for iPhone, iPad and
  Vision Pro.
- **Your Library counts time in use.** It counted one connection per Connect, however long the
  session stayed open, so days of work in tmux showed as one. Now each minute with typing or output
  counts for its machine and kind of service, a Mac's local terminals included. The overview opens on
  Time in Use (hours per day, and the machines you use most by time), with Connections beside it.
  Minutes are counted from 0.4.490.
- **A Mac knows its own record in the library.** When a machine in the library is this Mac (its SSH
  host key is the Mac's own, or you say so in its editor), its Terminal opens a local shell instead of
  SSH to itself, its databases are the Mac's, Active lists its sessions once, and Screen Sharing to
  itself isn't offered.
- **Terminal looks** (Mac, iPad and Vision Pro; looked at on the Mac so far): backgrounds (a picture, which can be blurred, pixelated and toned to the theme;
  Digital Rain; Synthwave; a Phosphor Screen), text palettes (green, amber and digital-green phosphor,
  Vaporwave), a glow, and Start From looks that set them together. A picture's bright patches are
  held down so text stays legible, and motion stops under Reduce Motion, in Low Power Mode and in the
  background.
- **SQL from a terminal (Mac):** right-click a statement a terminal printed ▸ Open in SQL Editor, a
  menu when the machine has several databases. The SQL opens unrun in a new query tab, and the table
  it names is found and opened.
- **tmux tabs keep every line.** A terminal kept in tmux attaches as tmux's control-mode client, as
  iTerm2 does: the terminal keeps its own complete history, a drag selects through a scroll, and
  full-screen programs get the mouse. tmux older than 3.2 attaches as before. Reattaching a tab with
  a long history is quick (2,000 lines took 15 seconds before).
- **A new tmux tab's cursor sits on its prompt.** It was one row above it in a terminal taller than
  tmux's pane. A resize while the tab opens, and a change of font size, now reach tmux.
- Mac tab rows name each terminal's tmux session, machine, program and folder in a tooltip.
- **The largest text sizes:** the terminal's font goes to 28 points, and on iPhone, iPad and Vision Pro
  grid and terminal text follow the system's text size (a switch for each, on by default). The iPad editor's file list is wider at
  accessibility sizes.
- **A paste of text a program wrapped is joined again:** Join Wrapped Lines in the paste review,
  remembered; a paste that joins to one line skips the review.
- The Mac's Terminal Overview no longer lists a window's own terminals as open elsewhere.

### 0.4.480 (18 October 2026)
- **On iPad, opening a database no longer stops the app.** The database's window, which an iPad
  opens on its own, required something only the library's window has. Found while making the App
  Store's pictures. iPhone, Mac and Vision Pro were not affected.
- **The app has a privacy manifest**, which Apple requires: it collects nothing and tracks no one, and
  it gives Apple's reason for each API it uses from Apple's list (settings, file dates, free space,
  and the time since the device started).

### 0.4.479 (18 October 2026)
- **About is the last page of Settings**, after Editor, on every device. It sat between Privacy and
  the services' pages.
- **Command Palette… is listed once on the Mac, on ⇧⌘P.** The app menu also listed it as "Command
  Palette (Alternate)…" for ⌘K, which no longer opens it.

### 0.4.478 (18 October 2026)
- **Glass Power Tools is licensed under the GNU GPL, version 3**, chosen before its first publication.
  Settings ▸ About says so. Contributions come with a contributor agreement (`CLA.md`).

### 0.4.477 (18 October 2026)
- **The library of machines moved to iCloud's production database**, the one released copies use.
  Until now builds from Xcode used CloudKit's development database, which a released copy never sees.
  The first device on this build uploads its library, and the others take it from there. Favorites,
  workgroups, projects, settings and passwords were never in that database, so they are unchanged.
- The Mac build carries its update key (Sparkle), so Check for Updates… appears. The update feed is
  empty until the first release.

### 0.4.476 (18 October 2026)
- **A crash in database windows on the Mac, fixed.** A database or diagram window re-applied its
  window settings on every update, and that could reach the window's content while it was being
  taken down, which crashed the app. It now changes only what differs. Found while taking the
  website's pictures.

### 0.4.475 (17 October 2026)
- **No gray line in database and desktop windows**, as in terminal windows since 0.4.469: a database
  window's sidebar meets its workspace with no line between, and a desktop window has no line down its
  left edge.

### 0.4.474 (17 October 2026)
- **Your Library counts connections on all your devices.** The overview's chart and Most used add up
  every device's connections, with a menu to show one device by its name. Each device shares how
  many connections it made each day, per machine and kind of service, through iCloud; its history
  stays on it. Name a device in Settings ▸ General ▸ This Device (iPhone, iPad and Vision Pro
  otherwise go by their kind).

### 0.4.473 (17 October 2026)
- **All Windows in light mode on iPhone and iPad:** a terminal's card is drawn on its theme's own
  canvas, as its window is, with its name and close button in the theme's light or dark — a dark
  theme's picture was green text on the white sheet.

### 0.4.472 (17 October 2026)
- **A machine you delete, or a service you remove, stays that way on your other devices.** Before,
  deleting a machine whose service was set up never reached your other devices, and a device that
  did hear of it sent the machine back; a removed service came back the same way.
- **Unsaved changes in the Editor are never lost without asking.** On the Mac, closing a window asks
  about each changed document, and quitting asks first and can take you to them. On iPad and
  Vision Pro, a window closed with changes keeps them in Active. Closing an editor session from
  Active or Show All Windows asks first, everywhere.

### 0.4.455 – 0.4.471 (15 – 17 October 2026)
- **Terminals scale as well as resize** (Vision Pro, iPad, and SSH terminals on the Mac; not the Mac's
  local shell yet, nor iPhone): Scale Text in a terminal window's
  bar, or the "When a window is resized" setting, keeps the rows and columns and scales the text;
  the window keeps the grid's shape; under Scale, ⌘+, ⌘− and ⌘0 size the window (on iPad, ⌘+ grows
  it and ⌘− can't shrink it).
- **File previews over a Mac terminal:** a path a terminal printed shows its file in a popover — on
  right-click ▸ Quick Look, or as the pointer rests on it, or on Space (Show previews: Never,
  Mouseover, Mouseover + Space). The kind is read from the file's bytes, code is highlighted, and
  Open in Editor opens it. Files on a server are fetched for the preview and removed after.
- **A Mac terminal window's sidebar adds to the window:** opening it grows the window and closing it
  shrinks it, and the terminal keeps its size and place. No line at the sidebar's edge, and the
  toolbar no longer flashes see-through as the sidebar opens.
- **3D models** (USDZ, USD, Reality) open wherever files do: the editor, Files, previews and links a
  terminal prints — RealityKit on the Mac, AR Quick Look on iPhone and iPad, Quick Look's volume on
  Vision Pro.
- A file dropped on a terminal has its path typed, or the app says why not (a paste review left
  waiting used to turn later drops away silently).
- **Vision Pro terminal:** selection works as Apple's text does — hold to select a word, drag its
  ends, click-drag with a trackpad — and a pinch-drag scrolls when tmux has its mouse on (tmux 3.8's
  default).
- **iPhone:** the tab switcher in the terminal's own light or dark; All Windows lists every tab of an
  open window, waiting ones too; a remote desktop shows one bar of controls at a time, and its title
  is readable in light mode.

### 0.4.392 – 0.4.454 (13 – 15 October 2026)
- **Show All Windows** on every device: every kind of window, a card per tab grouped by machine, live
  pictures. On iPhone and iPad pull down or hold ⚡; on Vision Pro it is a window of its own; Siri:
  "Show all windows".
- **The system's ways in:** Siri and Shortcuts, Spotlight, Controls, Handoff, `ssh://` links; on the
  Mac, the Finder's Services, toolbar button and Quick Action, Share ▸ Send to a Machine, Open With
  and the Dock menu.
- Favorites hold machines, services, projects, workgroups and folders.
- **Vision Pro:** session windows shrink into an orb with a live picture and the window's tabs on a
  ring; one Tabs/Grid/Carousel toggle; Auto-focus on activity; selection, and a held link's or
  path's actions.
- One Command Palette, listing services, terminal commands, projects, folders, saved queries and
  running tmux sessions; a link and path menu in the terminal; 28 AI coding agents recognised.
- Active: Open as Tab In for a running session, and the "+" of a terminal window lists running
  terminals.
- Terminal windows: SSH panes, Reconnect, a close box per tab.
- The app's own Light, Dark or System (Mac, iPhone, iPad).
- Remote desktops: the clipboard both ways with GNOME, Sync Automatically, a Graphics choice per
  Desktop service; on a phone a session opens in place, and an iPad's desktop window has a working
  Close.
- Editor: a new file's first save into a project on a server; ⌘S off the Mac asks where a new
  document goes. Database connection errors in plain words.
- Fixed: every terminal on a lost shared SSH connection says so; a Quick Look crash.

### Earlier in October (to 0.4.391)
- **tmux:** terminals on a server kept in tmux sessions, reattached, and listed in Active on every
  device; the Mac's local terminals kept in tmux under launchd, so they survive quitting the app,
  installing an update, or force-quitting an app started in one of them; Basic terminals outside tmux
  (⌃⌘T).
- Mac tabs named by what runs in them, renamed, dragged between windows; files and photos dropped on
  a remote terminal uploaded and their paths typed; find in tmux; windows and tab groups reopened with
  their places on every device.
- A window owns its look (tint, opacity, glass), and any setting can be overridden for one window.
  On Vision Pro, windows draw Apple's glass at their Glass setting, completely clear at 0.
- Favorites and workgroups sync across devices.
- A database reached through another machine's SSH connection.
- **Remote desktops:** Apple's Screen Sharing protocol, encrypted after a Mac-account sign-in; a
  window per remote display; Quality and an Automatic that follows lateness; Retina displays at 1x;
  windows held to their display's shape; the Keys menu, arrow pad and iPhone keyboard bar; trackpad
  scrolling on iPad and Vision Pro; RDP's bandwidth measurement answered. High Performance mode, from
  a Mac, is behind a switch and not yet verified against one.
- Widgets: Machines, Machine and Active.
- **Security:** a critical swift-nio-ssh flaw fixed (CVE-2026-43798: an oversized signature in a
  server's key-exchange reply could write past a buffer before the host key was checked). SwiftTerm
  1.20.
- Editor: Wrap Long Lines off on iPhone, iPad and Vision Pro; projects on a server reconnect when
  their connection drops.
