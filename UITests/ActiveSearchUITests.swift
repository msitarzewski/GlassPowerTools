#if os(iOS)
import UIKit
import XCTest

/// Active's search (the owner, 2026-12-01: "We also need a search/filter in the active list on all devices. 50+ session
/// is a lot to pilfer."): typing narrows the list as it is typed, by what runs in a session and by its machine; a search
/// that finds nothing says so; clearing it shows everything; and what is chosen is what shows. On iPhone and iPad, over
/// the demo's made-up sessions (`--demo-open active`): Claude Code and a shell on alpha, Codex on build, a shell on nas.
@MainActor
final class ActiveSearchUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The running rows Active lists, one per session, by their identifiers.
    private var runningRows: XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'active-running-'"))
    }

    private func listed() -> Set<String> {
        Set(runningRows.allElementsBoundByIndex.map(\.identifier))
    }

    /// Waits until Active lists `count` running sessions.
    private func waitForListed(_ count: Int, _ message: String, timeout: TimeInterval = 10) {
        let deadline = Date().addingTimeInterval(timeout)
        while listed().count != count, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.25)) }
        XCTAssertEqual(listed().count, count, "\(message) (listed: \(listed().sorted()))")
    }

    /// The system's search field, brought out where iOS keeps it behind a button.
    private func searchField() -> XCUIElement {
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout: 5), app.buttons["Search"].firstMatch.exists {
            app.buttons["Search"].firstMatch.tap()
        }
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Active has no search field")
        return field
    }

    private func type(_ text: String, into field: XCUIElement) {
        if !field.hasKeyboardFocusIfKnown { field.tap() }
        field.typeText(text)
    }

    private func clear(_ field: XCUIElement) {
        let current = (field.value as? String) ?? ""
        if !field.hasKeyboardFocusIfKnown { field.tap() }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
    }

    func testTypingNarrowsActiveAndClearingShowsEverything() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString,
                                "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh|build@192.0.2.11:ssh|nas@192.0.2.12:ssh",
                                "--demo-open", "active"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(runningRows.firstMatch.waitForExistence(timeout: 30), "Active lists no running session")
        waitForListed(4, "the demo's four sessions")
        let everything = listed()
        shoot("01-everything")

        // build's group collapsed: its session is out of sight.
        let build = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'active-machine-' AND label BEGINSWITH 'build'")).firstMatch
        XCTAssertTrue(build.waitForExistence(timeout: 10), "no group for build")
        build.tap()
        waitForListed(3, "build's group collapsed")

        // What runs in it: Codex, on build only. Narrowed as it is typed, and shown though its group was collapsed.
        let field = searchField()
        type("codex", into: field)
        waitForListed(1, "\"codex\" finds the one session running Codex, in build's collapsed group")
        XCTAssertTrue(runningRows.firstMatch.label.localizedCaseInsensitiveContains("release"),
                      "the session running Codex is build's \"release\" (label: \(runningRows.firstMatch.label))")
        shoot("02-codex")

        // A machine's name finds everything on it.
        clear(field)
        type("alpha", into: field)
        waitForListed(2, "\"alpha\" finds both of alpha's sessions")
        shoot("03-alpha")

        // Nothing found: said in plain words, and no rows.
        clear(field)
        type("zzz-nothing", into: field)
        waitForListed(0, "a search that finds nothing lists nothing")
        let said = app.descendants(matching: .any)["active-search-empty"].firstMatch.waitForExistence(timeout: 5)
            || app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No Results'")).firstMatch.exists
        XCTAssertTrue(said, "an empty search result doesn't say so")
        shoot("04-nothing")

        // Cleared: everything again, build's group as it was left, collapsed.
        clear(field)
        waitForListed(3, "clearing the search shows everything, build's group still collapsed")
        build.tap()
        waitForListed(4, "build's group opened again")
        XCTAssertEqual(listed(), everything)
        shoot("05-cleared")
    }

    /// What is chosen is what shows. Rows a search found can be chosen together. On an iPad, where the field stays in the
    /// bar while choosing, a session chosen under one search and hidden by the next is unchosen, so End never reaches a
    /// session out of sight. On an iPhone the system's bar of Open and End takes the field's place while choosing; the
    /// list stays as the search left it, and Done brings the field back with what was typed.
    func testChoosingWorksWhileFiltered() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString,
                                "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh|build@192.0.2.11:ssh|nas@192.0.2.12:ssh",
                                "--demo-open", "active"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(runningRows.firstMatch.waitForExistence(timeout: 30), "Active lists no running session")
        waitForListed(4, "the demo's four sessions")

        let field = searchField()
        type("alpha", into: field)
        waitForListed(2, "\"alpha\" finds both of alpha's sessions")
        // Done typing: the keyboard away, so Select and the rows can be reached.
        if app.keyboards.firstMatch.exists, app.buttons["Search"].firstMatch.isHittable { app.buttons["Search"].firstMatch.tap() }

        let select = app.buttons["active-select"].firstMatch
        XCTAssertTrue(select.waitForExistence(timeout: 10), "no Select")
        select.tap()
        let rows = runningRows.allElementsBoundByIndex
        rows[0].tap()
        rows[1].tap()
        let end = app.buttons["active-end-together"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 10), "no End in selection mode")
        XCTAssertTrue(end.label.contains("2"), "two chosen while filtered (End says: \(end.label))")
        shoot("06-two-chosen")

        guard UIDevice.current.userInterfaceIdiom == .pad else {
            // The iPhone: the field is behind the bar of Open and End; the list is still what "alpha" found.
            XCTAssertEqual(listed().count, 2, "choosing undid the search")
            select.tap()
            let field = searchField()
            XCTAssertEqual(field.value as? String, "alpha", "Done lost what was typed")
            waitForListed(2, "after Done the list is still what \"alpha\" found")
            shoot("07-phone-done")
            return
        }

        // Narrowed to one of them: the other is unchosen.
        type(" jobs", into: searchField())
        waitForListed(1, "\"alpha jobs\" finds alpha's \"jobs\"")
        XCTAssertFalse(end.label.contains("2"), "a session hidden by the search is still chosen (End says: \(end.label))")
        XCTAssertTrue(end.isEnabled, "the one still showing is no longer chosen")
        shoot("07-one-chosen")

        // Something else entirely: nothing chosen shows, so End has nothing to end.
        clear(searchField())
        type("codex", into: searchField())
        waitForListed(1, "\"codex\" finds build's session")
        XCTAssertFalse(end.isEnabled, "End would reach sessions the search hides")
        shoot("08-none-chosen")
    }
}

private extension XCUIElement {
    /// Whether it has the keyboard's focus, where the runner says.
    var hasKeyboardFocusIfKnown: Bool {
        (value(forKey: "hasKeyboardFocus") as? Bool) ?? false
    }
}
#endif
