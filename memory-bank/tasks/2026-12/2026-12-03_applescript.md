# Mac: AppleScript, in Terminal's words (2026-12-03)

**Owner:** the coordinating agent. **Authorization:** the owner, 2026-12-03: "Can we take AppleScript instructions?",
showing a coding agent's script that checked `custom title of selected tab of front window` in Terminal before typing
into it. Asked which tabs a script may type into, of three choices he picked "Every tab, like Terminal": any app macOS
lets control the app can type into any tab, as with Terminal and iTerm2. Mac installs when ready (standing practice).

## Reuse

- The app had no scripting: no `NSAppleScriptEnabled`, no sdef, no `NSScriptCommand`.
- **The dictionary is Terminal's**, read from `/System/Applications/Utilities/Terminal.app/Contents/Resources/Terminal.sdef`
  on macOS 27.3: the same words with the same four-letter codes, so a script compiled against Terminal's terms reads
  here with the application's name changed.
- **Typing** reuses what Agent tabs and `glass send` use: a tmux tab's own control client
  (`processState.sendCommand`), else `tmux send-keys -l` and `Enter`; an SSH tab's `TerminalSession.sendCommand`.
- **New tabs** reuse the `.command` file path: a startup ticket (`MacStartupCommandBroker`, one line, 4 KB), the
  window's tab adder (`MacWorkspacePreviewRegistry.tabAdder`), or a new window through `GlassWindowOpener`.
- **Closing** reuses Close Tab (`following(windowID:)?.close`) and its `closeStopsWork` rule.
- **Reading** reuses tmux's `capture-pane` and the terminal's own buffer reader (`SwiftTermBufferText`), and the
  process table (`TerminalProcessTable`) for `busy`, `processes` and `tty`.

## Built

- `Platforms/macOS/GlassPowerTools.sdef` (new; valid against `/System/Library/DTDs/sdef.dtd`), and in the Mac
  `Info.plist`, `NSAppleScriptEnabled` and `OSAScriptingDefinition`. The project file filters the sdef to macOS.
- `Sources/GlassTerminal/macOS/MacScripting.swift` (new):
  - **Objects:** `GlassScriptWindow` and `GlassScriptTab`; the application's `windows` are the terminal windows, front
    to back, and its `tabs` every tab, so `tab id "…"` finds one in whichever window holds it.
  - **Commands:** `do script` and `do script in new tab`; a new tab or window is waited for (suspended Apple event)
    and returned.
  - **Refusals say why and what to do:** NUL; over 256 KB to type; over one line or 4 KB to start a tab; a full
    window; an SSH tab not connected; a tab with no terminal yet; closing a tab that would stop its work.
  - **The log:** each `do script`, new tab and close logs, at notice level, the sending app (read before a new tab's
    command is suspended), the length and the tab, never the text.
  - **Answers are the tab object** (`reply`, `answer(_:to:)`), never its specifier: see the VM below.
- `SwiftTermHostView.swift`: `historyRows` (every row kept, blank ones too), `screenLines`, `historyLines`, `grid`;
  a local runtime's `shellProcess`.
- `TerminalProcessTable.swift`: `terminalDevice(of:)`, `processNames(onTerminal:)` and `device(ofTerminal:)` (only a
  character device: any other file's `st_rdev` is 0, which is `/dev/console`'s).
- **Scripts run in a tab:** `macOS.entitlements` gains `com.apple.security.automation.apple-events` and the Mac
  `Info.plist` an `NSAppleEventsUsageDescription`. iTerm2 and Ghostty, both hardened, carry both (read from their
  signatures on this Mac); Terminal is a platform binary and needs neither.
- Help: `site/help/terminal-applescript.md` (new, in the registry after Agent tabs). Release notes: 0.4.689.

## Validation

- `MacScriptingTests` (20 tests):
  - **The dictionary:** valid against the DTD; each word shared with Terminal carries Terminal's code; each cocoa
    key, setter and handler exists; the entitlement and usage text are declared.
  - **The dictionary loaded into Cocoa scripting** (`_loadSuitesFromSDEFData:bundle:`, test only: the public
    `loadSuites(from:)` ignores sdefs): `do script` commands made from it type into the tab or the window's shown
    tab, answer with a tab whose specifier makes an Apple event descriptor, and carry -10000 and the reason when
    refused; a new tab's answer the same.
  - **A window of real controllers** with a stand-in tmux and tmux server: every word, typing, refusals, new tab,
    new window, close and lookup.
  - `TerminalBufferTextTests` gains two for `historyRows`.
- **Mutations:** 44 single-rule breaks (`tmp/follow-mutations/applescript.sh`), all bite.
  - Four didn't at first. Two rules did nothing (the shown title already starts with the given name, and a rename
    already turns blank into none): removed. The bounds test's frame had the same top either way: changed. The
    character-device guard matters, but no process here is on the console: split out and tested.
  - Six were added after the VM: the two answers, the tab or window `do script` types into, the entitlement and the
    usage text.
- **The whole suite:** 4,003 tests passed. His tmux sessions were 33 before and after every run.
- **The macOS VM** (macOS 26.6.2, real tabs in tmux 3.7c, osascript only):
  - **Found a crash.** The commands answered with a tab's specifier; AppKit asks the result for its own specifier to
    make the reply, got none and raised. On the main thread AppKit caught it (the text had been typed; AppleScript
    showed -1708); inside the Task that answers a new tab it ended the app. Fixed: the answer is the tab object.
  - **After the fix, every word worked:** windows and tabs read; custom title set and read; `busy` true while `sleep`
    ran, with processes zsh and sleep, false after; contents and history; a new tab ran its command and was
    selected; `do script` without `in` opened a window; selection, `tab id`, close and bounds; the refusals came back
    with their messages. No crash report after the fix.
  - **`contents of` a variable gives back the tab, in Terminal too** (run side by side in the VM): AppleScript's own
    `contents`. The help says to name the tab in full.
  - **`do script in new tab` is new in macOS 27's Terminal** (2.15 on macOS 26 lacks it); ours compiles on 26 in
    four phrasings.
  - **Who macOS asks for:** osascript over SSH is asked for as `sshd-keygen-wrapper`; osascript in a Glass tab as
    Glass Power Tools itself ("Glass Power Tools wants access to control Glass Power Tools"), recorded under the
    bundle ID. The VM enforces Automation prompts though SIP is off.
  - **The entitlement:** re-signed ad hoc with the hardened runtime, tccd logged "requires entitlement
    com.apple.security.automation.apple-events but it is missing" without it and "allow prompt: Allow" with it; in
    this VM (SIP off, ad hoc) it prompted both times, so whether its absence refuses scripts on a Developer ID build
    is not shown here. Added on iTerm2's and Ghostty's precedent. The usage text didn't show in the prompt.
- **Installed:** Mac 0.4.689 (Release, Mac only) at 12:50. It reads back 689 and runs, no crash report, the
  entitlement in its signature, its sdef valid, `sdef` lists both commands; tmux 33. No script was sent to his app.

## Open

- His first real script: osascript from his terminal or an agent will be asked for once by macOS.
