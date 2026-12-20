# Security

Glass Power Tools holds the keys to other machines: SSH keys, database passwords, remote-desktop
credentials. This page says how it protects them, what it does not protect, and how to report a
problem.

## Reporting a vulnerability

Please report security problems privately, not in a public issue: through GitHub's private
vulnerability reporting on this repository (**Security ▸ Report a vulnerability**), or by email to
<msitarzewski@gmail.com>. Include what you found, how to reproduce it, and the version
(Settings ▸ About). You will get an answer, and a fix or a plan, as quickly as the problem warrants.
Please give a reasonable time to fix a problem before disclosing it.

Only the latest release is supported.

Problems in third-party code this app carries (`Packages/`) are reported to that project as well;
this repository's `PATCHES.md` files record what is changed locally.

## How credentials are kept

- **Secrets live in the Keychain**, never in preferences or files: passwords, private keys,
  database credentials and host-key pins. Configuration (hosts, services, settings) is stored
  separately from secrets.
- **Syncing is iCloud's.** The host library syncs through CloudKit in your private database;
  credentials and host-key pins sync through iCloud Keychain. Favorites, workgroups, projects,
  terminal settings, and each device's name with how many connections it made per day to each
  machine and how many minutes it was in use there (no times of day), sync through iCloud's
  key-value store. While **Same Windows on Every Device** is on, the open terminal windows (their names,
  their tabs' names, machines and tmux sessions, and the device they are open on, never what is in
  them) sync through the private CloudKit database too. Keys created in the **Secure
  Enclave** never leave the device they were made on and are never offered to another device.
- **Nothing is sent anywhere else.** The app connects to the servers you add, to iCloud for sync,
  and, only if you connect a Tailscale account for device discovery, to Tailscale's API. Adding a
  remote desktop, it reads the greeting on the typed address's Screen Sharing port (5900) once you stop
  typing, to tell a Mac, and does the same when a desktop saved as Remote Desktop is refused; it sends
  nothing there, so no sign-in starts. A link a
  terminal prints is opened only after you confirm it; a link to a 3D model is then downloaded from
  that address (http or https, at most 512 MB) and kept only if its bytes are a model's. On the Mac,
  Pull, Push, Fetch and Clone in the editor run the Mac's own git, which reaches the repository's
  remote with your git settings and keys (for a folder on a server, the server's git does). The Mac app
  also checks its update feed — Sparkle asks on its second launch whether to do so automatically,
  and installs only updates signed with the project's key. It has no analytics or
  telemetry. The editor's Markdown preview runs with a content security policy that
  allows no network access.

## Connections

- **SSH** host keys are pinned on first use, after you confirm them; a changed key stops the
  connection. Older algorithms (SHA-1 key exchange, AES-CTR) are off unless you turn them on for a
  host. RSA keys sign with `rsa-sha2-512`.
- **Databases** support TLS with certificate verification against system trust or a certificate
  you supply, and can be reached through the host's SSH connection instead. A direct connection
  with encryption off is allowed — a database on the same machine, or on a network you trust, is a
  legitimate choice — and the app says so where you set it up. Query history redacts literals
  unless you turn that off.
- **RDP** checks the server's certificate before any credential is sent: against system trust,
  or against a certificate you have pinned for that host and port.
- **VNC** to a Mac signed in with a Mac account is encrypted after sign-in: the app speaks the Mac's
  own Screen Sharing revision, whose session runs inside a record layer keyed by that sign-in. Any
  other VNC — a password alone, or a server that isn't a Mac — is not: those security types (none,
  VNC password) protect the password, not the session. If a Mac can't be reached in its own
  revision, the app says so and Reconnect connects unencrypted. Use VNC without a Mac account on a
  network you trust.
- **Pasting into a terminal** sends text only. Control characters are left out, as xterm leaves
  them out, so text copied from a web page can't end the paste early and have the rest run as typed,
  or press a key such as Control-O that runs the line. Text of more than one line, or longer than
  4,096 bytes, is shown for review before it is sent.

## Scripts and agents on the Mac

- **AppleScript.** The Mac app takes Terminal's AppleScript words, so an app you allow in System
  Settings ▸ **Privacy & Security** ▸ **Automation** can type into every terminal tab, this Mac's and
  those connected to other machines, and read them. macOS asks the first time each app sends a script.
  Each `do script` that types is logged with the sending app's name, how much it typed and into which
  tab, never the text. A script can't close a tab whose closing would stop what runs in it.
- **Scripts run in a tab.** A program in a terminal tab counts as Glass Power Tools to macOS. The app
  carries the hardened runtime's Apple Events entitlement so that such a program can ask to control an
  app, which macOS then asks you about, naming Glass Power Tools. The app sends no Apple events of its
  own.
- **Agent tabs** (beta) let a coding agent in a tab you allow (**Allow Coordination**) open, read,
  type into, wait for and close other tabs. Outside an allowed tab, glass refuses. **Add**, in
  **Settings** ▸ **Connections** ▸ **Agents**, writes glass's tools into that agent's own settings with
  the agent's own `mcp add`; nothing is added to an agent until you choose **Add** there or on a tab's
  notice, and **Remove** takes it out. glass tells the agent that a worker tab's permission prompts and
  questions are yours to answer, never its own; that is an instruction to the agent, not a lock.
- **Allow Coordination from another device.** Vision Pro, iPad and iPhone can turn **Allow Coordination**
  on or off for a terminal kept in tmux on a Mac, by running `glass device` over the terminal's own SSH
  connection. The request is signed (HMAC-SHA256) with a 32-byte key that only a Mac's app makes, kept in
  iCloud Keychain so your devices share it; it names the Mac and the run of the app it is for, counts once,
  and expires after five minutes. Which process asks counts for nothing, so an agent on the Mac, which can't
  read the key, can't allow a tab through `glass`, and a request it sees in the process list is spent once
  taken and refused by any other run of the app. The Mac checks again after opening the tab, leaves it as it
  was if more than 25 seconds have passed, and signs its answer with the same key; the device believes
  "done" only with that signature. The marker the Mac sets on an allowed tab's tmux session, for other
  devices' lists, is a display, never a permission, and the Mac's own switch is the final word. This is no
  wall against a program of yours that sets out to get around it: such a program can already rewrite the
  app's saved windows, where a tab's role is kept.

## The Mac app is not sandboxed

A terminal has to start your shell and reach your files, tools and SSH agent, which App Sandbox
does not allow. The Mac app therefore runs outside the sandbox, with the hardened runtime and no
runtime exceptions; its one resource-access entitlement is Apple Events, above. It is to be distributed outside the Mac App Store, signed with a Developer ID
and notarized by Apple. Its widget extension runs sandboxed: it reads only the summary the app writes
for the widgets (machine names, service kinds, times and counts) from an App Group of its own. The
Finder's toolbar button, its Quick Action and Share ▸ Send to a Machine are sandboxed extensions
too: they hold no credentials and make no connections, but leave the request (and any shared files)
in that App Group and open the app, which does the work. The iPhone, iPad and Vision Pro apps run in
their platforms' sandboxes.

## Third-party code

The SSH stack (Citadel and its fork of SwiftNIO SSH) and the RDP engine (RDPKit) are carried in
`Packages/` at recorded upstream commits, with every local change listed and explained in the
package's `PATCHES.md` or `GLASSDT-PATCHES.md`. Every dependency is pinned to an exact revision in
`Package.resolved`. See `THIRD-PARTY-NOTICES.md`.
