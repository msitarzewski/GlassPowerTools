//
//  TerminalWindowsElsewhere.swift
//  Glass Power Tools — GlassTerminal
//
//  Off the Mac, a window or set of several terminals opened from another device's tmux sessions (Connect, Open N in
//  New Window, Open as Tab In) was named after its machine's Terminal service, "Terminal on <machine>", while the
//  window holding the same sessions on the Mac had a name of its own. The owner, 2026-12-01, of the iPhone's Active:
//  "windows with multiple tabs show as 'Terminal on [his Mac]' not the name assigned to them on Mac". The Mac already
//  publishes each window's name and its tabs' tmux sessions in the shared layout (D113); other devices read it only
//  for Active's "On <device>" list. Here a window takes that name when its terminals are all in one window there.
//
//  Nothing reaches the layout while iCloud refuses it (its record type not yet in production): every window then
//  keeps the name it had.
//

import Foundation
import GlassConnectionKit
import GlassShell

/// The windows open on the account's other devices, as the shared layout last said, and the servers here, so a tab
/// there can be told to be on the tmux server a terminal here is on.
struct TerminalWindowsElsewhere {
    var windows: [GlassLayoutWindowElsewhere] = []
    var servers: [ServerConfiguration] = []

    /// Nothing elsewhere. What a window here publishes as its name is its own, never one it took from another device:
    /// two devices each showing the same sessions would otherwise hand a name back and forth after the window it came
    /// from had closed or given it up. Not called `none`: passed where nil means "read the app's", `.none` is nil.
    static let empty = TerminalWindowsElsewhere()

    /// The app's: the layout through the composition root (`GlassTerminalRuntime.windowsElsewhere`); empty where it
    /// isn't wired in.
    @MainActor static var current: TerminalWindowsElsewhere {
        guard let runtime = GlassTerminalRuntime.current, let read = runtime.windowsElsewhere else { return .empty }
        return TerminalWindowsElsewhere(windows: read(), servers: runtime.sessionManager.serverManager.servers)
    }

    /// Whether `name` is what a window is called for its machines, not a name someone chose: Connect's (its machine's
    /// Terminal service) or Open N in New Window's ("alpha, bravo", `TerminalOpenTogether.workgroup`). A saved
    /// Workgroup's own name is kept.
    static func isNamedAfterMachines(_ name: String, live: [TerminalSession]) -> Bool {
        let machines = Set(live.map(\.server.name))
        return machines.contains(name) || Set(name.components(separatedBy: ", ")) == machines
    }

    /// The name of the window on another device that shows every one of `live`'s terminals: each in tmux, in that
    /// window, on the same tmux server and session. A window called `own` says nothing more and is passed over; of
    /// several, the one named last. Nil when a terminal isn't in tmux, or no one window there shows them all. A
    /// terminal whose session its machine says has ended is in no window and counts for nothing: the window it was in
    /// closed that tab, and this window lost the name (the owner, 2026-12-02, after a tab closed on his Mac).
    @MainActor
    func name(holding live: [TerminalSession], other own: String) -> String? {
        let live = live.filter { terminal in
            if case .ended = terminal.tmuxWhileDown { false } else { true }
        }
        guard !live.isEmpty, live.allSatisfy({ $0.tmuxSessionName != nil }) else { return nil }
        let candidates = windows.filter { elsewhere in
            let name = elsewhere.window.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return !name.isEmpty && name != own
                && live.allSatisfy { terminal in elsewhere.tabs.contains { shows($0, terminal) } }
        }
        let named = candidates.max {
            ($0.window.updatedAt, $0.window.id.uuidString) < ($1.window.updatedAt, $1.window.id.uuidString)
        }
        return named?.window.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether a tab there is `terminal`'s tmux session: the same name, made at the same time where both know when, on
    /// the same server, by its id or, for another saved entry reaching it, by the same account on the same address.
    @MainActor
    private func shows(_ tab: GlassLayoutTab, _ terminal: TerminalSession) -> Bool {
        guard tab.isInTmux, let endpoint = tab.endpointID, let name = terminal.tmuxSessionName,
              tab.tmuxSession == name else { return false }
        if let there = tab.tmuxCreated, let here = terminal.tmuxSessionCreated, there != here { return false }
        let server = terminal.server
        if endpoint.rawValue == server.id { return true }
        guard let entry = servers.first(where: { $0.id == endpoint.rawValue }) else { return false }
        return GlassTerminalRuntime.comparableHost(entry.host) == GlassTerminalRuntime.comparableHost(server.host)
            && entry.port == server.port && entry.username == server.username
    }
}
