#if os(macOS)
import AppKit
import Foundation
import os
import SwiftUI

/// **A tab clicked in a terminal window's sidebar gives the keyboard to its terminal** (the owner, 2026-12-03: "sometimes
/// when I click a tab on Mac … the content side of the tab doesn't get focus... so when I use the down arrow to answer
/// Claude for example, it moves the tab focus to the next tab!").
///
/// The sidebar's list takes the keyboard on every click, before the click picks the tab. Until now only the tab's
/// terminal took it back, as it appeared. It tried three times over about 150 ms and needed its view in the key window
/// by then. It never tried for a click on the tab already shown, since nothing appeared. Either way the list kept the
/// keys, and the arrows moved through the tabs.
///
/// After a plain click on the sidebar, the keyboard is watched for a moment once the button is up. Whenever the list or
/// nobody has it, the shown tab's terminal is asked for it. Taken once is not enough: the list takes the keyboard when
/// it gets the click, which for the tab already shown came after the terminal had it (the macOS VM, 2026-12-03: the
/// terminal held it as the asking began, and the row turned blue after). Nothing else is ever taken from: a sheet, a
/// field in the terminal's window. A tab's name field being typed in ends the asking, as does any key or another click.
/// ⌘- and ⇧-clicks pick several tabs and leave the keys with the list; a double-click renames; a control-click opens
/// the menu.
enum MacSidebarClickFocus {
    /// Who has the keyboard as the click settles.
    enum Holder: Equatable {
        /// Nobody: the window itself.
        case nobody
        /// The sidebar's list.
        case sidebar
        /// Text in the sidebar: a tab's name field while it is renamed.
        case textInSidebar
        /// Anything outside the sidebar: the terminal itself, a sheet, a field in the terminal's window.
        case elsewhere
    }

    enum Step: Equatable {
        /// Look again shortly: the button is still down (the click is not done, and the tab it picks may not be the one
        /// shown yet), or something outside the sidebar has the keyboard, which the list may still take.
        case wait
        /// Ask the shown tab's terminal for the keyboard (again, if it couldn't take it yet or the list took it back).
        case take
        /// Leave the keyboard where it is, and stop watching.
        case stop
    }

    /// How long after the button comes up the keyboard is watched: long enough for a tab's terminal to be put in the
    /// window on a busy main thread, short enough that nothing typed later is moved (a key ends it sooner).
    static let patience: TimeInterval = 1.5
    /// How long the button may be held (a press that turns into a drag of the tab) before the asking stops.
    static let longestHold: TimeInterval = 10
    /// Between two askings.
    static let interval: Duration = .milliseconds(50)

    /// A plain click: one click, without ⌘ or ⇧ (which add tabs to the selection) or ⌃ (the tab's menu).
    static func starts(clickCount: Int, modifiers: NSEvent.ModifierFlags) -> Bool {
        clickCount == 1 && modifiers.intersection([.command, .shift, .control]).isEmpty
    }

    /// What to do now, `heldFor` seconds after the button went down, `releasedFor` after it came up (nil: still down).
    static func step(holder: Holder, heldFor: TimeInterval, releasedFor: TimeInterval?) -> Step {
        if holder == .textInSidebar { return .stop }
        guard let releasedFor else { return heldFor > longestHold ? .stop : .wait }
        if releasedFor > patience { return .stop }
        return holder == .elsewhere ? .wait : .take
    }

    /// Who has the keyboard in `window`, where the sidebar is `sidebar` (window coordinates).
    @MainActor
    static func holder(in window: NSWindow, sidebar: NSRect) -> Holder {
        guard let responder = window.firstResponder, responder !== window else { return .nobody }
        guard let view = responder as? NSView, view.window === window else { return .elsewhere }
        // The visible part: a long list's whole height reaches past the sidebar when it is scrolled.
        let shown = view.convert(view.visibleRect, to: nil)
        guard sidebar.contains(NSPoint(x: shown.midX, y: shown.midY)) else { return .elsewhere }
        return view is NSText ? .textInSidebar : .sidebar
    }

    private static let logger = Logger(subsystem: "sh.glas", category: "terminal")

    /// Watches the sidebar it is drawn behind for plain clicks (`MacSidebarClickFocus`). Takes no clicks itself.
    struct Watcher: NSViewRepresentable {
        /// Asks the shown tab's terminal for the keyboard; true once it has it.
        let focusTerminal: @MainActor () -> Bool

        func makeNSView(context: Context) -> WatcherView { WatcherView() }
        func updateNSView(_ view: WatcherView, context: Context) { view.focusTerminal = focusTerminal }
        static func dismantleNSView(_ view: WatcherView, coordinator: ()) { view.stop() }
    }

    final class WatcherView: NSView {
        var focusTerminal: (@MainActor () -> Bool)?
        private var monitor: Any?
        private var asking: Task<Void, Never>?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            // Seen before the list gets it. Any click or key in the window ends the asking a click before it began: a
            // key is the person at work, wherever the keyboard is by then. A plain click on the sidebar begins it again.
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { [weak self] event in
                guard let self, let window = self.window, event.window === window else { return event }
                self.asking?.cancel()
                self.asking = nil
                guard event.type == .leftMouseDown else { return event }
                let point = self.convert(event.locationInWindow, from: nil)
                if self.bounds.contains(point),
                   MacSidebarClickFocus.starts(clickCount: event.clickCount, modifiers: event.modifierFlags) {
                    self.beginAsking()
                }
                return event
            }
        }

        func stop() {
            asking?.cancel()
            asking = nil
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        /// Runs while the list has the click and after it, through `patience`.
        private func beginAsking() {
            asking = Task { @MainActor [weak self] in
                let down = Date()
                var up: Date?
                var takes = 0
                while !Task.isCancelled {
                    guard let self, let window = self.window else { return }
                    let now = Date()
                    if up == nil, NSEvent.pressedMouseButtons & 1 == 0 { up = now }
                    let holder = MacSidebarClickFocus.holder(in: window, sidebar: self.convert(self.bounds, to: nil))
                    switch MacSidebarClickFocus.step(holder: holder, heldFor: now.timeIntervalSince(down),
                                                     releasedFor: up.map { now.timeIntervalSince($0) }) {
                    case .stop:
                        if up != nil, window.isKeyWindow, holder == .sidebar || holder == .nobody {
                            // Gave up with the keys in the list or nowhere: what the owner saw, kept in the log. Not
                            // for a window that isn't key (a tab dragged to another window), where no terminal can.
                            MacSidebarClickFocus.logger.notice(
                                "sidebar click: the tab's terminal could not take the keyboard (taken \(takes) times)")
                        } else if takes > 0 {
                            MacSidebarClickFocus.logger.debug("sidebar click: the tab's terminal took the keyboard \(takes) times")
                        }
                        return
                    case .wait:
                        break
                    case .take:
                        if self.focusTerminal?() == true { takes += 1 }
                    }
                    try? await Task.sleep(for: MacSidebarClickFocus.interval)
                }
            }
        }
    }
}

extension View {
    /// A plain click on this sidebar gives the keyboard to the shown tab's terminal (`MacSidebarClickFocus`).
    func macSidebarClickFocusesTerminal(_ focusTerminal: @escaping @MainActor () -> Bool) -> some View {
        background { MacSidebarClickFocus.Watcher(focusTerminal: focusTerminal) }
    }
}
#endif
