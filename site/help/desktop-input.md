# Keyboard, pointer, clipboard and audio

This page covers typing into a remote desktop, the **Keys** menu and arrow pad, pointing and clicking on each device, sharing the clipboard, and hearing the remote computer's sound.

## Type on the remote computer

With the desktop focused, a hardware keyboard types directly into the remote computer. Letters, numbers and symbols arrive as the characters you typed. Keys pressed with Control, Option or Command, and keys such as the arrows, function keys, Delete and Return, arrive as the keys themselves.

- Control sends Ctrl, Option sends Alt, and Command sends the Windows key (the Super key over VNC). To a Mac, Option arrives as Option and Command as Command.
- Caps Lock on the remote computer follows your keyboard.
- Press ⇧⌘Esc to take the keyboard back from the desktop, for example to use a shortcut in this app. Click, tap or pinch the desktop to give it the keyboard again.

**On iPad and iPhone**, **Keyboard** (the keyboard symbol) in the bar at the bottom of the window shows the on-screen keyboard. While it is up, the bar above it takes the place of the bar at the bottom, and **Hide Keyboard**, first in that bar, puts it away.

> [!NOTE]
> Over VNC, characters that have no VNC equivalent are skipped when you type or send text.

## Keys that are hard to type

For keys your keyboard lacks, or when you have no keyboard, the desktop window has a **Keys** menu and an arrow pad (**Arrows**). They are in the row of controls below the window on Apple Vision Pro, and in the bar at the bottom of the window on Mac, iPad and iPhone (on Mac, **Keys** only). On iPad and iPhone, while the on-screen keyboard is up, the bar above it has them instead, with **Tools**, which holds the window's **Settings** and **Clipboard**, and **Hide Keyboard**. **Keys** is a symbol in the bar above the keyboard, and in the bar at the bottom on iPhone and in a narrow iPad window.

**Keys** has:

- **Type Text…** (Apple Vision Pro and Mac): opens **Send Text**. Type text and choose **Send** to type it on the remote computer.
- **Escape** and **Tab**.
- **For the Next Key**: **Control**, **Option**, **Command** and **Shift**. Turn on one or more, and they are held down for the next key you send from **Keys**, the arrow pad or the on-screen keyboard, then let go. While any are on, the menu's name says which, for example **Keys: Control**. With **Command** on, typing `c` on the on-screen keyboard sends ⌘C to a Mac; with **Control** on, it sends Ctrl-C to Windows.
- **Navigation**: the arrow keys, **Home**, **End**, **Page Up**, **Page Down** and **Forward Delete**.
- **Function Keys**: F1–F12.

Drag on the arrow pad to send arrow keys: one for each short step, along the direction you first move, back as well as forward. Keys turned on under **For the Next Key** are held for the whole drag, so with **Shift** on, the drag selects as it goes.

**Control–Alt–Delete**, in the **Clipboard** menu, sends Control-Alt-Delete, for example to reach the Windows sign-in or security screen.

## Point and click

**On Apple Vision Pro**, look at a point and pinch to click there. What a pinch does after that depends on the computer:

- **A Mac (Screen Sharing):** pinch and drag to scroll what you pinched over; the content follows your hand. To drag instead — to select text or move a window — pinch, hold still for half a second, then drag. Turn your palm toward you and pinch to right-click.
- **Windows and Linux (Remote Desktop):** pinch and drag to drag.

A connected trackpad or mouse also works, with its own clicks, right-click and scrolling.

**On Mac:** the mouse or trackpad moves the remote pointer. Left, right and middle buttons, the back and forward buttons, and vertical and horizontal scrolling are sent. Over VNC the forward button is not available.

**On iPad and iPhone:** choose how touch works in **Desktop Settings** > **This Window** > **Touch** > **Pointer**:

- **Trackpad** — the default on iPhone, iPhone Duo included whichever way it is held, and in a narrow iPad window. The faster you drag, the further the pointer goes. Drag anywhere to move the pointer, tap to click where it sits, and tap with two fingers to right-click. Tap, then drag, to move something. If the remote computer does not draw a pointer, the app draws one so you can see where it is.
- **Direct Touch** — the default in a full-width iPad window. Touching the screen presses the button at that point, which suits a large screen or Apple Pencil. A two-finger tap does not right-click here; use **Trackpad**, or a connected mouse or trackpad.

**On iPhone Duo, half open and standing like a small laptop**, the remote screen has the top half's full width, from just below the screen's rounded corners down to the fold, and the bottom half has a keyboard and a trackpad at once. There is no status bar; the toolbar's controls are small, in the band above the remote screen: the back button, the desktop's name, **Settings**, **Clipboard** and ⚡. Folding it half open brings them up. A desktop that can change its size, such as Windows and most Linux desktops, is resized to fill the half. A Mac's screen keeps its own shape, so it has black above and below.

- **The keyboard** sends each key as the remote computer's own keyboard would, so shortcuts work: **ctrl**, **alt** and **win** (on a Mac over VNC, **ctrl**, **opt** and **⌘**) and **⇧** are held for the next key, and light up while they are. **fn** turns the number row into F1–F12 and the arrows into Home, Page Up, Page Down and End for the next key. Hold **⌫** or an arrow to repeat it.
- **The shortcut buttons** beside the trackpad start as Copy, Undo and Select All (Ctrl+C, Ctrl+Z and Ctrl+A on a PC; ⌘C, ⌘Z and ⌘A on a Mac). To change one, touch and hold it until it says **Type…**, then type the keys you want on the keyboard, for example **ctrl**, **⇧** and **t**. Shortcuts are kept on this device, apart for PCs and Macs. **esc** is beside them.
- **The trackpad:** one finger moves the pointer, a tap clicks, tap then drag drags, two fingers scroll, and a two-finger tap right-clicks; each click is felt.

Between the fold and the keys, a strip shows the connection's state, **Keys**, **Magnifier** and the arrow pad. **Show Keyboard**, at the strip's start, brings up the iPhone's own keyboard for typing text, with its dictation; **Keys and Trackpad** goes back.

In both modes, two fingers scroll the remote desktop, and a connected trackpad or mouse moves the pointer when you hover. The choice is this desktop window's, kept on this device. To choose for every desktop window, use **Pointer** in **All Desktops** (the same as **Settings** > **Desktops**), where **Automatic** chooses as described above. See [Give a desktop window its own settings](desktop-sessions.md#give-a-desktop-window-its-own-settings).

### Magnify what is under the pointer

**On iPad and iPhone:** tap **Magnifier** (the magnifying glass), beside the arrow pad below the remote screen, above the keyboard, or in the strip below an iPhone Duo's fold. A round lens stays on the pointer and follows it, showing the remote screen two and a half times larger, in the remote computer's own detail. Clicks go where the pointer is, in the middle of the lens. With **Direct Touch** the lens sits above your finger. While you type on the device's own keyboard the lens steps aside, and it comes back when you move the pointer or put the keyboard away. Tap **Magnifier** again to put it away.

## Share the clipboard

Turn on **Share clipboard** in the service's **Advanced** settings to share the clipboard with the remote computer. It is off by default.

- **Over RDP**, a copy carries its text, formatting (HTML and rich text) and images, both ways. Something copied on the remote computer is on this device's clipboard straight away.
- **On Mac**, something you copy here reaches the remote computer when its window becomes active, and whenever you copy again while it is. **On iPhone, iPad and Vision Pro**, choose **Send Clipboard** in the **Clipboard** menu, because the system asks before an app reads another app's copy.
- **Copy Remote Clipboard** in the **Clipboard** menu puts the remote computer's latest copy on this device's clipboard again.
- **Sync Automatically**, at the top of the **Clipboard** menu, is on unless you turn it off. Off, copies no longer cross by themselves, in either direction: **Send Clipboard** and **Copy Remote Clipboard** still move one when you choose them. It takes effect at once and is remembered for the desktop; the service's settings have it too, as **Sync clipboard automatically**.

With **Share clipboard** off, the menu says so — "Clipboard sharing is off for this desktop. Turn on Share clipboard in its service settings, then reconnect." — and offers **Type Clipboard Text** instead, which types this device's clipboard text into the remote computer as keystrokes.

Files are not shared through the clipboard. Over VNC only text is shared. With a Mac signed in with a Mac user name, any text is shared, through the Mac's own pasteboard. A Mac reached with only a VNC password, or connected unencrypted in the standard protocol, shares no clipboard. With other VNC servers the clipboard is limited to Western European (Latin-1) characters; other characters are dropped.

## Hear the remote computer

Turn on **Remote audio** in the service's **Advanced** settings to play the remote computer's sound on this device. It is off by default, and it is for RDP only. Your microphone is never sent to the remote computer.

A Mac in **High Performance (Experimental)** sends its sound with its picture, and it plays without **Remote audio**; see [High Performance from a Mac](desktop-display-and-scaling.md#high-performance-from-a-mac-experimental).
