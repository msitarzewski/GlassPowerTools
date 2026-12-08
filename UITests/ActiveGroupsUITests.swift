#if os(iOS)
import UIKit
import XCTest

/// Active's windows and sets (the owner, 2026-12-02, of each session listed once with an icon per device and the windows
/// gone: "Window and Set should still be present! These are sessions (in a group: [window|set]) and should be
/// represented as such. Just which device it's open on is the icon use."). Over the demo's made-up sessions
/// (`--demo-open active`) and its two other devices' windows: the Studio Mac's "Shop" holds alpha's shop session and
/// build's release session; the Vision Pro (Lab)'s "Lab" holds shop too. Each window is a group under each machine it
/// has sessions on, saying its device; each lists every session it holds there, shop in both of alpha's; a session in no
/// window is listed apart, saying how it is open.
@MainActor
final class ActiveGroupsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The groups whose name is `name`: their headers, not the buttons and icons in them.
    private func groups(_ name: String) -> XCUIElementQuery {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier MATCHES 'active-group-[0-9A-F-]{36}' AND label == %@", name))
    }

    /// The running rows whose label starts with `title`.
    private func rows(_ title: String) -> XCUIElementQuery {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'active-running-terminal-tmux:' AND label BEGINSWITH %@",
                                  title))
    }

    func testWindowsHoldTheirSessionsWithTheirDevice() throws {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString,
                                "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh|build@192.0.2.11:ssh|nas@192.0.2.12:ssh",
                                "--demo-open", "active"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let shop = groups("Shop"), lab = groups("Lab")
        XCTAssertTrue(shop.firstMatch.waitForExistence(timeout: 30), "Active lists no Shop window")
        shoot("01-active")

        // The Studio Mac's window, under alpha and under build; the headset's, under alpha. Each says its device.
        XCTAssertEqual(shop.count, 2, "Shop holds sessions on alpha and on build: a group under each")
        XCTAssertEqual(lab.count, 1)
        XCTAssertEqual(shop.firstMatch.value as? String, "Window on Studio Mac")
        XCTAssertEqual(lab.firstMatch.value as? String, "Window on Vision Pro (Lab)")
        XCTAssertLessThan(shop.firstMatch.frame.minY, lab.firstMatch.frame.minY, "Macs before Vision Pros")

        // Listed in each: shop is in both of alpha's windows, release in build's Shop.
        XCTAssertEqual(rows("shop").count, 2, "shop, under Shop and under Lab")
        XCTAssertEqual(rows("release").count, 1)
        for index in 0..<rows("shop").count {
            let row = rows("shop").element(boundBy: index)
            XCTAssertFalse(row.label.contains("Open elsewhere"), "its window says where it's open (label: \(row.label))")
            XCTAssertFalse((row.value as? String ?? "").contains("Open on"), "no device icons on rows")
        }
        let firstShop = rows("shop").element(boundBy: 0)
        XCTAssertGreaterThan(firstShop.frame.minY, shop.firstMatch.frame.minY, "a window's sessions are under it")

        // In no window: apart, under its header, saying how it is open.
        let jobs = rows("jobs").firstMatch
        XCTAssertTrue(jobs.exists, "no jobs session")
        XCTAssertTrue(jobs.label.contains("Detached"), "open nowhere: said (label: \(jobs.label))")
        let apart = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'active-not-in-window-'")).firstMatch
        XCTAssertTrue(apart.exists, "no Not in a Window header")
        XCTAssertGreaterThan(jobs.frame.minY, apart.frame.minY, "jobs is listed under Not in a Window")

        // Never a window named after its machine.
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier MATCHES 'active-group-[0-9A-F-]{36}' AND label BEGINSWITH 'Terminal on'")).count, 0)
        shoot("02-groups")
    }
}
#endif
