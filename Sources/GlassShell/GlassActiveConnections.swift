//
//  GlassActiveConnections.swift
//  Glass Power Tools — GlassShell
//
//  **Active**: the library's fourth category, and the ⚡ that takes you to it from anywhere.
//
//  The library already knew every machine; it only lacked which ones were live. So instead of a
//  switcher bolted onto every session's chrome (2026-09-21, morning), the live connections are a
//  row in the sidebar beside All, Favorites and Recent — grouped by machine, each machine a
//  disclosure over its live sessions, the way the Files list groups a folder over its files — and
//  every top toolbar in the app carries one control that means "take me there".
//
//  A row is a session, and choosing it **switches to** the open session rather than opening a
//  second one: on a Mac the window comes forward, on a phone the root swaps. That is what makes
//  the library the switcher instead of a list beside one.
//
//  W13 (owner, 2026-10-09, on the Vision Pro): "Multiselect from the 'Active' would be stellar …
//  I'd like to select multiple and open in a new window like the tab view." Sessions running on
//  the machines can be chosen together — ⌘-click and ⇧-click on a Mac, Select on the others — and
//  opened as one new window, a tab each, or ended together.
//

import SwiftUI
import GlassConnectionKit
import GlassConnectionUI
import GlassLayers
#if os(macOS)
import AppKit
#endif

/// "Take me to the live connections." Supplied to each capability's runtime by the composition
/// root, because the library is the shell's and a capability must not hold the shell.
public typealias GlassShowActiveConnections = @MainActor () -> Void

/// One machine's live sessions.
public struct GlassActiveMachine: Identifiable {
    /// The canonical host id, or a stand-in for sessions no machine in the library owns.
    public let id: String
    public let name: String
    public let sessions: [GlassOpenSession]
    /// Running on the machine (D44): detached, open on another device, or open here in a window
    /// the app lists nowhere else (W6).
    public var running: [GlassRunningSession] = []
    /// Why the machine's running sessions were not asked for, when they were not (W6).
    public var notChecked: String? = nil
    /// Terminals there that closed because their sessions had ended, and why, until dismissed (2026-11-19).
    public var closed: GlassClosedTerminals? = nil
    /// The machine's other names, as the library's search finds it by them: Active's search does too (2026-12-01).
    public var otherNames: [String] = []
    /// Every window and set holding sessions here, this device's and the others', each over its sessions
    /// (`GlassActiveLayout.groups`; the owner, 2026-12-02: "These are sessions (in a group: [window|set])").
    public var groups: [GlassActiveGroup] = []

    /// What its groups list, by id: listed there, not apart.
    var grouped: Set<String> { Set(groups.flatMap(\.listed)) }

    /// Open here and in no window or set: a database, a desktop, a file, a terminal no window lists.
    public var openApart: [GlassOpenSession] {
        let grouped = grouped
        return sessions.filter { !grouped.contains($0.id) }
    }

    /// Running on the machine and in no window or set: detached, or open where nothing shares its windows.
    public var runningApart: [GlassRunningSession] {
        let grouped = grouped
        return running.filter { !grouped.contains($0.id) }
    }
}

public extension GlassShellModel {
    static let activePanelID = "active"

    /// Every open session, grouped by the machine it is on, machines in library order and
    /// sessions in the order their capabilities gave them.
    ///
    /// Read in a view body: it walks `openSessions()`, which is answered from each capability's
    /// live state, so the sidebar count and the list follow what is actually open.
    func activeMachines() -> [GlassActiveMachine] {
        let open = registry.openSessions()
        var machines = machines(of: open)
        func machineIndex(owning endpoint: EndpointID) -> Int? {
            guard let owner = host(owningEndpoint: endpoint) else { return nil }
            let key = owner.id.rawValue.uuidString
            if let index = machines.firstIndex(where: { $0.id == key }) { return index }
            machines.append(GlassActiveMachine(id: key, name: owner.displayName, sessions: [], otherNames: owner.aliases))
            return machines.count - 1
        }
        let rows = listedRunningSessions
        for session in rows {
            guard let index = machineIndex(owning: session.endpointID) else { continue }
            machines[index].running.append(session)
        }
        // Every window and set holding sessions on each machine, this device's and the others' the machines confirm
        // (2026-12-02): a group each, with its device's icon, over its sessions.
        let groups = GlassActiveLayout.groups(
            here: registry.layoutSnapshot()?.windows ?? [], device: GlassActiveDevice.here(name: deviceName),
            elsewhere: layoutWindowsElsewhere(), answers: machineAnswers, rows: rows, open: open,
            running: runningSessions,
            machine: { endpoint in
                self.host(owningEndpoint: endpoint).map {
                    GlassActiveLayout.Machine(key: $0.id.rawValue.uuidString, name: $0.displayName, endpointID: endpoint)
                }
            },
            shellDetail: { self.layoutDetail(of: $0) },
            namesOnlyByDefault: { self.namesOnlyByDefault($0, endpoints: $1) })
        for index in machines.indices {
            machines[index].groups = groups[machines[index].id] ?? []
        }
        // A machine with nothing listed but a shell in another device's window, in library order.
        for host in hosts {
            let key = host.id.rawValue.uuidString
            guard let held = groups[key], !machines.contains(where: { $0.id == key }) else { continue }
            machines.append(GlassActiveMachine(id: key, name: host.displayName, sessions: [], otherNames: host.aliases,
                                               groups: held))
        }
        for unchecked in uncheckedMachines {
            guard let index = machineIndex(owning: unchecked.endpointID) else { continue }
            machines[index].notChecked = unchecked.reason + (machineLastAnswered[unchecked.endpointID].map {
                " " + Self.lastAnsweredSentence($0)
            } ?? "")
        }
        for closed in closedTerminals {
            guard let index = machineIndex(owning: closed.endpointID) else { continue }
            machines[index].closed = machines[index].closed.map { $0.adding(closed) } ?? closed
        }
        return machines
    }

    /// Terminals that closed because their sessions had ended, and why: kept from one check to the next, counted
    /// together per machine, until dismissed (`dismissClosed`).
    func noteClosed(_ closed: [GlassClosedTerminals]) {
        for note in closed {
            if let index = closedTerminals.firstIndex(where: { $0.endpointID == note.endpointID }) {
                closedTerminals[index] = closedTerminals[index].adding(note)
            } else {
                closedTerminals.append(note)
            }
        }
    }

    /// The note read: gone until more close there.
    func dismissClosed(_ endpointID: EndpointID) {
        closedTerminals.removeAll { $0.endpointID == endpointID }
    }

    /// The running sessions as Active lists them: less those something open here holds
    /// (`isHeldHere`), which is listed instead. Read in a view body, so a session comes back the
    /// moment what held it is closed.
    var listedRunningSessions: [GlassRunningSession] {
        runningSessions.filter { !$0.isHeldHere() }
    }

    /// What All Windows off the Mac shows: every open session, a window's tabs each on its own,
    /// grouped by the machine each is on — the Mac's tile per tab (the owner, 2026-10-14: "Grouped
    /// by machine, but show each tab as a card"). Nothing that only runs on a machine: that is
    /// Active's.
    func allWindowsMachines() -> [GlassActiveMachine] {
        machines(of: registry.openSessions().flatMap { $0.tabs.isEmpty ? [$0] : $0.tabs })
    }

    /// Sessions grouped by the machine they are on, machines in the order their first session came.
    private func machines(of sessions: [GlassOpenSession]) -> [GlassActiveMachine] {
        var order: [String] = []
        var grouped: [String: (name: String, otherNames: [String], sessions: [GlassOpenSession])] = [:]
        for session in sessions {
            let owner = session.endpointIDs.lazy.compactMap { self.host(owningEndpoint: $0) }.first
                ?? session.hostID.flatMap { self.host($0) }
            let key = owner?.id.rawValue.uuidString ?? "elsewhere"
            let name = owner?.displayName ?? "Elsewhere"
            if grouped[key] == nil { order.append(key); grouped[key] = (name, owner?.aliases ?? [], []) }
            grouped[key]?.sessions.append(session)
        }
        return order.map {
            GlassActiveMachine(id: $0, name: grouped[$0]!.name, sessions: grouped[$0]!.sessions,
                               otherNames: grouped[$0]!.otherNames)
        }
    }

    /// Opens a running session here, or takes it over. It leaves the list at once — it is about
    /// to be open on this device, where Active lists it as open — and the hosts are asked again
    /// once the attach has had time to land. Until 2026-10-03 the row stayed, "Detached", under
    /// the same terminal's open row until something else refreshed the list. A session already
    /// open here only comes forward, and stays listed (W6).
    func open(_ session: GlassRunningSession, takingOver: Bool = false) {
        guard !session.isOpenHere else { return session.open() }
        // A driver and its workers open together (agent tabs): all of them leave the list.
        let driver = session.lead ?? session.id
        runningSessions.removeAll { $0.id == session.id || (!takingOver && ($0.id == driver || $0.lead == driver)) }
        if takingOver { session.takeOver() } else { session.open() }
        Task {
            try? await Task.sleep(for: .seconds(3))
            await refreshRunningSessions()
        }
    }

    /// Asks every capability what is running on its hosts (D44). One pass at a time, and none
    /// before the library has loaded: a capability reads its saved machines from the catalog
    /// (`catalogDidLoad`), and asked earlier it knows none. The owner, on the Vision Pro
    /// (2026-10-09): the app relaunched with Active showing, Active asked first, and that empty
    /// answer stood until a manual refresh. The library asks once it has loaded.
    func refreshRunningSessions() async {
        guard isLoaded, !isCheckingRunningSessions else { return }
        #if DEBUG
        if demoHoldsRunningSessions { return }
        #endif
        isCheckingRunningSessions = true
        defer { isCheckingRunningSessions = false }
        let report = await registry.runningReport()
        #if DEBUG
        // The demo's sessions came while the machines were being asked: the library's first check began before them,
        // and its empty answer, from made-up addresses, emptied the Mac's Active picture (2026-12-06).
        if demoHoldsRunningSessions { return }
        #endif
        runningSessions = report.sessions
        uncheckedMachines = report.unchecked
        machineAnswers = report.answered
        for answer in report.answered { machineLastAnswered[answer.endpointID] = .now }
        noteClosed(report.closed)
        runningSessionsCheckedAt = .now
    }

    /// "Last answered at 10:42." under a machine that didn't answer this time: today by the time, earlier by the date too.
    static func lastAnsweredSentence(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let sameDay = calendar.isDate(date, inSameDayAs: now)
        return "Last answered \(sameDay ? "at" : "on") "
            + date.formatted(date: sameDay ? .omitted : .abbreviated, time: .shortened) + "."
    }

    /// Opens another device's window or set here: every session it holds that runs, together in one new window
    /// (2026-12-02). One running alone opens as it would from its row.
    @discardableResult
    internal func open(_ group: GlassActiveGroup) -> GlassOpenTogetherPlan {
        if group.opens.count == 1, let only = group.opens.first {
            open(only)
            return GlassOpenTogetherPlan([only])
        }
        return openTogether(group.opens)
    }

    /// Whether `name` says only the machines `endpoints` are on, and their services' kinds: "alpha", "Terminal on
    /// alpha", "Terminal", a service's own name where it is one of those, or several machines' names together. A window
    /// so named goes by its first session's name in Active (the owner, 2026-12-02).
    func namesOnlyByDefault(_ name: String, endpoints: [EndpointID]) -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return true }
        var defaults: [String] = []
        for endpoint in endpoints {
            guard let host = host(owningEndpoint: endpoint) else { continue }
            defaults.append(host.displayName)
            for service in host.services where service.endpointID == endpoint {
                let kind = GlassServicePresentation.displayName(for: service.kind)
                defaults += [kind, "\(kind) on \(host.displayName)"]
                if host.namesOnlyByDefault(service) || service.displayName.hasPrefix("\(kind) on ") {
                    defaults.append(service.displayName)
                }
            }
        }
        func isDefault(_ part: String) -> Bool {
            defaults.contains { $0.caseInsensitiveCompare(part) == .orderedSame }
        }
        return isDefault(name) || name.components(separatedBy: ", ").allSatisfy(isDefault)
    }

    /// How long the machines' answer stands before the library asks again by itself. Each ask
    /// can open a short SSH connection per host, and a Mac comes back to the front all day.
    static let runningSessionsMaxAge: Duration = .seconds(300)

    /// Asks the machines what runs on them as the library appears and as the app comes back,
    /// unless they answered within `runningSessionsMaxAge`. Until 2026-10-09 only Active asked,
    /// so the sidebar's count said 0 at every launch: *"the active count is always 0 to start.
    /// once you go in it updates to 15"* (owner, on the iPhone).
    func refreshRunningSessionsIfDue(now: ContinuousClock.Instant = .now) async {
        if let checked = runningSessionsCheckedAt, now - checked < Self.runningSessionsMaxAge { return }
        await refreshRunningSessions()
    }

    /// The services connected right now, for the library's green dots. Read in a view body, for
    /// the same reason as `activeMachines()`.
    func connectedEndpoints() -> Set<EndpointID> {
        Set(registry.openSessions().flatMap(\.connectedEndpointIDs))
    }

    /// How many sessions Active lists, for the sidebar row: those open here and those running on
    /// the machines, as last asked (W6) — the badge read 0 while fourteen sessions ran
    /// (2026-10-08). Counting asks nothing; the library asks as it appears
    /// (`refreshRunningSessionsIfDue`). Zero when there are none: *"Active needs a 0
    /// like the others when nothing is connected"* (2026-09-22) — Favorites and Workgroups say
    /// 0, and a row that says nothing looks like a row that has not counted.
    func activeSessionCount() -> Int {
        activeMachines().reduce(0) { $0 + $1.sessions.count + $1.running.count }
    }

    /// The ⚡'s destination.
    func showActiveConnections() { showPanel(Self.activePanelID) }

    /// The panel, seated in the Library section by its `sectionTitle`.
    func activeConnectionsPanel() -> GlassLibraryPanel {
        let model = self
        return GlassLibraryPanel(
            id: Self.activePanelID,
            sectionTitle: GlassLibraryPanel.librarySectionTitle,
            title: "Active",
            symbolName: "bolt.fill",
            count: model.activeSessionCount(),
            results: { GlassActiveConnectionsList(model: model) },
            detail: { GlassActiveConnectionsDetail(model: model) })
    }
}

// MARK: - Several at once (W13)

/// What Open does with the running sessions chosen: which open together, and which are left out
/// and why. Pure, so the choice is tested without a screen.
struct GlassOpenTogetherPlan {
    /// Opened together, in list order: one new window, a tab each.
    private(set) var opening: [GlassRunningSession] = []
    /// Shown in a window here already (W6): left out, where they are. A second client would
    /// mirror that window, and choosing one alone brings it forward.
    private(set) var alreadyOpen: [GlassRunningSession] = []
    /// From a capability that opens its sessions one at a time: left out, and said so.
    private(set) var oneAtATime: [GlassRunningSession] = []

    init(_ chosen: [GlassRunningSession]) {
        for session in chosen {
            if session.isOpenHere {
                alreadyOpen.append(session)
            } else if session.attachment != nil {
                opening.append(session)
            } else {
                oneAtATime.append(session)
            }
        }
    }

    /// What to say after opening, when some could not open together.
    var note: GlassActiveNotice? {
        guard !oneAtATime.isEmpty else { return nil }
        let names = oneAtATime.map(\.title).joined(separator: ", ")
        return GlassActiveNotice(title: "Only Terminal Sessions Open Together",
                                 message: "\(names) didn't open. Open \(oneAtATime.count == 1 ? "it" : "each") on its own.")
    }
}

/// Something Active says after acting on the chosen sessions.
struct GlassActiveNotice: Equatable {
    let title: String
    let message: String
}

extension GlassShellModel {
    /// Opens a running session as one more tab of a window here (Open as Tab In; the owner,
    /// 2026-10-15: "So I can open a new session into a group"). It leaves the list at once, as one
    /// opened alone does.
    func open(_ session: GlassRunningSession, inTabGroup group: GlassTabGroup) {
        open([session], inTabGroup: group)
    }

    /// Several, as more tabs of one window, in the order given (the owner, 2026-10-15: "add Open as
    /// Tab In for multiple selected sessions too"). As Open N in New Window: those open here
    /// already, and those that open only alone, are left as they are.
    @discardableResult
    func open(_ sessions: [GlassRunningSession], inTabGroup group: GlassTabGroup) -> GlassOpenTogetherPlan {
        let plan = GlassOpenTogetherPlan(withWorkers(sessions))
        guard !plan.opening.isEmpty else { return plan }
        let opened = Set(plan.opening.map(\.id))
        runningSessions.removeAll { opened.contains($0.id) }
        registry.openRunningSessions(plan.opening.compactMap(\.attachment), inTabGroup: group.id)
        Task {
            try? await Task.sleep(for: .seconds(3))
            await refreshRunningSessions()
        }
        return plan
    }

    /// The windows the sessions that would open together can join: their capability's.
    func tabGroups(for plan: GlassOpenTogetherPlan) -> [GlassTabGroup] {
        plan.opening.first?.attachment.map { registry.tabGroups(for: $0.kind) } ?? []
    }

    /// The same, with windows open here chosen too: with no running session among them, the windows theirs can join.
    func tabGroups(for plan: GlassOpenTogetherPlan, sets: [GlassOpenSession]) -> [GlassTabGroup] {
        plan.opening.isEmpty ? registry.tabGroups(holding: sets.compactMap(\.tabGroupID)) : tabGroups(for: plan)
    }

    /// Each chosen driver followed by its workers, which open with it (agent tabs, 2026-11-28); a worker is never chosen
    /// on its own, and none is listed twice.
    func withWorkers(_ sessions: [GlassRunningSession]) -> [GlassRunningSession] {
        var seen = Set<String>()
        return sessions.flatMap { session in
            [session] + (session.lead == nil ? runningSessions.filter { $0.lead == session.id } : [])
        }.filter { seen.insert($0.id).inserted }
    }

    /// Opens running sessions together: one new window holding them, a tab each, in the order
    /// given (W13). Each capability is asked once, with all of its own — never each row's `open`,
    /// which makes a window apiece. Those opened leave the list at once, as one opened alone does;
    /// those open here already, and those that open only alone, are left as they are.
    @discardableResult
    func openTogether(_ sessions: [GlassRunningSession]) -> GlassOpenTogetherPlan {
        let plan = GlassOpenTogetherPlan(withWorkers(sessions))
        guard !plan.opening.isEmpty else { return plan }
        let opened = Set(plan.opening.map(\.id))
        runningSessions.removeAll { opened.contains($0.id) }
        registry.openRunningSessions(plan.opening.compactMap(\.attachment))
        Task {
            try? await Task.sleep(for: .seconds(3))
            await refreshRunningSessions()
        }
        return plan
    }

    /// Ends each session on its machine, one after another — a probe connection apiece where no
    /// terminal is open there, and several at once could trip a server's limit on new ones — then
    /// asks the machines again. Returns what could not be ended, in plain words.
    func end(_ sessions: [GlassRunningSession]) async -> [String] {
        var failures: [String] = []
        for session in sessions {
            do {
                try await session.end()
            } catch {
                failures.append("\(session.title): \(error.localizedDescription)")
            }
        }
        await refreshRunningSessions()
        return failures
    }
}

/// The running sessions chosen in Active (W13): ⌘-click and ⇧-click on a Mac, as in W8's tab
/// sidebar; Select, then taps, on iPhone, iPad and Vision Pro, as in Mail and Files. Held by the
/// list; the model opens and ends.
@MainActor @Observable
final class GlassActiveSelection {
    /// The chosen rows, by `GlassRunningSession.id`.
    private(set) var ids: Set<String> = []
    /// Selection mode, where there is one: Select was chosen and a tap chooses. Leaving it
    /// chooses nothing. The Mac has none.
    var isSelecting = false {
        didSet { if !isSelecting { ids = [] } }
    }
    /// End asks once, for all of them.
    var isConfirmingEnd = false
    /// What could not be ended or opened together, said afterwards.
    var notice: GlassActiveNotice?

    /// The chosen sessions still listed, in the order Active lists them.
    func chosen(in machines: [GlassActiveMachine]) -> [GlassRunningSession] {
        machines.flatMap(\.running).filter { ids.contains($0.id) }
    }

    /// The chosen windows open here, in the order Active lists them (the owner, 2026-11-15, on the iPhone: Select
    /// "doesnt work, so i cant select multiple to add to a set"): those whose capability gathers them.
    func chosenSets(in machines: [GlassActiveMachine]) -> [GlassOpenSession] {
        Self.gatherable(in: machines).filter { ids.contains($0.id) }
    }

    /// The windows open here that can be chosen, to be gathered into one.
    static func gatherable(in machines: [GlassActiveMachine]) -> [GlassOpenSession] {
        machines.flatMap(\.sessions).filter { $0.tabGroupID != nil }
    }

    /// The list's selection changed. A plain click — one row, nothing held, not in selection mode
    /// — opens that row at once, as a tap always has, and leaves nothing chosen: the row to open
    /// is returned. Otherwise the rows are chosen.
    func listSelected(_ newIDs: Set<String>, plainClick: Bool,
                      in machines: [GlassActiveMachine]) -> GlassRunningSession? {
        let listed = machines.flatMap(\.running)
        let sets = Self.gatherable(in: machines)
        let selected = newIDs.filter { id in listed.contains { $0.id == id } || sets.contains { $0.id == id } }
        guard plainClick, !isSelecting, selected.count == 1, let row = listed.first(where: { selected.contains($0.id) }) else {
            ids = selected
            return nil
        }
        ids = []
        return row
    }

    /// Open N in New Window: the chosen sessions open together and the choice ends. With windows open here among
    /// them, those are gathered into the first, and the running sessions open there too.
    @discardableResult
    func openChosen(in model: GlassShellModel) -> GlassOpenTogetherPlan {
        let machines = model.activeMachines()
        let running = chosen(in: machines)
        let gathered = model.registry.gather(tabGroups: chosenSets(in: machines).compactMap(\.tabGroupID), into: nil)
        let plan = gathered.map { model.open(running, inTabGroup: GlassTabGroup(id: $0.tabGroup, title: "")) }
            ?? model.openTogether(running)
        finish()
        notice = Self.note(plan: plan, gathered: gathered)
        return plan
    }

    /// Open N as Tabs In: the chosen sessions join a window here and the choice ends; windows open here among them
    /// are gathered into it.
    @discardableResult
    func openChosen(in model: GlassShellModel, inTabGroup group: GlassTabGroup) -> GlassOpenTogetherPlan {
        let machines = model.activeMachines()
        let running = chosen(in: machines)
        let gathered = model.registry.gather(tabGroups: chosenSets(in: machines).compactMap(\.tabGroupID), into: group.id)
        let plan = model.open(running, inTabGroup: group)
        finish()
        notice = Self.note(plan: plan, gathered: gathered)
        return plan
    }

    /// Whether Open has anything to do: a running session to open, or two windows to make one.
    static func canOpen(_ plan: GlassOpenTogetherPlan, sets: [GlassOpenSession]) -> Bool {
        !plan.opening.isEmpty || sets.count > 1
    }

    /// Whether Open as Tabs In has: a running session, or a window to move into another.
    static func canOpenIn(_ plan: GlassOpenTogetherPlan, sets: [GlassOpenSession]) -> Bool {
        !plan.opening.isEmpty || !sets.isEmpty
    }

    /// What to say afterwards: sessions that open only alone, and terminals the window had no room for.
    static func note(plan: GlassOpenTogetherPlan, gathered: GlassGathering?) -> GlassActiveNotice? {
        let full = gathered.map(\.leftOut) ?? []
        guard !full.isEmpty else { return plan.note }
        let stayed = "\(full.joined(separator: ", ")) stayed where \(full.count == 1 ? "it was" : "they were"): the window is full."
        guard let earlier = plan.note else {
            return GlassActiveNotice(title: full.count == 1 ? "A Terminal Didn't Fit" : "\(full.count) Terminals Didn't Fit",
                                     message: stayed)
        }
        return GlassActiveNotice(title: earlier.title, message: earlier.message + "\n" + stayed)
    }

    /// End N: asks once, for all of them; `endChosen` ends each once it is answered.
    func askToEnd() {
        isConfirmingEnd = !ids.isEmpty
    }

    /// Ends each chosen session. The choice ends first: they are on their way out.
    func endChosen(in model: GlassShellModel) async {
        let sessions = chosen(in: model.activeMachines())
        finish()
        let failures = await model.end(sessions)
        guard !failures.isEmpty else { return }
        notice = GlassActiveNotice(title: failures.count == 1 ? "Couldn't End a Session" : "Couldn't End \(failures.count) Sessions",
                                   message: failures.joined(separator: "\n"))
    }

    /// Only what shows stays chosen (`GlassActiveSearch`, 2026-12-01). A search that hides a chosen row unchooses it, so
    /// Open and End never reach a session out of sight: "End 4 Sessions" over the one row a search left would end three
    /// nobody could see.
    func keep(onlyIn machines: [GlassActiveMachine]) {
        let shown = Self.choosable(in: machines)
        if !ids.isSubset(of: shown) { ids.formIntersection(shown) }
    }

    /// The rows that can be chosen among `machines`: running sessions, and windows open here that gather.
    static func choosable(in machines: [GlassActiveMachine]) -> Set<String> {
        Set(machines.flatMap(\.running).map(\.id) + gatherable(in: machines).map(\.id))
    }

    /// Nothing chosen, and out of selection mode.
    func finish() {
        ids = []
        isSelecting = false
        isConfirmingEnd = false
    }

    // MARK: Words

    /// Where several open: a new window on a Mac and Vision Pro. On iPhone and iPad a terminal
    /// takes the library's place rather than opening a window, so they open together there.
    static func openTitle(count: Int, gathering: Bool = false) -> String {
        #if os(iOS)
        count > 1 ? "Open \(count) Together" : "Open"
        #else
        // Windows open here among them go into the first of them, not a new one.
        if gathering { return "Open \(count) Together" }
        return count > 1 ? "Open \(count) in New Window" : "Open in New Window"
        #endif
    }

    static let openHelp = "Opens the chosen sessions in one new window, a tab each. Sessions open here already stay where they are."

    /// Into a window already open, a tab each.
    static func openInTitle(count: Int) -> String {
        count > 1 ? "Open \(count) as Tabs In" : "Open as Tab In"
    }

    static func endTitle(count: Int) -> String {
        count > 1 ? "End \(count) Sessions…" : "End Session…"
    }

    /// End's question, plainly: one session by name, as its own row asks; several by number.
    static func endQuestion(for chosen: [GlassRunningSession]) -> (title: String, message: String, button: String) {
        guard chosen.count > 1 else {
            return ("End \(chosen.first?.title ?? "the Session")?", "Everything running in it stops, on every device.", "End Session")
        }
        return ("End \(chosen.count) sessions?", "What runs in them stops, on every device.", "End \(chosen.count) Sessions")
    }
}

/// The results column: each machine a disclosure over its live sessions.
struct GlassActiveConnectionsList: View {
    let model: GlassShellModel
    @State private var collapsed: Set<String> = []
    /// The running sessions chosen to open together or end (W13).
    @State private var selection = GlassActiveSelection()
    /// What the search field holds (the owner, 2026-12-01: "We also need a search/filter in the active list on all
    /// devices"). Active's own, not the host list's: the ⚡ should never land on a list narrowed by something typed to
    /// find a machine.
    @State private var search = ""
    /// Machines collapsed while a search is typed; forgotten as it changes.
    @State private var collapsedWhileSearching: Set<String> = []
    @Environment(\.glassLibraryIsStacked) private var isStacked

    /// The search field's placeholder. Every row is a session; the help page says what else it finds.
    static let searchPrompt = "Search sessions"

    /// The machines to connect to, here where no detail column shows them: a phone, a folded
    /// iPhone Duo, or an iPad window as narrow as one.
    private var launcherInList: GlassActiveLauncher? {
        guard isStacked else { return nil }
        let launcher = model.activeLauncher()
        return launcher.isEmpty ? nil : launcher
    }

    var body: some View {
        let everything = model.activeMachines()
        // What the search finds; everything while it is empty. Choosing, opening and ending work on what shows.
        let finding = GlassActiveSearch(search)
        let machines = finding.filter(everything)
        let chosen = selection.chosen(in: machines)
        List(selection: offersSelection ? listSelection(machines) : nil) {
            if everything.isEmpty {
                let launcher = launcherInList
                ContentUnavailableView("Nothing Is Open",
                                       systemImage: "bolt.slash",
                                       description: Text(launcher == nil
                                                         ? "Connect to a machine and it appears here while the session is live."
                                                         : "Choose a machine below to connect to it. It appears here while the session is live."))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .selectionDisabled()
                if let launcher { GlassActiveLauncherSections(model: model, launcher: launcher) }
            } else if machines.isEmpty {
                // A search that finds nothing says so, in the system's words, as the host list's does.
                ContentUnavailableView.search(text: search)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .selectionDisabled()
                    .accessibilityIdentifier("active-search-empty")
            }
            // Each machine with what runs there: this device's windows, the other devices' windows as the machine
            // confirms them, then what is in no window (the owner, 2026-12-02, of the two layouts offered: "I actually
            // like the second. Machines.").
            ForEach(machines) { machine in
                machineGroup(machine, chosen: chosen)
            }
        }
        .glassSpatialList()
        #if !os(macOS)
        .environment(\.editMode, editMode)
        #endif
        .navigationTitle("Active")
        .accessibilityIdentifier("active-connections")
        .task { await model.refreshRunningSessions() }
        .refreshable { await model.refreshRunningSessions() }
        .toolbar { selectionToolbar(machines: machines, chosen: chosen) }
        #if !os(visionOS)
        .toolbar {
            ToolbarItem { checkMachinesControl }
        }
        // The system's search field, where the host list's sits: in the Mac's toolbar, in an iPhone's or iPad's bar.
        // Active replaces the host list in its column, so the two are never shown together.
        .searchable(text: $search, prompt: Self.searchPrompt)
        #endif
        #if os(iOS)
        // The bar stays while a search is typed: iOS hides it by default, and with it Select, so what a search found
        // could not be chosen together on an iPhone (measured in the iOS 27.2 simulator, 2026-12-01).
        .searchPresentationToolbarBehavior(.avoidHidingContent)
        #endif
        // A search that hides a chosen row unchooses it (`keep(onlyIn:)`); so does a row that leaves as the machines
        // answer while a search is typed.
        .onChange(of: GlassActiveSelection.choosable(in: machines)) {
            selection.keep(onlyIn: GlassActiveSearch(search).filter(model.activeMachines()))
        }
        .onChange(of: search) { collapsedWhileSearching = [] }
        // On the headset the column's header holds what the bar did: Select, Check Machines and the search field
        // (W33). The bar's items have no bar to appear in there.
        .glassSpatialColumn("Active", search: GlassSpatialSearch(text: $search, prompt: Self.searchPrompt,
                                                                 accessibilityIdentifier: "active-search")) {
            #if os(visionOS)
            selectButton(machines)
            checkMachinesControl
            #endif
        }
        .modifier(GlassActiveSelectionPrompts(model: model, selection: selection, chosen: chosen))
    }

    @ViewBuilder private var checkMachinesControl: some View {
        if model.isCheckingRunningSessions {
            ProgressView().controlSize(.small)
                .accessibilityLabel("Checking machines for running sessions")
        } else {
            Button("Check Machines", systemImage: "arrow.clockwise") {
                Task { await model.refreshRunningSessions() }
            }
            .help("Look for sessions running on your machines")
        }
    }

    #if !os(macOS)
    /// Selection mode in and out (W13).
    private func selectButton(_ machines: [GlassActiveMachine]) -> some View {
        Button(selection.isSelecting ? "Done" : "Select") {
            withAnimation { selection.isSelecting.toggle() }
        }
        .disabled(!selection.isSelecting && machines.allSatisfy(\.running.isEmpty)
                  && GlassActiveSelection.gatherable(in: machines).isEmpty)
        .accessibilityIdentifier("active-select")
    }
    #endif

    /// One machine: a disclosure over its live sessions.
    @ViewBuilder
    private func machineGroup(_ machine: GlassActiveMachine, chosen: [GlassRunningSession]) -> some View {
        // A disclosure per machine, open by default: the point of coming here is to see
        // what is live, not to open folders first. Collapsing is remembered for the sheet.
        // While a search is typed, what it finds shows: a machine collapsed before is open, and collapsing one then
        // lasts until the search changes (2026-12-01).
        let searching = !GlassActiveSearch(search).isEmpty
        DisclosureGroup(isExpanded: Binding(
            get: { !(searching ? collapsedWhileSearching : collapsed).contains(machine.id) },
            set: { expanded in
                if searching {
                    if expanded { collapsedWhileSearching.remove(machine.id) } else { collapsedWhileSearching.insert(machine.id) }
                } else {
                    if expanded { collapsed.remove(machine.id) } else { collapsed.insert(machine.id) }
                }
            }
        )) {
            // Open here and in no window or set: a database, a desktop, a file.
            ForEach(machine.openApart) { session in
                openRow(session)
            }
            // Every window and set holding sessions here, this device's and the others', with its device's icon, over
            // every session it holds here, a session in two of them under both (the owner, 2026-12-02: "Window and Set
            // should still be present! These are sessions (in a group: [window|set])"; "Listed in each").
            ForEach(machine.groups) { group in
                groupHeader(group)
                let rows = group.rows
                let leads = GlassActiveGroup.leads(in: rows)
                let tree = rows.map { (id: $0.id, driver: leads[$0.id]) }
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    switch row {
                    case .running(let session):
                        runningRow(session, branch: GlassAgentTreeBranch.of(index, in: tree),
                                   among: rows.compactMap(\.running), chosen: chosen, inGroup: true)
                    case .open(let session):
                        openRow(session, inGroup: true, line: group.lines[session.id],
                                branch: GlassAgentTreeBranch.of(index, in: tree),
                                leadTitle: leads[row.id].flatMap { lead in rows.first { $0.id == lead }?.title })
                    case .shell(let shell):
                        GlassActiveShellRow(shell: shell)
                            .selectionDisabled()
                    }
                }
            }
            // Running on the machine and in no window or set: detached, or open where nothing shares its windows.
            let apart = machine.runningApart
            if !apart.isEmpty, !machine.groups.isEmpty {
                Text("Not in a Window")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .glassSpatialListRow()
                    .selectionDisabled()
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("active-not-in-window-\(machine.id)")
            }
            ForEach(Array(apart.enumerated()), id: \.element.id) { index, session in
                runningRow(session, branch: GlassAgentTreeBranch.of(index, in: apart.map { ($0.id, $0.lead) }),
                           among: apart, chosen: chosen, inGroup: false)
            }
            if let reason = machine.notChecked {
                Label(reason, systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .glassSpatialListRow()
                    .selectionDisabled()
                    .accessibilityIdentifier("active-not-checked-\(machine.id)")
            }
            // Terminals that closed because their sessions had ended, and why, until read (2026-11-19).
            if let closed = machine.closed {
                HStack(alignment: .firstTextBaseline) {
                    Label(closed.message, systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("Dismiss", systemImage: "xmark") { model.dismissClosed(closed.endpointID) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .accessibilityIdentifier("active-closed-dismiss-\(machine.id)")
                }
                .glassSpatialListRow()
                .selectionDisabled()
                .accessibilityIdentifier("active-closed-\(machine.id)")
            }
        } label: {
            HStack {
                Label(machine.name, systemImage: "server.rack")
                    .font(.headline)
                Spacer()
                Text(machine.sessions.count + machine.running.count, format: .number)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("active-machine-\(machine.id)")
        }
    }

    /// Something open here: a window or session of its own, or a tab of a window or set (`inGroup`). Choosing it
    /// switches to it; a set here is chosen to gather with others where its capability gathers them.
    @ViewBuilder
    private func openRow(_ session: GlassOpenSession, inGroup: Bool = false, line: String? = nil,
                         branch: GlassAgentTreeBranch = .none, leadTitle: String? = nil) -> some View {
        let gatherable = !inGroup && session.tabGroupID != nil
        GlassActiveSessionRow(session: session, opensOnTap: !gatherable || opensOnTap, inGroup: inGroup,
                              line: line, branch: branch, leadTitle: leadTitle) {
            // A detached session is still running on its machine: list it there.
            // The client takes a moment to leave, so ask once it has.
            guard session.closeTitle != "Close" else { return }
            try? await Task.sleep(for: .seconds(1))
            await model.refreshRunningSessions()
        }
        // A window open here is chosen to gather with others into one, where its capability gathers them
        // (2026-11-15, on the iPhone: "i cant select multiple to add to a set"). Any other: nothing to
        // open together (W13), and choosing it switches to it.
        .tag(GlassActiveRowTag(sessionID: session.id))
        .selectionDisabled(!gatherable)
        .disabled(!gatherable && selection.isSelecting)
    }

    /// A window or set: its name and its device's icon. Another device's opens its sessions here together; this
    /// device's switches to it, and a set here is chosen to gather with others, as its row was.
    @ViewBuilder
    private func groupHeader(_ group: GlassActiveGroup) -> some View {
        let gatherable = group.openHere?.tabGroupID != nil
        let header = GlassActiveGroupRow(
            group: group, opensOnTap: gatherable ? opensOnTap : !selection.isSelecting,
            show: group.device.isHere ? showAction(group) : nil,
            open: {
                let plan = model.open(group)
                if let note = plan.note { selection.notice = note }
            },
            didClose: {
                try? await Task.sleep(for: .seconds(1))
                await model.refreshRunningSessions()
            })
        if let here = group.openHere, gatherable {
            header
                .tag(GlassActiveRowTag(sessionID: here.id))
        } else {
            header
                .selectionDisabled()
        }
    }

    /// Switching to a window or set here: its own entry where it has one (a set), else its first tab's.
    private func showAction(_ group: GlassActiveGroup) -> (@MainActor () -> Void)? {
        if let here = group.openHere { return { here.activate() } }
        switch group.rows.first {
        case .running(let session): return { model.open(session) }
        case .open(let session): return { session.activate() }
        case .shell, nil: return nil
        }
    }

    /// A running session's row, with its driver's workers under it as the tab sidebar draws them (agent tabs, the
    /// owner, 2026-11-28: "show the workers under the lead, faded and unselectable … Linked like the tab view").
    /// `among`: the rows it is listed with, its workers among them.
    @ViewBuilder
    private func runningRow(_ session: GlassRunningSession, branch: GlassAgentTreeBranch, among: [GlassRunningSession],
                            chosen: [GlassRunningSession], inGroup: Bool) -> some View {
        if session.lead == nil {
            GlassRunningSessionRow(session: session,
                                   inGroup: inGroup,
                                   opensOnTap: opensOnTap,
                                   batch: batchActions(for: session, chosen: chosen),
                                   tabGroups: session.attachment.map { model.registry.tabGroups(for: $0.kind) } ?? [],
                                   open: { model.open(session, takingOver: $0) },
                                   openInTabGroup: { model.open(session, inTabGroup: $0) },
                                   didEnd: { await model.refreshRunningSessions() },
                                   branch: branch,
                                   workers: among.filter { $0.lead == session.id }.map(\.title))
                .tag(GlassActiveRowTag(sessionID: session.id))
        } else {
            // Not chosen on its own, on any device: a tap opens its driver with it, on it.
            GlassRunningSessionRow(session: session,
                                   inGroup: inGroup,
                                   opensOnTap: !selection.isSelecting,
                                   open: { model.open(session, takingOver: $0) },
                                   didEnd: { await model.refreshRunningSessions() },
                                   branch: branch)
                .selectionDisabled()
                .disabled(selection.isSelecting)
        }
    }

    // MARK: Choosing several (W13)

    /// A running row opens when tapped, as it always has — except on a Mac, where the list's own
    /// selection reports the click (so ⌘-click and ⇧-click choose), and in selection mode, where
    /// a tap chooses.
    private var opensOnTap: Bool {
        #if os(macOS)
        false
        #else
        !selection.isSelecting
        #endif
    }

    /// Whether the list takes a selection at all. On a Mac always: a click chooses. Elsewhere only in
    /// selection mode: a list that can choose several also answers iOS's two-finger drag, which
    /// started choosing — and turned Select on — when the owner meant a pinch (2026-10-14: "pinch
    /// enables select mode in the actives right now", on the iPhone). Select is the way in.
    private var offersSelection: Bool {
        #if os(macOS)
        true
        #else
        selection.isSelecting
        #endif
    }

    /// The list's own selection, as W8's tab sidebar uses it. On a Mac a plain click with nothing
    /// held opens the row at once and leaves nothing chosen; ⌘-click and ⇧-click choose. On the
    /// others it chooses only in selection mode: a tap otherwise reaches the row's button.
    private func listSelection(_ machines: [GlassActiveMachine]) -> Binding<Set<GlassActiveRowTag>> {
        Binding(
            get: { Set(selection.ids.map(GlassActiveRowTag.init)) },
            set: { tags in
                let ids = Set(tags.map(\.sessionID))
                #if os(macOS)
                if let row = selection.listSelected(ids, plainClick: Self.clickOpensRow(), in: machines) {
                    // After the click: it may bring a window forward.
                    Task { model.open(row) }
                }
                #else
                guard selection.isSelecting else { return }
                _ = selection.listSelected(ids, plainClick: false, in: machines)
                #endif
            })
    }

    #if os(macOS)
    /// The selection changed under a click with neither ⌘ nor ⇧ held: open the row. A key moving
    /// the selection, or a change with no event behind it, only chooses.
    private static func clickOpensRow() -> Bool {
        switch NSApp.currentEvent?.type {
        case .leftMouseDown?, .leftMouseUp?:
            return NSEvent.modifierFlags.intersection([.command, .shift]).isEmpty
        default:
            return false
        }
    }
    #else
    /// Selection mode is the system's edit mode, so the list draws its own checkmarks. The system
    /// may end it; only Select begins it (`offersSelection`).
    private var editMode: Binding<EditMode> {
        Binding(get: { selection.isSelecting ? .active : .inactive },
                set: { if !$0.isEditing { selection.isSelecting = false } })
    }
    #endif

    /// The chosen rows' actions on the menu of a row that is one of several chosen; nil otherwise,
    /// and the row offers its own.
    private func batchActions(for session: GlassRunningSession,
                              chosen: [GlassRunningSession]) -> GlassActiveBatchActions? {
        let sets = selection.chosenSets(in: model.activeMachines())
        guard chosen.count + sets.count > 1, chosen.contains(where: { $0.id == session.id }) else { return nil }
        let plan = GlassOpenTogetherPlan(chosen)
        let count = plan.opening.count + sets.count
        return GlassActiveBatchActions(
            openTitle: GlassActiveSelection.openTitle(count: count, gathering: !sets.isEmpty),
            canOpen: GlassActiveSelection.canOpen(plan, sets: sets),
            endTitle: GlassActiveSelection.endTitle(count: chosen.count),
            open: { selection.openChosen(in: model) },
            end: { selection.askToEnd() },
            openInTitle: GlassActiveSelection.openInTitle(count: count),
            tabGroups: model.tabGroups(for: plan, sets: sets),
            openIn: { selection.openChosen(in: model, inTabGroup: $0) })
    }

    /// Open N as Tabs In, beside Open N in New Window: the windows the chosen sessions can join, and the chosen
    /// windows open here can go into.
    @ViewBuilder
    private func openInMenu(_ plan: GlassOpenTogetherPlan, sets: [GlassOpenSession]) -> some View {
        let groups = model.tabGroups(for: plan, sets: sets)
        if !groups.isEmpty {
            Menu(GlassActiveSelection.openInTitle(count: plan.opening.count + sets.count),
                 systemImage: "rectangle.stack.badge.plus") {
                ForEach(groups) { group in
                    Button(group.title) { selection.openChosen(in: model, inTabGroup: group) }
                }
            }
            #if !os(macOS)
            .labelStyle(.titleOnly)
            #endif
            .disabled(!GlassActiveSelection.canOpenIn(plan, sets: sets))
            .help("Opens the chosen sessions as tabs of a window already open.")
            .accessibilityIdentifier("active-open-in-together")
        }
    }

    @ToolbarContentBuilder
    private func selectionToolbar(machines: [GlassActiveMachine], chosen: [GlassRunningSession]) -> some ToolbarContent {
        let plan = GlassOpenTogetherPlan(chosen)
        let sets = selection.chosenSets(in: machines)
        #if os(macOS)
        if !chosen.isEmpty {
            ToolbarItem {
                Button(GlassActiveSelection.openTitle(count: plan.opening.count), systemImage: "macwindow.badge.plus") {
                    selection.openChosen(in: model)
                }
                .disabled(plan.opening.isEmpty)
                .help(GlassActiveSelection.openHelp)
            }
            ToolbarItem { openInMenu(plan, sets: sets) }
        }
        #else
        // In the column's header on the headset (`glassSpatialColumn`).
        #if !os(visionOS)
        ToolbarItem { selectButton(machines) }
        #endif
        if selection.isSelecting {
            ToolbarItemGroup(placement: .glassActiveSelectionActions) {
                Button(GlassActiveSelection.openTitle(count: plan.opening.count + sets.count, gathering: !sets.isEmpty),
                       systemImage: "macwindow.badge.plus") {
                    selection.openChosen(in: model)
                }
                .labelStyle(.titleOnly)
                .disabled(!GlassActiveSelection.canOpen(plan, sets: sets))
                .accessibilityIdentifier("active-open-together")
                openInMenu(plan, sets: sets)
                #if os(iOS)
                // Mail's bar: one action at each end. An ornament sizes to what it holds.
                Spacer()
                #endif
                Button(GlassActiveSelection.endTitle(count: chosen.count), systemImage: "stop.circle", role: .destructive) {
                    selection.askToEnd()
                }
                .labelStyle(.titleOnly)
                .disabled(chosen.isEmpty)
                .accessibilityIdentifier("active-end-together")
            }
        }
        #endif
    }
}

#if !os(macOS)
private extension ToolbarItemPlacement {
    /// Selection mode's actions: the system's bottom bar, an ornament on Vision Pro (D40).
    static var glassActiveSelectionActions: Self {
        #if os(visionOS)
        .bottomOrnament
        #else
        .bottomBar
        #endif
    }
}
#endif

/// A running row in the list's selection. Its own type, so nothing else in the list — a
/// machine's disclosure is tagged with its `String` id — can be chosen.
struct GlassActiveRowTag: Hashable {
    let sessionID: String
}

/// The question End asks for the chosen sessions, once for all of them, and what could not be
/// ended or opened together, afterwards.
private struct GlassActiveSelectionPrompts: ViewModifier {
    let model: GlassShellModel
    let selection: GlassActiveSelection
    let chosen: [GlassRunningSession]

    func body(content: Content) -> some View {
        let question = GlassActiveSelection.endQuestion(for: chosen)
        content
            .confirmationDialog(question.title, isPresented: Bindable(selection).isConfirmingEnd,
                                titleVisibility: .visible) {
                Button(question.button, role: .destructive) {
                    Task { await selection.endChosen(in: model) }
                }
            } message: {
                Text(question.message)
            }
            .alert(selection.notice?.title ?? "", isPresented: Binding(
                get: { selection.notice != nil },
                set: { if !$0 { selection.notice = nil } }
            )) {
            } message: {
                Text(selection.notice?.message ?? "")
            }
    }
}

/// The chosen rows' actions, offered on the menu of a row that is one of them (W13): right-click
/// one of several chosen, as in Finder, and the menu acts on all of them.
struct GlassActiveBatchActions {
    let openTitle: String
    let canOpen: Bool
    let endTitle: String
    let open: @MainActor () -> Void
    let end: @MainActor () -> Void
    /// Open N as Tabs In: the windows they can join, and joining one.
    var openInTitle = ""
    var tabGroups: [GlassTabGroup] = []
    var openIn: @MainActor (GlassTabGroup) -> Void = { _ in }
}

/// A session running on the machine (D44). Choosing it opens it here, or goes to it when a
/// window here already shows it (W6); Take Over also detaches whoever else has it; End stops it
/// on the machine.
struct GlassRunningSessionRow: View {
    let session: GlassRunningSession
    /// Listed in a window or set (2026-12-02): set in under it, its line saying nothing of where it is open.
    var inGroup = false
    /// False where the list's selection takes the tap (W13): on a Mac, and in selection mode.
    var opensOnTap = true
    /// The chosen rows' actions, when this row is one of several chosen (W13).
    var batch: GlassActiveBatchActions? = nil
    /// The windows here it can join as a tab (Open as Tab In).
    var tabGroups: [GlassTabGroup] = []
    /// Opens it here; `true` takes it over.
    let open: @MainActor (Bool) -> Void
    /// Opens it as one more tab of a window here.
    var openInTabGroup: @MainActor (GlassTabGroup) -> Void = { _ in }
    let didEnd: @MainActor () async -> Void
    /// Its place in the machine's tree of agents: a driver with workers under it, or a worker (`session.lead`).
    var branch: GlassAgentTreeBranch = .none
    /// A driver's workers, by name, for VoiceOver, which hears them as part of this row.
    var workers: [String] = []
    @State private var confirmingEnd = false
    @State private var endFailure: String?

    /// Open here already: the row goes to it, as an open session's row does.
    private var openSymbol: String { session.isOpenHere ? "arrow.right.circle" : "arrow.down.right.circle" }

    /// A worker, listed under its driver: dimmed, its bar as bright as any.
    private var isWorker: Bool { session.lead != nil }

    /// How far a row's tree line reaches past its content: to the list's row edge.
    static var treeReach: CGFloat {
        #if os(macOS)
        6
        #elseif os(iOS)
        15 // Measured on the Duo, 2026-12-23: at 14 the line broke for 2 points between rows.
        #else
        14
        #endif
    }

    private var content: some View {
        HStack(spacing: 10) {
            GlassSessionRowIcon(symbolName: session.symbolName, icon: session.icon,
                                symbolStyle: AnyShapeStyle(.secondary))
                .glassAgentTreeMark()
            VStack(alignment: .leading, spacing: 1) {
                Text(session.title)
                if let line = session.line(inGroup: inGroup) {
                    Text(line)
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: openSymbol)
                .foregroundStyle(.tertiary)
                .opacity(isWorker ? 0 : 1)
        }
        .opacity(isWorker ? 0.5 : 1)
        .padding(.leading, isWorker ? GlassAgentTreeBranch.indent : 0)
        .glassAgentTreeLines(branch, reach: Self.treeReach)
        .padding(.leading, inGroup ? GlassActiveGroupRow.tabIndent : 0)
        .contentShape(.rect)
        // A bell kept on the session, shown on no device since: the bar at the row's edge, as an open window's
        // (`GlassAttention`). Never dimmed with a worker's row: what it wants is as plain as any.
        .glassAttentionBar(session.bellRang ? .bell : nil)
    }

    /// What VoiceOver says after its name: its bell and a driver's workers.
    private var spokenValue: String {
        var words: [String] = []
        if session.bellRang { words.append(GlassAttention.bell.word) }
        if !workers.isEmpty {
            words.append((workers.count == 1 ? "1 worker: " : "\(workers.count) workers: ") + workers.joined(separator: ", "))
        }
        return words.joined(separator: ", ")
    }

    var body: some View {
        Group {
            if opensOnTap {
                Button {
                    open(false)
                } label: {
                    content
                }
                .buttonStyle(.plain)
            } else {
                // The list's selection takes the tap; VoiceOver's activate still opens it.
                content
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { open(false) }
            }
        }
        .glassSpatialListRow()
        .swipeActions(edge: .trailing) {
            Button("End", systemImage: "stop.circle", role: .destructive) { confirmingEnd = true }
        }
        .contextMenu {
            if let batch {
                Button(batch.openTitle, systemImage: "macwindow.badge.plus") { batch.open() }
                    .disabled(!batch.canOpen)
                if batch.canOpen, !batch.tabGroups.isEmpty {
                    Menu(batch.openInTitle, systemImage: "rectangle.stack.badge.plus") {
                        ForEach(batch.tabGroups) { group in
                            Button(group.title) { batch.openIn(group) }
                        }
                    }
                }
                Button(batch.endTitle, systemImage: "stop.circle", role: .destructive) { batch.end() }
            } else {
                if session.isOpenHere {
                    Button("Switch To", systemImage: openSymbol) { open(false) }
                } else {
                    Button("Open Here", systemImage: openSymbol) { open(false) }
                    // Into a window already open, as one more tab (the owner, 2026-10-15: "show
                    // existing tab groups. So I can open a new session into a group").
                    if session.attachment != nil, !tabGroups.isEmpty {
                        Menu("Open as Tab In", systemImage: "rectangle.stack.badge.plus") {
                            ForEach(tabGroups) { group in
                                Button(group.title) { openInTabGroup(group) }
                            }
                        }
                        .accessibilityIdentifier("active-running-open-in-\(session.id)")
                    }
                }
                // Taking over a session open here would detach this app's own window from it.
                if session.isAttachedElsewhere && !session.isOpenHere {
                    Button("Take Over", systemImage: "arrow.down.right.and.arrow.up.left") { open(true) }
                }
                Button("End Session…", systemImage: "stop.circle", role: .destructive) { confirmingEnd = true }
            }
        }
        .confirmationDialog("End \(session.title)?", isPresented: $confirmingEnd, titleVisibility: .visible) {
            Button("End Session", role: .destructive) {
                Task {
                    do { try await session.end() } catch { endFailure = error.localizedDescription }
                    await didEnd()
                }
            }
        } message: {
            Text("Everything running in it stops, on every device.")
        }
        .alert("Couldn't End the Session", isPresented: Binding(get: { endFailure != nil }, set: { if !$0 { endFailure = nil } })) {
        } message: {
            Text(endFailure ?? "")
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(spokenValue)
        .accessibilityHint(session.isOpenHere ? "Switches to this session"
                           : workers.isEmpty ? "Opens this session here" : "Opens this session here, with its workers")
        // A worker is heard with its driver's row, which opens it.
        .accessibilityHidden(isWorker)
        .accessibilityIdentifier("active-running-\(session.id)")
    }
}

/// A window or set over its sessions (`GlassActiveGroup`; the owner, 2026-12-02: "Window and Set should still be
/// present! … Just which device it's open on is the icon use"): its name, and its device's icon where "On iPhone" was
/// written. Another device's has Open, which opens its sessions here together; this device's has Show, and a set here
/// ends from it as its row did.
struct GlassActiveGroupRow: View {
    let group: GlassActiveGroup
    /// False where the list's selection takes the tap: a set here, in selection mode.
    var opensOnTap = true
    /// Switching to it: this device's own; nil for another device's.
    var show: (@MainActor () -> Void)?
    /// Opening another device's here, every session it holds that runs.
    let open: @MainActor () -> Void
    /// After this device's set closed or detached.
    var didClose: @MainActor () async -> Void = {}
    /// The set here, waiting on the question before it closes.
    @State private var asking: GlassOpenSession?

    /// How far its sessions sit in from it.
    static let tabIndent: CGFloat = 20

    private func close(_ here: GlassOpenSession) {
        var asked = false
        here.requestClose { asking = $0; asked = true }
        if !asked { Task { await didClose() } }
    }

    /// "Window on iPhone", "Set on this iPhone", "Window on this MacBook Pro and iPhone": what it is and where, for
    /// VoiceOver and the icons' help.
    private var place: String {
        let noun = group.device.groupNoun.capitalized
        let names = group.devices.map { $0.isHere ? "this \($0.name)" : $0.name }
        return "\(noun) on " + names.formatted(.list(type: .and))
    }

    var body: some View {
        if let here = group.openHere {
            // A set here ends as its row did: detached, its sessions running on.
            row
                .glassAttentionBar(here.wants)
                .swipeActions(edge: .trailing) {
                    Button(here.closeTitle, systemImage: here.closeSymbolName, role: .destructive) { close(here) }
                }
                .contextMenu {
                    Button("Switch To", systemImage: "arrow.right.circle") { here.activate() }
                    Button(here.closeTitle, systemImage: here.closeSymbolName, role: .destructive) { close(here) }
                }
                .glassAskingBeforeClosing($asking) { Task { await didClose() } }
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 10) {
            Image(systemName: "macwindow")
                .foregroundStyle(.secondary)
                .frame(width: 22)
            Text(group.name)
                .fontWeight(.semibold)
                .lineLimit(1)
            Spacer(minLength: 8)
            // An icon for each device it is open on: one window open on several, as its machines keep it (D113 phase 2).
            HStack(spacing: 4) {
                ForEach(group.devices) { device in
                    Image(systemName: device.symbolName)
                        .accessibilityIdentifier("active-group-device-\(device.symbolName)")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .help(place)
            if let show {
                Button("Show", action: show)
                    .buttonStyle(.borderless)
                    .disabled(!opensOnTap)
                    .help("Switch to this \(group.device.groupNoun)")
                    .accessibilityIdentifier("active-group-show-\(group.id.uuidString)")
            } else if !group.opens.isEmpty {
                Button("Open", action: open)
                    .buttonStyle(.borderless)
                    .disabled(!opensOnTap)
                    .help("Open this \(group.device.groupNoun)'s sessions together in a new window here")
                    .accessibilityIdentifier("active-group-open-\(group.id.uuidString)")
            }
        }
        .padding(.vertical, 2)
        .glassSpatialListRow()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(group.name)
        .accessibilityValue(place)
        .accessibilityIdentifier("active-group-\(group.id.uuidString)")
    }
}

/// A shell not in tmux in another device's window (`GlassActiveShell`): only that device can show it, so it is listed
/// in that window's group and opens nothing here.
struct GlassActiveShellRow: View {
    let shell: GlassActiveShell

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "apple.terminal")
                .foregroundStyle(.tertiary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(shell.title)
                    .lineLimit(1)
                Text(shell.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.secondary)
        .padding(.leading, GlassActiveGroupRow.tabIndent)
        .glassSpatialListRow()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("active-shell-\(shell.id.uuidString)")
    }
}

/// One live session. Choosing it switches to it; the swipe ends it.
struct GlassActiveSessionRow: View {
    let session: GlassOpenSession
    /// False where the list's selection takes the tap: a window that can be gathered, in selection mode.
    var opensOnTap = true
    /// A tab of a window or set, listed under it (2026-12-02): set in.
    var inGroup = false
    /// The line its machine gives its session, where it has one (`GlassActiveGroup.lines`): where it is and when used,
    /// as the same session's row says on another device, not the tab's own line ("Connects when opened").
    var line: String? = nil
    /// Its place in its group's tree of agents, and the name of the tab whose agent opened it, where that is listed
    /// over it: set in under it, as in its window's tab list. As bright as any, since it is chosen like any.
    var branch: GlassAgentTreeBranch = .none
    var leadTitle: String? = nil
    var didClose: @MainActor () async -> Void = {}
    /// A session whose ending would lose something, waiting on the question.
    @State private var asking: GlassOpenSession?

    private func close() {
        var asked = false
        session.requestClose { asking = $0; asked = true }
        if !asked { Task { await didClose() } }
    }

    private var subtitle: String? { line ?? session.subtitle }

    private func content(wants: GlassAttention?) -> some View {
        HStack(spacing: 10) {
            GlassSessionRowIcon(symbolName: session.symbolName, icon: session.icon, symbolStyle: AnyShapeStyle(.tint))
                .glassAgentTreeMark()
            VStack(alignment: .leading, spacing: 1) {
                Text(session.title)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.right.circle")
                .foregroundStyle(.tertiary)
        }
        .padding(.leading, leadTitle != nil ? GlassAgentTreeBranch.indent : 0)
        .glassAgentTreeLines(branch, reach: GlassRunningSessionRow.treeReach)
        .padding(.leading, inGroup ? GlassActiveGroupRow.tabIndent : 0)
        .contentShape(.rect)
        // What a terminal in it wants — its bell rang out of sight, its agent waits or finished: the bar at the row's
        // edge, as a Mac sidebar's tab has it (`GlassAttention`; the owner, 2026-11-15, on the iPhone: Active "doesn't
        // highlight which terminals need attention"; 2026-11-28: a bar, on every platform).
        .glassAttentionBar(wants)
    }

    var body: some View {
        // Read in the body, so the row follows its terminals as they ring, wait, finish and are seen.
        let wants = session.wants
        Group {
            if opensOnTap {
                Button {
                    session.activate()
                } label: {
                    content(wants: wants)
                }
                .buttonStyle(.plain)
            } else {
                // The list's selection takes the tap; VoiceOver's activate still switches to it.
                content(wants: wants)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { session.activate() }
            }
        }
        // A button row in a list is highlighted by the list; ours nested inside it (2026-09-28).
        .glassSpatialListRow()
        .swipeActions(edge: .trailing) {
            Button(session.closeTitle, systemImage: session.closeSymbolName, role: .destructive) { close() }
        }
        .contextMenu {
            Button("Switch To", systemImage: "arrow.right.circle") { session.activate() }
            // Held like a book, an iPhone Duo shows two pages (D93).
            GlassShowOnOtherPageButton { session.activate() }
            Button(session.closeTitle, systemImage: session.closeSymbolName, role: .destructive) { close() }
        }
        .glassAskingBeforeClosing($asking) { Task { await didClose() } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(session.title), \(subtitle ?? "")")
        .accessibilityValue([leadTitle.map { "worker of \($0)" }, wants?.word].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint("Switches to this session")
        .accessibilityIdentifier("active-session-\(session.id)")
    }
}

/// The detail column on a wide layout. Rows switch rather than select, so there is nothing to
/// detail; this says what the column is for instead of sitting blank — and while nothing is open,
/// offers the machines to connect to (`GlassActiveLauncher`).
struct GlassActiveConnectionsDetail: View {
    /// How a row is closed where this is read: a Mac mouse cannot swipe. And how several running
    /// sessions are chosen there (W13).
    static var closeHint: String {
        #if os(macOS)
        "Choose a session to switch to it. Right-click one to close it. ⌘-click running sessions to open several in one window."
        #else
        "Choose a session to switch to it. Swipe one to close it. Choose Select to open several running sessions together, or to gather terminal windows into one."
        #endif
    }

    let model: GlassShellModel

    var body: some View {
        let count = model.activeSessionCount()
        let launcher = model.activeLauncher()
        if count == 0, !launcher.isEmpty {
            GlassActiveLauncherPage(model: model, launcher: launcher)
        } else {
            ContentUnavailableView(
                count == 0 ? "Nothing Is Open" : "\(count) live",
                systemImage: "bolt.fill",
                description: Text(count == 0
                                  ? "Connect to a machine and it appears under Active while the session is live."
                                  : Self.closeHint))
                // On the headset a header with nothing to name, for the window's sidebar toggle (W33).
                .glassSpatialColumn("")
        }
    }
}

// MARK: - The bolt

public extension View {
    /// On the Mac, ends this view's toolbar with the ⚡ from the environment's route. **Apply it
    /// directly before the view's own `.toolbar`**: SwiftUI orders the inner modifier's items
    /// last, after the view's flexible spacer and its buttons. A window whose panes split their
    /// toolbar with a spacer — the database's — drew a ⚡ added at window level on the left,
    /// beside Back (2026-10-05, measured with an off-screen toolbar probe). Elsewhere: nothing.
    ///
    /// `isActive`: a window that keeps several panes alive and shows one must add the ⚡ from the
    /// shown pane only, as it adds that pane's own buttons, or there is a ⚡ per open tab.
    @ViewBuilder func glassActiveConnectionsLastInToolbar(isActive: Bool = true) -> some View {
        #if os(macOS)
        toolbar { if isActive { GlassActiveConnectionsToolbarContent() } }
        #else
        self
        #endif
    }
}

/// The ⚡ in a top toolbar: one control, one meaning, everywhere.
///
/// On a device with windows it brings the library window forward and opens Active there. On a
/// phone the session is dismissed first — `dismissCurrent`, the same closure the chrome uses for
/// its own back control — and the library, now on screen, opens Active. Nil `show` means the
/// composition root offered no destination, and the bolt is not drawn rather than drawn dead.
/// Where the ⚡ goes and what it dismisses first, handed down to the views whose toolbars end
/// with it (`glassActiveConnectionsLastInToolbar`).
public struct GlassActiveConnectionsRoute {
    public let show: GlassShowActiveConnections
    public let dismissCurrent: (@MainActor () -> Void)?
    public init(show: @escaping GlassShowActiveConnections, dismissCurrent: (@MainActor () -> Void)? = nil) {
        self.show = show
        self.dismissCurrent = dismissCurrent
    }
}

public extension EnvironmentValues {
    @Entry var glassActiveConnectionsRoute: GlassActiveConnectionsRoute? = nil
}

/// The ⚡ as toolbar content. Given no action, it takes the route from the environment.
public struct GlassActiveConnectionsToolbarContent: ToolbarContent {
    private let explicitShow: GlassShowActiveConnections?
    private let explicitDismiss: (@MainActor () -> Void)?
    @Environment(\.glassActiveConnectionsRoute) private var route
    #if os(macOS)
    /// The window's orb, when it can go into the dock (D95).
    @Environment(\.glassSessionOrb) private var orb
    #endif

    public init(show: GlassShowActiveConnections?, dismissCurrent: (@MainActor () -> Void)? = nil) {
        explicitShow = show
        explicitDismiss = dismissCurrent
    }

    /// From the environment's route.
    public init() {
        explicitShow = nil
        explicitDismiss = nil
    }

    private var show: GlassShowActiveConnections? { explicitShow ?? route?.show }
    private var dismissCurrent: (@MainActor () -> Void)? { explicitDismiss ?? route?.dismissCurrent }

    public var body: some ToolbarContent {
        #if os(macOS)
        // Shrink to Orb, before Show All Windows, in every window that can go into the orb dock
        // (D95): a database's, an editor's.
        if show != nil, orb != nil {
            ToolbarItem(placement: GlassActiveConnectionsToolbarModifier.placement) {
                GlassSessionOrbButton()
            }
        }
        // Show All Windows, beside the ⚡ in every window that carries it: one control, the same
        // everywhere (GlassShowAllWindows, 2026-10-13).
        if show != nil, GlassShowAllWindows.toggle != nil {
            ToolbarItem(placement: GlassActiveConnectionsToolbarModifier.placement) {
                GlassShowAllWindowsButton()
            }
        }
        #endif
        if let show {
            ToolbarItem(placement: GlassActiveConnectionsToolbarModifier.placement) {
                GlassActiveConnectionsBolt(show: show, dismissCurrent: dismissCurrent)
            }
        }
    }
}

/// The ⚡ that leaves a screen for Active: in a window's toolbar (`GlassActiveConnectionsToolbarContent`),
/// or wherever a screen has put its toolbar away — an iPhone Duo stood like a laptop has it in the
/// strip under the fold (D93).
public struct GlassActiveConnectionsBolt: View {
    private let show: GlassShowActiveConnections
    private let dismissCurrent: (@MainActor () -> Void)?
    @Environment(\.openWindow) private var openWindow

    public init(show: @escaping GlassShowActiveConnections, dismissCurrent: (@MainActor () -> Void)? = nil) {
        self.show = show
        self.dismissCurrent = dismissCurrent
    }

    /// The screen's route, from the environment.
    public init(route: GlassActiveConnectionsRoute) {
        self.init(show: route.show, dismissCurrent: route.dismissCurrent)
    }

    /// Holding the bolt: All Windows, leaving this screen first when a card is chosen. iPhone and
    /// iPad only so far.
    private static func allWindows(dismissCurrent: (@MainActor () -> Void)?) -> (@MainActor () -> Void)? {
        #if os(iOS)
        { GlassShowAllWindows.presentOverview(dismissCurrent: dismissCurrent) }
        #else
        nil
        #endif
    }

    public var body: some View {
        GlassActiveConnectionsButton(action: {
            if GlassWindowPresentation.canOpenWindows {
                openWindow.openConnections()
            } else {
                dismissCurrent?()
            }
            show()
        }, hold: Self.allWindows(dismissCurrent: GlassWindowPresentation.canOpenWindows ? nil : dismissCurrent))
    }
}

public struct GlassActiveConnectionsToolbarModifier: ViewModifier {
    /// **Always the trailing edge** (2026-10-05). On the Mac `.primaryAction` is the *leading*
    /// edge — the database window drew the ⚡ beside its back button, on the other side from every
    /// other window's. `.automatic` is the trailing group there, after the window's own items;
    /// elsewhere `.primaryAction` is already trailing.
    public static var placement: ToolbarItemPlacement {
        #if os(macOS)
        .automatic
        #else
        .primaryAction
        #endif
    }

    private let show: GlassShowActiveConnections?
    private let dismissCurrent: (@MainActor () -> Void)?
    @Environment(\.openWindow) private var openWindow

    public init(show: GlassShowActiveConnections?, dismissCurrent: (@MainActor () -> Void)? = nil) {
        self.show = show
        self.dismissCurrent = dismissCurrent
    }

    public func body(content: Content) -> some View {
        content.toolbar { GlassActiveConnectionsToolbarContent(show: show, dismissCurrent: dismissCurrent) }
            #if os(iOS)
            .modifier(GlassScreenExit(dismissCurrent: GlassWindowPresentation.canOpenWindows ? nil : dismissCurrent))
            #endif
    }
}

#if os(iOS)
/// While a screen is shown, how All Windows leaves it before opening another session — the pull
/// from its top bar has no ⚡ to ask (`GlassShowAllWindows.noteScreen`).
private struct GlassScreenExit: ViewModifier {
    let dismissCurrent: (@MainActor () -> Void)?
    @State private var token: UUID?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard token == nil, let dismissCurrent else { return }
                token = GlassShowAllWindows.noteScreen(leaving: dismissCurrent)
            }
            .onDisappear {
                if let token { GlassShowAllWindows.forgetScreen(token) }
                token = nil
            }
    }
}
#endif

/// The bolt itself, so the library's own toolbar can draw the same control without the
/// window-or-dismiss decision — it is already where the bolt goes.
public struct GlassActiveConnectionsButton: View {
    private let action: () -> Void
    private let hold: (@MainActor () -> Void)?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.glassActiveConnectionsRoute) private var route
    #if os(visionOS)
    @Environment(\.openImmersiveSpace) private var openImmersiveSpace
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace
    /// Settings ▸ Appearance ▸ Show All Windows ▸ Opens: around the person rather than in a window.
    @AppStorage(GlassAllWindowsAround.opensAroundKey, store: GlassUITestRun.settingsDefaults) private var opensAround = false
    #endif
    /// The hold opened All Windows, so the release that ends it is not also a tap.
    @State private var held = false

    /// - Parameter hold: what holding the bolt does, on iPhone and iPad: All Windows, by default
    ///   leaving the screen through the environment's route when a card is chosen.
    public init(action: @escaping () -> Void, hold: (@MainActor () -> Void)? = nil) {
        self.action = action
        self.hold = hold
    }

    public var body: some View {
        Button {
            if held {
                held = false
                return
            }
            #if os(iOS)
            if GlassAllWindowsPull.shared.tapEndsHold() { return }
            #endif
            #if os(visionOS)
            // Every bolt on the headset brings the one Connections window forward (a `Window`
            // scene there, so this reuses it) and opens Active in it. The desktop's control-bar
            // bolt only asked for Active, which did nothing while Connections was closed
            // (2026-09-29).
            openWindow.openConnections()
            #endif
            action()
        } label: {
            Label("Active Connections", systemImage: "bolt.fill")
        }
        // Not on Vision Pro, where every ⚡ is a toolbar item or in an icon-only ornament, and the
        // toolbar draws a label as its icon itself. Set here, the style made the bolt a narrower
        // item than its neighbours in Apple's bottom ornament (W31).
        #if !os(visionOS)
        .labelStyle(.iconOnly)
        #endif
        #if os(iOS)
        // Holding it opens All Windows (the owner, 2026-10-14: "everything other than Mac can
        // still use the lightning bolt hold pattern"). The tap is still Active. The hold is the
        // window's (`GlassAllWindowsPull`), which knows a bolt by its accessibility identifier,
        // or, where SwiftUI draws the button itself, by the view behind it.
        .background { GlassBoltProbe() }
        .accessibilityAction(named: "Show All Windows") { showAllWindows() }
        .help("Active connections. Hold for All Windows.")
        #elseif os(visionOS)
        // On the headset a pinch held.
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
            held = true
            showAllWindows()
            // The release usually follows within a second; if the presentation cancelled it, the
            // next tap is a tap again.
            Task { try? await Task.sleep(for: .seconds(1.5)); held = false }
        })
        .accessibilityAction(named: "Show All Windows") { showAllWindows() }
        .help("Active connections. Hold for All Windows.")
        #else
        .help("Active connections")
        #endif
        .accessibilityIdentifier("active-connections-bolt")
    }

    #if os(iOS)
    private func showAllWindows() {
        if let hold { hold() } else { GlassShowAllWindows.presentOverview(dismissCurrent: route?.dismissCurrent) }
    }
    #elseif os(visionOS)
    private func showAllWindows() {
        GlassAllWindowsAround.show(around: opensAround, openWindow: openWindow, open: openImmersiveSpace,
                                   dismiss: dismissImmersiveSpace)
    }
    #endif
}

public extension View {
    /// See `GlassActiveConnectionsToolbarModifier`.
    func glassActiveConnectionsToolbar(show: GlassShowActiveConnections?,
                                       dismissCurrent: (@MainActor () -> Void)? = nil) -> some View {
        modifier(GlassActiveConnectionsToolbarModifier(show: show, dismissCurrent: dismissCurrent))
    }
}
