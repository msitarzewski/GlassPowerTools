//
//  TerminalScreenRulesTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  What an agent that reports nothing in tmux shows on screen (agent tabs, phase 1e). The known answers are the rows
//  Claude Code 2.1.326 drew in a tmux pane in the VM run of 2026-11-27 (its control-mode output, kept outside the
//  repository): its mode line while it worked, its folder-trust and question dialogs, its permission prompt, and its
//  input box at rest.
//

import Foundation
import SwiftTerm
import Testing
@testable import GlassTerminal
@testable import GlassTerminalEmulator

@MainActor
@Suite("Agents silent in tmux: their state read from their screen")
struct TerminalScreenRulesTests {
    private let rule = "─────────────────────────────────────────────────────────────────"

    private var working: [String] {
        ["⏺ Running the tests…", "", "✽ Boondoggling… (1s · ↓ 2 tokens)", "", rule, "❯ ", rule,
         "  statusline-dump ◐ medium · /effort", "  ⏵⏵ auto mode on (shift+tab to cycle) · esc to interrupt"]
    }
    private var atRest: [String] {
        ["⏺ All 12 tests pass.", "", rule, "❯ ", rule,
         "  statusline-dump ◐ medium · /effort", "  ⏵⏵ auto mode on (shift+tab to cycle)"]
    }
    private var folderTrust: [String] {
        [" Do you trust the files in this folder?", "", " Security guide", "", " ❯ No, exit", " Yes, I trust this folder",
         "", " Enter to confirm · Esc to cancel"]
    }
    private var question: [String] {
        [" 1. Red", " 2. Blue", " 3. Type something.", rule, " 4. Chat about this", "",
         " Enter to select · ↑/↓ to navigate · Esc to cancel"]
    }
    private var permission: [String] {
        [" Bash command", "   rm -rf build", "", " Do you want to proceed?", " ❯ 1. Yes",
         " 2. Yes, and always allow access to build/", " 3. No"]
    }

    @Test("Claude Code: working, its dialogs, its permission prompt, at rest")
    func claudeCode() {
        let rules = TerminalScreenRules.claudeCode
        #expect(rules.state(of: working) == .working)
        #expect(rules.state(of: folderTrust) == .blocked)
        #expect(rules.state(of: question) == .blocked)
        #expect(rules.state(of: permission) == .blocked)
        #expect(rules.state(of: atRest) == .idle)
    }

    /// Claude Code 2.1.332's classic renderer (`"tui": "default"`) draws its footer by jumping the cursor over each
    /// space (its bytes in the VM run of 2026-11-28), leaving cells nothing was written to. Read as the terminal has
    /// them, "esc to interrupt" must still be there: the owner's tab never pulsed while it worked (2026-11-28).
    @Test("Claude Code's classic renderer: its footer drawn by jumping over the spaces, read as it shows")
    func classicRenderer() {
        final class Delegate: TerminalDelegate { func send(source: Terminal, data: ArraySlice<UInt8>) {} }
        let delegate = Delegate()
        let terminal = Terminal(delegate: delegate, options: TerminalOptions(cols: 80, rows: 8, scrollback: 100))
        let atRestFooter = "\u{1B}[3G⏵⏵\u{1B}[6Gauto\u{1B}[11Gmode\u{1B}[16Gon (shift+tab\u{1B}[30Gto\u{1B}[33Gcycle)"
        let footer = atRestFooter + "\u{1B}[40G·\u{1B}[42Gesc\u{1B}[46Gto\u{1B}[49Ginterrupt"
        let frame = "\u{1B}[1;1H⏺ Writing the poem.\u{1B}[3;1H✢ Kerfuffling… (20s · ↓ 33 tokens)\u{1B}[4;1H\(rule)"
            + "\u{1B}[5;1H❯ \u{1B}[6;1H\(rule)\u{1B}[7;1H\(footer)\u{1B}[5;3H"
        terminal.feed(byteArray: Array(frame.utf8))
        let screen = SwiftTermBufferText.liveRows(of: terminal)
        #expect(screen[6] == "  ⏵⏵ auto mode on (shift+tab to cycle) · esc to interrupt")
        #expect(TerminalScreenRules.claudeCode.state(of: screen) == .working)

        terminal.feed(byteArray: Array("\u{1B}[7;1H\u{1B}[2K\(atRestFooter)\u{1B}[5;3H".utf8))
        #expect(TerminalScreenRules.claudeCode.state(of: SwiftTermBufferText.liveRows(of: terminal)) == .idle)
    }

    @Test("only the last rows with text count: a sign further up is history")
    func lastRows() {
        let rules = TerminalScreenRules.claudeCode
        let scrolledOff = ["  ⏵⏵ auto mode on (shift+tab to cycle) · esc to interrupt"]
            + Array(repeating: "⏺ a line of the answer", count: 12) + atRest
        #expect(rules.state(of: scrolledOff) == .idle)
        #expect(rules.state(of: atRest + ["", "", ""]) == .idle, "blank rows at the bottom don't count as rows")
        #expect(rules.state(of: working + ["", "", ""]) == .working)
    }

    @Test("Antigravity: its permission and folder-trust prompts; anything else isn't said")
    func antigravity() {
        let rules = TerminalScreenRules.antigravity
        #expect(rules.state(of: [" Requesting permission for:", "   rm -rf build", " Run this command?", " > Yes"]) == .blocked)
        #expect(rules.state(of: [" Accessing workspace:", " /tmp/work", " Do you trust the contents of this project?", " > Yes"])
                == .blocked)
        #expect(rules.state(of: ["> ", "  gemini 3 · auto"]) == nil, "its working screen wasn't studied: no idle either")
    }

    /// The VM, 2026-11-30, a private tmux server and a control-mode client: Antigravity 1.5.20 asked `7501;?` and no DA1,
    /// and reported within a millisecond of an answer sent 50 ms, 1 s or 3 s later; Claude Code 2.1.332 asked it beside
    /// DA1, which tmux answered first, and never reported though answered at once.
    @Test("a question tmux dropped is answered once the agent is known, only to one that takes a late answer, never as typing")
    func lateAnswer() async {
        let model = SwiftTermHostModel()
        var sent: [String] = []
        var typed = 0
        model.answersProgram = { sent.append($0) }
        model.onUserInput = { typed += 1 }
        model.isTmuxControlClient = true
        model.heardProgramReport(ArraySlice("?".utf8))
        await Task.yield()
        #expect(sent.isEmpty, "the agent not known yet")
        model.screenRules = .antigravity
        #expect(sent == [TerminalProgramStatusReader.queryAnswer], "known: answered")
        model.screenRules = nil
        model.screenRules = .antigravity
        #expect(sent.count == 1, "once")

        // Asked once Antigravity is known: answered straight after the output being read.
        model.heardProgramReport(ArraySlice("?".utf8))
        await Task.yield()
        #expect(sent.count == 2)

        // Claude Code asks as it starts, before it is known; known, its question goes (it took tmux's answer to DA1 as
        // no), and an agent after it doesn't get it.
        model.screenRules = nil
        model.heardProgramReport(ArraySlice("?".utf8))
        await Task.yield()
        model.screenRules = .claudeCode
        model.screenRules = .antigravity
        #expect(sent.count == 2, "Claude Code's question isn't Antigravity's")

        // Without tmux the terminal answered as it read the question.
        model.isTmuxControlClient = false
        model.heardProgramReport(ArraySlice("?".utf8))
        await Task.yield()
        #expect(sent.count == 2)
        #expect(typed == 0, "no answer counts as typing")
    }

    @Test("the agents with rules: Claude Code and Antigravity; those that report get none")
    func agents() {
        #expect(TerminalAgent.claudeCode.screenRules == .claudeCode)
        #expect(TerminalAgent.antigravity.screenRules == .antigravity)
        for agent in [TerminalAgent.codex, .openCode, .pi] { #expect(agent.screenRules == nil, "\(agent)") }
    }

    // MARK: Background agents (Claude Code 2.1.332, 2026-11-28)

    /// The owner's tab while four reviewers ran: its own prompt at rest, the list of its agents below the footer.
    private var reviewersRunning: [String] {
        ["⏺ The reviewers are still running. I'll wait for their results.", "✻ Waiting for 4 background agents to finish",
         rule, "❯ ", rule, "  …/project on  main                                     /rc", "  f54bfeb  Opus 5.5  ██░░░░░ 10",
         "  ⏵⏵ auto mode on (shift+tab to cycle) · ← 2 agents · ↓ to manage", "  ⏺ main",
         "  ◯ Code Reviewer  Searching src/server.rs for limits                 4m 43s · ↓ 234.5k tokens",
         "  ◯ Code Reviewer  Reading src/network/relay.rs                       4m 43s · ↓ 210.6k tokens",
         "  ◯ Code Reviewer  Reading src/router.rs                              4m 43s · ↓ 210.6k tokens",
         "  ◯ Code Reviewer  Reading src/app/startup.rs                         4m 43s · ↓ 164.2k tokens"]
    }
    /// Its agents done: each row says idle (a capture of a finished one, the same day).
    private var reviewersDone: [String] {
        ["⏺ Audit written.", rule, "❯ ", rule, "  ⏵⏵ auto mode on (shift+tab to cycle) · ← 2 agents · ↓ to manage",
         "  ⏺ main", "  ◯ Code Reviewer  Reading src/router.rs                                              idle"]
    }

    @Test("Claude Code's background agents: counted from its list, or from its waiting line; its own state apart")
    func backgroundAgents() {
        let rules = TerminalScreenRules.claudeCode
        #expect(rules.helpersWorking(in: reviewersRunning) == 4)
        #expect(rules.state(of: reviewersRunning) == .idle, "its own prompt is at rest")
        #expect(rules.helpersWorking(in: reviewersDone) == 0, "a done agent's row says idle")
        let listHidden = Array(reviewersRunning.prefix(8))
        #expect(rules.helpersWorking(in: listHidden) == 4, "the waiting line says how many")
        #expect(rules.helpersWorking(in: ["✻ Waiting for 1 background agent to finish", rule, "❯ ", rule]) == 1)
        #expect(rules.helpersWorking(in: working) == 0 && rules.helpersWorking(in: atRest) == 0)
        // Working itself with a long list: the list doesn't push the footer out of the rows read.
        let many = working + ["  ⏺ main"] + Array(repeating: "  ◯ Explore  Reading a file   12s · ↓ 1.2k tokens", count: 14)
        #expect(rules.state(of: many) == .working)
        #expect(rules.helpersWorking(in: many) == 14)
        #expect(TerminalScreenRules.antigravity.helpersWorking(in: reviewersRunning) == 0, "rules without a list count none")
    }

    @Test("an agent at rest while its background agents work is working, until they're done: one turn")
    func backgroundAgentsInTheRecords() {
        let status = TerminalProgramStatus()
        status.readScreen(atRest, rules: .claudeCode)
        let begun = status.turnsBegun
        status.readScreen(reviewersRunning, rules: .claudeCode)
        #expect(status.helpersWorking == 4 && status.onlyHelpersWorking)
        #expect(status.activity == .working(detail: "4 background agents"))
        #expect(TerminalTabActivity.of([status]) == .working, "its mark pulses")
        #expect(status.turnsBegun == begun + 1)
        status.readScreen(reviewersDone, rules: .claudeCode)
        #expect(status.helpersWorking == 0 && status.activity == .idle)
        #expect(status.turnsEnded == status.turnsBegun, "their finish ends the turn")
        #expect(status.finishedUnseen, "out of sight: a finish to show")
        status.readScreen(reviewersRunning, rules: .claudeCode)
        status.programEnded()
        #expect(status.helpersWorking == 0, "the agent ended: none left")
    }

    // MARK: Into the records

    @Test("the screen's state becomes the root record: needs you, working, then a finish out of sight")
    func intoTheRecords() {
        let status = TerminalProgramStatus()
        status.readScreen(working, rules: .claudeCode)
        #expect(status.activity == .working(detail: nil) && status.root?.app == "claude-code" && status.readsScreen)
        status.readScreen(permission, rules: .claudeCode)
        #expect(status.activity == .needsYou(kind: nil, detail: nil))
        #expect(TerminalTabActivity.of([status]) == .needsYou(nil))
        status.readScreen(working, rules: .claudeCode)
        status.readScreen(atRest, rules: .claudeCode)
        #expect(status.activity == .idle)
        #expect(status.finishedUnseen, "working, then at rest, with nobody looking: a finish")
    }

    @Test("a program that reports takes over from its screen, until it ends")
    func reportsComeFirst() {
        let status = TerminalProgramStatus()
        status.readScreen(working, rules: .claudeCode)
        status.receive(Array("state=idle:app=claude-code".utf8))
        #expect(status.heardProgram && !status.readsScreen)
        status.readScreen(permission, rules: .claudeCode)
        #expect(status.activity == .idle, "its own word stands: the screen is no longer read")
        status.programEnded()
        status.readScreen(permission, rules: .claudeCode)
        #expect(status.activity == .needsYou(kind: nil, detail: nil), "the next program in front: its screen is read again")
    }

    @Test("no rules, or rules that can't tell, take back what the screen said; a program's own records stay")
    func takenBack() {
        let status = TerminalProgramStatus()
        status.readScreen(working, rules: .claudeCode)
        status.readScreen(working, rules: nil)
        #expect(status.records.isEmpty && !status.readsScreen, "the agent left the tab")
        status.readScreen(["> "], rules: .antigravity)
        #expect(status.records.isEmpty, "Antigravity at rest: nothing said")

        let reported = TerminalProgramStatus()
        reported.receive(Array("state=working:app=codex".utf8))
        reported.readScreen([], rules: nil)
        #expect(reported.root?.state == .working, "rules gone never clear a program's own report")
    }
}
