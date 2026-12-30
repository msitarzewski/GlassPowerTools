<p align="center">
  <img src="site/static/icon-512.png" width="128" height="128" alt="Glass Power Tools">
</p>

<h1 align="center">Glass Power Tools</h1>

<p align="center">
  <strong>Terminals, databases, remote desktops and an editor for every machine you work on.</strong><br>
  One app, built natively for Apple Vision Pro, Mac, iPad and iPhone.
</p>

<p align="center">
  <a href="https://github.com/msitarzewski/GlassPowerTools/releases/latest">Download for Mac</a> ·
  <a href="https://glasspowertools.com">Website</a> ·
  <a href="https://glasspowertools.com/help/">Help</a> ·
  <a href="https://glasspowertools.com/why.html">Why one app</a> ·
  <a href="SECURITY.md">Security</a> ·
  <a href="https://github.com/sponsors/msitarzewski">Sponsor</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-GPLv3-c8102e" alt="Licence: GPLv3"></a>
  <img src="https://img.shields.io/badge/runs%20on-Vision%20Pro%20%7C%20Mac%20%7C%20iPad%20%7C%20iPhone-555" alt="Runs on Vision Pro, Mac, iPad and iPhone">
  <a href="https://github.com/msitarzewski/GlassPowerTools/releases"><img src="https://img.shields.io/badge/Mac-0.4.728-2e7d32" alt="Mac: 0.4.728"></a>
  <a href="https://github.com/sponsors/msitarzewski"><img src="https://img.shields.io/badge/sponsor-GitHub%20Sponsors-ea4aaa?logo=githubsponsors&logoColor=white" alt="Sponsor on GitHub"></a>
</p>

<p align="center">
  <img src="site/static/shots/vision-terminal.webp" alt="Apple Vision Pro, in the simulator's living room: a terminal on alpha running btop, with the room showing through the window's glass.">
  <br><sub>A terminal on Apple Vision Pro, running btop, with the room behind its glass. Every machine in these pictures is made up.</sub>
</p>

## Vision Pro first

It started as an SSH client for Apple Vision Pro, and the headset still leads the design. Each
session is a normal window you place around you, so a server's terminal, its database and its
desktop can sit side by side in the room. A window you aren't using can shrink into a small glass
orb, with its session live inside it, until you pinch it back, and the orbs can gather in one dock,
with a terminal's tabs on a ring around its orb.

Every window is glass. **Opacity** sets how much of the theme's colour is painted, **Glass** how
much the room is frosted behind it; the Vision Pro pictures
here use 86% and 50%.

<table>
  <tr>
    <td width="50%"><img src="site/static/shots/vision-focus-loft.webp" alt="Focus Mode on Vision Pro in a loft high over Midtown at night: a terminal running btop in front of the city's lit towers, the time and date on the wall above the windows."></td>
    <td width="50%"><img src="site/static/shots/vision-focus-ridge.webp" alt="Focus Mode on Vision Pro in a studio with glass walls: a terminal running btop where the room meets its glass, golden hills beyond."></td>
  </tr>
  <tr>
    <td><sub><strong>Focus Mode in a room of your own.</strong> Its animation plays, a clock on the wall keeps your time, its sounds play around you, and now and then something passes the window.</sub></td>
    <td><sub><strong>Walk about in it.</strong> Pinch the floor to go there. Built in, too: a night sky, northern lights, dusk, a grid and a studio, or rings of light drawn on your own room. These two rooms are the author's own files.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td width="33%"><img src="site/static/shots/vision-database.webp" alt="A database window on Vision Pro: the shop's orders, the query above and the rows below."></td>
    <td width="33%"><img src="site/static/shots/vision-desktop.webp" alt="A remote desktop window on Vision Pro, as large as the window."></td>
    <td width="33%"><img src="site/static/shots/vision-editor.webp" alt="The editor on Vision Pro: a project's files and the one being changed."></td>
  </tr>
  <tr>
    <td><sub><strong>Databases.</strong> The shop's orders: the query above, the rows below.</sub></td>
    <td><sub><strong>Remote desktops.</strong> A machine's own screen, as large as you make the window.</sub></td>
    <td><sub><strong>Editor.</strong> A project's files, and the one you're changing.</sub></td>
  </tr>
</table>

## Pick up where you left off

Turn on **Keep Sessions Running with tmux** for a machine, and each terminal you open there runs in
its own tmux session on that machine. A dropped connection, a closed window or a quit app leaves the
work running.

<table>
  <tr>
    <td width="50%"><img src="site/static/shots/vision-active.webp" alt="Active on Vision Pro: tmux sessions on alpha, in windows open on a Mac and on Vision Pro, or detached."></td>
    <td width="50%"><img src="site/static/shots/vision-workgroups.webp" alt="A saved workgroup on Vision Pro: four terminals, each with its startup command, each keeping its own tmux session."></td>
  </tr>
  <tr>
    <td><sub><strong>Move a session between devices.</strong> Active lists what runs in tmux on each machine. Join one here, or take it over: start a build on the Mac and watch it from the headset.</sub></td>
    <td><sub><strong>Workgroups that come back.</strong> After a quit, a crash or an update, the windows return on the same sessions, with everything still running. A workgroup's terminals on a Mac open from your other devices over SSH to that Mac.</sub></td>
  </tr>
</table>

## On the Mac

The same app, with a local shell, menus and windows that are as see-through as you like.

<table>
  <tr>
    <td width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="site/static/shots/macbook-terminal-dark.webp">
        <img src="site/static/shots/macbook-terminal-light.webp" alt="A terminal window on a Mac's desktop, running btop on alpha.">
      </picture>
    </td>
    <td width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="site/static/shots/macbook-database-dark.webp">
        <img src="site/static/shots/macbook-database-light.webp" alt="A database window on a Mac: the shop database's tables, a query and a grid of orders.">
      </picture>
    </td>
  </tr>
  <tr>
    <td><sub><strong>Terminal.</strong> SSH with host keys you confirm, tabs in a sidebar, tmux sessions you pick up on any device, and the server's files a click away.</sub></td>
    <td><sub><strong>Databases.</strong> MySQL, PostgreSQL and SQLite: browse, filter and edit rows, follow foreign keys, write and explain queries.</sub></td>
  </tr>
  <tr>
    <td>
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="site/static/shots/macbook-desktop-dark.webp">
        <img src="site/static/shots/macbook-desktop-light.webp" alt="A remote desktop window on a Mac, connected to bravo at 1920 × 1080.">
      </picture>
    </td>
    <td>
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="site/static/shots/macbook-editor-dark.webp">
        <img src="site/static/shots/macbook-editor-light.webp" alt="The editor on a Mac: a project's files, three tabs and Swift open with its highlighting.">
      </picture>
    </td>
  </tr>
  <tr>
    <td><sub><strong>Remote desktops.</strong> RDP and VNC, with the remote resolution following your window.</sub></td>
    <td><sub><strong>Editor.</strong> Files on this device or on a server, with highlighting, previews, Git, and viewers for pictures, PDFs and 3D models.</sub></td>
  </tr>
  <tr>
    <td colspan="2">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="site/static/shots/macbook-all-windows-dark.webp">
        <img src="site/static/shots/macbook-all-windows-light.webp" alt="Show All Windows on a Mac: a terminal window's three tabs, a database, a remote desktop and the editor, in groups.">
      </picture>
    </td>
  </tr>
  <tr>
    <td colspan="2"><sub><strong>Show All Windows.</strong> Every terminal tab and every other window at once, a group for each. Type to find one, narrow them to the terminals that need you or have finished, choose one to go there, or drag a tab into another window. Press ⇧⌘\ or pinch in on a terminal.</sub></td>
  </tr>
</table>

## A terminal worth looking at

You look at terminals all day, so each window can have a look of its own: a picture behind the text,
Digital Rain that falls faster while the terminal prints, a Synthwave horizon, an aurora, a starfield
that streaks into warp while output pours, a blueprint, green or amber phosphor, a glow. The Coding
Agent look shows the agent each terminal runs, Claude Code, Codex or another, in its own colour:
drifting while it works, still and glowing when it's waiting for you; on the Mac, a ring around its
mark fills with how much of the agent's plan is left this week. The text comes first: a picture's bright patches are held down so even dim text
reads over them, and the motion stops under Reduce Motion and Low Power Mode. On the Mac, iPad and
Vision Pro, in a window's **This Window** settings.

<table>
  <tr>
    <td width="50%"><img src="site/static/shots/mac-look-synthwave.webp" alt="A terminal window on a Mac in the Synthwave look: btop on alpha over a dark purple sky, a low sun and a glowing grid."></td>
    <td width="50%"><img src="site/static/shots/mac-look-rain.webp" alt="A terminal window on a Mac in the Digital Rain look: btop on alpha in green, with falling green glyphs behind it."></td>
  </tr>
  <tr>
    <td><sub><strong>Synthwave.</strong> A sun going down behind the process list.</sub></td>
    <td><sub><strong>Digital Rain.</strong> It falls faster while the terminal prints.</sub></td>
  </tr>
  <tr>
    <td><img src="site/static/shots/mac-look-amber.webp" alt="A terminal window on a Mac in the Amber Phosphor look: btop on alpha drawn entirely in glowing amber."></td>
    <td><img src="site/static/shots/mac-look-picture.webp" alt="A terminal window on a Mac with a made-up evening landscape behind btop, its text glowing amber."></td>
  </tr>
  <tr>
    <td><sub><strong>Amber Phosphor.</strong> Every colour a program draws, in amber, 24-bit colour included.</sub></td>
    <td><sub><strong>A picture of yours.</strong> Blurred, pixelated or toned to the theme if you like, with a glow on the text.</sub></td>
  </tr>
  <tr>
    <td><img src="site/static/shots/mac-look-agent.webp" alt="A terminal window on a Mac in the Coding Agent look: a made-up coding agent session on alpha, with the agent's mark large and faint in orange behind the text."></td>
    <td><img src="site/static/shots/mac-look-blueprint.webp" alt="A terminal window on a Mac in the Blueprint look: btop on alpha in pale blue over a fine grid on deep blue."></td>
  </tr>
  <tr>
    <td><sub><strong>Coding Agent.</strong> The agent each terminal runs, in its colour: drifting while it works, still and glowing when it waits for you.</sub></td>
    <td><sub><strong>Blueprint.</strong> A drafting grid, with every colour in pale blue.</sub></td>
  </tr>
</table>

## iPad and iPhone

The same library and the same machines. The iPhone gives each session the whole screen.

On an iPhone Duo (from 0.4.572), stood half open like a small laptop, each tool keeps its work above the fold and
puts a deck below it: a strip of the keys it needs, then the keyboard or the tool's own panel — for a remote desktop,
a keyboard that sends real shortcuts and a trackpad at once; a terminal window's tabs; the editor's preview; the
database's selected row. Held like a book, the inner display is two pages: a terminal on one side and a database on
the other, or any two, or one session across both.

<p align="center">
  <img src="site/static/shots/ipad-landscape-bezel.webp" height="420" alt="The library on iPad in landscape, in three columns, with a month of use.">
  &nbsp;&nbsp;
  <img src="site/static/shots/iphone-terminal-bezel.webp" height="420" alt="btop on alpha across the whole iPhone screen.">
</p>

## Why one app

A machine you work on often has several ways in: a shell, a database, a desktop, files to edit. Each
has its own protocol, and each protocol grew its own kind of app. So a common setup is one app per
protocol, each with its own list of the same machines, its own settings and its own idea of where you
are. When a machine's address changes, you change it in each app.

Glass Power Tools starts from the machine instead:

- **The address lives on the host.** You enter it once. Its Terminal, Database and Desktop services
  all use it. Change it, and every service follows.
- **Services list the ways in.** With one service, Connect opens it. With several, a split button
  opens all of them, or the one you choose.
- **Trust is set up once.** When you trust a machine's SSH host key, anything else that reaches it
  over SSH uses that trust. A database tunnel does not ask again.
- **One place for sessions.** Active lists every open terminal, database, desktop and editor window,
  grouped by machine, on every device.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="site/static/shots/macbook-library-dark.webp">
  <img src="site/static/shots/macbook-library-light.webp" alt="The library on a Mac: nine machines in four collections, each with an icon per service, and a month of time in use from three devices.">
</picture>

**What it is not.** Not a service: no server of ours sits between you and your machines. Not on every
platform: Apple Vision Pro, Mac, iPad and iPhone only. Not certified: the RDP engine is an
independent implementation, tested against Windows 11, GNOME Remote Desktop and xrdp. And not needed
by everyone: if you reach one machine one way, a single-purpose app may serve you just as well. The
whole argument is on [the Why page](https://glasspowertools.com/why.html).

## What it does

- **Terminal:** SSH with host-key pinning, password and key sign-in (including keys held in the
  Secure Enclave), tabs, splits, themes, workgroups, port forwarding, and an SFTP file browser. A
  local shell on the Mac. Terminals kept in tmux, on servers and on the Mac, outlive the app and can
  be picked up on another device, and with tmux 3.2 or later the terminal keeps every line itself, so
  you scroll and select through the whole history. At a shell prompt the terminal suggests the rest of
  the command, from what you've run on that machine, your snippets, the folder you're in and common
  tools, kept on your device. A terminal that loses its connection says so over its dimmed text, with
  Reconnect; a machine that doesn't answer, asleep or away, is found out once for all its terminals, and one
  on a tailnet while Tailscale is off on the device is said at once. On the Mac, the Dock icon counts the
  terminals whose bell rang out of sight, and ⌥ and ⌘ with the arrows and Delete, and ⌥-click, move along
  the command line as in Apple's Terminal. Windows scale as well as resize, and each can have
  a look of its own. Color schemes come from macOS Terminal profiles, any number of them, kept in
  iCloud Drive for every device. Links and paths a terminal prints are recognised, with actions of
  their own (right-click on the Mac, pinch and hold on Vision Pro): open the link, open the file in the
  Editor, show it in the Finder or Files, or follow a log in a new tab with Watch Log File. The file a
  path names previews over the terminal (on the Mac and Vision Pro), a log file's end included, kept
  up to date as it grows when the log is on the Mac, and a Mermaid diagram a terminal prints draws
  with one choice. On the Mac, SQL a terminal prints opens in the query editor on that machine's database, and the
  folder button opens the shell's folder in the Finder, Files or the Editor; on iPhone, iPad and Vision
  Pro, a picture or file pasted into a terminal is uploaded and its path typed. A coding agent's tab
  shows what the agent is doing on every device. On the Mac, agent tabs, an optional beta that is off
  until you turn it on, let an agent in a tab you allow open tabs beside it, start other agents in them
  and type their instructions in, in the real terminal where you watch, its tabs kept right under it,
  moving to another window with it and folding away under it with a click, on the Mac and on the servers
  you allow, one at a time, while an agent on a server reaches only that server;
  add glass's tools to Claude Code, Codex, Antigravity or Pi in Settings and the agent has them as its
  own. From Vision Pro, iPad or iPhone you can allow a terminal on your Mac too, with a request signed
  by a key your Mac keeps in iCloud Keychain, and watch the tabs its agent opens arrive beside yours. A
  workgroup's terminals on a Mac open from your other devices over SSH to that Mac. On Vision Pro, the
  window your typing goes to has a green Keys button; orbs gather in a dock, a bar of every window where
  one that needs you comes forward; and Focus Mode surrounds you with an environment, built in or your
  own 3D room or 360° photo, to walk about in: a room of your own can move, keep the time on its clocks,
  play its sounds around you and, now and then, show something passing by. Eleven built-ins move by
  themselves: eight in your own room, such as rings of light, stained glass or a neon anemone, and three
  worlds of their own, northern lights, a tunnel of light and desert dunes.
- **Databases:** MySQL, PostgreSQL and SQLite — browse, filter and edit rows, follow foreign keys,
  see a live diagram of every table and key (in three dimensions on Vision Pro), write and explain
  queries (or ask the on-device assistant for one), reach a database directly with TLS, through its
  machine's SSH connection or through another machine, or mark it read-only.
- **Remote desktops:** RDP and VNC, including Apple's own Screen Sharing protocol (encrypted after
  you sign in with a Mac account), with the remote resolution following the window, a window per
  remote display, image quality that adapts to the link, audio, a shared clipboard with formatting
  and images, and see-through glass on Mac and Vision Pro. On iPhone and iPad, a Magnifier keeps a round
  glass lens on the pointer, and an iPhone shows one of a computer's displays at a time, with a button to
  change it.
- **Editor:** files on this device or on a server, projects with a file tree, syntax highlighting
  for fifteen languages, and previews for Markdown (with Mermaid diagrams), HTML, SVG and CSV;
  images, PDFs, video, audio and 3D models open as themselves. Git, here or on a server: a diff
  viewer (unified or side by side, changed words highlighted), staging a file, a hunk or single lines,
  commit and amend, pull and push, the history with its graph, branches, stashes, tags, merges and
  rebases with a conflict resolver, blame, and cloning. Pick several files in a project and delete them
  together, to the Trash on a Mac, with undo. On the Mac it can be your default text editor.
- **Together:** a workgroup opens terminals on several machines with the databases and remote
  desktops you work beside them, each where it belongs, and brings back what is already open.
- **Everywhere you are:** the library, favorites, workgroups and projects sync through iCloud, and
  credentials through iCloud Keychain; keys made in the Secure Enclave stay on their device. Your
  Library shows the time you spend on each machine, added up across your devices, and a Mac knows its
  own record in the library, so its Terminal opens a local shell rather than SSH to itself. Active
  and Show All Windows show what is open and running on every device, and Show All Windows can keep only the
  terminals that need you, or only the finished ones; widgets, Siri and Shortcuts,
  Spotlight, Controls and Handoff reach your machines, and on the Mac so do the Finder's Services,
  toolbar button and Quick Actions, and Share ▸ Send to a Machine sends files to a machine (elsewhere,
  a Shortcuts action does). `ssh://` links connect to a machine in the library, or fill in a new one.

## How to use it

The [help](https://glasspowertools.com/help/) is written from the app's own code, for each device:

- **The library:** [browse](https://glasspowertools.com/help/library-browse.html),
  [add a machine](https://glasspowertools.com/help/library-add-host.html),
  [connect](https://glasspowertools.com/help/library-connect.html),
  [sync](https://glasspowertools.com/help/library-sync.html)
- **Terminal:** [connect](https://glasspowertools.com/help/terminal-connect.html),
  [work in a terminal](https://glasspowertools.com/help/terminal-sessions.html) (links, paths and
  file previews included),
  [keys and trust](https://glasspowertools.com/help/terminal-keys-and-trust.html),
  [tmux](https://glasspowertools.com/help/terminal-tmux.html),
  [workgroups](https://glasspowertools.com/help/terminal-workgroups.html),
  [looks](https://glasspowertools.com/help/terminal-looks.html),
  [agents in tabs](https://glasspowertools.com/help/terminal-agent-tabs.html) (beta)
- **Databases:** [add one](https://glasspowertools.com/help/database-add-service.html),
  [the workspace](https://glasspowertools.com/help/database-workspace.html),
  [the schema diagram](https://glasspowertools.com/help/database-schema-diagram.html)
- **Remote desktops:** [add one](https://glasspowertools.com/help/desktop-add-service.html),
  [on Vision Pro](https://glasspowertools.com/help/desktop-vision-pro.html)
- **Editor:** [opening files](https://glasspowertools.com/help/editor-opening.html),
  [projects](https://glasspowertools.com/help/editor-projects.html),
  [git](https://glasspowertools.com/help/editor-git.html),
  [previews and viewers](https://glasspowertools.com/help/editor-preview-and-viewers.html)

## How it's made

Glass Power Tools is built by [Michael Sitarzewski](https://msitarzewski.com) with AI coding agents,
working from a written memory bank instead of from memory. Every decision is recorded with its
reason in [`memory-bank/decisions.md`](memory-bank/decisions.md); what has been checked on real
devices and servers, and what has not, is in [`memory-bank/progress.md`](memory-bank/progress.md);
and [`AGENTS.md`](AGENTS.md) is the guide that anyone, person or agent, follows to change it. The
claims on the website were checked against the code and its test records.

## Status

The Mac app is at 0.4.728 (its first release was 0.4.491): download it from
[glasspowertools.com](https://glasspowertools.com) or this repository's
[releases](https://github.com/msitarzewski/GlassPowerTools/releases). It is signed with a Developer ID,
notarized by Apple, and updates itself through Sparkle. It cannot be in the Mac App Store, because a
terminal cannot work inside App Sandbox. The iPhone, iPad and Vision Pro app is in a TestFlight beta by invitation:
[request access](mailto:msitarzewski@gmail.com?subject=Glass%20Power%20Tools%20beta&body=The%20email%20of%20my%20Apple%20Account%2C%20for%20the%20TestFlight%20invitation%3A%0D%0A%0D%0AMy%20devices%20(iPhone%2C%20iPad%2C%20Vision%20Pro)%3A%0D%0A) with the email of your Apple Account, and the invitation comes from TestFlight.
It comes to the App Store as 1.0. What each
build holds is in
[RELEASE-NOTES.md](RELEASE-NOTES.md).

## Build it

You need a Mac with Apple silicon and Xcode 27. See
[Documentation/BUILDING.md](Documentation/BUILDING.md), including how to sign it under your own
Apple Developer team.

## Security and privacy

The app talks to the servers you add and to iCloud, and to nothing else unless you connect a
Tailscale account for device discovery, or open a link to a 3D model that a terminal printed; the
Mac app also checks its update feed, and its editor's Pull, Push, Fetch and Clone run the Mac's own git,
which reaches the repository's remote. There are no analytics. Secrets live in the Keychain. See
[SECURITY.md](SECURITY.md) for how credentials and connections are protected — and what is not
protected — and how to report a vulnerability.

## Support it

Glass Power Tools is free and has no ads, accounts or subscriptions. If it earns a place in your day,
[sponsor it on GitHub](https://github.com/sponsors/msitarzewski).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Before your first pull request is merged, agree to the
[Contributor License Agreement](CLA.md) by putting its sentence in the pull request. Turn on the
secret checks in your clone first (`brew install git-secrets`, then `Tools/Secrets/install.sh`): they
refuse a commit or a push that holds a private key, a token or an API key.

## More from Michael

- **[Agency Agents](https://github.com/msitarzewski/agency-agents):** a complete AI agency at your
  fingertips. Specialized agent personas, each with its own process and deliverables, and a
  [native installer](https://agencyagents.app) that puts them into Claude Code, Codex, Cursor, Gemini
  CLI and more.
- **[msitarzewski.com](https://msitarzewski.com):** builder, entrepreneur and creator, and what he's
  working on.

## Licence

Copyright © 2026 Michael Sitarzewski. Glass Power Tools is free software: you can redistribute it
and/or modify it under the terms of the GNU General Public License, version 3, as published by the
Free Software Foundation ([LICENSE](LICENSE)). It comes with no warranty. Contributions come with the
permissions in [CLA.md](CLA.md). Third-party components keep their own licences; see
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md), and Settings ▸ About ▸ Acknowledgements in the app.
