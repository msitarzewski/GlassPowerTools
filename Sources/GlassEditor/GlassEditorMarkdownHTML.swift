//
//  GlassEditorMarkdownHTML.swift
//  Glass Power Tools — GlassEditor
//
//  Markdown to the preview's HTML, with everything that is text escaped as text.
//
//  The preview used swift-markdown's `HTMLFormatter`, which escapes nothing: inline code, code
//  blocks, plain text, headings and link and image attributes all went into the page as written.
//  A note that mentioned `<embed src=…>` in backticks became a real `<embed>`, which WebKit drew
//  as a grey "Blocked Plug-in" pill (the owner, 2026-10-14, previewing a project's notes); an
//  `&lt;object&gt;` in prose, decoded by the parser, became a tag the same way; a quote in a link
//  ended its `href`. Here text is text. Raw HTML — an `HTMLBlock`, `InlineHTML` — still passes
//  through as written, as Markdown means it to, and the page's policy (D35) is what keeps any
//  script in it from running.
//
//  Otherwise the output is `HTMLFormatter`'s (swift-markdown, Apache-2.0 with the Runtime Library
//  Exception, in THIRD-PARTY-NOTICES), element for element, and the walker follows its shape, so the
//  stylesheet and the Mermaid script (`pre > code.language-mermaid`, read with `textContent`) are
//  unchanged; headings keep their inline markup rather than flattening to plain text, and images
//  carry their alt text.
//

import Foundation
import Markdown

struct GlassEditorMarkdownHTML: MarkupWalker {
    private(set) var result = ""
    private var inTableHead = false
    private var tableColumnAlignments: [Table.ColumnAlignment?]?
    private var currentTableColumn = 0

    static func format(_ text: String) -> String {
        var walker = GlassEditorMarkdownHTML()
        walker.visit(Document(parsing: text))
        return walker.result
    }

    /// Text as text: `&`, `<` and `>` always; `"` too inside an attribute's quotes.
    static func escaped(_ text: String, attribute: Bool = false) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for character in text {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"" where attribute: out += "&quot;"
            default: out.append(character)
            }
        }
        return out
    }

    // MARK: Blocks

    mutating func visitBlockQuote(_ blockQuote: BlockQuote) {
        if let alert = Self.alert(in: blockQuote) {
            result += "<div class=\"markdown-alert markdown-alert-\(alert.kind)\">\n"
            result += "<p class=\"markdown-alert-title\">\(alert.title)</p>\n"
            if !alert.rest.isEmpty {
                result += "<p>"
                for inline in alert.rest { visit(inline) }
                result += "</p>\n"
            }
            for block in blockQuote.children.dropFirst() { visit(block) }
            result += "</div>\n"
            return
        }
        result += "<blockquote>\n"
        descendInto(blockQuote)
        result += "</blockquote>\n"
    }

    // MARK: Alerts

    /// GitHub's alerts (the owner, 2026-11-30: "do the callouts too", after the carousel; Antigravity's CLI renders
    /// them in its artifacts since 1.1.12): a quote whose first line is `[!NOTE]`, `[!TIP]`, `[!IMPORTANT]`,
    /// `[!WARNING]` or `[!CAUTION]`, alone on it, any case, drawn as a callout with its title. A marker with text after
    /// it on its line, or a name not one of the five, leaves the quote a quote, as on GitHub.
    struct Alert {
        var kind: String
        var title: String
        /// The first paragraph's text after the marker's line.
        var rest: [Markup]
    }

    static let alertTitles = ["note": "Note", "tip": "Tip", "important": "Important", "warning": "Warning", "caution": "Caution"]

    static func alert(in blockQuote: BlockQuote) -> Alert? {
        guard let first = blockQuote.child(at: 0) as? Paragraph else { return nil }
        let inlines = Array(first.children)
        let lineEnd = inlines.firstIndex { $0 is SoftBreak || $0 is LineBreak } ?? inlines.endIndex
        var marker = ""
        for inline in inlines[..<lineEnd] {
            guard let text = inline as? Text else { return nil }
            marker += text.string
        }
        let trimmed = marker.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("[!"), trimmed.hasSuffix("]"),
              let title = alertTitles[String(trimmed.dropFirst(2).dropLast()).lowercased()] else { return nil }
        let rest = lineEnd < inlines.endIndex ? Array(inlines[(lineEnd + 1)...]) : []
        return Alert(kind: title.lowercased(), title: title, rest: rest)
    }

    mutating func visitCodeBlock(_ codeBlock: CodeBlock) {
        if codeBlock.language?.lowercased() == "carousel" {
            result += Self.carousel(codeBlock.code)
            return
        }
        let language = codeBlock.language.map { " class=\"language-\(Self.escaped($0, attribute: true))\"" } ?? ""
        result += "<pre><code\(language)>\(Self.escaped(codeBlock.code))</code></pre>\n"
    }

    // MARK: Carousels

    /// Antigravity's carousel, a fence its agent writes in artifacts (the owner, 2026-11-30, its slides shown as a code
    /// block: "side by side carousel"). Documented only in what `agy` tells its model — "Use ````carousel syntax with
    /// `<!-- slide -->` HTML comments to display related markdown snippets sequentially", four backticks so a slide
    /// can hold a fenced block — and in its changelog (1.1.12); not in its public docs. Each slide is Markdown of its
    /// own, an image or a code block, drawn side by side in a strip that scrolls sideways a slide at a time.
    static func carousel(_ code: String) -> String {
        let slides = slides(in: code)
        guard !slides.isEmpty else { return "" }
        var html = "<div class=\"carousel\" role=\"group\" aria-roledescription=\"carousel\">\n"
        for (index, slide) in slides.enumerated() {
            html += "<div class=\"slide\" role=\"group\" aria-roledescription=\"slide\" "
                + "aria-label=\"\(index + 1) of \(slides.count)\">\n"
            html += format(slide)
            html += "</div>\n"
        }
        return html + "</div>\n"
    }

    /// A carousel's slides: its text split at `<!-- slide -->` lines, but not inside a fenced block a slide holds;
    /// empty slides left out.
    static func slides(in code: String) -> [String] {
        var slides: [String] = []
        var current: [Substring] = []
        var fence: (character: Character, length: Int)?
        for line in code.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let run = Self.fenceRun(trimmed) {
                if let open = fence {
                    // A closing fence: the same character, at least as long, and nothing after it.
                    if run.character == open.character, run.length >= open.length,
                       trimmed.allSatisfy({ $0 == open.character }) { fence = nil }
                } else {
                    fence = run
                }
            } else if fence == nil, trimmed == "<!-- slide -->" {
                slides.append(current.joined(separator: "\n"))
                current = []
                continue
            }
            current.append(line)
        }
        slides.append(current.joined(separator: "\n"))
        return slides.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// A line opening or closing a fence: three or more backticks or tildes at its start.
    private static func fenceRun(_ line: String) -> (character: Character, length: Int)? {
        guard let first = line.first, first == "`" || first == "~" else { return nil }
        let length = line.prefix { $0 == first }.count
        return length >= 3 ? (first, length) : nil
    }

    mutating func visitHeading(_ heading: Heading) {
        result += "<h\(heading.level)>"
        descendInto(heading)
        result += "</h\(heading.level)>\n"
    }

    mutating func visitThematicBreak(_ thematicBreak: ThematicBreak) {
        result += "<hr />\n"
    }

    mutating func visitHTMLBlock(_ html: HTMLBlock) {
        result += html.rawHTML
    }

    mutating func visitListItem(_ listItem: ListItem) {
        result += "<li>"
        if let checkbox = listItem.checkbox {
            result += "<input type=\"checkbox\" disabled=\"\"\(checkbox == .checked ? " checked=\"\"" : "") /> "
        }
        descendInto(listItem)
        result += "</li>\n"
    }

    mutating func visitOrderedList(_ orderedList: OrderedList) {
        result += orderedList.startIndex != 1 ? "<ol start=\"\(orderedList.startIndex)\">\n" : "<ol>\n"
        descendInto(orderedList)
        result += "</ol>\n"
    }

    mutating func visitUnorderedList(_ unorderedList: UnorderedList) {
        result += "<ul>\n"
        descendInto(unorderedList)
        result += "</ul>\n"
    }

    mutating func visitParagraph(_ paragraph: Paragraph) {
        result += "<p>"
        descendInto(paragraph)
        result += "</p>\n"
    }

    mutating func visitTable(_ table: Table) {
        result += "<table>\n"
        tableColumnAlignments = table.columnAlignments
        descendInto(table)
        tableColumnAlignments = nil
        result += "</table>\n"
    }

    mutating func visitTableHead(_ tableHead: Table.Head) {
        result += "<thead>\n<tr>\n"
        inTableHead = true
        currentTableColumn = 0
        descendInto(tableHead)
        inTableHead = false
        result += "</tr>\n</thead>\n"
    }

    mutating func visitTableBody(_ tableBody: Table.Body) {
        guard !tableBody.isEmpty else { return }
        result += "<tbody>\n"
        descendInto(tableBody)
        result += "</tbody>\n"
    }

    mutating func visitTableRow(_ tableRow: Table.Row) {
        result += "<tr>\n"
        currentTableColumn = 0
        descendInto(tableRow)
        result += "</tr>\n"
    }

    mutating func visitTableCell(_ tableCell: Table.Cell) {
        guard let alignments = tableColumnAlignments, currentTableColumn < alignments.count,
              tableCell.colspan > 0, tableCell.rowspan > 0 else { return }
        let element = inTableHead ? "th" : "td"
        result += "<\(element)"
        if let alignment = alignments[currentTableColumn] { result += " align=\"\(alignment)\"" }
        currentTableColumn += 1
        if tableCell.rowspan > 1 { result += " rowspan=\"\(tableCell.rowspan)\"" }
        if tableCell.colspan > 1 { result += " colspan=\"\(tableCell.colspan)\"" }
        result += ">"
        descendInto(tableCell)
        result += "</\(element)>\n"
    }

    // MARK: Inlines

    private mutating func printInline(tag: String, _ content: Markup) {
        result += "<\(tag)>"
        descendInto(content)
        result += "</\(tag)>"
    }

    mutating func visitInlineCode(_ inlineCode: InlineCode) {
        result += "<code>\(Self.escaped(inlineCode.code))</code>"
    }

    mutating func visitEmphasis(_ emphasis: Emphasis) { printInline(tag: "em", emphasis) }
    mutating func visitStrong(_ strong: Strong) { printInline(tag: "strong", strong) }
    mutating func visitStrikethrough(_ strikethrough: Strikethrough) { printInline(tag: "del", strikethrough) }

    mutating func visitImage(_ image: Image) {
        result += "<img"
        if let source = image.source, !source.isEmpty { result += " src=\"\(Self.escaped(source, attribute: true))\"" }
        result += " alt=\"\(Self.escaped(image.plainText, attribute: true))\""
        if let title = image.title, !title.isEmpty { result += " title=\"\(Self.escaped(title, attribute: true))\"" }
        result += " />"
    }

    mutating func visitInlineHTML(_ inlineHTML: InlineHTML) {
        result += inlineHTML.rawHTML
    }

    mutating func visitLineBreak(_ lineBreak: LineBreak) { result += "<br />\n" }
    mutating func visitSoftBreak(_ softBreak: SoftBreak) { result += "\n" }

    mutating func visitLink(_ link: Link) {
        result += "<a"
        if let destination = link.destination { result += " href=\"\(Self.escaped(destination, attribute: true))\"" }
        if let title = link.title, !title.isEmpty { result += " title=\"\(Self.escaped(title, attribute: true))\"" }
        result += ">"
        descendInto(link)
        result += "</a>"
    }

    mutating func visitText(_ text: Text) {
        result += Self.escaped(text.string)
    }

    mutating func visitSymbolLink(_ symbolLink: SymbolLink) {
        if let destination = symbolLink.destination { result += "<code>\(Self.escaped(destination))</code>" }
    }

    mutating func visitInlineAttributes(_ attributes: InlineAttributes) {
        result += "<span data-attributes=\"\(Self.escaped(attributes.attributes, attribute: true))\">"
        descendInto(attributes)
        result += "</span>"
    }
}
