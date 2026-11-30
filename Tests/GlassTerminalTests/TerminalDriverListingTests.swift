//
//  TerminalDriverListingTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  Agent tabs on every device (2026-11-28): a worker's tmux session names its driver's (`@glass-driver`), and Active
//  lists it under its driver while the driver runs — never alone, and left to the window showing its driver — and
//  alone once its driver has ended (the owner: "The workers shouldn't show up in the active list by themselves …
//  Just once a lead is opened and attached"; "show the workers under the lead, faded and unselectable").
//

import Foundation
import Testing
import GlassShell
@testable import GlassTerminal

@Suite("Workers listed under their drivers")
struct TerminalDriverListingTests {
    private func session(_ name: String, created: Int, driver: String? = nil) -> TerminalTmux.Session {
        var session = TerminalTmux.Session(name: name, attachedClients: 0, windows: 1, lastActivity: nil)
        session.created = created
        session.driver = driver.flatMap(TerminalTmux.Lead.init(optionValue:))
        return session
    }

    private var listing: [TerminalTmux.Session] {
        [session("glass-4", created: 400),
         session("glass-2", created: 200, driver: "glass-1:100"),
         session("glass-1", created: 100),
         session("glass-3", created: 300, driver: "glass-1:100"),
         session("glass-5", created: 500, driver: "glass-9:90"),
         session("glass-6", created: 600, driver: "glass-1:99")]
    }

    private func names(_ rows: [GlassTerminalCapability.ListingRow]) -> [String] {
        rows.map { row in (row.lead.map { "\($0.name) > " } ?? "") + row.session.name }
    }

    @Test("the option: a name and when it was made, or the name alone; nothing tmux couldn't have named")
    func option() {
        let lead = TerminalTmux.Lead(name: "glass-1", created: 1_790_000_000)
        #expect(lead.optionValue == "glass-1:1790000000")
        #expect(TerminalTmux.Lead(optionValue: lead.optionValue) == lead)
        #expect(TerminalTmux.Lead(optionValue: "glass-1") == TerminalTmux.Lead(name: "glass-1", created: nil))
        #expect(TerminalTmux.Lead(optionValue: "") == nil && TerminalTmux.Lead(optionValue: "-x:1") == nil)
    }

    @Test("a driver followed by its workers; one whose driver ended, or a later session by that name, alone")
    func arranged() {
        let rows = GlassTerminalCapability.arranged(listing, shown: [], shownAreRows: false)
        #expect(names(rows) == ["glass-1", "glass-1 > glass-2", "glass-1 > glass-3", "glass-4", "glass-5", "glass-6"])
        #expect(rows[0].group.map(\.name) == ["glass-1", "glass-2", "glass-3"], "a driver opens with its workers")
        #expect(rows[2].group.map(\.name) == ["glass-1", "glass-2", "glass-3"], "a worker opens with its driver")
        #expect(rows[3].group.map(\.name) == ["glass-4"])
    }

    @Test("a host's driver shown here: its workers aren't rows, the window showing it takes them")
    func driverShownHere() {
        let rows = GlassTerminalCapability.arranged(listing, shown: ["glass-1"], shownAreRows: false)
        #expect(names(rows) == ["glass-4", "glass-5", "glass-6"])
    }

    @Test("this Mac's own: shown ones are rows too, under their driver; opening takes only those not shown")
    func thisMac() {
        let rows = GlassTerminalCapability.arranged(listing, shown: ["glass-1", "glass-2"], shownAreRows: true)
        #expect(names(rows) == ["glass-1", "glass-1 > glass-2", "glass-1 > glass-3", "glass-4", "glass-5", "glass-6"])
        #expect(rows[0].group.map(\.name) == ["glass-1", "glass-3"])
    }

    /// What a pass found out, per terminal, and the drivers it told them.
    @MainActor
    final class Told {
        var drivers: [String: TerminalTmux.Lead?] = [:]
        func held(_ name: String, created: Int, machine: UUID?, window: UUID) -> TerminalWorkerFollower.Held {
            TerminalWorkerFollower.Held(machine: machine, name: name, created: created, window: window) { [self] lead in
                drivers[name] = .some(lead)
            }
        }
    }

    @Test("a driver open here brings its workers to its window: those running, then each new one; once each")
    @MainActor
    func follower() {
        let machine = UUID(), window = UUID()
        let follower = TerminalWorkerFollower()
        let told = Told()
        let driver = told.held("glass-1", created: 100, machine: machine, window: window)
        let first = follower.apply(listing, to: [driver], machine: machine)
        #expect(first.count == 1 && first.first?.0 == window)
        #expect(first.first?.1.map(\.name) == ["glass-2", "glass-3"], "the driver opened alone: its workers come")
        #expect(follower.apply(listing, to: [driver], machine: machine).isEmpty, "asked again: nothing new")
        // Someone closed glass-2 here; its agent opened glass-7 since.
        let later = listing + [session("glass-7", created: 700, driver: "glass-1:100")]
        let third = told.held("glass-3", created: 300, machine: machine, window: window)
        let brought = follower.apply(later, to: [driver, third], machine: machine)
        #expect(brought.first?.1.map(\.name) == ["glass-7"], "the new one, not the one closed")
        #expect(told.drivers["glass-3"] == .some(TerminalTmux.Lead(name: "glass-1", created: 100)), "drawn under its driver")
        #expect(told.drivers["glass-1"] == .some(nil))
    }

    @Test("this Mac's own sessions: drivers told, nothing brought (its own agent tabs place them)")
    @MainActor
    func followerOnThisMac() {
        let follower = TerminalWorkerFollower()
        let told = Told()
        let held = [told.held("glass-1", created: 100, machine: nil, window: UUID()),
                    told.held("glass-2", created: 200, machine: nil, window: UUID())]
        #expect(follower.apply(listing, to: held, machine: nil).isEmpty)
        #expect(told.drivers["glass-2"] == .some(TerminalTmux.Lead(name: "glass-1", created: 100)))
    }

    @Test("Active's tree over its rows: the driver's line down, each worker's turning into its mark")
    func tree() {
        let rows: [(id: String, driver: String?)] = [("a", nil), ("b", "a"), ("c", "a"), ("d", nil)]
        #expect(rows.indices.map { GlassAgentTreeBranch.of($0, in: rows) } == [.trunk, .tee, .last, .none])
    }
}
