//
//  SiriAndShortcutsUITests.swift
//  GlassPowerToolsUITests
//
//  The way in from Siri, Shortcuts and Spotlight, end to end (2026-12-10 audit). Apple's App
//  Intents Testing (iOS 27) sends an intent through the system's own App Intents machinery to the
//  running app — the path Siri and Shortcuts take — resolves a name the way Siri resolves a spoken
//  one, and asks Spotlight what it holds. Before this, nothing tested an intent past the request it
//  posts (`GlassAppIntentsTests`), and no run of Siri, Shortcuts or Spotlight on an iPhone was on
//  record.
//
//  The app carries out intents, and writes the widgets' snapshot and the search index, in a UI-test
//  run only when asked (`--ui-testing-intents`) and only in a simulator, whose App Group and index
//  are its own (`GlassUITestRun.drivesIntents`).
//
//  Not covered: Siri's phrases themselves (no test API registers or speaks them), and What's Open
//  asking for the phone to be unlocked (a simulator is not locked from a test); the build's App
//  Intents metadata says the latter (`authenticationPolicy`).
//

#if os(iOS) && canImport(AppIntentsTesting)
import AppIntentsTesting
import XCTest

@MainActor
final class SiriAndShortcutsUITests: XCTestCase {
    private var app: XCUIApplication!

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    // No terminate in tearDown: each test's launch ends the last run's app, as in ActiveSearchUITests.
    // The first run (2026-12-10) hung in an async tearDown's terminate for five hours.
    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// The app's bundle identifier: the runner's own, without ".uitests" (`GPT_BUNDLE_ID`).
    private var appBundleIdentifier: String {
        let own = Bundle(for: Self.self).bundleIdentifier ?? ""
        return own.hasSuffix(".uitests") ? String(own.dropLast(".uitests".count)) : own
    }

    private func launch() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--ui-testing-intents",
                                "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh+database|bravo@192.0.2.20:ssh+rdp",
                                "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "the app did not start")
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func attachTree(_ name: String) {
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name
        tree.lifetime = .keepAlways
        add(tree)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    /// Waits for `check` to hold — the app writes what the system reads a moment after a change.
    private func eventually(_ what: String, timeout: TimeInterval = 30,
                            _ check: () async throws -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        var lastError: (any Error)?
        while Date() < deadline {
            do {
                if try await check() { return }
            } catch {
                lastError = error
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        attachTree("timed-out")
        throw Failure("\(what), not within \(Int(timeout)) s\(lastError.map { " (last error: \($0))" } ?? "")")
    }

    /// Settings ▸ Privacy ▸ Show Machines in Search, switched to `on`, as a person would.
    private func setShowMachinesInSearch(_ on: Bool) {
        let settings = element("connection-library-settings")
        XCTAssertTrue(settings.waitForExistence(timeout: 15), "no Settings button in the library")
        settings.tap()
        let picker = element("settings-sections")
        XCTAssertTrue(picker.waitForExistence(timeout: 10), "Settings did not open")
        let privacy = picker.buttons["Privacy"].exists ? picker.buttons["Privacy"] : picker.radioButtons["Privacy"]
        XCTAssertTrue(privacy.waitForExistence(timeout: 5), "no Privacy page")
        privacy.tap()
        let toggle = app.switches["settings-search-machines"]
        var swipes = 0
        while !(toggle.exists && toggle.isHittable), swipes < 10 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(toggle.isHittable, "Show Machines in Search is not on the Privacy page")
        if (toggle.value as? String == "1") != on { toggle.switches.firstMatch.tap() }
        XCTAssertEqual(toggle.value as? String, on ? "1" : "0", "the switch did not change")
        element("settings-done").tap()
    }

    /// With Show Machines in Search off — the default — the system is offered no names ahead of
    /// time, so none reach Siri's phrases or Spotlight; a name said or typed is still found. On,
    /// both have them; off again, both lose them.
    func testNamesReachSiriAndSpotlightOnlyWithShowMachinesInSearch() async throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("App Intents Testing came with iOS 27") }
        launch()
        let machines = IntentDefinitions(bundleIdentifier: appBundleIdentifier).entities["GlassMachineEntity"]

        try await eventually("bravo found by name, as Siri finds a name said") {
            try await machines.entities(matching: "bravo").count == 1
        }
        let bravo = try await machines.entities(matching: "bravo")[0]
        let suggestedWhileOff = try await machines.suggestedEntities()
        XCTAssertTrue(suggestedWhileOff.isEmpty, "\(suggestedWhileOff.count) names offered with the setting off")
        let indexedWhileOff = try await machines.spotlightQuery(nil)
        XCTAssertTrue(indexedWhileOff.isEmpty, "\(indexedWhileOff.count) machines in Spotlight with the setting off")

        // Spotlight's waits are longer: on a freshly booted simulator it answered the app's index
        // calls 20 to 44 s late (2026-12-11), and a 30 s wait failed one run that way.
        setShowMachinesInSearch(true)
        try await eventually("both machines offered once the setting is on") {
            try await machines.suggestedEntities().count == 2
        }
        try await eventually("bravo in Spotlight once the setting is on", timeout: 90) {
            try await machines.spotlightQuery("bravo").contains { $0.identifier == bravo.identifier }
        }

        setShowMachinesInSearch(false)
        try await eventually("no names offered once it is off again") {
            try await machines.suggestedEntities().isEmpty
        }
        try await eventually("Spotlight empty once it is off again", timeout: 90) {
            try await machines.spotlightQuery(nil).isEmpty
        }
    }

    /// Each intent reaches the running app and does there what the library would: shows the
    /// machine, shows Active, opens a terminal, and says what is missing in words that say what to do.
    func testIntentsAreCarriedOutInTheApp() async throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("App Intents Testing came with iOS 27") }
        launch()
        let definitions = IntentDefinitions(bundleIdentifier: appBundleIdentifier)
        let machines = definitions.entities["GlassMachineEntity"]
        try await eventually("the seeded machines found by name") {
            let found = try await (machines.entities(matching: "alpha").count, machines.entities(matching: "bravo").count)
            return found == (1, 1)
        }
        let alpha = try await machines.entities(matching: "alpha")[0]
        let bravo = try await machines.entities(matching: "bravo")[0]

        // Show Machine: the library, with bravo's details.
        try await definitions.intents["GlassOpenMachineIntent"].makeIntent(target: bravo).run()
        let address = element("host-detail-address")
        if !address.waitForExistence(timeout: 15) { attachTree("show-machine") }
        XCTAssertTrue("\(address.label) \(address.value ?? "")".contains("192.0.2.20"), "bravo's details are not showing")

        // Open Desktop on a machine without one: an error that says what to do.
        do {
            try await definitions.intents["GlassOpenDesktopIntent"].makeIntent(machine: alpha).run()
            XCTFail("Open Desktop on alpha, which has no desktop, did not fail")
        } catch {
            let said = "\(error.localizedDescription) \(error)"
            XCTAssertTrue(said.contains("no Desktop service"), "the error does not say what is missing: \(said)")
        }

        // Show Active Connections.
        try await definitions.intents["GlassShowActiveIntent"].makeIntent().run()
        if !element("active-connections").waitForExistence(timeout: 15) { attachTree("show-active") }
        XCTAssertTrue(element("active-connections").exists, "Active did not open")

        // Open Terminal, said while Active is in front: bravo's Terminal service is handed to the
        // terminal, as the library's Connect hands it. A seeded service is a link with no saved
        // settings (`seedHostsForUITesting`), so the terminal answers in front of Active with what it
        // lacks, naming the service — "Terminal on bravo has no saved terminal configuration"
        // (2026-12-11 run, screenshot). A request that never arrived, or went to alpha, says nothing
        // of the kind.
        try await definitions.intents["GlassOpenTerminalIntent"].makeIntent(machine: bravo).run()
        let answer = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Terminal on bravo' OR value CONTAINS 'Terminal on bravo'")).firstMatch
        let handed = answer.waitForExistence(timeout: 30)
        attachTree("open-terminal")
        XCTAssertTrue(handed, "bravo's Terminal service was not handed to the terminal")
    }
}
#endif
