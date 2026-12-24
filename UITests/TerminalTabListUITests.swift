#if os(iOS)
import XCTest

/// The iPhone's tab list (2026-12-05, the owner on the flat menu it replaced: "this needs the hierarchical view like the
/// sidebar/tabs"): the name at the top opens the window's tabs as the sidebar's rows, each agent's workers set in under
/// it, and says so to VoiceOver, which can't see the indent. Skips where the name isn't the switcher (an iPad's tab bar).
@MainActor
final class TerminalTabListUITests: XCTestCase {
    private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testTheTabListSetsWorkersInUnderTheirAgent() throws {
        let app = XCUIApplication()
        // A driver, two of its workers and a terminal on its own (`demoAgentTree`, set three seconds in).
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "agent-tree"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let switcher = app.buttons["terminal-workgroup-session-switcher"].firstMatch
        guard switcher.waitForExistence(timeout: 30) else {
            throw XCTSkip("no switcher at the top: this device shows its tabs another way")
        }
        sleep(5)
        switcher.tap()

        let rows = (0..<4).map { app.buttons["terminal-tab-list-row-\($0)"].firstMatch }
        XCTAssertTrue(rows[0].waitForExistence(timeout: 10), "the name does not open the tab list")
        XCTAssertTrue(rows[3].exists, "the list does not hold the window's four terminals")
        XCTAssertFalse(app.buttons["terminal-tab-list-row-4"].exists, "the list holds more than the window's terminals")
        sleep(1)
        shoot(app, "01-tab-list")

        // Named as the switcher names them: these have no names of their own, so "Terminal N · server".
        let values = rows.map { ($0.value as? String) ?? "" }
        XCTAssertFalse(values[0].contains("worker of"), "the driver is set in as a worker: \(values[0])")
        XCTAssertTrue(values[1].hasPrefix("worker of Terminal 1 · ✳ Audit the relay"),
                      "the first worker is not under its driver: \(values[1])")
        XCTAssertTrue(values[2].hasPrefix("worker of Terminal 1 · ✳ Audit the relay"),
                      "the second worker is not under its driver: \(values[2])")
        XCTAssertFalse(values[3].contains("worker of"), "the terminal on its own is set in: \(values[3])")
        XCTAssertEqual(rows.map(\.label), ["Terminal 1 · ✳ Audit the relay", "Terminal 2 · Relay review",
                                           "Terminal 3 · ✳ Path tests", "Terminal 4 · notes"],
                       "the rows are not the window's, in its order")

        // A tap shows that tab and closes the list.
        rows[3].tap()
        XCTAssertTrue(rows[0].waitForNonExistence(timeout: 5), "choosing a tab leaves the list open")
        XCTAssertEqual(switcher.value as? String, "Terminal 4 · notes", "the chosen tab is not the one on screen")

        // Held, the name still offers the tab on screen's menu.
        switcher.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Get Info…"].firstMatch.waitForExistence(timeout: 5), "the name, held, offers no menu")
        shoot(app, "02-name-held")
    }

    /// A row's held menu acts on that row's tab, not the one on screen: Rename Tab… on a worker below renames it. And
    /// choosing in it closes the list, as a choice in a menu does, also when it opens nothing (iOS closes the list
    /// itself for a sheet or an alert, but not for Copy tmux Session Name).
    func testRenamingFromARowsMenu() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "agent-tree"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let switcher = app.buttons["terminal-workgroup-session-switcher"].firstMatch
        guard switcher.waitForExistence(timeout: 30) else {
            throw XCTSkip("no switcher at the top: this device shows its tabs another way")
        }
        sleep(5)
        switcher.tap()
        let worker = app.buttons["terminal-tab-list-row-2"].firstMatch
        XCTAssertTrue(worker.waitForExistence(timeout: 10), "the name does not open the tab list")
        worker.press(forDuration: 1.2)
        let copy = app.buttons["Copy tmux Session Name"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 10), "a row in tmux, held, offers Copy tmux Session Name")
        copy.tap()
        XCTAssertTrue(worker.waitForNonExistence(timeout: 5), "the list stays open after a choice in a row's menu")

        switcher.tap()
        XCTAssertTrue(worker.waitForExistence(timeout: 10), "the name does not open the tab list again")
        worker.press(forDuration: 1.2)
        let rename = app.buttons["Rename Tab…"].firstMatch
        XCTAssertTrue(rename.waitForExistence(timeout: 10), "a row, held, offers Rename Tab…")
        rename.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Rename Tab… opens no alert")
        field.typeText("path checks")
        app.buttons["Rename"].firstMatch.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "the alert stays")
        XCTAssertEqual(switcher.value as? String, "Terminal 1 · ✳ Audit the relay", "renaming another tab changed the one on screen")
        switcher.tap()
        XCTAssertTrue(worker.waitForExistence(timeout: 10))
        XCTAssertEqual(worker.label, "path checks", "the worker held is not the one renamed")
        shoot(app, "03-renamed")
    }

    /// An agent's terminals collapse under it (D126; the owner, 2026-12-20: "'turn up' a tab with kids"): a tap at the
    /// agent's row's leading edge, where its bar is, hides the two it opened, the list staying open and the row counting
    /// them; its held menu expands them again. The tap goes to that edge: the target's middle is the agent's mark, which
    /// only chooses the tab.
    func testAnAgentsTerminalsCollapseUnderIt() throws {
        let app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "agent-tree"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let switcher = app.buttons["terminal-workgroup-session-switcher"].firstMatch
        guard switcher.waitForExistence(timeout: 30) else {
            throw XCTSkip("no switcher at the top: this device shows its tabs another way")
        }
        sleep(5)
        XCTAssertEqual(switcher.value as? String, "Terminal 1 · ✳ Audit the relay", "the agent is not the tab in front")
        switcher.tap()
        let rows = (0..<4).map { app.buttons["terminal-tab-list-row-\($0)"].firstMatch }
        XCTAssertTrue(rows[3].waitForExistence(timeout: 10), "the name does not open the tab list")
        let fold = app.buttons["terminal-tab-list-fold-0"].firstMatch
        XCTAssertTrue(fold.exists, "the agent's row has nothing to collapse with")
        XCTAssertEqual(fold.label, "Collapse the Tabs It Opened")
        XCTAssertFalse(app.buttons["terminal-tab-list-fold-1"].exists || app.buttons["terminal-tab-list-fold-3"].exists,
                       "a terminal that opened none has something to collapse")

        fold.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5)).tap()
        XCTAssertTrue(rows[1].waitForNonExistence(timeout: 5), "the tabs its agent opened still show")
        XCTAssertFalse(rows[2].exists)
        XCTAssertTrue(rows[0].exists && rows[3].exists, "the list closed, or took the agent or the other terminal with it")
        XCTAssertEqual(switcher.value as? String, "Terminal 1 · ✳ Audit the relay", "collapsing changed the tab in front")
        XCTAssertEqual(fold.label, "Expand the 2 Tabs It Opened")
        XCTAssertTrue(((rows[0].value as? String) ?? "").contains("2 tabs collapsed under it"),
                      "the agent's row doesn't say what it hides: \(rows[0].value ?? "")")
        shoot(app, "04-collapsed")

        rows[0].press(forDuration: 1.2)
        let expand = app.buttons["Expand the Tabs It Opened"].firstMatch
        XCTAssertTrue(expand.waitForExistence(timeout: 10), "the agent's row, held, offers no Expand")
        expand.tap()
        XCTAssertTrue(rows[1].waitForExistence(timeout: 5) && rows[2].exists, "expanding doesn't show them again")
        XCTAssertEqual(fold.label, "Collapse the Tabs It Opened")
    }

    /// The owner, 2026-12-23, on his Duo: "the Active view doesn't reliably show sub tabs. It does in the terminal tab
    /// list, but not in the active view"; "And there's no filter in the grid view." The window's grid narrows to the
    /// terminal whose bell rang and back, and Active lists the window's tabs under their agent.
    func testTheGridFiltersAndActiveSetsWorkersInUnderTheirAgent() throws {
        let app = XCUIApplication()
        // The terminal on its own rings half a minute in, once it has been shown and left.
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh",
                                "--demo-open", "agent-tree", "--demo-bell", "3@30"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let switcher = app.buttons["terminal-workgroup-session-switcher"].firstMatch
        guard switcher.waitForExistence(timeout: 30) else {
            throw XCTSkip("no switcher at the top: this device shows its tabs another way")
        }
        sleep(5)
        for row in [3, 0] {
            switcher.tap()
            let choice = app.buttons["terminal-tab-list-row-\(row)"].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 10), "the name does not open the tab list")
            choice.tap()
            XCTAssertTrue(choice.waitForNonExistence(timeout: 5))
        }

        app.buttons["terminal-view-menu"].firstMatch.tap()
        let grid = app.buttons["Grid"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 10), "Terminal View offers no Grid")
        grid.tap()
        let tiles = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'terminal-overview-tab-'"))
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 10), "no grid")
        XCTAssertEqual(tiles.count, 4)
        let needsYou = app.buttons["Needs You 1"].firstMatch
        XCTAssertTrue(needsYou.waitForExistence(timeout: 40), "the grid has no filter, or it doesn't count the bell")
        sleep(1)
        shoot(app, "06-grid")
        needsYou.tap()
        XCTAssertTrue(tiles.element(boundBy: 1).waitForNonExistence(timeout: 5), "Needs You leaves out nothing")
        XCTAssertEqual(tiles.firstMatch.label, "notes")
        shoot(app, "07-grid-needs-you")
        app.buttons["Finished"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Nothing Finished"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["All 4"].firstMatch.tap()
        XCTAssertTrue(tiles.element(boundBy: 3).waitForExistence(timeout: 5), "All doesn't bring the others back")
        tiles.firstMatch.tap()
        XCTAssertTrue(tiles.firstMatch.waitForNonExistence(timeout: 5), "choosing a tile leaves the grid open")

        app.buttons["active-connections-bolt"].firstMatch.tap()
        let rows = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'active-session-terminal-tab:'"))
        XCTAssertTrue(rows.element(boundBy: 3).waitForExistence(timeout: 15), "Active doesn't list the window's four tabs")
        sleep(3)
        shoot(app, "08-active")
        let values = (0..<4).map { (rows.element(boundBy: $0).value as? String) ?? "" }
        XCTAssertFalse(values[0].contains("worker of"), "the agent's own row is set in: \(values[0])")
        for value in values[1...2] {
            XCTAssertTrue(value.hasPrefix("worker of ") && value.contains("Audit the relay"), "not under its agent: \(value)")
        }
        XCTAssertFalse(values[3].contains("worker of"), "the terminal on its own is set in: \(values[3])")
    }

    /// With the keyboard up the list has less room than its rows want: it takes the room the popover gets and scrolls
    /// in it, from its first row to its last. Kept at its own height it ran past the popover's edges, its first and last
    /// rows cut off where no scrolling reached them (the owner's Duo, open, 2026-12-07: "the tab switcher needs to scroll
    /// properly").
    func testWithTheKeyboardUpTheTabListScrollsToEveryRow() throws {
        let app = XCUIApplication()
        // Twelve tabs (`many-tabs`), more than the room above a phone's keyboard holds.
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "many-tabs", "--demo-keyboard"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let switcher = app.buttons["terminal-workgroup-session-switcher"].firstMatch
        guard switcher.waitForExistence(timeout: 30) else {
            throw XCTSkip("no switcher at the top: this device shows its tabs another way")
        }
        let keyboard = app.keyboards.firstMatch
        if !keyboard.waitForExistence(timeout: 5) {
            app.textViews.matching(NSPredicate(format: "label == 'Terminal'")).firstMatch.tap()
        }
        guard keyboard.waitForExistence(timeout: 10) else {
            throw XCTSkip("no keyboard on the screen: the simulator has a hardware keyboard connected")
        }
        sleep(2)
        switcher.tap()

        let popover = app.popovers.firstMatch
        let list = app.descendants(matching: .any).matching(identifier: "terminal-tab-list").firstMatch
        let first = app.buttons["terminal-tab-list-row-0"].firstMatch
        let last = app.buttons["terminal-tab-list-row-11"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10), "the name does not open the tab list")
        XCTAssertTrue(popover.exists, "the tab list is not in a popover")
        sleep(1)
        shoot(app, "04-keyboard-up")
        // The list inside its popover, and the popover above the keyboard. Kept at its own height, the list ran 112
        // points above the popover and 74 below it on the Duo's inner screen, open (both measured, 0.4.697).
        let box = popover.frame
        XCTAssertTrue(list.frame.minY >= box.minY - 0.5 && list.frame.maxY <= box.maxY + 0.5,
                      "the list runs past its popover's edges: \(list.frame) in \(box)")
        XCTAssertLessThanOrEqual(box.maxY, keyboard.frame.minY + 0.5,
                                 "the popover runs down behind the keyboard: \(box), keyboard \(keyboard.frame)")

        // Scrolled by dragging in the part of the list that shows, measured from the popover. On the Duo XCUITest's
        // swipes refuse a popover's scroll view ("visible frame is empty"), and a point measured from the app goes to
        // its outer screen (display 0, 2026-12-07); one measured from an element goes to that element's screen.
        let shown = list.frame.intersection(box)
        XCTAssertGreaterThan(shown.height, 54, "the list shows less than a row: \(list.frame) in \(box)")
        func at(_ y: CGFloat) -> XCUICoordinate {
            popover.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: shown.midX - box.minX, dy: shown.minY + shown.height * y - box.minY))
        }
        // The top: the first row whole in the part that shows.
        for _ in 0..<3 where first.frame.minY < shown.minY - 0.5 {
            at(0.2).press(forDuration: 0.05, thenDragTo: at(0.9), withVelocity: .fast, thenHoldForDuration: 0)
        }
        XCTAssertGreaterThanOrEqual(first.frame.minY, shown.minY - 0.5,
                                    "the first row is cut off at the top: \(first.frame), the list showing \(shown)")
        // The bottom: the last row whole in the part that shows, then chosen.
        for _ in 0..<6 where last.frame.maxY > shown.maxY + 0.5 {
            at(0.9).press(forDuration: 0.05, thenDragTo: at(0.1), withVelocity: .fast, thenHoldForDuration: 0)
        }
        sleep(1)
        let row = last.frame
        XCTAssertLessThanOrEqual(row.maxY, shown.maxY + 0.5,
                                 "the last row is cut off at the bottom: \(row), the list showing \(shown)")
        XCTAssertGreaterThanOrEqual(row.minY, shown.minY - 0.5, "the last row scrolled past the top: \(row) in \(shown)")
        shoot(app, "05-scrolled-to-the-end")
        last.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(last.waitForNonExistence(timeout: 5), "choosing a tab leaves the list open")
        XCTAssertTrue((switcher.value as? String ?? "").hasSuffix("Task 12"),
                      "the last tab is not the one on screen: \(switcher.value as? String ?? "")")
    }
}
#endif
