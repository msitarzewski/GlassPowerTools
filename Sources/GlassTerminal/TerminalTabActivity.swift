//
//  TerminalTabActivity.swift
//  Glass Power Tools — GlassTerminal
//
//  What a tab says of the agents in it (agent tabs, phase 1: `tasks/2026-11/2026-11-27_agent-tabs.md`), from what
//  their programs report (OSC 7501, `TerminalProgramStatus`), one line for the tab of all its panes. "Needs you" is
//  told apart from idle: the complaint other tools' users make most (the landscape study, 2026-11-27); the approved
//  mockup has it orange, done green. Shown as a bar at the row's leading edge (`GlassAttention`, 2026-11-28).
//

import SwiftUI
import GlassShell
import GlassTerminalEmulator

enum TerminalTabActivity: Equatable {
    /// A program waits for the user: a permission, a question, a login. Its one line, if it gave one.
    case needsYou(String?)
    case working
    /// Finished — done, or OpenCode's working then idle — while out of sight, not seen since.
    case finished(String?)
    /// Stopped with an error, not seen since.
    case failed(String?)
    /// Every reporting program at rest: the tab doesn't pulse at a redraw.
    case idle

    /// The tab's, from its panes' programs; nil when none reports, and the tab falls back to its output.
    static func of(_ statuses: [TerminalProgramStatus]) -> TerminalTabActivity? {
        let reporting = statuses.compactMap { status in status.activity.map { (status, $0) } }
        guard !reporting.isEmpty else { return nil }
        for (_, activity) in reporting {
            if case .needsYou(_, let detail) = activity { return .needsYou(detail) }
        }
        if reporting.contains(where: { if case .working = $0.1 { true } else { false } }) { return .working }
        for (status, activity) in reporting where status.finishedUnseen {
            switch activity {
            case .error(let detail): return .failed(detail)
            case .done(let detail): return .finished(detail)
            default: return .finished(nil)
            }
        }
        return .idle
    }

    var needsYou: Bool {
        if case .needsYou = self { return true }
        return false
    }

    /// What it wants of the person, as the bar at its row's edge shows it (`GlassAttention`); nil where the mark says
    /// it (working pulses) or nothing is to say.
    var attention: GlassAttention? {
        switch self {
        case .needsYou: .needsYou
        case .finished: .done
        case .failed: .error
        case .working, .idle: nil
        }
    }

    /// A sentence for help and Get Info.
    var description: String {
        switch self {
        case .needsYou(let detail): detail.map { "Needs you: \($0)" } ?? "Needs you"
        case .working: "Working"
        case .finished(let detail): detail.map { "Done: \($0)" } ?? "Done"
        case .failed(let detail): detail.map { "Error: \($0)" } ?? "Error"
        case .idle: "Idle"
        }
    }
}

extension TerminalAgent {
    /// What its screen shows, for an agent that says nothing of itself inside tmux (phase 1e, `TerminalScreenRules`);
    /// nil where the agent reports (Codex, OpenCode, Pi) or its screen hasn't been studied.
    var screenRules: TerminalScreenRules? {
        switch self {
        case .claudeCode: .claudeCode
        case .antigravity: .antigravity
        case .perplexity: .perplexity
        default: nil
        }
    }
}

extension SwiftTermHostModel {
    /// What its terminal wants of the person, the most urgent first: its agent waits, stopped with an error, its bell
    /// rang out of sight, its agent finished out of sight. The bar at its row's or its card's edge wherever a terminal
    /// is listed (`GlassAttention`). Not what the Dock counts: that is `needsYouUnseen`'s, a wait begun out of sight.
    var attention: GlassAttention? {
        GlassAttention.first([TerminalTabActivity.of([programStatus])?.attention, bellNotice.isUnseen ? .bell : nil])
    }
}
