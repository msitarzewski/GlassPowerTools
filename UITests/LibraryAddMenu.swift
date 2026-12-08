import XCTest

/// The library toolbar's +. On a Mac it is Add Host itself, in the sidebar column. Everywhere else it has been a menu
/// since 2026-12-04 — Add Host, then New Document — so a test that wants Add Host from the toolbar opens the menu first.
extension XCUIApplication {
    /// Add Host in the library's toolbar, its menu opened first where there is one. Not waited for: the caller waits
    /// and says what is missing.
    @MainActor
    func libraryToolbarAddHost(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        #if !os(macOS)
        let menu = libraryAddMenu
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "the library's + is not on screen", file: file, line: line)
        menu.tap()
        #endif
        return descendants(matching: .any).matching(identifier: "connection-library-add-host").firstMatch
    }

    /// Opens Add Host from the library's toolbar, failing the test if it is not there.
    @MainActor
    func pressLibraryAddHost(file: StaticString = #filePath, line: UInt = #line) {
        let add = libraryToolbarAddHost(file: file, line: line)
        XCTAssertTrue(add.waitForExistence(timeout: 15), "missing Add Host", file: file, line: line)
        #if os(macOS)
        add.click()   // `tap()` compiles on macOS but does not drive SwiftUI buttons there.
        #else
        add.tap()
        #endif
    }

    /// The + menu itself, off the Mac.
    var libraryAddMenu: XCUIElement {
        descendants(matching: .any).matching(identifier: "connection-library-add").firstMatch
    }
}
