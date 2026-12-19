//
//  GlassPointerSurfaceUITests.swift
//  GlassPowerToolsUITests
//
//  A trackpad's or a mouse's pointer stuck in a Vision Pro window's title and toolbar (the owner, 2026-12-02: "The
//  mouse cursor gets stuck in the window title and lower ornaments"). A Glass window is plain and its glass took no
//  input, so the system had nothing between the canvas and its ornaments to move the pointer onto (the headset's
//  trace, 0.4.683). The runner can't move a pointer on visionOS (its XCTest has no hover), so this taps the bands the
//  pointer crosses and reads how many taps the window's background took (counted in UI-testing runs only, which
//  start at full Glass); a tap on the terminal stays the terminal's. With the glass taking no input, as before, the
//  bands took none. Driven from `--demo-open terminal-tabs`, which connects to nothing. Whether the pointer itself
//  now moves across is the headset's to show (the app's diagnostics file, category `pointer`).
//

#if os(visionOS)
import XCTest

@MainActor
final class GlassPointerSurfaceUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        await MainActor.run { continueAfterFailure = true }
    }

    override func tearDown() async throws {
        await MainActor.run { app?.terminate() }
    }

    private var terminal: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Terminal")).firstMatch
    }

    private var taps: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "window-pointer-surface-taps").firstMatch
    }

    private func count(_ name: String) -> Int {
        let mark = app.descendants(matching: .any).matching(identifier: "window-pointer-\(name)-taps").firstMatch
        return Int(mark.value as? String ?? "") ?? -1
    }

    private var tapCount: Int { count("surface") }

    /// Taps the mark in a band (its middle; the mark takes no tap of its own).
    private func tapBand(_ band: String) {
        let mark = app.descendants(matching: .any).matching(identifier: "window-pointer-band-\(band)").firstMatch
        XCTAssertTrue(mark.exists, "no mark in the \(band) band")
        print("POINTER \(band) mark \(mark.frame)")
        mark.tap()
        sleep(1)
    }

    func testTheBandsAroundATerminalTakeInputAndTheTerminalKeepsItsOwn() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString,
                                "--ui-testing-seed-hosts", "alpha@192.0.2.10:ssh",
                                "--ui-testing-pointer-probes", "--demo-open", "terminal-tabs"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(terminal.waitForExistence(timeout: 40), "no terminal")
        XCTAssertTrue(taps.waitForExistence(timeout: 10), "no count of the surface's taps")
        sleep(2)
        XCTAssertEqual(tapCount, 0)

        // A tap on the terminal is the terminal's.
        terminal.tap()
        sleep(1)
        XCTAssertEqual(tapCount, 0, "the surface took a tap meant for the terminal")

        // Probes first, in the leading band: patches painted at 100%, 1%, 0.5% and 0.2%, each counting its own taps.
        // The opaque one must take its tap, or the runner's taps can't judge the bands.
        for index in 0..<4 {
            tapBand("probe-\(index)")
            print("POINTER probe \(index) took \(count("probe-\(index)")) of 1")
        }
        XCTAssertEqual(count("probe-0"), 1, "the runner's tap missed an opaque patch: it can't judge the bands")
        XCTAssertEqual(tapCount, 0, "a tap on a probe reached the window's background")

        // The middle of each band between the canvas and the window's edge, where the pointer crosses to the title
        // above and the toolbar below: reached through a mark there (UI-testing runs only), which takes no tap of
        // its own. The runner taps an element's middle whatever point it is given within it.
        var expected = 0
        for band in ["top", "leading", "bottom"] {
            tapBand(band)
            expected += 1
            print("POINTER after \(band): surface \(tapCount)")
            XCTAssertEqual(tapCount, expected, "the window's \(band) band took no input")
        }
    }

    /// **Glass 0** (the owner, 2026-12-19, on the headset, in a Screen Sharing window whose glass was off: "the cursor
    /// is still trapped in the bottom ornaments"). With no glass drawn, the bands between the remote screen and the
    /// window's edge held only the window's own clear surface, which the system never moves a pointer onto, so the
    /// pointer could go from the screen down into the toolbar and not back. `--demo-glass 0.9,0` puts Appearance's
    /// Glass and the desktop's own at 0, so every window here is at 0 and a band's tap is judged the same whichever
    /// window's mark the runner finds first.
    func testAtGlassZeroTheBandsAroundADesktopTakeInput() {
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", UUID().uuidString, "--demo-open", "desktop", "--demo-glass", "0.9,0"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let display = app.descendants(matching: .any).matching(identifier: "session.display").firstMatch
        XCTAssertTrue(display.waitForExistence(timeout: 40), "no desktop window")
        XCTAssertTrue(taps.waitForExistence(timeout: 10), "no count of the surface's taps")
        sleep(2)
        XCTAssertEqual(tapCount, 0)
        let marks = app.descendants(matching: .any).matching(identifier: "window-pointer-band-bottom")
        print("POINTER windows with a bottom mark: \(marks.count)")

        var expected = 0
        for band in ["bottom", "top"] {
            tapBand(band)
            expected += 1
            print("POINTER Glass 0, after \(band): surface \(tapCount)")
            XCTAssertEqual(tapCount, expected, "at Glass 0 the window's \(band) band took no input")
        }
    }
}
#endif
