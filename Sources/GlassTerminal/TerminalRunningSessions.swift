//
//  TerminalRunningSessions.swift
//  Glass Power Tools — GlassTerminal
//
//  D44: what Active lists under a machine as running there — the tmux sessions on servers with
//  Keep Sessions Running with tmux on, less the ones this device is already showing.
//
//  A host is asked over a terminal already connected to it when there is one, and otherwise over
//  a short `probe` connection: no shell, no window, never listed. A probe never asks for anything
//  — a server whose password is not saved, or whose host key is not trusted yet, is skipped
//  rather than putting a prompt in front of someone who only opened Active. Active says why
//  (W6): a machine skipped in silence looked like one with nothing running.
//
//  W6 (2026-10-08): a session is named as the tab showing it is (`TerminalSessionNaming`), and
//  this Mac's own sessions are listed once. The owner's Mac is also in the library as an SSH host
//  with tmux on; its fourteen running tabs were listed under that host as "Terminal 1"…"Terminal
//  14", "Open elsewhere", and This Mac listed nothing because a tab here showed each one.
//
//  W11 (2026-10-09): a session's line says the repository and branch it is in — for this Mac's
//  own sessions read from the folder, for a host's from what the tab showing it kept there.
//
//  2026-10-24, the owner, on the iPhone: a tab whose connection dropped stopped counting as
//  showing its session, so the session was listed again below it, "Open elsewhere", and Open there
//  made a second tab on it. A dropped tab still holds its session — reconnecting attaches to it
//  again — so its row stands for the session and says what the machine said of it, and the
//  session's own row comes back the moment the tab is detached.
//

import Foundation
import os
import GlassConnectionKit
import GlassShell
import GlassSSHTransport

/// What asking one host for its tmux sessions came to.
enum TerminalHostListing: Equatable {
    /// Its sessions, and the app a Mac keeps on it, when it is a Mac running one (`TerminalTmux.appFile`).
    case sessions([TerminalTmux.Session], app: TerminalTmux.App? = nil)
    /// Not listed, and why, in plain words.
    case skipped(String)
}

/// What a host's list said of a tmux session a terminal here holds while its connection is down.
enum TerminalTmuxWhileDown: Equatable {
    case running(TerminalTmux.Session)
    /// Not listed: reconnecting makes it again, empty.
    case ended
}

/// Why a host's sessions were not listed, in words for Active (W6). The raw error goes to the log.
enum TerminalListingSkip: LocalizedError, Equatable {
    case needsPassword
    case locked
    case keyUnavailable
    case identityUnconfirmed
    /// The machine didn't answer (2026-11-10: a laptop asleep in a bag).
    case notAnswering
    /// It is on a tailnet, and Tailscale is off on this device.
    case needsTailscale
    case connectionFailed
    /// Connected, and asked, but no answer came in time (2026-12-27: a tmux with no room left answers slowly or not at all).
    case slow
    case unreadable
    case noTmux

    /// What happened, and what to do about it.
    var explanation: String {
        switch self {
        case .needsPassword: "Signing in would need your password."
        case .locked: "Its saved password can't be read until this device is unlocked."
        case .keyUnavailable: "Its SSH key isn't on this device."
        case .identityUnconfirmed: "Connect once to confirm it's the right machine."
        case .notAnswering: "It didn't answer. It may be asleep, or off the network."
        case .needsTailscale: "It's on your tailnet, and Tailscale is off on this \(GlassTailscaleReach.deviceName). Turn it on, then check again."
        case .connectionFailed: "The connection failed. Connect to it to see why."
        case .slow: "It took too long to answer. Check again in a moment."
        case .unreadable: "Its tmux didn't list its sessions. It may have too many terminals open: close some there, then check again."
        case .noTmux: "tmux isn't installed there, so nothing keeps running."
        }
    }

    /// The line under the machine in Active.
    var reason: String {
        switch self {
        case .unreadable, .noTmux: explanation
        default: "Not checked: " + explanation.prefix(1).lowercased() + explanation.dropFirst()
        }
    }

    /// Ending a session over a probe that could not connect says the same.
    var errorDescription: String? { explanation }

    /// What stopped a probe, as a reason someone can act on.
    static func classify(_ error: Error) -> TerminalListingSkip {
        switch error {
        case let skip as TerminalListingSkip: skip
        case SessionOpenError.missingPassword: .needsPassword
        case SessionOpenError.credentialUnavailable: .locked
        case SessionOpenError.sshKeyNotFound, SessionOpenError.invalidSSHKey, SessionOpenError.unsupportedAgent: .keyUnavailable
        case _ where SSHTransportError.isCommandTimeout(error): .slow
        default: .connectionFailed
        }
    }
}

extension GlassTerminalCapability {
    public func runningSessions() async -> [GlassRunningSession] {
        await runningReport().sessions
    }

    public func runningReport() async -> GlassRunningReport {
        #if os(macOS)
        let local = await localTmuxListing()
        #else
        let local: [TerminalTmux.Session]? = nil
        #endif
        // This Mac's own machine (D86) isn't asked over SSH: its sessions are the local ones.
        let servers = runtime.sessionManager.serverManager.servers.filter(\.keepsSessionsInTmux)
            .filter { runtime.isThisMacServer?($0.id) != true }
        // Every host asked at once; each task is on the main actor and waits on the network.
        let asks = servers.map { server in (server, Task { await self.tmuxListing(on: server) }) }
        var hosts: [(server: ServerConfiguration, listing: TerminalHostListing)] = []
        for (server, ask) in asks { hosts.append((server, await ask.value)) }
        return runningReport(local: local, hosts: hosts)
    }

    /// Active's rows from what each machine said. A host whose sessions come from this Mac's own
    /// tmux server is this Mac, in the library as an SSH host: its sessions are This Mac's, listed
    /// there once, where Open attaches without SSH and a tab here showing one is found.
    /// - Parameter local: this Mac's sessions; nil where there is no local tmux, or it did not read.
    /// - Parameter closingEnded: whether a terminal that is down closes once its machine's listing says its session has
    ///   ended (`closesEndedTerminals`).
    func runningReport(local: [TerminalTmux.Session]?,
                       hosts: [(server: ServerConfiguration, listing: TerminalHostListing)],
                       closingEnded: Bool = GlassTerminalCapability.closesEndedTerminals) -> GlassRunningReport {
        let manager = runtime.sessionManager
        let thisMac = Set((local ?? []).compactMap(\.server))
        var report = GlassRunningReport()
        var ended: [TerminalSession] = []
        // Sessions an SSH terminal here shows on a host that is this Mac: an open row already.
        var shownOverSSH: Set<String> = []
        // On this Mac, its own sessions as its machine's answer, under the local shell's service (2026-12-02).
        if let local {
            report.answered.append(Self.answer(local, from: Self.localShellEndpointID, app: nil))
        }
        for (server, listing) in hosts {
            let sessions: [TerminalTmux.Session]
            switch listing {
            case .skipped(let reason):
                report.unchecked.append(GlassUncheckedMachine(endpointID: EndpointID(rawValue: server.id), reason: reason))
                // Not listed now: what an earlier listing said of a down terminal's session — "Detached", "Open
                // elsewhere" — is no longer known, and read as if it could be reattached (the owner, 2026-11-10).
                for terminal in manager.sessions where terminal.server.id == server.id && terminal.isDown {
                    terminal.tmuxWhileDown = nil
                }
                continue
            case .sessions(let listed, let app):
                sessions = listed
                // Every session there, those shown here too, and the app a Mac keeps there: what Active confirms the
                // other devices' windows by (2026-12-02).
                report.answered.append(Self.answer(listed, from: EndpointID(rawValue: server.id), app: app))
            }
            let here = manager.sessions.filter {
                $0.server.id == server.id && $0.purpose == .terminal && $0.tmuxSessionName != nil
            }
            // Shown here already: a live terminal on this device attached to it.
            let shownHere = Set(here.filter { !$0.isDown }.compactMap(\.tmuxSessionName))
            // Held here by a terminal that is down, whose row says what is known of it: listed,
            // though not shown while that terminal is open (`isHeldHere`).
            let byName = Dictionary(sessions.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            var endedHere: [TerminalSession] = []
            defer {
                // Closing them: Active says so, and why (2026-11-19).
                if closingEnded, !endedHere.isEmpty {
                    manager.noteTerminalsClosed(endedHere.count, on: server, TerminalTmux.whyEnded(
                        created: endedHere.compactMap(\.tmuxSessionCreated).max(), listed: sessions))
                }
            }
            for terminal in here where terminal.isDown {
                guard let name = terminal.tmuxSessionName else { continue }
                // Its own session, not a later one by its name (2026-11-19): after a restart the Mac's new tabs took
                // the lowest free names, the ones the iPhone's terminals had, and those terminals stayed, named as before.
                let own = byName[name].flatMap { $0.isSession(name, created: terminal.tmuxSessionCreated) ? $0 : nil }
                terminal.tmuxWhileDown = own.map(TerminalTmuxWhileDown.running) ?? .ended
                // Not one that claims its session: a saved Workgroup's, not yet connected, makes it when it does and
                // runs its startup command there; on iPhone and iPad, only the one shown has.
                if own == nil, !terminal.tmuxClaimsGivenName {
                    ended.append(terminal)
                    endedHere.append(terminal)
                }
                // A bell kept on its session (2026-11-15): rung while this device was put away, or shown nowhere yet.
                if own?.bell == true { terminal.sessionKeepsBell() }
            }
            if let theirs = sessions.first?.server, thisMac.contains(theirs) {
                shownOverSSH.formUnion(shownHere)
                continue
            }
            // Known to be this Mac (D86), whatever tmux server answered: its sessions are the local ones.
            if runtime.isThisMacServer?(server.id) == true {
                shownOverSSH.formUnion(shownHere)
                continue
            }
            // Workers under their drivers (agent tabs, 2026-11-28); those shown here aren't rows.
            report.sessions += Self.arranged(sessions, shown: shownHere, shownAreRows: false)
                .map { runningSession($0, on: server) }
        }
        #if os(macOS)
        // This Mac's: the ones a tab here shows are rows too, Open going to the tab.
        let listable = MacLocalTmux.listable(local ?? [])
            .filter { MacLocalTmux.shownCount($0.name) > 0 || !shownOverSSH.contains($0.name) }
        let localRows = Self.arranged(listable, shown: Set(listable.filter { MacLocalTmux.shownCount($0.name) > 0 }.map(\.name)),
                                      shownAreRows: true)
            .map(localRunningSession)
        report.sessions = localRows + report.sessions
        #else
        _ = shownOverSSH  // No local sessions here: nothing for it to leave out.
        #endif
        if closingEnded {
            for terminal in ended { manager.removeSessionFromWorkgroup(terminal) }
        }
        // Closed here, and closed by themselves as they found their sessions gone: said under each machine.
        for (serverID, closed) in manager.takeTerminalsClosed() {
            let machine = manager.serverManager.server(for: serverID)?.name ?? closed.machine
            report.closed.append(GlassClosedTerminals(endpointID: EndpointID(rawValue: serverID), count: closed.count,
                                                      reason: closed.reason.sentence(machine: machine)))
        }
        return report
    }

    /// Off the Mac, a terminal whose tmux session has ended closes, and a window left with none goes with it, as a Mac's
    /// tab kept in tmux closes once its session has ended (`MacLocalTerminalExitPolicy`). Only on the machine's word:
    /// a machine not asked, or not answering, closes nothing. Reconnecting one would only make its session again, empty.
    /// The owner, 2026-11-16, of the iPhone's Active after every tmux session on his Mac had ended, ~30 rows of
    /// "Terminal on …" each saying "its tmux session has ended": "this is less than useful"; asked, he chose closing.
    nonisolated static var closesEndedTerminals: Bool {
        #if os(macOS)
        false
        #else
        true
        #endif
    }

    /// A machine's answer as Active confirms windows by it (2026-12-02).
    nonisolated static func answer(_ sessions: [TerminalTmux.Session], from endpointID: EndpointID,
                                   app: TerminalTmux.App?) -> GlassMachineAnswer {
        GlassMachineAnswer(endpointID: endpointID,
                           sessions: sessions.map { GlassMachineAnswer.Session(name: $0.name, created: $0.created) },
                           app: app.map { GlassAppPresence(device: $0.device, windows: Set($0.windows),
                                                           isRunning: $0.isRunning) })
    }

    /// Glass's own first, by number, then the others by name.
    nonisolated static func listingOrder(_ a: TerminalTmux.Session, _ b: TerminalTmux.Session) -> Bool {
        (TerminalTmux.glassNumber(a.name) ?? .max, a.name) < (TerminalTmux.glassNumber(b.name) ?? .max, b.name)
    }

    /// A listed session's place in Active (agent tabs, 2026-11-28).
    nonisolated struct ListingRow {
        var session: TerminalTmux.Session
        /// The driver it is listed under; nil for a row of its own.
        var lead: TerminalTmux.Session?
        /// What opening it opens, in order: its driver, then the driver's workers not shown here; itself alone when it
        /// has no workers and no driver.
        var group: [TerminalTmux.Session]
    }

    /// Active's rows from one machine's listing: Glass's own sessions first, by number, each driver followed by its
    /// workers (`TerminalTmux.driverOption`). A worker whose driver is shown here isn't a row — the window showing its
    /// driver takes it — and one whose driver has ended is a row of its own, so nothing running is out of reach (the
    /// owner, 2026-11-28: "The workers shouldn't show up in the active list by themselves … Just once a lead is opened
    /// and attached").
    /// - Parameters:
    ///   - shown: the sessions this device shows.
    ///   - shownAreRows: whether those are rows too, as this Mac's own are (Open goes to the tab); else, as a host's
    ///     are, they aren't.
    nonisolated static func arranged(_ listed: [TerminalTmux.Session], shown: Set<String>,
                                     shownAreRows: Bool) -> [ListingRow] {
        func lead(of session: TerminalTmux.Session) -> TerminalTmux.Session? {
            guard let driver = session.driver else { return nil }
            return listed.first { $0.name != session.name && driver.names($0) && $0.driver == nil }
        }
        var workers: [String: [TerminalTmux.Session]] = [:]
        for session in listed.sorted(by: listingOrder) {
            if let lead = lead(of: session) { workers[lead.name, default: []].append(session) }
        }
        var rows: [ListingRow] = []
        for session in listed.sorted(by: listingOrder) where shownAreRows || !shown.contains(session.name) {
            // A worker whose driver runs: under its driver, or left to the window showing it.
            guard lead(of: session).map({ _ in true }) != true else { continue }
            let own = workers[session.name] ?? []
            let group = [session] + own.filter { !shown.contains($0.name) }
            rows.append(ListingRow(session: session, lead: nil, group: group))
            for worker in own where shownAreRows || !shown.contains(worker.name) {
                rows.append(ListingRow(session: worker, lead: session, group: group))
            }
        }
        return rows
    }

    #if os(macOS)
    /// D47: this Mac's own tmux sessions, or nil when it has no tmux or its answer did not read.
    /// Each with the repository its folder is in, read here (W11).
    func localTmuxListing() async -> [TerminalTmux.Session]? {
        let server = MacLocalTmux.server
        guard let tmux = server.executablePath() else { return nil }
        let output = await Task.detached(priority: .userInitiated) { server.listSessions(tmux) }.value
        guard let output, case .sessions(let sessions) = TerminalTmux.parse(output) else { return nil }
        let home = NSHomeDirectory()
        return await Task.detached(priority: .userInitiated) {
            MacLocalTmux.readingRepositories(sessions, home: home, read: server.readRepository)
        }.value
    }

    /// Goes to the tab showing a local session. Tests put a stand-in here.
    static var revealLocalTmuxSession: @MainActor (String) -> Bool = {
        MacWorkspacePreviewRegistry.shared.reveal(localTmuxSession: $0)
    }

    /// One of this Mac's sessions, under This Mac: the local tabs someone closed, sessions started
    /// anywhere else, and those a tab here shows, which Open brings forward (W6).
    private func localRunningSession(_ row: ListingRow) -> GlassRunningSession {
        var session = row.session
        // Named as the tabs name it, from this Mac's own home.
        session.home = NSHomeDirectory()
        let server = MacLocalTmux.server
        let runtime = self.runtime
        let shown = MacLocalTmux.shownCount(session.name)
        let name = session.name
        // Its driver and the driver's workers, none shown here: opened together, on this one (2026-11-28).
        let group = row.group.count > 1 && row.group.allSatisfy({ MacLocalTmux.shownCount($0.name) == 0 })
            ? row.group.map { TerminalTmuxTarget(serverID: nil, name: $0.name) } : []
        return GlassRunningSession(
            id: "terminal-tmux:local:\(name)",
            title: TerminalSessionNaming.steady(session.displayName),
            subtitle: Self.runningDetails(session, shownHere: shown, withPresence: false),
            symbolName: "terminal",
            endpointID: Self.localShellEndpointID,
            isAttachedElsewhere: session.attachedClients > shown,
            isOpenHere: shown > 0,
            open: {
                if shown > 0 {
                    // A second client would mirror the tab showing it.
                    if !Self.revealLocalTmuxSession(name) {
                        Logger.ssh.notice("No window here shows tmux session \(name, privacy: .public)")
                    }
                } else if !group.isEmpty {
                    runtime.enqueue(.openTmuxSessions(group, select: TerminalTmuxTarget(serverID: nil, name: name)))
                } else {
                    runtime.enqueue(.localTerminal(tmux: name))
                }
            },
            takeOver: {
                guard let tmux = server.executablePath() else { return }
                Task { @MainActor in
                    await Task.detached { server.detachClients(name, tmux) }.value
                    runtime.enqueue(.localTerminal(tmux: name))
                }
            },
            end: {
                guard let tmux = server.executablePath() else { return }
                await Task.detached { server.kill(name, tmux) }.value
            },
            attachment: Self.attachment(serverID: nil, name: name, created: session.created),
            bellRang: session.bell,
            icon: { TerminalTabMark.placed($0, listed: session) },
            lead: row.lead.map { "terminal-tmux:local:\($0.name)" },
            searchTerms: Self.searchWords(of: session),
            presence: Self.presence(session, shownHere: shown))
    }
    #endif

    /// A running session's second line: where it is — `repo · branch` in a repository (W11), else
    /// its folder — unless its name already says it, then whether it is open here, elsewhere or
    /// nowhere (unless `withPresence` is false: Active's row says that itself, beside its device icons), its windows,
    /// and when it was last used.
    static func runningDetails(_ tmux: TerminalTmux.Session, shownHere: Int = 0, withPresence: Bool = true) -> String {
        var details: [String] = []
        if let location = TerminalSessionNaming.location(directory: tmux.directory, home: tmux.home,
                                                         repository: tmux.repository),
           location != tmux.displayName {
            details.append(location)
        }
        if withPresence {
            if shownHere > 0 {
                details.append(tmux.attachedClients > shownHere ? "Open here and elsewhere" : "Open here")
            } else {
                details.append(tmux.attachedClients > 0 ? "Open elsewhere" : "Detached")
            }
        }
        if tmux.windows > 1 { details.append("\(tmux.windows) windows") }
        if let activity = tmux.lastActivity {
            details.append("used " + activity.formatted(.relative(presentation: .named)))
        }
        return details.joined(separator: " · ")
    }

    /// Whether it is open here, elsewhere or nowhere, for Active's row (`GlassRunningSession.presence`).
    static func presence(_ tmux: TerminalTmux.Session, shownHere: Int = 0) -> GlassRunningPresence {
        if shownHere > 0 { return tmux.attachedClients > shownHere ? .openHereAndElsewhere : .openHere }
        return tmux.attachedClients > 0 ? .openElsewhere : .detached
    }

    private func runningSession(_ row: ListingRow, on server: ServerConfiguration) -> GlassRunningSession {
        let runtime = self.runtime
        let manager = runtime.sessionManager
        let tmux = row.session
        let group = row.group.map { TerminalTmuxTarget(serverID: server.id, name: $0.name) }
        return GlassRunningSession(
            id: "terminal-tmux:\(server.id.uuidString):\(tmux.name)",
            title: TerminalSessionNaming.steady(tmux.displayName),
            subtitle: Self.runningDetails(tmux, withPresence: false),
            symbolName: "terminal",
            endpointID: EndpointID(rawValue: server.id),
            isAttachedElsewhere: tmux.attachedClients > 0,
            open: {
                // A driver opens with its workers, a worker with its driver and the others, on this one (2026-11-28).
                if group.count > 1 {
                    runtime.enqueue(.openTmuxSessions(group, select: TerminalTmuxTarget(serverID: server.id, name: tmux.name)))
                } else {
                    runtime.enqueue(.connect(serverID: server.id, purpose: .terminal, report: nil,
                                             tmux: TerminalTmuxAttachment(name: tmux.name, created: tmux.created)))
                }
            },
            takeOver: { runtime.enqueue(.connect(serverID: server.id, purpose: .terminal, report: nil,
                                                 tmux: TerminalTmuxAttachment(name: tmux.name, takeOver: true,
                                                                              created: tmux.created))) },
            end: { [weak self] in
                guard let self else { return }
                try await self.withTmuxSession(on: server) { _ = try await $0.runTmuxCommand(TerminalTmux.killCommand(name: tmux.name)) }
            },
            attachment: Self.attachment(serverID: server.id, name: tmux.name, created: tmux.created),
            isHeldHere: {
                // Held by a terminal here that had this session — not one that met an earlier session by its name.
                manager.sessions.contains { terminal in
                    terminal.server.id == server.id && terminal.purpose == .terminal
                        && terminal.tmuxSessionName.map { tmux.isSession($0, created: terminal.tmuxSessionCreated) } == true
                }
            },
            bellRang: tmux.bell,
            icon: { TerminalTabMark.placed($0, listed: tmux) },
            lead: row.lead.map { "terminal-tmux:\(server.id.uuidString):\($0.name)" },
            searchTerms: Self.searchWords(of: tmux),
            presence: Self.presence(tmux))
    }

    /// The host's tmux sessions, or why they were not listed: it could not be asked without a
    /// prompt, or its answer did not read.
    func tmuxListing(on server: ServerConfiguration) async -> TerminalHostListing {
        do {
            let output = try await withTmuxSession(on: server) { try await $0.runTmuxCommand(TerminalTmux.listCommand) }
            switch TerminalTmux.parse(output, requireComplete: Self.closesEndedTerminals) {
            case .sessions(let sessions): return .sessions(sessions, app: TerminalTmux.parseApp(output))
            case .failed:
                Logger.ssh.notice("tmux sessions on a saved server could not be read")
                return .skipped(TerminalListingSkip.unreadable.reason)
            case .unavailable:
                return .skipped(TerminalListingSkip.noTmux.reason)
            }
        } catch {
            Logger.ssh.notice("tmux sessions on a saved server not listed: \(error.localizedDescription, privacy: .public)")
            return .skipped(TerminalListingSkip.classify(error).reason)
        }
    }

    /// Runs `body` over a terminal already connected to `server`, or a probe opened for it. A probe
    /// that did not connect throws why: a host key to confirm, or the connection failing.
    private func withTmuxSession<T>(on server: ServerConfiguration,
                                    _ body: (TerminalSession) async throws -> T) async throws -> T {
        let manager = runtime.sessionManager
        if let live = manager.sessions.first(where: { $0.server.id == server.id && $0.purpose == .terminal && $0.state == .connected }) {
            return try await body(live)
        }
        let probe = try await manager.createAuthorizedSession(for: server, settingsManager: runtime.settingsManager,
                                                              purpose: .probe).session
        defer { manager.closeSession(probe) }
        guard probe.state == .connected else {
            if probe.pendingHostKeyChallenge != nil { throw TerminalListingSkip.identityUnconfirmed }
            switch probe.lastConnectFailure {
            case .notAnswering: throw TerminalListingSkip.notAnswering
            case .needsTailscale: throw TerminalListingSkip.needsTailscale
            case .other, .tmuxRefused, nil: throw TerminalListingSkip.connectionFailed
            }
        }
        return try await body(probe)
    }
}

#if DEBUG
extension GlassTerminalCapability {
    /// Screenshots only (`--demo-open active`): tmux sessions on the machine whose Terminal service
    /// is `endpointID`, as Active lists them — named and described as a real listing is — with
    /// nothing behind them: opening, taking over or ending one does nothing.
    public static func demoRunningSessions(
        on endpointID: EndpointID,
        _ sessions: [(name: String, given: String?, folder: String, repository: String?, branch: String?,
                      attached: Int, minutesAgo: Int, program: String?)]
    ) -> [GlassRunningSession] {
        sessions.map { demo in
            let home = "/home/ann"
            let tmux = TerminalTmux.Session(
                name: demo.name, attachedClients: demo.attached, windows: 1,
                lastActivity: Date().addingTimeInterval(-Double(demo.minutesAgo) * 60),
                givenName: demo.given, directory: home + "/" + demo.folder,
                command: demo.program.flatMap { $0.split(separator: " ").first.map(String.init) },
                programArguments: demo.program.flatMap(TerminalAgent.identifyingWords), home: home,
                repository: demo.repository.map { TerminalRepository(name: $0, branch: demo.branch, root: home + "/" + $0) })
            return GlassRunningSession(
                id: "terminal-tmux:\(endpointID.rawValue.uuidString):\(demo.name)",
                title: TerminalSessionNaming.steady(tmux.displayName), subtitle: runningDetails(tmux, withPresence: false),
                symbolName: "terminal",
                endpointID: endpointID, isAttachedElsewhere: demo.attached > 0,
                open: {}, takeOver: {}, end: {},
                attachment: attachment(serverID: endpointID.rawValue, name: demo.name),
                icon: { TerminalTabMark.placed($0, listed: tmux) }, searchTerms: searchWords(of: tmux),
                presence: presence(tmux))
        }
    }
}
#endif
