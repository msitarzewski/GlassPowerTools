//
//  DesktopScreenSharingUITests.swift
//  GlassPowerToolsUITests
//
//  A Mac's desktop (the owner, 2026-12-06, with a picture of his Mac's Sharing settings: "why can't
//  we use apple's sharing here?"). His desktop for a Mac was saved as Remote Desktop, the Mac refused
//  it, and the window said "Check the connection and try again."
//
//  The simulator shares the Mac it runs on, so 127.0.0.1 is a Mac: Screen Sharing answers on 5900
//  when it is on there, and nothing answers Remote Desktop on 3389. The test reads only Screen
//  Sharing's greeting; it never signs in. Skipped where this Mac's Screen Sharing is off.
//

#if os(iOS)
import Network
import XCTest

@MainActor
final class DesktopScreenSharingUITests: XCTestCase {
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

    private func press(_ identifier: String, timeout: TimeInterval = 10,
                       file: StaticString = #filePath, line: UInt = #line) {
        let e = element(identifier)
        XCTAssertTrue(e.waitForExistence(timeout: timeout), "missing \(identifier)", file: file, line: line)
        element(identifier).tap()
    }

    private func setField(_ identifier: String, to value: String) {
        let field = element(identifier)
        XCTAssertTrue(field.waitForExistence(timeout: 10), "missing \(identifier)")
        field.replaceText(with: value, in: app)
    }

    /// The protocol picker reads its choice in its value on some iOS versions, in its label on others.
    private func pickerShows(_ title: String) -> Bool {
        let picker = element("add-desktop-protocol")
        return "\(picker.label) \(picker.value ?? "")".localizedCaseInsensitiveContains(title)
    }

    private func waitUntil(_ what: String, timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        } while Date() < deadline
        return false
    }

    /// Whether this Mac's Screen Sharing is on: a TCP connect to 5900, nothing read or sent.
    private func screenSharingIsOn() -> Bool {
        let connection = NWConnection(host: "127.0.0.1", port: 5900, using: .tcp)
        let ready = expectation(description: "5900")
        nonisolated(unsafe) var open = false
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready: open = true; ready.fulfill()
            case .failed, .waiting: ready.fulfill()
            default: break
            }
        }
        connection.start(queue: .global())
        _ = XCTWaiter.wait(for: [ready], timeout: 5)
        connection.cancel()
        return open
    }

    func testAMacsDesktopIsScreenSharing() throws {
        try XCTSkipUnless(screenSharingIsOn(), "this Mac's Screen Sharing is off, so 127.0.0.1 is not a Mac sharing its screen")
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))

        let empty = element("connection-library-add-host-empty")
        if empty.waitForExistence(timeout: 6) { empty.tap() } else { app.pressLibraryAddHost() }
        setField("host-editor-name", to: "Studio Mac")
        setField("host-editor-address", to: "127.0.0.1")
        let sections = element("setup-sections")
        XCTAssertTrue(sections.waitForExistence(timeout: 10), "service tabs")
        let tab = sections.buttons["Desktop"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "Desktop tab")
        tab.tap()

        // The form asks the address and, it being a Mac, picks Screen Sharing and says why.
        XCTAssertTrue(element("add-desktop-is-a-mac").waitForExistence(timeout: 10),
                      "the form did not say the machine is a Mac")
        XCTAssertTrue(waitUntil("the picker to read Screen Sharing", timeout: 5) { pickerShows("Screen Sharing") },
                      "the picker reads \(element("add-desktop-protocol").label) \(element("add-desktop-protocol").value ?? "")")
        captureOwnWindow(app.windows.firstMatch, app: app, name: "desktop-form-a-mac")

        // Chosen by hand, Remote Desktop stays: the address never moves it back. Saved that way,
        // it is the owner's desktop as it was.
        element("add-desktop-protocol").tap()
        let rdp = app.buttons["Remote Desktop (RDP)"].firstMatch
        XCTAssertTrue(rdp.waitForExistence(timeout: 5), "the protocol menu")
        rdp.tap()
        XCTAssertTrue(element("add-desktop-is-a-mac").waitForNonExistence(timeout: 5), "the Mac note stayed after choosing by hand")
        XCTAssertTrue(pickerShows("Remote Desktop"))
        setField("add-desktop-username", to: "fixture-user")
        let password = element("add-desktop-password")
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.tap()
        password.typeText("fixture-password")
        app.tapUntilSheetCloses("host-editor-save")
        let notNow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Not Now"].firstMatch
        if notNow.waitForExistence(timeout: 2) { notNow.tap() }

        // Connect: Remote Desktop is refused, and the window says this is a Mac, with Use Screen Sharing.
        if !element("host-add-service").waitForExistence(timeout: 5) {
            let all = app.libraryScope("all-connections")
            if all.waitForExistence(timeout: 5) { all.tap() }
            press("host-row-Studio Mac")
        }
        // The host's page slides in: a tap while it moves lands on nothing. Tapped where it is, as a
        // finger would: the runner's own hit test never calls this button hittable under the shell's
        // overlay window (2026-12-06), while a touch there reaches it.
        let connect = element("host-service-connect-rdp")
        XCTAssertTrue(connect.waitForExistence(timeout: 15), "missing Connect")
        var lastFrame = CGRect.null
        XCTAssertTrue(waitUntil("Connect to stop moving", timeout: 10) {
            let frame = connect.frame
            defer { lastFrame = frame }
            return !frame.isEmpty && frame == lastFrame && app.frame.contains(frame)
        }, "Connect kept moving or stayed off screen: \(connect.frame)")
        connect.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let useScreenSharing = element("desktop-use-screen-sharing")
        if !useScreenSharing.waitForExistence(timeout: 20) {
            // The first touch after Save is lost in the simulator (2026-12-06): Save starts iOS's Save Password
            // prompt (`SFPasswordSavingRemoteViewController`, three times), which the simulator fails to present
            // ("Keyboard cannot present view controllers"). On a seeded host with no form, the first tap connects.
            // Said in the results rather than hidden; the second tap is what is tested.
            XCTContext.runActivity(named: "the first Connect after Save was lost; tapping again") { _ in }
            captureOwnWindow(app.windows.firstMatch, app: app, name: "desktop-first-connect-lost")
            connect.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(useScreenSharing.waitForExistence(timeout: 30), "no Use Screen Sharing after Remote Desktop was refused")
        XCTAssertTrue(app.staticTexts["This Mac Uses Screen Sharing"].exists, "the failure's title")
        XCTAssertFalse(app.staticTexts["The remote desktop could not be opened. Check the connection and try again."].exists)
        captureOwnWindow(app.windows.firstMatch, app: app, name: "desktop-refused-a-mac")
        // Not pressed: it would sign in to this Mac's Screen Sharing with the fixture's account.
    }
}
#endif
