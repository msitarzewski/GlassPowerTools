//
//  GlassSystemKeyboard.swift
//  Glass Power Tools — GlassShell
//
//  The system keyboard on Vision Pro while a hardware keyboard is connected (the owner, 2026-11-05: "yes, hide the
//  mini keyboard. F that thing. I've had to hide/move it a dozen times. The only tension I'm going to have is voice
//  dictation and emoji selection").
//
//  With a Magic Keyboard connected, visionOS still floats its small keyboard (suggestions, the dictation microphone, a
//  way to the full keyboard) by the window whenever a terminal or a remote desktop takes the keys. Apple offers no
//  switch for it, and on visionOS the bar's buttons can't be emptied (`inputAssistantItem`'s groups are unavailable).
//  The standard way does work: a view that takes the keys gives an empty `inputView` in place of the system's keyboard,
//  and keeps the keys (the visionOS simulator, 2026-11-03; the remote desktop has done so on iPhone and iPad since D93).
//
//  So while a hardware keyboard is connected, terminals and remote desktops give an empty one. Without one, the system
//  keyboard as before, as it is then the only way to type. For dictation and emoji the person can ask for the system
//  keyboard anyway (`shownAnyway`: Show Keyboard in a terminal's Keys menu) until they put it away again or the
//  hardware keyboard goes.
//
//  Or never on its own (`GlassOnScreenKeyboard.onlyWhenAsked`, Settings ▸ Terminal ▸ On-Screen Keyboard): the owner's
//  headset reported no hardware keyboard, and the whole keyboard came up under every terminal he typed in (2026-11-05:
//  "can we hide this keyboard until i reques it?"; he chose a setting, so someone new with no keyboard still gets one).
//

import Foundation
import Observation
import GameController
import GlassLayers

/// When the system keyboard comes up on Vision Pro for a terminal or a remote desktop that takes the keys.
public enum GlassOnScreenKeyboard: String, CaseIterable, Sendable {
    /// As a pinch asks for it, unless a hardware keyboard is connected.
    case automatic
    /// Only when asked for (Keys ▸ Show Keyboard).
    case onlyWhenAsked

    public static let key = "com.glasspowertools.terminal.onScreenKeyboard"

    public var title: String {
        switch self {
        case .automatic: "Automatic"
        case .onlyWhenAsked: "Only When Asked"
        }
    }
}

@MainActor
@Observable
public final class GlassSystemKeyboard {
    public static let shared = GlassSystemKeyboard()

    /// A hardware keyboard is connected (GameController's keyboard, which stands for every one connected).
    public private(set) var hardwareKeyboardConnected: Bool

    /// The person asked for the system keyboard anyway, for dictation or emoji. Not kept between launches.
    public var shownAnyway = false

    /// Settings ▸ Terminal ▸ On-Screen Keyboard, kept on this device.
    public var choice: GlassOnScreenKeyboard {
        didSet { defaults.set(choice.rawValue, forKey: GlassOnScreenKeyboard.key) }
    }

    /// A hardware keyboard went away (asleep, off, out of reach) and nobody has asked for the system's since: it
    /// stays down rather than coming up by itself over the terminal that had the keys (the owner, 2026-12-01, of a
    /// keyboard that slept: "no on screen keyboard unless I ask for it", as on Vision Pro; on his iPhone on its side the
    /// system keyboard left the terminal four rows). A tap on a terminal, or Show Keyboard, asks.
    public private(set) var heldSinceKeyboardLeft = false

    /// The system keyboard is held back until asked for: a hardware keyboard is connected or just went, or the setting
    /// says so.
    public var holdsBack: Bool { hardwareKeyboardConnected || heldSinceKeyboardLeft || choice == .onlyWhenAsked }

    /// Whether a view that takes the keys gives an empty keyboard in place of the system's.
    public var hidesSystemKeyboard: Bool { holdsBack && !shownAnyway }

    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private let defaults: UserDefaults

    init(connected: Bool = GCKeyboard.coalesced != nil, center: NotificationCenter = .default,
         defaults: UserDefaults = GlassUITestRun.settingsDefaults) {
        self.defaults = defaults
        choice = defaults.string(forKey: GlassOnScreenKeyboard.key).flatMap(GlassOnScreenKeyboard.init(rawValue:)) ?? .automatic
        hardwareKeyboardConnected = Self.launchKeyboard.map { $0 == .on || $0 == .leaves } ?? connected
        if let launch = Self.launchKeyboard {
            // As if one had just gone to sleep, or goes six seconds in (Debug only).
            heldSinceKeyboardLeft = launch == .gone
            if launch == .leaves || launch == .arrives {
                // `--demo-keyboard-after <seconds>`: when, six by default.
                let arguments = ProcessInfo.processInfo.arguments
                let after = arguments.firstIndex(of: "--demo-keyboard-after")
                    .flatMap { arguments.indices.contains($0 + 1) ? Double(arguments[$0 + 1]) : nil } ?? 6
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(after))
                    self?.keyboardConnected(launch == .arrives)
                }
            }
            return
        }
        observers = [
            center.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.keyboardConnected(true) }
            },
            center.addObserver(forName: .GCKeyboardDidDisconnect, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.keyboardConnected(false) }
            },
        ]
    }

    /// A test's keyboard in place of GameController's (`--demo-hardware-keyboard on|off|gone|leaves|arrives`, Debug
    /// only): the simulator reports a hardware keyboard or not as the Mac's Simulator is set, which a test can't
    /// change. On iPhone and iPad a UI test that doesn't say has none: with one, every screen's bars hide after two
    /// seconds (`GlassAutoHidingBars`), under tests written before they did.
    enum LaunchKeyboard: String {
        /// Connected.
        case on
        /// None.
        case off
        /// None, one having just gone to sleep: the system's held back until asked for.
        case gone
        /// Connected, then gone six seconds in.
        case leaves
        /// None, then one connected six seconds in (`--demo-keyboard-after`): a keyboard switched on with a screen
        /// open, or found just after one opens.
        case arrives
    }

    static var launchKeyboard: LaunchKeyboard? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--demo-hardware-keyboard"), arguments.indices.contains(index + 1)
        else {
            #if os(iOS)
            return arguments.contains("--ui-testing") ? .off : nil
            #else
            return nil
            #endif
        }
        return LaunchKeyboard(rawValue: arguments[index + 1]) ?? .off
        #else
        return nil
        #endif
    }

    /// A hardware keyboard came or went. Gone, the system keyboard stays down until asked for, and asking for it
    /// before is over; back, it types again.
    func keyboardConnected(_ connected: Bool) {
        hardwareKeyboardConnected = connected
        heldSinceKeyboardLeft = !connected
        if !connected { shownAnyway = false }
    }

    /// The person tapped a terminal that has the keys. Where the system keyboard is held back only because a hardware
    /// keyboard went away, and the setting is Automatic, that asks for it, as a tap does with no keyboard ever
    /// connected. With a hardware keyboard, or Only When Asked, a tap asks for nothing: Show Keyboard does.
    public func tappedTerminal() {
        guard heldSinceKeyboardLeft, !hardwareKeyboardConnected, choice == .automatic else { return }
        heldSinceKeyboardLeft = false
    }

    /// Show Keyboard: the system keyboard, held back or not, until Hide Keyboard or a hardware keyboard comes.
    public func showAnyway() {
        heldSinceKeyboardLeft = false
        shownAnyway = true
    }
}
