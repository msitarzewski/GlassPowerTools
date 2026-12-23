//
//  GlassAttentionTests.swift
//  Glass Power Tools — GlassShellTests
//
//  One bar per row or card, in the colour of what matters most (`GlassAttention`; the owner, 2026-11-28). What must
//  hold: the order — an agent waiting, an error, a bell, a finish, a person's takeover — and a window's answer is the
//  most urgent of its own and its tabs'.
//

import SwiftUI
import Testing
@testable import GlassShell

@MainActor
@Suite("What a tab wants: one, the most urgent")
struct GlassAttentionTests {
    @Test("the most urgent of several; none of none")
    func order() {
        #expect(GlassAttention.first([.done, nil, .bell, .takenOver]) == .bell)
        #expect(GlassAttention.first([.takenOver, .done]) == .done)
        #expect(GlassAttention.first([.bell, .error]) == .error)
        #expect(GlassAttention.first([.error, .needsYou, .done]) == .needsYou)
        #expect(GlassAttention.first([nil, nil]) == nil)
        #expect(GlassAttention.first([GlassAttention?]()) == nil)
        #expect(GlassAttention.allCases.sorted() == [.needsYou, .error, .bell, .done, .takenOver])
    }

    @Test("each state is in one filter besides All, a taken-over or quiet tab in none")
    func filters() {
        let states: [GlassAttention?] = GlassAttention.allCases + [nil]
        #expect(states.filter { GlassAttentionFilter.all.includes($0) } == states)
        #expect(states.filter { GlassAttentionFilter.needsYou.includes($0) } == [.needsYou, .error, .bell])
        #expect(states.filter { GlassAttentionFilter.finished.includes($0) } == [.done])
        #expect(GlassAttentionFilter.needsYou.label(count: 4) == "Needs You 4")
        #expect(GlassAttentionFilter.needsYou.label(count: 0) == "Needs You")
    }

    @Test("Tab goes round the filters, Shift-Tab back")
    func filterKeys() {
        #expect(GlassAttentionFilter.all.next() == .needsYou)
        #expect(GlassAttentionFilter.finished.next() == .all)
        #expect(GlassAttentionFilter.all.next(backward: true) == .finished)
        #expect(GlassAttentionFilter.finished.next(backward: true) == .needsYou)
    }

    @Test("a window wants the most urgent of its own and its tabs'")
    func window() {
        func session(_ id: String, wants: GlassAttention?, tabs: [GlassOpenSession] = []) -> GlassOpenSession {
            GlassOpenSession(id: id, title: id, symbolName: "terminal", activate: {}, close: {}, tabs: tabs,
                             attention: { wants })
        }
        #expect(session("w", wants: nil).wants == nil)
        #expect(session("w", wants: nil, tabs: [session("a", wants: .done), session("b", wants: .bell)]).wants == .bell)
        #expect(session("w", wants: .takenOver, tabs: [session("a", wants: nil)]).wants == .takenOver)
        #expect(session("w", wants: .done, tabs: [session("a", wants: .needsYou)]).wants == .needsYou)
        let silent = GlassOpenSession(id: "d", title: "d", symbolName: "cylinder", activate: {}, close: {})
        #expect(silent.wants == nil, "a session that never says: nothing")
    }
}
