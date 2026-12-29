# Perplexity among the recognised agents

**Asked for:** 2026-12-26, "let's add perplexity to the detectable agents before we do this" (before 0.4.729 is committed
and installed).
**State:** committed and pushed 2026-12-26 (`256eab91`). 0.4.729 is on the Mac and the Duo (read back); the Vision Pro got
it within 0.4.731 on 2026-12-27. No release.

## What it does
- A terminal running Perplexity's own CLI (`perplexity`, github.com/perplexityai/perplexity) shows its mark, in `#22B8CD`
  (Lobe Icons' mark and the colour beside it), wherever other agents show theirs, on every device.
- Its tab says working, needs you, done or failed, read from the title it sets: `…`, `?`, `✓`, `✗`, a space, then the
  session's name. A title without a mark says nothing, never "at rest".
- Not taken for it: `pplx` (its search API's command), `llama-perplexity`, and Python scripts or modules named `perplexity`,
  which measure a language model.

## Found
- Perplexity 2026.12.25 knows OSC 7501. It asks beside DA1 and reports only when answered at once; an answer 0.3, 1 or 3 s
  late changes nothing. tmux drops the question, and there is no switch to report anyway, so in tmux only the title says it.
- Without tmux it is answered at once, reports for itself, and its title is then not read.
- `TerminalScreenRules.titleMarks` holds the marks. The title is the last one heard, or the one tmux keeps when nothing was
  heard in the last 3 s: an app reopened, or another device, gets no title sent again.
- glass's delivery (a paste, then Return by itself) is taken as sent; text and Return in one write is not.

## Checked
- Full unit run: 4268 tests passed. Seven breaks made on purpose, each failing its test.
- The app in the macOS VM: the real CLI, signed out, gets its mark. Its states came from a stand-in of the same name setting
  the same titles: working, needs you, done, failed, the program ended, and the app reopened with the titles already set.
- **Not tried:** a real signed-in turn; a tab over SSH, or on iPhone, iPad and Vision Pro (the same code, built only).

## Not possible, or not done
- Its MCP connectors must be remote (`https://`), so glass's tools can't be added to it in Settings ▸ Connections ▸ Agents.
- No Plan Limits ring: not looked into.
