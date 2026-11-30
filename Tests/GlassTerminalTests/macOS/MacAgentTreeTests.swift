//
//  MacAgentTreeTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  The sidebar's tree of agents (the owner, 2026-11-28: "a more precise aligned tree for nested agents"). What must
//  hold: a driver's line goes down only to a worker right under it; each worker's comes in from above and turns to its
//  mark, going on while another of its driver's follows; a worker dragged away from its driver draws no line, which
//  would cross other tabs.
//

#if os(macOS)
import Foundation
import Testing
import GlassShell
@testable import GlassTerminal

@Suite("The sidebar's tree of agents")
struct MacAgentTreeTests {
    private let driver = UUID(), other = UUID(), first = UUID(), second = UUID(), third = UUID()

    private func branches(_ tabs: [(id: UUID, driver: UUID?)]) -> [GlassAgentTreeBranch] {
        tabs.indices.map { GlassAgentTreeBranch.of($0, in: tabs) }
    }

    @Test("a driver and its workers, together: trunk, tee, tee, last")
    func together() {
        #expect(branches([(other, nil), (driver, nil), (first, driver), (second, driver), (third, driver), (UUID(), nil)])
            == [.none, .trunk, .tee, .tee, .last, .none])
        #expect(branches([(driver, nil), (first, driver)]) == [.trunk, .last], "one worker, the last row")
    }

    @Test("apart: a worker away from its driver, or after another's, draws nothing; one broken off breaks those under it")
    func apart() {
        #expect(branches([(driver, nil), (other, nil), (first, driver)]) == [.none, .none, .none])
        #expect(branches([(first, driver), (driver, nil)]) == [.none, .none], "above its driver")
        #expect(branches([(driver, nil), (first, driver), (other, nil), (second, driver)]) == [.trunk, .last, .none, .none])
        #expect(branches([(other, nil), (first, other), (second, driver)]) == [.trunk, .last, .none],
                "under another driver's worker")
        #expect(GlassAgentTreeBranch.of(5, in: [(driver, nil)]) == .none)
    }
}
#endif
