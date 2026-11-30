//
//  TerminalSelectionOnIPhoneUITests.swift
//  GlassPowerToolsUITests
//
//  Touch and hold copies (the owner, 2026-11-29: "Touch to copy is super finicky on iOS... taps
//  don't regeister half the time. Sometimes when they do it shows paste, not copy!"). SwiftTerm's
//  hold opened a menu of Select, Select All and Paste with nothing selected, so there was no Copy;
//  its double tap went to a program that has the mouse (tmux, Claude Code full screen) as two
//  clicks. Now a hold selects the word held and offers Copy, as Apple's text does and as the
//  headset's hold has since 2026-10-15 (`GlassTerminalSelectionUITests`). Run on an iPhone and an
//  iPad.
//
//  Driven from `--demo-open terminal-tmux`: the alternate screen with the mouse asked for and a
//  status line redrawn every 0.4 s, over the words "select these words on the screen".
//

#if os(iOS)
import XCTest

@MainActor
final class TerminalSelectionOnIPhoneUITests: XCTestCase {
    private var app: XCUIApplication!

    /// The lengths of `terminal-tmux`'s words, "select these words on the screen".
    private static let wordLengths: Set<Int> = [2, 3, 5, 6]
    /// And of `terminal-tmux-short`'s, "drag ends of this text with care".
    private static let shortWordLengths: Set<Int> = [2, 4]

    override func setUp() async throws {
        await MainActor.run { continueAfterFailure = false }
    }

    override func tearDown() async throws {
        await MainActor.run { app?.terminate() }
    }

    private func launch(_ surface: String) {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString,
                                "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh",
                                "--demo-open", surface]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(terminal.waitForExistence(timeout: 40), "no terminal")
        // The demo's screen drawn and the mouse asked for before any gesture.
        sleep(3)
    }

    private var terminal: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Terminal")).firstMatch
    }

    /// The terminal while it has a selection (UI-testing runs only): `terminal-selection-active-<characters>`.
    private var selected: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "terminal-selection-active")).firstMatch
    }

    private var selectedCount: Int? {
        guard selected.exists else { return nil }
        return Int(selected.identifier.split(separator: "-").last ?? "")
    }

    /// An edit menu's item by its title.
    private func menuItem(_ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ AND (elementType == %d OR elementType == %d)", title,
            XCUIElement.ElementType.menuItem.rawValue, XCUIElement.ElementType.button.rawValue)).firstMatch
    }

    /// Spots a column or so apart near the left of a row near the top, above where the keyboard
    /// comes up. Every row of the demos has text there, on any width: a wide screen ends a wrapped
    /// line's second row before its middle (the first iPad run held there, on nothing).
    private var wordSpots: [XCUICoordinate] {
        let left = terminal.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.2))
        return [20, 30, 40, 50].map { left.withOffset(CGVector(dx: $0, dy: 0)) }
    }

    /// Makes `gesture` at each spot in turn until one selects a whole word (a spot on a space
    /// selects nothing), and says where.
    private func selectAWord(lengths: Set<Int> = wordLengths, by gesture: (XCUICoordinate) -> Void) -> XCUICoordinate? {
        for spot in wordSpots {
            gesture(spot)
            if selected.waitForExistence(timeout: 3), lengths.contains(selectedCount ?? 0) { return spot }
            if selected.exists { clearSelection() }
        }
        attach("no spot selected a word")
        return nil
    }

    private func clearSelection() {
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        _ = selected.waitForNonExistence(timeout: 3)
    }

    private func hideKeyboard() {
        let dismiss = app.buttons["Dismiss Keyboard"]
        if dismiss.exists, dismiss.isHittable { dismiss.tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard stayed up")
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        let lines = app.debugDescription.split(separator: "\n")
            .filter { $0.contains("MenuItem") || $0.contains("Menu") || $0.contains("Button") || $0.contains("terminal-selection") }
        print("TREE \(name):\n" + lines.prefix(60).joined(separator: "\n"))
    }

    func testAHoldSelectsTheWordAndOffersCopy() {
        launch("terminal-tmux")
        XCTAssertNotNil(selectAWord { $0.press(forDuration: 0.8) }, "no hold selected a word")
        let copy = menuItem("Copy").waitForExistence(timeout: 5)
        if !copy { attach("after a hold") }
        XCTAssertTrue(copy, "a hold offered no Copy")
    }

    /// The keyboard shrinks the terminal, a program redraws for the new size, and a selection made
    /// as the keyboard came up went with the redraw: a hold with the keyboard down leaves it down.
    func testAHoldLeavesTheKeyboardDown() {
        launch("terminal-tmux")
        hideKeyboard()
        XCTAssertNotNil(selectAWord { $0.press(forDuration: 0.8) }, "no hold selected a word")
        let copy = menuItem("Copy").waitForExistence(timeout: 5)
        if !copy { attach("after a hold with the keyboard down") }
        XCTAssertTrue(copy, "a hold with the keyboard down offered no Copy")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "a hold brought the keyboard up")
    }

    /// Copy, tapped with the keyboard down, reaches the terminal: the menu's Copy goes along the
    /// responder chain, and the terminal doesn't hold the keyboard then. SwiftTerm's copy clears the
    /// selection it copied, so the selection going says it ran. The clipboard is put back after
    /// (`UITestClipboard`).
    func testCopyWithTheKeyboardDownReachesTheTerminal() throws {
        let clipboard = try UITestClipboard()
        defer { clipboard.restore() }
        launch("terminal-tmux")
        hideKeyboard()
        XCTAssertNotNil(selectAWord { $0.press(forDuration: 0.8) }, "no hold selected a word")
        let copy = menuItem("Copy")
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "a hold offered no Copy")
        copy.tap()
        let copied = selected.waitForNonExistence(timeout: 5)
        if !copied { attach("after Copy with the keyboard down") }
        XCTAssertTrue(copied, "Copy didn't reach the terminal: the selection is still there")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Copy brought the keyboard up")
    }

    /// A hold on empty space has nothing to copy: Paste, as Apple's text offers there. It selected
    /// the blank cells and offered a Copy of nothing (the first iPad run).
    func testAHoldOnEmptySpaceOffersPaste() {
        launch("terminal-empty")
        hideKeyboard()
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.8)
        let paste = menuItem("Paste").waitForExistence(timeout: 5)
        if !paste || menuItem("Copy").exists { attach("after a hold on empty space") }
        XCTAssertTrue(paste, "a hold on empty space offered no Paste")
        XCTAssertFalse(menuItem("Copy").exists, "a hold on empty space offered Copy")
        XCTAssertFalse(menuItem("Select").exists, "a Select that selects nothing")
        XCTAssertFalse(selected.exists, "a hold on empty space selected blank cells")
    }

    /// A program with the mouse was sent a double tap as two clicks, and nothing was selected.
    func testADoubleTapSelectsAWordWhereAProgramHasTheMouse() {
        launch("terminal-tmux")
        XCTAssertNotNil(selectAWord { $0.doubleTap() }, "no double tap selected a word")
        let copy = menuItem("Copy").waitForExistence(timeout: 5)
        if !copy { attach("after a double tap") }
        XCTAssertTrue(copy, "a double tap offered no Copy")
    }

    /// The selection and its Copy last through the program's redraws.
    func testTheSelectionLastsThroughRedraws() {
        launch("terminal-tmux")
        XCTAssertNotNil(selectAWord { $0.press(forDuration: 0.8) }, "no hold selected a word")
        XCTAssertTrue(menuItem("Copy").waitForExistence(timeout: 5), "a hold offered no Copy")
        sleep(2)
        if !selected.exists || !menuItem("Copy").exists { attach("two seconds of redraws later") }
        XCTAssertTrue(selected.exists, "the selection went at a redraw")
        XCTAssertTrue(menuItem("Copy").exists, "Copy went at a redraw")
    }

    /// A tap clears the selection with the keyboard down, rather than bringing the keyboard up
    /// over it.
    func testATapClearsTheSelection() {
        launch("terminal-tmux")
        hideKeyboard()
        XCTAssertNotNil(selectAWord { $0.press(forDuration: 0.8) }, "no hold selected a word")
        sleep(1)
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        let cleared = selected.waitForNonExistence(timeout: 5)
        if !cleared { attach("after a tap") }
        XCTAssertTrue(cleared, "a tap left the selection")
        // A first run cleared the selection on another tap, and SwiftTerm's, half a second later,
        // brought the keyboard up over the terminal.
        sleep(1)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "the tap that cleared the selection brought the keyboard up")
    }

    /// With nothing selected, a tap still brings the keyboard up: SwiftTerm's tap waits for the
    /// double tap to fail, as it waited for its own.
    func testATapStillBringsUpTheKeyboard() {
        launch("terminal-tmux")
        hideKeyboard()
        terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        let up = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        if !up { attach("after a tap with nothing selected") }
        XCTAssertTrue(up, "a tap didn't bring the keyboard up")
        XCTAssertFalse(selected.exists, "a tap selected")
    }

    /// Dragging an end of the selection moves it, rather than scrolling. `-short`: no word longer
    /// than four letters, so a drag from any cell of the word selected starts within reach of an end.
    func testDraggingAnEndOfTheSelectionMovesIt() {
        launch("terminal-tmux-short")
        guard let spot = selectAWord(lengths: Self.shortWordLengths, by: { $0.doubleTap() }) else {
            return XCTFail("no double tap selected a word")
        }
        let before = selectedCount ?? 0
        sleep(1)
        spot.press(forDuration: 0.05, thenDragTo: spot.withOffset(CGVector(dx: 120, dy: 0)))
        sleep(1)
        let after = selectedCount ?? 0
        if after <= before { attach("after dragging the selection's end") }
        XCTAssertGreaterThan(after, before, "dragging the selection's end did not move it")
    }

    /// Holding an address offers its actions, as the Mac's right-click and the headset's hold do.
    /// `terminal-links`: the address on the fifteenth row to the twenty-sixth, which lie lower on a
    /// short screen than on a tall one.
    func testHoldingAnAddressOffersItsActions() {
        launch("terminal-links")
        hideKeyboard()
        for height in [0.45, 0.35, 0.3, 0.4] {
            terminal.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: height)).press(forDuration: 0.8)
            if menuItem("Copy Link").waitForExistence(timeout: 3) { return }
        }
        attach("after holding the address")
        XCTFail("holding an address offered no Copy Link")
    }
}
#endif
