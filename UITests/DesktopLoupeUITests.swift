//
//  DesktopLoupeUITests.swift
//  GlassPowerToolsUITests
//
//  The Magnifier on an iPhone, an iPhone Duo in every pose and an iPad, and a finger that moves the
//  pointer on an opened Duo (the owner, 2026-12-21).
//

#if os(iOS)
import XCTest

@MainActor
final class DesktopLoupeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws { await MainActor.run { continueAfterFailure = false } }
    override func tearDown() async throws { await MainActor.run { app?.terminate() } }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private var lens: XCUIElement { element("session.loupe-lens") }

    private func wait(_ predicate: String, _ argument: String, _ message: String) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate, argument), object: lens)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 10), .completed,
                       "\(message): \(String(describing: lens.value))")
    }

    /// The button puts the lens on the pointer; a drag moves both; the button puts it away. An iPhone's finger is a
    /// trackpad in every pose, so where it lands does not matter; an iPad's presses the screen where it is.
    func testTheMagnifierFollowsThePointer() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "desktop", "--demo-keyboard"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let button = element("session.loupe")
        XCTAssertTrue(button.waitForExistence(timeout: 40), "no Magnifier with the desktop's controls")
        XCTAssertFalse(lens.exists, "the lens is up before it is asked for")
        button.tap()
        XCTAssertTrue(lens.waitForExistence(timeout: 10), "the Magnifier did not come up")
        let first = lens.value as? String ?? "", middle = lens.frame

        let pad = element("desktop-fold-trackpad")
        let surface = pad.exists ? pad : app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Remote desktop'")).firstMatch
        XCTAssertTrue(surface.exists, "the remote screen")
        // Low on the screen to its middle: a short drag up and to the left.
        let from = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.7))
        from.press(forDuration: 0.05, thenDragTo: surface.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.6)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
        wait("value != %@", first, "the lens's pointer did not move")
        let moved = lens.frame
        if UIDevice.current.userInterfaceIdiom == .phone {
            // By the finger's travel, not to where it landed (Direct Touch), which is right of and below the middle.
            XCTAssertLessThan(moved.midX, middle.midX, "the finger pressed the screen instead of moving the pointer")
            XCTAssertLessThan(moved.midY, middle.midY, "the finger pressed the screen instead of moving the pointer")
        } else {
            XCTAssertNotEqual(moved.midX, middle.midX, accuracy: 1, "the lens stayed where it was")
        }
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = "lens"
        picture.lifetime = .keepAlways
        add(picture)
        sleep(2)

        button.tap()
        XCTAssertTrue(lens.waitForNonExistence(timeout: 5), "the Magnifier did not go away")
    }

    /// An opened iPhone Duo with the desktop across both halves is as wide as an iPad, and its finger still moves the
    /// pointer by its travel; it pressed the screen where it landed (the owner, 2026-12-21).
    func testAFingerIsATrackpadAcrossBothHalves() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "desktop", "--demo-keyboard"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(element("session.loupe").waitForExistence(timeout: 40))
        let handle = element("glass-page-handle-1")
        guard handle.waitForExistence(timeout: 5) else { throw XCTSkip("needs an iPhone Duo open like a book") }
        handle.tap()
        let both = app.buttons["Use Both Pages"].firstMatch
        XCTAssertTrue(both.waitForExistence(timeout: 10), "Use Both Pages in the handle's menu")
        both.tap()
        XCTAssertTrue(element("glass-page-0").waitForNonExistence(timeout: 15), "the desktop across both halves")
        // Said only where the window is wide, as an iPad's is.
        XCTAssertTrue(element("session.sending").waitForExistence(timeout: 10), "a wide window's status")
        element("session.loupe").tap()
        XCTAssertTrue(lens.waitForExistence(timeout: 10), "the Magnifier did not come up")
        let first = lens.value as? String ?? "", middle = lens.frame
        let surface = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Remote desktop'")).firstMatch
        surface.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.7))
            .press(forDuration: 0.05, thenDragTo: surface.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.62)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
        wait("value != %@", first, "the lens's pointer did not move")
        sleep(2)
        XCTAssertLessThan(lens.frame.midX, middle.midX, "the finger pressed the screen instead of moving the pointer")
    }

    /// The same button in the bar above the on-screen keyboard.
    func testTheMagnifierAboveTheKeyboard() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "desktop", "--demo-keyboard"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(element("session.loupe").waitForExistence(timeout: 40))
        let keyboard = element("session.keyboard")
        try XCTSkipUnless(keyboard.exists, "stood like a laptop, the strip below the fold has the controls")
        keyboard.tap()
        XCTAssertTrue(element("session.keyboard-dismiss").waitForExistence(timeout: 10), "the keyboard did not come up")
        let button = element("session.loupe")
        XCTAssertTrue(button.waitForExistence(timeout: 5) && button.isHittable, "no Magnifier above the keyboard")
        button.tap()
        XCTAssertTrue(lens.waitForExistence(timeout: 10), "the Magnifier did not come up from the keyboard's bar")
        XCTAssertTrue(element("session.keyboard-dismiss").exists, "the Magnifier put the keyboard away")
        button.tap()
        XCTAssertTrue(lens.waitForNonExistence(timeout: 5), "the Magnifier did not go away")
    }
}
#endif
