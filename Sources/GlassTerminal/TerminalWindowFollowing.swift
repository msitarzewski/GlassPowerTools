//
//  TerminalWindowFollowing.swift
//  Glass Power Tools — GlassTerminal
//
//  Windows that follow each other (D113 phase 2, 2026-12-02). The owner, of his iPhone's Active beside his Mac's: "is
//  iPhone out of sync? … note how each device is separate?" Each device's copy of a window was its own, made when it
//  was opened and changed by nothing after. He chose where a window lives: "Less than Mac leads, but more the tmux host
//  leads". So a window is kept on the sessions it holds, on the machine they run on (`TerminalTmux.windowOption`): the
//  window, each session's place in it, the window's given name. Every device reads it there and writes it there.
//
//  For each window here, three things are compared: what it holds now, what its machines say, and what the two last
//  agreed. What changed here since is written to the machines: a tab added or moved in, a tab closed (closed out of
//  the window everywhere; its session runs on), the tabs reordered, the window renamed. What changed on the machines is
//  done here: tabs brought in, tabs closed, reordered, renamed. Before anything is agreed — a launch — the machines'
//  word wins, and a session no window has yet is claimed for the window holding it (`mayClaim`). A tab that arrived in
//  a window since the last pass, not brought by following, is this device's doing, whatever its session says.
//
//  Pure: what is written and what is done here are tested without a machine or a screen. The pass that asks the
//  machines and does it is `TerminalWorkerFollower`'s.
//

import Foundation

/// A tmux session wherever it runs: its saved server (nil for this Mac's own tmux) and its name.
struct TerminalFollowedSession: Hashable, Sendable, CustomStringConvertible {
    var machine: UUID?
    var name: String

    init(machine: UUID?, name: String) {
        self.machine = machine
        self.name = name
    }

    var description: String { "\(machine.map { String($0.uuidString.prefix(4)) } ?? "here"):\(name)" }
}

enum TerminalWindowFollowing {
    /// A tab being brought in or closed here is waited for this long before it is taken as not happening.
    static let settleTime: TimeInterval = 60
    /// A session that couldn't be brought into a window here (the window full) isn't tried again for this long.
    static let declineTime: TimeInterval = 600
    /// A session in no window, shown here since the launch, is claimed for this window after this long when its machine
    /// has no Glass of its own; when it has (a Mac), after `ownersClaimTime`, so that Mac claims its windows' first.
    static let claimTime: TimeInterval = 30
    static let ownersClaimTime: TimeInterval = 120
    /// A session made this recently is a tab just opened, claimed at once by the window holding it.
    static let newSessionTime: TimeInterval = 120

    /// A window or set here.
    struct Window: Equatable, Sendable {
        /// Its id here: a Mac window's, a workgroup's.
        var id: UUID
        /// Its terminals in tmux, in its order.
        var tabs: [Tab]
        /// The name it was given here; nil for none.
        var givenName: String?

        init(id: UUID, tabs: [Tab], givenName: String?) {
            self.id = id
            self.tabs = tabs
            self.givenName = givenName
        }
    }

    /// A terminal of a window here, in tmux.
    struct Tab: Equatable, Sendable {
        var session: TerminalFollowedSession
        /// When tmux made the session, where this terminal knows.
        var created: Int?

        init(_ session: TerminalFollowedSession, created: Int? = nil) {
            self.session = session
            self.created = created
        }
    }

    /// What a machine said runs there.
    struct Machine: Sendable {
        var sessions: [TerminalTmux.Session]
        /// A Glass app of its own runs there (a Mac): it claims its own windows' sessions, so another device waits.
        var keepsItsOwn: Bool
        /// That app's run, when it runs (`TerminalCoordinationGrant.run`): what a request from here to allow a tab names.
        var appRun: String?

        init(sessions: [TerminalTmux.Session], keepsItsOwn: Bool, appRun: String? = nil) {
            self.sessions = sessions
            self.keepsItsOwn = keepsItsOwn
            self.appRun = appRun
        }
    }

    /// What a window here and its machines last agreed: the window it is, its sessions in order, its name.
    struct Agreed: Equatable, Sendable {
        var window: UUID
        var sessions: [TerminalFollowedSession]
        var name: String?
    }

    /// What following remembers between passes.
    struct State: Equatable, Sendable {
        var agreed: [UUID: Agreed] = [:]
        /// Each window's sessions at the last pass: one that wasn't there then, and wasn't brought, arrived here.
        var lastSeen: [UUID: Set<TerminalFollowedSession>] = [:]
        /// Sessions that arrived in a window here and haven't been looked at yet (their machine didn't answer, or their
        /// session isn't listed yet, the tab still connecting): still this device's doing when they are.
        var arrivals: [UUID: Set<TerminalFollowedSession>] = [:]
        /// Sessions a window here held as a copy at the last pass, followed in another window here.
        var copies: [UUID: Set<TerminalFollowedSession>] = [:]
        /// Windows here whose claims are written and not read back yet: their name isn't on the machines yet.
        var claiming: Set<UUID> = []
        /// Sessions being brought into a window here, by window, since when.
        var adding: [UUID: [TerminalFollowedSession: Date]] = [:]
        /// Sessions being closed out of a window here, by window, since when.
        var closing: [UUID: [TerminalFollowedSession: Date]] = [:]
        /// Sessions a window here couldn't take, since when (`declineTime`).
        var declined: [TerminalFollowedSession: Date] = [:]
        /// Sessions in no window shown here, since when they were first seen so (`claimTime`).
        var unclaimedSince: [TerminalFollowedSession: Date] = [:]
        /// A pass has run since the launch: before it, nothing here is this device's doing.
        var hasPassed = false
        /// When tmux made each session a window here held or agreed at the last pass, as its machine listed it then. A
        /// session listed now under one of those names, made at another moment, is another session: tmux gives the
        /// next session made the name of one that ended, so an agent closing a tab and opening another in one step,
        /// between two passes, gets the closed one's name. Remembered as that tab, the new one wasn't arrived here, had
        /// no place on its session, and was put last, its place never written (the owner, 2026-12-16: "the top tab
        /// spawns a new one and it shows up in the middle or at the bottom").
        var made: [UUID: [TerminalFollowedSession: Int]] = [:]
    }

    /// What to keep on one session, on its machine.
    struct Keep: Equatable {
        var session: TerminalFollowedSession
        var keep: TerminalTmux.WindowKeep
    }

    /// One pass's work.
    struct Plan: Equatable {
        /// What to keep on each machine's sessions.
        var keeps: [Keep] = []
        /// Sessions to bring into each window here, in the window's order.
        var add: [UUID: [TerminalFollowedSession]] = [:]
        /// Sessions to close out of each window here.
        var close: [UUID: [TerminalFollowedSession]] = [:]
        /// Each window's followed sessions in their order, where that differs from here or a tab is being brought.
        var order: [UUID: [TerminalFollowedSession]] = [:]
        /// A window here to rename: its given name, or nil for none.
        var rename: [UUID: String?] = [:]
        /// Sessions a window here shows in more than one tab: each tab on one after the first closes (`extraCopies`),
        /// its session running on.
        var extras: [UUID: Set<TerminalFollowedSession>] = [:]
        /// The window each window here is, where it is one (for the shared layout and Active).
        var shared: [UUID: UUID] = [:]
        /// What is remembered once the keeping is written.
        var state = State()
        /// When the pass ran.
        var now = Date.distantPast

        /// What to keep, by machine (nil: this Mac's own tmux).
        var keepsByMachine: [UUID?: [TerminalTmux.WindowKeep]] {
            Dictionary(grouping: keeps, by: \.session.machine).mapValues { $0.map(\.keep) }
        }

        /// What is remembered when `failed` machines refused what was kept there: each window that wrote there goes
        /// back to what it had agreed and had seen, so the change is found and written again next pass.
        func settled(after failed: Set<UUID?>, previous: State) -> State {
            guard !failed.isEmpty else { return state }
            var settled = state
            for (window, machines) in writes where !machines.isDisjoint(with: failed) {
                settled.agreed[window] = previous.agreed[window]
                settled.lastSeen[window] = previous.lastSeen[window]
                // With what it had seen, so a session made again under a name it knew is still found to be new.
                settled.made[window] = previous.made[window]
                settled.arrivals[window] = previous.arrivals[window]
                // A tab brought in and done with this pass would otherwise read as arrived here next pass; one this pass
                // is bringing is still on its way. One given up on stays given up on.
                let earlier = (previous.adding[window] ?? [:]).filter { now.timeIntervalSince($0.value) < settleTime }
                let adding = earlier.merging(state.adding[window] ?? [:]) { _, now in now }
                settled.adding[window] = adding.isEmpty ? nil : adding
            }
            return settled
        }

        /// The machines each window here wrote to.
        var writes: [UUID: Set<UUID?>] = [:]
    }

    // MARK: The pass

    /// What one pass writes and does.
    /// - Parameters:
    ///   - windows: this device's windows and sets, in the order they were made.
    ///   - machines: what each machine that answered said, by its saved server (nil: this Mac's own tmux). A
    ///     machine missing here changes nothing for its sessions.
    ///   - state: what the last pass left; empty at a launch.
    ///   - resting: windows here not followed for now, whose state is kept for when they are again (a Vision Pro
    ///     window closed by hand, its terminals running on): back, they are as they were, not new, so what changed
    ///     elsewhere meanwhile is done in them rather than undone.
    static func plan(windows: [Window], machines: [UUID?: Machine], state given: State, now: Date,
                     resting: Set<UUID> = []) -> Plan {
        var plan = Plan()
        // A session made again under a name a window here knew is new to it (`State.made`).
        let previous = forgettingRemade(given, machines: machines)
        var state = previous
        let here = Set(windows.map(\.id)).union(resting)
        state.agreed = state.agreed.filter { here.contains($0.key) }
        state.made = state.made.filter { here.contains($0.key) }
        state.adding = state.adding.filter { here.contains($0.key) }
        state.closing = state.closing.filter { here.contains($0.key) }
        state.lastSeen = state.lastSeen.filter { here.contains($0.key) }
        state.arrivals = state.arrivals.filter { here.contains($0.key) }
        state.copies = state.copies.filter { here.contains($0.key) }
        state.claiming = state.claiming.filter { here.contains($0) }
        state.declined = state.declined.filter { now.timeIntervalSince($0.value) < declineTime }
        // The first pass since the launch: nothing here is this device's doing yet.
        let firstPass = !previous.hasPassed
        let shownAnywhere = Set(windows.flatMap { $0.tabs.map(\.session) })

        func listed(_ session: TerminalFollowedSession, _ created: Int? = nil) -> TerminalTmux.Session? {
            machines[session.machine]?.sessions.first { $0.isSession(session.name, created: created) }
        }
        func answered(_ session: TerminalFollowedSession) -> Bool { machines[session.machine] != nil }
        func place(_ session: TerminalFollowedSession) -> TerminalTmux.WindowPlace? { listed(session)?.window }

        // Which window each one here is: what it agreed; else the one most of its sessions are kept in; else its own.
        // Two here can't be one: at a launch the second is a copy opened twice, left as it is; later, a window nothing
        // in which was there before it arrived (Move to New Window) is its own. Of two, the one holding more of the
        // window's sessions is it, so a copy holding one of them can't take it and close the rest.
        var sharedByWindow: [UUID: UUID] = [:]
        var taken = Set<UUID>()
        var derived: [UUID: (id: UUID, count: Int)] = [:]
        for window in windows where state.agreed[window.id] == nil {
            derived[window.id] = derivedWindow(window, listed: { listed($0, $1) })
        }
        func holding(_ window: Window) -> Int { derived[window.id]?.count ?? 0 }
        let unagreed: [Window] = windows.enumerated().filter { state.agreed[$0.element.id] == nil }
            .sorted { first, second in
                holding(first.element) != holding(second.element)
                    ? holding(first.element) > holding(second.element) : first.offset < second.offset
            }
            .map { $0.element }
        let ordered = windows.filter { state.agreed[$0.id] != nil } + unagreed
        for window in ordered {
            var shared = state.agreed[window.id]?.window ?? derived[window.id]?.id ?? window.id
            if taken.contains(shared) {
                let isNew = previous.lastSeen[window.id].map { $0.isSubset(of: previous.arrivals[window.id] ?? []) } ?? true
                guard !firstPass, isNew, !taken.contains(window.id) else { continue }
                shared = window.id
            }
            taken.insert(shared)
            sharedByWindow[window.id] = shared
        }

        // A session open in two windows here follows in one: the window it is kept for, else the one that agreed it,
        // else the first. The other copy is left as it is, neither closed nor written.
        var followedIn: [TerminalFollowedSession: UUID] = [:]
        var holders: [TerminalFollowedSession: [UUID]] = [:]
        for window in ordered {
            for session in Set(window.tabs.map { $0.session }) { holders[session, default: []].append(window.id) }
        }
        for (session, ids) in holders where ids.count > 1 {
            let kept = place(session)?.windowID
            followedIn[session] = ids.first { kept != nil && sharedByWindow[$0] == kept }
                ?? ids.first { state.agreed[$0]?.sessions.contains(session) == true }
                ?? ids[0]
        }

        // Two saved servers reaching one tmux (two entries for one host; a Mac's own tmux and its own SSH entry) list
        // the same sessions, each made at the same moment: a session kept there is one session, not one per entry.
        let answeredMachines = machines.keys.sorted { ($0?.uuidString ?? "") < ($1?.uuidString ?? "") }
        var tmuxOf: [UUID?: Int] = [:]
        var heads: [UUID?] = []
        for machine in answeredMachines {
            if let index = heads.firstIndex(where: { sameTmux(machines[$0]!, machines[machine]!) }) {
                tmuxOf[machine] = index
            } else {
                tmuxOf[machine] = heads.count
                heads.append(machine)
            }
        }

        // Every window's sessions kept for it, in their places: one tmux's once, by the entry it is shown here by, else
        // by the first entry reaching it.
        var keptFor: [UUID: [(session: TerminalFollowedSession, place: Int, created: Int, name: String?)]] = [:]
        var keptAt: [UUID: [String: Int]] = [:]
        for machine in answeredMachines {
            for session in machines[machine]!.sessions {
                guard case .window(let id, let place) = session.window else { continue }
                let followed = TerminalFollowedSession(machine: machine, name: session.name)
                let key = "\(tmuxOf[machine] ?? -1):\(session.name)"
                if let index = keptAt[id]?[key] {
                    if shownAnywhere.contains(followed), !shownAnywhere.contains(keptFor[id]![index].session) {
                        keptFor[id]![index].session = followed
                    }
                    continue
                }
                keptAt[id, default: [:]][key] = keptFor[id]?.count ?? 0
                keptFor[id, default: []].append((followed, place, session.created ?? 0, session.windowName))
            }
        }
        func keptSorted(_ shared: UUID) -> [(session: TerminalFollowedSession, place: Int, created: Int, name: String?)] {
            (keptFor[shared] ?? []).sorted { ($0.place, $0.created, $0.session.name) < ($1.place, $1.created, $1.session.name) }
        }

        for window in windows {
            // A session in two tabs here is one, in the first's place: written twice, the second place won, and every
            // tab after the first copy moved on every device (`Plan.extras`).
            var once = Set<TerminalFollowedSession>()
            let tabsHere = window.tabs.map(\.session).filter { followedIn[$0].map { $0 == window.id } ?? true }
                .filter { once.insert($0).inserted }
            let seenBefore = previous.lastSeen[window.id]
            let waiting = previous.arrivals[window.id] ?? []
            var adding = state.adding[window.id] ?? [:]
            var lookedAt = Set<TerminalFollowedSession>()
            // Closed by following in another window here, and held here as a copy at the last pass: it hasn't arrived,
            // it was there. (One opened here since, from Active, has.)
            let closedElsewhere = Set(previous.closing.filter { $0.key != window.id }.values.flatMap(\.keys))
                .intersection(previous.copies[window.id] ?? [])
            /// Arrived in this window since the last pass, and not brought by following: this device's doing. One that
            /// arrived while it couldn't be looked at still is.
            func arrivedHere(_ session: TerminalFollowedSession) -> Bool {
                !firstPass && (seenBefore?.contains(session) != true || waiting.contains(session)) && adding[session] == nil
                    && !closedElsewhere.contains(session)
            }
            defer {
                state.lastSeen[window.id] = Set(tabsHere)
                let copies = Set(window.tabs.map(\.session)).subtracting(tabsHere)
                state.copies[window.id] = copies.isEmpty ? nil : copies
                let pending = tabsHere.filter { arrivedHere($0) && !lookedAt.contains($0) }
                state.arrivals[window.id] = pending.isEmpty ? nil : Set(pending)
                // When tmux made what it holds and agreed, as listed now; as it was where the machine didn't answer.
                var made: [TerminalFollowedSession: Int] = [:]
                for session in Set(tabsHere).union(state.agreed[window.id]?.sessions ?? []) {
                    if answered(session) {
                        if let created = listed(session)?.created { made[session] = created }
                    } else if let created = previous.made[window.id]?[session] {
                        made[session] = created
                    }
                }
                state.made[window.id] = made.isEmpty ? nil : made
            }
            guard let shared = sharedByWindow[window.id] else { continue }
            let agreed = state.agreed[window.id]
            // A window none of whose machines answered: as it was.
            let machinesOfWindow = Set(tabsHere.map(\.machine) + (agreed?.sessions.map(\.machine) ?? []))
            guard machinesOfWindow.isEmpty || machinesOfWindow.contains(where: { machines[$0] != nil }) else {
                if agreed != nil { plan.shared[window.id] = shared }
                continue
            }
            // A running session shown in two tabs here: the copies close, the session running on (the owner,
            // 2026-12-16, of a Vision Pro window holding most of its sessions twice: "All of my windows in here are
            // double tabs?").
            let copies = Set(extraCopies(window.tabs, of: Set(window.tabs.map(\.session)), key: { $0 }).map(\.session))
                .filter { answered($0) && listed($0) != nil }
            if !copies.isEmpty { plan.extras[window.id] = copies }
            var closing = state.closing[window.id] ?? [:]
            let createdHere = Dictionary(window.tabs.map { ($0.session, $0.created) }, uniquingKeysWith: { first, _ in first })

            // Brought in and not there in time: declined for a while. Closed and gone, or not in time: done.
            for (session, since) in adding where now.timeIntervalSince(since) >= settleTime {
                adding[session] = nil
                if !tabsHere.contains(session) { state.declined[session] = now }
            }
            for (session, since) in closing where !tabsHere.contains(session) || now.timeIntervalSince(since) >= settleTime {
                closing[session] = nil
            }
            /// Kept for this window's own id, which another is now: claimed here as this window before it was that
            /// one (two devices' claims crossing). This device's, written as the window it is now.
            func claimedHere(_ session: TerminalFollowedSession) -> Bool {
                shared != window.id && place(session)?.windowID == window.id
            }

            // The window's sessions here following looks at: on a machine that answered, running there, not being
            // closed. Those no window has wait to be claimed, unless they arrived here.
            var looked: [TerminalFollowedSession] = []
            var claims: [TerminalFollowedSession] = []
            for session in tabsHere where closing[session] == nil && answered(session) {
                guard let tmux = listed(session, createdHere[session] ?? nil) else { continue }
                if tmux.window == nil, agreed?.sessions.contains(session) != true, !arrivedHere(session) {
                    let since = state.unclaimedSince[session] ?? now
                    state.unclaimedSince[session] = since
                    if mayClaim(session, tmux: tmux, keepsItsOwn: machines[session.machine]?.keepsItsOwn ?? true,
                                unclaimedFor: now.timeIntervalSince(since), now: now) {
                        claims.append(session)
                        state.unclaimedSince[session] = nil
                    }
                    continue
                }
                looked.append(session)
            }
            lookedAt = Set(looked)
            // At a first look, those not kept for this window yet: one kept for it already is where it was put.
            let ownHere = looked.filter { (arrivedHere($0) && place($0)?.windowID != shared) || claimedHere($0) }
            let ownSet = Set(ownHere)

            let kept = keptSorted(shared)
            let keptThere = kept.map(\.session)
            let nameThere = kept.lazy.compactMap(\.name).first
            let lookedSet = Set(looked)

            var target: [TerminalFollowedSession]
            var name: String?
            var keeps: [Keep] = []
            var closingNow: [TerminalFollowedSession] = []
            var bringing: [TerminalFollowedSession] = []
            var renameHere = false
            /// Every place in the window written from here, so what is claimed goes after them.
            var changedHere = false
            /// How many places were written from here, the window's own and those kept beside them (`writing`).
            var placesWritten = 0

            if let agreed {
                // Agreed before: what changed here is written, what changed there is done here.
                let base = agreed.sessions
                let baseSet = Set(base)
                // Added here: arrived since the last pass (opened here, moved in from another window or from none, or
                // new), even one kept for this window already by another device as it arrived here too (an agent's
                // worker): where it goes here is this device's word. And one claimed here as this window's own id.
                let added = looked.filter { (arrivedHere($0) && !baseSet.contains($0)) || claimedHere($0) }
                let addedSet = Set(added)
                // Closed here: agreed, here no more and in no other window here, still running and kept for this one.
                let closedHere = base.filter { session in
                    !lookedSet.contains(session) && !shownAnywhere.contains(session) && adding[session] == nil
                        && answered(session) && listed(session) != nil && place(session)?.windowID == shared
                }
                // Moved or closed elsewhere: here, not just arrived, and kept now in another window or in none.
                let movedAway = looked.filter { session in
                    guard !addedSet.contains(session), adding[session] == nil, let place = place(session) else { return false }
                    return place.windowID != shared
                }
                // A copy here of an agreed session another window here follows now, kept for that one: it moved while
                // this window wasn't looking (resting, on Vision Pro). Left, it would stop that window's close being
                // written, then read as arrived here.
                let movedAwayCopies = window.tabs.map(\.session).filter { session in
                    guard !tabsHere.contains(session), baseSet.contains(session), adding[session] == nil,
                          closing[session] == nil, let other = followedIn[session], other != window.id,
                          let otherShared = sharedByWindow[other] else { return false }
                    return place(session)?.windowID == otherShared
                }
                let movedAwaySet = Set(movedAway)
                let staying = looked.filter { !movedAwaySet.contains($0) }
                let stayingSet = Set(staying)
                let arriving = keptThere.filter { session in
                    !stayingSet.contains(session) && !baseSet.contains(session) && !shownAnywhere.contains(session)
                        && state.declined[session] == nil && adding[session] == nil
                }
                // A tab being brought in isn't in its place yet: its order is the machines', not a change here.
                let settled = staying.filter { adding[$0] == nil && !addedSet.contains($0) && baseSet.contains($0) }
                let settledSet = Set(settled)
                let reorderedHere = settled != base.filter { settledSet.contains($0) }
                let renamedHere = window.givenName != agreed.name
                changedHere = !added.isEmpty || !closedHere.isEmpty || reorderedHere || renamedHere

                if changedHere {
                    // This device's word: its order, its name, what it added; what arrives there goes last.
                    target = staying + arriving
                    name = renamedHere ? window.givenName : (nameThere ?? agreed.name)
                    renameHere = !renamedHere && name != window.givenName
                    // Every place written again, those arriving too, and those kept for it that aren't here, so no
                    // two share one.
                    let written = writing(target, kept: keptThere,
                                          leaving: Set(closedHere).union(closing.keys).union(movedAway))
                    for (index, session) in written.enumerated() {
                        keeps.append(Keep(session: session, keep: TerminalTmux.WindowKeep(
                            session: session.name, place: .window(shared, place: index), name: name)))
                    }
                    placesWritten = written.count
                    for session in closedHere {
                        keeps.append(Keep(session: session, keep: TerminalTmux.WindowKeep(
                            session: session.name, place: .noWindow, name: nil)))
                    }
                } else {
                    // The machines' word: their order and name. A session still being brought in waits where it was.
                    let keepingSet = stayingSet.union(arriving)
                    target = keptThere.filter { keepingSet.contains($0) }
                    for session in staying where !target.contains(session) { target.append(session) }
                    name = kept.isEmpty ? agreed.name : nameThere
                    renameHere = name != window.givenName
                }
                closingNow = movedAway + movedAwayCopies
                bringing = arriving
            } else {
                // A first look: the machines' word wins, but for tabs that arrived here since the last pass; sessions
                // no window has are claimed for this one.
                let mine = looked.filter { !ownSet.contains($0) && place($0)?.windowID == shared }
                closingNow = looked.filter { !ownSet.contains($0) && place($0)?.windowID != shared }
                let mineSet = Set(mine)
                bringing = keptThere.filter { session in
                    !mineSet.contains(session) && !shownAnywhere.contains(session) && state.declined[session] == nil
                        && adding[session] == nil
                }
                let keepingSet = mineSet.union(bringing)
                let keptHere = keptThere.filter { keepingSet.contains($0) }
                target = keptHere + ownHere
                if !kept.isEmpty, ownHere.isEmpty, !previous.claiming.contains(window.id) {
                    // A window the machines keep, nothing done to it here: their name, none if another device removed
                    // it (at a launch, or once its machines answer). Not one whose own claim is being read back: its
                    // name is written once agreed.
                    name = nameThere
                    renameHere = nameThere != window.givenName
                } else {
                    name = nameThere ?? (ownHere.isEmpty ? nil : window.givenName)
                    renameHere = nameThere != nil && nameThere != window.givenName
                }
                changedHere = !ownHere.isEmpty
                if changedHere {
                    // Something done here: the whole window written as it is here, what it brings last, and what
                    // is kept for it and not here in its place among them.
                    let written = writing(target, kept: keptThere, leaving: Set(closing.keys).union(closingNow))
                    for (index, session) in written.enumerated() {
                        keeps.append(Keep(session: session, keep: TerminalTmux.WindowKeep(
                            session: session.name, place: .window(shared, place: index), name: name)))
                    }
                    placesWritten = written.count
                }
            }
            // Claimed: last, each only where no window is kept yet — another device may have got there first.
            let start = changedHere ? placesWritten : (kept.map(\.place).max() ?? -1) + 1
            for (index, session) in claims.enumerated() {
                keeps.append(Keep(session: session, keep: TerminalTmux.WindowKeep(
                    session: session.name, place: .window(shared, place: start + index), name: nil, onlyIfUnset: true)))
            }
            target += claims
            if agreed == nil {
                // Nothing kept for it and nothing claimed: it is no window yet. Closing what belongs elsewhere stands.
                if target.isEmpty {
                    if !closingNow.isEmpty {
                        plan.close[window.id] = closingNow
                        for session in closingNow { closing[session] = now }
                    }
                    state.adding[window.id] = adding.isEmpty ? nil : adding
                    state.closing[window.id] = closing.isEmpty ? nil : closing
                    continue
                }
            }

            plan.shared[window.id] = shared
            plan.keeps += keeps
            if !keeps.isEmpty { plan.writes[window.id] = Set(keeps.map(\.session.machine)) }
            if !closingNow.isEmpty {
                plan.close[window.id] = closingNow
                for session in closingNow { closing[session] = now }
            }
            if !bringing.isEmpty {
                plan.add[window.id] = target.filter { bringing.contains($0) }
                for session in bringing { adding[session] = now }
            }
            // The order here, of what is followed, against the target's.
            let targetHere = target.filter { tabsHere.contains($0) && !closingNow.contains($0) }
            let targetHereSet = Set(targetHere)
            if !bringing.isEmpty || tabsHere.filter({ targetHereSet.contains($0) }) != targetHere {
                plan.order[window.id] = target
            }
            // Brought in, here, and in its place: done.
            for session in adding.keys where tabsHere.contains(session) && plan.order[window.id] == nil {
                adding[session] = nil
            }
            if renameHere { plan.rename[window.id] = .some(name) }
            state.adding[window.id] = adding.isEmpty ? nil : adding
            state.closing[window.id] = closing.isEmpty ? nil : closing
            // Claimed only where none was kept: another device may have got there first, so nothing is agreed until
            // the next pass reads which window it is.
            if keeps.contains(where: \.keep.onlyIfUnset) {
                state.claiming.insert(window.id)
                continue
            }
            state.claiming.remove(window.id)
            // A session whose machine didn't answer keeps its agreed place.
            var agreedSessions = target
            for (index, session) in (agreed?.sessions ?? []).enumerated() where !answered(session) && !agreedSessions.contains(session) {
                agreedSessions.insert(session, at: min(index, agreedSessions.count))
            }
            state.agreed[window.id] = Agreed(window: shared, sessions: agreedSessions, name: name)
        }
        state.unclaimedSince = state.unclaimedSince.filter { shownAnywhere.contains($0.key) && place($0.key) == nil }
        state.hasPassed = true
        plan.state = state
        plan.now = now
        return plan
    }

    /// Of a window's `items`, each on one of `sessions` after the first on it: a second tab on a session an earlier tab
    /// shows. One whose session was made at another moment is not: it is the terminal of a session that ended, which
    /// goes by itself.
    static func extraCopies<Item>(_ items: [Item], of sessions: Set<TerminalFollowedSession>,
                                  key: (Item) -> Tab?) -> [Item] {
        var first: [TerminalFollowedSession: Int?] = [:]
        var copies: [Item] = []
        for item in items {
            guard let tab = key(item), sessions.contains(tab.session) else { continue }
            guard let made = first[tab.session] else {
                first.updateValue(tab.created, forKey: tab.session)
                continue
            }
            if tab.created == nil || made == nil || tab.created == made { copies.append(item) }
        }
        return copies
    }

    /// `state` without what it remembers of each session its machine now lists under a name a window here knew, made
    /// at another moment (`State.made`): out of that window's agreed order, what it saw, what was arriving there and
    /// what was being closed out of it, and no longer declined or waited on. The session is then new where it shows.
    static func forgettingRemade(_ state: State, machines: [UUID?: Machine]) -> State {
        var state = state
        for (window, made) in state.made {
            let remade = Set(made.compactMap { session, created -> TerminalFollowedSession? in
                guard let now = machines[session.machine]?.sessions.first(where: { $0.name == session.name })?.created,
                      now != created else { return nil }
                return session
            })
            guard !remade.isEmpty else { continue }
            func without(_ sessions: Set<TerminalFollowedSession>?) -> Set<TerminalFollowedSession>? {
                sessions.map { $0.subtracting(remade) }.flatMap { $0.isEmpty ? nil : $0 }
            }
            state.agreed[window]?.sessions.removeAll { remade.contains($0) }
            state.lastSeen[window] = without(state.lastSeen[window])
            state.arrivals[window] = without(state.arrivals[window])
            state.copies[window] = without(state.copies[window])
            let closing = state.closing[window]?.filter { !remade.contains($0.key) }
            state.closing[window] = closing?.isEmpty == false ? closing : nil
            let kept = made.filter { !remade.contains($0.key) }
            state.made[window] = kept.isEmpty ? nil : kept
            for session in remade {
                state.declined[session] = nil
                state.unclaimedSince[session] = nil
            }
        }
        return state
    }

    /// The window most of a window's sessions are kept in, with how many it holds; nil when none is kept. A tie goes to
    /// the least id, not the first tab's, so two devices holding the same sessions in another order pick the same.
    static func derivedWindow(_ window: Window, listed: (TerminalFollowedSession, Int?) -> TerminalTmux.Session?)
        -> (id: UUID, count: Int)? {
        var counts: [UUID: Int] = [:]
        var first: [UUID] = []
        var counted = Set<TerminalFollowedSession>()
        // A session in two tabs here counts once.
        for tab in window.tabs where counted.insert(tab.session).inserted {
            guard let id = listed(tab.session, tab.created)?.window?.windowID else { continue }
            if counts[id] == nil { first.append(id) }
            counts[id, default: 0] += 1
        }
        var best: UUID?
        for id in first {
            guard let current = best else { best = id; continue }
            if counts[id]! > counts[current]! || (counts[id]! == counts[current]! && id.uuidString < current.uuidString) {
                best = id
            }
        }
        return best.map { ($0, counts[$0]!) }
    }

    /// Two machines' listings are one tmux's: some session is on both by name, and each such one was made at the same
    /// moment on both. Two hosts' sessions share names ("glass-1"), never with their creation to the second.
    static func sameTmux(_ first: Machine, _ second: Machine) -> Bool {
        let made = Dictionary(first.sessions.compactMap { session in session.created.map { (session.name, $0) } },
                              uniquingKeysWith: { earlier, _ in earlier })
        let both = second.sessions.filter { made[$0.name] != nil }
        return !both.isEmpty && both.allSatisfy { $0.created == made[$0.name] }
    }

    /// Whether this device claims a session no window has, shown here since the launch, for the window holding it. At
    /// once: this Mac's own tmux, or a session made just now (a tab just opened). Else once it has gone unclaimed a
    /// while: longer on a machine whose own Glass claims the sessions its windows hold, so it does first.
    static func mayClaim(_ session: TerminalFollowedSession, tmux: TerminalTmux.Session, keepsItsOwn: Bool,
                         unclaimedFor: TimeInterval, now: Date) -> Bool {
        if session.machine == nil { return true }
        if let created = tmux.created, now.timeIntervalSince1970 - TimeInterval(created) < newSessionTime { return true }
        return unclaimedFor >= (keepsItsOwn ? ownersClaimTime : claimTime)
    }

    /// What a window writes when it writes every place: `target`, as it is here, and with it each session kept for it
    /// that isn't here (one this device couldn't open, one another window here shows, one on its way), after the one
    /// before it on the machines, but those `leaving` it. Left out, they kept their old places under the ones written: a
    /// write that left out 7 of a window's 16 sessions left four places held twice, and the owner's Mac took that order at
    /// its next launch, each agent's tabs under another agent (2026-12-19).
    static func writing(_ target: [TerminalFollowedSession], kept: [TerminalFollowedSession],
                        leaving: Set<TerminalFollowedSession>) -> [TerminalFollowedSession] {
        var written = target
        var writtenSet = Set(target)
        var before: TerminalFollowedSession?
        for session in kept {
            if writtenSet.contains(session) {
                before = session
                continue
            }
            guard !leaving.contains(session) else { continue }
            let index = before.flatMap { written.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
            written.insert(session, at: index)
            writtenSet.insert(session)
            before = session
        }
        return written
    }

    /// Items rearranged so those `order` names take, in its order, the places they hold now; the rest stay where they
    /// are.
    static func arranged<Item>(_ items: [Item], key: (Item) -> TerminalFollowedSession?,
                               order: [TerminalFollowedSession]) -> [Item] {
        let rank = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let slots = items.indices.filter { key(items[$0]).flatMap { rank[$0] } != nil }
        let sorted = slots.map { items[$0] }.sorted { rank[key($0)!]! < rank[key($1)!]! }
        var result = items
        for (slot, item) in zip(slots, sorted) { result[slot] = item }
        return result
    }
}
