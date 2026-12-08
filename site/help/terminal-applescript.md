# Script terminals with AppleScript

On the Mac, Glass Power Tools takes Terminal's AppleScript words. A script written for Terminal, whether yours, a shortcut's or one a coding agent writes, runs here with the application's name changed to **Glass Power Tools**. It can type into a tab, open a tab running a command, read what a tab shows and whether something runs in it, name a tab and choose the one a window shows.

```applescript
tell application "Glass Power Tools"
    set deploy to selected tab of front window
    if custom title of deploy is not "deploy" then return "The deploy tab isn't in front."
    do script "make deploy" in deploy
    delay 1
    repeat while busy of deploy
        delay 1
    end repeat
    return contents of selected tab of front window
end tell
```

## Allow an app to control Glass Power Tools

The first time an app sends Glass Power Tools a script, macOS asks whether to let it control Glass Power Tools, naming the app that runs the script: Script Editor, Shortcuts, or the terminal app where `osascript` runs. Each is asked once. Your answer is kept in System Settings ▸ **Privacy & Security** ▸ **Automation**, where you can change it.

A script run in one of Glass Power Tools' own tabs, such as a coding agent's `osascript`, is asked for as Glass Power Tools itself: macOS asks whether *"Glass Power Tools" wants access to control "Glass Power Tools"*, or whichever app the script controls, as it does for scripts run in iTerm2 or Ghostty.

An app you allow can do what a script for Terminal can do there: type into every terminal tab, this Mac's and those connected to other machines, and read them. Only allow apps you trust with your terminals.

## What a script can use

| Object | Words |
|---|---|
| **application** | `windows` (the terminal windows, front to back), `tabs` (every tab of every terminal window), `frontmost`, `name`, `version` |
| **window** | `tabs`, `selected tab`, `name`, `id`, `index`, `bounds`, `frontmost`, `miniaturized`, `visible` |
| **tab** | `custom title`, `contents`, `history`, `busy`, `processes`, `tty`, `number of rows`, `number of columns`, `selected`, `name`, `id` |
| **commands** | `do script`, `do script in new tab`, `close`, `count`, `exists`, `quit` |

Script Editor's **File** ▸ **Open Dictionary…** shows each with what it means.

- **custom title** is the name you gave the tab, or the title it shows when you gave it none. Setting it names the tab; setting it to `""` gives the tab back its own title.
- **contents** is what the tab's screen shows; **history** is everything its terminal keeps, a terminal kept in tmux included, and longer than the window has seen. Each row ends with a line break.
- **`contents of` a variable gives back the tab**, as it does in Terminal: AppleScript reads `contents of` a variable as the variable's own contents. Name the tab in full, as in `contents of selected tab of front window` or `contents of tab id (id of deploy)`.
- **busy** is true while a program other than the shell has the terminal. **processes** lists the programs running on the tab's terminal; **tty** is its terminal device. For a tab connected to another machine, `processes` names the program running there when tmux on that machine says, and `tty` is `missing value`: the terminal is on that machine.
- **selected** is true for the tab its window shows. Setting it, or a window's `selected tab`, shows that tab.
- **name** is the title the tab shows. **id** stays with a tab when it moves to another window, so `tab id "…"` finds it wherever it is.
- A tab's words are its focused pane's, when the tab is split.

## Type into a tab

`do script "text" in tab` types the text and presses Return, as if typed at the keyboard. `in` takes a tab or a window, which means the tab the window shows. Without `in`, it opens a new window running the command, as Terminal's does.

- It types into whatever runs there: a shell, an editor, or an agent asking a question. Nothing waits for a prompt first, as in Terminal.
- A tab connected to another machine has to be connected. One still opening says to try again in a moment.
- Text up to 256 KB, without NUL characters. A longer text is refused, with the reason; send it in parts.

## Open a tab

`do script in new tab "command" next to window` opens a tab in that window, or in the window of the tab given, and starts the command in it, as a `.command` file starts. Without `next to`, the tab opens in the terminal window in front, or in a new window when none is open. Without a command, it opens a shell.

A new tab starts with one line, of at most 4 KB. For more, open it with the first line, then type the rest with `do script … in` the tab it returns.

## Close a tab or window

`close tab` closes it as **Close Tab** does: a terminal kept in tmux keeps running, and you can pick it up again from **Active**. A tab whose closing would stop what runs in it, such as a basic terminal outside tmux, isn't closed by a script: close it in its window, which asks first. `close window` closes the window as its close button does.

## What's left out

Terminal's settings sets (its profiles), `make new window` and `make new tab` aren't here: `do script` without `in`, and `do script in new tab`, open them. The windows are the terminal windows only; the library, databases, desktops and the editor aren't scriptable yet.

## A record of what was typed

Each `do script` that types is logged with the app that sent it, how much it typed and into which tab, without the text. Open the Console app, search for `subsystem:com.glasspowertools category:AppleScript`, and choose **Start**.
