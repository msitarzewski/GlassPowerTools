# Choosing several files in the Editor, and deleting them

**Asked:** 2026-12-23: "The Editor needs the full Apple UX patterns for file selection (command-click, shift-click to
multiselect, etc.). Use case... I want to delete (move to trash?) two files in the project view."
**State:** implemented and tested 2026-12-23, committed 2026-12-24, in 0.4.728 on the Mac, Duo and headset (read back). Decision D128.

## What was there
The file list held one selection, and each row had a tap gesture of its own, which took the clicks AppKit picks several
rows by. Nothing in the editor could delete a file.

## What changed
- `GlassEditorWorkspace.sidebarSelections` is a set; `sidebarSelection` is the one thing selected, if it is one.
  `GlassEditorFileSelection.swift` holds what a menu acts on, what leaves the selection, deleting, and undo.
- No gesture on a row, on any platform. The list picks; its primary action opens (Mac) or shows (elsewhere; a second tap
  within 0.4 s keeps the file). The precedent is the Mac terminal sidebar (`MacWorkspaceView.swift`).
- Mac: File ▸ Move to Trash (⌘⌫), there and holding its key only while the file list has the keyboard; ⌘Z and ⇧⌘Z.
- iPhone, iPad, Vision Pro: Select in the list's footer and in a row's menu.
- `GlassEditorFileAccess` can delete, and move to the Trash on a Mac. A server's goes through
  `GlassHostDirectoryLister.remove`: links deleted, never followed; a listed name that isn't one path component stops it.

## Found on the way
- `onKeyPress` never got ⌘⌫ in the Mac's list; a menu item does.
- After two open files went, the list selected the file that came to the front, so a second ⌘⌫ would have trashed it. The
  list no longer follows the front file while files are being deleted.
- `testAPictureOpensAsItselfAndMarkdownPreviews` looked for the diagram's words; since Mermaid 13 it is one picture to
  accessibility. The test looks for that.

## Validation (2026-12-23)
- Passed: every unit test; the visionOS simulator build; UI tests on the Duo, iPad and Vision Pro simulators (select two,
  Cancel, delete; on the iPad one tap shows a file and two keep it).
- macOS VM, real clicks and keys: click, ⌘-click, ⇧-click across folders, right-click on the selection, double click, ⌘⌫,
  ⌘Z, ⇧⌘Z, ⌘⌫ twice, ⌘⌫ in the text (edits the text, no file goes).
- Seen to fail on broken code: 15 breaks in the unit tests, and the Duo and iPad UI tests. Vision Pro's test was not run
  against a break.
- **Not seen:** ⌘ and ⇧ on an iPad. In the iPadOS 27.2 simulator not even a bare SwiftUI list picks a second row by them
  (control app, 2026-12-23). A delete on a real server: only against an SFTP server in memory. A disk with no Trash:
  only in a unit test. Any real device.
- Two UI tests can't reach the Editor on Vision Pro, whose library doesn't show Projects (open, `activeContext.md`).
