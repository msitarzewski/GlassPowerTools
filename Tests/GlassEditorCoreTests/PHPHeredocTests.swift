//
//  PHPHeredocTests.swift
//  Glass Power Tools — GlassEditorCoreTests
//
//  The PHP grammar's external scanner is what reads heredocs and nowdocs: it keeps the open
//  heredocs' closing words as state, and tree-sitter saves and restores that state as it parses.
//  v0.25.2 changed how the closing word is recognised (upstream 3027631) and how that state is
//  restored (dfa413f), and no other fixture here contains a heredoc, so these check that the code
//  after one still reads as code — parsed in full, and again after edits inside and before it.
//
//  A smoke test, not a guard for those two fixes: v0.24.2's scanner, built with its own headers on
//  v0.25.2's parser, passes it too (checked 2026-12-09). v0.24.2's scanner with v0.25.2's
//  `tree_sitter/array.h` crashes it, which is why the scanner and its headers move together.
//

import Testing
import Foundation
@testable import GlassEditorCore

@MainActor
@Suite("PHP heredocs and nowdocs")
struct PHPHeredocTests {

    private let document = """
    <?php
    $greeting = <<<EOT
        Hello $name, the total is {$order->total}.
        EOT;
    $raw = <<<'NOW'
    Nothing $here is interpolated.
    NOW;
    function shout(string $text): string {
        return strtoupper($text);
    }

    """

    private static func role(of needle: String, in source: String, _ parser: DocumentParser) throws -> TokenRole {
        let range = try #require(source.range(of: needle), "\(needle) is not in the source")
        let offset = source.utf16.distance(from: source.utf16.startIndex,
                                           to: range.lowerBound.samePosition(in: source.utf16)!)
        return try #require(parser.highlights.first { $0.range.contains(offset) }).role
    }

    private static func applying(_ edit: TextEdit, to source: String) -> String {
        var units = Array(source.utf16)
        units.replaceSubrange(edit.replacementRange, with: Array(edit.text.utf16))
        return String(decoding: units, as: UTF16.self)
    }

    @Test("Code after a heredoc and a nowdoc is highlighted as code")
    func codeAfterHeredocs() throws {
        let parser = try DocumentParser(language: .php, registry: GrammarRegistry())
        parser.parseFull(document)

        #expect(!Set(parser.highlights.map(\.role)).contains(.error), "a well-formed heredoc produced an error")
        #expect(try Self.role(of: "Hello", in: document, parser) == .string)
        #expect(try Self.role(of: "Nothing", in: document, parser) == .string)
        #expect(try Self.role(of: "function", in: document, parser) == .keyword,
                "the code after the nowdoc was read as part of a string")
        #expect(try Self.role(of: "strtoupper", in: document, parser) == .function)
    }

    @Test("Edits inside and before a heredoc reparse to the same highlights as a full parse")
    func incrementalMatchesFull() throws {
        let registry = GrammarRegistry()
        let incremental = try DocumentParser(language: .php, registry: registry)
        var source = document
        incremental.parseFull(source)

        let body = try #require(source.range(of: "the total"))
        let insideBody = source.utf16.distance(from: source.utf16.startIndex,
                                               to: body.lowerBound.samePosition(in: source.utf16)!)
        let beforeHeredoc = try #require(source.range(of: "$greeting"))
        let beforeOffset = source.utf16.distance(from: source.utf16.startIndex,
                                                 to: beforeHeredoc.lowerBound.samePosition(in: source.utf16)!)

        // Alternate between the heredoc's body and the line before it, so the scanner's saved
        // heredoc state is restored at different depths.
        var inside = insideBody
        for step in 0..<12 {
            let edit = step.isMultiple(of: 2) ? TextEdit.insert("x", at: inside) : TextEdit.insert(" ", at: beforeOffset)
            source = Self.applying(edit, to: source)
            incremental.apply(edit, newSnapshot: source)
            // Both edits land at or before the body position, so it moves on by one either way.
            inside += 1

            #expect(incremental.lastParseWasIncremental, "step \(step) was not an incremental parse")
            let reference = try DocumentParser(language: .php, registry: registry)
            reference.parseFull(source)
            #expect(incremental.highlights == reference.highlights,
                    "incremental and full highlights diverged at step \(step)")
            // Agreeing is not enough: both could be wrong the same way, or both plain text.
            #expect(try Self.role(of: "Hello", in: source, incremental) == .string,
                    "the heredoc's body is no longer a string at step \(step)")
            #expect(try Self.role(of: "Nothing", in: source, incremental) == .string,
                    "the nowdoc's body is no longer a string at step \(step)")
            #expect(try Self.role(of: "function", in: source, incremental) == .keyword,
                    "the code after the nowdoc was read as a string at step \(step)")
        }
    }
}
