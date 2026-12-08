//
//  TerminalActiveSearchTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  What Active's search finds a terminal's tmux session by besides its name (the owner, 2026-12-01: "We also need a
//  search/filter in the active list on all devices. 50+ session is a lot to pilfer."): the program in front, the coding
//  agent by the name its mark stands for, and its name on the machine.
//

import Foundation
import Testing
@testable import GlassTerminal

@Suite("What Active's search finds a terminal by")
struct TerminalActiveSearchTests {
    @Test("A listed session: its program, its coding agent by name, and its tmux name")
    @MainActor func listedSession() {
        // Codex run by node from its npm package: tmux says only `node`; the command line says Codex.
        let codex = TerminalTmux.Session(name: "glass-7", attachedClients: 0, windows: 1, lastActivity: nil,
                                         command: "node",
                                         programArguments: "node /opt/homebrew/lib/node_modules/@openai/codex/bin/codex.js")
        #expect(GlassTerminalCapability.searchWords(of: codex) == ["node", "Codex", "glass-7"])

        // Claude Code's installer names its program for its version; its title says what it is.
        let claude = TerminalTmux.Session(name: "glass-2", attachedClients: 1, windows: 1, lastActivity: nil,
                                          title: "✳ Claude Code", command: "2.1.296")
        #expect(GlassTerminalCapability.searchWords(of: claude).contains("Claude Code"))

        // A shell: its program and its name, no agent.
        let shell = TerminalTmux.Session(name: "glass-3", attachedClients: 0, windows: 1, lastActivity: nil, command: "zsh")
        #expect(GlassTerminalCapability.searchWords(of: shell) == ["zsh", "glass-3"])
    }
}
