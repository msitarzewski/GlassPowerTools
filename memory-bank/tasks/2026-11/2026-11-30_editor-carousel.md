# Carousels in the editor's Markdown preview (2026-11-30)

**Ask, his words:** "What happened to the renderer!?" (an agent's Markdown artifact whose screenshots showed as a code
block), then "yes, side by side carousel - check to see if this is actually documented anywhere?"

**Owner:** this session. **Authorization:** his words above: the local change; committed and pushed at his word 2026-12-01, not released.

## What it was
Nothing had changed: the file held Antigravity's carousel, a block fenced with four backticks and the language
`carousel`, slides split by `<!-- slide -->` lines. The preview (GitHub-flavoured Markdown) had always drawn any fence
but `mermaid` as code.

## Where it's documented
- Only inside Antigravity: the artifact instructions its CLI (`agy`) gives its model, "Use ````carousel syntax with
  `<!-- slide -->` HTML comments to display related markdown snippets sequentially (before/after comparisons, UI
  progressions, alternative approaches, walkthroughs). Four backticks enable nesting code blocks within slides", its
  example an image slide and a fenced code slide; and the CLI's changelog, 1.1.12: carousel blocks and alert callouts
  "previously showed as raw markup" in its own artifact viewer. Read from the installed binary's strings.
- Not in its public docs: web searches found only general pages on artifacts and walkthroughs.

## Built
- `GlassEditorMarkdownHTML`: a `carousel` fence becomes `<div class="carousel">` of `<div class="slide">`s, each slide
  formatted as Markdown of its own; split at `<!-- slide -->` lines but not inside a fenced block a slide holds; empty
  slides left out; `role="group"` with `aria-roledescription` carousel and slide, and "N of M" labels.
- Stylesheet (`GlassEditorPreviewPage.stylesheet`): a strip that scrolls sideways, snapping a slide at a time, each
  slide 85% of the width so the next shows at the edge (a lone slide the full width), each as tall as its own content
  (top-aligned: the first look in the VM stretched every slide to the tallest), pictures at most 60% of the pane's
  height.
- Help: `editor-preview-and-viewers.md`, the list's Markdown line and a *Carousels* section.
- Images load as any preview image: absolute paths through the preview scheme, within the project or the file's
  folder; Antigravity's images sit beside its artifact. A `file://` image URL would still be refused (the page's
  policy allows the preview scheme and data only).

## Checks
- Unit (`GlassEditorPreviewTests.carousel`): slides, an empty one dropped, a marker line inside a slide's fenced block
  kept as code, another fence name left as code, an empty carousel nothing. Each part shown to fail without it
  (the branch: 8 expectations; the fence tracking: 5, after the sample's marker was moved onto a line of its own, where
  the first sample had it inside a string and didn't bite; the empty-slide filter: 4). 268 editor tests pass.
- VM (throwaway copy, the Debug build): a sample in Antigravity's form with three of the site's public screenshots and
  a code slide, opened in the editor with Show Preview: the strip with the next slide at the edge, the code slide as a
  code block, the tall portrait slide on its own height after the fix. VM stopped and reset.
- Site build: 9 pages, 42 help pages; the section's anchor and nested example render.

## Callouts (his "yes, do the callouts too, then build it")
- `GlassEditorMarkdownHTML.alert(in:)`: a quote whose first line is `[!NOTE]`, `[!TIP]`, `[!IMPORTANT]`, `[!WARNING]`
  or `[!CAUTION]`, alone on it, any case, becomes `<div class="markdown-alert markdown-alert-…">` with a title
  paragraph, the rest of its first paragraph and its later blocks; text after the marker on its line, or another
  name, leaves a quote (GitHub's rule). The marker is read from the first line's `Text` nodes, however the parser
  split them.
- Stylesheet: a 4-point edge and title in each kind's colour, light and dark (GitHub's alert colours), the text right
  under the title (the first VM look had a full paragraph's gap).
- Help: the Markdown line and a *Callouts* section in `editor-preview-and-viewers.md`.
- Unit (`GlassEditorPreviewTests.alerts`): the five, lower case, two paragraphs, a blank line after the marker, the
  three non-alerts, text escaped. Each part shown to fail without it (the branch: 9; the own-line rule: 1; case: 8;
  the marker kept as text: 4). Suites: 1,488 terminal, 448 shell, 269 editor tests pass.
- VM: the five and an ordinary quote, dark and light.

## State
DOCS. Committed and pushed 2026-12-01 (not released), alongside the agent-tabs change (`2026-11-27_agent-tabs.md`, its Codex-service section).
Built into the local notarized 0.4.667 (667) with it (`2026-11-27_agent-tabs.md` records the build).
