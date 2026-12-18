import Foundation
import Testing
@testable import GlassShell

/// The dock's order (D88; the owner, 2026-10-25: "pinch/click and hold on a docked window to move its
/// order so muscle memory can land"): an orb let go on another takes its place, and every orb keeps
/// its place while it is out of the dock.
@Suite("The orb dock's order")
struct GlassOrbDockOrderTests {
    private func arranged(_ order: GlassOrbDockOrder, _ shown: [String]) -> [String] {
        order.arranged(shown, id: { $0 })
    }

    @Test("Orbs never moved stand in the order they came, after those that were")
    func unmovedOrbsComeAfter() {
        let order = GlassOrbDockOrder(["c", "a"])
        #expect(arranged(order, ["a", "b", "c", "d"]) == ["c", "a", "b", "d"])
        #expect(arranged(GlassOrbDockOrder(), ["b", "a"]) == ["b", "a"])
    }

    @Test("Let go on another, an orb takes its place, from either side")
    func takesThePlaceOfTheOneLetGoOn() {
        var order = GlassOrbDockOrder()
        let shown = ["a", "b", "c", "d"]
        order.move("d", to: "b", among: shown)
        #expect(arranged(order, shown) == ["a", "d", "b", "c"])
        order.move("a", to: "b", among: shown)
        #expect(arranged(order, shown) == ["d", "b", "a", "c"])
        // Let go on itself, or past the end, or before the first.
        order.move("c", to: "c", among: shown)
        #expect(arranged(order, shown) == ["d", "b", "a", "c"])
        order.move("d", to: nil, among: shown)
        #expect(arranged(order, shown) == ["b", "a", "c", "d"])
        order.move("c", to: nil, first: true, among: shown)
        #expect(arranged(order, shown) == ["c", "b", "a", "d"])
    }

    /// Vision Pro's bar lists the windows put away first, then those open (D119): without a place of its own, a window
    /// brought back from its orb went to the end of the row, and back into the bar there.
    @Test("Noted, an orb keeps the place it came to as its window goes in and out of the bar")
    func notedOrbsKeepThePlaceTheyCameTo() {
        var order = GlassOrbDockOrder()
        // Both put away; then the first brought back, listed after the one still put away.
        order.note(["alpha", "bravo"])
        #expect(arranged(order, ["bravo", "alpha"]) == ["alpha", "bravo"])
        order.note(["bravo", "alpha"])
        #expect(order.ids == ["alpha", "bravo"])
        // One new comes after them; a moved orb keeps its move.
        order.note(["bravo", "alpha", "charlie"])
        #expect(arranged(order, ["charlie", "bravo", "alpha"]) == ["alpha", "bravo", "charlie"])
        order.move("charlie", to: "alpha", among: ["alpha", "bravo", "charlie"])
        order.note(["alpha", "bravo", "charlie"])
        #expect(arranged(order, ["alpha", "bravo", "charlie"]) == ["charlie", "alpha", "bravo"])
        // Noting what is placed changes nothing.
        let before = order
        order.note(["bravo"])
        #expect(order == before)
    }

    @Test("Noting keeps no more places than kept, losing those of orbs gone first")
    func notingForgetsGoneOrbsPastKept() {
        var order = GlassOrbDockOrder((0..<GlassOrbDockOrder.kept).map { "gone\($0)" })
        order.note(["new"])
        #expect(order.ids.count == GlassOrbDockOrder.kept)
        #expect(order.ids.last == "new")
        #expect(!order.ids.contains("gone\(GlassOrbDockOrder.kept - 1)"))
        #expect(order.ids.first == "gone0")
    }

    @Test("An orb that leaves the dock comes back where it stood")
    func comesBackToItsPlace() {
        var order = GlassOrbDockOrder()
        order.move("c", to: "a", among: ["a", "b", "c"])
        #expect(arranged(order, ["a", "b", "c"]) == ["c", "a", "b"])
        // a goes out of the dock and b moves before c; a comes back after c, where it stood.
        order.move("b", to: "c", among: ["c", "b"])
        #expect(arranged(order, ["c", "b"]) == ["b", "c"])
        #expect(arranged(order, ["c", "b", "a", "new"]) == ["b", "c", "a", "new"])
    }

    @Test("An orb not in the dock is not moved, and the places kept are bounded")
    func boundedAndOnlyWhatIsShown() {
        var order = GlassOrbDockOrder(["a", "b"])
        order.move("gone", to: "a", among: ["a", "b"])
        #expect(order.ids == ["a", "b"])

        order = GlassOrbDockOrder((0..<GlassOrbDockOrder.kept).map { "old-\($0)" })
        order.move("y", to: "x", among: ["x", "y"])
        #expect(order.ids.count == GlassOrbDockOrder.kept)
        #expect(arranged(order, ["x", "y"]) == ["y", "x"])
        #expect(order.ids.first == "old-0", "the first places kept")
    }

    @Test("The order is this device's, kept between launches")
    func keptInDefaults() throws {
        let defaults = try #require(UserDefaults.forTest(suiteName: "GlassOrbDockOrderTests-\(UUID().uuidString)"))
        var order = GlassOrbDockOrder(defaults: defaults)
        #expect(order.ids.isEmpty)
        order.move("b", to: "a", among: ["a", "b"])
        order.save(to: defaults)
        #expect(arranged(GlassOrbDockOrder(defaults: defaults), ["a", "b"]) == ["b", "a"])
    }
}
