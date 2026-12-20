//
//  TerminalKeyboardFocus.swift
//  Glass Power Tools — GlassTerminalEmulator
//
//  **Which terminal the keyboard types into** (the owner, 2026-12-19, on the headset: "Sometime the keyboard still
//  doesn't focus and I end up thrash pinching to get it to work ... The simple solution is to show me when the
//  keyboard is focused so I don't have to thrash"; then, of how: "a better solution might just be filling the
//  keyboard tools icon green").
//
//  Keys go to the first responder of the window visionOS made key last. Each Vision Pro window is a scene of its own
//  and key in it, with a first responder of its own, so a terminal holding the keys in its window says nothing alone;
//  but UIKit keeps one application key window, the last to become key ("LastOneWins", its log in the visionOS 27.2
//  simulator), and it moves between the app's windows as the person moves between them (the headset's file,
//  2026-12-06: "window became key" alternating between a window of 2 terminals and one of 6, 19:01–19:09). So a
//  terminal has the keyboard while its window is the last to have become key and it is that window's first
//  responder, and a key arriving at it shows both. Whether visionOS resigns our window as key when the person
//  moves to another app's is not known yet: the terminal notes it in the file.
//

import Foundation
import Observation
#if os(visionOS)
import UIKit
#endif

/// What the app knows of where the keys go. Pure, so its rules are tested off the headset.
public struct TerminalKeyboardFocus: Equatable, Sendable {
    /// The window visionOS made key last, until it resigns.
    public private(set) var keyWindow: ObjectIdentifier?
    /// Each window's terminal that is its first responder.
    public private(set) var responders: [ObjectIdentifier: ObjectIdentifier] = [:]

    public init() {}

    /// The terminal the keys go to, when it is one of ours.
    public var holder: ObjectIdentifier? { keyWindow.flatMap { responders[$0] } }

    public mutating func windowBecameKey(_ window: ObjectIdentifier) {
        keyWindow = window
    }

    public mutating func windowResignedKey(_ window: ObjectIdentifier) {
        if keyWindow == window { keyWindow = nil }
    }

    /// `terminal` became the first responder of `window`. A terminal is in one window at a time.
    public mutating func terminal(_ terminal: ObjectIdentifier, took window: ObjectIdentifier) {
        for (other, held) in responders where held == terminal && other != window { responders[other] = nil }
        responders[window] = terminal
    }

    /// `terminal` stopped being the first responder of `window`, or left it.
    public mutating func terminal(_ terminal: ObjectIdentifier, gaveUp window: ObjectIdentifier) {
        if responders[window] == terminal { responders[window] = nil }
    }

    /// A key reached `terminal` in `window`: the keys go there, whatever was missed on the way.
    public mutating func keyArrived(at terminal: ObjectIdentifier, in window: ObjectIdentifier) {
        self.terminal(terminal, took: window)
        keyWindow = window
    }
}

/// **Whether a pinch on a terminal only takes the keys** (the owner, 2026-12-20, on the headset, of the green Keys
/// button: "it doesn't actually light up until I type in a window - which is what started the whole feature"; of a
/// pinch taking the keys: "On pinch is a great sub"). A pinch on a terminal the keys don't go to asks for them, clears a
/// selection as any pinch does, and is nothing more: not a click, a link or the Paste menu, as a pinch that brings the
/// keyboard up never was. Once: when
/// the keys haven't come by the next pinch, that one is an ordinary pinch, so a window that can't be given the keys
/// never keeps every pinch for itself. Pure, so it is tested off the headset.
public struct TerminalPinchForKeys: Equatable, Sendable {
    private var askedLastTime = false

    public init() {}

    /// A pinch on a terminal: whether it only asks for the keys.
    public mutating func pinch(holdsTheKeys: Bool) -> Bool {
        if holdsTheKeys || askedLastTime {
            askedLastTime = false
            return false
        }
        askedLastTime = true
        return true
    }
}

/// The app's one record of where the keys go, for each terminal window's Keys button (Vision Pro).
@MainActor @Observable
public final class TerminalKeyboardHolder {
    public static let shared = TerminalKeyboardHolder()

    /// Everything known, kept from observers: a window becoming key changes it often (a menu chosen in the bar makes
    /// the bar's own window key), and only `holder` is drawn.
    @ObservationIgnored public private(set) var focus = TerminalKeyboardFocus()

    /// The terminal the keys go to: what each Keys button follows. **Only this is observed** (the visionOS 27.2
    /// simulator, 2026-12-19): with every Keys button reading all of `focus`, choosing Escape from Keys made the bar's
    /// window key, every button redrew as its menu closed, and visionOS took the button out of the bar
    /// (`GlassTerminalOrnamentUITests.testKeysAreInTheBar`, which passed with the button reading nothing).
    public private(set) var holder: ObjectIdentifier?

    public init() {}

    /// Whether the keys go to the terminal `owner` stands for (its host model).
    public func holds(_ owner: AnyObject) -> Bool {
        holder == ObjectIdentifier(owner)
    }

    /// Applies a change. Observers hear of it only when the holder changes: Observation skips setting an equal
    /// value; set in place, every Keys button would redraw each time.
    public func update(_ change: (inout TerminalKeyboardFocus) -> Void) {
        change(&focus)
        holder = focus.holder
    }

    #if os(visionOS)
    private var watching: [NSObjectProtocol] = []

    /// Follows which window visionOS makes key, from launch (`glassTerminalFollowKeyWindows`). Once.
    public func watchKeyWindows() {
        guard watching.isEmpty else { return }
        let center = NotificationCenter.default
        watching = [
            center.addObserver(forName: UIWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
                guard let window = note.object as? UIWindow else { return }
                let id = ObjectIdentifier(window)
                MainActor.assumeIsolated { TerminalKeyboardHolder.shared.update { $0.windowBecameKey(id) } }
            },
            center.addObserver(forName: UIWindow.didResignKeyNotification, object: nil, queue: .main) { note in
                guard let window = note.object as? UIWindow else { return }
                let id = ObjectIdentifier(window)
                MainActor.assumeIsolated { TerminalKeyboardHolder.shared.update { $0.windowResignedKey(id) } }
            },
        ]
        // A window made key before this began: only when exactly one is, as one is at a time.
        let keyWindows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter(\.isKeyWindow)
        if keyWindows.count == 1, let window = keyWindows.first {
            update { $0.windowBecameKey(ObjectIdentifier(window)) }
        }
    }
    #endif
}

