import Foundation
import Testing
@testable import GlassShell

/// The rules for a session screen's bars that hide on their own on iPhone and iPad (the owner, 2026-12-01). What the
/// screens do with them is `GlassAutoHidingBarsUITests`.
@Suite("Bars that hide on their own")
struct GlassAutoHidingBarsTests {
    @Test func onlyWithAHardwareKeyboardAndNeverForVoiceOverOrSwitchControl() {
        #expect(GlassAutoHidingBars.applies(hardwareKeyboard: true, voiceOver: false, switchControl: false))
        #expect(!GlassAutoHidingBars.applies(hardwareKeyboard: false, voiceOver: false, switchControl: false))
        #expect(!GlassAutoHidingBars.applies(hardwareKeyboard: true, voiceOver: true, switchControl: false))
        #expect(!GlassAutoHidingBars.applies(hardwareKeyboard: true, voiceOver: false, switchControl: true))
    }

    /// A Duo stood like a laptop has its keys in the lower half (the owner, 2026-12-03, half folded: "the terminal top
    /// nav doesn't hide when idle").
    @Test func aDuoStoodLikeALaptopCountsAsAKeyboard() {
        #expect(GlassAutoHidingBars.applies(hardwareKeyboard: false, standsLikeALaptop: true, voiceOver: false,
                                            switchControl: false))
        #expect(!GlassAutoHidingBars.applies(hardwareKeyboard: false, standsLikeALaptop: true, voiceOver: true,
                                             switchControl: false))
        #expect(!GlassAutoHidingBars.applies(hardwareKeyboard: false, standsLikeALaptop: true, voiceOver: false,
                                             switchControl: true))
    }

    /// Below the fold are the keys, a remote desktop's trackpad and the deck's controls: typing there is input, and
    /// never brings the bars back. Anywhere counts without a fold.
    @Test func onlyATouchAboveTheFoldCounts() {
        #expect(GlassAutoHidingBars.counts(CGPoint(x: 300, y: 455), foldTop: 456))
        #expect(!GlassAutoHidingBars.counts(CGPoint(x: 300, y: 456), foldTop: 456))
        #expect(!GlassAutoHidingBars.counts(CGPoint(x: 300, y: 800), foldTop: 456))
        #expect(GlassAutoHidingBars.counts(CGPoint(x: 300, y: 800), foldTop: nil))
    }

    @Test func aRemoteDesktopsBarsComeBackOnlyForAPointerAtTheTopOrBottomEdge() {
        let window = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let edge = GlassAutoHidingBars.edgeReach
        for point in [CGPoint(x: 500, y: 0), CGPoint(x: 10, y: edge), CGPoint(x: 900, y: 800), CGPoint(x: 1, y: 800 - edge)] {
            #expect(GlassAutoHidingBars.reveals(pointer: point, in: window, by: .pointerAtEdge), "\(point)")
        }
        for point in [CGPoint(x: 500, y: 400), CGPoint(x: 0, y: edge + 1), CGPoint(x: 1000, y: 800 - edge - 1)] {
            #expect(!GlassAutoHidingBars.reveals(pointer: point, in: window, by: .pointerAtEdge), "\(point)")
        }
        // Anywhere, everywhere else.
        #expect(GlassAutoHidingBars.reveals(pointer: CGPoint(x: 500, y: 400), in: window, by: .anyPointerMove))
    }

    @Test func hiddenTwoSecondsAfterTheLastTouchAndNeverWhileHeld() {
        let start = ContinuousClock.now
        var policy = GlassIdlePolicy(delay: GlassAutoHidingBars.delay, now: start)
        #expect(!policy.shouldHide(at: start.advanced(by: .milliseconds(1_900)), canHide: true))
        #expect(policy.shouldHide(at: start.advanced(by: .seconds(2)), canHide: true))
        // Held (a finger down, the pointer on a bar, a sheet in front): kept, however long.
        #expect(!policy.shouldHide(at: start.advanced(by: .seconds(30)), canHide: false))
        // A tap starts the two seconds again.
        policy.interact(at: start.advanced(by: .seconds(30)))
        #expect(!policy.shouldHide(at: start.advanced(by: .seconds(31)), canHide: true))
        #expect(policy.shouldHide(at: start.advanced(by: .seconds(32)), canHide: true))
    }
}
