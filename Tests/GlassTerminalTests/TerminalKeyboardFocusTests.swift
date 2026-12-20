//
//  TerminalKeyboardFocusTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  The owner, 2026-12-19, on the headset: "show me when the keyboard is focused so I don't have to thrash", then
//  "filling the keyboard tools icon green". One terminal's Keys button is green: the first responder of the window
//  visionOS made key last. These are the rules that decide which; the headset feeds them.
//

import Foundation
import Observation
import Testing
@testable import GlassTerminalEmulator

@Suite("Which terminal the keyboard types into (Vision Pro's green Keys button)")
struct TerminalKeyboardFocusTests {
    // Stand-ins for two windows and three terminals, kept alive so their identities stay theirs.
    private let windowA = NSObject(), windowB = NSObject()
    private let first = NSObject(), second = NSObject(), third = NSObject()
    private var a: ObjectIdentifier { ObjectIdentifier(windowA) }
    private var b: ObjectIdentifier { ObjectIdentifier(windowB) }
    private var t1: ObjectIdentifier { ObjectIdentifier(first) }
    private var t2: ObjectIdentifier { ObjectIdentifier(second) }
    private var t3: ObjectIdentifier { ObjectIdentifier(third) }

    @Test("a terminal holding the keys in its window has the keyboard only while that window is the key one")
    func onlyInTheKeyWindow() {
        var focus = TerminalKeyboardFocus()
        focus.terminal(t1, took: a)
        focus.terminal(t2, took: b)
        #expect(focus.holder == nil, "every window keeps a first responder; none is known to be key yet")
        focus.windowBecameKey(a)
        #expect(focus.holder == t1)
        focus.windowBecameKey(b)
        #expect(focus.holder == t2, "moving to the other window moves the keyboard with it")
    }

    @Test("a key window with no terminal holding the keys gives no terminal the keyboard")
    func keyWindowWithoutATerminal() {
        var focus = TerminalKeyboardFocus()
        focus.terminal(t1, took: a)
        focus.windowBecameKey(a)
        focus.windowBecameKey(b)
        #expect(focus.holder == nil, "Connections, the database or a terminal not yet pinched")
    }

    @Test("a window that resigns as key takes the keyboard with it; another's resigning doesn't")
    func resigning() {
        var focus = TerminalKeyboardFocus()
        focus.terminal(t1, took: a)
        focus.windowBecameKey(a)
        focus.windowResignedKey(b)
        #expect(focus.holder == t1)
        focus.windowResignedKey(a)
        #expect(focus.holder == nil)
    }

    @Test("giving up the keys, or leaving the window, clears only that terminal")
    func givingUp() {
        var focus = TerminalKeyboardFocus()
        focus.terminal(t1, took: a)
        focus.windowBecameKey(a)
        focus.terminal(t3, gaveUp: a)
        #expect(focus.holder == t1, "a tab that wasn't holding the keys")
        focus.terminal(t1, gaveUp: b)
        #expect(focus.holder == t1, "the same terminal, another window")
        focus.terminal(t1, gaveUp: a)
        #expect(focus.holder == nil)
    }

    @Test("a tab switch hands the keys from one terminal to the next in the same window")
    func tabSwitch() {
        var focus = TerminalKeyboardFocus()
        focus.windowBecameKey(a)
        focus.terminal(t1, took: a)
        // The headset's order (2026-12-06): given up, then taken, within a few milliseconds.
        focus.terminal(t1, gaveUp: a)
        focus.terminal(t3, took: a)
        #expect(focus.holder == t3)
    }

    @Test("a terminal moved to another window holds the keys only there")
    func moved() {
        var focus = TerminalKeyboardFocus()
        focus.terminal(t1, took: a)
        focus.terminal(t1, took: b)
        focus.windowBecameKey(a)
        #expect(focus.holder == nil)
        focus.windowBecameKey(b)
        #expect(focus.holder == t1)
    }

    @Test("a key arriving shows where the keys go, whatever was missed")
    func keyArriving() {
        var focus = TerminalKeyboardFocus()
        focus.terminal(t1, took: a)
        focus.windowBecameKey(a)
        focus.keyArrived(at: t2, in: b)
        #expect(focus.holder == t2)
        focus.windowBecameKey(a)
        #expect(focus.holder == t1, "the first window's terminal still holds the keys there")
    }

    /// The owner, 2026-12-20, on the headset: the green Keys button "doesn't actually light up until I type in a window";
    /// a pinch taking the keys: "On pinch is a great sub".
    @Test("a pinch on a terminal the keys don't go to only takes them; one where they go is an ordinary pinch")
    func pinchTakesTheKeys() {
        var pinch = TerminalPinchForKeys()
        // Whether each pinch, in turn, only asks for the keys.
        let asked = [false, true, true, false].map { pinch.pinch(holdsTheKeys: $0) }
        #expect(asked[0], "the pinch asks for the keys and is nothing else")
        #expect(!asked[1], "once the keys are there, a pinch clicks, opens a link or the menu")
        #expect(!asked[2])
        #expect(asked[3], "the keys went elsewhere since: the next pinch asks again")
    }

    @Test("a pinch whose asking brought no keys lets the next pinch through, then asks again")
    func pinchNeverKeepsEveryPinch() {
        var pinch = TerminalPinchForKeys()
        let asked = [false, false, false].map { pinch.pinch(holdsTheKeys: $0) }
        #expect(asked[0])
        #expect(!asked[1], "a window that can't be given the keys still takes pinches")
        #expect(asked[2], "and asks once more after that")
    }

    /// Every Keys button reads this. Choosing Escape from Keys makes the bar's own window key; when that redrew every
    /// button as the menu closed, visionOS took the button out of the bar (the visionOS 27.2 simulator, 2026-12-19,
    /// `GlassTerminalOrnamentUITests.testKeysAreInTheBar`). So a button redraws only when the holder changes.
    @Test("the shared record answers by host model, and its Keys buttons redraw only when the holder changes")
    @MainActor
    func holder() {
        let holder = TerminalKeyboardHolder()
        holder.update { $0.terminal(ObjectIdentifier(first), took: ObjectIdentifier(windowA)) }
        let quiet = Told()
        withObservationTracking { _ = holder.holds(first) } onChange: { quiet.set() }
        holder.update { $0.windowBecameKey(ObjectIdentifier(windowB)) }
        holder.update { $0.windowResignedKey(ObjectIdentifier(windowB)) }
        #expect(!quiet.value, "key windows changed with nobody holding the keys before or after, and Keys redrew")
        holder.update { $0.windowBecameKey(ObjectIdentifier(windowA)) }
        #expect(quiet.value, "the holder changed and no Keys button heard")
        #expect(holder.holds(first))
        #expect(!holder.holds(second))
        let told = Told()
        withObservationTracking { _ = holder.holds(first) } onChange: { told.set() }
        holder.update { $0.windowResignedKey(ObjectIdentifier(windowA)) }
        #expect(told.value)
        #expect(!holder.holds(first))
    }
}

/// Whether Observation said a change came: set from its `@Sendable` callback.
private nonisolated final class Told: @unchecked Sendable {
    private let lock = NSLock()
    private var told = false
    var value: Bool { lock.withLock { told } }
    func set() { lock.withLock { told = true } }
}
