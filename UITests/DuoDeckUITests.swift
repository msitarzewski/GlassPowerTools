//
//  DuoDeckUITests.swift
//  GlassPowerToolsUITests
//
//  The deck below an iPhone Duo's fold (D93): stood like a small laptop, a remote desktop sits above
//  the fold and its trackpad below. Run on the Duo simulator stood like a laptop (Device Hub:
//  Partially Open, then Rotate Right, with Simulate Hardware Keyboard off); anywhere else there is
//  no fold, and the tests skip. Driven from `--demo-open desktop`, which connects to nothing.
//

#if os(iOS)
import XCTest

private extension XCUIElement {
    func waitForLabel(_ label: String, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: self)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}

@MainActor
final class DuoDeckUITests: XCTestCase {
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

    private func launchDesktop() throws -> XCUIElement {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "desktop", "--demo-keyboard"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let pad = element("desktop-fold-trackpad")
        guard pad.waitForExistence(timeout: 30) else {
            throw XCTSkip("needs an iPhone Duo stood like a laptop")
        }
        return pad
    }

    /// A finger on the trackpad moves the remote pointer: the pad says where it is.
    func testTheTrackpadMovesTheRemotePointer() throws {
        let pad = try launchDesktop()
        let before = pad.value as? String
        let start = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4))
        start.press(forDuration: 0.05, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.6)))
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", before ?? ""), object: pad)
        XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: 10), .completed,
                       "the pointer stayed at \(before ?? "nowhere")")
    }

    /// A terminal's fresh fold brings the keyboard up, and the deck's switch puts it away and back.
    func testATerminalsFoldBringsUpTheKeyboard() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh",
                                "--demo-open", "btop", "--demo-keyboard"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let toggle = element("glass-fold-deck-keyboard")
        guard toggle.waitForExistence(timeout: 30) else { throw XCTSkip("needs an iPhone Duo stood like a laptop") }
        let keys = app.keyboards.firstMatch
        XCTAssertTrue(keys.waitForExistence(timeout: 10), "the fold brought up the keyboard")
        // The keyboard is below the fold, so the terminal above it keeps its rows and columns as the keyboard comes and
        // goes: iOS's keyboard room begins 17 points above the fold, and a terminal fitted to it went from 25 rows to 23
        // (2026-12-07).
        let grid = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "terminal-grid-"))
            .firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 30), "the terminal's grid")
        // Past the bars hiding, two seconds in.
        RunLoop.current.run(until: Date().addingTimeInterval(4))
        let withKeyboard = grid.identifier
        toggle.tap()
        XCTAssertTrue(keys.waitForNonExistence(timeout: 10), "the switch put the keyboard away")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        XCTAssertEqual(grid.identifier, withKeyboard, "putting the keyboard away changed the terminal's rows or columns")
        toggle.tap()
        XCTAssertTrue(keys.waitForExistence(timeout: 10), "and brought it back")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        XCTAssertEqual(grid.identifier, withKeyboard, "bringing the keyboard back changed the terminal's rows or columns")
    }

    /// The editor's strip types at the cursor: a key a phone's keyboard hides, one tap.
    func testTheEditorsStripTypesAtTheCursor() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh",
                                "--demo-open", "editor", "--demo-keyboard"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let strip = element("editor-fold-strip")
        guard strip.waitForExistence(timeout: 30) else { throw XCTSkip("needs an iPhone Duo stood like a laptop") }
        let text = app.textViews.firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10), "the document's text")
        // The project's files open over the left of the window on the unfolded Duo, over the strip's
        // first keys: a tap in the text, right of them, closes them and puts the cursor there.
        text.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.3)).tap()
        sleep(1)
        let before = (text.value as? String) ?? ""
        let brace = strip.buttons["Type {"].firstMatch
        XCTAssertTrue(brace.waitForExistence(timeout: 5), "the strip's { key")
        brace.tap()
        let typed = XCTNSPredicateExpectation(
            predicate: NSPredicate { object, _ in
                ((object as? XCUIElement)?.value as? String).map { $0.filter { $0 == "{" }.count > before.filter { $0 == "{" }.count } ?? false
            }, object: text)
        XCTAssertEqual(XCTWaiter().wait(for: [typed], timeout: 10), .completed, "the { reached the document")
    }

    /// A database's strip types into its SQL: a key a phone's keyboard hides, one tap.
    func testTheDatabasesStripTypesIntoTheQuery() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh+database",
                                "--demo-open", "database", "--demo-keyboard"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let strip = element("db-fold-strip")
        guard strip.waitForExistence(timeout: 30) else { throw XCTSkip("needs an iPhone Duo stood like a laptop") }
        let query = element("db-query-editor")
        XCTAssertTrue(query.waitForExistence(timeout: 10), "the query's text")
        let before = (query.value as? String) ?? ""
        let star = strip.buttons["Type *"].firstMatch
        XCTAssertTrue(star.waitForExistence(timeout: 5), "the strip's * key")
        star.tap()
        let typed = XCTNSPredicateExpectation(
            predicate: NSPredicate { object, _ in
                ((object as? XCUIElement)?.value as? String).map { $0.filter { $0 == "*" }.count > before.filter { $0 == "*" }.count } ?? false
            }, object: query)
        XCTAssertEqual(XCTWaiter().wait(for: [typed], timeout: 10), .completed, "the * reached the query")
    }

    /// Below the fold, the desktop's own keys and the trackpad at once; a shortcut button, held,
    /// takes the next key typed with what is armed: Control, then T, makes it Ctrl+T.
    func testAShortcutRecordsFromTheKeys() throws {
        let pad = try launchDesktop()
        let keys = element("desktop-fold-keys")
        XCTAssertTrue(keys.waitForExistence(timeout: 10), "the desktop's keys")
        XCTAssertTrue(pad.exists, "and the trackpad, at once")
        let shortcut = element("desktop-fold-shortcut-0")
        XCTAssertTrue(shortcut.waitForExistence(timeout: 5), "the first shortcut")
        XCTAssertEqual(shortcut.label, "Ctrl+C", "Copy, on a PC")
        shortcut.press(forDuration: 1.0)
        XCTAssertTrue(shortcut.waitForLabel("Recording shortcut 1", timeout: 5), "held, it records")
        element("desktop-fold-key-control").tap()
        element("desktop-fold-key-t").tap()
        XCTAssertTrue(shortcut.waitForLabel("Ctrl+T", timeout: 5), "Control and T, recorded (\(shortcut.label))")
    }

    /// Stood like a laptop, the remote screen has the top half's full width, from 30 points down, where the screen's
    /// rounded corners barely cut its top row, to the fold (the owner, 2026-11-03: "give the full width to the VM after
    /// the curve"; 2026-12-07, when it ran up under them and they cut the desktop's top corners: "Bring the top down to
    /// the bottom of the curve? ... Yep", then at 40 points "feels like a lot of room up there ... try 30"). No status
    /// bar and no navigation bar: the bar's controls are small, in the 40-point band over the remote screen's top,
    /// clear of the corners — Back, Settings, Clipboard and the ⚡ — and the band hides after a moment as the bars do in
    /// this pose (2026-12-03, half folded: "the terminal top nav doesn't hide when idle ... Nor does it on Desktop"),
    /// the remote screen staying where it is. A tap on the screen brings it back; the trackpad, below the fold, never
    /// does. Back still leaves the desktop. (The library kept under the desktop has a bar and a "Connections" of its
    /// own in the tree, so the bar's chevron is looked for in a bar.)
    func testTheRemoteScreenHasTheTopHalfBelowItsHidingBand() throws {
        let pad = try launchDesktop()
        let screen = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Remote desktop")).firstMatch
        XCTAssertTrue(screen.waitForExistence(timeout: 10), "the remote screen")
        let back = element("session.laptop.back")
        // The band hides two seconds in, and hidden it isn't there at all: by the time the runner looks it may have
        // gone, so a tap on the screen brings it back first.
        if !back.waitForExistence(timeout: 1) { screen.tap() }
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Back, in the band")
        // One look at the whole tree, while the band is there: asked one by one, the band could hide part way through.
        let tree = try app.snapshot()
        func all(_ node: XCUIElementSnapshot) -> [XCUIElementSnapshot] { [node] + node.children.flatMap(all) }
        let nodes = all(tree)
        let window = try XCTUnwrap(nodes.first { $0.elementType == .window }).frame
        let screenFrame = try XCTUnwrap(nodes.first { $0.label == "Remote desktop" }).frame
        XCTAssertEqual(screenFrame.width, window.width, accuracy: 1, "the full width: \(screenFrame) in \(window)")
        XCTAssertEqual(screenFrame.minY - window.minY, 30, accuracy: 1,
                       "30 points down, where the rounded corners barely cut it: \(screenFrame)")
        // The demo's desktop is 16:9 and doesn't fill the room above the fold: drawn at its own height at the top, the
        // black to spare below it (2026-12-07, "put it at the top, keep 30"), not centred with half of it above.
        XCTAssertEqual(screenFrame.height, screenFrame.width * 1080 / 1920, accuracy: 1,
                       "the remote screen at the picture's own height, at the top: \(screenFrame)")
        XCTAssertFalse(nodes.filter { $0.elementType == .navigationBar }.flatMap(all)
                           .contains { $0.elementType == .button && $0.label == "Connections" },
                       "no navigation bar with Back over the desktop")
        for (name, matches) in [("Back", { (node: XCUIElementSnapshot) in node.identifier == "session.laptop.back" }),
                                ("Settings", { $0.identifier == "session.display" }),
                                ("Clipboard", { $0.elementType == .button && $0.label == "Clipboard" }),
                                ("the ⚡", { $0.identifier == "active-connections-bolt" })] {
            // Every match: a control and its own label can both carry the name, at one place.
            let frames = nodes.filter(matches).map(\.frame)
            XCTAssertFalse(frames.isEmpty, "\(name) in the band")
            XCTAssertTrue(frames.allSatisfy { $0.maxY <= window.minY + 41 }, "\(name) in the 40-point band: \(frames)")
            // Out of the screen's rounded corners, as far as the system says for a band this high (20 points on
            // the Duo; at the band's own 12-point floor a control's top corner would be under the curve).
            XCTAssertTrue(frames.allSatisfy { $0.minX >= window.minX + 16 && $0.maxX <= window.maxX - 16 },
                          "\(name) clear of the corners: \(frames)")
        }
        let remote = screenFrame
        // Hidden, the band is gone (taken away rather than kept with accessibility switched off, 2026-12-07): shown is
        // Back there, in the window.
        XCTAssertTrue(wait(6) { !bandShown() }, "the band was still there after six seconds")
        XCTAssertTrue(same(screen.frame, remote),
                      "the band hiding moved or resized the remote screen: \(screen.frame) after \(remote)")
        pad.tap()
        pad.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)))
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertFalse(bandShown(), "the trackpad, below the fold, brought the band back")

        // A finger on the remote screen is the desktop's too: with a hardware keyboard it takes the keys, and the
        // keyboard's bar can come up to the fold (the Duo simulator, 2026-12-03). So the band is checked against the
        // screen as it is after the tap, shown and then hidden again, with nothing else between.
        screen.tap()
        XCTAssertTrue(wait(3) { bandShown() }, "a tap on the screen didn't bring the band back")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertTrue(bandShown(), "the band went again within a second of the tap")
        let withBand = screen.frame
        XCTAssertTrue(wait(6) { !bandShown() }, "the band didn't hide again after the tap")
        XCTAssertTrue(same(screen.frame, withBand),
                      "the band hiding again moved or resized the remote screen: \(screen.frame) after \(withBand)")
        screen.tap()
        XCTAssertTrue(wait(3) { bandShown() }, "a second tap didn't bring the band back")
        // The runner taps where accessibility says Back is in front. Kept in the tree while hidden and shown again, Back
        // lost that to what was behind the band, the remote screen (2026-12-04) and then the library kept under the
        // session (2026-12-07); the runner tapped Back's corner, outside its circle, and missed. A finger at its centre
        // always worked.
        back.tap()
        XCTAssertTrue(screen.waitForNonExistence(timeout: 10), "Back left the desktop")
    }

    /// Stood like a laptop, a terminal's bars hide after a moment as with a hardware keyboard, its rows and columns
    /// unchanged; a tap on the terminal brings them back, and typing on the keyboard below the fold never does (the
    /// owner, 2026-12-03, half folded: "the terminal top nav doesn't hide when idle for a few seconds").
    func testATerminalsBarsHideStoodLikeALaptop() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh",
                                "--demo-open", "terminal", "--demo-keyboard", "-blinkingCursor", "NO"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        guard element("glass-fold-deck-keyboard").waitForExistence(timeout: 30) else {
            throw XCTSkip("needs an iPhone Duo stood like a laptop")
        }
        let grid = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "terminal-grid-"))
            .firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 30), "the terminal's grid")
        let back = app.buttons["terminal-workgroup-connections"].firstMatch
        XCTAssertTrue(back.waitForNonExistence(timeout: 8), "the bars were still there after eight seconds")
        let hidden = grid.identifier
        // Its top row on the screen, with the keyboard up: the work above the fold kept a height measured as the bars
        // hid, too tall for the room the keyboard left, and went 17 points off the top (2026-12-07).
        let window = app.windows.firstMatch
        let drawing = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "terminal-drawing-")).firstMatch
        XCTAssertTrue(drawing.exists, "the terminal's drawing")
        XCTAssertGreaterThanOrEqual(drawing.frame.minY, window.frame.minY - 0.5,
                                    "the terminal's top went off the screen as the bars hid")

        // Below the fold: the keyboard, typing, or the deck. By where, not by key: the keyboard's keys have no frames
        // the runner can tap in this pose.
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.75)).tap()
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.8)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertFalse(back.exists, "a touch below the fold brought the bars back")

        let terminal = app.textViews.matching(NSPredicate(format: "label == 'Terminal'")).firstMatch
        terminal.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 3), "a tap on the terminal didn't bring the bars back")
        XCTAssertEqual(grid.identifier, hidden, "the bars coming back changed the terminal's rows or columns")
        XCTAssertTrue(back.waitForNonExistence(timeout: 6), "the bars didn't hide again")
        XCTAssertEqual(grid.identifier, hidden, "the bars hiding changed the terminal's rows or columns")
    }

    /// The same frame to half a point: drawn at a desktop's own proportions, a remote screen's height is no whole number
    /// of points, and two reads of it can differ in the last digit.
    private func same(_ a: CGRect, _ b: CGRect) -> Bool {
        [a.minX - b.minX, a.minY - b.minY, a.width - b.width, a.height - b.height].allSatisfy { abs($0) < 0.5 }
    }

    /// The band's Back in the window, not faded out and moved up out of it.
    private func bandShown() -> Bool {
        guard let snapshot = try? element("session.laptop.back").snapshot() else { return false }
        return snapshot.frame.minY >= app.windows.firstMatch.frame.minY - 0.5
    }

    /// Polls, since where an element is is no predicate an expectation reads.
    private func wait(_ timeout: TimeInterval, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }

    /// The deck's switch trades the trackpad for the keyboard and back.
    func testTheSwitchTradesTheTrackpadForTheKeyboard() throws {
        let pad = try launchDesktop()
        let toggle = element("glass-fold-deck-keyboard")
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "the deck's switch")
        toggle.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard came up")
        XCTAssertTrue(pad.waitForNonExistence(timeout: 10), "the trackpad gave the keyboard its room")
        toggle.tap()
        XCTAssertTrue(pad.waitForExistence(timeout: 10), "the trackpad came back")
    }

    /// The desktop's own keys are the size they were after the iPhone's keyboard has been up and away again (the owner,
    /// 2026-12-21: "Did we change the custom keyboard somehow? It feels smaller?").
    func testTheKeysKeepTheirSizeAfterTheKeyboard() throws {
        _ = try launchDesktop()
        let keys = element("desktop-fold-keys"), toggle = element("glass-fold-deck-keyboard")
        XCTAssertTrue(keys.waitForExistence(timeout: 10), "the keys")
        sleep(2)
        let before = keys.frame
        print("KEYS before \(before)")
        for turn in 1...3 {
            toggle.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard came up")
            app.keyboards.firstMatch.keys.element(boundBy: 4).tap()
            toggle.tap()
            XCTAssertTrue(keys.waitForExistence(timeout: 10), "the keys came back")
            // To a point: laid out again, they land a third of a point off. Always against the first, so it can't add up.
            let kept = wait(3) { abs(keys.frame.minY - before.minY) <= 1 && abs(keys.frame.height - before.height) <= 1 }
            print("KEYS after \(turn) \(keys.frame)")
            XCTAssertTrue(kept, "the keys came back at \(keys.frame), and were at \(before)")
        }
    }

    /// The Magnifier steps aside for the iPhone's keyboard, comes back as the pointer moves, goes again as text is
    /// typed, and is there when the trackpad is.
    func testTheMagnifierStepsAsideForTheKeyboard() throws {
        let pad = try launchDesktop()
        let lens = element("session.loupe-lens"), toggle = element("glass-fold-deck-keyboard")
        element("session.loupe").tap()
        XCTAssertTrue(lens.waitForExistence(timeout: 10), "the Magnifier did not come up")
        toggle.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard came up")
        XCTAssertTrue(lens.waitForNonExistence(timeout: 5), "the lens stayed with the keyboard up")
        let screen = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Remote desktop")).firstMatch
        screen.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: screen.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.6)))
        XCTAssertTrue(lens.waitForExistence(timeout: 5), "the pointer moved, and the lens did not come back")
        app.keyboards.firstMatch.keys.element(boundBy: 4).tap()
        XCTAssertTrue(lens.waitForNonExistence(timeout: 5), "the lens stayed while text was typed")
        toggle.tap()
        XCTAssertTrue(pad.waitForExistence(timeout: 10), "the trackpad came back")
        XCTAssertTrue(lens.waitForExistence(timeout: 5), "the lens did not come back with the trackpad")
    }
}
#endif
