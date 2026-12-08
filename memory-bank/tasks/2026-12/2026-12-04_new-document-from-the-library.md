# A new document from the library's +, and ⇧⌘E off the Mac (0.4.692)

- **Asked (the owner, 2026-12-04):** "there's no GUI way to create a new editor. Verify?", then, on the answer: "do both:
  + menu with New Document. There's already a shift command E for editor. This need was on the duo with no keyboard."
- **Authorization:** the two changes, local; builds installed on his devices as usual. Nothing committed.
- **State:** built and verified on the simulators; Release 0.4.692 built for iOS and visionOS (macOS compile only, the
  Mac's + and menus unchanged). His iPhone, Duo and Vision Pro were "unavailable" to devicectl when the builds
  finished; `<work>/install-when-reachable-692.zsh` installed the iPhone and Duo when they came back
  (19:20, both read back 692). The Vision Pro stayed unreachable for its three hours and keeps 0.4.690. Uncommitted.

## What was there (the verification)

Checked twice, by me and by an independent agent from the source alone; both found the same. A blank document could be
had on every platform, but off the Mac only from Projects ▸ + ▸ New Document (`GlassEditorProjectsPanel.newOrOpenMenu`);
the library's own + was Add Host alone, the empty Projects screen offered only "Open a Project…", and no key opened one
(the `\.glassNewItem` ⌘N is consumed only by the Mac's `GlassShellFileCommands`). The Mac had File ▸ New Editor Window
(⇧⌘E), the palette, and Projects' +.

## What changed

- **The library's + is a menu off the Mac** (`GlassShellLibraryView.addMenu`): Add Host, then what is registered
  through `GlassCapabilityRegistry.registerNewItem` (`GlassLibraryNewItem`, a standalone hook like the editor's
  settings page, Projects and open sessions). The editor registers New Document (`GlassEditorRuntime.libraryNewDocument`
  → `show([prepareNewEditorWindow()])`, the code Projects' + already ran). A real menu, not a press-and-hold on Add
  Host: a hold hides what it offers (the Connect chevron's lesson). The Mac's + stays Add Host. Long-pressing the
  list's empty space is still Add Host alone.
- **⇧⌘E off the Mac** (`GlassEditorNewWindowKey`, declared in `GlassEditorScenes.swift`, so `MenuBarPlacementTests`'s one
  owner holds): once on each Connections window, outside the Duo's pages (`GlassPowerToolsApp.mainContent`), and on each
  editor window (the `WindowGroup`). An iPhone presents editors in place, so the Connections key covers them.
- **Unseen key buttons out of the accessibility tree.** Opacity 0 with `accessibilityHidden(true)` left a hidden key's
  button in the tree as a button of no size; so did `accessibilityElement(children: .ignore)` + hidden, and
  `accessibilityHidden` first. `.hidden()` takes it out and its key still lands (the four side by side, iPhone
  simulator). Applied to the new key and to the editor's own `EditorKeyCommands` (Find and Replace, Go to Line, text
  size…), which had the same defect.
- **UI tests:** `LibraryAddMenu.swift` (open the menu, then Add Host) for every test that pressed the toolbar's Add Host
  off the Mac; the orb test's "toolbar gone" check now looks for the menu (it would have passed vacuously).
  `EditorOnIPhoneUITests`: `testTheLibrarysPlusOpensANewDocument`, `testShiftCommandEOpensANewDocument` (also asserts
  the unseen buttons stay out of accessibility), and `projectsRow(in:)`, which scrolls the library list to the
  Projects row on a short screen (the iPad simulator's 407 × 581 window, the Duo's 669-point list).
  Unit: `GlassLibraryNewItemTests` (3).

## Validation

| Check | Result |
|---|---|
| iPhone 17 Pro sim: + menu, ⇧⌘E, Projects' New Document | pass (⇧⌘E 6 runs of 6 with no Shift first, 4 of 4 with) |
| Duo probe sim (two pages): same three | pass; filmed: menu on the library page, the Untitled editor on the second page, the library left in place |
| iPad sim: same three + `EditorKeyboardUITests` | 4/4 pass; a second ⇧⌘E inside the editor window opened a second editor ("showing" twice in one run's log), before `.hidden()` and again after it |
| Vision Pro sim (27.2): + menu, ⇧⌘E, the orb sheet test | pass; ⇧⌘E landed from the library (log "showing") |
| Add Host through the menu, iPhone: library suite 8, tag field, All Windows pane 6, a11y audit Add Host, phone tour, launch smoke | 18/18 pass; each went through the menu (taps counted in the logs) |
| Breaks caught | no New Document registered → + test fails; no key in Connections → ⇧⌘E test fails; the key back on opacity + `accessibilityHidden` → the accessibility asserts fail. Files restored, diff unchanged |
| SwiftPM: the new suite, `MenuBarPlacementTests`, `GlassOpenSessionTests` | 33 pass |

## Found on the way, not changed

- **The Duo simulator loses its first key after a launch.** ⇧⌘E first opened nothing in seven runs of eight (the log
  read had no "showing"); a touch first did not help; after a Shift press it landed four of four. The iPhone simulator
  took the first press every time, and nothing in the library handles keys itself. The test presses Shift first.
- **Vision Pro: Projects is not in the library's tab column.** Nine tabs (four categories, five panels); the 27.2
  simulator's column shows eight and ends at Tailscale's globe; Projects is in neither the screen nor the tree. Whether
  the column scrolls could not be checked (the visionOS runner cannot drag). It began when Tailscale became a panel.
  `testProjectsOpensANewDocument` fails on visionOS for this reason. A layout question for him; New Document is now in
  the + anyway.
- **Vision Pro: the editor's ⌘E / ⌥⌘F do not land in `EditorKeyboardUITests`,** with the old modifiers and with
  `.hidden()` alike (⌘Z and ⇧⌘Z do). Recorded since 2026-11-03 as the runner not delivering SwiftUI shortcuts; but
  ⇧⌘E from the library does land there, so it is the editor with its text view focused, not the runner as a whole.
- On the Mac, Projects' + compiles in the toolbar but no test shows it there (the agent's note); ⇧⌘E is the Mac's
  tested way in.
