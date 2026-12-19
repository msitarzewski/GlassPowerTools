//
//  GlassSessionOrbUITests.swift
//  GlassPowerToolsUITests
//
//  A session window shrunk into its orb on Vision Pro, and grown back (the owner, 2026-10-15: "a
//  persistent system level session/service icon that shrinks a window into a small preview").
//  Driven on the visionOS simulator from `--demo-open terminal`, a terminal that connects to
//  nothing. The orb is captured from outside while the test waits (rule 11).
//

#if os(visionOS)
import XCTest

@MainActor
final class GlassSessionOrbUITests: XCTestCase {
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

    func testATerminalWindowShrinksIntoItsOrbAndGrowsBack() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "terminal"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))

        let shrink = element("session-orb-shrink")
        XCTAssertTrue(shrink.waitForExistence(timeout: 40), "no Shrink to Orb in the terminal's bar")
        XCTAssertTrue(element("terminal-footer-new-tab").exists, "the bar is not the terminal's")
        shrink.tap()

        let orb = element("session-orb")
        XCTAssertTrue(orb.waitForExistence(timeout: 10), "the window did not become its orb")
        // Its bar goes with it.
        XCTAssertTrue(element("terminal-footer-new-tab").waitForNonExistence(timeout: 5), "the bar stayed beside the orb")
        // For the capture from outside.
        sleep(8)

        orb.tap()
        XCTAssertTrue(element("terminal-footer-new-tab").waitForExistence(timeout: 10), "the window did not grow back")
        XCTAssertFalse(orb.exists, "the orb stayed")
    }

    /// D88: with Settings ▸ Appearance ▸ Orbs on Into the Dock, Shrink to Orb closes the terminal's
    /// window into the dock, where its orb waits; a pinch on it brings the window back. The dock stays,
    /// with the window's orb in it (D119; until 0.4.705 it went, and came back wherever visionOS put it).
    func testATerminalWindowShrinksIntoTheDockAndComesBack() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "terminal",
                                "-com.glasspowertools.orbs.inDock", "YES"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))

        let shrink = element("session-orb-shrink")
        XCTAssertTrue(shrink.waitForExistence(timeout: 40), "no Shrink to Orb in the terminal's bar")
        shrink.tap()

        let dock = element("orb-dock")
        XCTAssertTrue(dock.waitForExistence(timeout: 10), "the dock did not open")
        XCTAssertTrue(element("terminal-footer-new-tab").waitForNonExistence(timeout: 10),
                      "the terminal's window stayed open beside the dock")
        let orb = dock.descendants(matching: .any).matching(identifier: "session-orb").firstMatch
        XCTAssertTrue(orb.waitForExistence(timeout: 10), "the window has no orb in the dock")
        // For the capture from outside.
        sleep(8)

        orb.tap()
        XCTAssertTrue(element("terminal-footer-new-tab").waitForExistence(timeout: 15), "the window did not come back")
        XCTAssertFalse(dock.waitForNonExistence(timeout: 5), "the dock went when its last window came back")
        XCTAssertTrue(orb.exists, "the window back has no orb in the dock")
    }

    /// D107, every window since D119 (the owner, 2026-11-13: "a toggle to allow all windows to show in the dock all the
    /// time"; 2026-12-16, the dock "initially built as a way for me to see windows and tabs as they need attention"):
    /// with Into the Dock, the dock opens at launch and lists the open terminal while its window stays open. A pinch
    /// on that orb brings the window forward and closes nothing; put away and brought back, the dock stays.
    /// Usually about 95 s: the runner places no tap on visionOS ("hit point {-1, -1}"), and the pinch on the open
    /// window's orb also lands in the terminal (its log: `tap1 ended at=22,80`, `keyboard taken=true`). A terminal
    /// holding the keyboard never reports its animations idle, so the next tap waits the runner's 60 s
    /// (2026-11-13, on a simulator of its own, twice).
    func testEveryOpenWindowIsInTheDock() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "terminal",
                                "-com.glasspowertools.orbs.inDock", "YES"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))

        let window = element("terminal-footer-new-tab")
        XCTAssertTrue(window.waitForExistence(timeout: 40), "no terminal window")
        let dock = element("orb-dock")
        XCTAssertTrue(dock.waitForExistence(timeout: 15), "the dock did not open with Into the Dock")
        let orb = dock.descendants(matching: .any).matching(identifier: "session-orb").firstMatch
        XCTAssertTrue(orb.waitForExistence(timeout: 10), "the open window has no orb in the dock")
        XCTAssertTrue(window.exists, "listing the window in the dock closed it")
        // For the capture from outside.
        sleep(8)

        orb.tap()
        XCTAssertFalse(window.waitForNonExistence(timeout: 3), "a pinch on an open window's orb closed the window")
        XCTAssertTrue(dock.exists, "the dock went")

        element("session-orb-shrink").tap()
        XCTAssertTrue(window.waitForNonExistence(timeout: 10), "Shrink to Orb left the window open")
        XCTAssertTrue(orb.waitForExistence(timeout: 10), "the window put away has no orb")
        orb.tap()
        XCTAssertTrue(window.waitForExistence(timeout: 15), "the window did not come back")
        XCTAssertFalse(dock.waitForNonExistence(timeout: 3), "the dock went with the setting on")
        XCTAssertTrue(orb.exists, "the window back has no orb")
    }

    /// D88: an orb held and let go on another takes its place in the dock (the owner, 2026-10-25:
    /// "pinch/click and hold on a docked window to move its order so muscle memory can land"). Two
    /// terminal windows, each shrunk into the dock as it opens (`--demo-session-orb`). The hold is
    /// UIKit's since 2026-10-26, so a quick drag scrolls the dock, and the runner's hold reaches no
    /// UIKit recognizer (a press came out as a pinch), so `--demo-dock-carry` carries the last orb
    /// onto the first through what a hold does; the hold itself is the headset's to show.
    func testAnOrbCarriedOntoAnotherTakesItsPlace() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "terminal-move",
                                "--demo-session-orb", "--demo-dock-carry", "-com.glasspowertools.orbs.inDock", "YES"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))

        let dock = element("orb-dock")
        XCTAssertTrue(dock.waitForExistence(timeout: 40), "the dock did not open")
        let orbs = dock.descendants(matching: .any).matching(identifier: "session-orb")
        let both = expectation(for: NSPredicate(format: "count == 2"), evaluatedWith: orbs)
        XCTAssertEqual(XCTWaiter().wait(for: [both], timeout: 20), .completed, "two windows, two orbs in the dock")
        // Both put away: the carry comes 6 s after (D119: the bar shows open windows too, so two orbs came first).
        XCTAssertTrue(element("session-orb-shrink").waitForNonExistence(timeout: 20), "a window stayed open")
        sleep(1)
        // Along the bar's line, left to right: by height first, an orb still settling from its wobble a hundredth
        // of a point higher came first, and one carry in five read the wrong order before or after it
        // (2026-12-18: "[bravo, alpha]" with bravo's frame at x 287 and alpha's at 137).
        func names() -> [String] {
            orbs.allElementsBoundByIndex.map { ($0.frame.midX, $0.label) }.sorted { $0.0 < $1.0 }.map(\.1)
        }
        let before = names()
        XCTAssertEqual(Set(before).count, 2, "each orb named for its window: \(before)")
        let moved = expectation(for: NSPredicate { _, _ in names() == before.reversed() }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: 20), .completed,
                       "the orb carried onto the first did not take its place: \(names()) from \(before); frames "
                       + orbs.allElementsBoundByIndex.map { "\($0.label) \($0.frame)" }.joined(separator: ", "))
    }

    /// D88: a database goes into the dock as its machine's orb, and comes back with its session:
    /// until the dock, closing a database's window disconnected it, and a session that ended would
    /// leave no orb in the dock. The dock stays (D119). (The demo desktop is on throwaway storage,
    /// which the app does not list, so a desktop is not driven here; such a window shrinks where it is.)
    func testADatabaseShrinksIntoTheDockAndComesBackStillConnected() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "database",
                                "-com.glasspowertools.orbs.inDock", "YES"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))

        let shrink = element("session-orb-shrink")
        XCTAssertTrue(shrink.waitForExistence(timeout: 40), "no Shrink to Orb in the database's bar")
        sleep(2)
        shrink.tap()

        let dock = element("orb-dock")
        XCTAssertTrue(dock.waitForExistence(timeout: 10), "the dock did not open")
        XCTAssertTrue(shrink.waitForNonExistence(timeout: 10), "the database's window stayed open")
        let orb = dock.descendants(matching: .any).matching(identifier: "session-orb").firstMatch
        XCTAssertTrue(orb.waitForExistence(timeout: 10), "the database has no orb in the dock: its session ended")
        // For the capture from outside.
        sleep(6)

        orb.tap()
        XCTAssertTrue(shrink.waitForExistence(timeout: 15), "the database did not come back")
        XCTAssertFalse(dock.waitForNonExistence(timeout: 5), "the dock went when its last window came back")
    }

    // MARK: The bar's row, sizes, scroll, Connections menu and side (the owner, 2026-10-26; 2026-11-05; 2026-12-16)

    /// Two terminal windows shrunk into the dock as they open, at one of its five sizes (`stop`, the middle one
    /// unless given); its widest shortened to `longest`, so one orb is out of sight.
    private func dockTwoTerminals(stop: Int? = nil, longest: Int? = nil) -> (dock: XCUIElement, orbs: XCUIElementQuery, connections: XCUIElement) {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "terminal-move",
                                "--demo-session-orb", "-com.glasspowertools.orbs.inDock", "YES"]
            + (stop.map { ["-com.glasspowertools.orbs.dockSize.stop", String($0)] } ?? [])
            + (longest.map { ["--demo-dock-longest", String($0)] } ?? [])
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let dock = element("orb-dock")
        XCTAssertTrue(dock.waitForExistence(timeout: 40), "the dock did not open")
        let orbs = dock.descendants(matching: .any).matching(identifier: "session-orb")
        let both = expectation(for: NSPredicate(format: "count == 2"), evaluatedWith: orbs)
        XCTAssertEqual(XCTWaiter().wait(for: [both], timeout: 20), .completed, "two windows, two orbs in the dock")
        // Every window is in the bar, open or put away: wait for both windows to have gone into it.
        let away = element("session-orb-shrink")
        XCTAssertTrue(away.waitForNonExistence(timeout: 20), "a window stayed open")
        let connections = dock.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Open Connections")).firstMatch
        XCTAssertTrue(connections.waitForExistence(timeout: 10), "no Connections in the dock")
        // The landing.
        sleep(3)
        // At its start. The two windows dock a moment apart, and an orb docked out of sight is scrolled to (as it
        // should be), so each test began scrolled or not by that race (2026-11-05: the quick-drag test started with
        // Connections at -246, the two dockings 44 ms apart in the app's log, and failed).
        let back = element("orb-dock-more-left")
        for _ in 0..<3 where back.exists {
            back.tap()
            sleep(1)
        }
        return (dock, orbs, connections)
    }

    /// Always a row (D119): Connections, then each orb beside the last, one orb high at the middle size, three
    /// quarters of 320 and its insets (`GlassOrbBar`). A dock set vertical before 0.4.705 was a column whose top
    /// climbed out of sight as it grew (the owner, 2026-12-16: "The main dock is showing out side of the display").
    func testTheDockIsARow() {
        let (dock, orbs, connections) = dockTwoTerminals()
        let row = orbs.allElementsBoundByIndex.map(\.frame).sorted { $0.minX < $1.minX }
        let lead = connections.frame
        XCTAssertTrue(row.allSatisfy { abs($0.midY - lead.midY) < lead.height / 2 }, "not one row: \(row) \(lead)")
        XCTAssertGreaterThan(row[0].minX, lead.maxX, "the first orb is not beside Connections")
        XCTAssertGreaterThan(row[1].minX, row[0].maxX - 20, "the second orb is not beside the first: \(row)")
        XCTAssertEqual(dock.frame.height, 0.75 * (320 + 2 * 16), accuracy: 2, "not one orb high at the middle size: \(dock.frame)")
        // For the capture from outside.
        sleep(4)
    }

    /// "It's too big on vision pro, like it needs a 1/2 size version (or a slider with 5 stops)" (2026-12-16): at the
    /// smallest of its five sizes the bar is half as high, and narrower by a third, though no narrower than a window may
    /// be (`GlassOrbBar.narrowest`, 320): Connections and two windows take 293 there.
    func testTheDockHasFiveSizes() {
        let (middle, _, _) = dockTwoTerminals()
        let atMiddle = middle.frame.size
        app.terminate()

        let (smallest, orbs, connections) = dockTwoTerminals(stop: 0)
        let size = smallest.frame.size
        XCTAssertEqual(size.height, 0.5 * (320 + 2 * 16), accuracy: 2, "not half an orb high: \(size)")
        XCTAssertEqual(size.width, max(320, atMiddle.width * 0.5 / 0.75), accuracy: 4,
                       "not two thirds of the middle size, or a window's narrowest: \(size) \(atMiddle)")
        let lead = connections.frame
        XCTAssertTrue(orbs.allElementsBoundByIndex.allSatisfy { abs($0.frame.midY - lead.midY) < lead.height / 2 },
                      "the orbs are not in Connections' row")
        // For the capture from outside.
        sleep(4)
    }

    /// "Make sure the a pinch and drag scrolls the dock 100% of the time": a dock too short for its
    /// orbs scrolls under a quick drag that starts on an orb, and the orb is not carried.
    func testAQuickDragOnAnOrbScrollsTheDock() {
        // Connections and one orb in view, the other past the end.
        let (_, orbs, connections) = dockTwoTerminals(longest: 400)
        let first = orbs.allElementsBoundByIndex.min { $0.frame.minX < $1.frame.minX }!
        let before = connections.frame.minX
        let names = orbs.allElementsBoundByIndex.map(\.label)
        first.swipeLeft()
        sleep(2)
        XCTAssertLessThan(connections.frame.minX, before - 40, "the dock did not scroll: Connections stayed at \(before)")
        XCTAssertEqual(orbs.allElementsBoundByIndex.map(\.label), names, "a quick drag carried an orb")
    }

    /// "We need end arrows to show that there's more to scroll to in the dock": a bar showing one of
    /// its two orbs has an arrow at its end and none at its start; a pinch on it scrolls an orb, and
    /// the arrow at its start comes.
    func testTheDockShowsArrowsWhereThereIsMore() {
        let (_, _, connections) = dockTwoTerminals(longest: 400)
        let ahead = element("orb-dock-more-right"), back = element("orb-dock-more-left")
        XCTAssertTrue(ahead.waitForExistence(timeout: 10), "no arrow where there is more")
        XCTAssertFalse(back.exists, "an arrow at the start, with nothing there")
        let before = connections.frame.minX
        ahead.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5), "no arrow at the start after scrolling")
        XCTAssertLessThan(connections.frame.minX, before - 60, "the arrow did not scroll the dock an orb")
        XCTAssertFalse(ahead.exists, "an arrow at the end, with nothing more there")
    }

    /// "Clicking the orb icon puts the window into the dock, but because the dock 'window' shrunk when the window was
    /// moved out of the dock, it gets reinserted on a new row. That's not expected behavior" (2026-11-05); "It doesn't
    /// stay in position when the last window moves" (2026-12-16): an orb brings its window back and keeps its place,
    /// so the bar keeps its size; the window goes into it again, into the same row.
    func testAWindowDockedAgainGoesBackIntoTheRow() {
        let (dock, orbs, connections) = dockTwoTerminals()
        let before = dock.frame.size
        let names = orbs.allElementsBoundByIndex.map(\.label)
        orbs.firstMatch.tap()
        let shrink = element("session-orb-shrink")
        XCTAssertTrue(shrink.waitForExistence(timeout: 15), "the window did not come back")
        sleep(2)
        XCTAssertEqual(orbs.count, 2, "the window back has no orb in the dock")
        XCTAssertEqual(dock.frame.width, before.width, accuracy: 2, "the dock changed size as a window came back: \(dock.frame)")
        shrink.tap()
        XCTAssertTrue(shrink.waitForNonExistence(timeout: 10), "the window did not go back into the dock")
        sleep(2)
        XCTAssertEqual(dock.frame.size.width, before.width, accuracy: 2, "the dock changed size: \(dock.frame)")
        XCTAssertEqual(dock.frame.height, before.height, accuracy: 2, "the dock grew a row: \(dock.frame)")
        XCTAssertEqual(orbs.allElementsBoundByIndex.map(\.label), names, "the orbs changed places")
        let lead = connections.frame
        for orb in orbs.allElementsBoundByIndex {
            XCTAssertLessThan(abs(orb.frame.midY - lead.midY), lead.height / 2, "an orb is not in Connections' row: \(orb.frame)")
        }
        // For the capture from outside.
        sleep(4)
    }

    /// "Give it functionality with pinch and hold actions": held, Connections in the dock offers Dock
    /// Settings (the owner, 2026-10-27: "No menu on the connections icon
    /// with pinch and hold").
    func testHoldingConnectionsInTheDockOpensItsMenu() {
        let (_, _, connections) = dockTwoTerminals()
        connections.press(forDuration: 1.5)
        // A menu's items are found by their words, as the library's row menu is.
        let settings = app.buttons["Dock Settings"].firstMatch
        let appeared = settings.waitForExistence(timeout: 10)
        XCTAssertTrue(appeared, "pinch and hold on Connections showed no menu")
        // For the capture from outside.
        sleep(4)
    }

    /// A window from the bar comes back above it (D88, D119). Beside a vertical dock until 0.4.705
    /// (2026-10-26). The runner reads each window's frame in that window's own space, so the dock says
    /// the side it chose (`orb-dock-last-side`); where the window stands is the capture's to show.
    func testAWindowFromTheDockComesBackAboveIt() {
        let (_, orbs, _) = dockTwoTerminals()
        orbs.firstMatch.tap()
        XCTAssertTrue(element("terminal-footer-new-tab").waitForExistence(timeout: 15), "the window did not come back")
        XCTAssertEqual(element("orb-dock-last-side").value as? String, "above",
                       "a window from the dock did not come back above it")
        // For the capture from outside.
        sleep(4)
    }

    /// A desktop's window is held to its display's shape (W38). As its orb it is freed to take the
    /// orb's size; grown back, it is held again — it stayed free after a round trip. The hold itself
    /// is visionOS's and can't be read here: the run logs it (`app.glassdt` / `window-aspect`,
    /// `event=aspect-geometry uniform=…`), read from outside after the grow.
    func testADesktopShrinksIntoItsOrbAndGrowsBack() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "desktop"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))

        let shrink = element("session-orb-shrink")
        XCTAssertTrue(shrink.waitForExistence(timeout: 40), "no Shrink to Orb in the desktop's bar")
        XCTAssertTrue(element("session.display").exists, "the bar is not the desktop's")
        // The shape held first, as a desktop opens.
        sleep(3)
        shrink.tap()

        let orb = element("session-orb")
        XCTAssertTrue(orb.waitForExistence(timeout: 10), "the desktop did not become its orb")
        // For the capture from outside.
        sleep(8)

        orb.tap()
        XCTAssertTrue(element("session.display").waitForExistence(timeout: 10), "the desktop did not grow back")
        // For the shape to be held again, and logged.
        sleep(4)
    }

    /// The owner, 2026-10-15: "redraw the tabs around the orb evenly distributed with a preview in the
    /// orb on hover", and a pinch on one grows the window back on it.
    func testAWindowsTabsRingItsOrbAndOneGrowsItBack() {
        app = XCUIApplication()
        // With two terminals the orb is the view menu's own action (a pinch on it, 2026-10-21). It was
        // shrunk by the demo four seconds in, which raced the runner: once it waited eight seconds for
        // the app to settle, the bar was gone before it looked (2026-10-26).
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "terminal-tabs"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))

        let views = element("vision-terminal-presentation")
        XCTAssertTrue(views.waitForExistence(timeout: 40), "no view menu in the bar")
        XCTAssertEqual(element("session-orb-shrink").exists, false, "Shrink to Orb beside a view menu that offers the orb")
        views.tap()
        XCTAssertTrue(element("session-orb").waitForExistence(timeout: 20), "the window did not become its orb")
        let dots = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "session-orb-tab-"))
        let both = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 2"), object: dots)
        XCTAssertEqual(XCTWaiter().wait(for: [both], timeout: 10), .completed, "the window's two tabs are not on the ring")
        // For the capture from outside.
        sleep(8)

        dots.element(boundBy: 1).tap()
        XCTAssertTrue(element("terminal-footer-new-tab").waitForExistence(timeout: 10), "a tab's dot did not grow the window back")
        XCTAssertEqual(dots.count, 0, "the ring stayed")
    }
}
#endif
