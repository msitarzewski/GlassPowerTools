# A terminal's selection reaches every Service

**Asked for:** 2026-12-27. Another app's Service, chosen on text selected in a terminal, said it was sent nothing. "Just fix
it, I'll test it later."

## Cause
AppKit asks whether a view can send text by the modern type (`public.utf8-plain-text`), then may ask for the text by its
legacy name (`NSStringPboardType`). `MacTerminalContextMenu` answered the modern name only, so the Service was offered and
then given nothing. The test asked by the modern name alone.

## Fix
`Sources/GlassTerminalEmulator/MacTerminalContextMenu.swift`: `servesSelection` and `writeSelection` take either name. A
Service that returns text is still refused. The text is written as `.string`, as before. Mac only.

## Validation
- `MacTerminalContextMenuTests`, both names offered and written, a picture type refused: fails on the old code (3 issues),
  passes with the fix.
- Full unit run: 4268 tests passed. 0.4.730 on the Mac, read back.
- **Not tried by us:** a real Service chosen from the menu in the app. The owner said he will test it.
