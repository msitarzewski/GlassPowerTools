# Let terminals reach protected folders and apps

macOS keeps some of your folders, other apps' data and control of other apps behind permissions you give one app at a time. Programs you run in a local terminal on the Mac, such as your shell, `git`, a backup tool or a coding agent, use Glass Power Tools' permissions: macOS asks in the name of **Glass Power Tools**, and your answer covers every local terminal. A program in a terminal doesn't get an entry of its own in System Settings; what it does counts as Glass Power Tools. Terminals connected to other machines aren't affected, because their programs run on those machines.

One exception: if tmux was already running when you turned tmux on or updated the app, for example one you started in another terminal app, Glass Power Tools uses it as it is, and terminals in it have the permissions of the app that started it until that tmux ends. See [Running in the background](terminal-tmux.md#running-in-the-background).

Glass Power Tools itself needs none of these permissions. Give only what the programs you run need.

## Desktop, Documents, Downloads and other folders macOS asks about

The first time a program in a terminal opens your Desktop, Documents or Downloads folder, iCloud Drive, or a removable or network volume, macOS asks: *"Glass Power Tools" would like to access files in your Documents folder.* The program waits for your answer.

- **Allow**, and the program carries on. So can every program in any local terminal from then on.
- **Don't Allow**, and the program is told "Operation not permitted".

Your answers are kept in System Settings ▸ **Privacy & Security** ▸ **Files & Folders**, under Glass Power Tools, where you can change them. They last through quitting and updating the app.

## Other apps' data

Folders that hold other apps' data, such as Mail's, Messages', Safari's and Notes', are refused with "Operation not permitted", and macOS doesn't ask. On macOS 27.3 and later, give Glass Power Tools just the folder a program needs:

1. Open System Settings ▸ **Privacy & Security** ▸ **Files & Folders**.
2. Click the Info button ⓘ beside **Glass Power Tools**. If it isn't in the list yet, click **+** below the list and choose it in Applications first.
3. Under **Access to Protected Folders**, click **+** and choose the folder. To type its path, such as `~/Library/Mail`, press ⇧⌘G. Choose the folder itself rather than one above it: macOS refuses a folder that holds too many others.
4. Click **Continue**, then **Allow**, enter your Mac's password and click **Modify Settings**, then click **Done**.

Programs in your terminals can open that folder at once, without restarting the terminals. To take access away, turn the folder's switch off or select it and click **−**.

Before macOS 27.3, these folders need Full Disk Access.

## Full Disk Access

Full Disk Access lets an app read, change, delete and export everything on the Mac, other users' files included. Apple designs it for backup and security software, and on macOS 27.3 System Settings offers to choose folders instead. Prefer folders. If a program you run in a terminal does need the whole disk:

1. If you keep local terminals running with tmux, end them first, with whatever is running in them: Settings ▸ **Terminal** ▸ **tmux** ▸ **End All Local Terminals…**. That includes tmux sessions you started in another terminal app. These terminals run in a background process that keeps going when the app quits (see [Running in the background](terminal-tmux.md#running-in-the-background)), and macOS finishes turning on Full Disk Access only when the app starts again.
2. In System Settings ▸ **Privacy & Security** ▸ **Full Disk Access**, click **+** and choose Glass Power Tools in Applications.
3. On macOS 27.3, click **Bypass System Protections** (**Choose Folders** gives it folders instead), confirm each thing the app will be able to do, click **Turn On Full Disk Access**, enter your password and click **Modify Settings**.
4. When macOS asks you to quit Glass Power Tools, click **Quit Now** and open it again, or, before macOS 27.3, **Quit & Reopen**.

To narrow Full Disk Access you already gave to a few folders, select Glass Power Tools in the list and click **−**, then add it again with **+** and click **Choose Folders**. Turning Full Disk Access off takes effect once the app quits and, for terminals in tmux, once they end.

## Controlling other apps

- **Automation.** A script run in a terminal, such as `osascript`, asks to control another app as Glass Power Tools. See [Script terminals with AppleScript](terminal-applescript.md#allow-an-app-to-control-glass-power-tools).
- **System & App Protection Override.** On macOS 27.3 and later, a program that controls other apps or the Mac as you would, or reads what other apps show, needs this permission. It took over that part of what the Accessibility setting did, which is now for assistive apps such as screen readers. Before 27.3 the setting is **Accessibility** (macOS 26) or **Device Control and Data Access** (macOS 27.0 to 27.2).

To give it on macOS 27.3:

1. In System Settings ▸ **Privacy & Security** ▸ **System & App Protection Override**, click **+** and choose Glass Power Tools in Applications (**Choose App…**). If a program has asked for it, Glass Power Tools may be under **Recently Requested**.
2. Click **Choose Apps** and choose only the apps the program needs to control. **Override System Protections** lets it control the whole Mac and every app.
3. Beside each app, choose **Ask First**, so you're asked before it's controlled, or **Always**, which asks for your password. Then click **Done**.

While a program uses this permission, the Mac shows it in the menu bar. A Live Activity can show too: it's a switch in Glass Power Tools' Info.

## Terminals without tmux

A basic terminal, outside tmux, runs in the app itself rather than the background process. It has the same permissions and macOS asks the same way. After turning on Full Disk Access, quitting and opening the app again is enough.
