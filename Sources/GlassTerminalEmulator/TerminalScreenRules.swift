//
//  TerminalScreenRules.swift
//  Glass Power Tools — GlassTerminalEmulator
//
//  What an agent that reports nothing of itself shows on screen (agent tabs, phase 1e:
//  `tasks/2026-11/2026-11-27_agent-tabs.md`). Claude Code and Antigravity send OSC 7501 only where the terminal answered
//  their question first, and inside tmux tmux answers DA1 before the app can (VM runs, 2026-11-27): their tabs say
//  nothing. Their screens do: a dialog's footer when they wait for the user, Claude Code's "esc to interrupt" while it
//  works. Read from the last rows with text, as output settles; a program's own reports always come first.
//  Perplexity's say it in the title it sets, by a mark before the name (2026-12-26).
//

import Foundation

public struct TerminalScreenRules: Equatable, Sendable {
    /// The program's name for its records, as it would give it (`claude-code`, `antigravity`).
    public var app: String
    /// Text on screen while the program waits for the user: a dialog's footer or question.
    public var needsYou: [String]
    /// Text on screen while it works.
    public var working: [String]
    /// The screen showing neither means at rest. Only where `working`'s signs are always there while it works: else
    /// nothing is said, and the tab goes by its output as before.
    public var idleWhenNeither: Bool
    /// How many of the last rows with text are looked at: where an agent draws its input box, dialogs and status.
    public var rows: Int
    /// The helpers it runs in the background, where it lists them; nil for a program that shows none.
    public var helpers: Helpers?

    /// Helpers a program runs in the background (Claude Code's background agents), listed below everything else, one
    /// row each. The list is left out of the rows read for the state, so a long one doesn't push the footer out of
    /// them, and the rows of helpers at work are counted.
    public struct Helpers: Equatable, Sendable {
        /// What a row of the list starts with: a status glyph and a space.
        public var marks: [String]
        /// A helper at work: its row ends with this ("4m 43s · ↓ 234.5k tokens").
        public var workingSuffix: String
        /// And has one of these in it.
        public var workingSigns: [String]
        /// The program's line while it waits for them, around their number ("Waiting for 4 background agents to
        /// finish"), for when the list isn't drawn.
        public var waitingBefore: String
        public var waitingAfter: String

        public init(marks: [String], workingSuffix: String, workingSigns: [String], waitingBefore: String,
                    waitingAfter: String) {
            self.marks = marks
            self.workingSuffix = workingSuffix
            self.workingSigns = workingSigns
            self.waitingBefore = waitingBefore
            self.waitingAfter = waitingAfter
        }
    }

    /// The program waits for the answer to its OSC 7501 question however late it comes, so where tmux dropped the
    /// terminal's answer the app sends it once it knows the program, and the program reports from then on
    /// (Antigravity: the VM, 2026-11-30, answered 3 s late, it reported within a millisecond). Not Claude Code, which
    /// takes tmux's prompt answer to the DA1 it sends alongside as "no".
    public var takesLateAnswer: Bool

    /// The permission modes its footer shows, first match first; empty for a program whose mode isn't read.
    public var modes: [Mode]
    /// How many of the last rows with text (above the helpers' list) the footer takes.
    public var footerRows: Int

    /// What the title it sets begins with in each state, a space after it; empty for a program whose title doesn't say.
    /// A title with none of them says nothing, rather than "at rest": the person may have turned the titles off.
    public var titleMarks: [String: TerminalProgramState]

    /// A permission mode: its name as the program's own option takes it, and the words its footer shows it by.
    public struct Mode: Equatable, Sendable {
        public var name: String
        public var signs: [String]

        public init(name: String, signs: [String]) {
            self.name = name
            self.signs = signs
        }
    }

    public init(app: String, needsYou: [String], working: [String], idleWhenNeither: Bool, rows: Int = 10,
                helpers: Helpers? = nil, takesLateAnswer: Bool = false, modes: [Mode] = [], footerRows: Int = 2,
                titleMarks: [String: TerminalProgramState] = [:]) {
        self.app = app
        self.needsYou = needsYou
        self.working = working
        self.idleWhenNeither = idleWhenNeither
        self.rows = rows
        self.helpers = helpers
        self.takesLateAnswer = takesLateAnswer
        self.modes = modes
        self.footerRows = footerRows
        self.titleMarks = titleMarks
    }

    /// The state its title's mark says; nil for a title without one, or none.
    public func state(ofTitle title: String?) -> TerminalProgramState? {
        guard let title, let space = title.firstIndex(of: " ") else { return nil }
        return titleMarks[String(title[..<space])]
    }

    /// The permission mode the footer shows; nil when it shows none of them (a dialog in its place, say).
    public func mode(of screen: [String]) -> String? {
        let footer = split(screen).above.suffix(footerRows)
        return modes.first { mode in footer.contains { row in mode.signs.contains { row.contains($0) } } }?.name
    }

    /// The state the screen shows; nil when the rules can't say. The program's own: helpers at work are counted apart
    /// (`helpersWorking`).
    public func state(of screen: [String]) -> TerminalProgramState? {
        let bottom = split(screen).above.reversed().prefix(rows)
        // A dialog's words whatever their case: Claude Code 2.1.346 writes "enter to confirm · esc to cancel", where
        // 2.1.326 wrote "Enter to confirm · Esc to cancel" (the VM, 2026-12-13).
        if bottom.contains(where: { row in needsYou.contains { row.range(of: $0, options: .caseInsensitive) != nil } }) {
            return .blocked
        }
        if bottom.contains(where: { row in working.contains { row.contains($0) } }) { return .working }
        return idleWhenNeither ? .idle : nil
    }

    /// How many helpers the screen shows at work: the list's rows that say so, or the number in the program's line
    /// waiting for them, whichever is more.
    public func helpersWorking(in screen: [String]) -> Int {
        guard let helpers else { return 0 }
        let (above, list) = split(screen)
        let listed = list.filter { row in
            let text = row.trimmingCharacters(in: .whitespaces)
            return text.hasSuffix(helpers.workingSuffix) && helpers.workingSigns.contains { text.contains($0) }
        }.count
        let waiting = above.reversed().prefix(rows).lazy.compactMap { row -> Int? in
            guard let start = row.range(of: helpers.waitingBefore),
                  let end = row.range(of: helpers.waitingAfter, range: start.upperBound..<row.endIndex) else { return nil }
            return Int(row[start.upperBound..<end.lowerBound].trimmingCharacters(in: .whitespaces))
        }.first ?? 0
        return max(listed, waiting)
    }

    /// The rows with text, in order, and the helpers' list at their foot (also in order).
    private func split(_ screen: [String]) -> (above: [String], list: [String]) {
        var rows = screen.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let helpers else { return (rows, []) }
        var list: [String] = []
        while let last = rows.last,
              helpers.marks.contains(where: { last.trimmingCharacters(in: .whitespaces).hasPrefix($0) }) {
            list.insert(rows.removeLast(), at: 0)
        }
        return (rows, list)
    }
}

public extension TerminalScreenRules {
    /// Claude Code 2.1 (the VM runs, 2026-11-27): while it works, its mode line ends "esc to interrupt" (beside the
    /// spinner's "(3s · ↓ 120 tokens)"); its dialogs end "Enter to confirm · Esc to cancel" (folder trust, offers) or
    /// "Enter to select · ↑/↓ to navigate · Esc to cancel" (a question), and a permission asks "Do you want to
    /// proceed?" over numbered choices. At rest it shows neither.
    ///
    /// Its background agents (2.1.332, the owner's tab with four reviewers running, 2026-11-28): listed below the
    /// footer, "⏺ main" then a row each, "◯ Code Reviewer  Reading …  4m 43s · ↓ 234.5k tokens" while one works and
    /// "… idle" once it's done; above its input box, while it has nothing else to do, "✻ Waiting for 4 background
    /// agents to finish". Its footer's "esc to interrupt" is only for its own turn.
    ///
    /// 2.1.346 (the VM, 2026-12-13): its folder trust ends "enter to confirm · esc to cancel", a question "↑/↓ to
    /// navigate · enter to select · esc to cancel", a permission "tab to amend · … · esc to cancel" under "Do you want
    /// to proceed?" (matched whatever the case). Its footer's first words name the permission mode in each one
    /// (`--permission-mode` X, at rest and while working): "⏸ manual mode on · ? for shortcuts" (also for `default`),
    /// "⏵⏵ auto mode on", "⏵⏵ accept edits on", "⏸ plan mode on", "⏵⏵ don't ask on", "⏵⏵ bypass permissions on", each
    /// but manual followed by "(shift+tab to cycle)". 2.1.332 named none at rest in the default mode: "? for shortcuts".
    /// Started with no mode and none in its settings, 2.1.346 is in auto mode.
    static let claudeCode = TerminalScreenRules(
        app: "claude-code",
        needsYou: ["Esc to cancel", "Enter to confirm", "Enter to select", "Do you want to proceed?"],
        working: ["esc to interrupt"],
        idleWhenNeither: true,
        helpers: Helpers(marks: ["⏺ ", "◯ ", "● ", "○ ", "◉ ", "◌ "], workingSuffix: " tokens",
                         workingSigns: ["· ↓ ", "· ↑ "], waitingBefore: "Waiting for ",
                         waitingAfter: " background agent"),
        modes: [Mode(name: "bypassPermissions", signs: ["bypass permissions on"]),
                Mode(name: "dontAsk", signs: ["don't ask on"]),
                Mode(name: "acceptEdits", signs: ["accept edits on"]),
                Mode(name: "plan", signs: ["plan mode on"]),
                Mode(name: "auto", signs: ["auto mode on"]),
                // Last: 2.1.332's footer in this mode said only this, and other modes' never do.
                Mode(name: "manual", signs: ["manual mode on", "? for shortcuts"])])

    /// Antigravity CLI 1.5 (the VM run, 2026-11-27): a command permission asks "Run this command?" under "Requesting
    /// permission for:"; its folder-trust prompt asks "Do you trust the contents of this project?" (1.5.20's binary).
    /// Its working screen wasn't recorded, so neither means nothing here. It reports for itself once answered, however
    /// late, or with `AGY_CLI_OSC7501=on` (`MacLocalTerminalConfiguration.agentEnvironment`): then its screen isn't read.
    static let antigravity = TerminalScreenRules(
        app: "antigravity",
        needsYou: ["Run this command?", "Requesting permission for:", "Do you trust the contents of this project?"],
        working: [],
        idleWhenNeither: false,
        takesLateAnswer: true)

    /// Perplexity 2026.12.25 (the VM, 2026-12-26): it asks `7501;?` beside DA1 and reports only when answered before
    /// it; an answer 0.3, 1 or 3 s late changes nothing, and it has no switch. Its title says the state on any
    /// terminal: "… working ? waiting ✓ done ✗ failed", then the session's name (its `/config title`). A session that
    /// hasn't run a turn has no mark. `tui.title = off` sets no title.
    static let perplexity = TerminalScreenRules(
        app: "perplexity",
        needsYou: [],
        working: [],
        idleWhenNeither: false,
        titleMarks: ["…": .working, "?": .blocked, "✓": .done, "✗": .error])
}
