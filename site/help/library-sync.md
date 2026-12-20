# Your library on all your devices

When you are signed in to iCloud, the hosts you add on one device appear on your others, and their passwords travel with them. A few things stay on the device where you set them. This page lists what syncs, what does not, and how to check that syncing is working.

## What syncs and what stays

| What | Where it goes |
|---|---|
| Hosts, their addresses, other names and collections | Your other devices, through your private iCloud database |
| Each service and its settings, other than secrets | Your other devices, with its host |
| Passwords, SSH key passphrases and private keys | Your other devices, through iCloud Keychain, encrypted so that only your devices can read them |
| SSH keys generated in the Secure Enclave | This device only |
| Services that sign in with a Secure Enclave key | This device only |
| The host for this device (**This Mac**, **This iPad**, **This iPhone** or **This Apple Vision Pro**) and its services | This device only |
| Favorites | Your other devices: hosts, and the services, projects, workgroups and folders in **Favorites**. The exception is the star on the device's own host (**This Mac** and the others), which stays on the device. |
| Terminal Workgroups | Your other devices, while **Sync terminal settings** is on (see [Workgroups](terminal-workgroups.md)) |
| Terminal themes and terminal preferences, including which theme or color scheme every terminal uses | Your other devices, while **Sync terminal settings** is on (see [Terminal settings](terminal-settings.md#edit-a-theme)) |
| Color schemes in **Terminal Themes** (`.terminal` files) | Your other devices, through **iCloud Drive ▸ Glass Power Tools ▸ Terminal Themes**, whether or not **Sync terminal settings** is on. Without iCloud Drive, this device only (see [Choose a theme or a color scheme](terminal-settings.md#choose-a-theme-or-a-color-scheme)) |
| Your own Focus Mode environments (3D rooms and 360° photos), and each room's fit and starting place | Your other devices, through **iCloud Drive ▸ Glass Power Tools ▸ Environments**; only Vision Pro shows them. Without iCloud Drive, this device only (see [Focus Mode on Vision Pro](terminal-sessions.md#focus-mode-on-vision-pro)) |
| The editor's **Projects** list: each project's machine and folder, its name and its text settings, never its files | Your other devices, through iCloud (see [How the list syncs](editor-projects.md#how-the-list-syncs)) |
| Your open terminal windows: each window's name and its tabs' names, machines and tmux sessions, and the name and kind of device (Mac, iPad, iPhone or Vision Pro) they're open on, never what's in them | Your other devices' **Active**, through your private iCloud database, while **Same Windows on Every Device** is on (see [Windows and sets, on every device](library-connect.md#windows-and-sets-on-every-device)) |
| Labels on each tmux session the app keeps: the name you gave its tab, the repository and branch it found, whether its bell rang, the agent tab that opened it, whether the Mac allows it coordination, and, while **Same Windows on Every Device** is on, the window it's in, its place there and the window's name | The machine the session runs on, as tmux options, read by every device that checks that machine |
| On a Mac, which of those windows Glass Power Tools has open, by their ids, and the app's process number | This Mac, in `~/Library/Application Support/Glass Power Tools/Open Windows`; your other devices read it over SSH when **Active** checks this Mac, and it lists no windows while **Same Windows on Every Device** is off |
| How many connections the device made, and how many minutes it was in use, each day of the last 30, per machine and kind of service, and the device's name (for **Your Library**'s overview) | Your other devices, through iCloud |
| The connection history itself (times of day), **Recent**, and which service **Connect opens** | This device only |
| Which machine in your library is this Mac (see [When a machine in your library is this Mac](library-browse.md#when-a-machine-in-your-library-is-this-mac)) | This Mac only |
| Window appearance (**Settings** ▸ **Appearance**) | This device only |

> [!NOTE]
> A service set to require authentication keeps its password protected by this device's biometrics. That password cannot leave the device, so another device asks you for it again.

## When the library syncs

The library syncs when the app opens, when you return to it, and when iCloud reports a change made on another device.

- **On Vision Pro, iPad and iPhone:** pull the host list down to sync now.
- **On Mac:** there is no pull-down gesture. The library syncs at the times above.

If you are not signed in to iCloud, or iCloud is unavailable, the library on this device keeps working on its own. Nothing is lost; it syncs the next time iCloud is available.

## Check the sync status

The foot of the library's sidebar shows the iCloud status in a few words:

- **Synced with iCloud** and a time, or **Syncing with iCloud…** while a sync runs.
- **Waiting to sync**: no sync has finished since the app opened.
- **Sign in to iCloud to sync**: this device isn't signed in to iCloud.
- **Check iCloud to sync**: your Apple Account needs your attention.
- **iCloud is restricted here**: iCloud is restricted on this device, so the library stays on it.
- **iCloud sync failed**: the last attempt failed. Only this one is shown in red.
- **On this device only**: this build doesn't use iCloud, for example one built from the source code. The App Store and TestFlight builds sync.

Choose it (**on Vision Pro**, the cloud) for the details: the status in more words, with what to do when there is something to do; how many records are in iCloud and how many were received and sent; and **Sync Now**.

Settings shows the same status in more words:

1. Open **Settings** and choose **Privacy**.
2. Under **On your other devices**, read **Host library**:
   - **Synced** followed by a time: the last sync finished then.
   - **Syncing…**: a sync is running.
   - **Waiting to sync**: no sync has finished since the app opened.
   - **Not signed in to iCloud**: sign in with your Apple Account in **Settings** (**System Settings** on Mac), and the library syncs.
   - **iCloud needs your attention**: check your Apple Account in **Settings** (**System Settings** on Mac); the library syncs once it can.
   - **iCloud is restricted on this device**: the library stays on this device.
   - **Not synced —** followed by a reason: the last attempt failed. The library on this device is unchanged.
   - **This build doesn't use iCloud**: the library stays on this device.

## When two devices disagree

- If you edit the same host on two devices, the most recent edit wins for the whole host.
- A favorite follows the most recent change on any device: removing one on your iPhone removes it on your Mac too. When favorites first sync, each device's favorites are kept together.
- If you delete a host on one device, it is deleted on the others, together with its services' saved settings and passwords. Editing it on another device doesn't bring it back; setting up a new service on it there does, so that service isn't lost.
- A service you remove from a host is removed on your other devices too.
- Records with the same name (case and a trailing `.local` don't matter), a name they share under **Also known as**, or the same address are shown as one host. If they don't disagree about the address, they are combined into one record the next time the library loads: when the app opens, when you return to it, when you pull the host list down, or with **Sync Now**. Where both have a service of the same kind and name, one is kept.

> [!TIP]
> If a host shows several addresses under **Address**, its records disagree about where the machine is. Edit the host and save one address to combine them.
