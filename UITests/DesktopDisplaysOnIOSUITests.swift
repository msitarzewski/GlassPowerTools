//
//  DesktopDisplaysOnIOSUITests.swift
//  GlassPowerToolsUITests
//
//  A computer with several displays on an iPhone, an iPhone Duo and an iPad (the owner, 2026-12-21,
//  on the Duo open in landscape with both of a Mac's displays in one picture: "Verify the display
//  switching UI on iPhone and Duo/iPad?"). Desktop Settings ▸ This Window ▸ Displays chooses what
//  the window shows; where a second window can open (an iPad), each display can open in its own.
//  Driven from `--demo-open desktop-displays`, a desktop with two displays that connects to nothing:
//  the main display and a 1280 × 800 one beside it.
//
//  Then his two answers the same day ("Both, yes."): every page of Desktop Settings has Done, so
//  leaving This Window is not Back and then Done; and Display Windows, a window for each display,
//  is offered only where a second window can open.
//

#if os(iOS)
import XCTest

@MainActor
final class DesktopDisplaysOnIOSUITests: XCTestCase {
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

    /// Whether `button` comes to say `label`, brought back where it hides.
    private func says(_ label: String, _ button: XCUIElement) -> Bool {
        for _ in 0..<6 {
            showBar(for: button)
            if (try? button.snapshot())?.label == label { return true }
        }
        return false
    }

    private func attachTree(_ name: String) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        // To look at what the window shows (black on the Duo's inner display: read the tree there).
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    /// What the window is sent, where the status bar has room to say it (not on a phone's narrow
    /// screen, where it wrapped): "1280 × 800", and the density after it when there is one.
    private var sending: XCUIElement { element("session.sending") }

    private var done: XCUIElement { element("session.display.done") }

    /// An iPhone Duo stood like a laptop hides the desktop's buttons after two seconds; a tap on the screen, or a wait
    /// for them to come up by themselves, has them there again.
    @discardableResult
    private func showBar(for button: XCUIElement) -> Bool {
        for _ in 0..<5 {
            if button.waitForExistence(timeout: 1), button.isHittable { return true }
            guard element("desktop-fold-trackpad").exists else { continue }
            app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Remote desktop'")).firstMatch.tap()
        }
        return button.exists
    }

    /// Opens Desktop Settings on `page`. On iPhone and iPad the sheet opens on its list of pages:
    /// This Window, Connection, All Desktops.
    private func openSettings(_ page: String = "This Window") {
        let gear = element("session.display")
        XCTAssertTrue(showBar(for: gear), "no Settings button in the desktop's window")
        gear.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 10), "Desktop Settings did not open")
        open(page)
    }

    /// Pushes `page` from the sheet's list.
    private func open(_ page: String) {
        let link = app.buttons[page]
        XCTAssertTrue(link.waitForExistence(timeout: 10), "Desktop Settings has no \(page) page")
        link.tap()
        XCTAssertTrue(link.waitForNonExistence(timeout: 10), "\(page) did not open")
        // A pushed page has the sheet's Done beside Back.
        XCTAssertTrue(done.waitForExistence(timeout: 5), "\(page) has no Done: leaving it takes Back, then Done")
    }

    /// One short scroll, a third of the window: a drag held at both ends, so no flick carries the page further. A swipe
    /// moved an iPad's sheet a whole row past the one looked for.
    private func scrollStep(down: Bool = true) {
        let window = app.windows.firstMatch
        let low = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.68))
        let high = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.36))
        let (from, to) = down ? (low, high) : (high, low)
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// Scrolls the page down until `identifier` is on screen.
    private func scroll(to identifier: String) {
        let target = element(identifier)
        for _ in 0..<20 where !target.exists || !target.isHittable {
            scrollStep()
        }
        XCTAssertTrue(target.exists && target.isHittable, "\(identifier) is not on the page")
    }

    /// Scrolls the page down a step at a time until `end` is on screen, `more` steps after it, and says whether
    /// `identifier` was on screen on the way: every row between passes through the window.
    private func scroll(lookingFor identifier: String, until end: String, more: Int = 0) -> Bool {
        let target = element(identifier), stop = element(end)
        var seen = target.exists
        for _ in 0..<20 where !stop.exists || !stop.isHittable {
            scrollStep()
            seen = seen || target.exists
        }
        XCTAssertTrue(stop.exists && stop.isHittable, "\(end) is not on the page")
        for _ in 0..<more {
            scrollStep()
            seen = seen || target.exists
        }
        return seen
    }

    /// Done, from the page Settings is on, never by way of Back. On an iPhone Duo's folded outer screen a page's title
    /// and Done are a bar along the top that scrolls away with the page (Back stays in the column beside the time), so
    /// there the page is scrolled back up to it, as a person would.
    private func closeSettings() {
        var steps = 0
        while !done.waitForExistence(timeout: 1), steps < 20 {
            scrollStep(down: false)
            steps += 1
        }
        XCTAssertTrue(done.exists, "Desktop Settings has no Done here, even scrolled back up")
        if steps > 0 { print("Done: in sight after \(steps) steps back up") }
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 10), "Desktop Settings did not close")
    }

    /// Chooses `label` in Show, a menu in the Displays section.
    private func show(_ label: String) {
        let picker = element("display.screen")
        XCTAssertTrue(picker.waitForExistence(timeout: 10), "Desktop Settings has no Displays section")
        picker.tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "Show has no \(label)")
        item.tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 10), "Show's menu stayed open")
    }

    /// The text of the status bar's picture size, waiting for it to read `prefix`.
    private func assertSending(_ prefix: String, _ message: String) {
        let reads = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", prefix), object: sending)
        XCTAssertEqual(XCTWaiter().wait(for: [reads], timeout: 10), .completed,
                       "\(message): the window is sent \(sending.exists ? sending.label : "nothing said")")
    }

    func testDesktopSettingsShowsOneDisplayOrAll() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "desktop-displays"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(element("session.display").waitForExistence(timeout: 40), "the demo desktop did not open")
        let regular = app.windows.firstMatch.frame.width >= 600 && sending.waitForExistence(timeout: 10)
        attachTree("desktop")
        let button = element("session.displays")
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertFalse(button.exists, "an iPad has Displays in its Settings and its windows")
            if regular { assertSending("3200 × 1080", "an iPad starts with every display") }
        } else {
            // A phone's one window starts on the main display, and its Displays button goes to another.
            XCTAssertTrue(showBar(for: button), "a phone has no Displays button")
            XCTAssertEqual(button.label, "Displays, Main Display", "a phone starts with both displays in one picture")
            if regular { assertSending("1920 × 1080", "a phone starts on the main display") }
            for (label, size) in [("Display 2", "1280 × 800"), ("All Displays", "3200 × 1080"), ("Main Display", "1920 × 1080")] {
                showBar(for: button)
                button.tap()
                let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
                XCTAssertTrue(item.waitForExistence(timeout: 10), "Displays has no \(label)")
                item.tap()
                XCTAssertTrue(says("Displays, \(label)", button), "\(label) chosen, and its button does not say so")
                if regular { assertSending(size, "\(label) chosen from the button") }
                attachTree("button-\(label)")
            }
        }

        // Displays is the remote desktop's first section, under Presentation.
        openSettings()
        scroll(to: "display.screen")
        attachTree("settings")
        let picker = element("display.screen")
        // A second window opens only where windows can: an iPad, never a phone, the Duo included.
        let opens = element("display.open-window-2")
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(opens.exists, "an iPad has no Open Display 2 in a New Window")
        } else {
            XCTAssertFalse(opens.exists, "a phone offers a window it cannot open")
        }

        show("Display 2")
        closeSettings()
        if regular {
            assertSending("1280 × 800", "Display 2 chosen")
        }
        attachTree("display-2")

        openSettings()
        scroll(to: "display.screen")
        XCTAssertTrue(picker.label.contains("Display 2") || (picker.value as? String)?.contains("Display 2") == true,
                      "Show does not say Display 2: \(picker.label) \(String(describing: picker.value))")
        show("Main Display")
        closeSettings()
        if regular {
            assertSending("1920 × 1080", "Main Display chosen")
        }
        attachTree("main-display")

        openSettings()
        scroll(to: "display.screen")
        show("All Displays")
        closeSettings()
        if regular {
            assertSending("3200 × 1080", "All Displays chosen")
        }
        attachTree("all-displays")
    }

    /// A menu opened from the band an iPhone Duo stood like a laptop hides after two seconds stays while it is read.
    func testAMenuOutlastsTheHidingBand() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "desktop-displays"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        guard element("desktop-fold-trackpad").waitForExistence(timeout: 30) else {
            throw XCTSkip("needs an iPhone Duo stood like a laptop")
        }
        let button = element("session.displays")
        XCTAssertTrue(showBar(for: button), "a phone has no Displays button")
        button.tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Display 2'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Displays has no Display 2")
        sleep(5)
        XCTAssertTrue(item.exists && item.isHittable, "the menu went away while it was being read")
        item.tap()
        XCTAssertTrue(says("Displays, Display 2", button), "Display 2 chosen, and its button does not say so")
    }

    /// Display Windows, on Connection and on All Desktops, only where a display's window can open:
    /// an iPad. An iPhone, the Duo included, has one window, and the choice did nothing there.
    func testDisplayWindowsOnlyWhereAWindowCanOpen() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "desktop-displays"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(element("session.display").waitForExistence(timeout: 40), "the demo desktop did not open")
        let pad = UIDevice.current.userInterfaceIdiom == .pad

        // Connection: Display Windows is its last section, after the desktop's Windows.
        openSettings("Connection")
        let onConnection = scroll(lookingFor: "desktop-window-displays", until: "desktop-window-sending", more: 3)
        attachTree("connection")
        XCTAssertEqual(onConnection, pad,
                       pad ? "an iPad's Connection has no Display Windows" : "a phone's Connection offers Display Windows")

        // All Desktops: in Screen Sharing (VNC), between Quality and Retina Displays.
        let back = app.buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Connection has no Back")
        back.tap()
        open("All Desktops")
        let onAllDesktops = scroll(lookingFor: "display.display-windows", until: "display.mac-screen-sharing")
        attachTree("all-desktops")
        XCTAssertEqual(onAllDesktops, pad,
                       pad ? "an iPad's All Desktops has no Display Windows" : "a phone's All Desktops offers Display Windows")
        closeSettings()
    }
}
#endif
