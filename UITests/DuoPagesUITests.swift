//
//  DuoPagesUITests.swift
//  GlassPowerToolsUITests
//
//  Two pages on an iPhone Duo held like a book or open flat (D93): the library on the first, what it
//  opens on the second, and a second thing opened over the library (the owner, 2026-12-03, of a library
//  on each: "The landscape dual pane view is a mess. It shows two sidebars, essentially"). Run on the
//  Duo simulator held like a book or open (Device Hub: Partially Open, or Open); anywhere else there is
//  one page, and the tests skip. Driven from the demo surfaces, which connect to nothing.
//

#if os(iOS)
import XCTest

@MainActor
final class DuoPagesUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        await MainActor.run { continueAfterFailure = false }
    }

    override func tearDown() async throws {
        await MainActor.run { app?.terminate() }
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Where page `index` is (a UI-test mark, `glass-page-<index>`).
    private func page(_ index: Int) -> CGRect { element("glass-page-\(index)").frame }

    private func launch(_ surface: String, keyboard: String? = nil, arguments: [String] = []) throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh+database",
                                "--demo-open", surface]
        if let keyboard { app.launchArguments += ["--demo-hardware-keyboard", keyboard] }
        app.launchArguments += arguments
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        guard element("glass-page-1").waitForExistence(timeout: 30) else {
            throw XCTSkip("needs an iPhone Duo held like a book")
        }
        shoot("launched")
    }

    /// The terminal windows on screen, wherever they are.
    private var terminals: XCUIElementQuery {
        app.textViews.matching(NSPredicate(format: "label == 'Terminal'"))
    }

    /// The first of `query`'s elements on page `index`: left of the fold, or right of it, where
    /// the system's column, and the bar a page beside it puts there, count as the second page's.
    private func onPage(_ index: Int, _ query: XCUIElementQuery) -> XCUIElement? {
        let fold = (page(0).maxX, page(1).minX)
        return query.allElementsBoundByIndex.first { element in
            let middle = element.frame.midX
            return element.frame.width > 0 && (index == 0 ? middle < fold.0 : middle > fold.1)
        }
    }

    /// What is on screen, as the accessibility tree has it: a screenshot taken here on the Duo
    /// simulator comes out black.
    private func shoot(_ name: String) {
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name
        tree.lifetime = .keepAlways
        add(tree)
    }

    private func within(_ inner: CGRect, _ outer: CGRect) -> Bool {
        inner.minX >= outer.minX - 1 && inner.maxX <= outer.maxX + 1
    }

    /// The library's scopes, which only a page showing the library draws.
    private var libraries: XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "glass-library-scope-all-connections")
    }

    /// With nothing open, one library: on the first page, and on the second what it opens, which says nothing is
    /// open there yet.
    func testOneLibraryAndAPageForWhatItOpens() throws {
        try launch("none")
        XCTAssertTrue(element("glass-opened-page-empty").waitForExistence(timeout: 15), "the second page's empty state")
        XCTAssertNotNil(onPage(0, libraries), "the library on the first page")
        XCTAssertNil(onPage(1, libraries), "no second library on the second page")
        XCTAssertNotNil(onPage(1, app.descendants(matching: .any).matching(identifier: "glass-opened-page-empty")),
                        "the empty state on the second page")
    }

    /// What the library opens goes on the page beside it, the library staying, and fits that page. Its bar, kept off
    /// the fold for a terminal across both halves, was once pushed past the page and made the terminal wider than
    /// it, its text clipped at both edges (2026-10-31).
    func testATerminalOpensBesideTheLibraryAndFitsItsPage() throws {
        try launch("terminal")
        let terminal = terminals.firstMatch
        XCTAssertTrue(terminal.waitForExistence(timeout: 30), "the terminal")
        sleep(2)
        XCTAssertNotNil(onPage(1, terminals), "the terminal opened on the second page")
        XCTAssertNotNil(onPage(0, libraries), "the library stayed on the first page")
        XCTAssertTrue(within(terminal.frame, page(1)), "the terminal at \(terminal.frame) is wider than its page at \(page(1))")
    }

    /// With a hardware keyboard the bars hide on their own, and the terminal beside the library keeps its rows and
    /// columns as they come and go, inside its page (the owner, 2026-12-03: on his Duo the pages shrank with iOS's
    /// column at every show and hide, the terminal re-gridding 42 ↔ 58 columns; and once it was 850 × 1136 points
    /// in a 669-point window, "I couldn't scroll (wiht my finger) and the input didn't show... is was cut off").
    func testWithAKeyboardTheTerminalBesideTheLibraryKeepsItsGrid() throws {
        try launch("terminal", keyboard: "on")
        let grid = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "terminal-grid-"))
            .firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 30), "the terminal's grid")
        let back = app.buttons["terminal-workgroup-connections"].firstMatch
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: back)
        XCTAssertEqual(XCTWaiter().wait(for: [hidden], timeout: 8), .completed, "the bars hid")
        let whileHidden = grid.identifier
        shoot("hidden \(whileHidden)")
        let terminal = try XCTUnwrap(onPage(1, terminals), "the terminal on the second page")
        XCTAssertTrue(within(terminal.frame, page(1)), "the terminal at \(terminal.frame) fits its page at \(page(1))")
        XCTAssertLessThanOrEqual(terminal.frame.maxY, app.windows.firstMatch.frame.maxY + 1,
                                 "the terminal at \(terminal.frame) runs below the window")
        terminal.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 3), "a tap brought the bars back")
        shoot("shown \(grid.identifier)")
        XCTAssertEqual(grid.identifier, whileHidden, "the bars coming back changed the terminal's rows or columns")
        XCTAssertTrue(within(terminal.frame, page(1)), "the terminal at \(terminal.frame) fits its page at \(page(1))")
    }

    /// A finger scrolls a terminal beside the library back through its history (the owner, 2026-12-03, of a terminal
    /// on the second page: "I couldn't scroll (wiht my finger)"). The terminal reads out the rows in view.
    func testAFingerScrollsTheTerminalBesideTheLibrary() throws {
        try launch("terminal-history")
        XCTAssertTrue(terminals.firstMatch.waitForExistence(timeout: 30), "the terminal")
        sleep(2)
        let terminal = try XCTUnwrap(onPage(1, terminals), "the terminal on the second page")
        let live = terminal.value as? String ?? ""
        XCTAssertTrue(live.contains("line 200"), "the history's end in view: …\(live.suffix(120))")
        terminal.swipeDown(velocity: .slow)
        let back = XCTNSPredicateExpectation(predicate: NSPredicate(format: "NOT (value CONTAINS 'line 200')"), object: terminal)
        XCTAssertEqual(XCTWaiter().wait(for: [back], timeout: 5), .completed,
                       "a swipe down left the history's end in view: …\((terminal.value as? String ?? "").suffix(120))")
        shoot("scrolled back")
    }

    /// A session is on one page at a time: a second one, opened while the page beside the library shows the first,
    /// goes over the library, Back leading to it; and Show on the Other Page moves a session, the page it left going
    /// back to what it had.
    func testASecondSessionGoesOverTheLibrary() throws {
        try launch("pages")
        let queries = app.descendants(matching: .any).matching(identifier: "db-query-editor")
        XCTAssertTrue(queries.firstMatch.waitForExistence(timeout: 30), "the database")
        XCTAssertNotNil(onPage(1, terminals), "the terminal, opened first, beside the library")
        XCTAssertNotNil(onPage(0, queries), "the database, opened second, over the library")
        XCTAssertNil(onPage(0, libraries), "the library under the database")
    }

    /// The page's handle: Use Both Pages puts a tool alone across both halves, the other page
    /// waiting under it, and Use Two Pages puts it back.
    func testUseBothPages() throws {
        try launch("terminal")
        let terminal = terminals.firstMatch
        XCTAssertTrue(terminal.waitForExistence(timeout: 30), "the terminal")
        let page = page(1)
        let handle = element("glass-page-handle-1")
        XCTAssertTrue(handle.waitForExistence(timeout: 10), "the second page's handle")
        handle.tap()
        let both = app.buttons["Use Both Pages"].firstMatch
        XCTAssertTrue(both.waitForExistence(timeout: 10), "Use Both Pages in the handle's menu")
        both.tap()
        let spread = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let terminal = self.terminals.firstMatch
            return terminal.exists && terminal.frame.minX < page.minX - 100
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [spread], timeout: 15), .completed,
                       "the terminal across both halves (\(terminals.firstMatch.frame), its page \(page))")
        XCTAssertFalse(element("glass-page-0").exists, "the other page waits under it")
        shoot("both")

        element("glass-page-handle-1").tap()
        let two = app.buttons["Use Two Pages"].firstMatch
        XCTAssertTrue(two.waitForExistence(timeout: 10), "Use Two Pages in the handle's menu")
        two.tap()
        let back = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.element("glass-page-0").exists && self.within(self.terminals.firstMatch.frame, self.page(1))
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [back], timeout: 15), .completed, "two pages again, the terminal on its own")
    }

    /// A terminal waiting under a desktop across both halves has no claim on the keyboard (the owner, 2026-12-21,
    /// with a picture: a terminal's keyboard and its bar under the desktop's own row of the same controls, whatever he
    /// typed going to the terminal he could not see; and the app, sent to the background, never answered again). The
    /// terminal lets go of the keys as its page goes out of sight, and coming back to the app doesn't give it them.
    func testATerminalOutOfSightNeverHasTheKeyboard() throws {
        try launch("pages-desktop", arguments: ["--demo-keyboard"])
        let desktopKeyboard = element("session.keyboard")
        XCTAssertTrue(desktopKeyboard.waitForExistence(timeout: 30), "the desktop over the library")
        let terminal = try XCTUnwrap(onPage(1, terminals), "the terminal on the second page")
        terminal.tap()
        let terminalKeys = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Terminal Keys'")).firstMatch
        XCTAssertTrue(terminalKeys.waitForExistence(timeout: 10), "the terminal's keyboard did not come up (is the simulator's hardware keyboard off?)")

        element("glass-page-handle-0").tap()
        let both = app.buttons["Use Both Pages"].firstMatch
        XCTAssertTrue(both.waitForExistence(timeout: 10), "Use Both Pages in the handle's menu")
        both.tap()
        XCTAssertTrue(element("glass-page-1").waitForNonExistence(timeout: 10), "the desktop across both halves")
        XCTAssertTrue(terminalKeys.waitForNonExistence(timeout: 5), "the terminal out of sight kept the keyboard")
        shoot("both")

        // The desktop's own keyboard: its bar, and only its bar.
        desktopKeyboard.tap()
        let dismiss = element("session.keyboard-dismiss")
        XCTAssertTrue(dismiss.waitForExistence(timeout: 10), "the desktop's keyboard did not come up")
        XCTAssertTrue(desktopKeyboard.waitForNonExistence(timeout: 5), "two bars of the same controls")
        XCTAssertFalse(terminalKeys.exists, "the terminal's bar over the desktop")

        // Out of the app and back, twice, with the desktop's keyboard up.
        for turn in 1...2 {
            // By opening another app: the Home press leaves an open Duo where it is (the simulator, 2026-12-21).
            XCUIApplication(bundleIdentifier: "com.apple.Preferences").activate()
            let away = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                self.app.state == .runningBackground || self.app.state == .runningBackgroundSuspended
            }, object: nil)
            XCTAssertEqual(XCTWaiter().wait(for: [away], timeout: 10), .completed, "the app did not go to the background")
            sleep(3)
            app.activate()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "the app did not come back")
            sleep(2)
            shoot("back \(turn)")
            XCTAssertFalse(terminalKeys.exists, "back in the app (\(turn)), the terminal out of sight took the keyboard")
            XCTAssertNotEqual(dismiss.exists, desktopKeyboard.exists,
                              "back in the app (\(turn)): the keyboard's bar \(dismiss.exists), the status row \(desktopKeyboard.exists)")
        }
    }

    /// Side by side, the keyboard goes to the page tapped and stays there: a desktop whose keyboard was up took it back
    /// from the terminal at its next picture (2026-12-21). Its status row and Keyboard button come back instead.
    func testTheKeyboardGoesToThePageTapped() throws {
        try launch("pages-desktop", arguments: ["--demo-keyboard"])
        let desktopKeyboard = element("session.keyboard"), dismiss = element("session.keyboard-dismiss")
        XCTAssertTrue(desktopKeyboard.waitForExistence(timeout: 30), "the desktop over the library")
        let terminalKeys = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Terminal Keys'")).firstMatch
        for turn in 1...2 {
            desktopKeyboard.tap()
            XCTAssertTrue(dismiss.waitForExistence(timeout: 10), "the desktop's keyboard did not come up (\(turn))")
            XCTAssertTrue(desktopKeyboard.waitForNonExistence(timeout: 5), "two bars of the same controls (\(turn))")
            XCTAssertFalse(terminalKeys.exists, "the terminal's bar with the desktop's keyboard (\(turn))")

            // The on-screen keyboard, or this says nothing of a Duo in the hand: the simulator switches its hardware
            // keyboard back on by itself, and the test passed with it (2026-12-21).
            let keyboard = app.keyboards.firstMatch, window = app.windows.firstMatch
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5) && keyboard.frame.minY < window.frame.maxY - 100,
                          "no on-screen keyboard: the simulator's hardware keyboard is on")
            // In the middle of what shows of the terminal above the keyboard. The keyboard slides a terminal up past the
            // screen's top, and a place told from the terminal's own frame was off the screen.
            let terminal = try XCTUnwrap(onPage(1, terminals), "the terminal").frame
            let shows = terminal.intersection(page(1)).intersection(CGRect(x: 0, y: 0, width: window.frame.width,
                                                                           height: keyboard.frame.minY - 60))
            XCTAssertGreaterThan(shows.height, 100, "the terminal shows above the keyboard: \(terminal)")
            window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: shows.midX - window.frame.minX, dy: shows.midY - window.frame.minY)).tap()
            XCTAssertTrue(terminalKeys.waitForExistence(timeout: 10), "a tap did not give the terminal the keyboard (\(turn))")
            XCTAssertTrue(desktopKeyboard.waitForExistence(timeout: 5), "the desktop's status row did not come back (\(turn))")
            sleep(2)
            XCTAssertTrue(terminalKeys.exists, "the desktop took the keyboard back (\(turn))")
            XCTAssertFalse(dismiss.exists, "the desktop's bar over the terminal's keyboard (\(turn))")
        }
    }

    /// With a hardware keyboard, a terminal alone across both halves hides its bars as on one page, and keeps its rows
    /// and columns as they come and go (the owner, 2026-12-03: "On the wide display, in single pane mode, and a
    /// hardware keyboard attached, hide the controls like above. Both portrait and landscape").
    func testWithAKeyboardATerminalAcrossBothHalvesHidesItsBars() throws {
        try launch("terminal", keyboard: "on")
        XCTAssertTrue(terminals.firstMatch.waitForExistence(timeout: 30), "the terminal")
        let page = page(1)
        let handle = element("glass-page-handle-1")
        XCTAssertTrue(handle.waitForExistence(timeout: 10), "the second page's handle")
        handle.tap()
        let both = app.buttons["Use Both Pages"].firstMatch
        XCTAssertTrue(both.waitForExistence(timeout: 10), "Use Both Pages in the handle's menu")
        both.tap()
        let spread = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let terminal = self.terminals.firstMatch
            return terminal.exists && terminal.frame.minX < page.minX - 100
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [spread], timeout: 15), .completed,
                       "the terminal across both halves (\(terminals.firstMatch.frame), its page \(page))")

        let grid = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "terminal-grid-"))
            .firstMatch
        let back = app.buttons["terminal-workgroup-connections"].firstMatch
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: back)
        XCTAssertEqual(XCTWaiter().wait(for: [hidden], timeout: 8), .completed, "the bars hid")
        let whileHidden = grid.identifier
        shoot("both, hidden \(whileHidden)")
        terminals.firstMatch.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 3), "a tap brought the bars back")
        shoot("both, shown \(grid.identifier)")
        XCTAssertEqual(grid.identifier, whileHidden, "the bars coming back changed the terminal's rows or columns")
        let hiddenAgain = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: back)
        XCTAssertEqual(XCTWaiter().wait(for: [hiddenAgain], timeout: 8), .completed, "the bars hid again")
        XCTAssertEqual(grid.identifier, whileHidden, "the bars hiding again changed the terminal's rows or columns")
    }

    /// Swap Pages: the terminal on the right goes to the left, the library goes to the right, and
    /// each keeps what it shows.
    func testSwapPages() throws {
        try launch("terminal")
        XCTAssertTrue(terminals.firstMatch.waitForExistence(timeout: 30), "the terminal")
        let fold = (min(page(0).maxX, page(1).maxX), max(page(0).minX, page(1).minX))
        XCTAssertGreaterThan(terminals.firstMatch.frame.midX, fold.1, "the terminal starts on the right")
        element("glass-page-handle-1").tap()
        let swap = app.buttons["Swap Pages"].firstMatch
        XCTAssertTrue(swap.waitForExistence(timeout: 10), "Swap Pages in the handle's menu")
        swap.tap()
        let swapped = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.terminals.firstMatch.exists && self.terminals.firstMatch.frame.midX < fold.0
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [swapped], timeout: 15), .completed, "the terminal on the left")
        let library = libraries.firstMatch
        XCTAssertTrue(library.exists && library.frame.midX > fold.1, "the library on the right")
        shoot("swapped")
    }

    /// Show on the Other Page, from the library's Active: the database it shows over the library goes
    /// to the second page, which puts away its terminal for it.
    func testShowOnTheOtherPage() throws {
        try launch("pages")
        let queries = app.descendants(matching: .any).matching(identifier: "db-query-editor")
        XCTAssertTrue(queries.firstMatch.waitForExistence(timeout: 30), "the database")
        XCTAssertNotNil(onPage(0, queries), "the database opened over the library")

        // The database's ⚡: the library under it, on Active.
        let bolts = app.buttons.matching(identifier: "active-connections-bolt")
        let bolt = try XCTUnwrap(onPage(0, bolts), "the database's ⚡")
        bolt.tap()
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'active-session-database:'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 15), "the database under Active")
        shoot("active")
        rows.firstMatch.press(forDuration: 1.2)
        let other = app.buttons["Show on the Other Page"].firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 10), "Show on the Other Page in the row's menu")
        other.tap()
        sleep(2)
        shoot("shown")

        // Switch To opens a database's workspace at its root: its databases.
        let roots = app.navigationBars.matching(identifier: "Databases")
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.onPage(1, roots) != nil
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: 15), .completed, "the database is on the second page")
        XCTAssertNil(onPage(1, terminals), "the second page put its terminal away for it")
    }

    /// All Windows, held from the first page's ⚡ (the database's, over the library) over both pages: the
    /// card it holds for the page in use opens there.
    private func openAllWindowsFromTheFirstPage() throws {
        let bolt = try XCTUnwrap(onPage(0, app.buttons.matching(identifier: "active-connections-bolt")), "the database's ⚡")
        bolt.press(forDuration: 1.2)
        let cards = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'all-windows-card-'"))
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 10), "All Windows' cards")
        shoot("all windows")
    }

    /// The card for a `kind` of session: a terminal's is its window's or its tab's.
    private func card(_ kind: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "all-windows-card-\(kind)")).firstMatch
    }

    /// A card chosen in All Windows opens on the page in use, which puts away what it shows; the
    /// screen shown last, on the other page, is not the one left.
    func testAllWindowsOpensOnThePageInUse() throws {
        try launch("pages")
        let queries = app.descendants(matching: .any).matching(identifier: "db-query-editor")
        XCTAssertTrue(queries.firstMatch.waitForExistence(timeout: 30), "the database")
        XCTAssertNotNil(onPage(1, terminals), "the terminal on the second page")
        try openAllWindowsFromTheFirstPage()
        card("terminal").tap()
        sleep(2)
        shoot("chosen")

        let shown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.onPage(0, self.terminals) != nil && self.onPage(0, queries) == nil
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: 15), .completed,
                       "the terminal on the first page, its database put away")
    }

    /// Show on the Other Page, from a card's menu in All Windows: the database goes to the second
    /// page, which puts away its terminal, and the first page goes back to its library.
    func testAllWindowsShowsOnTheOtherPage() throws {
        try launch("pages")
        let queries = app.descendants(matching: .any).matching(identifier: "db-query-editor")
        XCTAssertTrue(queries.firstMatch.waitForExistence(timeout: 30), "the database")
        try openAllWindowsFromTheFirstPage()
        card("database").press(forDuration: 1.2)
        let other = app.buttons["Show on the Other Page"].firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 10), "Show on the Other Page in the card's menu")
        other.tap()
        sleep(2)
        shoot("shown")

        let roots = app.navigationBars.matching(identifier: "Databases")
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (self.onPage(1, roots) != nil || self.onPage(1, queries) != nil) && self.onPage(1, self.terminals) == nil
                && self.onPage(0, queries) == nil && self.onPage(0, self.libraries) != nil
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: 15), .completed,
                       "the database alone on the second page, the library back on the first")
    }
}
#endif
