//
//  GlassOpenSession.swift
//  Glass Power Tools — GlassShell
//
//  One list of what is open, and the way back to it.
//
//  A phone shows one session at a time, and until now there was no way between them. Leaving a
//  terminal cleared `router.terminalWorkgroupID` and the session stayed live with nothing pointing
//  at it; the only route back was the Workgroups panel, which nobody would think to open. The
//  database and the editor had the same shape.
//
//  No capability can answer "what is open?" alone, and the shell must not learn four session
//  models. So it is contributed, through the seam `GlassLibraryPanel` and `registerSettingsPage`
//  already established: each capability says what it has open and how to go back to it, and the
//  shell owns the list and the control that shows it.
//

import SwiftUI
import GlassConnectionKit

/// One session a capability has open, and the two things anyone outside it can do with one.
///
/// Deliberately not a `HostServiceKind`: the editor contributes here and a file is not a service
/// on a machine. The symbol and the subtitle say what a row is; nothing needs to switch on it.
public struct GlassOpenSession: Identifiable {
    /// Unique across every capability, so a session's own chrome can exclude itself by id.
    /// Prefix it with the contributor ("terminal:", "database:", "editor:") — two capabilities
    /// numbering their sessions from the same UUID space is not something to rely on.
    public let id: String
    /// The machine, usually. What the user would name if asked where they were.
    public let title: String
    /// The service and its state — "PostgreSQL · connected", "3 documents".
    public let subtitle: String?
    public let symbolName: String
    /// Bring this session back to the screen.
    public let activate: @MainActor @Sendable () -> Void
    /// End it. The switcher's swipe action; never offered for the session being viewed.
    public let close: @MainActor @Sendable () -> Void
    /// What ending it is called here, and its symbol. "Close" unless the session goes on without
    /// this device — a terminal in tmux is detached, not closed (D44, 2026-10-02: *"It should
    /// recognise the connection type and present the correct action words, even if they do the
    /// same technical thing"*).
    public let closeTitle: String
    public let closeSymbolName: String
    /// What the session looks like right now, when the capability can cheaply draw it.
    ///
    /// **Optional by design, and genuinely optional in practice.** The terminal has rendered
    /// itself since glas.sh (`SwiftTermHostModel.previewImage(maxPixelWidth:)`); the editor and
    /// the database have nothing to photograph, and a card with a name and a symbol on it is
    /// useful where a card waiting for a screenshot would not be. Asked at draw time, never
    /// stored — a picture of a terminal is stale the moment it is taken.
    public let snapshot: (@MainActor () -> Image?)?
    /// What runs in it, as a mark over its picture: the AI agent a terminal is running (the
    /// owner, 2026-10-14: "the whole 9" — All Windows off the Mac marks them as the Mac does). A
    /// template image; nil for none.
    public let mark: (@MainActor () -> Image?)?
    /// The services this session is a connection through — a terminal's server, a database's
    /// connection. The library turns these into the machine the session belongs to, so a
    /// capability never has to know a host id. Several for a workgroup that spans machines.
    public let endpointIDs: [EndpointID]
    /// The machine, said directly, for a session that is not through a service: an editor with
    /// a project on this device (`GlassLocalHost.id`) or on another machine.
    public let hostID: HostID?
    /// The services this session is connected through right now — the library's green dot,
    /// like DBeaver's connected marker (2026-10-03). A session still connecting, reconnecting or
    /// failed is open but not connected; a workgroup is connected only through its live terminals.
    public let connectedEndpointIDs: [EndpointID]
    /// The window's tabs, each a card of its own in All Windows off the Mac, grouped by the machine
    /// each is on, as the Mac's Show All Windows draws a tile per tab (the owner, 2026-10-14:
    /// "Grouped by machine, but show each tab as a card"). Empty for a session that is one thing;
    /// Active still lists the window as one row.
    public let tabs: [GlassOpenSession]
    /// A tab of an open window that connects when it is shown — the iPhone opens a window's other
    /// tabs that way, and leaves them so after the app was away. Not connected, but live: All
    /// Windows shows it, and choosing it connects it (the owner, 2026-10-15: "in the expose it show
    /// one card for all tabs").
    public let waitsToBeShown: Bool
    /// What ending it would lose, said as a sentence — an editor's documents with changes not yet
    /// saved — asked as it is ended; nil when nothing is lost. Ending such a session from outside
    /// it asks first (`requestClose`, `glassAskingBeforeClosing`), as closing a document does
    /// (2026-10-17: Active and All Windows threw unsaved editor changes away without a word).
    public let unsavedChanges: (@MainActor () -> String?)?
    /// What the session's own window paints behind its picture where that window has an opaque page
    /// — a terminal's theme on iPhone and iPad — so its card is the same, nil where the picture
    /// stands on its own (2026-10-17, the owner, on All Windows in light mode: a dark theme's
    /// see-through picture was green text on the white sheet).
    public let backdrop: (@MainActor () -> GlassSessionBackdrop?)?
    /// When it was last in use (2026-10-20): a terminal's last input or output, a database's last
    /// query or browse, a desktop's last input or moment in front. The library counts a minute in use
    /// for its machine when this falls inside the minute. Nil for a session that doesn't say.
    public let lastActivity: (@MainActor () -> Date?)?
    /// The open session this one was opened from, by its id: an editor opened from a terminal's
    /// folder button names that terminal's window, and goes with its orb (D88). Nil otherwise.
    public let openedFrom: String?
    /// Its mark as its tab draws it: a terminal's coding agent in its colour, pulsing while it prints. The orb dock's
    /// dots (D88) and Active's rows (the owner, 2026-11-16: "That should be a constant when a terminal icon is
    /// shown"); `mark` is the plain picture where this is nil. A window's is the terminal it shows.
    public let icon: (@MainActor (GlassSessionMarkPlacement) -> AnyView)?
    /// What it wants of the person (`GlassAttention`): its terminal's bell rang out of sight, its agent waits or
    /// finished, unseen since. Its row and its card show it as a bar at their leading edge; its window's orb shows it.
    /// A window's own is the most urgent of its tabs'. Nil for a session that never wants anything.
    public let attention: (@MainActor () -> GlassAttention?)?
    /// The window it is, as its capability's `tabGroups()` names it, where Active can gather it with others into one
    /// (the owner, 2026-11-15, on the iPhone: "i cant select multiple to add to a set"). Nil where it can't be chosen.
    public let tabGroupID: GlassTabGroup.ID?
    /// What Active's search finds it by besides its name and its machine's (the owner, 2026-12-01: "We also need a
    /// search/filter in the active list"): what runs in it — a terminal's program and its coding agent, "codex",
    /// "claude" — and its window's name where the row doesn't say it. Asked as Active filters, never stored: what runs
    /// in a terminal changes. Nil for nothing more.
    public let searchTerms: (@MainActor () -> [String])?
    /// The session on a machine it shows, as Active's machines list theirs: a terminal's tmux session. Where another
    /// device's window holds the same session, Active lists that window as open here rather than this as well
    /// (the owner, 2026-12-02, choosing one window entry over this row and a faded copy of the window). A window
    /// here says it through its tabs; nil for one that shows none.
    public let shows: GlassRunningAttachment?
    /// The session whose agent opened this one (agent tabs), as its machine names it: Active lists this one under the
    /// row showing that session, as the tab lists do. Nil for one no agent opened.
    public let lead: GlassRunningAttachment?

    public init(id: String, title: String, subtitle: String? = nil, symbolName: String,
                endpointIDs: [EndpointID] = [], hostID: HostID? = nil,
                activate: @escaping @MainActor @Sendable () -> Void,
                close: @escaping @MainActor @Sendable () -> Void,
                closeTitle: String = "Close", closeSymbolName: String = "xmark",
                isConnected: Bool = true, connectedEndpointIDs: [EndpointID]? = nil,
                snapshot: (@MainActor () -> Image?)? = nil, mark: (@MainActor () -> Image?)? = nil,
                tabs: [GlassOpenSession] = [], waitsToBeShown: Bool = false,
                unsavedChanges: (@MainActor () -> String?)? = nil,
                backdrop: (@MainActor () -> GlassSessionBackdrop?)? = nil,
                lastActivity: (@MainActor () -> Date?)? = nil, openedFrom: String? = nil,
                icon: (@MainActor (GlassSessionMarkPlacement) -> AnyView)? = nil,
                attention: (@MainActor () -> GlassAttention?)? = nil, tabGroupID: GlassTabGroup.ID? = nil,
                searchTerms: (@MainActor () -> [String])? = nil, shows: GlassRunningAttachment? = nil,
                lead: GlassRunningAttachment? = nil) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.endpointIDs = endpointIDs
        self.hostID = hostID
        self.activate = activate
        self.close = close
        self.connectedEndpointIDs = connectedEndpointIDs ?? (isConnected ? endpointIDs : [])
        self.closeTitle = closeTitle
        self.closeSymbolName = closeSymbolName
        self.snapshot = snapshot
        self.mark = mark
        self.tabs = tabs
        self.waitsToBeShown = waitsToBeShown
        self.unsavedChanges = unsavedChanges
        self.backdrop = backdrop
        self.lastActivity = lastActivity
        self.openedFrom = openedFrom
        self.icon = icon
        self.attention = attention
        self.tabGroupID = tabGroupID
        self.searchTerms = searchTerms
        self.shows = shows
        self.lead = lead
    }

    /// The most urgent of what it and its tabs want of the person; nil when nothing does.
    @MainActor public var wants: GlassAttention? {
        GlassAttention.first([attention?()] + tabs.map { $0.attention?() })
    }

    /// Ends it, or hands it to `ask` when ending it would lose something (`unsavedChanges`).
    @MainActor
    public func requestClose(asking ask: (GlassOpenSession) -> Void) {
        if unsavedChanges?() != nil { ask(self) } else { close() }
    }
}

/// Where a session's mark is drawn, which decides what shows what it wants (`GlassAttention`): a glow behind the mark
/// where it alone stands for its tab, the bar at the row's edge in a list (the owner, 2026-11-28: on every platform).
public enum GlassSessionMarkPlacement: Equatable, Sendable {
    /// On an orb's ring, at a side: what it wants glowing behind it.
    case alone(side: CGFloat)
    /// At the head of a list's row, at the row's text size, in its own colour.
    case row
}

/// A session's icon at the head of a row: its capability's mark where it gives one — a terminal's coding agent in its
/// colour, as its tab draws it — else its symbol. What it wants is the row's to show, at its edge (`glassAttentionBar`).
struct GlassSessionRowIcon: View {
    let symbolName: String
    let icon: (@MainActor (GlassSessionMarkPlacement) -> AnyView)?
    /// The symbol's colour, where there is no mark.
    let symbolStyle: AnyShapeStyle

    var body: some View {
        Group {
            if let icon {
                icon(.row)
            } else {
                Image(systemName: symbolName)
                    .foregroundStyle(symbolStyle)
            }
        }
        .frame(width: 22)
    }
}

/// The colour a session's window paints behind it, and its light or dark — what is drawn over it
/// (a card's name, its close button) takes that, as the terminal's own controls do. Nil for a
/// colour scheme that follows the system.
public struct GlassSessionBackdrop: Equatable, Sendable {
    public let color: Color
    public let colorScheme: ColorScheme?

    public init(color: Color, colorScheme: ColorScheme?) {
        self.color = color
        self.colorScheme = colorScheme
    }
}

extension View {
    /// The question before ending a session that would lose something: the one closing a document
    /// in the editor asks, in the same words. `asking` is the session waiting on an answer
    /// (`GlassOpenSession.requestClose`); `didClose` runs once it has been ended.
    public func glassAskingBeforeClosing(_ asking: Binding<GlassOpenSession?>,
                                         didClose: @escaping @MainActor () -> Void = {}) -> some View {
        confirmationDialog("Close without saving?", isPresented: Binding(
            get: { asking.wrappedValue != nil }, set: { if !$0 { asking.wrappedValue = nil } }),
            titleVisibility: .visible, presenting: asking.wrappedValue) { session in
            Button("Discard Changes", role: .destructive) {
                asking.wrappedValue = nil
                session.close()
                didClose()
            }
            Button("Cancel", role: .cancel) { asking.wrappedValue = nil }
        } message: { session in
            Text(session.unsavedChanges?() ?? "")
        }
    }
}

/// D44: a session that lives on a host rather than in this app — a tmux session, today — which
/// this device is not showing. It may be detached, or open on another device. Active lists these
/// under their machine so work started anywhere can be picked up here.
public struct GlassRunningSession: Identifiable {
    /// Unique across capabilities; prefix it with the contributor, as `GlassOpenSession.id` is.
    public let id: String
    public let title: String
    public let subtitle: String?
    public let symbolName: String
    /// The service it runs through; the library turns it into the machine.
    public let endpointID: EndpointID
    /// Another client is attached right now — another device, or a terminal outside Glass.
    public let isAttachedElsewhere: Bool
    /// A window here already shows it, though the app lists it nowhere else — a Mac's local tab in
    /// tmux (W6). Open goes to that window rather than attaching again, and the row stays listed.
    public let isOpenHere: Bool
    /// Open it here. Alongside any other client; for a session open here, go to it.
    public let open: @MainActor () -> Void
    /// Open it here and detach every other client.
    public let takeOver: @MainActor () -> Void
    /// End it on the host. Whatever is running in it stops.
    public let end: @MainActor () async throws -> Void
    /// What to attach to when it opens with others in one new window (W13). Nil for a session its
    /// capability opens only one at a time.
    public let attachment: GlassRunningAttachment?
    /// Something open here holds it, though not connected to it: a terminal whose connection
    /// dropped, which goes back to the session when it reconnects. Active lists that and not this,
    /// and lists this the moment it is closed (2026-10-24, the owner, on the iPhone: each dropped
    /// tab was listed twice, as itself and as its session "Open elsewhere"). Asked as Active draws.
    public let isHeldHere: @MainActor () -> Bool
    /// A bell rang in it that no device has shown since, as the machine last said (the owner, 2026-11-15, on the
    /// iPhone: Active "doesn't highlight which terminals need attention"): its row's bar (`GlassAttention.bell`).
    public let bellRang: Bool
    /// Its mark as a tab showing it would draw it: a terminal's coding agent in its colour, as the machine last said
    /// (the owner, 2026-11-16: "That should be a constant when a terminal icon is shown"). Nil: its symbol.
    public let icon: (@MainActor (GlassSessionMarkPlacement) -> AnyView)?
    /// Agent tabs: the row it is listed under — the session whose agent opened it — while that one runs (the owner,
    /// 2026-11-28: "The workers shouldn't show up in the active list by themselves … Just once a lead is opened",
    /// then "show the workers under the lead, faded and unselectable … Linked like the tab view"). Drawn under it,
    /// dimmed, never chosen on its own; its `open` opens its lead and the lead's other workers with it. Nil: a row of
    /// its own.
    public let lead: String?
    /// What Active's search finds it by besides its name and its machine's: what runs in it, as the machine last said —
    /// a terminal's program and its coding agent ("codex", "claude") — and its name there (the owner, 2026-12-01).
    public let searchTerms: [String]
    /// Whether it is open here, elsewhere or nowhere, as its machine says, kept out of `subtitle`: Active's row says only
    /// what its device icons don't (2026-12-02). Nil: `subtitle` says it, if anything does.
    public let presence: GlassRunningPresence?

    public init(id: String, title: String, subtitle: String? = nil, symbolName: String,
                endpointID: EndpointID, isAttachedElsewhere: Bool, isOpenHere: Bool = false,
                open: @escaping @MainActor () -> Void, takeOver: @escaping @MainActor () -> Void,
                end: @escaping @MainActor () async throws -> Void,
                attachment: GlassRunningAttachment? = nil,
                isHeldHere: @escaping @MainActor () -> Bool = { false }, bellRang: Bool = false,
                icon: (@MainActor (GlassSessionMarkPlacement) -> AnyView)? = nil, lead: String? = nil,
                searchTerms: [String] = [], presence: GlassRunningPresence? = nil) {
        self.id = id; self.title = title; self.subtitle = subtitle; self.symbolName = symbolName
        self.endpointID = endpointID; self.isAttachedElsewhere = isAttachedElsewhere; self.isOpenHere = isOpenHere
        self.open = open; self.takeOver = takeOver; self.end = end
        self.attachment = attachment
        self.isHeldHere = isHeldHere
        self.bellRang = bellRang
        self.icon = icon
        self.lead = lead
        self.searchTerms = searchTerms
        self.presence = presence
    }

    /// Its line in Active (2026-12-02): `subtitle`, where it is and when it was used. Listed in a window or set, nothing
    /// more: the group says where it is open. Listed apart, how it is open too: "Detached", or "Open elsewhere" for a
    /// client no group stands for (a terminal outside Glass, a device that doesn't share its windows). Nil when there is
    /// nothing to say.
    public func line(inGroup: Bool) -> String? {
        guard let presence else {
            return subtitle ?? (isAttachedElsewhere ? "Open elsewhere" : "Running on the machine")
        }
        let word: String? = if inGroup {
            nil
        } else {
            switch presence {
            case .detached: "Detached"
            case .openElsewhere: "Open elsewhere"
            case .openHere: "Open here"
            case .openHereAndElsewhere: "Open here and elsewhere"
            }
        }
        let parts = [subtitle, word].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Whether a running session is open here, elsewhere or nowhere, as its machine says (`GlassRunningSession.presence`).
public enum GlassRunningPresence: Sendable, Equatable {
    case detached
    case openElsewhere
    case openHere
    case openHereAndElsewhere
}

/// A running session as something to attach to, so Active can open several in one new window
/// (W13, owner, 2026-10-09: "select multiple and open in a new window like the tab view"). Each
/// row's own `open` opens a window of its own, so it can't be called N times for this.
public struct GlassRunningAttachment: Hashable, Sendable {
    /// The capability that opens it (`GlassCapability.openRunningSessions`).
    public let kind: HostServiceKind
    /// The service it runs through.
    public let endpointID: EndpointID
    /// Its name there: a tmux session's, for a terminal.
    public let name: String
    /// When its machine made it, if the machine said: a tmux session's creation time. With the name, which session this
    /// is: a later one by the same name isn't it (D111).
    public let created: Int?

    public init(kind: HostServiceKind, endpointID: EndpointID, name: String, created: Int? = nil) {
        self.kind = kind; self.endpointID = endpointID; self.name = name; self.created = created
    }
}

/// A window here that a running session can join as one more tab (the owner, 2026-10-15: "The
/// context menu for active but detached terminals should show existing tab groups. So I can open a
/// new session into a group"). Each capability lists its own (`GlassCapability.tabGroups`).
public struct GlassTabGroup: Identifiable, Hashable, Sendable {
    /// The capability's own id for the window.
    public let id: String
    /// What the window is called, as Active calls it.
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

/// Windows gathered into one by Active (2026-11-15): the window they went to, and what found it full.
public struct GlassGathering: Equatable, Sendable {
    public let tabGroup: GlassTabGroup.ID
    /// What stayed where it was, by name.
    public let leftOut: [String]

    public init(tabGroup: GlassTabGroup.ID, leftOut: [String] = []) {
        self.tabGroup = tabGroup
        self.leftOut = leftOut
    }
}

/// A machine Active could not ask what runs there, and why, in plain words (W6) — "Not checked:
/// signing in would need your password." Without it, a machine that was skipped looked like one
/// with nothing running.
public struct GlassUncheckedMachine: Identifiable {
    /// The service it would have been asked through; the library turns it into the machine.
    public let endpointID: EndpointID
    public let reason: String
    public var id: EndpointID { endpointID }

    public init(endpointID: EndpointID, reason: String) {
        self.endpointID = endpointID
        self.reason = reason
    }
}

/// What asking the machines came to: what runs there, the machines that could not be asked, and terminals that closed
/// because their sessions there had ended.
public struct GlassRunningReport {
    public var sessions: [GlassRunningSession]
    public var unchecked: [GlassUncheckedMachine]
    public var closed: [GlassClosedTerminals]
    /// What each machine that answered said runs there, every session included — those shown here too — and which of
    /// a Mac's windows its app has open: what Active confirms the shared layout against (2026-12-02).
    public var answered: [GlassMachineAnswer]

    public init(sessions: [GlassRunningSession] = [], unchecked: [GlassUncheckedMachine] = [],
                closed: [GlassClosedTerminals] = [], answered: [GlassMachineAnswer] = []) {
        self.sessions = sessions
        self.unchecked = unchecked
        self.closed = closed
        self.answered = answered
    }
}

/// Terminals on one machine that closed because their tmux sessions had ended, and why (the owner, 2026-11-19: "We
/// should let the user know that we lost the tmux session … right now I'd be wondering why my sessions didn't
/// restore"). Active says it under the machine until it is dismissed.
public struct GlassClosedTerminals: Identifiable, Equatable {
    /// The service they ran through; the library turns it into the machine.
    public let endpointID: EndpointID
    public var count: Int
    /// Why, as a sentence about them: "tmux on alpha was restarted at 10:24 AM, which ended their sessions…".
    public var reason: String
    public var id: EndpointID { endpointID }

    public init(endpointID: EndpointID, count: Int, reason: String) {
        self.endpointID = endpointID
        self.count = count
        self.reason = reason
    }

    /// "3 terminals closed. tmux on alpha was restarted at…"
    public var message: String { "\(count == 1 ? "A terminal" : "\(count) terminals") closed. \(reason)" }

    /// Closed again on the same machine before the first was dismissed: one note, counting both, with the newest why.
    public func adding(_ later: GlassClosedTerminals) -> GlassClosedTerminals {
        GlassClosedTerminals(endpointID: endpointID, count: count + later.count, reason: later.reason)
    }
}

/// Something open that isn't an open session, and when it last had input or output, for the
/// library's time in use (2026-10-20): a Mac terminal tab's local shells, which Active lists as This
/// Mac's running tmux sessions rather than as open sessions.
public struct GlassUsageActivity: Sendable, Equatable {
    /// The service it is through.
    public var endpointID: EndpointID
    public var lastActivity: Date?

    public init(endpointID: EndpointID, lastActivity: Date?) {
        self.endpointID = endpointID
        self.lastActivity = lastActivity
    }
}

public extension GlassCapability {
    /// Sessions this capability has open, newest first. Default: none.
    ///
    /// **Answered from live state every time it is asked**, never from a stored list. It is read
    /// inside a view body so that reading the capability's own `@Observable` session store
    /// registers the dependency — the same rule `GlassLibraryPanel.count` learned the hard way
    /// when a stored count said five with four things in the list.
    func openSessions() -> [GlassOpenSession] { [] }

    /// Sessions running on hosts that this device is not showing (D44). Default: none. Asked when
    /// Active appears or is refreshed — it may reach out to hosts, so never from a view body.
    func runningSessions() async -> [GlassRunningSession] { [] }

    /// Activity outside open sessions. Default: none.
    func usageActivity() -> [GlassUsageActivity] { [] }

    /// The same, with the machines that could not be asked and why (W6). Default: the running
    /// sessions, and no machine left unasked.
    func runningReport() async -> GlassRunningReport { GlassRunningReport(sessions: await runningSessions()) }

    /// Opens running sessions together, in one new window, in the order given (W13). Default:
    /// nothing, for a capability whose rows carry no attachment.
    func openRunningSessions(_ attachments: [GlassRunningAttachment]) {}

    /// The windows a running session can join as a tab. Default: none.
    func tabGroups() -> [GlassTabGroup] { [] }

    /// Opens running sessions as more tabs of a window. Default: nothing.
    func openRunningSessions(_ attachments: [GlassRunningAttachment], inTabGroup group: GlassTabGroup.ID) {}

    /// Gathers windows into one. Default: none of them is this capability's.
    func gather(tabGroups: [GlassTabGroup.ID], into destination: GlassTabGroup.ID?) -> GlassGathering? { nil }

    /// The windows it has open, for the shared layout. Default: none, and ready to say so.
    func layoutSnapshot() -> GlassLayoutSnapshot? { GlassLayoutSnapshot(windows: []) }

    /// This device's open windows changed. Default: nothing kept.
    func layoutPresenceChanged(device: String, windows: [UUID]) {}
}

public extension GlassCapabilityRegistry {
    /// Every open session, capabilities in kind order and then the standalone providers.
    ///
    /// Call this **inside a view body**. See `openSessions()` above for why.
    func openSessions() -> [GlassOpenSession] {
        registered.flatMap { $0.openSessions() } + standaloneSessions()
    }

    /// Every capability's activity outside its open sessions (2026-10-20).
    func usageActivity() -> [GlassUsageActivity] {
        registered.flatMap { $0.usageActivity() }
    }

    /// Every capability's open windows for the shared layout; nil while any of them can't say yet.
    func layoutSnapshot() -> GlassLayoutSnapshot? {
        var windows: [GlassLayoutSnapshot.Window] = []
        for capability in registered {
            guard let snapshot = capability.layoutSnapshot() else { return nil }
            windows += snapshot.windows
        }
        return GlassLayoutSnapshot(windows: windows)
    }

    /// Tells every capability this device's open windows (`GlassCapability.layoutPresenceChanged`).
    func layoutPresenceChanged(device: String, windows: [UUID]) {
        for capability in registered { capability.layoutPresenceChanged(device: device, windows: windows) }
    }

    /// Every capability's running sessions (D44). Each capability asks its own hosts together.
    func runningSessions() async -> [GlassRunningSession] {
        await runningReport().sessions
    }

    /// Every capability's running sessions, the machines it could not ask (W6), and the terminals it closed because
    /// their sessions had ended (D111), which the capability has handed over and won't report again.
    func runningReport() async -> GlassRunningReport {
        var all = GlassRunningReport()
        for capability in registered {
            let report = await capability.runningReport()
            all.sessions += report.sessions
            all.unchecked += report.unchecked
            all.closed += report.closed
            all.answered += report.answered
        }
        return all
    }

    /// Opens running sessions together (W13): each capability's own in one new window of its
    /// own, in the order given. Today only the terminal's rows carry an attachment.
    func openRunningSessions(_ attachments: [GlassRunningAttachment]) {
        var kinds: [HostServiceKind] = []
        for attachment in attachments where !kinds.contains(attachment.kind) { kinds.append(attachment.kind) }
        for kind in kinds {
            capability(for: kind)?.openRunningSessions(attachments.filter { $0.kind == kind })
        }
    }

    /// The windows here that a running session of `kind` can join as a tab (Open as Tab In).
    func tabGroups(for kind: HostServiceKind) -> [GlassTabGroup] {
        capability(for: kind)?.tabGroups() ?? []
    }

    /// Opens running sessions as more tabs of `group`, a window their capability listed.
    func openRunningSessions(_ attachments: [GlassRunningAttachment], inTabGroup group: GlassTabGroup.ID) {
        guard let kind = attachments.first?.kind else { return }
        capability(for: kind)?.openRunningSessions(attachments.filter { $0.kind == kind }, inTabGroup: group)
    }

    /// Gathers windows here into one (2026-11-15): asked of each capability until one says they are its own.
    func gather(tabGroups: [GlassTabGroup.ID], into destination: GlassTabGroup.ID?) -> GlassGathering? {
        guard !tabGroups.isEmpty else { return nil }
        for capability in registered {
            if let gathered = capability.gather(tabGroups: tabGroups, into: destination) { return gathered }
        }
        return nil
    }

    /// The windows that windows chosen by `tabGroupID` can be gathered into: those of the capability listing them.
    func tabGroups(holding chosen: [GlassTabGroup.ID]) -> [GlassTabGroup] {
        guard let first = chosen.first else { return [] }
        return registered.lazy.map { $0.tabGroups() }.first { groups in groups.contains { $0.id == first } } ?? []
    }

    /// The rows to offer from inside `currentSessionID`: everything open except the session
    /// doing the asking. Pure, so the exclusion is tested without a screen.
    ///
    /// A switcher that lists the session you are already looking at invites a tap that does
    /// nothing, which is the failure this whole feature exists to remove.
    func openSessions(excluding currentSessionID: String?) -> [GlassOpenSession] {
        guard let currentSessionID else { return openSessions() }
        return openSessions().filter { $0.id != currentSessionID }
    }
}

// The Sessions control and its switcher sheet lived here from 2026-09-21 morning to evening.
// They were a fifth surface bolted onto every session's chrome; the library already knew every
// machine and only lacked which ones were live. **Active** in the library and the ⚡ in every
// toolbar replaced them — see `GlassActiveConnections.swift`.
