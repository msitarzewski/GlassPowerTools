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
import Observation
import os
import GlassShell

@MainActor @Observable
final class TerminalWorkerFollower {
    static let shared = TerminalWorkerFollower()

    /// How often the machines are asked.
    @ObservationIgnored var interval: Duration = .seconds(8)
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Per driver (its machine, name and when it was made), the workers already brought here or seen here.
    @ObservationIgnored private(set) var known: [String: Set<String>] = [:]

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

    /// One look at every machine with a session open here: each driver's workers, then each window's sessions
    /// (`TerminalWindowFollowing`), from one listing a machine.
    func pass(_ capability: GlassTerminalCapability) async {
        let held = Self.held(capability.runtime)
        let windows = windowsFollowed(capability)
        let machinesHere = Set(held.map(\.machine)).union(windows?.flatMap { $0.tabs.map(\.session.machine) } ?? [])
        guard !machinesHere.isEmpty else { return }
        var machines: [UUID?: TerminalWindowFollowing.Machine] = [:]
        var workers: [UUID: [TerminalFollowedSession]] = [:]
        for machine in machinesHere {
            guard let answer = await listing(of: machine, capability) else { continue }
            machines[machine] = answer
            if let machine { noteCoordination(on: machine, answer) }
            let bringing = apply(answer.sessions, to: held.filter { $0.machine == machine }, machine: machine)
            for (window, found) in bringing {
                // Following may be bringing it already (a tab still opening isn't held yet).
                let targets = found.filter { target in
                    let session = TerminalFollowedSession(machine: target.serverID, name: target.name)
                    return !windowState.adding.values.contains { $0[session] != nil }
                        && !launching.values.contains { $0.contains(session) }
                }
                guard !targets.isEmpty else { continue }
                Logger.ssh.info("Bringing \(targets.count, privacy: .public) workers to the window showing their driver")
                capability.runtime.enqueue(.addTmuxSessions(targets, toWindow: window))
                workers[window, default: []] += targets.map { TerminalFollowedSession(machine: $0.serverID, name: $0.name) }
            }
        }
        guard let windows else { return }
        await follow(windows: windows, machines: machines, bringing: workers, resting: windowsResting(capability),
                     capability)
    }

    // MARK: Allow Coordination from here (D124, 2026-12-19)

    /// Saved servers whose own Glass Power Tools runs there (a Mac's), as the last pass found them, each with the run of
    /// the app that answered (`TerminalCoordinationGrant.run`): a terminal here on one can be allowed from here.
    private(set) var glassApps: [UUID: String] = [:]
    /// On each, the sessions whose tab there is allowed to coordinate, as its app keeps on them.
    private(set) var coordinating: [UUID: Set<String>] = [:]
    /// Asked from here and not answered yet: the switch shows what was asked meanwhile, and takes no other.
    private(set) var askedCoordination: [TerminalFollowedSession: Bool] = [:]

    func noteCoordination(on machine: UUID, _ answer: TerminalWindowFollowing.Machine) {
        if glassApps[machine] != answer.appRun { glassApps[machine] = answer.appRun }
        let allowed = Set(answer.sessions.filter(\.coordinates).map(\.name))
        if coordinating[machine] ?? [] != allowed { coordinating[machine] = allowed.isEmpty ? nil : allowed }
    }

    /// A request for `session` is on its way: the switch waits for its answer before taking another.
    func isAsking(_ session: TerminalFollowedSession) -> Bool { askedCoordination[session] != nil }

    /// Whether the tab on `session` is allowed to coordinate on its Mac: what was asked from here, until answered; else
    /// what the Mac last said.
    func allowsCoordination(_ session: TerminalFollowedSession) -> Bool {
        if let asked = askedCoordination[session] { return asked }
        return session.machine.map { coordinating[$0]?.contains(session.name) == true } ?? false
    }

    /// Asking from here: the switch shows `allow` until the Mac answers.
    func beginAsking(_ allow: Bool, for session: TerminalFollowedSession) {
        askedCoordination[session] = allow
    }

    /// The Mac answered. Done, what was asked stands, as the Mac has written it on the session for the next pass to
    /// read; refused, the switch goes back to what the Mac said before.
    func finishAsking(for session: TerminalFollowedSession, done: Bool) {
        guard let asked = askedCoordination.removeValue(forKey: session), done, let machine = session.machine else { return }
        var allowed = coordinating[machine] ?? []
        if asked { allowed.insert(session.name) } else { allowed.remove(session.name) }
        coordinating[machine] = allowed.isEmpty ? nil : allowed
    }

    /// What a machine runs, over a terminal already connected to it (never a new connection for this); this Mac's own
    /// tmux for nil. Nil when it can't be asked or didn't answer.
    private func listing(of machine: UUID?, _ capability: GlassTerminalCapability) async -> TerminalWindowFollowing.Machine? {
        guard let machine else {
            #if os(macOS)
            return await capability.localTmuxListing().map { TerminalWindowFollowing.Machine(sessions: $0, keepsItsOwn: true) }
            #else
            return nil
            #endif
        }
        let manager = capability.runtime.sessionManager
        guard let server = manager.serverManager.server(for: machine),
              manager.sessions.contains(where: { $0.server.id == machine && $0.purpose == .terminal && $0.state == .connected }),
              case .sessions(let sessions, let app) = await capability.tmuxListing(on: server) else { return nil }
        let running = app?.isRunning == true ? app : nil
        return TerminalWindowFollowing.Machine(sessions: sessions, keepsItsOwn: running != nil,
                                               appRun: running.map { TerminalCoordinationGrant.run(device: $0.device, pid: $0.pid) })
    }

    // MARK: Windows that follow each other (D113 phase 2, 2026-12-02)

    /// What following remembers between passes.
    @ObservationIgnored private(set) var windowState = TerminalWindowFollowing.State()
    /// Sessions following is opening in a window here and still connecting (iPad, Vision Pro): being brought in until
    /// they are, however long the connection takes.
    @ObservationIgnored private var launching: [UUID: Set<TerminalFollowedSession>] = [:]
    /// The window each window here is (observed: the shared layout publishes it, `GlassLayoutWindow.sharedID`).
    private(set) var sharedWindows: [UUID: UUID] = [:]

    /// The window `id` here is in the shared layout: the one its sessions are kept as on their machines.
    func sharedWindow(of id: UUID) -> UUID? { sharedWindows[id] }

    /// Following may look and act: the setting is on, the last run's windows are all back (one still to come would
    /// read as closed), and the Mac isn't quitting (its windows closing then are not closed).
    var mayFollow: Bool {
        guard GlassShellModel.sharesLayout else { return false }
        #if os(macOS)
        return MacWorkspacePreviewRegistry.shared.layoutReady && !MacWindowsToReopen.shared.isQuitting
        #else
        return TerminalWorkgroupsToReopen.shared.hasSettled
        #endif
    }

    /// This device's windows and sets with their terminals in tmux; nil while following may not look (`mayFollow`). On
    /// Vision Pro a window closed by hand isn't one, though its workgroup stays for Active.
    func windowsFollowed(_ capability: GlassTerminalCapability) -> [TerminalWindowFollowing.Window]? {
        guard mayFollow else { return nil }
        #if os(macOS)
        let registry = MacWorkspacePreviewRegistry.shared
        return registry.shownWindows.map { shown in
            let controller = shown.controller
            return TerminalWindowFollowing.Window(id: controller.windowID,
                                                  tabs: controller.tabs.flatMap(\.followedTabs).map(\.tab),
                                                  givenName: controller.followingName)
        }
        #else
        let manager = capability.runtime.sessionManager
        #if os(visionOS)
        let workgroups = manager.workgroups.filter { !TerminalWorkgroupsToReopen.shared.closedByHand.contains($0.id) }
        #else
        let workgroups = manager.workgroups
        #endif
        return workgroups.map { workgroup in
            TerminalWindowFollowing.Window(id: workgroup.id,
                                           tabs: Self.followedTerminals(of: workgroup, manager).map(\.tab),
                                           givenName: workgroup.givenName)
        }
        #endif
    }

    /// Windows here not followed for now, kept as they were for when they are again: on Vision Pro a window closed by
    /// hand, its terminals running on.
    func windowsResting(_ capability: GlassTerminalCapability) -> Set<UUID> {
        #if os(visionOS)
        let closed = TerminalWorkgroupsToReopen.shared.closedByHand
        return Set(capability.runtime.sessionManager.workgroups.map(\.id).filter { closed.contains($0) })
        #else
        return []
        #endif
    }

    #if !os(macOS)
    /// A workgroup's terminals in tmux, in its order, each as following knows it.
    static func followedTerminals(of workgroup: TerminalWorkgroup, _ manager: SessionManager)
        -> [(tab: TerminalWindowFollowing.Tab, terminal: TerminalSession)] {
        workgroup.sessionIDs.compactMap { manager.session(for: $0) }.compactMap { terminal in
            guard terminal.purpose == .terminal, let name = terminal.tmuxSessionName else { return nil }
            return (TerminalWindowFollowing.Tab(TerminalFollowedSession(machine: terminal.server.id, name: name),
                                                created: terminal.tmuxSessionCreated), terminal)
        }
    }
    #endif

    /// One pass of following: written to the machines, then done here. `bringing`: an agent's workers this pass is
    /// bringing into the window showing their driver, already on their way (never brought twice). `resting`: windows
    /// kept as they were (`windowsResting`).
    func follow(windows: [TerminalWindowFollowing.Window], machines: [UUID?: TerminalWindowFollowing.Machine],
                bringing: [UUID: [TerminalFollowedSession]] = [:], resting: Set<UUID> = [],
                _ capability: GlassTerminalCapability, now: Date = .now) async {
        var previous = windowState
        for (window, sessions) in bringing {
            for session in sessions where previous.adding[window]?[session] == nil {
                previous.adding[window, default: [:]][session] = now
            }
        }
        // Still connecting: being brought in afresh, so a slow connection isn't taken for a tab opened here.
        for (window, sessions) in launching {
            for session in sessions { previous.adding[window, default: [:]][session] = now }
        }
        let plan = TerminalWindowFollowing.plan(windows: windows, machines: machines, state: previous, now: now,
                                                resting: resting)
        var failed = Set<UUID?>()
        for (machine, keeps) in plan.keepsByMachine {
            if await !keep(keeps, on: machine, capability) { failed.insert(machine) }
        }
        windowState = plan.settled(after: failed, previous: previous)
        if sharedWindows != plan.shared { sharedWindows = plan.shared }
        if !plan.keeps.isEmpty {
            Logger.ssh.info("Windows: kept \(plan.keeps.count, privacy: .public) session(s) on their machines, \(failed.count, privacy: .public) machine(s) refused")
        }
        // What the machines changed, done here quietly: what was just written is already so here.
        // Looked at again after the writes: quitting, or the setting turned off, since the pass began.
        guard mayFollow else { return }
        if !plan.close.isEmpty || !plan.add.isEmpty || !plan.order.isEmpty || !plan.rename.isEmpty {
            Logger.ssh.info("Windows: following \(plan.close.values.joined().count, privacy: .public) closed, \(plan.add.values.joined().count, privacy: .public) added, \(plan.order.count, privacy: .public) reordered, \(plan.rename.count, privacy: .public) renamed")
        }
        // When each session brought in was made, so its tab only joins it.
        var made: [TerminalFollowedSession: Int] = [:]
        for session in plan.add.values.joined() {
            if let created = machines[session.machine]?.sessions.first(where: { $0.name == session.name })?.created {
                made[session] = created
            }
        }
        doHere(plan, made: made, capability)
    }

    /// Does here what another device did, without bringing a window forward or changing the tab shown: tabs closed
    /// (their sessions run on), tabs put in the machines' order, the window renamed, tabs brought in.
    private func doHere(_ plan: TerminalWindowFollowing.Plan, made: [TerminalFollowedSession: Int],
                        _ capability: GlassTerminalCapability) {
        let manager = capability.runtime.sessionManager
        if !plan.extras.isEmpty {
            Logger.ssh.notice("Windows: \(plan.extras.values.joined().count, privacy: .public) session(s) shown in two tabs of one window; the copies close")
        }
        #if os(macOS)
        let registry = MacWorkspacePreviewRegistry.shared
        // A second tab on a session an earlier tab of the window shows: closed, its session running on.
        for (windowID, sessions) in plan.extras {
            guard let controller = registry.shownController(windowID: windowID),
                  let following = registry.following(windowID: windowID) else { continue }
            let panes = controller.tabs.flatMap { tab in tab.followedTabs.map { (tab: tab, followed: $0) } }
            var closingTabs = Set<UUID>()
            for copy in TerminalWindowFollowing.extraCopies(panes, of: sessions, key: { $0.followed.tab }) {
                // A split tab loses that pane; a tab left with none closes.
                if (copy.tab.state.root?.paneIDs.count ?? 0) <= 1 {
                    closingTabs.insert(copy.tab.workspaceID)
                } else {
                    copy.tab.removePane(copy.followed.paneID, sessionManager: manager)
                }
            }
            if !closingTabs.isEmpty { following.close(closingTabs) }
        }
        for (windowID, sessions) in plan.close {
            guard let controller = registry.shownController(windowID: windowID),
                  let following = registry.following(windowID: windowID) else { continue }
            let closing = Set(sessions)
            var closingTabs = Set<UUID>()
            for tab in controller.tabs {
                let leaving = tab.followedTabs.filter { closing.contains($0.tab.session) }
                guard !leaving.isEmpty else { continue }
                // A split tab loses those panes; a tab left with none closes.
                if leaving.count >= (tab.state.root?.paneIDs.count ?? 0) {
                    closingTabs.insert(tab.workspaceID)
                } else {
                    for pane in leaving { tab.removePane(pane.paneID, sessionManager: manager) }
                }
            }
            if !closingTabs.isEmpty { following.close(closingTabs) }
        }
        for (windowID, order) in plan.order {
            guard let controller = registry.shownController(windowID: windowID) else { continue }
            let arranged = TerminalWindowFollowing.arranged(controller.tabs, key: { $0.followedTabs.first?.tab.session },
                                                            order: order)
            controller.arrangeTabs(arranged.map(\.workspaceID))
        }
        // Named by following from the first time it follows: its name no longer comes from its tabs.
        for windowID in plan.shared.keys {
            guard let controller = registry.shownController(windowID: windowID) else { continue }
            if let name = plan.rename[windowID] {
                controller.followName(name)
            } else if !controller.followsName {
                controller.followName(controller.followingName)
            }
        }
        #else
        // A second terminal on a session an earlier one of the window shows: closed, its session running on.
        for (windowID, sessions) in plan.extras {
            guard let workgroup = manager.workgroup(for: windowID) else { continue }
            for copy in TerminalWindowFollowing.extraCopies(Self.followedTerminals(of: workgroup, manager), of: sessions,
                                                            key: { $0.tab }) {
                manager.closeSession(copy.terminal.id, inWorkgroup: windowID)
            }
        }
        for (windowID, sessions) in plan.close {
            guard let workgroup = manager.workgroup(for: windowID) else { continue }
            let closing = Set(sessions)
            for (tab, terminal) in Self.followedTerminals(of: workgroup, manager) where closing.contains(tab.session) {
                manager.closeSession(terminal.id, inWorkgroup: windowID)
            }
        }
        for (windowID, order) in plan.order {
            guard let workgroup = manager.workgroup(for: windowID) else { continue }
            let keys = Dictionary(Self.followedTerminals(of: workgroup, manager).map { ($0.terminal.id, $0.tab.session) },
                                  uniquingKeysWith: { first, _ in first })
            let arranged = TerminalWindowFollowing.arranged(workgroup.sessionIDs, key: { keys[$0] }, order: order)
            guard arranged != workgroup.sessionIDs else { continue }
            for (index, id) in arranged.enumerated() { manager.moveSession(id, inWorkgroup: windowID, to: index) }
        }
        for (windowID, name) in plan.rename {
            manager.renameWorkgroup(windowID, to: name)
        }
        #endif
        for (windowID, sessions) in plan.add { addHere(sessions, to: windowID, made: made, capability) }
    }

    /// Brings sessions into a window here quietly: not brought forward, the tab shown stays shown, nothing asked (a host
    /// key not trusted yet isn't asked about), what didn't open logged. Not through the app's requests, which only a
    /// focused Connections page takes. One already in the window isn't brought again. Each only joins its session as
    /// `made` then: one that ended before its tab is shown isn't made again.
    private func addHere(_ sessions: [TerminalFollowedSession], to windowID: UUID, made: [TerminalFollowedSession: Int],
                         _ capability: GlassTerminalCapability) {
        let manager = capability.runtime.sessionManager
        let servers = manager.serverManager.servers
        func notOpened(_ failures: [String]) {
            guard !failures.isEmpty else { return }
            Logger.ssh.notice("Following another device, \(failures.count, privacy: .public) tab(s) didn't open: \(failures.joined(separator: " "), privacy: .public)")
        }
        #if os(macOS)
        let registry = MacWorkspacePreviewRegistry.shared
        guard let window = registry.tabAdder(windowID: windowID), let following = registry.following(windowID: windowID),
              let controller = registry.shownController(windowID: windowID) else { return }
        let shown = Set(controller.tabs.flatMap(\.followedTabs).map(\.tab.session))
        let targets = sessions.filter { !shown.contains($0) }
            .map { TerminalTmuxTarget(serverID: $0.machine, name: $0.name, created: made[$0]) }
        guard !targets.isEmpty else { return }
        let plan = TerminalOpenTogether.plan(targets, servers: servers, room: window.room)
        var failures = plan.notOpened
        for (target, tab) in zip(plan.opening, TerminalOpenTogether.macLaunchRequests(for: plan.opening).flatMap(\.tabs))
            where !following.add(tab) {
            failures.append("\(target.name) didn't open: the window has no room for another tab.")
        }
        notOpened(failures)
        #else
        guard let workgroup = manager.workgroup(for: windowID), TerminalWorkgroupOpening.isOpen(windowID, in: manager) else { return }
        let shown = Set(Self.followedTerminals(of: workgroup, manager).map(\.tab.session))
        let opening = sessions.filter { !shown.contains($0) }
        let targets = opening.map { TerminalTmuxTarget(serverID: $0.machine, name: $0.name) }
        guard !targets.isEmpty else { return }
        let plan = TerminalOpenTogether.plan(targets, servers: servers,
                                             room: LayoutPreset.maximumSessionCount - workgroup.sessionIDs.count)
        guard let preset = TerminalOpenTogether.workgroup(for: plan.opening, servers: servers) else {
            notOpened(plan.notOpened)
            return
        }
        let restoration = LayoutRestorationPlan(preset: preset, availableServers: servers, substitutions: nil)
        let settings = capability.runtime.settingsManager
        Task { @MainActor in
            var failures = plan.notOpened + restoration.failures
            #if os(iOS)
            if VisionTerminalWorkgroupView.usesCompactPhoneNavigation {
                // The phone: slots, each connected when shown (W4b); making them shows the first, so the one shown
                // before is shown again.
                let shownBefore = manager.workgroup(for: windowID)?.selectedSessionID
                failures += TerminalWorkgroupOpening.makeSlots(for: restoration, workgroupID: windowID,
                                                              sessionManager: manager, settingsManager: settings,
                                                              made: made)
                if let shownBefore { manager.selectSession(shownBefore, inWorkgroup: windowID) }
                notOpened(failures)
                return
            }
            #endif
            launching[windowID, default: []].formUnion(opening)
            failures += await TerminalWorkgroupOpening.launch(restoration, into: windowID, sessionManager: manager,
                                                              settingsManager: settings, asksAboutHostKeys: false,
                                                              selects: false, made: made).failures
            for session in opening { launching[windowID]?.remove(session) }
            if launching[windowID]?.isEmpty == true { launching[windowID] = nil }
            notOpened(failures)
        }
        #endif
    }

    /// Keeps sessions' windows on their machine; true when it took them all.
    private func keep(_ keeps: [TerminalTmux.WindowKeep], on machine: UUID?, _ capability: GlassTerminalCapability) async -> Bool {
        guard let machine else {
            #if os(macOS)
            let server = MacLocalTmux.server
            guard let tmux = server.executablePath() else { return false }
            return await Task.detached(priority: .utility) { server.keepWindows(keeps, tmux) }.value
            #else
            return false
            #endif
        }
        let manager = capability.runtime.sessionManager
        guard let command = TerminalTmux.windowCommand(keeps),
              let terminal = manager.sessions.first(where: { $0.server.id == machine && $0.purpose == .terminal && $0.state == .connected })
        else { return false }
        let output = try? await terminal.runTmuxCommand(command)
        return output?.contains(TerminalTmux.windowKeptMarker) == true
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
                    // One not started yet as its intent says: a tab following brought in behind is held already.
                    let terminal = tab.sessionsByPaneID[paneID]
                    let intent = tab.state.root?.pane(id: paneID)?.intent
                    guard intent?.withoutTmux != true, let machine = terminal?.server.id ?? intent?.serverID,
                          let name = terminal?.tmuxSessionName ?? intent?.sshTmuxSession else { return nil }
                    return Held(machine: machine, name: name,
                                created: terminal?.tmuxSessionCreated ?? intent?.sshTmuxSessionCreated,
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

#if os(macOS)
extension MacWorkspaceController {
    /// This tab's panes in tmux, in its order, each as following knows it (`TerminalWindowFollowing`): a local pane's
    /// session on this Mac, an SSH pane's on its machine; one not started yet as its intent says, so a pane still
    /// connecting isn't taken as closed.
    var followedTabs: [(tab: TerminalWindowFollowing.Tab, paneID: UUID)] {
        guard let root = state.root else { return [] }
        return root.paneIDs.compactMap { paneID in
            guard let pane = root.pane(id: paneID), !pane.intent.withoutTmux else { return nil }
            switch pane.intent.kind {
            case .local:
                guard let name = localTmuxSession(for: paneID) else { return nil }
                return (TerminalWindowFollowing.Tab(TerminalFollowedSession(machine: nil, name: name),
                                                    created: pane.intent.localTmuxSessionCreated), paneID)
            case .ssh:
                let terminal = sessionsByPaneID[paneID]
                guard let machine = terminal?.server.id ?? pane.intent.serverID,
                      let name = terminal?.tmuxSessionName ?? pane.intent.sshTmuxSession else { return nil }
                return (TerminalWindowFollowing.Tab(TerminalFollowedSession(machine: machine, name: name),
                                                    created: terminal?.tmuxSessionCreated ?? pane.intent.sshTmuxSessionCreated),
                        paneID)
            }
        }
    }
}
#endif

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
