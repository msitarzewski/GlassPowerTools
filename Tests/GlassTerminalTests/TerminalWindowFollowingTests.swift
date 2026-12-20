import Foundation
import Testing
@testable import GlassTerminal

/// Windows that follow each other, kept on their sessions' machine (D113 phase 2, 2026-12-02): the options' words, the
/// commands that keep them, and what each device writes and does, pass by pass, against a simulated host.
@Suite("Windows that follow each other")
struct TerminalWindowFollowingTests {
    typealias Following = TerminalWindowFollowing
    typealias Place = TerminalTmux.WindowPlace

    static let shop = UUID(uuidString: "6F1C2A4E-0B8D-4A51-9A63-3E2F4C1D7B90")!
    static let other = UUID(uuidString: "11111111-2222-4333-8444-555555555555")!
    static let start = Date(timeIntervalSince1970: 1_800_000_000)
    /// When the host made every session: long before `start`, so none is a tab just opened.
    static let made = 1_790_000_000

    // MARK: The options

    @Test func placesReadAndWrite() {
        #expect(Place(optionValue: "6f1c2a4e-0b8d-4a51-9a63-3e2f4c1d7b90:3") == .window(Self.shop, place: 3))
        #expect(Place(optionValue: " none\n") == .noWindow)
        #expect(Place.window(Self.shop, place: 3).optionValue == "6f1c2a4e-0b8d-4a51-9a63-3e2f4c1d7b90:3",
                "written lowercased, as every device reads it")
        #expect(Place.noWindow.optionValue == "none")
        for unread in ["", "glass-1", "6f1c2a4e-0b8d-4a51-9a63-3e2f4c1d7b90", "6f1c2a4e-0b8d-4a51-9a63-3e2f4c1d7b90:-1",
                       "6f1c2a4e-0b8d-4a51-9a63-3e2f4c1d7b90:10000", "not-a-uuid:2"] {
            #expect(Place(optionValue: unread) == nil, "\(unread) is no place Glass wrote")
        }
    }

    @Test func keepingCommands() throws {
        let place = Place.window(Self.shop, place: 1)
        let arguments = try #require(TerminalTmux.windowArguments([
            .init(session: "glass-1", place: place, name: "Shop work;"),
            .init(session: "glass-2", place: .noWindow, name: "ignored"),
            .init(session: "bad:name", place: place, name: nil),
            .init(session: "glass-3", place: place, name: nil, onlyIfUnset: true),
            .init(session: "my work", place: place, name: nil, onlyIfUnset: true),
        ]))
        #expect(arguments == [
            "-u",
            "set-option", "-t", "=glass-1:", "@glass-window", "6f1c2a4e-0b8d-4a51-9a63-3e2f4c1d7b90:1", ";",
            "set-option", "-t", "=glass-1:", "@glass-window-name", "Shop work\\;", ";",
            "set-option", "-t", "=glass-2:", "@glass-window", "none", ";",
            "set-option", "-u", "-t", "=glass-2:", "@glass-window-name", ";",
            "if-shell", "-F", "-t", "=glass-3:", "#{?@glass-window,0,1}",
            "set-option -t =glass-3: @glass-window 6f1c2a4e-0b8d-4a51-9a63-3e2f4c1d7b90:1", ";",
            "set-option", "-t", "=my work:", "@glass-window", "6f1c2a4e-0b8d-4a51-9a63-3e2f4c1d7b90:1",
        ], "a name ends escaped; none takes the name away; a name tmux couldn't make is left out; a claim sets only where none was, unless its name would need quoting inside if-shell's command")
        #expect(TerminalTmux.windowArguments([.init(session: "bad:name", place: place, name: nil)]) == nil)
        let command = try #require(TerminalTmux.windowCommand([.init(session: "glass-1", place: place, name: nil)]))
        #expect(command.hasPrefix("sh -c "))
        #expect(command.contains("&& echo \(TerminalTmux.windowKeptMarker)"), "says when tmux took them all")
    }

    // MARK: A host and devices

    /// A machine's tmux: its sessions and what is kept on them.
    struct Host {
        var sessions: [TerminalTmux.Session]
        /// Refuses what is kept on it.
        var refuses = false

        init(_ names: [String], made: Int = TerminalWindowFollowingTests.made) {
            sessions = names.map {
                TerminalTmux.Session(name: $0, attachedClients: 1, windows: 1, lastActivity: nil, created: made)
            }
        }

        func machine(keepsItsOwn: Bool) -> Following.Machine {
            Following.Machine(sessions: sessions, keepsItsOwn: keepsItsOwn)
        }

        /// As tmux takes `TerminalTmux.windowArguments`; false when it refuses.
        mutating func take(_ keeps: [TerminalTmux.WindowKeep]) -> Bool {
            guard !refuses else { return false }
            for keep in keeps {
                guard let index = sessions.firstIndex(where: { $0.name == keep.session }) else { continue }
                if keep.onlyIfUnset {
                    if sessions[index].window == nil { sessions[index].window = keep.place }
                    continue
                }
                sessions[index].window = keep.place
                sessions[index].windowName = keep.place == .noWindow ? nil : keep.name
            }
            return true
        }

        func place(_ name: String) -> Place? { sessions.first { $0.name == name }?.window }
        func name(_ name: String) -> String? { sessions.first { $0.name == name }?.windowName }
    }

    /// A device: its windows, what following remembers, and the machine its sessions are on as it knows it (nil: a Mac's
    /// own tmux).
    struct Device {
        var windows: [Following.Window]
        var machine: UUID?
        var keepsItsOwn: Bool
        var state = Following.State()
        var lastPlan = Following.Plan()
        /// Windows here not followed for now (a Vision Pro window closed by hand).
        var resting: Set<UUID> = []

        init(machine: UUID?, keepsItsOwn: Bool = true, _ windows: [(UUID, [String], String?)]) {
            self.machine = machine
            self.keepsItsOwn = keepsItsOwn
            self.windows = windows.map { id, names, name in
                Following.Window(id: id, tabs: names.map { Following.Tab(.init(machine: machine, name: $0)) },
                                 givenName: name)
            }
        }

        func session(_ name: String) -> TerminalFollowedSession { .init(machine: machine, name: name) }

        func names(_ id: UUID) -> [String]? {
            windows.first { $0.id == id }?.tabs.map(\.session.name)
        }

        func givenName(_ id: UUID) -> String? { windows.first { $0.id == id }?.givenName }

        /// One pass: what it writes goes to the host (when the host answers), and what it says to do is done.
        @discardableResult
        mutating func pass(_ host: inout Host, at now: Date, hostAnswers: Bool = true, hostGlass: Bool = true) -> Following.Plan {
            let machines: [UUID?: Following.Machine] = hostAnswers ? [machine: host.machine(keepsItsOwn: hostGlass)] : [:]
            let plan = Following.plan(windows: windows.filter { !resting.contains($0.id) }, machines: machines,
                                      state: state, now: now, resting: resting)
            var failed = Set<UUID?>()
            for (machine, keeps) in plan.keepsByMachine where !host.take(keeps) { failed.insert(machine) }
            state = plan.settled(after: failed, previous: state)
            lastPlan = plan
            follow(plan)
            return plan
        }

        /// Does what a plan says, as the app does: closed, reordered, renamed, then brought in, last.
        mutating func follow(_ plan: Following.Plan) {
            for index in windows.indices {
                let id = windows[index].id
                if let closing = plan.close[id] { windows[index].tabs.removeAll { closing.contains($0.session) } }
                if let order = plan.order[id] {
                    windows[index].tabs = Following.arranged(windows[index].tabs, key: { $0.session }, order: order)
                }
                if let name = plan.rename[id] { windows[index].givenName = name }
                if let adding = plan.add[id] { windows[index].tabs += adding.map { Following.Tab($0) } }
                if let extras = plan.extras[id] {
                    let copies = Following.extraCopies(Array(windows[index].tabs.enumerated()), of: extras,
                                                       key: { $0.element })
                    let closing = Set(copies.map(\.offset))
                    windows[index].tabs = windows[index].tabs.enumerated().filter { !closing.contains($0.offset) }
                        .map(\.element)
                }
            }
            // A window closes with its last tab.
            windows.removeAll(where: \.tabs.isEmpty)
        }

        mutating func edit(_ id: UUID, _ change: (inout Following.Window) -> Void) {
            guard let index = windows.firstIndex(where: { $0.id == id }) else { return }
            change(&windows[index])
            if windows[index].tabs.isEmpty { windows.remove(at: index) }
        }
    }

    /// A Mac with one window, "Shop", holding its own sessions a, b and c, and a pass that has kept them.
    static func macKeepingShop() -> (Host, Device, Date) {
        var host = Host(["a", "b", "c"])
        var mac = Device(machine: nil, [(Self.shop, ["a", "b", "c"], "Shop")])
        var now = Self.start
        for _ in 0..<3 {
            mac.pass(&host, at: now)
            now += 8
        }
        return (host, mac, now)
    }

    // MARK: A launch

    @Test func theMacClaimsItsOwnWindowsAtOnceOnlyWhereNoneWas() {
        var host = Host(["a", "b", "c"])
        host.sessions[2].window = .window(Self.other, place: 0)
        var mac = Device(machine: nil, [(Self.shop, ["a", "b"], "Shop")])
        let plan = mac.pass(&host, at: Self.start)
        #expect(plan.keeps.map(\.keep) == [
            .init(session: "a", place: .window(Self.shop, place: 0), name: nil, onlyIfUnset: true),
            .init(session: "b", place: .window(Self.shop, place: 1), name: nil, onlyIfUnset: true),
        ], "its own tmux's sessions, claimed at the first pass, each only if no window has it yet")
        #expect(plan.state.agreed[Self.shop] == nil, "nothing agreed until a pass reads which window they are in")
        #expect(host.place("a") == .window(Self.shop, place: 0) && host.place("c") == .window(Self.other, place: 0))
        // The next pass reads them kept, and keeps the window's name with them.
        mac.pass(&host, at: Self.start + 8)
        #expect(mac.state.agreed[Self.shop]?.sessions.map(\.name) == ["a", "b"])
        mac.pass(&host, at: Self.start + 16)
        #expect(host.name("a") == "Shop" && host.name("b") == "Shop", "the name it was given, kept with the window")
        #expect(mac.names(Self.shop) == ["a", "b"], "nothing here changed")
    }

    @Test func anotherDeviceAtItsLaunchTakesTheHostsWord() {
        var (host, _, now) = Self.macKeepingShop()
        host.sessions.append(TerminalTmux.Session(name: "d", attachedClients: 0, windows: 1, lastActivity: nil,
                                                  created: Self.made, window: .window(Self.other, place: 0)))
        let macID = UUID()
        // The phone's copy drifted: c is missing, d is from another window, and it has no name.
        var phone = Device(machine: macID, [(UUID(), ["b", "a", "d"], nil)])
        let phoneWindow = phone.windows[0].id
        let plan = phone.pass(&host, at: now)
        #expect(plan.keeps.isEmpty, "a launch writes nothing over the host")
        #expect(plan.shared[phoneWindow] == Self.shop, "the window most of its tabs are kept in")
        #expect(plan.close[phoneWindow] == [phone.session("d")], "a tab another window holds is closed here")
        #expect(plan.add[phoneWindow] == [phone.session("c")], "a tab the window has there is brought in")
        #expect(plan.rename[phoneWindow] == .some("Shop"))
        now += 8
        phone.pass(&host, at: now)
        #expect(phone.names(phoneWindow) == ["a", "b", "c"], "in the host's order once the tab brought in is here")
        #expect(phone.givenName(phoneWindow) == "Shop")
        #expect(host.place("d") == .window(Self.other, place: 0), "the other window keeps its tab")
    }

    @Test func aCopyOpenedTwiceAtALaunchIsLeftAsItIs() {
        var (host, _, now) = Self.macKeepingShop()
        let first = UUID(), second = UUID()
        var phone = Device(machine: UUID(), [(first, ["a", "b", "c"], "Shop"), (second, ["a"], nil)])
        let plan = phone.pass(&host, at: now)
        #expect(plan.shared[first] == Self.shop && plan.shared[second] == nil)
        #expect(plan.close[second] == nil && plan.add[second] == nil)
        now += 8
        #expect(phone.pass(&host, at: now).shared[second] == nil, "and stays unfollowed")
    }

    // MARK: Claiming from another device

    @Test func anotherDeviceWaitsForTheHostsGlassButNotForATabJustOpened() {
        var host = Host(["a", "fresh"])
        host.sessions[1].created = Int(Self.start.timeIntervalSince1970) - 10
        var phone = Device(machine: UUID(), [(Self.shop, ["a", "fresh"], nil)])
        var now = Self.start
        var plan = phone.pass(&host, at: now)
        #expect(plan.keeps.map(\.session.name) == ["fresh"], "a session made just now is this window's at once")
        // An old session waits while the host runs a Glass of its own, which claims its windows' first.
        now += Following.claimTime + 1
        plan = phone.pass(&host, at: now)
        #expect(!plan.keeps.contains { $0.session.name == "a" })
        now = Self.start + Following.ownersClaimTime + 1
        plan = phone.pass(&host, at: now)
        #expect(plan.keeps.map(\.keep) == [.init(session: "a", place: .window(Self.shop, place: 1), name: nil,
                                                 onlyIfUnset: true)],
                "claimed in time, after the one already kept")
    }

    @Test func aHostWithNoGlassIsClaimedSooner() {
        var host = Host(["a"])
        var phone = Device(machine: UUID(), [(Self.shop, ["a"], nil)])
        phone.pass(&host, at: Self.start, hostGlass: false)
        let plan = phone.pass(&host, at: Self.start + Following.claimTime + 1, hostGlass: false)
        #expect(plan.keeps.map(\.session.name) == ["a"])
    }

    @Test func aClaimAnotherDeviceWonFollowsItsWindowAndClosesNothing() {
        var host = Host(["a"])
        host.sessions[0].created = Int(Self.start.timeIntervalSince1970) - 10
        var phone = Device(machine: UUID(), [(UUID(), ["a"], nil)])
        let phoneWindow = phone.windows[0].id
        // The phone reads a unclaimed; the Mac claims it for Shop before the phone's set-if-unset arrives.
        let machines: [UUID?: Following.Machine] = [phone.machine: host.machine(keepsItsOwn: true)]
        let plan = Following.plan(windows: phone.windows, machines: machines, state: phone.state, now: Self.start)
        #expect(plan.keeps.first?.keep.onlyIfUnset == true)
        _ = host.take([.init(session: "a", place: .window(Self.shop, place: 0), name: "Shop")])
        _ = host.take(plan.keepsByMachine[phone.machine] ?? [])
        phone.state = plan.state
        let next = phone.pass(&host, at: Self.start + 8)
        #expect(next.close[phoneWindow] == nil, "its tab stays: the window it was claimed for is this one")
        #expect(next.shared[phoneWindow] == Self.shop)
        #expect(phone.givenName(phoneWindow) == "Shop")
        #expect(host.place("a") == .window(Self.shop, place: 0))
    }

    // MARK: Changes here

    @Test func aTabAddedHereIsWrittenWithTheWindow() {
        var (host, mac, now) = Self.macKeepingShop()
        host.sessions.append(TerminalTmux.Session(name: "d", attachedClients: 1, windows: 1, lastActivity: nil,
                                                  created: Self.made))
        mac.edit(Self.shop) { $0.tabs.insert(Following.Tab(.init(machine: nil, name: "d")), at: 1) }
        let plan = mac.pass(&host, at: now)
        #expect(plan.keeps.map(\.keep) == ["a", "d", "b", "c"].enumerated().map {
            .init(session: $0.element, place: .window(Self.shop, place: $0.offset), name: "Shop")
        }, "every place written again, so no two share one")
        now += 8
        #expect(mac.pass(&host, at: now).keeps.isEmpty, "then it is agreed")
    }

    @Test func aTabClosedHereIsClosedOutOfTheWindowEverywhere() {
        var (host, mac, now) = Self.macKeepingShop()
        var phone = Device(machine: UUID(), [(UUID(), ["a", "b", "c"], "Shop")])
        let phoneWindow = phone.windows[0].id
        phone.pass(&host, at: now)
        mac.edit(Self.shop) { $0.tabs.removeAll { $0.session.name == "b" } }
        now += 8
        mac.pass(&host, at: now)
        #expect(host.place("b") == .noWindow && host.name("b") == nil, "its session runs on, in no window")
        #expect(host.place("c") == .window(Self.shop, place: 1))
        now += 8
        let plan = phone.pass(&host, at: now)
        #expect(plan.close[phoneWindow] == [phone.session("b")] && plan.keeps.isEmpty)
        #expect(phone.names(phoneWindow) == ["a", "c"])
    }

    @Test func aTabMovedBetweenWindowsHereIsTheOthersEverywhere() {
        var (host, mac, now) = Self.macKeepingShop()
        host.sessions.append(TerminalTmux.Session(name: "x", attachedClients: 1, windows: 1, lastActivity: nil,
                                                  created: Self.made))
        mac.windows.append(Following.Window(id: Self.other, tabs: [Following.Tab(.init(machine: nil, name: "x"))],
                                            givenName: nil))
        mac.pass(&host, at: now)
        now += 8
        mac.pass(&host, at: now)
        var phone = Device(machine: UUID(), [(UUID(), ["a", "b", "c"], "Shop"), (UUID(), ["x"], nil)])
        let (phoneShop, phoneOther) = (phone.windows[0].id, phone.windows[1].id)
        phone.pass(&host, at: now)
        // On the Mac, c is dragged from Shop into the other window.
        mac.edit(Self.shop) { $0.tabs.removeAll { $0.session.name == "c" } }
        mac.edit(Self.other) { $0.tabs.append(Following.Tab(.init(machine: nil, name: "c"))) }
        now += 8
        let plan = mac.pass(&host, at: now)
        #expect(host.place("c") == .window(Self.other, place: 1))
        #expect(!plan.keeps.contains { $0.keep.place == .noWindow }, "moved, not closed")
        now += 8
        phone.pass(&host, at: now)
        now += 8
        phone.pass(&host, at: now)
        #expect(phone.names(phoneShop) == ["a", "b"] && phone.names(phoneOther) == ["x", "c"])
    }

    @Test func reorderedHereIsWrittenAndReorderedThereIsFollowed() {
        var (host, mac, now) = Self.macKeepingShop()
        var phone = Device(machine: UUID(), [(UUID(), ["a", "b", "c"], "Shop")])
        let phoneWindow = phone.windows[0].id
        phone.pass(&host, at: now)
        phone.edit(phoneWindow) { $0.tabs.swapAt(0, 2) }
        now += 8
        phone.pass(&host, at: now)
        #expect(host.place("c") == .window(Self.shop, place: 0) && host.place("a") == .window(Self.shop, place: 2))
        now += 8
        let plan = mac.pass(&host, at: now)
        #expect(plan.order[Self.shop]?.map(\.name) == ["c", "b", "a"] && plan.keeps.isEmpty)
        #expect(mac.names(Self.shop) == ["c", "b", "a"])
    }

    @Test func renamedOnOneDeviceIsRenamedOnTheOthers() {
        var (host, mac, now) = Self.macKeepingShop()
        var phone = Device(machine: UUID(), [(UUID(), ["a", "b", "c"], "Shop")])
        let phoneWindow = phone.windows[0].id
        phone.pass(&host, at: now)
        phone.edit(phoneWindow) { $0.givenName = "Storefront" }
        now += 8
        phone.pass(&host, at: now)
        #expect(host.name("a") == "Storefront" && host.name("c") == "Storefront")
        now += 8
        #expect(mac.pass(&host, at: now).rename[Self.shop] == .some("Storefront"))
        #expect(mac.givenName(Self.shop) == "Storefront")
    }

    @Test func anAgentsWorkerKeptByAnotherDeviceIsPlacedAsThisOnePlacesIt() {
        var (host, mac, now) = Self.macKeepingShop()
        host.sessions.append(TerminalTmux.Session(name: "w", attachedClients: 1, windows: 1, lastActivity: nil,
                                                  created: Self.made))
        // Another device put the worker last; this Mac's agent tabs put it after its driver, a.
        _ = host.take([.init(session: "w", place: .window(Self.shop, place: 3), name: "Shop")])
        mac.edit(Self.shop) { $0.tabs.insert(Following.Tab(.init(machine: nil, name: "w")), at: 1) }
        let plan = mac.pass(&host, at: now)
        #expect(plan.order[Self.shop] == nil, "not moved to the other device's place")
        #expect(host.place("w") == .window(Self.shop, place: 1) && host.place("b") == .window(Self.shop, place: 2))
    }

    /// The Mac with an agent's worker `w` after its driver `a`, placed and agreed.
    static func macKeepingShopAndWorker() -> (Host, Device, Date) {
        var (host, mac, now) = Self.macKeepingShop()
        host.sessions.append(TerminalTmux.Session(name: "w", attachedClients: 1, windows: 1, lastActivity: nil,
                                                  created: Self.made))
        mac.edit(Self.shop) { $0.tabs.insert(Following.Tab(.init(machine: nil, name: "w")), at: 1) }
        for _ in 0..<2 {
            mac.pass(&host, at: now)
            now += 8
        }
        return (host, mac, now)
    }

    /// The agent closes its worker and opens another in one step, between two passes: tmux gives the new session the
    /// name the closed one freed (the owner, 2026-12-16: "the top tab spawns a new one and it shows up in the middle or
    /// at the bottom").
    static func reopenWorker(_ host: inout Host, _ mac: inout Device, at now: Date) {
        host.sessions.removeAll { $0.name == "w" }
        host.sessions.append(TerminalTmux.Session(name: "w", attachedClients: 1, windows: 1, lastActivity: nil,
                                                  created: Int(now.timeIntervalSince1970) - 3))
        mac.edit(Self.shop) { $0.tabs[1] = Following.Tab(.init(machine: nil, name: "w")) }
    }

    @Test func aTabMadeUnderAClosedTabsNameIsPlacedWhereItWasOpened() {
        var (host, mac, now) = Self.macKeepingShopAndWorker()
        #expect(host.place("w") == .window(Self.shop, place: 1) && mac.names(Self.shop) == ["a", "w", "b", "c"])
        Self.reopenWorker(&host, &mac, at: now)
        mac.pass(&host, at: now)
        #expect(mac.names(Self.shop) == ["a", "w", "b", "c"], "left after its driver, where it was opened, not sent last")
        #expect(host.place("w") == .window(Self.shop, place: 1), "its place kept on its new session")
        now += 8
        mac.pass(&host, at: now)
        #expect(mac.names(Self.shop) == ["a", "w", "b", "c"] && host.place("w") == .window(Self.shop, place: 1))
    }

    /// A Vision Pro window held each of a window's sessions twice (the owner, 2026-12-16: "All of my windows in here are
    /// double tabs? There's weird shuffling now"). Each copy's place was written after the first's, so every tab after
    /// the first copy moved on every device, an agent's tabs to the bottom.
    @Test func aSessionHeldTwiceInAWindowIsWrittenOnceAndItsCopyClosed() {
        var (host, phone, shopHere, now) = Self.phoneFollowingShop()
        let b = phone.session("b")
        phone.edit(shopHere) { $0.tabs.append(Following.Tab(b)) }
        let plan = phone.pass(&host, at: now)
        #expect(plan.keeps.isEmpty, "nothing moved here: a second tab on b is no new place for it")
        #expect(plan.extras[shopHere] == [phone.session("b")])
        #expect(phone.names(shopHere) == ["a", "b", "c"], "the copy closed, the first kept where it was")
        #expect(host.place("a") == .window(Self.shop, place: 0) && host.place("b") == .window(Self.shop, place: 1)
                    && host.place("c") == .window(Self.shop, place: 2))
        now += 8
        #expect(phone.pass(&host, at: now).keeps.isEmpty && phone.names(shopHere) == ["a", "b", "c"])
    }

    @Test func aLaunchWithEverySessionHeldTwiceWritesNothingAndClosesTheCopies() {
        var (host, _, now) = Self.macKeepingShop()
        // As the headset came back at 09:16: its window restored with each of b and c twice.
        var headset = Device(machine: UUID(), [(UUID(), ["a", "b", "b", "c", "c"], nil)])
        let shopHere = headset.windows[0].id
        for _ in 0..<3 {
            let plan = headset.pass(&host, at: now)
            #expect(plan.keeps.isEmpty, "the machines' order stands: nothing here moved")
            now += 8
        }
        #expect(headset.names(shopHere) == ["a", "b", "c"])
        #expect(host.place("a") == .window(Self.shop, place: 0) && host.place("b") == .window(Self.shop, place: 1)
                    && host.place("c") == .window(Self.shop, place: 2))
    }

    @Test func aCopyIsOnlyATabOnTheSameSession() {
        let b = TerminalFollowedSession(machine: nil, name: "b")
        let tabs = [Following.Tab(b, created: 1), Following.Tab(.init(machine: nil, name: "a")), Following.Tab(b, created: 1),
                    Following.Tab(b), Following.Tab(b, created: 2), Following.Tab(.init(machine: UUID(), name: "b"))]
        let copies = Following.extraCopies(Array(tabs.enumerated()), of: [b], key: { $0.element }).map(\.offset)
        #expect(copies == [2, 3], "the same session, or one not known yet; not one made at another moment, which is a session that ended and goes by itself, nor another machine's")
        #expect(Following.extraCopies(tabs, of: [], key: { $0 }).isEmpty, "only the sessions asked about")
    }

    @Test func aTabMadeUnderAClosedTabsNameIsPlacedOnceARefusedWriteIsTaken() {
        var (host, mac, now) = Self.macKeepingShopAndWorker()
        Self.reopenWorker(&host, &mac, at: now)
        host.refuses = true
        mac.pass(&host, at: now)
        host.refuses = false
        now += 8
        mac.pass(&host, at: now)
        #expect(host.place("w") == .window(Self.shop, place: 1), "written again once tmux takes it")
        now += 8
        mac.pass(&host, at: now)
        #expect(mac.names(Self.shop) == ["a", "w", "b", "c"])
    }

    // MARK: Waiting and failing

    @Test func aMachineThatDoesntAnswerChangesNothing() {
        var (host, mac, now) = Self.macKeepingShop()
        let agreed = mac.state.agreed[Self.shop]
        mac.edit(Self.shop) { $0.tabs.removeAll { $0.session.name == "b" } }
        let plan = mac.pass(&host, at: now, hostAnswers: false)
        #expect(plan.keeps.isEmpty && plan.close.isEmpty && plan.add.isEmpty && plan.order.isEmpty)
        #expect(plan.state.agreed[Self.shop] == agreed)
        now += 8
        mac.pass(&host, at: now)
        #expect(host.place("b") == .noWindow, "written once it answers")
    }

    @Test func aTabClosedWhileItsMachineWasAwayIsClosedOnceItAnswers() {
        // One window with a tab on this Mac's tmux and one on a server.
        let server = UUID()
        var mine = Host(["a"]), theirs = Host(["x"])
        var window = Following.Window(id: Self.shop, tabs: [Following.Tab(.init(machine: nil, name: "a")),
                                                            Following.Tab(.init(machine: server, name: "x"))],
                                      givenName: nil)
        var state = Following.State()
        var now = Self.start
        func pass(serverAnswers: Bool) -> Following.Plan {
            var machines: [UUID?: Following.Machine] = [nil: mine.machine(keepsItsOwn: true)]
            if serverAnswers { machines[server] = theirs.machine(keepsItsOwn: false) }
            let plan = Following.plan(windows: [window], machines: machines, state: state, now: now)
            _ = mine.take(plan.keepsByMachine[nil] ?? [])
            _ = theirs.take(plan.keepsByMachine[server] ?? [])
            state = plan.state
            now += 8
            return plan
        }
        theirs.sessions[0].window = .window(Self.shop, place: 1)
        mine.sessions[0].window = .window(Self.shop, place: 0)
        _ = pass(serverAnswers: true)
        #expect(state.agreed[Self.shop]?.sessions.map(\.name) == ["a", "x"])
        // x is closed here while the server is away.
        window.tabs.removeLast()
        _ = pass(serverAnswers: false)
        #expect(state.agreed[Self.shop]?.sessions.map(\.name) == ["a", "x"], "x keeps its agreed place")
        _ = pass(serverAnswers: true)
        #expect(theirs.place("x") == .noWindow, "closed out of the window once its machine answers")
    }

    @Test func aRefusedWriteIsWrittenAgain() {
        var (host, mac, now) = Self.macKeepingShop()
        host.sessions.append(TerminalTmux.Session(name: "d", attachedClients: 1, windows: 1, lastActivity: nil,
                                                  created: Self.made, window: .window(Self.other, place: 0)))
        mac.edit(Self.shop) { $0.tabs.append(Following.Tab(.init(machine: nil, name: "d"))) }
        host.refuses = true
        mac.pass(&host, at: now)
        #expect(mac.names(Self.shop) == ["a", "b", "c", "d"], "the tab moved in isn't taken for one moved away")
        host.refuses = false
        now += 8
        mac.pass(&host, at: now)
        #expect(host.place("d") == .window(Self.shop, place: 3))
        #expect(mac.names(Self.shop) == ["a", "b", "c", "d"])
    }

    @Test func aTabBroughtInIsAgreedOnceHereAndOneThatNeverComesIsLeftAlone() {
        var (host, _, now) = Self.macKeepingShop()
        var phone = Device(machine: UUID(), [(UUID(), ["a"], "Shop")])
        let phoneWindow = phone.windows[0].id
        var plan = phone.pass(&host, at: now)
        #expect(plan.add[phoneWindow]?.map(\.name) == ["b", "c"])
        // Only b arrives: the window had room for one.
        phone.edit(phoneWindow) { $0.tabs.removeAll { $0.session.name == "c" } }
        now += 8
        plan = phone.pass(&host, at: now)
        #expect(plan.keeps.isEmpty, "nothing here changed: c is still on its way")
        #expect(plan.add[phoneWindow] == nil, "and isn't asked for twice")
        now += Following.settleTime
        plan = phone.pass(&host, at: now)
        #expect(plan.state.declined[phone.session("c")] != nil)
        #expect(plan.add[phoneWindow] == nil, "declined, not asked for again in the same pass")
        now += 8
        plan = phone.pass(&host, at: now)
        #expect(plan.add[phoneWindow] == nil && plan.keeps.isEmpty, "not tried again for a while, nor closed there")
        #expect(host.place("c") == .window(Self.shop, place: 2))
    }

    /// A device holding part of a window writes every place again when it changes something, and the sessions it
    /// couldn't open keep places of their own, among the others where they were. Left out, they kept their old places
    /// under the ones written: the owner's Mac window had four places held twice, and at its next launch its agents'
    /// tabs each went under another agent (2026-12-19: "Why are these all jacked now?!").
    @Test func aDeviceHoldingPartOfAWindowLeavesNoTwoInOnePlace() {
        var (host, _, now) = Self.macKeepingShop()
        var phone = Device(machine: UUID(), [(UUID(), ["a"], "Shop")])
        let phoneWindow = phone.windows[0].id
        let phoneHost = phone.machine
        phone.pass(&host, at: now)
        // b arrives; c never does (the window had room for one, or it couldn't connect), and is declined.
        phone.edit(phoneWindow) { $0.tabs.removeAll { $0.session.name == "c" } }
        #expect(phone.names(phoneWindow) == ["a", "b"])
        now += 8
        phone.pass(&host, at: now)
        now += Following.settleTime
        phone.pass(&host, at: now)
        #expect(phone.state.declined[phone.session("c")] != nil)
        // A tab opened here: the phone writes the window.
        host.sessions.append(TerminalTmux.Session(name: "d", attachedClients: 1, windows: 1, lastActivity: nil,
                                                  created: Self.made))
        phone.edit(phoneWindow) { $0.tabs.insert(Following.Tab(.init(machine: phoneHost, name: "d")), at: 0) }
        now += 8
        phone.pass(&host, at: now)
        let places = ["a", "b", "c", "d"].compactMap { name -> Int? in
            guard case .window(Self.shop, let place) = host.place(name) else { return nil }
            return place
        }
        #expect(places.count == 4 && Set(places).count == 4, "four places, none held twice: \(places)")
        #expect(host.place("d") == .window(Self.shop, place: 0))
        #expect(host.place("c") == .window(Self.shop, place: 3), "c where it was, after b")
        #expect(phone.names(phoneWindow) == ["d", "a", "b"], "nothing brought in or closed here by it")
        now += 8
        let next = phone.pass(&host, at: now)
        #expect(next.keeps.isEmpty && next.order.isEmpty, "agreed: written once")
    }

    /// The same at a first look: a window that writes itself as it is here (a session claimed here as its own id) keeps
    /// a place for a session kept for it that another window here shows, and what it claims goes after both.
    @Test func aFirstLookLeavesNoTwoInOnePlace() {
        var host = Host(["a", "b", "x", "c", "u"])
        // u: just made, in no window yet, claimed at once.
        host.sessions[4].created = Int(Self.start.timeIntervalSince1970) - 1
        let phoneWindow = UUID()
        host.sessions[0].window = .window(Self.shop, place: 0)
        host.sessions[1].window = .window(Self.shop, place: 1)
        host.sessions[2].window = .window(Self.shop, place: 2)
        host.sessions[3].window = .window(phoneWindow, place: 0)
        var phone = Device(machine: UUID(), [(phoneWindow, ["a", "b", "c", "u"], nil), (UUID(), ["x"], nil)])
        phone.pass(&host, at: Self.start)
        let places = ["a", "b", "x", "c", "u"].compactMap { name -> Int? in
            guard case .window(Self.shop, let place) = host.place(name) else { return nil }
            return place
        }
        #expect(places.count == 5 && Set(places).count == 5, "five places, none held twice: \(places)")
        #expect(host.place("x") == .window(Self.shop, place: 2), "x where it was, after b")
        #expect(host.place("c") == .window(Self.shop, place: 3))
        #expect(host.place("u") == .window(Self.shop, place: 4), "claimed after every place written")
    }

    @Test func whatIsWrittenKeepsWhatIsntHereWhereItWas() {
        let s = { (name: String) in TerminalFollowedSession(machine: nil, name: name) }
        #expect(Following.writing([s("c"), s("a"), s("b")], kept: [s("a"), s("x"), s("b"), s("y")], leaving: [])
                == [s("c"), s("a"), s("x"), s("b"), s("y")])
        #expect(Following.writing([s("a")], kept: [s("x"), s("a"), s("z")], leaving: [s("z")]) == [s("x"), s("a")],
                "one before the first goes first; one leaving the window isn't written")
        #expect(Following.writing([s("a"), s("b")], kept: [], leaving: []) == [s("a"), s("b")])
    }

    @Test func closingTheWindowHereLeavesItOpenElsewhere() {
        var (host, mac, now) = Self.macKeepingShop()
        mac.windows.removeAll()
        let plan = mac.pass(&host, at: now)
        #expect(plan.keeps.isEmpty)
        #expect(host.place("a") == .window(Self.shop, place: 0))
        now += 8
        _ = mac.pass(&host, at: now)
    }

    // MARK: What the review found (2026-12-02)

    /// A phone that took the Mac's Shop at its launch and has agreed it; the host also has d and e, closed out of every
    /// window.
    static func phoneFollowingShop() -> (Host, Device, UUID, Date) {
        var (host, _, now) = Self.macKeepingShop()
        for name in ["d", "e"] {
            host.sessions.append(TerminalTmux.Session(name: name, attachedClients: 0, windows: 1, lastActivity: nil,
                                                      created: Self.made, window: .noWindow))
        }
        var phone = Device(machine: UUID(), [(UUID(), ["a", "b", "c"], nil)])
        let shopHere = phone.windows[0].id
        for _ in 0..<2 {
            phone.pass(&host, at: now)
            now += 8
        }
        return (host, phone, shopHere, now)
    }

    @Test func aTabOpenedWhileItsMachineDoesntAnswerIsThisDevicesOnceItDoes() {
        var (host, phone, shopHere, now) = Self.phoneFollowingShop()
        #expect(phone.state.agreed[shopHere]?.window == Self.shop)
        // From Not in a Window: d into a new window, e into Shop, while the machine doesn't answer (the tab still
        // connecting, the only terminal on that machine).
        let fresh = UUID()
        let (d, e) = (phone.session("d"), phone.session("e"))
        phone.windows.append(.init(id: fresh, tabs: [.init(d)], givenName: nil))
        phone.edit(shopHere) { $0.tabs.append(.init(e)) }
        let away = phone.pass(&host, at: now, hostAnswers: false)
        #expect(away.close.isEmpty && away.keeps.isEmpty)
        #expect(phone.state.arrivals == [fresh: [d], shopHere: [e]], "arrived, and not looked at yet")
        now += 8
        let back = phone.pass(&host, at: now)
        #expect(back.close.isEmpty, "neither closed: both were opened here")
        #expect(phone.state.arrivals.isEmpty, "looked at: done with, or a long-open window would read as new")
        #expect(host.place("d") == .window(fresh, place: 0))
        #expect(host.place("e") == .window(Self.shop, place: 3))
        now += 8
        phone.pass(&host, at: now)
        #expect(phone.names(fresh) == ["d"] && phone.names(shopHere) == ["a", "b", "c", "e"])
    }

    @Test func aWindowMadeHereWhileItsMachineDoesntAnswerIsItsOwnOnceItDoes() {
        var (host, phone, shopHere, now) = Self.phoneFollowingShop()
        // Move to New Window: c leaves Shop for a window of its own, while the machine doesn't answer.
        let fresh = UUID()
        let c = phone.session("c")
        phone.edit(shopHere) { $0.tabs.removeAll { $0.session == c } }
        phone.windows.append(.init(id: fresh, tabs: [.init(c)], givenName: nil))
        phone.pass(&host, at: now, hostAnswers: false)
        now += 8
        let back = phone.pass(&host, at: now)
        #expect(back.shared[fresh] == fresh, "its own window, not left unfollowed")
        #expect(host.place("c") == .window(fresh, place: 0))
        #expect(back.close.isEmpty)
        now += 8
        phone.pass(&host, at: now)
        #expect(phone.names(shopHere) == ["a", "b"] && phone.names(fresh) == ["c"])
        #expect(phone.state.agreed[shopHere]?.sessions.map(\.name) == ["a", "b"])
    }

    @Test func aCopyHoldingOneOfAWindowsTabsCantTakeItAtALaunch() {
        var (host, _, now) = Self.macKeepingShop()
        host.sessions.append(TerminalTmux.Session(name: "y", attachedClients: 0, windows: 1, lastActivity: nil,
                                                  created: Self.made, window: .window(Self.greater, place: 0)))
        let copy = UUID(), real = UUID()
        // The copy registered first, holding one of Shop's tabs and one of another window's (whose id is greater, so
        // the copy's tie goes to Shop).
        var phone = Device(machine: UUID(), [(copy, ["a", "y"], nil), (real, ["a", "b", "c"], nil)])
        let plan = phone.pass(&host, at: now)
        #expect(plan.shared[real] == Self.shop && plan.shared[copy] == nil)
        #expect(plan.close[copy] == nil, "y isn't closed: the copy is left as it is")
        now += 8
        phone.pass(&host, at: now)
        #expect(phone.names(copy) == ["a", "y"])
    }

    @Test func aSessionInTwoWindowsHereFollowsInOne() {
        var (host, phone, shopHere, now) = Self.phoneFollowingShop()
        // a opened again, in a new window, while Shop still shows it.
        let fresh = UUID()
        let a = phone.session("a")
        phone.windows.append(.init(id: fresh, tabs: [.init(a)], givenName: nil))
        for _ in 0..<2 {
            let plan = phone.pass(&host, at: now)
            #expect(plan.keeps.isEmpty && plan.close.isEmpty, "the copy is neither written nor closed")
            now += 8
        }
        #expect(host.place("a") == .window(Self.shop, place: 0) && phone.names(shopHere) == ["a", "b", "c"])
        // Closed in Shop: the window left holding it is where it is now.
        phone.edit(shopHere) { $0.tabs.removeAll { $0.session == a } }
        let plan = phone.pass(&host, at: now)
        #expect(plan.close.isEmpty)
        #expect(host.place("a") == .window(fresh, place: 0))
    }

    @Test func twoEntriesForOneTmuxAreOneSession() {
        let (first, second) = (UUID(), UUID())
        var sessions = ["a", "b", "c"].map {
            TerminalTmux.Session(name: $0, attachedClients: 1, windows: 1, lastActivity: nil, created: Self.made,
                                 window: .window(Self.shop, place: 0))
        }
        for index in sessions.indices { sessions[index].window = .window(Self.shop, place: index) }
        let machines: [UUID?: Following.Machine] = [first: .init(sessions: sessions, keepsItsOwn: true),
                                                    second: .init(sessions: sessions, keepsItsOwn: true)]
        let here = UUID()
        let window = Following.Window(id: here, tabs: [.init(.init(machine: first, name: "a")),
                                                       .init(.init(machine: first, name: "b"))], givenName: nil)
        let plan = Following.plan(windows: [window], machines: machines, state: .init(), now: Self.start)
        #expect(plan.add[here]?.map(\.name) == ["c"], "c brought once, a and b not again by the other entry")
        #expect(plan.close[here] == nil)

        var elsewhere = sessions
        elsewhere[0].created = Self.made + 5
        #expect(Following.sameTmux(machines[first]!, machines[second]!))
        #expect(!Following.sameTmux(machines[first]!, .init(sessions: elsewhere, keepsItsOwn: true)),
                "another host's glass-1, made at another moment")
    }

    @Test func aClaimThatCrossedAnotherDevicesIsWrittenAsTheWindowNotClosed() {
        var (host, phone, _, now) = Self.phoneFollowingShop()
        // Two devices claimed a window's sessions at once: x for the other's id, z for this window's own (the greater).
        let mine = Self.greater
        for (name, window) in [("x", Self.other), ("z", mine)] {
            host.sessions.append(TerminalTmux.Session(name: name, attachedClients: 1, windows: 1, lastActivity: nil,
                                                      created: Self.made, window: .window(window, place: 0)))
        }
        var device = Device(machine: phone.machine, [(mine, ["x", "z"], nil)])
        device.state.hasPassed = true
        device.state.lastSeen[mine] = [device.session("x"), device.session("z")]
        let plan = device.pass(&host, at: now)
        #expect(plan.shared[mine] == Self.other, "on the tie the lesser id, as the other device picks")
        #expect(plan.close[mine] == nil, "z, claimed here, isn't closed")
        #expect(host.place("z") == .window(Self.other, place: 1))
        now += 8
        #expect(device.pass(&host, at: now).close.isEmpty && device.names(mine) == ["x", "z"])
    }

    @Test func aRefusedWriteKeepsWhatWasBeingBroughtIn() {
        let window = UUID(), c = TerminalFollowedSession(machine: nil, name: "c")
        let d = TerminalFollowedSession(machine: nil, name: "d")
        var previous = Following.State()
        previous.adding[window] = [c: Self.start]
        let given = TerminalFollowedSession(machine: nil, name: "given")
        previous.adding[window]?[given] = Self.start - 120
        var plan = Following.Plan()
        plan.now = Self.start + 8
        // This pass: c is here and done with, d is newly on its way, and given up on long since.
        plan.state.adding[window] = [d: Self.start + 8]
        plan.writes[window] = [nil]
        #expect(plan.settled(after: [nil], previous: previous).adding[window] == [c: Self.start, d: Self.start + 8],
                "c not taken as arrived here next pass, nor d, brought in this pass all the same; given stays given up")
    }

    // MARK: What the second review found (2026-12-02)

    static let greater = UUID(uuidString: "F0000000-0000-4000-8000-000000000001")!

    @Test func aWindowClosedByHandComesBackAsItWas() {
        var (host, phone, shopHere, now) = Self.phoneFollowingShop()
        // Closed by hand on Vision Pro, its terminals running on; meanwhile the Mac moves b to another window.
        phone.resting = [shopHere]
        phone.pass(&host, at: now)
        host.sessions[1].window = .window(Self.other, place: 0)
        now += 8
        #expect(phone.pass(&host, at: now).keeps.isEmpty, "resting: nothing written")
        // Opened again: what the Mac did is done here, not undone there.
        phone.resting = []
        now += 8
        let back = phone.pass(&host, at: now)
        #expect(back.keeps.isEmpty)
        #expect(back.close[shopHere] == [phone.session("b")])
        #expect(host.place("b") == .window(Self.other, place: 0))
        now += 8
        phone.pass(&host, at: now)
        #expect(phone.names(shopHere) == ["a", "c"] && host.place("b") == .window(Self.other, place: 0))
    }

    /// The phone following Shop and the Mac's other window, which holds y.
    static func phoneFollowingShopAndOther() -> (Host, Device, UUID, UUID, Date) {
        var (host, phone, shopHere, now) = Self.phoneFollowingShop()
        host.sessions.append(TerminalTmux.Session(name: "y", attachedClients: 1, windows: 1, lastActivity: nil,
                                                  created: Self.made, window: .window(Self.other, place: 0)))
        let otherHere = UUID()
        phone.windows.append(.init(id: otherHere, tabs: [.init(phone.session("y"))], givenName: nil))
        for _ in 0..<2 {
            phone.pass(&host, at: now)
            now += 8
        }
        return (host, phone, shopHere, otherHere, now)
    }

    @Test func aWindowBackFromRestingLetsGoOfATabAnotherWindowHereTook() {
        var (host, phone, shopHere, otherHere, now) = Self.phoneFollowingShopAndOther()
        #expect(phone.state.agreed[otherHere]?.window == Self.other)
        let b = phone.session("b")
        phone.resting = [shopHere]
        phone.pass(&host, at: now)
        // The Mac moves b to the other window, which is open here too and brings it in.
        host.sessions[1].window = .window(Self.other, place: 1)
        for _ in 0..<2 {
            now += 8
            phone.pass(&host, at: now)
        }
        #expect(phone.names(otherHere) == ["y", "b"])
        // Shop back: its copy of b goes.
        phone.resting = []
        now += 8
        let back = phone.pass(&host, at: now)
        #expect(back.close[shopHere] == [b] && back.keeps.isEmpty)
        // b closed by hand in the other window: written, and not taken back into Shop.
        phone.edit(otherHere) { $0.tabs.removeAll { $0.session == b } }
        for _ in 0..<2 {
            now += 8
            phone.pass(&host, at: now)
        }
        #expect(host.place("b") == .noWindow)
        #expect(phone.names(shopHere) == ["a", "c"])
    }

    @Test func aTabOpenedJustAfterFollowingClosedItElsewhereIsOpenedHere() {
        var (host, phone, shopHere, otherHere, now) = Self.phoneFollowingShopAndOther()
        let b = phone.session("b")
        // b closed on the Mac: Shop here lets it go.
        host.sessions[1].window = .noWindow
        #expect(phone.pass(&host, at: now).close[shopHere] == [b])
        // Within the pass, opened from Active into the other window.
        phone.edit(otherHere) { $0.tabs.append(.init(b)) }
        now += 8
        let plan = phone.pass(&host, at: now)
        #expect(plan.close[otherHere] == nil, "opened here, not closed again")
        #expect(host.place("b") == .window(Self.other, place: 1))
    }

    @Test func aFirstLookDoesntBringWhatIsBeingBrought() {
        var (host, _, now) = Self.macKeepingShop()
        var phone = Device(machine: UUID(), [(UUID(), ["a", "b"], nil)])
        let window = phone.windows[0].id
        phone.state.hasPassed = true
        phone.state.adding[window] = [phone.session("c"): now]
        let plan = phone.pass(&host, at: now)
        #expect(plan.shared[window] == Self.shop)
        #expect(plan.add[window] == nil, "c is on its way already (an agent's worker)")
        now += 8
        _ = phone.pass(&host, at: now)
    }

    @Test func aNameRemovedElsewhereStaysRemovedWhenItsMachineAnswersLate() {
        var (host, _, now) = Self.macKeepingShop()
        for index in host.sessions.indices { host.sessions[index].windowName = nil }
        // A phone's launch: the first pass before its terminal on the Mac connects.
        var phone = Device(machine: UUID(), [(UUID(), ["a", "b", "c"], "Shop")])
        let window = phone.windows[0].id
        phone.pass(&host, at: now, hostAnswers: false)
        now += 8
        #expect(phone.pass(&host, at: now).rename[window] == .some(nil))
        for _ in 0..<2 {
            now += 8
            phone.pass(&host, at: now)
        }
        #expect(phone.givenName(window) == nil && host.name("a") == nil, "not written back")
    }

    @Test func aCopyLeftHoldingATabMovedElsewhereLetsItGo() {
        var (host, phone, shopHere, now) = Self.phoneFollowingShop()
        host.sessions.append(TerminalTmux.Session(name: "y", attachedClients: 1, windows: 1, lastActivity: nil,
                                                  created: Self.made, window: .window(Self.other, place: 0)))
        let otherHere = UUID(), copy = UUID()
        let a = phone.session("a")
        phone.windows.append(.init(id: otherHere, tabs: [.init(phone.session("y"))], givenName: nil))
        phone.windows.append(.init(id: copy, tabs: [.init(a)], givenName: nil))
        for _ in 0..<2 {
            phone.pass(&host, at: now)
            now += 8
        }
        #expect(phone.state.agreed[otherHere]?.window == Self.other && host.place("a") == .window(Self.shop, place: 0))
        // The Mac drags a into the other window: Shop here lets it go, then the copy, never written as its own.
        host.sessions[0].window = .window(Self.other, place: 1)
        var plan = phone.pass(&host, at: now)
        #expect(plan.close[shopHere] == [a])
        now += 8
        plan = phone.pass(&host, at: now)
        #expect(plan.keeps.isEmpty, "a isn't taken as opened in the copy")
        #expect(plan.close[copy] == [a])
        #expect(host.place("a") == .window(Self.other, place: 1))
        now += 8
        phone.pass(&host, at: now)
        #expect(phone.names(otherHere) == ["y", "a"], "the window it is in now brings it in")
    }

    @Test func aTieIsBrokenTheSameWayOnEveryDevice() {
        var host = Host(["x", "z"])
        host.sessions[0].window = .window(Self.greater, place: 0)
        host.sessions[1].window = .window(Self.other, place: 0)
        for order in [["x", "z"], ["z", "x"]] {
            var device = Device(machine: UUID(), [(UUID(), order, nil)])
            let plan = device.pass(&host, at: Self.start)
            #expect(plan.shared[device.windows[0].id] == Self.other, "the lesser id, whichever tab comes first")
        }
    }

    @Test func aNameRemovedElsewhereStaysRemovedAtALaunch() {
        var (host, _, now) = Self.macKeepingShop()
        for index in host.sessions.indices { host.sessions[index].windowName = nil }
        // The Mac again, its window named as its tabs' workgroup still is.
        var mac = Device(machine: nil, [(Self.shop, ["a", "b", "c"], "Shop")])
        let plan = mac.pass(&host, at: now)
        #expect(plan.rename[Self.shop] == .some(nil), "the machines' word: no name")
        for _ in 0..<2 {
            now += 8
            mac.pass(&host, at: now)
        }
        #expect(mac.givenName(Self.shop) == nil && host.name("a") == nil, "not written back")
    }

    // MARK: Arranging

    @Test func arrangingMovesOnlyWhatIsFollowed() {
        let a = TerminalFollowedSession(machine: nil, name: "a"), b = TerminalFollowedSession(machine: nil, name: "b")
        let items: [TerminalFollowedSession?] = [a, nil, b]
        #expect(Following.arranged(items, key: { $0 }, order: [b, a]) == [b, nil, a],
                "a tab not in tmux keeps its place")
    }
}
