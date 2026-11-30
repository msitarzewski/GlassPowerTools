//
//  TerminalWorkerFollower.swift
//  Glass Power Tools — GlassTerminal
//
//  Agent tabs on every device (2026-11-28; the owner, on the Vision Pro: "The vision pro version's main tab didn't
//  spawn its kids automatically"). A worker's tmux session names its driver's (`TerminalTmux.driverOption`); this
//  reads each machine whose sessions are open here, every few seconds, over the connection a terminal here already
//  has, and:
//  - tells each terminal here its session's driver, which its sidebar draws it under (the Vision Pro's, and a Mac's
//    for a tab opened from Active or on another machine);
//  - brings each driver's workers into the window showing the driver: those running when it is first seen here (a
//    driver opened alone, or a window restored), and each one its agent opens later. Once each: a worker someone
//    closed here stays closed.
//  On a Mac its own local workers are its own agent tabs' (`MacAgentTabs`), placed as they open: only another
//  machine's are brought.
//

import Foundation
import os

@MainActor
final class TerminalWorkerFollower {
    static let shared = TerminalWorkerFollower()

    /// How often the machines are asked.
    var interval: Duration = .seconds(8)
    private var task: Task<Void, Never>?
    /// Per driver (its machine, name and when it was made), the workers already brought here or seen here.
    private(set) var known: [String: Set<String>] = [:]

    /// One terminal open here on a tmux session.
    struct Held {
        /// The saved server it is on; nil for this Mac's own tmux.
        var machine: UUID?
        var name: String
        var created: Int?
        /// The window holding it: a Mac window's id, a workgroup's elsewhere.
        var window: UUID
        /// Tells it its session's driver, as listed.
        var setDriver: @MainActor (TerminalTmux.Lead?) -> Void
    }

    func start(_ capability: GlassTerminalCapability) {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.pass(capability)
                try? await Task.sleep(for: self.interval)
            }
        }
    }

    /// One look at every machine with a session open here.
    func pass(_ capability: GlassTerminalCapability) async {
        let held = Self.held(capability.runtime)
        guard !held.isEmpty else { return }
        let manager = capability.runtime.sessionManager
        for machine in Set(held.map(\.machine)) {
            var listing: [TerminalTmux.Session]?
            if let machine {
                // Only over a terminal already connected: never a new connection for this.
                guard let server = manager.serverManager.server(for: machine),
                      manager.sessions.contains(where: { $0.server.id == machine && $0.purpose == .terminal && $0.state == .connected }),
                      case .sessions(let sessions) = await capability.tmuxListing(on: server) else { continue }
                listing = sessions
            } else {
                #if os(macOS)
                listing = await capability.localTmuxListing()
                #endif
            }
            guard let listing else { continue }
            let bringing = apply(listing, to: held.filter { $0.machine == machine }, machine: machine)
            for (window, targets) in bringing {
                Logger.ssh.info("Bringing \(targets.count, privacy: .public) workers to the window showing their driver")
                capability.runtime.enqueue(.addTmuxSessions(targets, toWindow: window))
            }
        }
    }

    /// What one machine's listing says to the terminals here on it: each one's driver, and the workers to bring, by
    /// window, in the listing's order.
    func apply(_ listing: [TerminalTmux.Session], to held: [Held], machine: UUID?) -> [(UUID, [TerminalTmuxTarget])] {
        for terminal in held {
            terminal.setDriver(listing.first { $0.isSession(terminal.name, created: terminal.created) }?.driver)
        }
        var bringing: [(UUID, [TerminalTmuxTarget])] = []
        for driver in held {
            guard let session = listing.first(where: { $0.isSession(driver.name, created: driver.created) }),
                  session.driver == nil else { continue }
            let key = "\(machine?.uuidString ?? "local"):\(session.name):\(session.created ?? 0)"
            let workers = listing.filter { $0.name != session.name && $0.driver?.names(session) == true }
                .sorted(by: GlassTerminalCapability.listingOrder)
            let seen = known[key] ?? []
            let missing = workers.filter { worker in
                !seen.contains(worker.name) && !held.contains { $0.name == worker.name }
            }
            known[key] = seen.union(workers.map(\.name))
            // This Mac's own are its agent tabs', placed as they open.
            guard machine != nil, !missing.isEmpty else { continue }
            bringing.append((driver.window, missing.map { TerminalTmuxTarget(serverID: machine, name: $0.name) }))
        }
        return bringing
    }

    /// Every terminal open here on a tmux session, with its window.
    static func held(_ runtime: GlassTerminalRuntime) -> [Held] {
        #if os(macOS)
        return MacWorkspacePreviewRegistry.shared.allControllers.flatMap { window in
            window.tabs.flatMap { tab -> [Held] in
                (tab.state.root?.paneIDs ?? []).compactMap { paneID -> Held? in
                    let setDriver: @MainActor (TerminalTmux.Lead?) -> Void = { [weak tab] lead in
                        if tab?.sessionLead != lead { tab?.sessionLead = lead }
                    }
                    if let name = tab.localTmuxSession(for: paneID) {
                        return Held(machine: nil, name: name, created: nil, window: window.windowID, setDriver: setDriver)
                    }
                    guard let terminal = tab.sessionsByPaneID[paneID], let name = terminal.tmuxSessionName else { return nil }
                    return Held(machine: terminal.server.id, name: name, created: terminal.tmuxSessionCreated,
                                window: window.windowID, setDriver: setDriver)
                }
            }
        }
        #else
        let manager = runtime.sessionManager
        return manager.workgroups.flatMap { workgroup in
            workgroup.sessionIDs.compactMap { id -> Held? in
                guard let terminal = manager.session(for: id), terminal.purpose == .terminal,
                      let name = terminal.tmuxSessionName else { return nil }
                return Held(machine: terminal.server.id, name: name, created: terminal.tmuxSessionCreated,
                            window: workgroup.id, setDriver: { [weak terminal] lead in
                                if terminal?.tmuxDriver != lead { terminal?.tmuxDriver = lead }
                            })
            }
        }
        #endif
    }
}

extension GlassTerminalCapability {
    /// Starts following each driver's workers on this device (`TerminalWorkerFollower`): at launch, once.
    public func followAgentWorkers() {
        TerminalWorkerFollower.shared.start(self)
    }

    /// The terminal in `live` that every other one there was opened under, by its driver or its driver's driver: a
    /// window holding one lead and its workers. Nil for a single terminal, or for terminals that aren't all under one.
    static func lead(of live: [TerminalSession]) -> TerminalSession? {
        guard live.count > 1 else { return nil }
        var drivers: [UUID: UUID] = [:]
        for terminal in live {
            if let driver = terminal.driver(in: live) { drivers[terminal.id] = driver.id }
        }
        let leads = live.filter { drivers[$0.id] == nil }
        guard leads.count == 1, let lead = leads.first else { return nil }
        // Each one reaches the lead, in no more steps than there are terminals (a loop never does).
        for terminal in live {
            var at = terminal.id
            for _ in 0..<live.count where at != lead.id { at = drivers[at] ?? at }
            guard at == lead.id else { return nil }
        }
        return lead
    }
}

extension TerminalSession {
    /// The terminal in `sessions` on the session whose agent opened this one's (`tmuxDriver`): on the same tmux server,
    /// the same account on the same machine, whichever saved entry reached it.
    func driver(in sessions: [TerminalSession]) -> TerminalSession? {
        guard let lead = tmuxDriver else { return nil }
        return sessions.first { other in
            other !== self && other.server.host == server.host && other.server.port == server.port
                && other.server.username == server.username
                && other.tmuxSessionName.map { lead.names(name: $0, created: other.tmuxSessionCreated) } == true
        }
    }
}

extension GlassTerminalRuntime {
    /// Screenshots only (`--demo-open agent-tree`): the newest window's first three terminals as a driver and two of
    /// its workers, as their sessions would say; its fourth on its own.
    public func demoAgentTree() {
        let manager = sessionManager
        guard let workgroup = manager.workgroups.last else { return }
        let terminals = workgroup.sessionIDs.compactMap { manager.session(for: $0) }
        let lead = TerminalTmux.Lead(name: "glass-1", created: 1_790_000_000)
        for (index, terminal) in terminals.enumerated() {
            terminal.tmuxSessionName = "glass-\(index + 1)"
            terminal.tmuxSessionCreated = 1_790_000_000 + index
            terminal.tmuxDriver = (1...2).contains(index) ? lead : nil
        }
    }
}
