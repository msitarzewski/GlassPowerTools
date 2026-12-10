//
//  SwiftScannerFixTests.swift
//  Glass Power Tools — GlassEditorCoreTests
//
//  The Swift grammar's scanner carries three fixes backported from upstream commits made after the
//  one it is vendored at (THIRD-PARTY-NOTICES.md). Two are tested here; the third, an allocation-failure
//  check, is not: nothing in this harness makes an allocation fail.
//
//  - 40735af: the raw-string hash count was restored through a signed `char`, so a count with one of
//    its three lower bytes 0x80 or more came back wrong. tree-sitter restores the scanner's state before every external
//    scan, so this breaks a plain full parse, and the test fails without the fix in any build.
//  - 0c5444e: a file ending exactly in `#if`, `#else`, `#elseif` or `#endif` read past the end of the
//    directive's string literal. That read is silent unless the scanner is built with
//    AddressSanitizer (`swift test --sanitize=address`), which reports a global-buffer-overflow;
//    without it the test is a smoke test, as `ScannerOverflowPenTests` is.
//

import Testing
import Foundation
@testable import GlassEditorCore

@MainActor
@Suite("Swift scanner fixes (upstream 40735af, 0c5444e)")
struct SwiftScannerFixTests {

    private static func run(containing needle: String, in source: String, of parser: DocumentParser) throws -> HighlightRun {
        let range = try #require(source.range(of: needle), "\(needle) is not in the source")
        let offset = source.utf16.distance(from: source.utf16.startIndex,
                                           to: range.lowerBound.samePosition(in: source.utf16)!)
        return try #require(parser.highlights.first { $0.range.contains(offset) })
    }

    /// Upstream's own case for 40735af (its `test/corpus/literals.txt`), with a statement after it:
    /// 128 is the first count whose low byte sign-extends, and only an interpolation makes the scanner
    /// restore the count mid-string.
    @Test("A raw string with 128 hashes and an interpolation ends where Swift ends it")
    func rawStringWith128Hashes() throws {
        let hashes = String(repeating: "#", count: 128)
        let source = """
        let value = \(hashes)"before\\\(hashes)(name) after"\(hashes)
        let next = 1

        """
        let parser = try DocumentParser(language: .swift, registry: GrammarRegistry())
        parser.parseFull(source)

        let roles = Set(parser.highlights.map(\.role))
        #expect(!roles.contains(.error), "the raw string did not close where its 128 hashes do")
        #expect(try Self.run(containing: "after", in: source, of: parser).role == .string)
        #expect(try Self.run(containing: "let next", in: source, of: parser).role == .keyword,
                "the statement after the string was swallowed into it")
        #expect(try Self.run(containing: "1\n", in: source, of: parser).role == .number)
    }

    /// The same string with 127 hashes, where the sign bit is clear and the old code was right: if this
    /// fails too, the test above is measuring something other than the sign extension.
    @Test("The same raw string with 127 hashes parses (control)")
    func rawStringWith127Hashes() throws {
        let hashes = String(repeating: "#", count: 127)
        let source = """
        let value = \(hashes)"before\\\(hashes)(name) after"\(hashes)
        let next = 1

        """
        let parser = try DocumentParser(language: .swift, registry: GrammarRegistry())
        parser.parseFull(source)

        #expect(!Set(parser.highlights.map(\.role)).contains(.error))
        #expect(try Self.run(containing: "let next", in: source, of: parser).role == .keyword)
    }

    /// 0c5444e. Each directive, with nothing after it — not even a newline — so the scanner meets the
    /// end of input exactly where the directive's name ends. Parsed in full, then edited at the end and
    /// reparsed, so the scanner reaches the end of input on both paths.
    @Test("A file that ends in a compiler directive parses without reading past it",
          arguments: ["#if", "#else", "#elseif", "#endif"])
    func directiveAtEndOfInput(_ directive: String) throws {
        let parser = try DocumentParser(language: .swift, registry: GrammarRegistry())
        var source = "let a = 1\n" + directive
        parser.parseFull(source)
        // A real parse, not the plain-text fallback a missing tree or query gives.
        #expect(try Self.run(containing: "let", in: source, of: parser).role == .keyword)
        #expect(try Self.run(containing: "1\n", in: source, of: parser).role == .number)

        // Delete the directive's last character and type it again: the scanner scans to the end of
        // input on an incremental parse as well.
        let last = String(directive.last!)
        let end = source.utf16.count
        source.removeLast()
        parser.apply(TextEdit.delete((end - 1)..<end), newSnapshot: source)
        #expect(parser.lastParseWasIncremental, "the deletion was not parsed incrementally")
        source += last
        parser.apply(TextEdit.insert(last, at: end - 1), newSnapshot: source)
        #expect(parser.lastParseWasIncremental, "the insertion was not parsed incrementally")
        #expect(parser.documentLength == source.utf16.count)
        #expect(try Self.run(containing: "let", in: source, of: parser).role == .keyword)
    }
}
