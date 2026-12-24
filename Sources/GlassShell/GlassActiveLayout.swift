//
//  GlassActiveLayout.swift
//  Glass Power Tools — GlassShell
//
//  **Active lists what the machines confirm (2026-12-02).** The shared layout's windows (D113) were listed in Active as
//  each device last published them, under "On <device>", and a device that crashed, quit or never came back left its
//  windows listed: the owner, 2026-12-01, "There were 0.0 tabs open on my [Mac], yet the iPhone insisted … we need to
//  make sure they're short lived". A presence check-in every 20 minutes was offered and turned down ("we could have dead
//  tabs for 19 minutes and that's not OK. Can we combine the two views in active and show what's really there and
//  actually open on the remote machine … and which windows and child tabs belong to those windows?"); he chose the
//  machines first.
//
//  So the layout says only what a window is called and which tabs it holds, in what order. Whether a tab is there is
//  its machine's word, given each time Active asks: a tab is listed only while its tmux session runs there. Whether a
//  Mac's window is open is that Mac's word: its app keeps the windows it holds on its own machine
//  (`GlassAppPresence`), and a window it doesn't hold, or whose app no longer runs, isn't listed; its sessions still
//  running are listed as in no window. A device no machine speaks for (an iPhone's or iPad's sets, a Vision Pro's
//  windows) is listed by its tabs alone. A machine that doesn't answer confirms nothing.
//
//  **Windows and sets, and the device each is on (2026-12-02, later).** These were listed as each device's windows
//  under each machine, their tabs under them, a tab in two windows faded under the second ("Also in …"), the device
//  said in words ("On iPhone"). The owner, of a Mac's list with an iPhone's window over five faded copies of its tabs:
//  "This is weird. Can we just add an 'open on' icon that represents the device it's open on?" The windows were taken
//  away for an icon per device on each session's row, and he put them back: "Window and Set should still be present!
//  These are sessions (in a group: [window|set]) and should be represented as such. Just which device it's open on is
//  the icon use." So every window and set holding sessions on a machine is a group under it (`GlassActiveGroup`), this
//  device's own included, with its device's icon; each lists every session it holds there, a session in two windows
//  under both ("Listed in each"); a session in none is listed apart. A window named only after its machines goes by its
//  first session's name: "NEVER want to see '6 tabs - Terminal on [his Mac]' that's not helpful".
//

import Foundation
import GlassConnectionKit

/// What a machine said when Active asked what runs there (2026-12-02).
public struct GlassMachineAnswer: Sendable, Equatable {
    /// One session running there, by name and when it was made.
    public struct Session: Sendable, Equatable {
        public let name: String
        public let created: Int?

        public init(name: String, created: Int?) {
            self.name = name
            self.created = created
        }
    }

    /// The service it was asked through.
    public let endpointID: EndpointID
    /// Every session running there, those shown on this device included.
    public let sessions: [Session]
    /// The Glass app a Mac keeps on itself, if that machine is a Mac running one.
    public let app: GlassAppPresence?

    public init(endpointID: EndpointID, sessions: [Session], app: GlassAppPresence? = nil) {
        self.endpointID = endpointID
        self.sessions = sessions
        self.app = app
    }
}

/// What a Mac's app keeps on its own machine (`GlassCapability.layoutPresenceChanged`): which device it is in the
/// shared layout, the windows it has open, and whether the process that kept them still runs there.
public struct GlassAppPresence: Sendable, Equatable {
    public let device: String
    public let windows: Set<UUID>
    /// The app that kept it runs: when it quits or crashes, its windows are closed whatever the layout last said.
    public let isRunning: Bool

    public init(device: String, windows: Set<UUID>, isRunning: Bool) {
        self.device = device
        self.windows = windows
        self.isRunning = isRunning
    }
}

/// The device a window or set is open on, as the icon on its group in Active shows it (the owner, 2026-12-02: "an 'open
/// on' icon that represents the device it's open on"; "Just which device it's open on is the icon use").
public struct GlassActiveDevice: Hashable, Identifiable, Sendable {
    /// Its key in the shared layout; `hereID` for this device.
    public let id: String
    /// What it is called.
    public let name: String
    /// Nil when neither its record nor its name says (`GlassDeviceKind(record:name:)`).
    public let kind: GlassDeviceKind?

    public static let hereID = "here"

    public init(id: String, name: String, kind: GlassDeviceKind?) {
        self.id = id
        self.name = name
        self.kind = kind
    }

    public var isHere: Bool { id == Self.hereID }

    /// Its SF Symbol: its kind's, else a screen.
    public var symbolName: String { kind?.symbolName ?? "display" }

    /// What it calls a group of tabs: a set on an iPhone or iPad, which have no windows; a window elsewhere.
    public var groupNoun: String { kind == .iPhone || kind == .iPad ? "set" : "window" }

    /// This device, as `name`.
    @MainActor
    public static func here(name: String) -> GlassActiveDevice {
        GlassActiveDevice(id: hereID, name: name, kind: .current)
    }

    /// Its place in the one order the other devices' groups follow: Macs, iPads, iPhones, Vision Pros, an unknown kind
    /// last.
    var rank: Int {
        kind.flatMap { GlassDeviceKind.allCases.firstIndex(of: $0) } ?? GlassDeviceKind.allCases.count
    }
}

/// A tab of another device's window that only that device can show: a shell not kept in tmux, in a window its Mac's app
/// holds. Listed in that window's group, never opened here.
public struct GlassActiveShell: Identifiable {
    public let id: UUID
    public let title: String
    public let detail: String

    public init(id: UUID, title: String, detail: String) {
        self.id = id
        self.title = title
        self.detail = detail
    }
}

/// A window or set holding sessions on a machine, as Active lists it under that machine (2026-12-02): this device's own,
/// or another's that the machines confirm, with its device's icon, over every session it holds there.
public struct GlassActiveGroup: Identifiable {
    /// One of its tabs on the machine.
    public enum Row: Identifiable {
        /// A session running on the machine, as Active's running rows list it.
        case running(GlassRunningSession)
        /// Something open here that shows it: a set's tab, a Mac's terminal.
        case open(GlassOpenSession)
        /// A shell not in tmux in another device's window, which only that device can show.
        case shell(GlassActiveShell)

        public var id: String {
            switch self {
            case .running(let session): "running:\(session.id)"
            case .open(let session): "open:\(session.id)"
            case .shell(let shell): "shell:\(shell.id.uuidString)"
            }
        }

        /// The running session it is, if it is one.
        public var running: GlassRunningSession? {
            if case .running(let session) = self { session } else { nil }
        }

        /// The session on the machine it shows; nil for one outside tmux.
        var shows: GlassRunningAttachment? {
            switch self {
            case .running(let session): session.attachment
            case .open(let session): session.shows
            case .shell: nil
            }
        }

        public var title: String {
            switch self {
            case .running(let session): session.title
            case .open(let session): session.title
            case .shell(let shell): shell.title
            }
        }
    }

    /// The row each row is listed under, by id: an agent's, over the tabs it opened, whether each is open here or only
    /// running (the owner, 2026-12-23, on his Duo: "the Active view doesn't reliably show sub tabs. It does in the
    /// terminal tab list"; only running rows had one, so a window open here was listed flat). By the tmux session, as
    /// a group is one machine's. A tab open here whose agent isn't in the group is a row of its own, as in its tab list.
    static func leads(in rows: [Row]) -> [Row.ID: Row.ID] {
        var leads: [Row.ID: Row.ID] = [:]
        for row in rows {
            switch row {
            case .running(let session):
                if let lead = session.lead { leads[row.id] = "running:\(lead)" }
            case .open(let session):
                guard let lead = session.lead else { continue }
                leads[row.id] = rows.first { other in
                    other.id != row.id && other.shows.map {
                        GlassActiveLayout.matches(lead.name, lead.created, $0.name, $0.created)
                    } == true
                }?.id
            case .shell: continue
            }
        }
        return leads
    }

    /// The window's id in the shared layout.
    public let id: UUID
    /// The name it was given, else its first session's (`GlassActiveLayout.name`).
    public let name: String
    /// The device it is open on: this one where it is open here, else the first of `devices`.
    public let device: GlassActiveDevice
    /// Every device it is open on, `device` first: one window open on several devices, as its machines keep it, is
    /// one group with each device's icon (D113 phase 2, 2026-12-02).
    public let devices: [GlassActiveDevice]
    /// Its tabs on this machine, in its order.
    public var rows: [Row]
    /// Every running session it holds, on every machine, in its order: what Open opens here. Another device's only.
    public let opens: [GlassRunningSession]
    /// This device's set as one open session (iPhone, iPad, Vision Pro): what the group switches to, ends and gathers.
    public let openHere: GlassOpenSession?
    /// A tab open here, by its id (`GlassOpenSession.id`): the line its machine's listing gives its session (where it
    /// is, when used), not the tab's own ("Connects when opened").
    public let lines: [String: String]

    public init(id: UUID, name: String, device: GlassActiveDevice, devices: [GlassActiveDevice]? = nil, rows: [Row],
                opens: [GlassRunningSession] = [], openHere: GlassOpenSession? = nil, lines: [String: String] = [:]) {
        self.id = id
        self.name = name
        self.device = device
        self.devices = devices ?? [device]
        self.rows = rows
        self.opens = opens
        self.openHere = openHere
        self.lines = lines
    }

    /// This group with another device's copy of the same window taken in: its device, and the rows and sessions to
    /// open it has that this one hasn't.
    func merging(_ other: GlassActiveGroup) -> GlassActiveGroup {
        var devices = devices
        for device in other.devices where !devices.contains(device) { devices.append(device) }
        let known = Set(rows.map(\.id))
        let opening = Set(opens.map(\.id))
        return GlassActiveGroup(id: id, name: name, device: device, devices: devices,
                                rows: rows + other.rows.filter { !known.contains($0.id) },
                                opens: opens + other.opens.filter { !opening.contains($0.id) },
                                openHere: openHere ?? other.openHere,
                                lines: lines.merging(other.lines) { mine, _ in mine })
    }

    /// The running sessions and things open here it lists, by id, its set's own entry too: listed in it, not apart.
    var listed: [String] {
        rows.compactMap { row -> String? in
            switch row {
            case .running(let session): session.id
            case .open(let session): session.id
            case .shell: nil
            }
        } + [openHere?.id].compactMap { $0 }
    }
}

/// Every window and set, confirmed by the machines' answers. Pure, so what is listed is tested without a screen.
enum GlassActiveLayout {
    /// A machine as Active groups by it: its key (the library machine's id), its name, and a service of it.
    struct Machine: Equatable {
        let key: String
        let name: String
        let endpointID: EndpointID
    }

    /// The same tmux session: by name, and by when tmux made it where both say (D111).
    static func matches(_ name: String, _ created: Int?, _ otherName: String, _ otherCreated: Int?) -> Bool {
        name == otherName && (created == nil || otherCreated == nil || created == otherCreated)
    }

    /// A group's name: the one its window was given; where that says only its machines ("Terminal on alpha", "alpha"),
    /// its first session's that says more, as its rows name them (the owner, 2026-12-02: "take the name of the first
    /// session/tab").
    static func name(_ given: String, sessions: [String], namesOnlyByDefault: (String) -> Bool) -> String {
        guard namesOnlyByDefault(given) else { return given }
        return sessions.first { !namesOnlyByDefault($0) } ?? sessions.first ?? given
    }

    /// Every window and set holding sessions on each machine, by the machine's key, in the order Active lists them:
    /// this device's first, as it has them; then the other devices', Macs, iPads, iPhones, Vision Pros, then by name,
    /// each device's in the layout's order. A window with tabs on two machines is a group under each.
    /// - Parameters:
    ///   - here: this device's windows (`GlassCapabilityRegistry.layoutSnapshot`); none while it can't say.
    ///   - device: this device.
    ///   - elsewhere: the other devices' open windows with their tabs (`GlassLayout.openWindows(elsewhereThan:)`).
    ///   - answers: what each machine that answered said runs there.
    ///   - rows: Active's running rows (`listedRunningSessions`).
    ///   - open: what is open here (`openSessions()`), each set's tabs among them.
    ///   - running: every running session the machines listed, those held here too: what a session is called there.
    ///   - machine: the library's machine for a service, or nil for one not in the library.
    ///   - shellDetail: the line under a tab not kept in tmux.
    ///   - namesOnlyByDefault: whether a name says only the machines of the services given.
    @MainActor
    static func groups(here: [GlassLayoutSnapshot.Window], device: GlassActiveDevice,
                       elsewhere: [GlassLayoutWindowElsewhere], answers: [GlassMachineAnswer],
                       rows: [GlassRunningSession], open: [GlassOpenSession], running: [GlassRunningSession],
                       machine: (EndpointID) -> Machine?, shellDetail: (GlassLayoutTab) -> String,
                       namesOnlyByDefault: (String, [EndpointID]) -> Bool) -> [String: [GlassActiveGroup]] {
        // What each machine said runs there, and the apps the Macs among them keep.
        var live: [String: [GlassMachineAnswer.Session]] = [:]
        var apps: [String: (app: GlassAppPresence, machine: Machine)] = [:]
        for answer in answers {
            guard let answering = machine(answer.endpointID) else { continue }
            live[answering.key, default: []] += answer.sessions
            if let app = answer.app, apps[app.device]?.app.isRunning != true {
                apps[app.device] = (app, answering)
            }
        }
        func isLive(_ key: String, _ name: String, _ created: Int?) -> Bool {
            live[key]?.contains { matches(name, created, $0.name, $0.created) } == true
        }
        func listed(_ sessions: [GlassRunningSession], _ key: String, _ name: String, _ created: Int?) -> GlassRunningSession? {
            sessions.first { session in
                guard let attachment = session.attachment else { return false }
                return matches(name, created, attachment.name, attachment.created) && machine(session.endpointID)?.key == key
            }
        }
        // Something open here showing a session: a Mac's terminal, a set's tab (not the set, which shows its tabs).
        let opened = open.flatMap { $0.tabs.isEmpty ? [$0] : $0.tabs }
        let openByID = Dictionary((open + open.flatMap(\.tabs)).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func shown(_ key: String, _ name: String, _ created: Int?) -> GlassOpenSession? {
            opened.first { session in
                guard let shows = session.shows else { return false }
                return matches(name, created, shows.name, shows.created) && machine(shows.endpointID)?.key == key
            }
        }
        /// A tab shown here, named as its machine's listing names it where it does: a set's tab may know no better
        /// name than its machine's.
        func shownRow(_ session: GlassOpenSession, _ key: String, _ name: String?, _ created: Int?) -> Placed {
            let there = name.flatMap { listed(running, key, $0, created) }
            return Placed(key: key, row: .open(session), title: there?.title ?? session.title,
                          line: there?.line(inGroup: true))
        }

        var result: [String: [GlassActiveGroup]] = [:]
        /// Where each window kept on the machines is listed under each machine, to take in its copies on other devices.
        var sharedAt: [String: [UUID: Int]] = [:]
        func add(_ placed: [Placed], id: UUID, name: String, endpoints: [EndpointID], device: GlassActiveDevice,
                 sharedID: UUID?, opens: [GlassRunningSession] = [], openHere: GlassOpenSession? = nil) {
            let title = Self.name(name, sessions: placed.map(\.title)) { namesOnlyByDefault($0, endpoints) }
            var keys: [String] = []
            for place in placed where !keys.contains(place.key) { keys.append(place.key) }
            for key in keys {
                let here = placed.filter { $0.key == key }
                var lines: [String: String] = [:]
                for place in here {
                    if case .open(let session) = place.row, let line = place.line { lines[session.id] = line }
                }
                let group = GlassActiveGroup(id: id, name: title, device: device, rows: here.map(\.row), opens: opens,
                                             openHere: openHere, lines: lines)
                // The same window on another device: one group, named as the first device that has it names it —
                // this one, else a Mac (the others come in device order).
                if let sharedID, let index = sharedAt[key]?[sharedID], let first = result[key]?[index] {
                    result[key]?[index] = first.merging(group)
                    continue
                }
                if let sharedID { sharedAt[key, default: [:]][sharedID] = result[key]?.count ?? 0 }
                result[key, default: []].append(group)
            }
        }

        // This device's windows and sets, as it has them.
        for window in here {
            var placed: [Placed] = []
            for tab in window.tabs {
                guard let endpoint = tab.endpointID, let place = machine(endpoint) else { continue }
                if let id = tab.openSessionID, let session = openByID[id] {
                    placed.append(shownRow(session, place.key, tab.tmuxSession, tab.tmuxCreated))
                } else if let name = tab.tmuxSession {
                    if let row = listed(rows, place.key, name, tab.tmuxCreated) {
                        placed.append(Placed(key: place.key, row: .running(row), title: row.title))
                    } else if let session = shown(place.key, name, tab.tmuxCreated) {
                        placed.append(shownRow(session, place.key, name, tab.tmuxCreated))
                    }
                }
            }
            add(placed, id: window.id, name: window.name, endpoints: window.tabs.compactMap(\.endpointID),
                device: device, sharedID: window.sharedID, openHere: window.openSessionID.flatMap { openByID[$0] })
        }

        // The other devices' windows and sets, as the machines confirm them, in the one order of devices.
        let others = elsewhere.enumerated().sorted { first, second in
            let (a, b) = (Self.device(of: first.element.window), Self.device(of: second.element.window))
            return (a.rank, a.name, first.offset) < (b.rank, b.name, second.offset)
        }.map(\.element)
        for other in others {
            let window = other.window
            let app = apps[window.device]
            // A Mac's window is open only while its app runs and holds it.
            if let app, !(app.app.isRunning && app.app.windows.contains(window.id)) { continue }
            var placed: [Placed] = []
            var opens: [GlassRunningSession] = []
            for tab in other.tabs {
                if tab.isInTmux, let endpoint = tab.endpointID, let session = tab.tmuxSession {
                    // Its machine's word: open there only while it runs there.
                    guard let place = machine(endpoint), isLive(place.key, session, tab.tmuxCreated) else { continue }
                    if let row = listed(rows, place.key, session, tab.tmuxCreated) {
                        placed.append(Placed(key: place.key, row: .running(row), title: row.title))
                        opens.append(row)
                    } else if let here = shown(place.key, session, tab.tmuxCreated) {
                        // Shown here too: its row goes to it here.
                        placed.append(shownRow(here, place.key, session, tab.tmuxCreated))
                    }
                } else if let app {
                    // A shell not in tmux has nothing on a machine to check: listed while its Mac's app holds the window.
                    let place = tab.endpointID.flatMap(machine) ?? app.machine
                    placed.append(Placed(key: place.key, row: .shell(GlassActiveShell(id: tab.id, title: tab.title,
                                                                                      detail: shellDetail(tab))),
                                         title: tab.title))
                }
            }
            add(placed, id: window.id, name: window.name, endpoints: other.tabs.compactMap(\.endpointID),
                device: Self.device(of: window), sharedID: window.sharedID, opens: opens)
        }
        return result
    }

    /// The device a window from another device is on, as its record says, or as its name says for an earlier build's.
    static func device(of window: GlassLayoutWindow) -> GlassActiveDevice {
        GlassActiveDevice(id: window.device, name: window.deviceName,
                          kind: GlassDeviceKind(record: window.deviceKind, name: window.deviceName))
    }

    /// A row on its way into a group: its machine, and its name for the group's.
    struct Placed {
        let key: String
        let row: GlassActiveGroup.Row
        let title: String
        /// A tab open here: its machine's line for its session.
        var line: String? = nil
    }
}
