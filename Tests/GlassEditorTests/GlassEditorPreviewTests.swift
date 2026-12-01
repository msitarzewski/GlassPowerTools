import Testing
import Foundation
import GlassEditorCore
@testable import GlassEditor

/// Preview for text with a picture (2026-09-23). Pure parts: which files, the mode cycle, the page
/// and its policy (D35), what the page may fetch, and CSV.
@Suite("Preview")
struct GlassEditorPreviewTests {
    @Test("Markdown, HTML, SVG and CSV/TSV offer Preview; everything else does not")
    func kinds() {
        #expect(GlassEditorPreviewKind.kind(language: .markdown, fileName: "README.md") == .markdown)
        #expect(GlassEditorPreviewKind.kind(language: .html, fileName: "index.html") == .html)
        #expect(GlassEditorPreviewKind.kind(language: .xml, fileName: "icon.svg") == .svg)
        #expect(GlassEditorPreviewKind.kind(language: .plaintext, fileName: "data.csv") == .table(delimiter: ","))
        #expect(GlassEditorPreviewKind.kind(language: .plaintext, fileName: "data.tsv") == .table(delimiter: "\t"))
        #expect(GlassEditorPreviewKind.kind(language: .swift, fileName: "main.swift") == nil)
        #expect(GlassEditorPreviewKind.kind(language: .plaintext, fileName: nil) == nil)
    }

    @Test("One button: text, beside, alone, text — and a toggle where there is no room beside")
    func modes() {
        #expect(GlassEditorPreviewMode.text.next(roomBeside: true) == .beside)
        #expect(GlassEditorPreviewMode.beside.next(roomBeside: true) == .previewOnly)
        #expect(GlassEditorPreviewMode.previewOnly.next(roomBeside: true) == .text)
        #expect(GlassEditorPreviewMode.text.next(roomBeside: false) == .previewOnly)
        #expect(GlassEditorPreviewMode.previewOnly.next(roomBeside: false) == .text)
    }

    /// 2026-10-18, the iPhone Duo: a preview chosen beside the text on the unfolded inner display was
    /// still drawn beside it on the folded outer one, one word a line. Without room it is shown alone,
    /// the button goes on from what is shown, and "beside" comes back with the room.
    @Test("Beside without room is shown alone; the button steps from what is shown")
    func besideWithoutRoom() {
        #expect(GlassEditorPreviewMode.beside.shown(roomBeside: false) == .previewOnly)
        #expect(GlassEditorPreviewMode.beside.shown(roomBeside: true) == .beside)
        #expect(GlassEditorPreviewMode.text.shown(roomBeside: false) == .text)
        #expect(GlassEditorPreviewMode.previewOnly.shown(roomBeside: false) == .previewOnly)
        #expect(GlassEditorPreviewMode.beside.shown(roomBeside: false).next(roomBeside: false) == .text)
    }

    /// The owner, 2026-10-14: a "Blocked Plug-in" pill in the preview of notes that mentioned an
    /// HTML tag in backticks. swift-markdown's formatter escaped nothing, so the code became a tag.
    @Test("text is text: tags in code, in code blocks, in prose and in links are shown, never made")
    func escapesText() {
        func body(_ markdown: String) -> String { GlassEditorMarkdownHTML.format(markdown) }
        #expect(body("Use `<embed src=x>` or `<object>` here.")
                == "<p>Use <code>&lt;embed src=x&gt;</code> or <code>&lt;object&gt;</code> here.</p>\n")
        #expect(body("```html\n<script>alert(1)</script>\n```")
                == "<pre><code class=\"language-html\">&lt;script&gt;alert(1)&lt;/script&gt;\n</code></pre>\n")
        #expect(body("An escaped &lt;object&gt; stays text, and so does a & b.")
                == "<p>An escaped &lt;object&gt; stays text, and so does a &amp; b.</p>\n")
        #expect(body("[x](<a\"b>)").contains("href=\"a&quot;b\""), "a quote ended the href")
        #expect(body("![Q&A chart](chart.png \"Q3 <draft>\")")
                == "<p><img src=\"chart.png\" alt=\"Q&amp;A chart\" title=\"Q3 &lt;draft&gt;\" /></p>\n")
        #expect(body("## The `<embed>` *tag*") == "<h2>The <code>&lt;embed&gt;</code> <em>tag</em></h2>\n",
                "a heading keeps its inline markup, escaped")
        // A Mermaid fence is escaped too; the script reads it back with `textContent`.
        #expect(body("```mermaid\nA-->B\n```") == "<pre><code class=\"language-mermaid\">A--&gt;B\n</code></pre>\n")
        // Raw HTML is Markdown's own, and passes through; the page's policy keeps scripts out.
        #expect(body("<details><summary>More</summary>\n\nHidden\n\n</details>").contains("<details><summary>More</summary>"))
        #expect(!GlassEditorPreviewPage.markdown("`<embed src=x>`").contains("<embed"))
    }

    @Test("Markdown renders tables, task lists and Mermaid fences, and only the app's scripts may run")
    func markdownPage() {
        let page = GlassEditorPreviewPage.markdown("""
        # Title

        | a | b |
        |---|---|
        | 1 | 2 |

        - [x] done

        ```mermaid
        graph TD; A-->B
        ```

        <script>alert(1)</script>
        """)
        #expect(page.contains("<table>"))
        #expect(page.contains("type=\"checkbox\""))
        #expect(page.contains("class=\"language-mermaid\""))
        #expect(page.contains("glass-preview://app/mermaid.min.js"))
        #expect(page.contains("script-src glass-preview://app/"), "scripts only from the app's own host")
        #expect(page.contains("default-src 'none'"), "nothing from the network")
        #expect(!page.contains("script-src 'unsafe-inline'"), "the file's own <script> cannot run")
    }

    /// Antigravity's carousel (the owner, 2026-11-30: its slides shown as a code block; "side by side carousel").
    @Test("a carousel fence: its slides side by side, each its own Markdown; a slide marker inside a slide's code stays")
    func carousel() {
        let html = GlassEditorMarkdownHTML.format("""
        ## Visual Walkthrough

        ````carousel
        ![Sliders](/work/brain/sliders.jpg)
        <!-- slide -->
        ```markdown
        <!-- slide -->
        ```
        <!-- slide -->

        <!-- slide -->
        ![Menubar](/work/brain/menubar.jpg)
        ````
        """)
        #expect(!html.contains("language-carousel"), "not drawn as code")
        #expect(html.contains("<div class=\"carousel\" role=\"group\" aria-roledescription=\"carousel\">"))
        #expect(html.components(separatedBy: "<div class=\"slide\"").count - 1 == 3, "three slides; the empty one left out")
        #expect(html.contains("aria-label=\"1 of 3\">\n<p><img src=\"/work/brain/sliders.jpg\" alt=\"Sliders\" /></p>"))
        #expect(html.contains("<pre><code class=\"language-markdown\">&lt;!-- slide --&gt;\n</code></pre>"),
                "a marker line inside a slide's fenced block is code, not a split")
        #expect(html.contains("aria-label=\"3 of 3\">\n<p><img src=\"/work/brain/menubar.jpg\" alt=\"Menubar\" /></p>"))
        #expect(!html.contains("<!-- slide -->"), "the markers split; none is left in the page")
        #expect(html.components(separatedBy: "&lt;!-- slide --&gt;").count - 1 == 1, "only the one in the code")
        // Only the fence named carousel; any other stays code, a carousel with nothing in it is nothing.
        #expect(GlassEditorMarkdownHTML.format("```carousels\nx\n```").contains("language-carousels"))
        #expect(GlassEditorMarkdownHTML.format("````carousel\n<!-- slide -->\n````") == "")
        #expect(GlassEditorPreviewPage.stylesheet.contains(".carousel { display: flex;"), "the page lays it out")
    }

    /// GitHub's alerts, as Antigravity's artifacts use them (the owner, 2026-11-30: "do the callouts too").
    @Test("alerts: a quote opened by [!NOTE] and the other four, alone on its line, any case; anything else a quote")
    func alerts() {
        func body(_ markdown: String) -> String { GlassEditorMarkdownHTML.format(markdown) }
        #expect(body("> [!NOTE]\n> Useful *information*.")
                == "<div class=\"markdown-alert markdown-alert-note\">\n<p class=\"markdown-alert-title\">Note</p>\n"
                + "<p>Useful <em>information</em>.</p>\n</div>\n")
        for (marker, title) in [("TIP", "Tip"), ("IMPORTANT", "Important"), ("WARNING", "Warning"), ("CAUTION", "Caution")] {
            #expect(body("> [!\(marker)]\n> Text.").contains("markdown-alert-\(title.lowercased())\">\n<p class=\"markdown-alert-title\">\(title)</p>"))
        }
        #expect(body("> [!warning]\n> Lower case too.").contains("markdown-alert-warning"))
        let twoParagraphs = body("> [!TIP]\n> First.\n>\n> Second <b>.")
        #expect(twoParagraphs.contains("<p>First.</p>\n<p>Second <b>.</p>\n</div>"), "later blocks stay in the callout")
        #expect(body("> [!IMPORTANT]\n>\n> Below a blank line.")
                == "<div class=\"markdown-alert markdown-alert-important\">\n<p class=\"markdown-alert-title\">Important</p>\n"
                + "<p>Below a blank line.</p>\n</div>\n")
        // A quote, not an alert: text after the marker on its line, a name that isn't one, an ordinary quote.
        #expect(body("> [!NOTE] Same line.").hasPrefix("<blockquote>"))
        #expect(body("> [!FOO]\n> Text.").hasPrefix("<blockquote>"))
        #expect(body("> Just a quote.") == "<blockquote>\n<p>Just a quote.</p>\n</blockquote>\n")
        #expect(!body("> [!NOTE]\n> Text.").contains("[!NOTE]"), "the marker is the title, not text")
        #expect(body("> [!CAUTION]\n> Use `<script>` with care.").contains("<code>&lt;script&gt;</code>"), "text is text")
        #expect(GlassEditorPreviewPage.stylesheet.contains(".markdown-alert-caution { --alert:"), "each has its colour")
    }

    @Test("HTML and SVG previews allow no script at all")
    func htmlAndSVGHaveNoScripts() {
        let html = GlassEditorPreviewPage.html("<html><head><title>x</title></head><body>hi</body></html>")
        #expect(html.contains("<head><meta http-equiv=\"Content-Security-Policy\""), "the policy leads the head")
        #expect(html.contains("script-src 'none'"))
        #expect(GlassEditorPreviewPage.html("<p>fragment</p>").hasPrefix("<meta http-equiv=\"Content-Security-Policy\""))
        let svg = GlassEditorPreviewPage.svg("<svg xmlns=\"http://www.w3.org/2000/svg\"><script>alert(1)</script></svg>")
        #expect(svg.contains("data:image/svg+xml;base64,"), "drawn as an image, which never runs its scripts")
        #expect(svg.contains("script-src 'none'"))
    }

    @Test("A preview fetches only the app's two scripts and files under its root, and never code")
    func resources() {
        let root = "/srv/app"
        func resolve(_ string: String) -> GlassEditorPreviewResources.Target? {
            GlassEditorPreviewResources.resolve(URL(string: string)!, root: root)
        }
        #expect(resolve("glass-preview://app/mermaid.min.js") == .bundled("mermaid.min.js"))
        #expect(resolve("glass-preview://app/other.js") == nil)
        #expect(resolve("glass-preview://file/srv/app/docs/diagram.png") == .file("/srv/app/docs/diagram.png"))
        #expect(resolve("glass-preview://file/srv/app/docs/../img/a.png") == .file("/srv/app/img/a.png"))
        #expect(resolve("glass-preview://file/srv/app/../../etc/passwd") == nil, "escaping the root by ..")
        #expect(resolve("glass-preview://file/srv/application/a.png") == nil, "a sibling sharing the prefix")
        #expect(resolve("glass-preview://file/srv/app/evil.js") == nil, "a server's script cannot be run")
        #expect(resolve("glass-preview://file/srv/app/page.html") == nil)
        #expect(resolve("https://example.com/a.png") == nil)
        #expect(GlassEditorPreviewPage.baseURL(forDocumentAt: "/srv/app/docs/README.md").absoluteString
                == "glass-preview://file/srv/app/docs/")
    }

    @Test("CSV: quotes, doubled quotes, delimiters and newlines inside quotes, CRLF, blank lines, TSV")
    func csv() {
        let parsed = GlassEditorDelimitedText.parse("name,note\r\n\"Doe, Jane\",\"said \"\"hi\"\"\"\r\n\r\nBob,\"two\nlines\"\n")
        #expect(parsed.rows == [["name", "note"], ["Doe, Jane", "said \"hi\""], ["Bob", "two\nlines"]])
        #expect(!parsed.truncated)
        #expect(GlassEditorDelimitedText.parse("a\tb\n1\t2", delimiter: "\t").rows == [["a", "b"], ["1", "2"]])
        #expect(GlassEditorDelimitedText.parse("a,,c\n").rows == [["a", "", "c"]], "an empty field is a field")
        let long = GlassEditorDelimitedText.parse((0..<50).map(String.init).joined(separator: "\n"), rowLimit: 10)
        #expect(long.rows.count == 10 && long.truncated)
    }

    @Test("A first row of words is a header; one with numbers or gaps is data")
    func header() {
        #expect(GlassEditorDelimitedText.firstRowIsHeader([["name", "age"], ["Jane", "40"]]))
        #expect(!GlassEditorDelimitedText.firstRowIsHeader([["1", "2"], ["3", "4"]]))
        #expect(!GlassEditorDelimitedText.firstRowIsHeader([["name", ""], ["Jane", "40"]]))
    }
}
