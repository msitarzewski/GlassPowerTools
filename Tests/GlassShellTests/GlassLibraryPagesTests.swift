import Testing
@testable import GlassShell

/// Where what is asked for opens on an iPhone Duo's two pages (D93): the library on the first page, what it opens on
/// the second (the owner, 2026-12-03, of two libraries side by side: "The landscape dual pane view is a mess").
@Suite("Two pages: the library and what it opens")
struct GlassLibraryPagesTests {
    private let library = 0
    private let opened = 1

    private func page(focused: Int, sideBySide: Bool = true, libraryPage: Int = 0, libraryPageShows: Bool = false,
                      openedPageShows: Bool = false) -> Int {
        GlassPageFocus.pageForRequests(focused: focused, sideBySide: sideBySide, libraryPage: libraryPage,
                                       libraryPageShows: libraryPageShows, openedPageShows: openedPageShows)
    }

    @Test func whatTheLibraryOpensGoesBesideItWhileNothingIsOpenThere() {
        #expect(page(focused: library) == opened)
    }

    @Test func onceSomethingIsOpenBesideItTheNextGoesOverTheLibrary() {
        #expect(page(focused: library, openedPageShows: true) == library)
    }

    @Test func aPageInUseKeepsWhatItAsksFor() {
        // The second page in use: whatever it shows, it carries out what it asks for.
        #expect(page(focused: opened) == opened)
        #expect(page(focused: opened, openedPageShows: true) == opened)
        // The first page already showing something, over its library.
        #expect(page(focused: library, libraryPageShows: true) == library)
    }

    @Test func oneAtATimeThePageInUseOpensIt() {
        // Folded, upright, stood like a laptop, or one page across both halves.
        #expect(page(focused: library, sideBySide: false) == library)
        #expect(page(focused: opened, sideBySide: false) == opened)
    }

    /// The pages traded (`cameSideBySide`): the second page keeps the library, and what it opens goes to the first.
    @Test func tradedTheLibrarysPageSendsItsRequestsToTheFirst() {
        #expect(page(focused: 1, libraryPage: 1) == 0)
        #expect(page(focused: 1, libraryPage: 1, openedPageShows: true) == 1)
        #expect(page(focused: 0, libraryPage: 1) == 0)
    }

    /// Opened on one page, then unfolded or turned from a laptop to a book (the owner, 2026-12-04: "The half open pose
    /// has two orientations"): it goes beside the library, the pages trading, only when the library's page shows it
    /// and the other page nothing.
    @Test func twoPagesTradeWhenOnlyTheLibrarysPageShowsSomething() {
        #expect(GlassPageFocus.pagesTrade(libraryPageShows: true, openedPageShows: false))
        #expect(!GlassPageFocus.pagesTrade(libraryPageShows: false, openedPageShows: false))
        #expect(!GlassPageFocus.pagesTrade(libraryPageShows: false, openedPageShows: true))
        #expect(!GlassPageFocus.pagesTrade(libraryPageShows: true, openedPageShows: true))
    }

    /// Folded or turned from a book to a laptop: the page in use fills the window, unless it shows only its library and
    /// the other something.
    @Test func onePageLeftShowsWhatWasOpen() {
        #expect(GlassPageFocus.pageAlone(focused: 0, focusedShows: false, otherShows: true) == 1)
        #expect(GlassPageFocus.pageAlone(focused: 1, focusedShows: false, otherShows: true) == 0)
        #expect(GlassPageFocus.pageAlone(focused: 0, focusedShows: true, otherShows: true) == 0)
        #expect(GlassPageFocus.pageAlone(focused: 0, focusedShows: false, otherShows: false) == 0)
        #expect(GlassPageFocus.pageAlone(focused: 1, focusedShows: true, otherShows: false) == 1)
    }
}
