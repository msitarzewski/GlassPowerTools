//
//  GlassAgentFoldTests.swift
//  Glass Power Tools — GlassShellTests
//
//  An agent's tabs collapse under it (D126; the owner, 2026-12-20: "We should be able to 'turn up' a tab with kids to
//  simplify the tab display"). What must hold: the tabs it opened, and theirs, hide; one waiting for you shows on its
//  own (the owner: "only the tab that needs attention"), as does the tab in front; the agent's row counts the rest, says
//  what matters most among them and whether one works; and nothing is asked of a tab no collapsed row hides.
//  The family itself (D125), which moves between windows together, is tested here too.
//

import SwiftUI
import Testing
@testable import GlassShell

@MainActor
@Suite("An agent's tabs collapsed under it")
struct GlassAgentFoldTests {
    /// plain; lead with worker A (which opened A's own) and worker B; other with its worker.
    private let order: [(id: String, driver: String?)] = [
        ("plain", nil), ("lead", nil), ("A", "lead"), ("A's own", "A"), ("B", "lead"), ("other", nil), ("other's", "other"),
    ]

    private func rows(wants: [String: GlassAttention] = [:], working: Set<String> = [], front: String? = nil,
                      asked: Box? = nil) -> [GlassAgentFold<String>.Row] {
        order.map { tab in
            GlassAgentFold.Row(id: tab.id, driver: tab.driver, inFront: tab.id == front,
                               attention: { asked?.ids.insert(tab.id); return wants[tab.id] },
                               working: { asked?.ids.insert(tab.id); return working.contains(tab.id) })
        }
    }

    final class Box { var ids = Set<String>() }

    @Test("nothing collapsed: every row shows, and no tab is asked what it wants")
    func nothingCollapsed() {
        let asked = Box()
        let fold = GlassAgentFold(rows(asked: asked), collapsing: [])
        #expect(fold.shown == order.map(\.id))
        #expect(fold.collapsed.isEmpty)
        #expect(asked.ids.isEmpty, "a list with nothing collapsed must not redraw for its tabs' states")
        #expect(fold.leads == ["lead", "A", "other"])
        #expect(fold.folded("lead") == false)
        #expect(fold.folded("plain") == nil, "a row with no tabs under it has nothing to collapse")
    }

    @Test("collapsed: the tabs it opened and theirs hide, counted under it; other families stay")
    func collapsed() {
        let asked = Box()
        let fold = GlassAgentFold(rows(asked: asked), collapsing: ["lead"])
        #expect(fold.shown == ["plain", "lead", "other", "other's"])
        #expect(fold.collapsed["lead"] == GlassAgentCollapsed(hidden: 3, attention: nil, working: false))
        #expect(fold.collapsed["other"] == nil)
        #expect(fold.folded("lead") == true)
        #expect(asked.ids == ["A", "A's own", "B"], "only the tabs under a collapsed row are asked")
    }

    @Test("a tab waiting for you shows on its own, and hides again once answered")
    func needsYouShows() {
        let waiting = GlassAgentFold(rows(wants: ["B": .needsYou]), collapsing: ["lead"])
        #expect(waiting.shown == ["plain", "lead", "B", "other", "other's"])
        #expect(waiting.collapsed["lead"]?.hidden == 2, "the count is of the tabs hidden")
        #expect(waiting.attention(of: "lead", own: nil) == nil, "B says it waits on its own row; the lead doesn't repeat it")
        let drivers = Dictionary(uniqueKeysWithValues: order.compactMap { tab in tab.driver.map { (tab.id, $0) } })
        let branches = waiting.branches(drivers: drivers)
        #expect(branches["lead"] == .trunk && branches["B"] == .last, "the line goes from below the count to B")
        #expect(branches["plain"] == GlassAgentTreeBranch.none && branches["A"] == nil, "a hidden row has no branch")

        let answered = GlassAgentFold(rows(), collapsing: ["lead"])
        #expect(answered.shown == ["plain", "lead", "other", "other's"])
    }

    @Test("the tab in front shows though its agent's tabs are collapsed")
    func inFrontShows() {
        let fold = GlassAgentFold(rows(front: "A's own"), collapsing: ["lead"])
        #expect(fold.shown == ["plain", "lead", "A's own", "other", "other's"])
        #expect(fold.collapsed["lead"]?.hidden == 2)
    }

    @Test("the agent's row says what matters most among its hidden tabs, and whether one works")
    func rolledUp() {
        let fold = GlassAgentFold(rows(wants: ["A": .done, "A's own": .error], working: ["B"]), collapsing: ["lead"])
        #expect(fold.collapsed["lead"] == GlassAgentCollapsed(hidden: 3, attention: .error, working: true))
        #expect(fold.attention(of: "lead", own: nil) == .error)
        #expect(fold.attention(of: "lead", own: .needsYou) == .needsYou, "its own wait still comes first")
        #expect(fold.attention(of: "lead", own: .done) == .error)
        #expect(fold.attention(of: "plain", own: .bell) == .bell, "a row with nothing hidden says only its own")

        let expanded = GlassAgentFold(rows(wants: ["A": .error], working: ["B"]), collapsing: [])
        #expect(expanded.attention(of: "lead", own: nil) == nil, "expanded, each tab says its own")
    }

    @Test("every tab under it waiting: nothing hidden, no count")
    func allShown() {
        let fold = GlassAgentFold(rows(wants: ["A": .needsYou, "A's own": .needsYou, "B": .needsYou]),
                                  collapsing: ["lead"])
        #expect(fold.shown == order.map(\.id))
        #expect(fold.collapsed["lead"] == nil)
        #expect(GlassAgentFoldWords.expand(0) == "Expand the Tabs It Opened")
        #expect(GlassAgentFoldWords.expand(1) == "Expand the Tab It Opened")
        #expect(GlassAgentFoldWords.expand(3) == "Expand the 3 Tabs It Opened")
    }

    @Test("a worker collapsed under a collapsed lead: hidden with its own, counted once under the lead")
    func nested() {
        let fold = GlassAgentFold(rows(), collapsing: ["lead", "A"])
        #expect(fold.shown == ["plain", "lead", "other", "other's"])
        #expect(fold.collapsed["lead"]?.hidden == 3)

        let workerOnly = GlassAgentFold(rows(), collapsing: ["A"])
        #expect(workerOnly.shown == ["plain", "lead", "A", "B", "other", "other's"])
        #expect(workerOnly.collapsed["A"]?.hidden == 1)
    }

    @Test("an agent's family: the chosen tabs, the ones their agents opened and theirs, in the window's order")
    func agentFamily() {
        let tabs: [(id: String, driver: String?)] = [
            ("worker's worker", "worker"), ("plain", nil), ("lead", nil), ("worker", "lead"), ("other's", "other"),
            ("loop a", "loop b"), ("loop b", "loop a"),
        ]
        #expect(GlassAgentFamily.following(["lead"], in: tabs) == ["worker's worker", "lead", "worker"])
        #expect(GlassAgentFamily.following(["worker"], in: tabs) == ["worker's worker", "worker"], "a tab alone takes only its own")
        #expect(GlassAgentFamily.following(["plain"], in: tabs) == ["plain"])
        #expect(GlassAgentFamily.following(["gone"], in: tabs).isEmpty, "a tab not in the window brings nothing")
        #expect(GlassAgentFamily.following(["loop a"], in: tabs) == ["loop a", "loop b"], "drivers in a loop still end")
    }

    #if os(macOS)
    /// The owner, on 0.4.719's Mac sidebar: "doesn't seem to work?" The bar is in the list's margin, outside the row's
    /// view, and the strip was 5 points: a click there now folds, out to the sidebar's edge, and nowhere it shouldn't.
    @Test("Mac: a click left of the mark, out to the sidebar's edge, or under the mark folds; nowhere else does")
    func macClicks() {
        // A lead's row 34 points high, its mark 16 points square at its leading edge, by its title.
        let mark = CGRect(x: 0, y: 2, width: 16, height: 16)
        let areas = GlassAgentFoldTarget.macAreas(mark: mark, height: 34)
        let shown = CGRect(x: 0, y: 0, width: 220, height: 34)
        func folds(_ x: CGFloat, _ y: CGFloat, shown: CGRect = shown, _ modifiers: NSEvent.ModifierFlags = []) -> Bool {
            GlassAgentFoldClicks.folds(at: CGPoint(x: x, y: y), areas: areas, shown: shown, modifiers: modifiers)
        }
        #expect(folds(-6.5, 17), "on the status bar")
        #expect(folds(-20, 3) && folds(-23, 30), "in the list's margin, to the sidebar's edge")
        #expect(!folds(-25, 17), "past the sidebar's edge")
        #expect(folds(8, 26) && folds(17, 33), "under the mark, where the count or the line starts")
        #expect(!folds(8, 10), "the mark itself selects the tab")
        #expect(!folds(40, 10) && !folds(40, 28), "the row's words select the tab")
        #expect(!folds(-6, 17, [.command]) && !folds(-6, 17, [.shift]) && !folds(-6, 17, [.control]),
                "a click with a modifier goes to the list: selecting several, or the menu")
        #expect(!folds(-6, 17, shown: .zero), "a row scrolled away or hidden takes no click")
        #expect(!folds(-6, 30, shown: CGRect(x: 0, y: 0, width: 220, height: 20)), "nor the part of it out of sight")
    }
    #endif
}
