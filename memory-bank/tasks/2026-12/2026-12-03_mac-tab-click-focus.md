# Mac: a tab clicked in the sidebar gives the keyboard to its terminal (2026-12-03)

**Owner:** the coordinating agent. **Authorization:** the owner, 2026-12-03: "sometimes when I click a tab on Mac … the
content side of the tab doesn't get focus... so when I use the down arrow to answer Claude for example, it moves the tab
focus to the next tab! Can we focus the terminal side on tab click?" Mac installs when ready (standing practice).

## Cause

- The sidebar's `List` (`MacWorkspaceView.tabList`) takes the keyboard on every click. Until now only the shown tab's
  terminal took it back, as its view appeared: `SwiftTermHostModel.focus()` tries three times over about 150 ms and
  needs the terminal's view in the key window by then. The detail is `.id(selected.workspaceID)`, so a click on
  another tab makes a new view and tries. A click on the tab already shown makes nothing new and never tries.
- **Reproduced in the macOS VM** on the build installed there before the fix (Nov 23). The demo window was
  `--demo-open terminal-carousel` (five tabs); each click was followed by ↓. A blue row means the list has the
  keyboard; a grey one means it doesn't. A click on the tab shown failed 2 of 2 times; a click on another tab failed
  1 of 4 (`xcodebuild` was loading the Mac). Each failure moved ↓ to the next tab.

## Built

- `Sources/GlassTerminal/macOS/MacSidebarClickFocus.swift` (new): a watcher view behind the sidebar
  (`macSidebarClickFocusesTerminal`) with a local monitor for left mouse-downs and keys in its window.
  - **What starts it:** a plain click in the sidebar (one click; no ⌘, ⇧ or ⌃).
  - **What it does:** for 1.5 s after the button comes up, every 50 ms, it asks the shown tab's terminal for the
    keyboard whenever the list or nobody has it. A first take isn't enough: on a click on the tab already shown, the
    list took the keyboard after the terminal had it (the VM's log, first version).
  - **What it never takes from:** anything else (`.elsewhere`).
  - **What ends it:** a tab's name field (`NSText` in the sidebar), any key, another click, or a press held over
    10 s.
  - **Logging:** giving up with the window key logs at notice level, so it stays in the log on his Mac. A take logs
    at debug level.
- `SwiftTermHostModel.focusNow()`: one synchronous try that says whether the terminal has the keyboard.
- `MacWorkspaceController.focusedTerminalModel`: the focused pane's model, local or SSH; looking it up starts nothing.
- `MacWorkspaceView`: the watcher on the sidebar, which does nothing while the overview is up.
- `Tools/Screenshots/macvm/vmtool.swift`: `doubleclick x y` (the second click carries a click count of 2).
- Help: `site/help/terminal-sessions.md`, the Mac sidebar paragraph.

## Validation

- `MacSidebarClickFocusTests` (15 tests): which clicks start it, each step of the policy, and who has the keyboard in
  a real `NSWindow` that is never shown. Includes a list taller than the sidebar, and a field whose field editor has
  the keyboard. All 14 rules bite (`tmp/follow-mutations/sidebar-focus.sh`).
- **The macOS VM, after the fix:** every click left the row grey (6 of 6, including two on the tab already shown), and
  every ↓ left the selection alone. The log said the terminal took the keyboard back once per click.
- **Double-click rename, tried in the VM:**
  - A baseline build (watcher present, never taking) renames on a double-click of the tab already shown. It does not
    on a tab not yet shown, because the first click switches tabs and that tab's terminal takes the keyboard in
    between.
  - With the fix, a double-click on the tab already shown still opens the name field, and a typed name is saved on
    Return.
  - **Rename Tab…** from the tab's menu works.
- The whole suite: 3,981 tests passed (the 3,966 before, plus these 15). His tmux sessions were 33 before and after.
- **Installed:** Mac 0.4.688 (Release, Mac only), at 09:40 on 2026-12-03. It read back 688 and is running, with no crash report and tmux at 33/33. The headset and iPhone stay on 0.4.687.

## Open

- After a rename is saved, the list keeps the keyboard (blue row), as it did before. Not part of this ask.
