//
//  TerminalTypedInputTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  What counts as someone typing in a tab an agent drives (agent tabs, phase 2). The reports are xterm's
//  (https://invisible-island.net/xterm/ctlseqs/ctlseqs.html: "FocusIn/FocusOut", "Mouse Tracking", SGR 1006,
//  urxvt 1015); the focus-in is the one SwiftTerm sent OpenCode when its tab was chosen in the VM, 2026-11-28.
//

import Foundation
import Testing
@testable import GlassTerminalEmulator

@Suite("Typed input: keys and pastes, not the terminal's own reports")
struct TerminalTypedInputTests {
    private func typed(_ text: String) -> Bool { TerminalTypedInput.isTyped(Array(text.utf8)) }

    @Test("focus and mouse reports, alone or together, are no typing")
    func reports() {
        #expect(!typed("\u{1B}[I"), "focus in")
        #expect(!typed("\u{1B}[O"), "focus out")
        #expect(!typed("\u{1B}[<0;12;5M\u{1B}[<0;12;5m"), "SGR press and release")
        #expect(!typed("\u{1B}[<64;40;10M\u{1B}[<65;40;10M"), "SGR wheel")
        #expect(!typed("\u{1B}[M !!"), "X10 press")
        #expect(!typed("\u{1B}[32;12;5M"), "urxvt press")
        #expect(!typed("\u{1B}[I\u{1B}[<0;1;1M"), "focus, then a click")
        #expect(!TerminalTypedInput.isTyped([0x9B, 0x49]), "focus in with an 8-bit CSI")
    }

    @Test("keys, pastes and anything mixed in are typing")
    func typing() {
        #expect(typed("x"))
        #expect(typed("\r"))
        #expect(typed("\u{7F}"), "delete")
        #expect(typed("\u{1B}"), "escape alone")
        #expect(typed("\u{1B}[A"), "an arrow")
        #expect(typed("\u{1B}[1;5C"), "control-right")
        #expect(typed("\u{1B}[200~ls\u{1B}[201~"), "a bracketed paste")
        #expect(typed("ț"), "a letter whose UTF-8 holds 0x9B")
        #expect(typed("\u{1B}[Ix"), "focus, then a key")
        #expect(typed("\u{1B}[<0;12M"), "two numbers: not a mouse report")
        #expect(typed("\u{1B}[M !"), "an X10 report cut short")
    }
}
