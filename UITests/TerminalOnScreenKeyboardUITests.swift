//
//  TerminalOnScreenKeyboardUITests.swift
//  GlassPowerToolsUITests
//
//  A hardware keyboard going away (asleep, off, out of reach) on iPhone or iPad: the system keyboard stays down rather
//  than coming up by itself over the terminal that had the keys, and a tap on the terminal, or Show Keyboard at the
//  left of the bar at the foot of the screen, brings it (the owner, 2026-12-01: "no on screen keyboard unless I ask for
//  it", as on Vision Pro; his iPhone's keyboard slept, and the system keyboard left a terminal on its side four rows).
//
//  The keyboard is the app's word for it (`--demo-hardware-keyboard leaves`: connected, then gone six seconds in), as
//  the simulator's can't be connected or taken away by a test.
//
//  The on-screen keyboard slides the terminal up rather than shortening or scaling it (the owner, 2026-12-02: "On a
//  mobile device, you can't not see what you're typing"): its rows and columns stay the keyboard-down ones, and the
//  cursor's row is drawn above the keyboard and its bar. XCUITest can't see where the drawing was moved, so the app
//  marks the cursor's row with an element inside what moves (`terminal-cursor-row`, UI tests only), and the top of the
//  terminal's room with the grid's mark (`terminal-grid-<columns>x<rows>`, at the room's top-left corner).
//

#if os(iOS)
import XCTest

@MainActor
final class TerminalOnScreenKeyboardUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        await MainActor.run { continueAfterFailure = false }
    }

    override func tearDown() async throws {
        await MainActor.run {
            app?.terminate()
            XCUIDevice.shared.orientation = .portrait
        }
    }

    private func attachScreen(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testWhenTheKeyboardGoesTheOnScreenOneWaitsToBeAskedFor() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--ui-testing-keep-diagnostics",
                                "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh",
                                "--demo-hardware-keyboard", "leaves",
                                // The terminal takes the keys as the app does; a demo otherwise never does, for clean
                                // screenshots (`focusIfActive`).
                                "--demo-keyboard",
                                "--demo-open", "terminal-tabs", "-blinkingCursor", "NO"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let grid = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "terminal-grid-"))
            .firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 40), "the terminal never opened")
        // With the keyboard connected, a tap gives the terminal the keys and asks for nothing.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertEqual(app.keyboards.count, 0, "no on-screen keyboard with a keyboard connected")

        // Six seconds in, the keyboard goes.
        let show = app.buttons["terminal-accessory-show-keyboard"]
        XCTAssertTrue(show.waitForExistence(timeout: 12), "the bar at the foot of the screen offers Show Keyboard")
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        attachScreen("1 the keyboard went")
        XCTAssertEqual(app.keyboards.count, 0, "the on-screen keyboard came up by itself as the keyboard went")

        // A tap on the terminal asks for it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "a tap didn't bring the on-screen keyboard")
        attachScreen("2 tapped")
    }

    // MARK: The keyboard's slide

    /// Several screens of output, the cursor on the last row: upright and on its side, the keyboard leaves the rows and
    /// columns as they were and the drawing slides up until the cursor's row is just above the keyboard's bar.
    func testTheKeyboardSlidesTheTerminalRatherThanShrinkingIt() {
        let grid = launch("terminal-path")
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            putTheKeyboardDown()
            let before = grid.identifier
            let downRow = cursorRow.frame
            let name = orientation == .portrait ? "upright" : "on its side"
            XCTAssertTrue(bringTheKeyboard(), "no on-screen keyboard came up (\(name))")
            attachScreen("keyboard up, \(name), several screens of output")
            XCTAssertEqual(grid.identifier, before, "the keyboard changed the terminal's grid (\(name))")
            let row = assertCursorRowShown(name, grid: grid)
            XCTAssertLessThan(row.minY, downRow.minY - 1, "the drawing didn't move up (\(name)): \(cursorRow.value ?? "")")
            XCTAssertEqual(row.height, downRow.height, accuracy: 0.5, "the text changed size (\(name))")
        }
    }

    /// Turned with the keyboard up, which iOS hides and shows again: the grid is the one the new shape gives with no
    /// keyboard at all, and the cursor's row is in sight. A first try at keeping the grid kept the one it had as each
    /// keyboard came, and kept a four-row one here.
    func testTurningWithTheKeyboardUpKeepsTheWholeGrid() {
        let grid = launch("terminal-path")
        // Each shape's grid with no keyboard. With no hardware keyboard the terminal takes the keys as it opens, and
        // iOS's keyboard comes with them: put down first.
        var whole: [UIDeviceOrientation: String] = [:]
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            putTheKeyboardDown()
            XCTAssertEqual(app.keyboards.count, 0, "the on-screen keyboard didn't go down")
            whole[orientation] = grid.identifier
        }

        // Up, then turned both ways with it up.
        XCTAssertTrue(bringTheKeyboard(), "no on-screen keyboard came up")
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            RunLoop.current.run(until: Date().addingTimeInterval(2.5))
            XCTAssertTrue(app.keyboards.firstMatch.exists, "the keyboard went down as the phone turned")
            let name = orientation == .portrait ? "upright" : "on its side"
            attachScreen("turned with the keyboard up, \(name)")
            XCTAssertEqual(grid.identifier, whole[orientation],
                           "turned with the keyboard up, the grid isn't the shape's own (\(name))")
            assertCursorRowShown("turned \(name)", grid: grid)
        }
    }

    /// A short session, its cursor high up, with type-ahead's chips over the keyboard: upright nothing moves; on its
    /// side, where the keyboard leaves only a few rows, the drawing moves up no further than the cursor's row's top.
    func testAShortSessionMovesOnlyAsFarAsItsCursorNeeds() {
        let grid = launch("terminal-typeahead")
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            putTheKeyboardDown()
            let before = grid.identifier
            let downRow = cursorRow.frame
            let name = orientation == .portrait ? "upright" : "on its side"
            XCTAssertTrue(bringTheKeyboard(), "no on-screen keyboard came up (\(name))")
            attachScreen("keyboard up, \(name), a short session")
            XCTAssertEqual(grid.identifier, before, "the keyboard changed the terminal's grid (\(name))")
            let row = assertCursorRowShown(name, grid: grid)
            if orientation == .portrait {
                XCTAssertEqual(row.minY, downRow.minY, accuracy: 0.5,
                               "a cursor high on the screen moved the drawing: \(cursorRow.value ?? "")")
            }
        }
    }

    // MARK: Helpers

    /// Opens `surface` with no hardware keyboard, the terminal taking the keys; the grid's mark.
    private func launch(_ surface: String) -> XCUIElement {
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--ui-testing-keep-diagnostics",
                                "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh",
                                "--demo-hardware-keyboard", "off", "--demo-keyboard",
                                "--demo-open", surface, "-blinkingCursor", "NO"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let grid = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "terminal-grid-"))
            .firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 40), "the terminal never opened")
        XCTAssertTrue(cursorRow.waitForExistence(timeout: 10), "the cursor's row isn't marked (a Debug build?)")
        return grid
    }

    /// The element over the cursor's row, inside what the keyboard moves.
    private var cursorRow: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "terminal-cursor-row").firstMatch
    }

    private func putTheKeyboardDown() {
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        if app.keyboards.firstMatch.exists { app.buttons["Dismiss Keyboard"].firstMatch.tap() }
        RunLoop.current.run(until: Date().addingTimeInterval(2))
    }

    /// A tap on the terminal's upper part brings the keyboard; true once it is up and the slide has settled.
    /// Its keys, not only its bar: a simulator that has seen a hardware keyboard shows the bar alone, which covers
    /// nothing of the terminal and would let every check here pass with nothing moved (run on 2026-12-02 until the
    /// simulator's `AutomaticMinimizationEnabled` was turned off).
    private func bringTheKeyboard() -> Bool {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        guard app.keyboards.firstMatch.waitForExistence(timeout: 5) else { return false }
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        XCTAssertGreaterThan(app.keyboards.firstMatch.keys.count, 10,
                             "only the keyboard's bar came up, no keys: the simulator takes a hardware keyboard to be there")
        return true
    }

    /// The highest of what covers the terminal's foot: the keyboard, the bar on it and type-ahead's chips over that.
    /// The keyboard's own frame only where it spans the screen: on its side XCUITest gives it upright (-162, 0, 162,
    /// 874 measured), so its bar's frame says where it begins there.
    private func coverTop() -> (top: CGFloat, what: String) {
        let screen = app.windows.firstMatch.frame
        let keyboard = app.keyboards.firstMatch.frame
        var top = screen.maxY
        var what = "keyboard \(keyboard)"
        if keyboard.width >= screen.width - 1 { top = min(top, keyboard.minY) }
        let bar = app.toolbars.containing(NSPredicate(format: "label == %@", "Dismiss Keyboard")).firstMatch
        if bar.exists, bar.frame.height > 0 {
            top = min(top, bar.frame.minY)
            what += ", its bar \(bar.frame)"
        } else {
            let dismiss = app.buttons["Dismiss Keyboard"].firstMatch
            if dismiss.exists { top = min(top, dismiss.frame.minY) }
            what += ", Dismiss \(dismiss.frame)"
        }
        let chips = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Suggested commands"))
            .firstMatch
        if chips.exists, chips.frame.height > 0 {
            top = min(top, chips.frame.minY)
            what += ", chips \(chips.frame)"
        }
        return (top, what)
    }

    /// The cursor's row lies in the terminal's room, below its top, and above whatever covers its foot.
    @discardableResult
    private func assertCursorRowShown(_ name: String, grid: XCUIElement) -> CGRect {
        let row = cursorRow.frame
        let cover = coverTop()
        let detail = "cursor row \(row) (\(cursorRow.value ?? "")), room's top \(grid.frame.minY), \(cover.what)"
        XCTContext.runActivity(named: "\(name): \(detail)") { _ in }
        XCTAssertGreaterThan(app.keyboards.firstMatch.keys.count, 10, "the keyboard has no keys up (\(name))")
        XCTAssertGreaterThan(row.height, 4, "no cursor row (\(name)): \(detail)")
        XCTAssertGreaterThanOrEqual(row.minY, grid.frame.minY - 0.5, "the cursor's row went off the top (\(name)): \(detail)")
        XCTAssertLessThanOrEqual(row.maxY, cover.top + 0.5, "the cursor's row is under the keyboard (\(name)): \(detail)")
        return row
    }
}
#endif
