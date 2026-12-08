//
//  GlassAutoHidingBarsUITests.swift
//  GlassPowerToolsUITests
//
//  A session screen's bars on iPhone and iPad while a hardware keyboard is connected (the owner, 2026-12-01: "auto-hide
//  the interface elements for all of the modes after a couple of seconds. A tap or a mouse move brings them back,
//  overlay style"): they hide two seconds after the screen opens, a tap brings them back over the terminal, and
//  neither changes the terminal's rows and columns, because the terminal has the whole screen all along. Without a
//  keyboard they stay, except on an iPhone Duo stood like a laptop (DuoDeckUITests). On the Duo run it in each pose
//  from Device Hub: folded, open flat on its side and upright, half open on its side and upright.
//
//  The keyboard is the app's word for it (`--demo-hardware-keyboard on|off`), not the simulator's: the simulator
//  reports one or not as the Mac's Simulator is set, which a test can't change. A pointer moved isn't checked: the
//  runner has no pointer to move on iPhone or iPad.
//

#if os(iOS)
import XCTest

@MainActor
final class GlassAutoHidingBarsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        await MainActor.run { continueAfterFailure = false }
    }

    override func tearDown() async throws {
        await MainActor.run { app?.terminate() }
    }

    private func launch(keyboard: Bool) {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString,
                                "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh",
                                "--demo-hardware-keyboard", keyboard ? "on" : "off",
                                "--demo-open", "terminal-tabs", "-blinkingCursor", "NO"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
    }

    /// The top bar's way back to Connections.
    private var back: XCUIElement { app.buttons["terminal-workgroup-connections"].firstMatch }

    /// The terminal's grid, `terminal-grid-<columns>x<rows>` (a UI-test mark).
    private var grid: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "terminal-grid-"))
            .firstMatch
    }

    /// On screen: in the window, not moved out of it with its bar. By its frame: asking a hidden bar's button whether
    /// it can be hit throws in an iPad's window ("Activation point invalid").
    private func barShown(_ element: XCUIElement) -> Bool {
        // One snapshot: asked whether it exists and then for its frame, a bar hiding between the two failed the test
        // ("No matches found", the iPad Air simulator, 2026-12-01).
        guard let snapshot = try? element.snapshot() else { return false }
        let frame = snapshot.frame
        return !frame.isEmpty && app.windows.firstMatch.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
    }

    /// Polls, since whether a bar is hit-testable is no predicate an expectation reads.
    private func wait(_ timeout: TimeInterval, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }

    /// The terminal's text.
    private var terminal: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Terminal")).firstMatch
    }

    /// Where the terminal has its place: an iPhone Duo's page (`glass-page-<index>`, a UI-test mark) when it shows
    /// two, otherwise the window.
    private func place(of element: XCUIElement) -> CGRect {
        let middle = CGPoint(x: element.frame.midX, y: element.frame.midY)
        let pages = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "glass-page-"))
        return pages.allElementsBoundByIndex.map(\.frame).first { $0.contains(middle) } ?? app.windows.firstMatch.frame
    }

    private func attachScreen(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testWithAKeyboardTheBarsHideAndATapBringsThemBackOverTheTerminal() {
        launch(keyboard: true)
        // The terminal, not its bar: the runner takes longer than two seconds to look once the app has settled, and
        // by then the bar has gone.
        XCTAssertTrue(grid.waitForExistence(timeout: 40), "the terminal never reported its grid")
        attachScreen("1 opened")

        XCTAssertTrue(wait(6) { !barShown(back) }, "the bars were still there after six seconds")
        attachScreen("2 bars hidden")
        // Measured once hidden: in its first frames the window still has the status bar this mode hides, and the
        // terminal can be two rows shorter for a moment (93×66, then 93×68 on the iPad simulator).
        let hidden = grid.identifier

        // On the terminal, not the window's middle: on an iPhone Duo open on its side that is the fold between two
        // pages.
        terminal.tap()
        XCTAssertTrue(wait(2) { barShown(back) }, "a tap didn't bring the bars back")
        attachScreen("3 tapped, bars back over the terminal")
        XCTAssertEqual(grid.identifier, hidden, "the bars coming back changed the terminal's rows or columns")

        XCTAssertTrue(wait(6) { !barShown(back) }, "the bars didn't hide again after the tap")
        XCTAssertEqual(grid.identifier, hidden, "the bars hiding changed the terminal's rows or columns")
    }

    /// An iPhone on its side with a keyboard: the terminal has the screen's height, its rows readable to the last.
    /// (The owner, 2026-12-01, on a 17 Pro Max: Codex's input line missing on the phone while a tmux window it shared
    /// with the Mac was 108×4; "the terminal on iPhone is not left to right edge to edge. Should be dynamic based on
    /// screen orientation.")
    func testOnItsSideTheTerminalHasTheScreen() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("an iPhone's landscape") }
        launch(keyboard: true)
        XCTAssertTrue(grid.waitForExistence(timeout: 40), "the terminal never reported its grid")
        let portrait = grid.identifier
        XCUIDevice.shared.orientation = .landscapeLeft
        RunLoop.current.run(until: Date().addingTimeInterval(4))
        // The iPhone Duo simulator turns only from Device Hub: upright, it stayed upright, and this measured the
        // upright terminal three times (2026-12-04, stood like a laptop and open flat).
        let window = app.windows.firstMatch.frame
        guard window.width > window.height else {
            throw XCTSkip("the device didn't turn on its side (\(window.size)); turn it from Device Hub")
        }
        attachScreen("landscape left, bars hidden")
        let left = grid.identifier
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        attachScreen("landscape left, tapped")
        XCUIDevice.shared.orientation = .landscapeRight
        RunLoop.current.run(until: Date().addingTimeInterval(4))
        attachScreen("landscape right, bars hidden")
        let right = grid.identifier
        XCUIDevice.shared.orientation = .portrait
        print("grids: portrait \(portrait), landscape left \(left), landscape right \(right)")
        let rows = { (id: String) in Int(id.split(separator: "x").last ?? "") ?? 0 }
        XCTAssertGreaterThanOrEqual(rows(left), 15, "on its side the terminal had \(left)")
        XCTAssertGreaterThanOrEqual(rows(right), 15, "on its side the terminal had \(right)")
    }

    func testWithoutAKeyboardTheBarsStay() throws {
        launch(keyboard: false)
        XCTAssertTrue(back.waitForExistence(timeout: 40), "the terminal's bar never appeared")
        RunLoop.current.run(until: Date().addingTimeInterval(5))
        // An iPhone Duo stood like a laptop hides them without a keyboard, its keys below the fold (2026-12-03):
        // DuoDeckUITests.testATerminalsBarsHideStoodLikeALaptop. The deck's switch below the fold says it stands so.
        if app.descendants(matching: .any).matching(identifier: "glass-fold-deck-keyboard").firstMatch.exists {
            throw XCTSkip("stood like a laptop the bars hide without a keyboard (DuoDeckUITests)")
        }
        attachScreen("no keyboard, five seconds on")
        XCTAssertTrue(barShown(back), "the bars hid without a hardware keyboard")
        // An iPhone's terminal goes to the glass, keyboard or not (the owner, 2026-12-01: "We're also still not 100%
        // wide on iPhone"): it had 20 points a side. Up to the column an iPhone Duo keeps along one side for the
        // status bar and the bar's buttons (iOS's vertical bar, Back among them), which content stays out of while
        // the bars stay.
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCTAssertTrue(terminal.waitForExistence(timeout: 5), "the terminal's text")
            // Its page when an iPhone Duo open on its side shows two.
            let area = place(of: terminal)
            let text = terminal.frame
            let column = back.frame
            if column.minX >= text.maxX - 1 {
                // Back in a column on the right: the terminal from the left edge to the column.
                XCTAssertLessThanOrEqual(text.minX - area.minX, 10, "the terminal \(text) in \(area)")
                XCTAssertLessThanOrEqual(column.minX - text.maxX, 30, "the terminal \(text) short of the column at \(column)")
            } else if column.maxX <= text.minX + 1 {
                XCTAssertLessThanOrEqual(area.maxX - text.maxX, 10, "the terminal \(text) in \(area)")
                XCTAssertLessThanOrEqual(text.minX - column.maxX, 30, "the terminal \(text) short of the column at \(column)")
            } else {
                // Back above the text, in a bar, not beside it: the text never runs under it. Turned one way on its
                // side, an iPhone Duo's terminal ran under the column, Back over its last columns (2026-12-04).
                XCTAssertFalse(column.minY < text.maxY - 1 && column.maxY > text.minY + 1,
                               "the terminal's text \(text) runs under Back \(column)")
                XCTAssertLessThanOrEqual(area.width - text.width, 10, "the terminal \(text) in \(area)")
            }
        }
    }
}
#endif
