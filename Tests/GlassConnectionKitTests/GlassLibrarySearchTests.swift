import Foundation
import Testing
@testable import GlassConnectionKit

/// The library's two search rules: the host list's, the search taken whole, and Active's, each word found somewhere
/// (2026-12-01).
struct GlassLibrarySearchTests {
    private let fields = ["web server 1", "alpha", "Codex"]

    @Test("The host list's rule: the search whole, in one field, ignoring case and the spaces around it")
    func wholeSearch() {
        #expect(GlassLibrarySearch.matches("  WEB SERVER ", in: fields))
        #expect(!GlassLibrarySearch.matches("web 1", in: fields), "its words in one field, but not together")
        #expect(!GlassLibrarySearch.matches("alpha codex", in: fields), "two fields")
        #expect(GlassLibrarySearch.matches("   ", in: fields), "nothing typed finds everything")
    }

    @Test("Active's rule: each word, anywhere among the fields")
    func everyWord() {
        #expect(GlassLibrarySearch.matchesEveryWord("web 1", in: fields))
        #expect(GlassLibrarySearch.matchesEveryWord("alpha  CODEX", in: fields))
        #expect(!GlassLibrarySearch.matchesEveryWord("alpha claude", in: fields), "every word, not any")
        #expect(GlassLibrarySearch.matchesEveryWord(" ", in: fields))
        #expect(GlassLibrarySearch.words(" alpha\tcodex  ") == ["alpha", "codex"])
    }
}
