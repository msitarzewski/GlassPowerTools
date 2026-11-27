//
//  GlassEditorWindowSizeTests.swift
//  Glass Power Tools — GlassEditorTests
//
//  The owner, 2026-11-22: "I can't resize a text editor created with shift command E". A new Mac editor window opened at
//  its minimum, 820 × 520, and could only grow; the size it was left at was never kept (B-F45). A new window opens at the
//  size the last one was left at, else 1100 × 720, and can be made much smaller.
//

import CoreGraphics
import Foundation
import Testing
@testable import GlassEditor

@MainActor
@Suite("An editor window's size")
struct GlassEditorWindowSizeTests {
    private func defaults() -> UserDefaults {
        UserDefaults.forTest(suiteName: "editor.window-size.\(UUID().uuidString)")!
    }

    private let screen = CGSize(width: 1512, height: 920)

    @Test("with nothing kept, a window opens at 1100 × 720")
    func opensAtTheDefault() {
        let preferences = GlassEditorPreferences(defaults: defaults())
        #expect(preferences.windowSize == nil)
        #expect(GlassEditorWindowSize.opening(remembered: preferences.windowSize, screen: screen)
                == CGSize(width: 1100, height: 720))
    }

    @Test("the size a window is left at is the next one's, after a relaunch too")
    func theNextWindowOpensAtTheLastSize() {
        let store = defaults()
        GlassEditorPreferences(defaults: store).keepWindowSize(CGSize(width: 900.4, height: 610.6))
        let relaunched = GlassEditorPreferences(defaults: store)
        #expect(relaunched.windowSize == CGSize(width: 900, height: 611))
        #expect(GlassEditorWindowSize.opening(remembered: relaunched.windowSize, screen: screen)
                == CGSize(width: 900, height: 611))
    }

    @Test("a small window stays small: well under the old 820 × 520 floor")
    func aSmallWindowOpensSmall() {
        let small = CGSize(width: 520, height: 340)
        #expect(GlassEditorWindowSize.opening(remembered: small, screen: screen) == small)
    }

    @Test("never smaller than the minimum, never larger than the screen")
    func boundedByTheMinimumAndTheScreen() {
        let minimum = GlassEditorWindowSize.minimum
        #expect(GlassEditorWindowSize.opening(remembered: CGSize(width: 200, height: 150), screen: screen) == minimum)
        #expect(GlassEditorWindowSize.opening(remembered: CGSize(width: 3000, height: 2000), screen: screen) == screen)
        // A screen smaller than the minimum is not believed; the minimum wins.
        #expect(GlassEditorWindowSize.opening(remembered: nil, screen: CGSize(width: 300, height: 200))
                == CGSize(width: 1100, height: 720))
    }

    /// SwiftUI resized every new window to its content's minimum as it was ordered front (measured in the macOS VM).
    @Test("a window shrunk while it opens goes back to the frame it was made at; one that grew is left alone")
    func aShrinkWhileOpeningIsUndone() {
        let made = CGRect(x: 206, y: 116, width: 1100, height: 720)
        #expect(GlassEditorWindowSize.undoing(shrinkOf: made, to: CGRect(x: 206, y: 536, width: 480, height: 300))
                == made)
        #expect(GlassEditorWindowSize.undoing(shrinkOf: made, to: CGRect(x: 206, y: 116, width: 1100, height: 700))
                == made, "shorter only")
        #expect(GlassEditorWindowSize.undoing(shrinkOf: made, to: CGRect(x: 206, y: 116, width: 900, height: 720))
                == made, "narrower only")
        #expect(GlassEditorWindowSize.undoing(shrinkOf: made, to: made) == nil)
        #expect(GlassEditorWindowSize.undoing(shrinkOf: made, to: CGRect(x: 206, y: 16, width: 1200, height: 820)) == nil)
    }

    @Test("a damaged stored size is not a window")
    func damagedSizesAreIgnored() {
        for stored: Any in [[0.0, 600.0], [900.0], [900.0, 600.0, 1.0], ["900", "600"], [Double.infinity, 600.0],
                            [90_000.0, 600.0]] {
            let store = defaults()
            store.set(stored, forKey: GlassEditorPreferences.windowSizeDefaultsKey)
            #expect(GlassEditorPreferences(defaults: store).windowSize == nil, "\(stored)")
        }
        let preferences = GlassEditorPreferences(defaults: defaults())
        preferences.keepWindowSize(CGSize(width: 0, height: 600))
        preferences.keepWindowSize(CGSize(width: CGFloat.nan, height: 600))
        #expect(preferences.windowSize == nil)
    }

    // A new window opened where the system put it, which could be exactly over another Editor window, and one still
    // connecting passed for that window come forward (2026-11-26). It opens down and to the right of the one in front.

    /// A 1512 × 982 main display, its menu bar 37 points: AppKit's frames, from the bottom left.
    private let mainTop: CGFloat = 982
    private let visible = CGRect(x: 0, y: 0, width: 1512, height: 945)

    @Test("a new window opens down and to the right of the Editor window in front, in SwiftUI's top-left terms")
    func offsetFromTheWindowInFront() {
        // A window 1100 × 720 whose top-left corner is 100 points in and 50 below the menu bar.
        let front = CGRect(x: 100, y: 945 - 50 - 720, width: 1100, height: 720)
        let origin = GlassEditorWindowSize.origin(after: front, size: CGSize(width: 1100, height: 720),
                                                  visible: visible, mainTop: mainTop)
        let step = GlassEditorWindowSize.offset
        #expect(origin == CGPoint(x: 100 + step, y: (982 - 945) + 50 + step))
    }

    @Test("one that would run off the screen starts again at its top left")
    func offsetWrapsOnTheScreen() {
        let step = GlassEditorWindowSize.offset
        // At the right edge: the next one would leave the screen to the right.
        let right = CGRect(x: 1512 - 1100, y: 100, width: 1100, height: 720)
        #expect(GlassEditorWindowSize.origin(after: right, size: CGSize(width: 1100, height: 720),
                                             visible: visible, mainTop: mainTop)
                == CGPoint(x: step, y: (982 - 945) + step))
        // At the bottom: the next one would leave it below.
        let low = CGRect(x: 100, y: 0, width: 1100, height: 720)
        #expect(GlassEditorWindowSize.origin(after: low, size: CGSize(width: 1100, height: 720),
                                             visible: visible, mainTop: mainTop)
                == CGPoint(x: step, y: (982 - 945) + step))
    }

    @Test("on a screen with no room for either, it stays on the screen, as near as fits")
    func noRoomOnTheScreen() {
        // The VM's screen: an Editor window as wide as it, just below the menu bar (seen 2026-11-26).
        let small = CGRect(x: 0, y: 0, width: 1024, height: 738)
        let front = CGRect(x: 0, y: 738 - 680, width: 1024, height: 680)
        let origin = GlassEditorWindowSize.origin(after: front, size: CGSize(width: 1024, height: 680),
                                                  visible: small, mainTop: 768)
        #expect(origin.x == 0, "it ran off the right of the screen")
        #expect(768 - origin.y - 680 >= 0, "it ran off the bottom of the screen")
    }
}
