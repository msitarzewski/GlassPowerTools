# Privacy

Glass Power Tools collects nothing about you. It has no account, no analytics, no advertising and no
tracking, and no server of ours sits between you and your machines. This page lists what the app
keeps and where, and everything it sends and to whom.

Last changed 6 December 2026. Every change to this page is recorded in the public repository's history.

## What the app keeps, and where

- **Your library** (hosts, their services and their settings) is kept on your device and, with
  iCloud on, in your own private iCloud database. Only your Apple Account can read it. The developer
  cannot.
- **Secrets** (passwords, private keys, database credentials and the host keys you have trusted) are
  kept in the Keychain, and sync through iCloud Keychain. Keys made in the Secure Enclave never leave
  the device that made them. With agent tabs on, a Mac also keeps a key there that your other devices
  sign their **Allow Coordination** requests with; it is kept nowhere else and never sent anywhere.
- **Favorites, workgroups, projects and terminal settings** sync through iCloud's key-value storage.
  So do each device's name, how many connections it made per day to each machine, and how many
  minutes it was in use on each, with no times of day, for the library's overview of the last 30 days.
- **Your open terminal windows** are kept in your private iCloud database while **Same Windows on
  Every Device** is on (**Settings** ▸ **Privacy**): each window's name, its tabs' names, machines and
  tmux sessions, and the name and kind of device they are open on. Never what is in them.
- **Color schemes and Vision Pro environments** you add are kept in your iCloud Drive, in the app's
  folder, as files you can see and remove there.
- **On your machines.** The tmux sessions the app keeps on your Mac and servers carry labels the app
  sets on them, so every device reads one answer: a tab's name, its window, its place there and the
  window's name, the repository and branch it found, whether its bell rang, which agent's tab opened
  it, and whether the Mac allows it coordination. On a Mac, a file lists which windows the app has
  open; your other devices read it over SSH.
- **On the device only:** query history (with literal values removed unless you turn that off), SQL
  drafts, the commands you run at a shell prompt (for suggestions; never what looks like a password),
  copies of an editor document's unsaved changes (until you save or close it), session recordings you
  choose to make, and the app's diagnostic logs. Files you download stay where you put them.

## What leaves your device

- **The connections you make.** Terminal, database and remote-desktop traffic goes between your
  device and the machines you add, directly or through the SSH machines you choose to route it
  through. **Active** signs in to your machines over SSH, when it appears and when you ask, to see
  which tmux sessions run there; only machines with that setting on, and only without asking you.
- **A check of a new desktop's address.** While you add a remote desktop, once you stop typing the
  machine's address, the app connects to that address's Screen Sharing port (5900), reads the
  twelve-byte greeting a Mac or other VNC server sends first, and closes. It sends nothing, so no
  sign-in starts. It does the same when a desktop saved as Remote Desktop is refused. This is how it
  knows to set up a Mac as Screen Sharing.
- **iCloud.** The library and settings above sync through your iCloud account, under
  [Apple's privacy policy](https://www.apple.com/legal/privacy/).
- **Tailscale, if you connect it.** If you connect a Tailscale account to find your devices, the app
  asks Tailscale's API for your tailnet's devices, with the credentials you give it, which are kept
  in the Keychain.
- **Links you open.** A link a terminal prints opens only after you confirm it. A link to a 3D model
  is then downloaded from that address, and kept only if it is a model.
- **Git remotes, from the Mac's editor.** Pull, Push, Fetch and Clone in the editor run the Mac's own
  git for a folder on the Mac, and it reaches the repository's remote with your git settings and keys.
  For a folder on a server, the server's git does that, not your device.
- **Names for Siri and Spotlight, only if you turn them on.** With **Settings** ▸ **Privacy** ▸
  **Show Machines in Search** on, your machines' and Workgroups' names go into Spotlight's index on
  your device, and the names of your machines, services, Workgroups and saved queries into Siri's
  phrases. Apple says it may extract anonymized data from apps' Siri phrases, these names among them,
  to train the models that improve them. Never an address, a user name or a credential. Off, which is
  the default, none are given.
- **Nothing from the on-device assistant.** The database assistant runs on your device through Apple
  Intelligence. What it is given is not sent to a server.
- **Update checks on the Mac.** The Mac app checks glasspowertools.com for updates and downloads them
  from GitHub. On its second launch it asks whether to check automatically. These are ordinary web
  requests that carry nothing about you. On iPhone, iPad and Vision Pro, updates come from the App
  Store.
- **Crash reports, if you share them.** If you choose in your device's settings to share analytics
  with app developers, Apple may pass crash reports for this app to the developer. That choice and
  those reports are Apple's.

## Permissions the app asks for

- **Local Network** (iPhone, iPad and Vision Pro), to reach machines on your network.
- **Face ID, Optic ID or Touch ID**, only to use an SSH key kept in the Secure Enclave.
- **Surroundings** (Vision Pro), only when you choose one of Focus Mode's environments that draw on your room:
  **Contours**, **Paint**, **Stained Glass** or **Wireframe**. visionOS gives the app the shape of your walls and
  furniture to draw on. That shape is held while one of them is shown, then let go; it is never saved and never
  leaves the Vision Pro.
- **Automation** (Mac). A program you run in a terminal tab, such as a script or a coding agent, counts
  as Glass Power Tools to macOS. When it asks to control another app with AppleScript, macOS asks you,
  naming Glass Power Tools. The app itself never asks to control another app.
- **Your Mac's administrator password**, only if you choose **Install…** for the `glass` command
  (**Settings** ▸ **Connections** ▸ **Agents**) and its folder needs it. macOS's own dialog asks; the
  app never sees the password.
- **Notifications.** The Mac app asks once, as it starts: macOS shows the count on the app's Dock icon of
  terminals whose bell rang out of sight, and a notification naming one if you choose that, only with this
  permission. On every device the app also asks if you turn on **Notify when a query fails** or **Important
  Session Notices**. Notifications are made on your device; none is sent through a server.

## This website

glasspowertools.com sets no cookies, runs no analytics and loads nothing from anywhere else.

## Children

The app is not directed at children, and it collects no information from anyone.

## Questions

Write to <msitarzewski@gmail.com>, or open an issue on
[GitHub](https://github.com/msitarzewski/GlassPowerTools/issues). How the app protects your
credentials and connections is described in [Security](SECURITY.md).
