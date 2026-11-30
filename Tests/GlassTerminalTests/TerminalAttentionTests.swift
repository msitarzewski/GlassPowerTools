//
//  TerminalAttentionTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  What a terminal's tab wants of the person, shown as one bar at its row's or its card's edge (`GlassAttention`; the
//  owner, 2026-11-28, mockup E "with the full green for done", on every platform). What must hold: one answer for a
//  tab, the most urgent of its terminals' — an agent waiting before an error, an error before a bell, a bell before a
//  finish, a person's takeover last — and none once it is seen and at rest.
//

import Foundation
import Testing
import GlassShell
@testable import GlassTerminalEmulator
@testable import GlassTerminal

@MainActor
@Suite("What a terminal's tab wants: its bar's one colour")
struct TerminalAttentionTests {
    private func report(_ status: TerminalProgramStatus, _ record: String) {
        _ = status.receive(Array(record.utf8))
    }

    @Test("a terminal: its bell, its agent's finish, error and wait, most urgent first; gone once seen and at rest")
    func terminal() {
        let model = SwiftTermHostModel()
        #expect(model.attention == nil, "nothing rang, nothing reported")

        report(model.programStatus, "state=working:app=codex")
        #expect(model.attention == nil, "working is the mark's pulse, not a bar")
        report(model.programStatus, "state=done:app=codex")
        #expect(model.attention == .done, "finished with nobody looking")

        model.bellNotice.ring()
        #expect(model.attention == .bell, "a bell outranks a finish")

        report(model.programStatus, "state=working:app=codex")
        report(model.programStatus, "state=error:app=codex")
        #expect(model.attention == .error, "an error outranks a bell")

        report(model.programStatus, "state=blocked:kind=permission:app=codex")
        #expect(model.attention == .needsYou, "a wait outranks everything")

        model.bellNotice.isInSight = true
        model.programStatus.isInSight = true
        #expect(model.attention == .needsYou, "seeing it doesn't answer it: still waiting")
        report(model.programStatus, "state=idle:app=codex")
        #expect(model.attention == nil, "seen, and at rest")
    }

    @Test("a tab's activity: waiting, failed and finished want something; working and idle don't")
    func activity() {
        #expect(TerminalTabActivity.needsYou("Approve?").attention == .needsYou)
        #expect(TerminalTabActivity.failed(nil).attention == .error)
        #expect(TerminalTabActivity.finished(nil).attention == .done)
        #expect(TerminalTabActivity.working.attention == nil)
        #expect(TerminalTabActivity.idle.attention == nil)
    }

    #if os(macOS)
    @Test("a Mac tab: its terminals' most urgent, and a person's takeover only when nothing else is said")
    func macTab() throws {
        let suite = "TerminalAttentionTests.\(UUID())"
        let defaults = try #require(UserDefaults.forTest(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let window = MacWorkspaceWindowController(request: MacWorkspaceLaunchRequest(), defaults: defaults)
        let tab = try #require(window.tabs.first)
        let pane = try #require(tab.focusedPaneID)
        let model = try #require(tab.localRuntime(for: pane)).model
        #expect(tab.attention == nil)

        var role = tab.agentRole
        role.takenOver = true
        window.setAgentRole(role, of: tab.workspaceID)
        #expect(tab.attention == .takenOver, "grey: a person typed in a tab an agent drives")

        model.bellNotice.ring()
        #expect(tab.attention == .bell, "its bell says more than who holds it")

        report(model.programStatus, "state=working:app=opencode")
        report(model.programStatus, "state=blocked:kind=permission:app=opencode")
        #expect(tab.attention == .needsYou)

        model.bellNotice.isInSight = true
        report(model.programStatus, "state=idle:app=opencode")
        #expect(tab.attention == .takenOver, "answered and seen: who holds it is all that is left")
    }
    #endif
}
