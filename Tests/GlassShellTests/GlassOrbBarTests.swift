import CoreGraphics
import Foundation
import Testing
@testable import GlassShell

/// Vision Pro's dock as a bar of every window (D119; the owner, 2026-12-16: "It's too big on vision pro, like it needs
/// a 1/2 size version (or a slider with 5 stops). It doesn't stay in position when the last window moves and the
/// connections shows up"): five sizes, a row that takes its orbs' size at each, a window that wants the person at full
/// strength, and a bar that stays up while Shrink to Orb goes into it.
@Suite("Vision Pro's bar of every window")
struct GlassOrbBarTests {
    @Test("five sizes, half to whole, the middle one first; anything stored outside them held to the nearest")
    func sizes() {
        #expect(GlassOrbBar.scales == [0.5, 0.625, 0.75, 0.875, 1])
        #expect(GlassOrbBar.scale(atStop: GlassOrbBar.defaultStop) == 0.75, "it starts at the middle size")
        #expect(GlassOrbBar.scale(atStop: 0) == 0.5)
        #expect(GlassOrbBar.scale(atStop: 4) == 1)
        #expect(GlassOrbBar.scale(atStop: -3) == 0.5, "below the smallest: the smallest")
        #expect(GlassOrbBar.scale(atStop: 12) == 1, "past the largest: the largest")
    }

    @Test("the bar takes its orbs' size: Connections, its gap, each orb, and the insets, every one of them scaled")
    func fits() {
        // At full size Connections is 184 wide (its circle a window orb's, 2026-12-19), then a gap of 16, two ringed
        // orbs of 280 and a plain one of 200: 960, and 16 either side. One orb high, 320, and 16 above and below.
        let three = [true, true, false]
        #expect(GlassOrbBar.size(ringed: three, scale: 1) == CGSize(width: 992, height: 352))
        // At half, everything half: 92, 8, 140, 140, 100, and 8 either side.
        #expect(GlassOrbBar.size(ringed: three, scale: 0.5) == CGSize(width: 496, height: 176))
        // Five eighths: 115 + 10 + 175 + 175 + 125 + 20 = 620.
        #expect(GlassOrbBar.size(ringed: three, scale: 0.625) == CGSize(width: 620, height: 220))
        // One more window: wider by its orb, 140, and no taller.
        #expect(GlassOrbBar.size(ringed: three + [true], scale: 0.5) == CGSize(width: 636, height: 176))
    }

    /// The owner, 2026-12-19, of the bar on the headset: "I don't see a pattern in the use of depth", then "depth only for
    /// needs you". Orbs stepped back 5 points each along the line and dots stood 12 to 16 points off their orbs.
    @Test("the only depth to see is a window that wants you; what keeps names over what they cross is a few points")
    func depthOnlyForNeedsYou() {
        // Every dot stands off its orb: glass on glass on one plane went clear (the visionOS simulator, 2026-12-19).
        #expect(GlassOrbRing.onOrb > 0)
        for count in 1...10 {
            for index in 0..<count {
                #expect(GlassOrbRing.lift(of: index, count: count) >= GlassOrbRing.onOrb)
            }
        }
        // In a ring of three (top, trailing below, leading below), the leading dot stands in front of the trailing
        // one, so its name, opening toward the trailing side, lies over the dot it crosses.
        #expect(GlassOrbRing.lift(of: 2, count: 3) > GlassOrbRing.lift(of: 1, count: 3))
        // Along the line, every dot of an orb stands in front of every dot of the orb after it, so its names lie over them.
        for count in 1...8 {
            for next in 1...8 {
                for steps in 0...6 {
                    let behind = (0..<next).map { GlassOrbBar.standOff(steps: steps) + GlassOrbRing.lift(of: $0, count: next) }
                    let ahead = (0..<count).map { GlassOrbBar.standOff(steps: steps + 1) + GlassOrbRing.lift(of: $0, count: count) }
                    #expect(ahead.min()! > behind.max()!, "\(count) dots before \(next), \(steps) from the end")
                }
            }
        }
        // A window that wants you stands in front of everything else in the bar, at every size: at half size the bar
        // shows at most eleven ringed orbs ((1700 − 32 − 92 − 8) / 140).
        let deepest = GlassOrbBar.standOff(steps: 11) + GlassOrbRing.onOrb + GlassOrbRing.orderSpan
        for scale in GlassOrbBar.scales {
            #expect(GlassOrbBar.wantsLift * scale > deepest, "at \(scale) a window wanting you stands out")
        }
    }

    @Test("Connections is drawn the size of a window's orb, its room the whole orb's, at every size")
    func connectionsIsAnOrb() {
        // The owner, 2026-12-19, of the bar on the headset: "The Connection icon is significantly smaller than the orb
        // for a machine?", then "Connections same size". It was drawn at three quarters.
        #expect(GlassOrbBar.connectionsWidth == GlassConnectionsWindowSize.orbSide)
        for stop in GlassOrbBar.scales.indices {
            let scale = GlassOrbBar.scale(atStop: stop)
            #expect(GlassOrbBar.sizes(ringed: [true], scale: scale).first?.width == GlassConnectionsWindowSize.orbSide * scale)
        }
    }

    @Test("past its widest the bar shows the whole orbs that fit and scrolls to the rest; smaller orbs, more of them")
    func widest() {
        let eight = Array(repeating: true, count: 8)
        // Full size: Connections ends at 184, the orbs at 480, 760 … 1600, 1880; 1668 fit inside the insets.
        #expect(GlassOrbBar.size(ringed: eight, scale: 1) == CGSize(width: 1632, height: 352), "five orbs, then scrolling")
        // Half: all eight end by 1220.
        #expect(GlassOrbBar.size(ringed: eight, scale: 0.5) == CGSize(width: 1236, height: 176), "all eight")
        // Inside 684: the orbs end at 240, 380, 520, 660.
        #expect(GlassOrbBar.size(ringed: eight, scale: 0.5, widest: 700).width == 676, "a shorter widest: four")
    }

    @Test("Connections alone is never narrower than visionOS makes a window")
    func alone() {
        #expect(GlassOrbBar.size(ringed: [], scale: 0.5) == CGSize(width: 320, height: 176))
        #expect(GlassOrbBar.size(ringed: [], scale: 1) == CGSize(width: 320, height: 352))
    }

    @Test("the bar stays up while Shrink to Orb goes into it, empty or not; it goes only once that is off and it is empty")
    func staysUp() {
        #expect(!GlassOrbBar.closes(inDock: true, holdsAWindow: false, holdsConnections: false),
                "the last window brought back: it stays where the person put it")
        #expect(!GlassOrbBar.closes(inDock: true, holdsAWindow: true, holdsConnections: true))
        #expect(!GlassOrbBar.closes(inDock: false, holdsAWindow: true, holdsConnections: false),
                "turned off with a window still in it: it stays until that window comes out")
        #expect(!GlassOrbBar.closes(inDock: false, holdsAWindow: false, holdsConnections: true),
                "turned off with Connections in it: it stays until Connections comes back")
        #expect(GlassOrbBar.closes(inDock: false, holdsAWindow: false, holdsConnections: false))
    }

    @Test("an open window that wants the person is at full strength; a quiet open one fainter; one put away full")
    func wanting() {
        func strength(_ id: String, wants: Bool) -> Double {
            GlassOrbDockEveryWindow.opacity(of: [id], docked: { $0 == "away" }, everyWindow: true, wants: wants)
        }
        #expect(strength("open", wants: false) == GlassOrbDockEveryWindow.openOpacity)
        #expect(strength("open", wants: true) == 1, "a tab waiting on the person lights its orb, though its window is open")
        #expect(strength("away", wants: false) == 1)
        #expect(strength("away", wants: true) == 1)
    }

    /// The UI test's bar (2026-12-16): Connections and two windows at three quarters, held to 400 points, fit whole orbs
    /// in 290 and are then no narrower than 320; the line is 439.5 long, so the end is at 119.5, and the second orb's
    /// start at 116: a step there left 3.5 points of glass and the arrow up, with nothing past it.
    @Test("an arrow's step goes on to the end when only glass is left past it, and shows only where an orb is")
    func arrows() {
        let inset: CGFloat = 12, starts: [CGFloat] = [0, 116, 266]
        let start = GlassOrbDockRoom(offset: 0, shown: 320, content: 439.5)
        #expect(start.more(back: false, inset: inset))
        #expect(!start.more(back: true, inset: inset))
        let to = start.step(back: false, starts: starts, inset: inset)
        #expect(to == 119.5)
        let end = GlassOrbDockRoom(offset: to, shown: 320, content: 439.5)
        #expect(!end.more(back: false, inset: inset))
        #expect(end.more(back: true, inset: inset))
        #expect(end.step(back: true, starts: starts, inset: inset) == 116)
        // A step to an orb short of the end stays there; back to within the inset of the start goes to it.
        let long = GlassOrbDockRoom(offset: 0, shown: 320, content: 700)
        #expect(long.step(back: false, starts: starts, inset: inset) == 116)
        #expect(GlassOrbDockRoom(offset: 116, shown: 320, content: 700).step(back: true, starts: [0, 8, 116], inset: inset) == 0)
        // Only glass hidden either way: no arrow.
        let sliver = GlassOrbDockRoom(offset: 8, shown: 320, content: 336)
        #expect(!sliver.more(back: true, inset: inset))
        #expect(!sliver.more(back: false, inset: inset))
    }
}
