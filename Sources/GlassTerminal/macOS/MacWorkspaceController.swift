#if os(macOS)
#if os(macOS)
import AppKit
import Foundation
import Observation
import GlassLayers
import GlassShell
import GlassTerminalEmulator
import os
import GlassConnectionKit

extension Logger {
    /// Saving and restoring terminal windows and tabs (W7b).
    nonisolated static let workspaceRestoration = Logger(subsystem: "sh.glas", category: "workspace")
}

extension Notification.Name {
    /// A terminal tab's or window's record was written, in the defaults the notification carries
    /// as its object. The reopen list follows it (`MacWindowsToReopen`, W12).
    static let macWorkspaceRecordSaved = Notification.Name("GlassTerminal.macWorkspaceRecordSaved")
}

@MainActor
@Observable
final class MacWorkspaceController {
    private static let maximumEncodedBytes = 128 * 1024

    private(set) var state: MacWorkspaceRestorationState
    private(set) var sessionsByPaneID: [UUID: TerminalSession] = [:] {
        didSet { if isCoordinating, isOnServer { Self.serverTerminalCame?(self) } }
    }
    private(set) var loadingPaneIDs: Set<UUID> = []
    /// SSH connections under way, by pane: the controller's, so no view's lifetime ends one
    /// (`startSSHPaneIfNeeded`). Cancelled when the pane or the tab closes.
    @ObservationIgnored private var sshConnectionsByPaneID: [UUID: Task<Void, Never>] = [:]
    private(set) var errorsByPaneID: [UUID: String] = [:]
    private(set) var pendingCredentialErrorsByPaneID: [UUID: SessionOpenError] = [:]
    private(set) var explicitStartupCommandsByPaneID: [UUID: String] = [:]
    private var retainedStartupTicketsByPaneID: [UUID: TerminalStartupCommandTicket] = [:]
    private(set) var localRuntimesByPaneID: [UUID: SwiftTermLocalProcessRuntime] = [:]
    private(set) var localProcessStatusesByPaneID: [UUID: String] = [:]
    private(set) var recordersByPaneID: [UUID: SessionRecorder] = [:]
    private(set) var findTargetPaneID: UUID?
    private(set) var findRequest = TerminalFindRequest.none
    private(set) var isClosed = false
    /// Why this tab's saved layout could not be read, or nil. The record is then left exactly as
    /// it was, never written over, until the tab is closed, which discards it on purpose (W7b).
    private(set) var restorationFailure: String?
    /// A layout made here rather than read from the record: saved when a window shows the tab or
    /// changes, never by init, so a controller made and thrown away writes nothing (W7b).
    @ObservationIgnored private var hasUnsavedState = false
    /// Panes its workgroup has just opened, which write a tmux name they claim back to it, once
    /// (W4b). Not panes restored later: their workgroup may have changed since.
    @ObservationIgnored private var panesOpenedFromWorkgroup: Set<UUID> = []
    var pendingSSHAxis: MacWorkspaceSplitAxis?

    private let defaults: UserDefaults
    private let startupCommandBroker: MacStartupCommandBroker
    private let liveSessionBroker: MacLiveSessionBroker
    private var startupTicketIDsByPaneID: [UUID: UUID] = [:]
    private var lifecycleGeneration: UInt64 = 0

    let workgroupID: UUID?
    let workgroupName: String?
    let workgroupColor: ServerColorTag?
    /// The name someone gave this tab, or nil for the automatic one (`MacWorkspaceTabNaming`).
    private(set) var tabLabel: String?
    /// Agent tabs (phase 2): whether an agent here may open and drive tabs, or which tab drives this one. Saved with
    /// the window; changed through it (`MacWorkspaceWindowController.setAgentRole`).
    var agentRole = MacAgentTabRole()
    /// The tabs its agent opened collapsed under it in the sidebar (D126). Saved with the window, and goes where the tab
    /// goes; changed through it (`MacWorkspaceWindowController.setCollapsesAgentsTabs`).
    var collapsesAgentsTabs = false
    /// Told when this tab changes its own role (a person typed in a worker tab), so its window saves it.
    @ObservationIgnored var agentRoleChanged: (() -> Void)?
    /// Agent tabs (phase 3): a pane's notice the person dismissed (`MacGlassToolsNotice`), until its program starts
    /// again: when the dismissed one started (`MacWorkspacePaneContext.programStarted`; -1 for not known).
    var glassNoticeDismissed: [UUID: TimeInterval] = [:]

    /// Agent tabs on a server (D129): `glass` for each pane of an allowed tab there, and the panes that say so now.
    var agentCommand: [UUID: MacServerAgentCommand] = [:]
    var agentNoticeShows: Set<UUID> = []
    /// Told as a pane of an allowed tab gets its terminal, to listen for `glass` there. Set by the app as it launches;
    /// nil in tests, which reach no server.
    static var serverTerminalCame: ((MacWorkspaceController) -> Void)?

    /// What a pane's notice is keyed by: its program's start.
    static func noticeKey(_ started: Date?) -> TimeInterval { started?.timeIntervalSince1970 ?? -1 }
    /// What each pane's terminal says about itself, for the automatic name.
    private(set) var paneContextByPaneID: [UUID: MacWorkspacePaneContext] = [:]
    /// The shortest time between two changes of the automatic name; zero applies every change.
    @ObservationIgnored var paneContextInterval: Duration = .milliseconds(500)
    @ObservationIgnored private var pendingPaneContextByPaneID: [UUID: MacWorkspacePaneContext] = [:]
    @ObservationIgnored private var paneContextFlush: Task<Void, Never>?
    /// The repository each pane's folder is in, with its branch (W11): the line under the tab's
    /// name, and its name when no program titled it.
    private(set) var repositoryByPaneID: [UUID: TerminalRepository] = [:]
    /// The least time between two lookups of a pane whose folder has not changed: a checkout
    /// changes the branch. A host is asked over the network, so less often. Tests set zero.
    @ObservationIgnored var localRepositoryInterval: Duration = .seconds(5)
    @ObservationIgnored var remoteRepositoryInterval: Duration = .seconds(15)
    @ObservationIgnored var repositoryCache = TerminalRepositoryCache.shared
    /// Where a local walk stops; tests give their own.
    @ObservationIgnored var repositoryHome: String? = NSHomeDirectory()
    @ObservationIgnored private var repositoryLookups: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var repositoryLookedUpAt: [UUID: ContinuousClock.Instant] = [:]
    /// Panes whose folder changed during their lookup: looked up again when it ends.
    @ObservationIgnored private var repositoryFolderChanged: Set<UUID> = []
    /// What each pane's tmux session was last told, so it is told only of a change.
    @ObservationIgnored private var sharedRepositoryByPaneID: [UUID: TerminalRepository?] = [:]
    @ObservationIgnored private var repositoryWrite: Task<Void, Never>?
    @ObservationIgnored private var pendingScrollByPaneID: [UUID: Double] = [:]
    @ObservationIgnored private var scrollFlush: Task<Void, Never>?
    /// A terminal in this tab printed something in the last moment: the sidebar's activity wave.
    private(set) var isProducingOutput = false
    @ObservationIgnored private var quietTask: Task<Void, Never>?
    /// How long after the last output a tab still counts as busy.
    static let activityLinger: Duration = .milliseconds(1_200)

    init(
        workspaceID: UUID,
        startsEmptyIfUnrestored: Bool = false,
        defaults: UserDefaults = .standard
    ) {
        self.defaults = defaults
        self.startupCommandBroker = .shared
        self.liveSessionBroker = .shared
        self.workgroupID = nil
        self.workgroupName = nil
        self.workgroupColor = nil
        self.tabLabel = nil
        let loaded = Self.load(
            workspaceID: workspaceID,
            startsEmptyIfUnrestored: startsEmptyIfUnrestored,
            initialPaneIntent: nil,
            defaults: defaults
        )
        self.state = loaded.state
        self.restorationFailure = loaded.failure
    }

    convenience init(
        request: MacWorkspaceLaunchRequest,
        startupCommandBroker: MacStartupCommandBroker = .shared,
        liveSessionBroker: MacLiveSessionBroker = .shared,
        defaults: UserDefaults = .standard
    ) {
        self.init(
            request: request.tabs[0],
            startupCommandBroker: startupCommandBroker,
            liveSessionBroker: liveSessionBroker,
            defaults: defaults
        )
    }

    init(
        request: MacWorkspaceTabRequest,
        startupCommandBroker: MacStartupCommandBroker = .shared,
        liveSessionBroker: MacLiveSessionBroker = .shared,
        defaults: UserDefaults = .standard
    ) {
        self.defaults = defaults
        self.startupCommandBroker = startupCommandBroker
        self.liveSessionBroker = liveSessionBroker
        self.workgroupID = request.workgroupID
        self.workgroupName = request.workgroupName
        self.workgroupColor = request.workgroupColor
        self.tabLabel = request.tabLabel
        self.agentRole = request.agentRole ?? MacAgentTabRole()
        self.collapsesAgentsTabs = request.collapsesAgentsTabs == true
        let loaded = Self.load(
            workspaceID: request.workspaceID,
            startsEmptyIfUnrestored: request.startsEmpty,
            initialPaneIntent: request.initialPaneIntent,
            defaults: defaults
        )
        self.state = loaded.state
        self.restorationFailure = loaded.failure
        var acceptedInitialLayout = false
        if !loaded.hadRestorationData, let initial = request.initialState,
           let validated = try? initial.validated(for: request.workspaceID) {
            self.state = validated
            acceptedInitialLayout = true
            startupTicketIDsByPaneID = request.paneStartupTicketIDs ?? [:]
            if request.workgroupID != nil {
                panesOpenedFromWorkgroup = Set(validated.root?.panes.filter { $0.intent.sourceSessionIndex != nil }.map(\.id) ?? [])
            }
        } else {
            for id in request.paneStartupTicketIDs?.values ?? Dictionary<UUID, UUID>().values {
                startupCommandBroker.discard(id)
            }
        }
        if !loaded.hadRestorationData,
           let paneID = loaded.state.focusedPaneID,
           let ticketID = request.startupTicketID {
            startupTicketIDsByPaneID[paneID] = ticketID
        } else if let ticketID = request.startupTicketID {
            startupCommandBroker.discard(ticketID)
        }
        if !loaded.hadRestorationData,
           let paneID = loaded.state.focusedPaneID,
           let pane = loaded.state.root?.pane(id: paneID),
           let ticketID = request.liveSessionTicketID {
            if let ticket = liveSessionBroker.claim(ticketID) {
                if pane.intent.kind == .ssh,
                   pane.intent.serverID == ticket.session.server.id {
                    sessionsByPaneID[paneID] = ticket.session
                    observeOutput(of: ticket.session.terminalHostModel)
                    watch(ticket.session, for: paneID)
                    // Connect, or Active's Open: the pane keeps the session's tmux name, now or
                    // once it claims one, so a relaunch reattaches (W4b). Saved with the window.
                    if let name = ticket.session.tmuxSessionName { setSSHTmuxSession(name, for: paneID) }
                    keepClaimedSSHTmuxSession(of: ticket.session, paneID: paneID, settingsManager: nil)
                } else {
                    ticket.discard()
                    errorsByPaneID[paneID] = "The prepared terminal session did not match its launch request."
                }
            } else {
                errorsByPaneID[paneID] = "The prepared terminal session expired before its window opened."
            }
        } else if let ticketID = request.liveSessionTicketID {
            liveSessionBroker.discard(ticketID)
        }
        for (paneID, ticketID) in startupTicketIDsByPaneID {
            guard state.root?.pane(id: paneID) != nil else {
                startupCommandBroker.discard(ticketID)
                continue
            }
            if let ticket = startupCommandBroker.claim(ticketID) {
                retainedStartupTicketsByPaneID[paneID] = ticket
                explicitStartupCommandsByPaneID[paneID] = ticket.command
            }
        }
        startupTicketIDsByPaneID.removeAll()
        let assignedTmuxSessions = assignLocalTmuxSessions()
        // Unselected tabs may never receive a focus or layout event, so their fresh trees are
        // saved with their window (`saveIfUnsaved`), not here: a controller SwiftUI makes and
        // throws away wrote records — a new empty tab, a tmux name no window used (W7b).
        // Existing malformed restoration data is deliberately left untouched.
        hasUnsavedState = (!loaded.hadRestorationData && (request.initialState == nil || acceptedInitialLayout))
            || (loaded.hadRestorationData && assignedTmuxSessions)
    }

    var workspaceID: UUID { state.id }
    var restorationDescriptor: MacWorkspaceTabDescriptor {
        var request = MacWorkspaceTabRequest(
            workspaceID: workspaceID,
            workgroupID: workgroupID,
            workgroupName: workgroupName,
            workgroupColor: workgroupColor,
            tabLabel: tabLabel
        )
        request.agentRole = agentRole == MacAgentTabRole() ? nil : agentRole
        request.collapsesAgentsTabs = collapsesAgentsTabs ? true : nil
        return MacWorkspaceTabDescriptor(request)
    }
    var focusedPaneID: UUID? { state.focusedPaneID }

    /// D44: closing this tab would stop something — a local shell, a pane still opening, or an
    /// SSH terminal not kept in tmux. Terminals in tmux, local ones included (D47), keep running,
    /// so they do not count; the same holds for quitting.
    var closeStopsWork: Bool {
        localRuntimesByPaneID.keys.contains { localTmuxSession(for: $0) == nil }
            || !loadingPaneIDs.isEmpty
            || sessionsByPaneID.values.contains(where: \.closeStopsWork)
    }
    var hasTerminalsInTmux: Bool { sessionsByPaneID.values.contains(where: \.survivesClose) || hasLocalTerminalsInTmux }
    var hasLocalTerminalsInTmux: Bool { localRuntimesByPaneID.keys.contains { localTmuxSession(for: $0) != nil } }

    func localTmuxSession(for paneID: UUID) -> String? {
        state.root?.pane(id: paneID)?.intent.localTmuxSession
    }

    /// Scrolling over a local pane in tmux scrolls tmux's history, rather than arriving as arrow
    /// keys (2026-10-08). Amounts are gathered for a frame and sent as whole lines.
    func scrollLocalTmux(_ paneID: UUID, deltaY: CGFloat, precise: Bool) -> Bool {
        // A control-mode client keeps the history: a scroll on a program's own screen is the program's.
        guard localTmuxSession(for: paneID) != nil,
              localRuntimesByPaneID[paneID]?.model.keepsHistoryUnderTmux != true else { return false }
        // A trackpad reports points, a mouse wheel lines; a terminal line is about 16 points.
        pendingScrollByPaneID[paneID, default: 0] += precise ? Double(deltaY) / 16 : Double(deltaY)
        if scrollFlush == nil {
            scrollFlush = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(30))
                self?.flushLocalTmuxScroll()
            }
        }
        return true
    }

    private func flushLocalTmuxScroll() {
        scrollFlush = nil
        let server = MacLocalTmux.server
        guard let tmux = server.executablePath() else { return pendingScrollByPaneID.removeAll() }
        for (paneID, amount) in pendingScrollByPaneID {
            let lines = Int(amount.rounded(.towardZero))
            pendingScrollByPaneID[paneID] = amount - Double(lines)
            guard lines != 0, let session = localTmuxSession(for: paneID) else { continue }
            server.scroll(session, lines, tmux)
        }
    }

    /// A local pane's tmux history and screen, for Select All (2026-10-11), read off the main thread
    /// after any scroll on its way.
    func localTmuxHistory(_ paneID: UUID) async -> String? {
        let server = MacLocalTmux.server
        guard localRuntimesByPaneID[paneID]?.model.keepsHistoryUnderTmux != true,
              let session = localTmuxSession(for: paneID), let tmux = server.executablePath() else { return nil }
        let captured: String? = await withCheckedContinuation { continuation in
            MacLocalTmux.scrollQueue.async { continuation.resume(returning: server.history(session, tmux)) }
        }
        return captured.map(TerminalTmux.historyText)
    }

    // MARK: Watch Log File (2026-10-14)

    /// Watch Log File on a path a pane printed: a tab beside this one, in this tab's window, on the
    /// same machine — this Mac, or the pane's host over a connection of its own — whose shell
    /// follows the file (`TerminalWatchFile`). A plain shell, never tmux: a watch ends with its tab.
    /// A beep when it cannot: a relative path from a folder unknown, or no window to put it in.
    func watchFile(_ path: String, from paneID: UUID) async {
        guard let request = await watchFileRequest(path, from: paneID),
              MacWorkspacePreviewRegistry.shared.tabAdder(holding: self)?(request) == true else {
            NSSound.beep()
            return
        }
    }

    /// The tab Watch Log File asks for, its command held by the startup broker; nil when it cannot.
    func watchFileRequest(_ path: String, from paneID: UUID,
                          broker: MacStartupCommandBroker = .shared) async -> MacWorkspaceTabRequest? {
        guard let pane = state.root?.pane(id: paneID) else { return nil }
        let intent: MacWorkspacePaneIntent
        var directory: String?
        switch pane.intent.kind {
        case .local:
            directory = localDirectory(for: paneID) ?? pane.intent.localDirectory
            intent = MacWorkspacePaneIntent.local(shell: pane.intent.localShell, directory: directory).startingWithoutTmux()
        case .ssh:
            guard let serverID = pane.intent.serverID else { return nil }
            // A relative path is the shell's folder's: tmux says which, where the pane runs in it.
            if TerminalWatchFile.isRelative(path), let session = sessionsByPaneID[paneID] {
                directory = await session.workingDirectory(reported: session.terminalHostModel.currentDirectory)
            }
            intent = MacWorkspacePaneIntent.ssh(serverID: serverID).startingWithoutTmux()
        }
        guard let command = TerminalWatchFile.command(for: path, in: directory),
              let ticket = broker.issue(command: command) else { return nil }
        return MacWorkspaceTabRequest(initialPaneIntent: intent, tabLabel: TerminalWatchFile.tabLabel(for: path),
                                      startupTicketID: ticket)
    }

    // MARK: Open a path (2026-10-14)

    /// Open in Editor and Show in Finder / Files on a path the pane printed (the owner, 2026-10-14:
    /// "Can we datadetector a path and open a path with a context menu?").
    private func installPathActions(on model: SwiftTermHostModel, for paneID: UUID, local: Bool) {
        model.onOpenPath = { [weak self] path in Task { await self?.openPath(path, from: paneID) } }
        model.onRevealPath = { [weak self] path in Task { await self?.revealPath(path, from: paneID) } }
        model.revealPathTitle = local ? "Show in Finder" : "Show in Files"
        // Open in Preview (2026-10-29), for what Preview opens: the file here, or a copy of the host's.
        model.onOpenInPreview = { [weak self] path in Task { await self?.openInPreview(path, from: paneID) } }
        // Quick Look over the terminal (2026-10-16): the file here, or a copy from the host.
        model.previewFile = { [weak self] path in await self?.previewFile(path, from: paneID) }
        model.previewContent = GlassTerminalRuntime.current?.filePreview
        // Open in SQL Editor (2026-10-20): the databases of the machine the pane is on.
        if let runtime = GlassTerminalRuntime.current, runtime.sqlDestinations != nil {
            model.sqlDestinations = { [weak self] in self?.sqlDestinations(for: paneID) ?? [] }
            model.onOpenSQL = { sql, database in GlassTerminalRuntime.current?.openSQL?(sql, database) }
        }
    }

    /// The databases SQL in a pane can open in: those of the machine it runs on — this Mac for a
    /// local pane, the server's machine for an SSH one.
    func sqlDestinations(for paneID: UUID) -> [SwiftTermSQLDestination] {
        guard let pane = state.root?.pane(id: paneID), let destinations = GlassTerminalRuntime.current?.sqlDestinations
        else { return [] }
        let endpoint = pane.intent.kind == .local
            ? GlassTerminalCapability.localShellEndpointID.rawValue : pane.intent.serverID
        return (endpoint.map(destinations) ?? []).map { SwiftTermSQLDestination(id: $0.id, title: $0.title) }
    }

    /// The file a pane printed the path of, on this Mac for its preview: the file itself here, or a
    /// copy of the host's (`TerminalRemotePreview`). Nil for a folder, or what isn't there.
    func previewFile(_ path: String, from paneID: UUID) async -> TerminalPreviewFile? {
        guard let found = await locatePath(path, from: paneID) else { return nil }
        guard !found.isDirectory else {
            Logger.pathPreview.notice("event=preview result=folder")
            return nil
        }
        guard found.serverID != nil else { return TerminalPreviewFile(url: URL(fileURLWithPath: found.path)) }
        guard let session = sessionsByPaneID[paneID] else {
            Logger.pathPreview.error("event=preview result=no-session")
            return nil
        }
        return await TerminalRemotePreview.fetch(found.path, from: session)
    }

    /// Open in Preview: the file on this Mac, or a copy of the host's, kept so Preview can read it
    /// after this returns (`TerminalRemotePreview`, in the caches). A beep when it is not there.
    func openInPreview(_ path: String, from paneID: UUID) async {
        guard let found = await locatePath(path, from: paneID), !found.isDirectory else {
            NSSound.beep()
            return
        }
        guard found.serverID != nil else {
            MacPreviewApp.open(URL(fileURLWithPath: found.path))
            return
        }
        guard let session = sessionsByPaneID[paneID],
              let copy = await TerminalRemotePreview.fetch(found.path, from: session) else {
            NSSound.beep()
            return
        }
        MacPreviewApp.open(copy.url)
    }

    /// Where a path a pane printed is: absolute, on this Mac or on the pane's host, and whether it
    /// is a folder. Nil when it cannot be told, or is not there.
    func locatePath(_ path: String, from paneID: UUID) async -> (path: String, serverID: UUID?, isDirectory: Bool)? {
        guard let pane = state.root?.pane(id: paneID) else {
            // The pane has closed since the path was printed.
            Logger.pathPreview.error("event=locate result=pane-not-here")
            return nil
        }
        switch pane.intent.kind {
        case .local:
            let directory = localDirectory(for: paneID) ?? pane.intent.localDirectory
            guard let absolute = TerminalPathResolution.absolute(path, directory: directory, home: NSHomeDirectory()) else { return nil }
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: absolute, isDirectory: &isDirectory) else { return nil }
            return (absolute, nil, isDirectory.boolValue)
        case .ssh:
            // On the host, as every platform finds one (`TerminalSession.locate`).
            guard let serverID = pane.intent.serverID, let session = sessionsByPaneID[paneID] else {
                Logger.pathPreview.error("event=locate result=no-session")
                return nil
            }
            guard let found = await session.locate(path) else { return nil }
            return (found.path, serverID, found.isDirectory)
        }
    }

    /// Open in Editor: a file as a tab, a folder as a project. A beep when it is not there.
    func openPath(_ path: String, from paneID: UUID) async {
        guard let found = await locatePath(path, from: paneID), let runtime = GlassTerminalRuntime.current else {
            NSSound.beep()
            return
        }
        if let serverID = found.serverID {
            let open = found.isDirectory ? runtime.openFolderAsProject : runtime.openFileInEditor
            open?(serverID, found.path)
        } else {
            runtime.openLocalInEditor?([URL(fileURLWithPath: found.path, isDirectory: found.isDirectory)])
        }
    }

    /// Show in Finder: the file selected in its folder. Show in Files: Files at its folder.
    func revealPath(_ path: String, from paneID: UUID) async {
        guard let found = await locatePath(path, from: paneID) else {
            NSSound.beep()
            return
        }
        if let serverID = found.serverID {
            GlassTerminalRuntime.current?.requestFiles(
                serverID: serverID, at: TerminalPathResolution.folder(of: found.path, isDirectory: found.isDirectory))
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: found.path)])
        }
    }

    /// Where a local pane's shell is. In tmux the process Glass started is the tmux client, whose
    /// directory never moves, so the answer is the one tmux gave.
    func localDirectory(for paneID: UUID) -> String? {
        localTmuxSession(for: paneID) == nil
            ? localRuntimesByPaneID[paneID]?.currentWorkingDirectory
            : paneContextByPaneID[paneID]?.directory
    }

    /// The same, for the focused pane alone.
    var focusedPaneCloseStopsWork: Bool {
        guard let id = focusedPaneID else { return false }
        return (localRuntimesByPaneID[id] != nil && localTmuxSession(for: id) == nil)
            || loadingPaneIDs.contains(id) || sessionsByPaneID[id]?.closeStopsWork == true
    }
    /// The AI agent a pane is running (2026-10-14): from tmux's answer for a pane in tmux, here or
    /// on its host; from this Mac's process table for a local pane outside tmux; else, for Claude
    /// Code, from the title it set.
    func agent(for paneID: UUID) -> TerminalAgent? {
        let context = paneContextByPaneID[paneID]
        if localRuntimesByPaneID[paneID] != nil, localTmuxSession(for: paneID) == nil {
            let commandLine = localRuntimesByPaneID[paneID]?.foregroundCommandLine.flatMap(TerminalAgent.identifyingWords)
            return TerminalAgent.identify(program: nil, arguments: commandLine, title: context?.title)
        }
        return TerminalAgent.identify(program: context?.program, arguments: context?.programArguments,
                                      title: context?.title)
    }

    /// The agent the focused pane is running, if any.
    var focusedAgent: TerminalAgent? { focusedPaneID.flatMap(agent(for:)) }

    /// The agent the sidebar shows for this tab (`TerminalTabMark`): the focused pane's, else the
    /// first pane's that runs one.
    var tabAgent: TerminalAgent? {
        focusedAgent ?? state.root?.paneIDs.lazy.compactMap(agent(for:)).first
    }

    var focusedPane: MacWorkspacePane? {
        guard let focusedPaneID else { return nil }
        return state.root?.pane(id: focusedPaneID)
    }

    /// The focused pane's terminal, local or on another machine, if it has been made; asking starts nothing.
    var focusedTerminalModel: SwiftTermHostModel? {
        guard let focusedPaneID else { return nil }
        return localRuntimesByPaneID[focusedPaneID]?.model ?? sessionsByPaneID[focusedPaneID]?.terminalHostModel
    }

    var isEmpty: Bool { state.root == nil }
    var windowTitle: String {
        switch (workgroupName, tabLabel) {
        case let (.some(workgroup), .some(tab)): "\(workgroup) · \(tab)"
        case let (.some(workgroup), .none): workgroup
        case let (.none, .some(tab)): tab
        case (.none, .none): "Terminal"
        }
    }
    /// Not in a tab whose saved layout couldn't be read: a new pane would be saved over it.
    var canAddPane: Bool {
        restorationFailure == nil
            && (state.root?.paneIDs.count ?? 0) < MacWorkspaceRestorationState.maximumPaneCount
    }

    func windowIdentity(
        servers: [ServerConfiguration],
        localUsername: String = NSUserName(),
        home: String? = NSHomeDirectory()
    ) -> MacWorkspaceWindowIdentity {
        guard let focusedPane else {
            if restorationFailure != nil {
                return MacWorkspaceWindowIdentity(title: tabLabel ?? "Tab Not Restored",
                                                  subtitle: "Its saved layout couldn't be read")
            }
            return MacWorkspaceWindowIdentity(
                title: windowTitle == "Terminal" ? "New Terminal" : windowTitle,
                subtitle: nil
            )
        }

        switch focusedPane.intent.kind {
        case .local:
            // The subtitle is where it stands: on this Mac, "user@localhost" said nothing two
            // local tabs did not share.
            let context = paneContextByPaneID[focusedPane.id]
            let repository = repositoryByPaneID[focusedPane.id]
            // Named, else configured, else what the terminal says, else the workgroup, else the
            // tmux session as Active names it, else the shell.
            let shell = localRuntimesByPaneID[focusedPane.id]?.launchedShell.map { ($0 as NSString).lastPathComponent }
            let title = tabLabel ?? focusedPane.intent.label
                ?? MacWorkspaceTabNaming.automaticTitle(context, repository: repository, home: home) ?? workgroupName
                ?? focusedPane.intent.localTmuxSession.map(MacWorkspaceTabNaming.tmuxDisplayName)
                ?? (shell == "tmux" ? nil : shell) ?? "Local"
            // Where it is — `repo · branch` in a repository (W11), else the folder — unless the
            // title already says exactly that: "~" over "~" said it twice and nothing else
            // (2026-10-08). Then the machine, as before.
            let location = TerminalSessionNaming.location(directory: context?.directory, home: home, repository: repository)
            var subtitle = location.flatMap { $0 == title ? nil : $0 } ?? "\(localUsername)@localhost"
            if focusedPane.intent.localTmuxSession != nil { subtitle += " · in tmux" }
            if let status = localProcessStatusesByPaneID[focusedPane.id] { subtitle += " — \(status)" }
            return MacWorkspaceWindowIdentity(title: title, subtitle: subtitle)
        case .ssh:
            let server = session(for: focusedPane.id)?.server
                ?? servers.first(where: { $0.id == focusedPane.intent.serverID })
            guard let server else {
                return MacWorkspaceWindowIdentity(
                    title: tabLabel ?? workgroupName ?? "SSH Terminal",
                    subtitle: nil
                )
            }
            // A remote directory is named by its last part; in tmux the host says its home, which
            // names nothing, as Active and every other device have it (W19). In a repository the
            // line says it, then the machine (W11).
            let context = paneContextByPaneID[focusedPane.id]
            let repository = repositoryByPaneID[focusedPane.id]
            let connection = "\(server.username)@\(server.host):\(server.port)"
            return MacWorkspaceWindowIdentity(
                title: tabLabel ?? focusedPane.intent.label
                    ?? MacWorkspaceTabNaming.automaticTitle(context, repository: repository, home: context?.home)
                    ?? server.name,
                subtitle: Self.connectionSubtitle(
                    TerminalSessionNaming.location(directory: nil, home: nil, repository: repository)
                        .map { "\($0) · \(connection)" } ?? connection,
                    state: session(for: focusedPane.id)?.state
                )
            )
        }
    }

    /// What a tab's row says when the pointer rests on it (the owner, 2026-10-20: "Since we got rid
    /// of the bottom status for tmux, let's add an Apple way to see the session info"): for each of
    /// its terminals, the tmux session it is kept in and where, what runs in it and in which folder.
    func sessionHelp(servers: [ServerConfiguration], home: String? = NSHomeDirectory()) -> String? {
        guard let panes = state.root?.panes, !panes.isEmpty else { return nil }
        let described = panes.map { pane -> MacWorkspaceSessionHelp.Pane in
            let context = paneContextByPaneID[pane.id]
            let program = agent(for: pane.id)?.displayName ?? context?.program
            switch pane.intent.kind {
            case .local:
                return .init(tmuxSession: pane.intent.localTmuxSession, machine: nil, connection: nil,
                             program: program, directory: context?.directory)
            case .ssh:
                let session = session(for: pane.id)
                let server = session?.server ?? servers.first { $0.id == pane.intent.serverID }
                return .init(tmuxSession: session?.tmuxSessionName, machine: server?.name,
                             connection: server.map { "\($0.username)@\($0.host)" },
                             program: program, directory: context?.directory)
            }
        }
        return MacWorkspaceSessionHelp.text(described, home: home)
    }

    /// Get Info for this tab (2026-11-19, the owner: "a right click > Get Info... on the tabs so finding its tmux name
    /// is easier"): each pane's session, machine, when tmux made the session, folder and program, from what the tab
    /// knows now. `askingTheMachines` adds who else has each session open.
    func sessionInfo(servers: [ServerConfiguration], home: String? = NSHomeDirectory()) -> [TerminalSessionInfo] {
        guard let panes = state.root?.panes else { return [] }
        return panes.enumerated().map { index, pane in
            var info = paneInfo(index: index, pane: pane, panes: panes, servers: servers, home: home)
            let model = sessionsByPaneID[pane.id]?.terminalHostModel ?? localRuntimesByPaneID[pane.id]?.model
            info.state = model.flatMap { TerminalTabActivity.of([$0.programStatus])?.description }
            return info
        }
    }

    private func paneInfo(index: Int, pane: MacWorkspacePane, panes: [MacWorkspacePane], servers: [ServerConfiguration],
                          home: String?) -> TerminalSessionInfo {
        let context = paneContextByPaneID[pane.id]
        let title = MacWorkspaceTabNaming.automaticTitle(context, home: home) ?? pane.intent.label
            ?? (panes.count == 1 ? tabLabel : nil) ?? "Terminal \(index + 1)"
        let running = agent(for: pane.id)?.displayName ?? context?.program
        let folder = TerminalSessionInfo.folder(context?.directory, home: home)
        switch pane.intent.kind {
        case .local:
            var info = TerminalSessionInfo(
                id: pane.id, title: title, machine: "This Mac", tmuxSession: pane.intent.localTmuxSession,
                created: pane.intent.localTmuxSessionCreated.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                folder: folder, running: running)
            // The agent's plan as it last said it; asked again in `sessionInfoAskingTheMachines`.
            info.limits = agent(for: pane.id).flatMap { AgentPlanLimitsStore.shared.limits[$0]?.summary() }
            return info
        case .ssh:
            if let terminal = session(for: pane.id) {
                var info = terminal.sessionInfo(title: title)
                info.id = pane.id
                info.folder = info.folder ?? folder
                info.running = info.running ?? running
                return info
            }
            let server = servers.first { $0.id == pane.intent.serverID }
            return TerminalSessionInfo(
                id: pane.id, title: title, machine: server?.name ?? "Its machine", tmuxSession: pane.intent.sshTmuxSession,
                created: pane.intent.sshTmuxSessionCreated.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                folder: folder, running: running)
        }
    }

    /// The same, with each machine asked who else has the session open: this Mac's tmux for a local pane (less the
    /// panes here that show it), the host for an SSH pane's terminal.
    func sessionInfoAskingTheMachines(servers: [ServerConfiguration],
                                      local: () -> [TerminalTmux.Session]? = {
                                          MacLocalTmux.server.executablePath().flatMap { MacLocalTmux.listing(tmux: $0) }
                                      }) async -> [TerminalSessionInfo] {
        var infos = sessionInfo(servers: servers)
        let panes = state.root?.panes ?? []
        let localSessions = panes.contains { $0.intent.kind == .local && $0.intent.localTmuxSession != nil } ? local() : nil
        for (index, pane) in panes.enumerated() where index < infos.count {
            switch pane.intent.kind {
            case .local:
                // The agent's plan, as the agent says it (Plan Limits): asked now when it never has been, else when
                // due. Codex's own session files where it couldn't be asked (phase 1f), read off the main actor.
                if let agent = agent(for: pane.id), AgentPlanLimitsReader.agents.contains(agent) {
                    let store = AgentPlanLimitsStore.shared
                    if store.limits[agent] == nil {
                        await store.refresh(agent, ifOlderThan: AgentPlanLimitsStore.afterTurn)?.value
                    } else {
                        store.refresh(agent)
                    }
                    if let limits = store.limits[agent] {
                        infos[index].limits = limits.summary()
                    } else if agent == .codex {
                        infos[index].limits = await Task.detached { CodexPlanLimits.newest()?.summary() }.value
                    }
                }
                guard let name = pane.intent.localTmuxSession, let localSessions else { continue }
                let own = localSessions.first { $0.isSession(name, created: pane.intent.localTmuxSessionCreated) }
                infos[index].otherClients = TerminalSessionInfo.otherClients(of: own, here: max(1, MacLocalTmux.shownCount(name)))
            case .ssh:
                guard let terminal = session(for: pane.id) else { continue }
                let asked = await terminal.sessionInfoAskingTheMachine(title: infos[index].title)
                infos[index].otherClients = asked.otherClients
                infos[index].created = infos[index].created ?? asked.created
            }
        }
        return infos
    }

    /// The tmux sessions this tab's panes are in, for Copy tmux Session Name.
    var tmuxSessionNames: [String] {
        (state.root?.panes ?? []).compactMap { pane in
            pane.intent.kind == .local ? pane.intent.localTmuxSession
                : session(for: pane.id).flatMap { $0.survivesClose ? $0.tmuxSessionName : nil } ?? pane.intent.sshTmuxSession
        }
    }

    func focusedSessionState() -> SessionState? {
        guard let focusedPaneID else { return nil }
        return session(for: focusedPaneID)?.state
    }

    /// Output arrived in one of this tab's terminals: busy now, quiet again once it stops.
    func noteOutput() {
        guard !isClosed else { return }
        if !isProducingOutput { isProducingOutput = true }
        // A program printing without pause (an agent's spinner) still has its branch checked
        // now and then: it may be the one checking out (W11).
        if repositorySweptAt.map({ ContinuousClock.now - $0 >= localRepositoryInterval }) ?? true {
            refreshRepositories()
        }
        // And what its local tmux sessions run, and their titles: read only as output settled, so an
        // agent working without pause was never named, nor marked in Show All Windows (2026-10-14).
        if localContextAskedAt.map({ ContinuousClock.now - $0 >= localRepositoryInterval }) ?? true {
            refreshLocalTmuxContext()
        }
        quietTask?.cancel()
        quietTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.activityLinger)
            guard !Task.isCancelled, let self else { return }
            isProducingOutput = false
            // An SSH pane's terminal reads its own session as its output settles (W19).
            refreshLocalTmuxContext()
            refreshRepositories()
        }
    }

    /// D47: tmux keeps a shell's title and directory from the terminal outside it, so a tab in
    /// tmux asks tmux what its panes show once output settles, and what its sessions are called
    /// (W6, W19). One read answers every local tab (`MacLocalTmuxContextReads`), through
    /// `MacLocalTmux.server`, which tests replace.
    func refreshLocalTmuxContext() {
        guard !isClosed, localRuntimesByPaneID.keys.contains(where: { localTmuxSession(for: $0) != nil }) else { return }
        localContextAskedAt = .now
        MacLocalTmux.contextReads.ask(self)
    }
    @ObservationIgnored private var localContextAskedAt: ContinuousClock.Instant?

    /// Everything its panes' tmux sessions say, read now where a read is due: as Show All Windows
    /// opens, so its marks are of what runs now (2026-10-14).
    func refreshPaneStates() {
        refreshLocalTmuxContext()
        for terminal in sessionsByPaneID.values { terminal.readTmuxPaneIfDue() }
    }

    /// What this Mac's tmux said its sessions show, by session: each local pane in tmux takes its
    /// own. A name given here after the read was asked (`generation`) is not replaced by the name
    /// the read found.
    func applyLocalTmuxContexts(_ contexts: [String: MacWorkspacePaneContext], askedAt generation: UInt64) {
        guard !isClosed else { return }
        for paneID in state.root?.paneIDs ?? [] where localRuntimesByPaneID[paneID] != nil {
            guard let session = localTmuxSession(for: paneID), let context = contexts[session] else { continue }
            if let created = context.sessionCreated { keepSessionCreated(created, for: paneID) }
            setPaneContext(context, for: paneID)
            // A bell its session keeps, shown on no device: rung while this pane wasn't attached (2026-11-15).
            if context.bell { localRuntimesByPaneID[paneID]?.model.bellNotice.sessionKeepsOne() }
            if generation == givenNameGeneration { followSessionName(context.givenName, for: paneID) }
        }
    }

    /// A local pane only joins its tmux session — never makes it again, empty, in its first folder — once it has been in
    /// it (2026-11-19): it knows when tmux made it, and no workgroup's startup command waits for a session made for it.
    /// Both ways a pane starts ask (`startLocalPanes`, `MacLocalTerminalPaneView`): whichever starts it first decides.
    func joinsLocalTmuxSession(_ pane: MacWorkspacePane) -> Bool {
        pane.intent.localTmuxSession != nil && pane.intent.localTmuxSessionCreated != nil
            && retainedStartupTicketsByPaneID[pane.id] == nil
    }

    /// The pane keeps when tmux made the session it is in (2026-11-19), saved with the tab: a relaunch joins that
    /// session again, and doesn't reopen the pane once it is gone or another has its name.
    private func keepSessionCreated(_ created: Int, for paneID: UUID) {
        guard !isClosed, let root = state.root, let pane = root.pane(id: paneID),
              pane.intent.tmuxSessionCreated != created else { return }
        state.root = root.updatingPane(id: paneID) { pane in
            if pane.intent.kind == .local { pane.intent.localTmuxSessionCreated = created }
            else { pane.intent.sshTmuxSessionCreated = created }
        }
        if !hasUnsavedState { persist() }
    }

    private func observeOutput(of model: SwiftTermHostModel) {
        model.onOutputActivity = { [weak self] in self?.noteOutput() }
        // Agent tabs (phase 2): a person typing in a worker tab takes it over; the driver's sends wait.
        model.onUserInput = { [weak self, weak model] in
            model?.readScreenNow()
            self?.personTyped()
        }
        // A pane made while its tab is in front is in sight from the start.
        model.bellNotice.isInSight = panesInSight
    }

    // MARK: The bell (2026-11-03)

    /// Every pane's terminal, SSH and local.
    private var paneModels: [SwiftTermHostModel] {
        (state.root?.paneIDs ?? []).compactMap { sessionsByPaneID[$0]?.terminalHostModel ?? localRuntimesByPaneID[$0]?.model }
    }

    /// A terminal in this tab rang its bell out of sight, and has not been seen since (`TerminalBellNotice`): one of
    /// the things it can want (`attention`).
    var bellUnseen: Bool { paneModels.contains { $0.bellNotice.isUnseen } }

    /// How many of this tab's terminals rang their bell out of sight and haven't been seen: the Dock icon's badge
    /// counts them (`MacBellBadge`).
    var unseenBellCount: Int { paneModels.filter { $0.bellNotice.isUnseen }.count }

    // MARK: Agent tabs (phase 2)

    /// The session whose agent opened this tab's, as its machine's listing says (`TerminalTmux.driverOption`,
    /// `TerminalWorkerFollower`): drawn under the tab showing it, as a worker this app opened is by its role — for one
    /// opened from Active, or from another machine (2026-11-28). Shown only; it drives nothing.
    var sessionLead: TerminalTmux.Lead?

    /// Whether a pane of this tab is on `lead`'s session.
    func holds(_ lead: TerminalTmux.Lead) -> Bool {
        (state.root?.paneIDs ?? []).contains { paneID in
            if let name = localTmuxSession(for: paneID) { return lead.names(name: name, created: nil) }
            guard let terminal = sessionsByPaneID[paneID], let name = terminal.tmuxSessionName else { return false }
            return lead.names(name: name, created: terminal.tmuxSessionCreated)
        }
    }

    /// A tab that may be allowed to coordinate: every pane on this Mac, or every one on one server (D129), and not itself
    /// opened by an agent.
    var canCoordinate: Bool {
        guard !agentRole.isWorker, let panes = state.root?.panes, !panes.isEmpty else { return false }
        return panes.allSatisfy { $0.intent.kind == .local } || isOnServer
    }

    /// Every pane is a terminal on one and the same server.
    var isOnServer: Bool {
        guard let panes = state.root?.panes, let server = panes.first?.intent.serverID else { return false }
        return panes.allSatisfy { $0.intent.kind == .ssh && $0.intent.serverID == server }
    }

    /// Whether agents on `server` (nil: this Mac) may ask in this tab. Its switch is for the machine it was turned on for:
    /// a tab can come to be on another as terminals are added to it and closed.
    func allowsCoordination(on server: UUID?) -> Bool { agentRole.allowsCoordination && agentRole.server == server }

    /// What its switch shows. In a tab on more than one machine, on is still on, to be turned off.
    var isCoordinating: Bool {
        agentRole.allowsCoordination && (!canCoordinate || agentRole.server == serverOfAll)
    }

    private var serverOfAll: UUID? { isOnServer ? state.root?.panes.first?.intent.serverID : nil }

    /// `role`, with the machine this tab is on when it turns the switch on.
    func stamped(_ role: MacAgentTabRole) -> MacAgentTabRole {
        guard role.allowsCoordination, !isCoordinating else { return role }
        var role = role
        role.server = serverOfAll
        return role
    }

    private func personTyped() {
        guard agentRole.isWorker, !agentRole.takenOver else { return }
        // Answering what its agent waits for (a folder's trust, a permission, a question) is what glass leaves to the
        // person, so it isn't taking the tab over: the driver sends again once the agent is back at its prompt. (The
        // owner, 2026-11-30: two workers taken over by answering their first-run trust prompts, then handed back by
        // hand before their briefs could go.)
        if programActivity?.needsYou == true { return }
        agentRole.takenOver = true
        MacAgentTabs.logger.info("a person took over \(self.agentRole.handle ?? "?", privacy: .public)")
        agentRoleChanged?()
    }

    // MARK: What the agents say (agent tabs, phase 1)

    /// What this tab's agents report of themselves (OSC 7501, `TerminalTabActivity`); nil when none reports.
    var programActivity: TerminalTabActivity? { TerminalTabActivity.of(paneModels.map(\.programStatus)) }

    /// Turns begun and ended across the tab's terminals, whoever is looking (`TerminalProgramStatus.turnsBegun`):
    /// what `glass wait` counts from.
    var programTurns: MacAgentTabs.Turns {
        paneModels.reduce(into: MacAgentTabs.Turns()) {
            $0.begun += $1.programStatus.turnsBegun
            $0.ended += $1.programStatus.turnsEnded
        }
    }

    /// How many helpers the tab's agents have at work in the background (Claude Code's background agents): the count
    /// on its mark.
    var helpersWorking: Int { paneModels.reduce(0) { $0 + $1.programStatus.helpersWorking } }

    /// The permission mode its agent's footer shows (`TerminalProgramStatus.permissionMode`); nil where none is read.
    var permissionMode: String? { paneModels.lazy.compactMap(\.programStatus.permissionMode).first }

    /// Every agent in the tab is at rest itself, only its helpers at work: its prompt takes typing as at any rest.
    var onlyHelpersWorking: Bool {
        helpersWorking > 0 && paneModels.allSatisfy { model in
            let status = model.programStatus
            switch status.activity {
            case .working?: return status.onlyHelpersWorking
            case .needsYou?: return false
            case .done?, .error?, .idle?, nil: return true
            }
        }
    }

    /// The sidebar mark's pulse: a reporting agent's own word for it; else output arriving, as before. An agent that
    /// says it is idle doesn't pulse when its screen redraws.
    var isWorking: Bool {
        guard let programActivity else { return isProducingOutput }
        return programActivity == .working
    }

    /// How many of this tab's terminals began waiting for the user out of sight and haven't been seen: the Dock
    /// icon's badge counts them with unseen bells (`MacBellBadge`).
    var unseenNeedsYouCount: Int { paneModels.filter { $0.programStatus.needsYouUnseen }.count }

    /// The pane whose terminal holds `status`, for the notification of its wait (`MacBellNotifications`).
    func paneID(holding status: TerminalProgramStatus) -> UUID? {
        (state.root?.paneIDs ?? []).first { id in
            (sessionsByPaneID[id]?.terminalHostModel ?? localRuntimesByPaneID[id]?.model)?.programStatus === status
        }
    }

    /// What this tab wants of the person, the most urgent first (`GlassAttention`): an agent in it waits, stopped with
    /// an error, a bell rang out of sight, an agent finished out of sight; else a person took it over from the agent
    /// that drives it. The bar at its row's and its card's leading edge (the owner, 2026-11-28).
    var attention: GlassAttention? {
        GlassAttention.first([programActivity?.attention, bellUnseen ? .bell : nil,
                              agentRole.takenOver ? .takenOver : nil])
    }

    /// The pane whose terminal holds `notice`, for the notification of its bell (`MacBellNotifications`).
    func paneID(holding notice: TerminalBellNotice) -> UUID? {
        (state.root?.paneIDs ?? []).first { id in
            (sessionsByPaneID[id]?.terminalHostModel ?? localRuntimesByPaneID[id]?.model)?.bellNotice === notice
        }
    }

    /// Whether this tab is in front in a window on screen, which every pane of it is then: a bell is seen as it rings,
    /// and one rung before is seen now. Told by its window (`MacWorkspaceView`).
    @ObservationIgnored private var panesInSight = false

    func setInSight(_ inSight: Bool) {
        panesInSight = inSight
        for model in paneModels where model.bellNotice.isInSight != inSight { model.bellNotice.isInSight = inSight }
    }

    /// An SSH pane's terminal reads what its tmux session says about itself — the name a tab on
    /// any device gave it, the title its program set, its folder and repository — once attached
    /// and when its output settles, at most once an interval, as terminals on every other device
    /// do (W19). Its own title and folder reports stop at tmux, so they are the session's.
    private func watch(_ terminal: TerminalSession, for paneID: UUID) {
        terminal.readsTmuxPane = true
        terminal.closesItsPane = { [weak self, weak terminal] manager in
            guard let self, let terminal,
                  sessionsByPaneID[paneID] == nil || sessionsByPaneID[paneID] === terminal else { return }
            if completeCleanSSHExit(paneID, sessionManager: manager) {
                MacWorkspacePreviewRegistry.shared.closeTab(self)
            }
        }
        terminal.terminalHostModel.onWatchFile = { [weak self] path in Task { await self?.watchFile(path, from: paneID) } }
        installPathActions(on: terminal.terminalHostModel, for: paneID, local: false)
        terminal.tmuxPaneObserved = { [weak self, weak terminal] pane, firstSinceAttach in
            guard let self, let terminal else { return }
            terminalRead(pane, firstSinceAttach: firstSinceAttach, of: terminal, for: paneID)
        }
        // Already attached — Connect hands the tab a terminal that is — it is read now.
        terminal.readTmuxPaneIfDue()
    }

    private func terminalRead(_ pane: TerminalTmux.PaneState, firstSinceAttach: Bool,
                              of terminal: TerminalSession, for paneID: UUID) {
        guard !isClosed, state.root?.pane(id: paneID) != nil,
              sessionsByPaneID[paneID] == nil || sessionsByPaneID[paneID] === terminal else { return }
        setPaneContext(MacWorkspacePaneContext(title: pane.title, directory: pane.directory, givenName: pane.givenName,
                                               home: pane.home, program: pane.program,
                                               programArguments: pane.programArguments), for: paneID)
        // The read says the repository too: no lookup of its own (W11's took two commands).
        repositoryLookedUpAt[paneID] = .now
        setRepository(pane.repository.map { .repository($0) } ?? .none, for: paneID)
        // Attached again, the session may be one made again under the same name: met anew.
        if firstSinceAttach { sessionNameByPaneID[paneID] = nil }
        if let created = pane.sessionCreated { keepSessionCreated(created, for: paneID) }
        // The terminal's own name for it: what was read, unless named here since the read began.
        followSessionName(terminal.givenName, for: paneID)
    }

    /// An SSH pane whose terminal is in tmux and reads its session.
    private func readsItsTmuxSession(_ paneID: UUID) -> Bool {
        guard let terminal = sessionsByPaneID[paneID] else { return false }
        return terminal.readsTmuxPane && terminal.survivesClose
    }

    /// Names the tab; blank goes back to the automatic name. The window saves it with its tabs.
    /// The name also goes with each tmux session the tab shows, as the session's `@glass-name`
    /// (W6): Active on every device, and a tab attaching to the session later, call it the same.
    /// Going back to the automatic name takes it away there too.
    func rename(to name: String?) {
        guard !isClosed else { return }
        tabLabel = MacWorkspaceChromeText.sanitize(name, maximumLength: MacWorkspaceTabRequest.maximumDisplayTextLength)
        // Named here: a session's earlier name, read before this, is not taken over this one.
        givenNameGeneration &+= 1
        for paneID in state.root?.paneIDs ?? [] { tellSessionTheName(of: paneID) }
    }

    /// Counts namings here, so an answer asked for before one is not taken after it.
    @ObservationIgnored private(set) var givenNameGeneration: UInt64 = 0
    /// What each pane's tmux session is called, as last read there or told from here (W19); no
    /// entry until the tab and the session first meet. A read that differs from it is a name
    /// given, or taken away, on another device.
    @ObservationIgnored private var sessionNameByPaneID: [UUID: String?] = [:]
    /// Panes in tmux whose session could not be told the tab's name when it was given — an SSH
    /// terminal not connected — and is told at its next read, rather than giving its old name back.
    @ObservationIgnored private var sessionNameOwedPaneIDs: Set<UUID> = []
    /// Told when the tab took a name from its session, so the window saves it: a name taken
    /// away elsewhere, and not saved, came back from the tab's record at the next launch.
    @ObservationIgnored var nameTakenFromSession: (@MainActor () -> Void)?

    /// Gives the pane's tmux session the tab's name, or takes it away. An SSH terminal not
    /// connected owes it until it next reads.
    private func tellSessionTheName(of paneID: UUID) {
        guard let pane = state.root?.pane(id: paneID) else { return }
        if let session = pane.intent.localTmuxSession {
            MacLocalTmux.shareGivenName(tabLabel, session: session)
        } else if let terminal = sessionsByPaneID[paneID] {
            // Its own rename keeps it in order with its reads (W11): a read begun before it is not
            // taken over it, and the next waits for it to reach the host.
            terminal.rename(to: tabLabel)
            guard terminal.survivesClose, terminal.state == .connected else {
                if terminal.usesTmux || pane.intent.sshTmuxSession != nil { owe(paneID) }
                return
            }
        } else {
            if pane.intent.sshTmuxSession != nil { owe(paneID) }
            return
        }
        sessionNameOwedPaneIDs.remove(paneID)
        sessionNameByPaneID[paneID] = .some(tabLabel)
    }

    private func owe(_ paneID: UUID) {
        sessionNameOwedPaneIDs.insert(paneID)
        sessionNameByPaneID[paneID] = nil
    }

    /// A tab follows what its tmux sessions are called (W6, W19). Meeting a session — attaching,
    /// or attaching again — it takes the session's name when it has one, and otherwise gives the
    /// session its own, which a tab named before names were kept on sessions never did. From then
    /// on, a name given or taken away on another device shows here, and the window saves it. A
    /// name given here wins over a read begun before it (`givenNameGeneration`), and one the
    /// session could not be told is told at its next read.
    private func followSessionName(_ read: String?, for paneID: UUID) {
        guard !isClosed else { return }
        if sessionNameOwedPaneIDs.contains(paneID) { return tellSessionTheName(of: paneID) }
        let read = MacWorkspaceChromeText.sanitize(read, maximumLength: MacWorkspaceTabRequest.maximumDisplayTextLength)
        let known = sessionNameByPaneID[paneID]
        if known == nil, read == nil, tabLabel != nil { return tellSessionTheName(of: paneID) }
        sessionNameByPaneID[paneID] = .some(read)
        if let known, known == read { return }
        guard read != tabLabel else { return }
        tabLabel = read
        nameTakenFromSession?()
    }

    /// The title a pane's shell or program set, and its directory, as they change. A pane in
    /// tmux sees only tmux's own, so its context comes from tmux instead: this Mac's
    /// (`refreshLocalTmuxContext`), or for an SSH pane its host's (`watch`, W19).
    func updatePaneContext(title: String?, directory: String?, for paneID: UUID) {
        guard localTmuxSession(for: paneID) == nil, !readsItsTmuxSession(paneID) else { return }
        let context = MacWorkspacePaneContext(title: title, directory: directory)
        guard paneContextInterval > .zero else { return setPaneContext(context, for: paneID) }
        // At most twice a second: a program animating its title (Claude Code's spinner) would
        // otherwise retitle the window and redraw the sidebar on every frame. The first change
        // shows at once; the latest one at the end of each interval.
        guard paneContextFlush != nil else {
            setPaneContext(context, for: paneID)
            schedulePaneContextFlush()
            return
        }
        pendingPaneContextByPaneID[paneID] = context
    }

    private func schedulePaneContextFlush() {
        paneContextFlush = Task { @MainActor [weak self] in
            try? await Task.sleep(for: self?.paneContextInterval ?? .zero)
            guard let self else { return }
            let pending = pendingPaneContextByPaneID
            pendingPaneContextByPaneID = [:]
            paneContextFlush = nil
            guard !pending.isEmpty else { return }
            for (paneID, context) in pending where !readsItsTmuxSession(paneID) { setPaneContext(context, for: paneID) }
            schedulePaneContextFlush()
        }
    }

    func setPaneContext(_ context: MacWorkspacePaneContext, for paneID: UUID) {
        guard !isClosed, state.root?.pane(id: paneID) != nil else { return }
        let folderChanged = paneContextByPaneID[paneID]?.directory != context.directory
        if paneContextByPaneID[paneID] != context { paneContextByPaneID[paneID] = context }
        if folderChanged { lookUpRepository(for: paneID, folderChanged: true) }
        followScreen(of: paneID)
    }

    /// The agent in a pane, told to its terminal, which then reads that agent's screen when it reports nothing of
    /// itself (agent tabs, phase 1e: Claude Code and Antigravity in tmux).
    private func followScreen(of paneID: UUID) {
        guard let model = sessionsByPaneID[paneID]?.terminalHostModel ?? localRuntimesByPaneID[paneID]?.model else { return }
        let rules = agent(for: paneID)?.screenRules
        if model.screenRules != rules { model.screenRules = rules }
        model.noteSessionTitle(paneContextByPaneID[paneID]?.title)
    }

    // MARK: Repository and branch (W11, 2026-10-09)

    /// Looks up again the repository of every pane whose last lookup is old enough.
    func refreshRepositories() {
        repositorySweptAt = .now
        for paneID in state.root?.paneIDs ?? [] { lookUpRepository(for: paneID, folderChanged: false) }
    }

    @ObservationIgnored private var repositorySweptAt: ContinuousClock.Instant?

    /// Which repository a pane's folder is in, and its branch: at once when the folder changed,
    /// otherwise at most once an interval. A local folder's files are read here; a host is asked,
    /// for the folder tmux says its shell is in, or the one the shell reported (OSC 7).
    private func lookUpRepository(for paneID: UUID, folderChanged: Bool) {
        guard !isClosed, let pane = state.root?.pane(id: paneID) else { return }
        guard repositoryLookups[paneID] == nil else {
            if folderChanged { repositoryFolderChanged.insert(paneID) }
            return
        }
        let interval = pane.intent.kind == .local ? localRepositoryInterval : remoteRepositoryInterval
        if !folderChanged, let last = repositoryLookedUpAt[paneID], ContinuousClock.now - last < interval { return }
        let cache = repositoryCache
        let reported = paneContextByPaneID[paneID]?.directory
        let lookup: @MainActor () async -> TerminalRepositoryAnswer
        switch pane.intent.kind {
        case .local:
            guard let folder = TerminalRepository.path(fromReported: reported) else { return }
            let home = repositoryHome
            lookup = {
                await cache.answer(for: .init(host: nil, folder: folder), maximumAge: interval) {
                    await TerminalRepository.readOffMain(folder: folder, home: home)
                }
            }
        case .ssh:
            guard let terminal = sessionsByPaneID[paneID], terminal.state == .connected else { return }
            if readsItsTmuxSession(paneID) {
                // Its session's read says the folder and the repository together (W19): a new
                // folder came with its repository, and otherwise the read is asked for again.
                guard !folderChanged else { return }
                repositoryLookedUpAt[paneID] = .now
                terminal.readTmuxPaneIfDue()
                return
            }
            lookup = {
                // tmux keeps the shell's reports to itself, so in tmux it is asked where the shell is.
                guard let folder = await terminal.workingDirectory(reported: reported)
                else { return terminal.survivesClose ? .unknown : .none }
                return await cache.answer(for: .init(host: terminal.server.id, folder: folder), maximumAge: interval) {
                    guard let answer = try? await terminal.runTmuxCommand(TerminalRepository.remoteCommand(folder: folder))
                    else { return .unknown }
                    return TerminalRepository.parseRemote(answer)
                }
            }
        }
        repositoryLookedUpAt[paneID] = .now
        repositoryLookups[paneID] = Task { [weak self] in
            let answer = await lookup()
            guard let self else { return }
            repositoryLookups[paneID] = nil
            guard !isClosed, state.root?.pane(id: paneID) != nil else { return }
            setRepository(answer, for: paneID)
            if repositoryFolderChanged.remove(paneID) != nil { lookUpRepository(for: paneID, folderChanged: true) }
        }
    }

    private func setRepository(_ answer: TerminalRepositoryAnswer, for paneID: UUID) {
        guard answer != .unknown else { return }
        let repository = answer.repository
        if repositoryByPaneID[paneID] != repository { repositoryByPaneID[paneID] = repository }
        shareRepository(repository, for: paneID)
    }

    /// Keeps the repository and branch on the pane's tmux session, for Active on every device:
    /// only a change, and only the name and branch, which are all a listing carries.
    private func shareRepository(_ found: TerminalRepository?, for paneID: UUID) {
        let repository = found.map { TerminalRepository(name: $0.name, branch: $0.branch) }
        if let shared = sharedRepositoryByPaneID[paneID], shared == repository { return }
        guard let pane = state.root?.pane(id: paneID) else { return }
        if let session = pane.intent.localTmuxSession {
            sharedRepositoryByPaneID[paneID] = repository
            MacLocalTmux.shareRepository(repository, session: session)
        } else if let terminal = sessionsByPaneID[paneID], terminal.survivesClose, terminal.state == .connected,
                  let session = terminal.tmuxSessionName,
                  let command = TerminalTmux.repositoryCommand(session: session, repository: repository) {
            sharedRepositoryByPaneID[paneID] = repository
            // One after another, so the host keeps the latest.
            let previous = repositoryWrite
            repositoryWrite = Task {
                await previous?.value
                do { _ = try await terminal.runTmuxCommand(command) } catch {
                    Logger.ssh.notice("A tab's repository didn't reach its tmux session: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    private func forgetRepository(of paneID: UUID) {
        repositoryLookups.removeValue(forKey: paneID)?.cancel()
        repositoryByPaneID.removeValue(forKey: paneID)
        repositoryLookedUpAt.removeValue(forKey: paneID)
        repositoryFolderChanged.remove(paneID)
        sharedRepositoryByPaneID.removeValue(forKey: paneID)
    }

    func updateLocalProcessStatus(_ status: String?, for paneID: UUID) {
        guard !isClosed, state.root?.pane(id: paneID)?.intent.kind == .local else { return }
        localProcessStatusesByPaneID[paneID] = status
    }

    static func connectionSubtitle(_ connection: String, state: SessionState?) -> String {
        let status: String
        switch state {
        case .connected, nil: return connection
        case .connecting: status = "Connecting…"
        case .reconnecting: status = "Reconnecting…"
        case .disconnected: status = "Disconnected"
        case .error: status = "Connection failed"
        }
        return "\(connection) — \(status)"
    }

    func session(for paneID: UUID) -> TerminalSession? {
        sessionsByPaneID[paneID]
    }

    func localRuntime(for paneID: UUID) -> SwiftTermLocalProcessRuntime? {
        guard !isClosed,
              state.root?.pane(id: paneID)?.intent.kind == .local else { return nil }
        if let runtime = localRuntimesByPaneID[paneID] {
            return runtime
        }
        // Never a second tmux client for a session a tab here already shows: it would mirror
        // that tab's window. The pane says so instead (`MacWorkspaceTabContent`).
        let tmuxSession = localTmuxSession(for: paneID)
        if let tmuxSession, !MacLocalTmux.claimShown(tmuxSession) { return nil }
        let runtime = SwiftTermLocalProcessRuntime()
        localRuntimesByPaneID[paneID] = runtime
        observeOutput(of: runtime.model)
        // Its session keeps its own bell, for every device's Active; seen here, that is cleared (2026-11-15).
        if let tmuxSession { MacLocalTmux.keepBell(session: tmuxSession) }
        runtime.model.bellNotice.clearsSession = { [weak self] in
            guard let name = self?.localTmuxSession(for: paneID) else { return false }
            MacLocalTmux.clearBell(session: name)
            return true
        }
        runtime.model.onWatchFile = { [weak self] path in Task { await self?.watchFile(path, from: paneID) } }
        installPathActions(on: runtime.model, for: paneID, local: true)
        if tmuxSession != nil {
            runtime.model.onAlternateScreenScroll = { [weak self] deltaY, precise in
                self?.scrollLocalTmux(paneID, deltaY: deltaY, precise: precise) ?? false
            }
            runtime.model.onFullHistory = { [weak self] in await self?.localTmuxHistory(paneID) }
            runtime.model.onTmuxSessionRenamed = { [weak self] name in self?.localTmuxSessionRenamed(paneID, to: name) }
        }
        return runtime
    }

    /// Someone renamed a local pane's tmux session (2026-10-29): the pane, this app's note of what it
    /// shows and holds, and every workgroup that saved it go by the new name, so a relaunch or the
    /// workgroup's next open attaches to it rather than making the old one again.
    private func localTmuxSessionRenamed(_ paneID: UUID, to name: String) {
        guard !isClosed, TerminalTmux.isValidSessionName(name), let root = state.root,
              let old = root.pane(id: paneID)?.intent.localTmuxSession, old != name else { return }
        state.root = root.updatingPane(id: paneID) { $0.intent.localTmuxSession = name }
        MacLocalTmux.release(old)
        MacLocalTmux.reserve(name)
        if localRuntimesByPaneID[paneID] != nil {
            MacLocalTmux.noteHidden(old)
            MacLocalTmux.noteShown(name)
        }
        if !hasUnsavedState { persist() }
        GlassTerminalRuntime.current?.settingsManager.renameWorkgroupTmuxSession(from: old, to: name, serverID: nil)
    }

    func recorder(for paneID: UUID) -> SessionRecorder? {
        guard !isClosed,
              state.root?.pane(id: paneID) != nil else { return nil }
        if let recorder = recordersByPaneID[paneID] {
            return recorder
        }
        let recorder = SessionRecorder()
        recordersByPaneID[paneID] = recorder
        return recorder
    }

    /// Start every local pane independently of SwiftUI's lazy tab presentation, with the settings
    /// of the window it is in (W22) — what its view draws with once it is shown.
    func startLocalPanes(sessionManager: SessionManager, settingsManager: SettingsManager,
                         window: GlassWindowOverrides = GlassWindowOverrides(), onEmpty: @escaping () -> Void) {
        let profile = TerminalWindowProfile.resolved(window, settings: settingsManager)
        for pane in state.root?.panes ?? [] where pane.intent.kind == .local {
            // The session a new pane of the workgroup was given goes back to the workgroup (W4b).
            if let name = pane.intent.localTmuxSession {
                writeBackTmuxSession(name, paneID: pane.id, settingsManager: settingsManager)
            }
            // A workgroup's Mac terminal running here is this Mac's: the workgroup says so, once,
            // and other devices open it here (2026-10-29) — opened now, or back after a relaunch.
            if let workgroupID, let index = pane.intent.sourceSessionIndex {
                settingsManager.recordWorkgroupMac(workgroupID: workgroupID, index: index,
                                                   session: pane.intent.localTmuxSession)
            }
            guard let runtime = localRuntime(for: pane.id), !runtime.hasEngine,
                  let recorder = recorder(for: pane.id) else { continue }
            runtime.start(
                configuration: MacLocalTerminalConfiguration.resolve(
                    shell: pane.intent.localShell ?? settingsManager.localShell,
                    directory: pane.intent.localDirectory ?? settingsManager.localWorkingDirectory,
                    tmuxSession: pane.intent.localTmuxSession,
                    joining: joinsLocalTmuxSession(pane)
                ),
                theme: profile.theme.swiftTermTheme,
                runtimeSettings: profile.runtimeSettings,
                onOutputData: { recorder.recordOutput($0) },
                onInputData: { recorder.recordInput($0) },
                onResize: { recorder.recordResize(width: $0, height: $1) },
                onProcessReady: { [weak self, weak runtime] in
                    guard let ticket = self?.claimStartupCommand(for: pane.id) else { return }
                    _ = runtime?.processState.sendCommand(ticket.command)
                },
                onProcessTerminated: { [weak self] exitCode in
                    if recorder.isRecording { _ = recorder.stop() }
                    guard let self, !isClosed,
                          MacLocalTerminalExitPolicy.shouldClose(exitCode: exitCode,
                                                                 tmuxSession: localTmuxSession(for: pane.id),
                                                                 sessionRuns: MacLocalTerminalExitPolicy.localSessionRuns)
                    else { return }
                    removePane(pane.id, sessionManager: sessionManager)
                    if state.root == nil { onEmpty() }
                }
            )
        }
    }

    func error(for paneID: UUID) -> String? {
        errorsByPaneID[paneID]
    }

    func isLoading(_ paneID: UUID) -> Bool {
        loadingPaneIDs.contains(paneID)
    }

    var closeWarning: String? {
        if recordersByPaneID.values.contains(where: \.isRecording)
            || sessionsByPaneID.values.contains(where: { $0.recorder?.isRecording == true }) {
            return "This tab is recording. Closing it will stop the recording and disconnect its terminals."
        }
        if !loadingPaneIDs.isEmpty {
            return "This tab is still starting a connection. Closing it will cancel that connection."
        }
        if sessionsByPaneID.values.contains(where: {
            $0.state == .connected || $0.state == .connecting || $0.pendingHostKeyChallenge != nil
        }) {
            return "This tab has an SSH session. Remote command activity cannot be verified; closing it will disconnect the session."
        }
        if localRuntimesByPaneID.contains(where: { paneID, runtime in
            localTmuxSession(for: paneID) == nil
                && runtime.processState.isRunning && runtime.hasActiveChildProcesses != false
        }) {
            return "This tab has running commands, or its activity could not be verified. Closing it will stop those commands."
        }
        return nil
    }

    func focus(_ paneID: UUID) {
        guard state.root?.pane(id: paneID) != nil else { return }
        state.focusedPaneID = paneID
        persist()
    }

    func focusNextPane() {
        let paneIDs = state.root?.paneIDs ?? []
        guard !paneIDs.isEmpty else { return }
        guard let focusedPaneID,
              let index = paneIDs.firstIndex(of: focusedPaneID) else {
            focus(paneIDs[0])
            return
        }
        focus(paneIDs[(index + 1) % paneIDs.count])
    }

    func addPane(
        intent: MacWorkspacePaneIntent,
        axis: MacWorkspaceSplitAxis
    ) {
        guard canAddPane else { return }
        let newPane = MacWorkspacePane(intent: intent)
        guard let root = state.root else {
            state.root = .pane(newPane)
            state.focusedPaneID = newPane.id
            assignLocalTmuxSessions()
            persist()
            return
        }
        let targetID = state.focusedPaneID ?? root.paneIDs.first
        guard let targetID else { return }
        state.root = root.splittingPane(id: targetID, axis: axis, newPane: newPane)
        state.focusedPaneID = newPane.id
        assignLocalTmuxSessions()
        persist()
    }

    /// D47: give each local pane its tmux session while "Keep local terminals running with tmux"
    /// is on, and let go of a saved one that is no longer running once it is off. Runs as panes
    /// enter the tab, so every launch path — `startLocalPanes`, the pane view, a restart — reads
    /// one saved name. Returns whether anything changed.
    @discardableResult
    private func assignLocalTmuxSessions() -> Bool {
        guard let root = state.root else { return false }
        let enabled = defaults.bool(forKey: UserDefaultsKeys.localTmux)
        let panes = root.panes.filter {
            $0.intent.kind == .local && !$0.intent.withoutTmux && (enabled || $0.intent.localTmuxSession != nil)
        }
        guard !panes.isEmpty else { return false }
        let server = MacLocalTmux.server
        let tmux = server.executablePath()
        var running: Set<String>?
        var unreadable = false
        var held: Set<String>?
        var updated = root
        for pane in panes {
            let session = tmux.flatMap { tmux in
                MacLocalTmux.session(
                    saved: pane.intent.localTmuxSession,
                    enabled: enabled,
                    isRunning: { name in
                        if running == nil, !unreadable {
                            running = MacLocalTmux.listing(tmux: tmux).map { Set($0.map(\.name)) }
                            unreadable = running == nil
                        }
                        // Unread, a saved session is kept: it may well be running.
                        return unreadable || running?.contains(name) == true
                    },
                    allocate: {
                        // Never a name a saved workgroup holds for this Mac (W4b).
                        if held == nil {
                            held = LayoutPreset.tmuxSessionsHeld(in: SettingsManager.savedLayoutPresets(in: defaults), serverID: nil,
                                                                 thisMac: GlassTerminalRuntime.current?.thisMacServerID?())
                        }
                        return MacLocalTmux.allocateName(tmux: tmux, launch: localTmuxLaunch(for: pane), avoiding: held ?? [])
                    }
                )
            }
            // Restored, or opened from Active: no other pane is given it, running yet or not.
            if let session { MacLocalTmux.reserve(session) }
            // A workgroup's saved session, with a startup command to run: claimed first. Made
            // again, the command runs in it; still running, nothing is typed into what runs
            // there (W4b). A new name was made for this pane, so its command always runs.
            if let session, let tmux, session == pane.intent.localTmuxSession,
               retainedStartupTicketsByPaneID[pane.id] != nil {
                let claim = server.claim([session], localTmuxLaunch(for: pane), tmux)
                    .map { TerminalTmux.parseClaim($0, candidates: [session]) }
                if claim != .created(session) { retainedStartupTicketsByPaneID.removeValue(forKey: pane.id) }
            }
            guard session != pane.intent.localTmuxSession else { continue }
            updated = updated.updatingPane(id: pane.id) {
                $0.intent.localTmuxSession = session
                $0.intent.localTmuxSessionCreated = nil
            }
        }
        guard updated != root else { return false }
        state.root = updated
        return true
    }

    /// What the pane will start its session with, as `startLocalPanes` and the pane view resolve
    /// it: the pane's own shell and folder, else the Settings ones (saved in `defaults`), else
    /// the login shell and Home. A new pane has no shell running yet, so not `localDirectory(for:)`.
    private func localTmuxLaunch(for pane: MacWorkspacePane) -> MacLocalTmux.Launch {
        MacLocalTerminalConfiguration.tmuxLaunch(
            shell: pane.intent.localShell ?? defaults.string(forKey: UserDefaultsKeys.localShell),
            directory: pane.intent.localDirectory ?? defaults.string(forKey: UserDefaultsKeys.localWorkingDirectory)
        )
    }

    func requestSSHPane(axis: MacWorkspaceSplitAxis) {
        pendingSSHAxis = axis
    }

    /// `withoutTmux`: a plain shell, though the host keeps its terminals in tmux (2026-10-12).
    func addSSHPane(serverID: UUID, withoutTmux: Bool = false) {
        let axis = pendingSSHAxis ?? .horizontal
        pendingSSHAxis = nil
        let intent = MacWorkspacePaneIntent.ssh(serverID: serverID)
        addPane(intent: withoutTmux ? intent.startingWithoutTmux() : intent, axis: axis)
    }

    func cancelSSHPaneRequest() {
        pendingSSHAxis = nil
    }

    func removeFocusedPane(sessionManager: SessionManager) {
        guard let paneID = state.focusedPaneID else { return }
        removePane(paneID, sessionManager: sessionManager)
    }

    /// A local pane in tmux detaches: its session keeps running, and Active lists it (D47).
    func removePane(_ paneID: UUID, sessionManager: SessionManager) {
        guard !isClosed, let root = state.root, let pane = root.pane(id: paneID) else { return }
        if let tmuxSession = pane.intent.localTmuxSession {
            letGoOfLocalTmuxSession(tmuxSession, wasShown: localRuntimesByPaneID[paneID] != nil)
        }
        sshConnectionsByPaneID.removeValue(forKey: paneID)?.cancel()
        if let session = sessionsByPaneID.removeValue(forKey: paneID) {
            sessionManager.closeSession(session)
        }
        loadingPaneIDs.remove(paneID)
        errorsByPaneID.removeValue(forKey: paneID)
        localRuntimesByPaneID.removeValue(forKey: paneID)?.terminate()
        localProcessStatusesByPaneID.removeValue(forKey: paneID)
        paneContextByPaneID.removeValue(forKey: paneID)
        sessionNameByPaneID.removeValue(forKey: paneID)
        sessionNameOwedPaneIDs.remove(paneID)
        forgetRepository(of: paneID)
        recordersByPaneID.removeValue(forKey: paneID)?.finalize()
        discardStartupCommand(for: paneID)
        state.root = root.removingPane(id: paneID)
        state.focusedPaneID = state.root?.paneIDs.first
        // Closing the last pane is the one change that may save an empty layout over one with
        // panes; the tab closing next discards the record altogether (`discardSavedState`).
        persist(emptyingSavedLayout: true)
    }

    func updateSplitFraction(_ splitID: UUID, fraction: Double) {
        guard let root = state.root, fraction.isFinite else { return }
        state.root = root.updatingSplitFraction(id: splitID, fraction: fraction)
        persist()
    }

    /// The SSH pane here showing `server`'s tmux session `name`: one connected to it, or else one
    /// that keeps it as its session (a pane still connecting, or reconnecting). Nil when none does.
    func pane(showingServer server: UUID, sshTmuxSession name: String) -> UUID? {
        let panes = (state.root?.panes ?? []).filter { $0.intent.kind == .ssh && $0.intent.serverID == server }
        if let live = panes.first(where: { sessionsByPaneID[$0.id]?.tmuxSessionName == name }) { return live.id }
        return panes.first { $0.intent.sshTmuxSession == name }?.id
    }

    /// The pane's last attempt found no saved server by its id.
    func failedForMissingServer(_ paneID: UUID) -> Bool {
        if case .savedServerNotFound = pendingCredentialErrorsByPaneID[paneID] { return true }
        return false
    }

    func retryPane(_ paneID: UUID) {
        guard !isClosed else { return }
        errorsByPaneID.removeValue(forKey: paneID)
        pendingCredentialErrorsByPaneID.removeValue(forKey: paneID)
    }

    func disconnectSSHPane(_ paneID: UUID, sessionManager: SessionManager) {
        guard !isClosed,
              state.root?.pane(id: paneID)?.intent.kind == .ssh else { return }
        sshConnectionsByPaneID.removeValue(forKey: paneID)?.cancel()
        if let session = sessionsByPaneID.removeValue(forKey: paneID) {
            sessionManager.closeSession(session)
        }
        loadingPaneIDs.remove(paneID)
        errorsByPaneID[paneID] = "The SSH session ended. Reconnect to continue."
    }

    @discardableResult
    func completeCleanSSHExit(_ paneID: UUID, sessionManager: SessionManager) -> Bool {
        guard !isClosed,
              state.root?.pane(id: paneID)?.intent.kind == .ssh else { return false }
        let closesWorkspace = state.root?.panes.count == 1
        removePane(paneID, sessionManager: sessionManager)
        return closesWorkspace
    }

    /// Edit ▸ Find, Find Next and Find Previous, for the focused pane's find bar.
    func requestFind(_ command: TerminalFindCommand) {
        guard let focusedPaneID else { return }
        findTargetPaneID = focusedPaneID
        findRequest = TerminalFindRequest(nonce: findRequest.nonce &+ 1, command: command)
    }

    private func prepareOffscreenRenderer(for session: TerminalSession, settingsManager: SettingsManager,
                                          window: GlassWindowOverrides) {
        let model = session.terminalHostModel
        // The window's settings (W22), as its pane draws with them once shown.
        let profile = TerminalWindowProfile.resolved(window, settings: settingsManager)
        SwiftTermHostView(model: model,
            theme: profile.theme.swiftTermTheme,
            runtimeSettings: profile.runtimeSettings,
            allowsFocusOwnership: false,
            onSendData: { [weak session] data in session?.sendTerminalData(data) },
            onResize: { [weak session, weak model] columns, rows in
                // Offscreen geometry is the configured fallback, not a measured window.
                guard model?.rendererDiagnostics.isWindowAttached == true else { return }
                session?.updateTerminalGeometry(rows: rows, columns: columns)
            }
        ).prepareOffscreen(columns: session.currentTerminalGeometry.columns,
                           rows: session.currentTerminalGeometry.rows)
    }

    /// Starts the pane's connection, unless it has a session, is connecting or has failed — in a
    /// task this controller holds, not the caller's (2026-10-13).
    ///
    /// The pane's view started it in its own `.task`, and SwiftUI cancels that when it removes the
    /// view. A tab made from "+" ▸ New Terminal on is drawn, removed and drawn again while it
    /// settles, so its connection was cancelled partway — "Could not connect to …", a
    /// CancellationError in the log — while the same machine opened from Connections worked (the
    /// owner, 2026-10-13). 0.4.398 moved the task from the placeholder to the pane, which fixed
    /// windows already open but not this. Only closing the pane or the tab ends a connection now.
    func startSSHPaneIfNeeded(
        _ pane: MacWorkspacePane,
        sessionManager: SessionManager,
        settingsManager: SettingsManager,
        window: GlassWindowOverrides = GlassWindowOverrides()
    ) {
        guard !isClosed, sshConnectionsByPaneID[pane.id] == nil else { return }
        sshConnectionsByPaneID[pane.id] = Task { [weak self] in
            await self?.prepareSSHPaneIfNeeded(pane, sessionManager: sessionManager,
                                               settingsManager: settingsManager, window: window)
            self?.sshConnectionsByPaneID[pane.id] = nil
        }
    }

    /// The pane's connection under way, for tests to wait on.
    func sshConnection(for paneID: UUID) -> Task<Void, Never>? {
        sshConnectionsByPaneID[paneID]
    }

    func prepareSSHPaneIfNeeded(
        _ pane: MacWorkspacePane,
        sessionManager: SessionManager,
        settingsManager: SettingsManager,
        window: GlassWindowOverrides = GlassWindowOverrides()
    ) async {
        guard !isClosed,
              pane.intent.kind == .ssh,
              let serverID = pane.intent.serverID,
              sessionsByPaneID[pane.id] == nil,
              !loadingPaneIDs.contains(pane.id),
              errorsByPaneID[pane.id] == nil else { return }

        let generation = lifecycleGeneration
        loadingPaneIDs.insert(pane.id)
        defer { loadingPaneIDs.remove(pane.id) }

        let startupTicket = retainedStartupTicketsByPaneID.removeValue(forKey: pane.id) ?? claimStartupCommand(for: pane.id)
        let startupCommand = startupTicket?.command
        // The pane as it is now: a retry after a session ended carries the name it claimed.
        let tmuxSession = state.root?.pane(id: pane.id)?.intent.sshTmuxSession ?? pane.intent.sshTmuxSession
        // When tmux made it, once the pane has been in it (2026-11-19).
        let tmuxSessionCreated = tmuxSession == nil ? nil
            : state.root?.pane(id: pane.id)?.intent.sshTmuxSessionCreated ?? pane.intent.sshTmuxSessionCreated
        let withoutTmux = pane.intent.withoutTmux
        do {
            let launch = try await sessionManager.createAuthorizedSessionByServerID(
                serverID,
                settingsManager: settingsManager,
                startupCommand: startupCommand,
                configure: { [weak self] session in
                    // A plain shell by choice: no session, whatever the server's setting.
                    session.withoutTmux = withoutTmux
                    session.needsTmux = self?.agentRole.isWorker == true
                    // W4b: a workgroup's saved session, claimed — joined when it runs, made again when it has
                    // ended — or, without one, the session it claims kept for next time. One the pane has been in
                    // (2026-11-19) is only joined: gone, or another by its name, the pane goes, as after an `exit`.
                    if !withoutTmux, let tmuxSession {
                        session.tmuxSessionName = tmuxSession
                        if let tmuxSessionCreated {
                            session.tmuxSessionCreated = tmuxSessionCreated
                        } else {
                            session.tmuxClaimsGivenName = true
                        }
                    }
                    // Another Mac's terminal: a session made for it starts in its folder there.
                    session.tmuxSessionDirectory = pane.intent.sshDirectory
                    self?.keepClaimedSSHTmuxSession(of: session, paneID: pane.id, settingsManager: settingsManager)
                    // Before it connects, so its first read is the one its attach asks for.
                    self?.watch(session, for: pane.id)
                },
                initialTerminalPresentation: { [weak self] pendingSession in
                    guard let self,
                          !isClosed,
                          generation == lifecycleGeneration,
                          isSamePane(pane) else { return }
                    sessionsByPaneID[pane.id] = pendingSession
                    observeOutput(of: pendingSession.terminalHostModel)
                    prepareOffscreenRenderer(for: pendingSession, settingsManager: settingsManager, window: window)
                }
            )
            guard !isClosed,
                  generation == lifecycleGeneration,
                  isSamePane(pane) else {
                sessionManager.closeSession(launch.session)
                return
            }
            if launch.session.state == .connected || launch.session.pendingHostKeyChallenge != nil {
                sessionsByPaneID[pane.id] = launch.session
                observeOutput(of: launch.session.terminalHostModel)
            } else {
                if case .error(let message) = launch.session.state {
                    errorsByPaneID[pane.id] = message
                } else {
                    errorsByPaneID[pane.id] = "The SSH session ended before the pane opened."
                }
                if launch.session.hasPendingStartupCommand {
                    retainedStartupTicketsByPaneID[pane.id] = startupTicket
                }
                sessionsByPaneID.removeValue(forKey: pane.id)
                sessionManager.closeSession(launch.session)
            }
        } catch {
            guard !isClosed,
                  generation == lifecycleGeneration,
                  isSamePane(pane) else { return }
            errorsByPaneID[pane.id] = error.localizedDescription
            let pendingSession = sessionsByPaneID.removeValue(forKey: pane.id)
            if pendingSession == nil || pendingSession?.hasPendingStartupCommand == true {
                retainedStartupTicketsByPaneID[pane.id] = startupTicket
            }
            if let pendingSession { sessionManager.closeSession(pendingSession) }
            if let credentialError = error as? SessionOpenError {
                pendingCredentialErrorsByPaneID[pane.id] = credentialError
            }
        }
    }

    /// Tests: `session` as the pane's terminal, as connecting to its server gives it; `settings`, to draw it offscreen.
    func adoptForTesting(_ session: TerminalSession, paneID: UUID, settings: SettingsManager? = nil) {
        session.needsTmux = agentRole.isWorker
        keepClaimedSSHTmuxSession(of: session, paneID: paneID, settingsManager: nil)
        watch(session, for: paneID)
        sessionsByPaneID[paneID] = session
        observeOutput(of: session.terminalHostModel)
        if let settings { prepareOffscreenRenderer(for: session, settingsManager: settings, window: GlassWindowOverrides()) }
    }

    /// The pane is still here, to start as it was asked: a tmux name written back to it while it
    /// connects leaves it the same pane.
    private func isSamePane(_ pane: MacWorkspacePane) -> Bool {
        state.root?.pane(id: pane.id)?.intent.startsSamePane(as: pane.intent) == true
    }

    // MARK: SSH panes keep their tmux sessions (W4b, 2026-10-08)

    /// The pane keeps the tmux session its terminal is in. Returns whether that changed it.
    @discardableResult
    private func setSSHTmuxSession(_ name: String, for paneID: UUID) -> Bool {
        guard TerminalTmux.isValidSessionName(name), let root = state.root,
              let pane = root.pane(id: paneID), pane.intent.kind == .ssh,
              pane.intent.sshTmuxSession != name else { return false }
        state.root = root.updatingPane(id: paneID) {
            $0.intent.sshTmuxSession = name
            $0.intent.sshTmuxSessionCreated = nil
        }
        return true
    }

    /// Keeps the name the pane's terminal claims for a new session: saved with the tab, so a
    /// relaunch reattaches to it, and — for a pane its workgroup just opened — written back to
    /// the workgroup, once. A tab its window has not saved yet saves it when the window opens.
    private func keepClaimedSSHTmuxSession(of session: TerminalSession, paneID: UUID, settingsManager: SettingsManager?) {
        session.tmuxSessionClaimed = { [weak self, weak settingsManager] name in
            guard let self, !isClosed, sessionsByPaneID[paneID] == nil || sessionsByPaneID[paneID] === session else { return }
            if setSSHTmuxSession(name, for: paneID), !hasUnsavedState { persist() }
            if let settingsManager { writeBackTmuxSession(name, paneID: paneID, settingsManager: settingsManager) }
        }
        // Renamed on its host: the tab keeps the new name too, after the workgroups do (2026-10-29).
        let renamed = session.tmuxSessionRenamed
        session.tmuxSessionRenamed = { [weak self] old, new in
            renamed?(old, new)
            guard let self, !isClosed, sessionsByPaneID[paneID] == nil || sessionsByPaneID[paneID] === session else { return }
            if setSSHTmuxSession(new, for: paneID), !hasUnsavedState { persist() }
        }
    }

    /// A pane its workgroup just opened, without a saved tmux session, was given `name`: the
    /// workgroup keeps it, so it opens on the same session next time, here or on another device.
    private func writeBackTmuxSession(_ name: String, paneID: UUID, settingsManager: SettingsManager) {
        guard panesOpenedFromWorkgroup.contains(paneID), let workgroupID,
              let pane = state.root?.pane(id: paneID), let index = pane.intent.sourceSessionIndex else { return }
        panesOpenedFromWorkgroup.remove(paneID)
        let opened = LayoutPreset.SessionIntent(kind: pane.intent.kind == .local ? .local : .ssh,
                                                serverID: pane.intent.serverID)
        settingsManager.recordWorkgroupTmuxSession(name, workgroupID: workgroupID, index: index, opened: opened)
    }

    func closeAllSessions(sessionManager: SessionManager) {
        // Local terminals in tmux detach: they keep running, for Active or the next launch.
        for pane in state.root?.panes ?? [] {
            guard let tmuxSession = pane.intent.localTmuxSession else { continue }
            letGoOfLocalTmuxSession(tmuxSession, wasShown: localRuntimesByPaneID[pane.id] != nil)
        }
        isClosed = true
        lifecycleGeneration &+= 1
        for connection in sshConnectionsByPaneID.values { connection.cancel() }
        sshConnectionsByPaneID.removeAll()
        for lookup in repositoryLookups.values { lookup.cancel() }
        repositoryLookups.removeAll()
        let sessions = Array(sessionsByPaneID.values)
        sessionsByPaneID.removeAll()
        let localRuntimes = Array(localRuntimesByPaneID.values)
        localRuntimesByPaneID.removeAll()
        let recorders = Array(recordersByPaneID.values)
        recordersByPaneID.removeAll()
        loadingPaneIDs.removeAll()
        for ticketID in startupTicketIDsByPaneID.values {
            startupCommandBroker.discard(ticketID)
        }
        startupTicketIDsByPaneID.removeAll()
        retainedStartupTicketsByPaneID.removeAll()
        explicitStartupCommandsByPaneID.removeAll()
        pendingCredentialErrorsByPaneID.removeAll()
        for session in sessions {
            sessionManager.closeSession(session)
        }
        for runtime in localRuntimes {
            runtime.terminate()
        }
        for recorder in recorders {
            recorder.finalize()
        }
    }

    private func letGoOfLocalTmuxSession(_ name: String, wasShown: Bool) {
        MacLocalTmux.release(name)
        if wasShown { MacLocalTmux.noteHidden(name) }
        // Let go of in this run, by a close or a quit: never offered back as left running (W7b).
        MacLocalTmuxLaunchOffer.shared.noteClosed(name)
    }

    func claimStartupCommand(for paneID: UUID) -> TerminalStartupCommandTicket? {
        guard !isClosed, state.root?.pane(id: paneID) != nil else { return nil }
        if let ticket = retainedStartupTicketsByPaneID.removeValue(forKey: paneID) { return ticket }
        guard !isClosed,
              state.root?.pane(id: paneID) != nil,
              let ticketID = startupTicketIDsByPaneID.removeValue(forKey: paneID) else {
            return nil
        }
        let ticket = startupCommandBroker.claim(ticketID)
        explicitStartupCommandsByPaneID[paneID] = ticket?.command
        return ticket
    }

    private func discardStartupCommand(for paneID: UUID) {
        retainedStartupTicketsByPaneID.removeValue(forKey: paneID)
        explicitStartupCommandsByPaneID.removeValue(forKey: paneID)
        pendingCredentialErrorsByPaneID.removeValue(forKey: paneID)
        guard let ticketID = startupTicketIDsByPaneID.removeValue(forKey: paneID) else { return }
        startupCommandBroker.discard(ticketID)
    }

    /// Saves a layout made rather than read (a new tab, or a tmux name given as it opened) once a
    /// window shows the tab. Nothing otherwise.
    func saveIfUnsaved() {
        if hasUnsavedState { persist() }
    }

    /// The tab is closing for good, so its saved layout goes too, read or not. One left behind
    /// was a layout a window could later come back to as an empty tab (W7b).
    func discardSavedState() {
        hasUnsavedState = false
        defaults.removeObject(forKey: Self.defaultsKey(for: state.id))
    }

    /// Stands in for a window whose saved tabs couldn't be read: says so, and saves nothing.
    func markNotRestored(_ reason: String) {
        restorationFailure = reason
        hasUnsavedState = false
    }

    /// Saves the layout, except over a saved one that couldn't be read, which stays as it was. An
    /// empty layout replaces one with panes only when the last pane was closed: a copy of the tab
    /// made before its layout was first saved would otherwise empty it (W7b).
    private func persist(emptyingSavedLayout: Bool = false) {
        guard restorationFailure == nil else { return }
        let key = Self.defaultsKey(for: state.id)
        do {
            _ = try state.validated(for: state.id)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(state)
            guard data.count <= Self.maximumEncodedBytes else {
                throw MacWorkspaceStateError.encodedStateTooLarge
            }
            hasUnsavedState = false
            if state.root == nil, !emptyingSavedLayout, let saved = defaults.data(forKey: key),
               Self.mayHavePanes(saved) {
                Logger.workspaceRestoration.error(
                    "Kept the saved layout of terminal tab \(self.state.id.uuidString, privacy: .public): an empty one would have replaced it although no one closed it"
                )
                return
            }
            defaults.set(data, forKey: key)
            // A pane may have just been given a tmux session: the reopen list follows (W12).
            NotificationCenter.default.post(name: .macWorkspaceRecordSaved, object: defaults)
        } catch {
            Logger.settings.error(
                "Refusing to persist invalid workspace state: \(error.localizedDescription, privacy: .public)"
            )
            assertionFailure("Refusing to persist invalid workspace state: \(error)")
        }
    }

    /// A saved layout that couldn't be read counts as having panes: it may well have had them.
    private static func mayHavePanes(_ data: Data) -> Bool {
        guard let saved = try? JSONDecoder().decode(MacWorkspaceRestorationState.self, from: data) else { return true }
        return saved.root != nil
    }

    private struct LoadResult {
        let state: MacWorkspaceRestorationState
        let hadRestorationData: Bool
        /// What the tab says when its record exists but couldn't be read.
        var failure: String? = nil
    }

    /// What went wrong reading a saved layout, in words for the log: the kind of failure and
    /// where, never the values themselves.
    static func plainDescription(of error: Error) -> String {
        func place(_ context: DecodingError.Context) -> String {
            context.codingPath.isEmpty ? "the top level" : context.codingPath.map(\.stringValue).joined(separator: ".")
        }
        switch error {
        case let error as MacWorkspaceStateError:
            return error.errorDescription ?? "it failed validation"
        case DecodingError.dataCorrupted(let context):
            return "it is damaged at \(place(context))"
        case DecodingError.keyNotFound(let key, let context):
            return "\(key.stringValue) is missing at \(place(context))"
        case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context):
            return "a value has the wrong type at \(place(context))"
        default:
            return "it couldn't be decoded"
        }
    }

    private static func load(
        workspaceID: UUID,
        startsEmptyIfUnrestored: Bool,
        initialPaneIntent: MacWorkspacePaneIntent?,
        defaults: UserDefaults
    ) -> LoadResult {
        let key = defaultsKey(for: workspaceID)
        guard let data = defaults.data(forKey: key) else {
            let state: MacWorkspaceRestorationState
            if startsEmptyIfUnrestored {
                state = .empty(id: workspaceID)
            } else {
                state = MacWorkspaceRestorationState(
                    id: workspaceID,
                    initialIntent: initialPaneIntent ?? .local
                )
            }
            return LoadResult(state: state, hadRestorationData: false)
        }
        guard data.count <= maximumEncodedBytes else {
            Logger.workspaceRestoration.error(
                "Couldn't restore terminal tab \(workspaceID.uuidString, privacy: .public): its saved layout is \(data.count, privacy: .public) bytes, over the limit. It is kept unchanged."
            )
            return LoadResult(
                state: .empty(id: workspaceID),
                hadRestorationData: true,
                failure: "Its saved layout is larger than this version can read."
            )
        }
        do {
            let state = try JSONDecoder()
                .decode(MacWorkspaceRestorationState.self, from: data)
                .validated(for: workspaceID)
            return LoadResult(state: state, hadRestorationData: true)
        } catch {
            // Keep malformed or future-version data untouched for diagnosis,
            // but never execute a launch request that failed validation.
            Logger.workspaceRestoration.error(
                "Couldn't restore terminal tab \(workspaceID.uuidString, privacy: .public): \(plainDescription(of: error), privacy: .public). Its saved layout (\(data.count, privacy: .public) bytes) is kept unchanged."
            )
            return LoadResult(
                state: .empty(id: workspaceID),
                hadRestorationData: true,
                failure: "Its saved layout couldn't be read."
            )
        }
    }

    private static func defaultsKey(for workspaceID: UUID) -> String {
        "\(UserDefaultsKeys.macWorkspaceRestoration).\(workspaceID.uuidString.lowercased())"
    }

    /// The panes a tab's record holds, read without making the tab: nil when it has no record
    /// that can be read. The reopen list asks, so it never opens a window of tabs another window
    /// already shows (W12).
    static func savedPanes(workspaceID: UUID, defaults: UserDefaults) -> [MacWorkspacePane]? {
        guard let data = defaults.data(forKey: defaultsKey(for: workspaceID)), data.count <= maximumEncodedBytes,
              let state = try? JSONDecoder().decode(MacWorkspaceRestorationState.self, from: data)
                .validated(for: workspaceID) else { return nil }
        return state.root?.panes ?? []
    }

    /// A tab that won't come back (2026-11-19): its record goes, so no window later comes back to it as an empty tab.
    static func forgetSavedTab(_ workspaceID: UUID, defaults: UserDefaults) {
        defaults.removeObject(forKey: defaultsKey(for: workspaceID))
    }
}

/// A tab's terminals in words, for its row's tooltip (2026-10-20).
nonisolated enum MacWorkspaceSessionHelp {
    struct Pane: Equatable {
        /// The tmux session it is kept in, if it is.
        var tmuxSession: String?
        /// The machine an SSH terminal is on; nil for this Mac.
        var machine: String?
        var connection: String?
        /// What runs in it: an agent by name, else the program.
        var program: String?
        var directory: String?
    }

    /// One paragraph per terminal: "tmux session glass-24 on this Mac", then "Codex in
    /// ~/src/shop". Nil when there is nothing to say.
    static func text(_ panes: [Pane], home: String?) -> String? {
        let paragraphs = panes.map { pane -> String in
            let place = pane.machine ?? "this Mac"
            var lines = [pane.tmuxSession.map { "tmux session \($0) on \(place)" }
                ?? (pane.machine == nil ? "On this Mac, not in tmux" : "On \(place), not in tmux")]
            if let connection = pane.connection { lines.append(connection) }
            let folder = pane.directory.map { abbreviated($0, home: home) }
            switch (pane.program, folder) {
            case let (program?, folder?): lines.append("\(program) in \(folder)")
            case let (program?, nil): lines.append(program)
            case let (nil, folder?): lines.append(folder)
            case (nil, nil): break
            }
            return lines.joined(separator: "\n")
        }
        let text = paragraphs.joined(separator: "\n\n")
        return text.isEmpty ? nil : text
    }

    static func abbreviated(_ directory: String, home: String?) -> String {
        guard let home, !home.isEmpty, directory == home || directory.hasPrefix(home + "/") else { return directory }
        return "~" + directory.dropFirst(home.count)
    }
}

struct MacWorkspaceWindowIdentity: Equatable {
    let title: String
    let subtitle: String?

    init(title: String, subtitle: String?) {
        self.title = MacWorkspaceChromeText.sanitize(
            title,
            maximumLength: 160
        ) ?? "Terminal"
        self.subtitle = subtitle.flatMap {
            MacWorkspaceChromeText.sanitize($0, maximumLength: 240)
        }
    }
}

@MainActor
final class MacWorkspaceTransferBroker {
    static let shared = MacWorkspaceTransferBroker()
    static let defaultCapacity = 16
    static let defaultExpiration: Duration = .seconds(30)

    private struct Entry {
        /// The tabs moving together, in the order the new window lists them (W8).
        let controllers: [MacWorkspaceController]
        let expirationTask: Task<Void, Never>
        let commit: @MainActor (UUID) -> Bool
        let invalidate: @MainActor (UUID) -> Void
    }

    private let capacity: Int
    private let expiration: Duration
    private var entries: [UUID: Entry] = [:]
    private var order: [UUID] = []

    init(
        capacity: Int = defaultCapacity,
        expiration: Duration = defaultExpiration
    ) {
        self.capacity = max(1, capacity)
        self.expiration = expiration
    }

    var pendingCount: Int { entries.count }

    func issue(
        controllers: [MacWorkspaceController],
        commit: @escaping @MainActor (UUID) -> Bool,
        invalidate: @escaping @MainActor (UUID) -> Void
    ) -> UUID {
        while entries.count >= capacity, let oldest = order.first {
            self.invalidate(oldest)
        }
        let id = UUID()
        let expirationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: self.expiration)
            guard !Task.isCancelled else { return }
            self.invalidate(id)
        }
        entries[id] = Entry(
            controllers: controllers,
            expirationTask: expirationTask,
            commit: commit,
            invalidate: invalidate
        )
        order.append(id)
        return id
    }

    /// The tabs a ticket moves, all of them or none: one closed meanwhile fails the whole move.
    func claim(_ id: UUID) -> [MacWorkspaceController]? {
        guard let entry = entries.removeValue(forKey: id) else { return nil }
        order.removeAll { $0 == id }
        entry.expirationTask.cancel()
        guard !entry.controllers.isEmpty, !entry.controllers.contains(where: \.isClosed), entry.commit(id) else {
            entry.invalidate(id)
            return nil
        }
        return entry.controllers
    }

    func discard(_ id: UUID) {
        invalidate(id)
    }

    private func invalidate(_ id: UUID) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        order.removeAll { $0 == id }
        entry.expirationTask.cancel()
        entry.invalidate(id)
    }
}

@MainActor
@Observable
final class MacWorkspaceWindowController {
    private static let maximumEncodedBytes = 64 * 1024

    let windowID: UUID
    private(set) var tabs: [MacWorkspaceController]
    /// The tab shown. Always one of `selectedTabIDs`.
    private(set) var selectedTabID: UUID
    /// The tabs selected in the sidebar: a click selects one, ⌘-click adds or removes one,
    /// ⇧-click a range (W8, owner, 2026-10-08). Not saved: a window reopens with its shown tab.
    private(set) var selectedTabIDs: Set<UUID> = []
    /// The selected tabs in the order they were picked. The tab shown is the last of them, as in
    /// Finder and Mail, so the detail never goes blank while the selection changes.
    @ObservationIgnored private var selectionOrder: [UUID] = []

    private let defaults: UserDefaults
    private let startupCommandBroker: MacStartupCommandBroker
    private let liveSessionBroker: MacLiveSessionBroker
    private let transferBroker: MacWorkspaceTransferBroker
    private var pendingTransferTicketsByWorkspaceID: [UUID: UUID] = [:]
    /// Why this window's saved tabs could not be read, or nil. The record is then kept as it was,
    /// never written over, until its one tab is closed (W7b).
    private(set) var restorationFailure: String?
    /// The tabs shown differ from the saved record: a new window, or one rebuilt from its
    /// request. Saved when the window opens (`windowDidOpen`), never by init (W7b).
    @ObservationIgnored private var hasUnsavedState = false
    /// Where the window is, saved with its tabs (W12): read from its record, then kept current
    /// by its window (`MacWorkspaceWindowPlacementTracker`).
    @ObservationIgnored private(set) var placement: MacWorkspaceWindowPlacement?
    /// The place read from the record, for the window's first appearance only.
    @ObservationIgnored private var placementToRestore: MacWorkspaceWindowPlacement?
    /// The window's own settings (W20's look, W22): every tab in it draws and behaves with them,
    /// local panes and SSH ones, and a tab moved in takes them. Empty follows the settings. Saved
    /// with the window's tabs; a new window opens with its request's (a saved Workgroup's, or the
    /// window its tabs left).
    private(set) var windowSettings = GlassWindowOverrides()

    /// Makes the window's tabs and writes nothing: SwiftUI makes controllers it throws away, and a
    /// window macOS restores after a crash must come back as it was saved, not be rewritten by
    /// whatever its request held (W7b). The window saves when it opens or changes.
    init(
        request: MacWorkspaceLaunchRequest,
        startupCommandBroker: MacStartupCommandBroker = .shared,
        liveSessionBroker: MacLiveSessionBroker = .shared,
        transferBroker: MacWorkspaceTransferBroker = .shared,
        defaults: UserDefaults = .standard
    ) {
        windowID = request.windowID
        self.defaults = defaults
        self.startupCommandBroker = startupCommandBroker
        self.liveSessionBroker = liveSessionBroker
        self.transferBroker = transferBroker

        func makeTab(_ request: MacWorkspaceTabRequest) -> MacWorkspaceController {
            MacWorkspaceController(
                request: request,
                startupCommandBroker: startupCommandBroker,
                liveSessionBroker: liveSessionBroker,
                defaults: defaults
            )
        }

        let resolvedTabs: [MacWorkspaceController]
        let resolvedSelectedTabID: UUID
        var savesNow = false
        var unsaved = false
        var failure: String?
        var resolvedSettings = GlassWindowOverrides()
        let transferred = request.transferredTabTicketID.flatMap { transferBroker.claim($0) } ?? []
        if let first = transferred.first {
            // The move already happened: the source window has let the tabs go, so this one
            // saves them now rather than leaving them in neither record until it opens.
            resolvedTabs = transferred
            resolvedSelectedTabID = request.initialSelectedTabID.flatMap { requested in
                transferred.first(where: { $0.workspaceID == requested })?.workspaceID
            } ?? first.workspaceID
            resolvedSettings = request.windowSettings
            savesNow = true
        } else {
            // A moved tab's ticket dies with the process. After a crash macOS hands the window
            // the same request, and its saved record still holds the tab that moved in; a ticket
            // that failed in this process finds no record and fails closed with an empty tab.
            switch Self.load(windowID: request.windowID, defaults: defaults) {
            case .restored(let restored):
                resolvedTabs = restored.tabs.map { makeTab($0.request) }
                // Saved again when its agents' tabs weren't after their agents (`keepingAgentsTogether`, below).
                savesNow = Self.keepingAgentsTogether(resolvedTabs).map(\.workspaceID) != resolvedTabs.map(\.workspaceID)
                resolvedSelectedTabID = restored.selectedTabID
                placement = restored.placement
                placementToRestore = restored.placement
                resolvedSettings = restored.windowSettings
            case .unreadable(let reason):
                let fallback = makeTab(MacWorkspaceTabRequest(workspaceID: UUID(), startsEmpty: true))
                fallback.markNotRestored(reason)
                failure = reason
                resolvedTabs = [fallback]
                resolvedSelectedTabID = fallback.workspaceID
            case .absent where request.transferredTabTicketID != nil:
                let fallback = makeTab(MacWorkspaceTabRequest(workspaceID: UUID(), startsEmpty: true))
                resolvedTabs = [fallback]
                resolvedSelectedTabID = fallback.workspaceID
                unsaved = true
            case .absent:
                resolvedTabs = request.tabs.map(makeTab)
                resolvedSelectedTabID = request.initialSelectedTabID.flatMap { requested in
                    resolvedTabs.first(where: { $0.workspaceID == requested })?.workspaceID
                } ?? resolvedTabs[0].workspaceID
                resolvedSettings = request.windowSettings
                unsaved = true
            }
        }
        // Each agent's tabs after its own, however they came.
        tabs = Self.keepingAgentsTogether(resolvedTabs)
        selectedTabID = resolvedSelectedTabID
        windowSettings = resolvedSettings
        restorationFailure = failure
        hasUnsavedState = unsaved
        collapseSelection()
        saveNamesTakenFromSessions()
        if savesNow { persist() }
        // Made once per window: its view asks the registry first (`windowController(for:)`).
        MacWorkspacePreviewRegistry.shared.noteBuilt(self)
    }

    /// The window is on screen: saves what it opened with that is not saved yet — a new window,
    /// a new tab's layout, a tmux name given as a tab opened. A window restored unchanged writes
    /// nothing, and one whose record couldn't be read leaves it alone.
    func windowDidOpen() {
        guard restorationFailure == nil else { return }
        if hasUnsavedState {
            persist()
        } else {
            for tab in tabs { tab.saveIfUnsaved() }
        }
    }

    /// Where the window was when it was saved, the first time it is asked and only then: a window
    /// reopened from its record goes back there once, as it first appears (W12).
    func takePlacementToRestore() -> MacWorkspaceWindowPlacement? {
        defer { placementToRestore = nil }
        return placementToRestore
    }

    /// The window moved, resized, or went in or out of full screen: saved with its tabs, unless
    /// it is where it was saved. Never over a record that couldn't be read (`persist`).
    func savePlacement(_ placement: MacWorkspaceWindowPlacement) {
        guard let placement = placement.validated(), placement != self.placement else { return }
        self.placement = placement
        persist()
    }

    /// Gives the window its own settings, or none (W20, W22), from any tab's Settings ▸ This
    /// Window: every tab draws and behaves with them at once, and they are saved with the tabs.
    /// Never over a record that couldn't be read (`persist`); a saved Workgroup is changed only by
    /// saving the window as it.
    func setWindowSettings(_ settings: GlassWindowOverrides) {
        guard settings != windowSettings else { return }
        windowSettings = settings
        persist()
    }

    /// Whether this window's tabs are saved, so a launch request with its id restores them.
    static func hasSavedState(windowID: UUID, defaults: UserDefaults = .standard) -> Bool {
        if case .restored = load(windowID: windowID, defaults: defaults) { return true }
        return false
    }

    var selectedTab: MacWorkspaceController {
        tabs.first(where: { $0.workspaceID == selectedTabID }) ?? tabs[0]
    }

    func capturePreset(
        name: String,
        servers: [ServerConfiguration],
        defaultLocalShell: String? = nil,
        defaultLocalDirectory: String? = nil,
        sourcePresets: [LayoutPreset] = []
    ) throws -> LayoutPreset {
        var intents: [LayoutPreset.SessionIntent] = []
        var savedTabs: [LayoutPreset.WorkspaceLayout.Tab] = []
        var selectedIndex = 0
        for tab in tabs {
            guard let root = tab.state.root else { continue }
            var indices: [UUID: Int] = [:]
            func convert(_ node: MacWorkspaceNode) throws -> LayoutPreset.WorkspaceLayout.Node {
                switch node {
                case .pane(let pane):
                    guard intents.count < LayoutPreset.maximumSessionCount else { throw MacWorkspaceStateError.tooManyPanes }
                    let index = intents.count
                    indices[pane.id] = index
                    let intent = pane.intent
                    let sourcePreset = sourcePresets.first { $0.id == tab.workgroupID }
                    let sourceIntent = intent.sourceSessionIndex.flatMap { sourceIndex in
                        sourcePreset?.sessionIntents.indices.contains(sourceIndex) == true
                            ? sourcePreset?.sessionIntents[sourceIndex] : nil
                    }
                    let sourceCommand = sourceIntent.flatMap { source in
                        source.kind.rawValue == intent.kind.rawValue && source.serverID == intent.serverID
                            ? source.startupCommand : nil
                    }
                    if intent.kind == .ssh,
                       !servers.contains(where: { $0.id == intent.serverID }) {
                        throw MacWorkspaceStateError.invalidPaneIntent
                    }
                    // The tmux session each terminal is in now, so the workgroup reopens on it
                    // (W4b): the live terminal's for SSH, which may have claimed one since.
                    let tmuxSession = intent.kind == .local
                        ? intent.localTmuxSession
                        : (tab.session(for: pane.id)?.tmuxSessionName ?? intent.sshTmuxSession)
                    intents.append(.init(kind: intent.kind == .local ? .local : .ssh,
                                         serverID: intent.serverID,
                                         label: intent.label,
                                         startupCommand: tab.explicitStartupCommandsByPaneID[pane.id] ?? sourceCommand,
                                         localShell: intent.kind == .local
                                            ? (tab.localRuntimesByPaneID[pane.id]?.launchedShell ?? intent.localShell ?? defaultLocalShell) : nil,
                                         localDirectory: intent.kind == .local
                                            ? (tab.localDirectory(for: pane.id) ?? intent.localDirectory ?? defaultLocalDirectory)
                                            : nil,
                                         tmuxSession: tmuxSession,
                                         withoutTmux: intent.withoutTmux))
                    return .session(index)
                case .split(let split):
                    return .split(axis: split.axis == .horizontal ? .horizontal : .vertical,
                                  fraction: split.fraction, first: try convert(split.first), second: try convert(split.second))
                }
            }
            let savedRoot = try convert(root)
            if tab.workspaceID == selectedTabID { selectedIndex = savedTabs.count }
            savedTabs.append(.init(label: tab.tabLabel, root: savedRoot,
                                   focusedSessionIndex: tab.focusedPaneID.flatMap { indices[$0] } ?? indices[root.paneIDs[0]]!))
        }
        var preset = LayoutPreset(name: name, colorTag: selectedTab.workgroupColor ?? .blue,
                                  sessionIntents: intents,
                                  workspaceLayout: .init(tabs: savedTabs, selectedTabIndex: selectedIndex))
        // The window's settings go with it, so the workgroup opens as this window is (W20, W22).
        preset.windowSettings = windowSettings
        guard preset.isValidForPersistence else { throw MacWorkspaceStateError.invalidPaneIntent }
        return preset
    }

    var isEmpty: Bool {
        tabs.allSatisfy(\.isEmpty)
    }

    /// Names a tab, or with a blank name returns it to its automatic one, and saves the window so
    /// the name survives a relaunch.
    func renameTab(_ workspaceID: UUID, to name: String?) {
        guard let tab = tabs.first(where: { $0.workspaceID == workspaceID }) else { return }
        tab.rename(to: name)
        persist()
    }

    /// What closing this window should ask, or nil when nothing would stop (D44).
    var closeConfirmationMessage: String? {
        guard tabs.contains(where: \.closeStopsWork) else { return nil }
        return tabs.contains(where: \.hasTerminalsInTmux)
            ? "Terminals in this window that aren't kept in tmux will be disconnected. Those in tmux keep running, and Active lists them."
            : "Running terminal sessions in this window will be disconnected."
    }

    /// What quitting the app should ask about this window, or nil when nothing would stop. Local
    /// terminals in tmux keep running through a quit and reattach on the next launch (D47).
    var quitConfirmationMessage: String? {
        guard tabs.contains(where: \.closeStopsWork) else { return nil }
        switch (tabs.contains(where: \.hasTerminalsInTmux), tabs.contains(where: \.hasLocalTerminalsInTmux)) {
        case (true, true):
            return "Terminals that aren't kept in tmux will be disconnected. Those in tmux keep running: local ones reopen with the app, and Active lists the rest."
        case (true, false):
            return "Terminals that aren't kept in tmux will be disconnected. Those in tmux keep running, and Active lists them."
        case (false, true):
            return "Terminals that aren't kept in tmux will be stopped. Local terminals in tmux keep running and reopen with the app."
        case (false, false):
            return "Running terminal sessions will be disconnected."
        }
    }
    /// Not in a window whose saved tabs couldn't be read: the new tab would be saved over them.
    var canAddTab: Bool {
        restorationFailure == nil && tabs.count < MacWorkspaceWindowRestorationState.maximumTabCount
    }
    /// Move Tab to New Window, for the tabs selected in the sidebar.
    var canTransferSelectedTab: Bool {
        canTransferTabs(selectedTabIDs)
    }
    /// How many tabs Move Tab to New Window takes: those selected, and the tabs their agents opened.
    var movingSelectedTabCount: Int {
        withAgentsTabs(selectedTabIDs).count
    }

    /// Whether these tabs can go to a new window together: each still here, none already on its
    /// way. A window's only tab stays, since a window holding just it changes nothing; two or more
    /// may be every tab, and this window then closes (W8).
    func canTransferTabs(_ ids: Set<UUID>) -> Bool {
        let ids = withAgentsTabs(ids)
        let moving = tabs.filter { ids.contains($0.workspaceID) }
        return !closesAfterLastTabLeft && !moving.isEmpty && moving.count == ids.count
            && (moving.count > 1 || tabs.count > 1)
            && moving.allSatisfy { pendingTransferTicketsByWorkspaceID[$0.workspaceID] == nil }
    }

    /// Shows a tab, and makes it the only one selected: ⌘1–⌘9, the overview, Active.
    func select(_ workspaceID: UUID) {
        guard tabs.contains(where: { $0.workspaceID == workspaceID }) else { return }
        selectedTabID = workspaceID
        collapseSelection()
        persist()
    }

    /// The sidebar's selection, as the list reports it: a click selects one tab, ⌘-click adds or
    /// removes one, ⇧-click a range. The tab shown is the one picked last that is still selected,
    /// and an empty selection keeps the tab shown: the detail never goes blank (W8).
    func updateSelection(_ ids: Set<UUID>) {
        let order = tabs.map(\.workspaceID)
        let selected = ids.intersection(order)
        guard !selected.isEmpty else { return collapseSelection() }
        // A range arrives as several tabs at once. The one clicked is the end farthest from the
        // tab shown, so it counts as picked last.
        let anchor = order.firstIndex(of: selectedTabID) ?? 0
        let added = order.indices
            .filter { selected.contains(order[$0]) && !selectedTabIDs.contains(order[$0]) }
            .sorted { (abs($0 - anchor), $0) < (abs($1 - anchor), $1) }
            .map { order[$0] }
        selectionOrder = selectionOrder.filter(selected.contains) + added
        if selectedTabIDs != selected { selectedTabIDs = selected }
        if let shown = selectionOrder.last, shown != selectedTabID {
            selectedTabID = shown
            persist()
        }
    }

    /// One tab selected: the one shown.
    private func collapseSelection() {
        if selectedTabIDs != [selectedTabID] { selectedTabIDs = [selectedTabID] }
        selectionOrder = [selectedTabID]
    }

    /// Takes a tab out of the list; never the last, which callers handle. When it was the tab
    /// shown, the tab picked before it in the selection is shown, or else the tab beside it.
    private func takeOut(at index: Int) -> MacWorkspaceController {
        let controller = tabs.remove(at: index)
        let id = controller.workspaceID
        selectionOrder.removeAll { $0 == id }
        selectedTabIDs.remove(id)
        guard !tabs.isEmpty else { return controller }
        if selectedTabID == id {
            selectedTabID = selectionOrder.last ?? tabs[min(index, tabs.count - 1)].workspaceID
        }
        if !selectedTabIDs.contains(selectedTabID) { collapseSelection() }
        return controller
    }

    /// A new tab, by default with a shell on this Mac, in tmux when that is on, rather than the
    /// empty chooser "+" and ⌘T used to show (2026-10-08). The caller starts its panes
    /// (`startLocalPanes`), so they do not wait for the tab's view.
    /// `selects` false: added last and not shown, the tab shown and the selection as they were (following another
    /// device, D113 phase 2).
    @discardableResult
    func addTab(_ request: MacWorkspaceTabRequest = MacWorkspaceTabRequest(initialPaneIntent: .local),
                selects: Bool = true) -> MacWorkspaceController?
    {
        guard canAddTab else { return nil }
        let controller = MacWorkspaceController(
            request: request,
            startupCommandBroker: startupCommandBroker,
            liveSessionBroker: liveSessionBroker,
            defaults: defaults
        )
        tabs.append(controller)
        if selects {
            selectedTabID = controller.workspaceID
            collapseSelection()
        } else {
            controller.setInSight(false)
        }
        saveNamesTakenFromSessions()
        persist()
        return controller
    }

    /// Puts the tabs in this order, which names each tab once (following another device), each agent's tabs kept after
    /// its own (`keepingAgentsTogether`); any other order changes nothing.
    func arrangeTabs(_ order: [UUID]) {
        let current = tabs.map(\.workspaceID)
        guard order.count == current.count, Set(order) == Set(current) else { return }
        let byID = Dictionary(uniqueKeysWithValues: tabs.map { ($0.workspaceID, $0) })
        let arranged = Self.keepingAgentsTogether(order.compactMap { byID[$0] })
        guard arranged.map(\.workspaceID) != current else { return }
        tabs = arranged
        persist()
    }

    /// The tabs with each agent's tabs straight after the agent's own, in the order they come, every other tab where it
    /// comes: whatever order arrives, a tab an agent opened is never shown under another agent. The owner, 2026-12-19,
    /// of a window whose order came from tmux places held twice, each agent's tabs under another: "Why are these all
    /// jacked now?!" A tab whose agent isn't in the window, or is itself an agent's tab, stays where it comes.
    /// The tab whose agent opened `tab`'s: by its role, for one this app's agent opened; else by its session's, for one
    /// opened from Active or another machine (`MacWorkspaceController.sessionLead`). Nil when it isn't in this window.
    func driverTab(of tab: MacWorkspaceController) -> UUID? {
        if let driver = tab.agentRole.driver { return driver }
        guard let lead = tab.sessionLead else { return nil }
        return tabs.first { $0 !== tab && $0.holds(lead) }?.workspaceID
    }

    /// `ids` and every tab here that an agent among them opened, and theirs: what moves when they move to another
    /// window (the owner, 2026-12-20: "yes, make the kids follow everywhere"; `GlassAgentFamily`).
    func withAgentsTabs(_ ids: Set<UUID>) -> Set<UUID> {
        ids.union(GlassAgentFamily.following(ids, in: tabs.map { ($0.workspaceID, driverTab(of: $0)) }))
    }

    static func keepingAgentsTogether(_ tabs: [MacWorkspaceController]) -> [MacWorkspaceController] {
        keepingAgentsTogether(tabs, id: \.workspaceID, driver: \.agentRole.driver)
    }

    nonisolated static func keepingAgentsTogether<Tab>(_ tabs: [Tab], id: (Tab) -> UUID,
                                                       driver: (Tab) -> UUID?) -> [Tab] {
        var driverOf: [UUID: UUID?] = [:]
        for tab in tabs where driverOf[id(tab)] == nil { driverOf[id(tab)] = .some(driver(tab)) }
        /// The agent's tab this one goes after: in the window, and no agent's tab itself.
        func lead(of tab: Tab) -> UUID? {
            guard let lead = driver(tab), lead != id(tab), let leadsDriver = driverOf[lead], leadsDriver == nil else {
                return nil
            }
            return lead
        }
        var workers: [UUID: [Tab]] = [:]
        for tab in tabs { if let lead = lead(of: tab) { workers[lead, default: []].append(tab) } }
        var result: [Tab] = []
        result.reserveCapacity(tabs.count)
        for tab in tabs where lead(of: tab) == nil {
            result.append(tab)
            result += workers.removeValue(forKey: id(tab)) ?? []
        }
        return result
    }

    /// The name another device gave this window, which its machines keep (`TerminalWindowFollowing`); nil for none,
    /// when the window goes by its Workgroup's name or its first tab's.
    var followedName: String?
    /// Following has named this window (`followName`): from then on its name is `followedName` alone, nil included, so
    /// tabs reordered or closed on another device, or a name taken away there, don't name it again from its tabs.
    private(set) var followsName = false

    /// The name following knows this window by: the one following gave it; before, its Workgroup's.
    var followingName: String? { followsName ? followedName : tabs.lazy.compactMap(\.workgroupName).first }

    /// Following takes this window's name as `name`, from now on.
    func followName(_ name: String?) {
        followedName = name
        followsName = true
    }

    // MARK: Agent tabs (phase 2)

    /// A worker tab for `driver`'s agent (`glass open`): a local terminal in `directory`, placed after the driver and
    /// the workers it already has, and not chosen — the person stays where they are. Its tmux session is made at once
    /// (`assignLocalTmuxSessions`), so what is typed into it waits there until the tab is looked at.
    /// `server`: on that saved server, over SSH (D129), `directory` then a folder there; nil for a tab on this Mac.
    func addWorkerTab(after driver: MacWorkspaceController, directory: String?, label: String?,
                      role: MacAgentTabRole, server: UUID? = nil) -> MacWorkspaceController? {
        guard canAddTab, let index = tabs.firstIndex(where: { $0 === driver }) else { return nil }
        var intent = MacWorkspacePaneIntent.local(shell: nil, directory: directory)
        if let server {
            intent = .ssh(serverID: server)
            intent.sshDirectory = directory
        }
        var request = MacWorkspaceTabRequest(initialPaneIntent: intent, tabLabel: label)
        request.agentRole = role
        let controller = MacWorkspaceController(
            request: request,
            startupCommandBroker: startupCommandBroker,
            liveSessionBroker: liveSessionBroker,
            defaults: defaults
        )
        var insertion = index + 1
        while insertion < tabs.count, tabs[insertion].agentRole.driver == driver.workspaceID { insertion += 1 }
        tabs.insert(controller, at: insertion)
        controller.setInSight(false)
        saveNamesTakenFromSessions()
        persist()
        return controller
    }

    /// A tab's part in agent tabs changed (Allow Coordination, taken over, handed back): saved with the window.
    func setAgentRole(_ role: MacAgentTabRole, of workspaceID: UUID) {
        guard let tab = tabs.first(where: { $0.workspaceID == workspaceID }) else { return }
        let role = tab.stamped(role)
        guard tab.agentRole != role else { return }
        let wasCoordinating = tab.isCoordinating
        tab.agentRole = role
        let coordinationChanged = tab.isCoordinating != wasCoordinating
        persist()
        // Shown on the person's other devices, which allow it from there too (D124).
        if coordinationChanged { Self.coordinationChanged?(tab) }
    }

    /// The sidebar's tabs, each agent's collapsed under it where asked (D126): which rows show, and what a collapsed
    /// row says of the tabs it hides. A tab is asked what it wants and whether it works only while hidden.
    var agentFold: GlassAgentFold<UUID> {
        GlassAgentFold(tabs.map { tab in
            GlassAgentFold.Row(id: tab.workspaceID, driver: driverTab(of: tab), inFront: tab.workspaceID == selectedTabID,
                               attention: { tab.attention }, working: { tab.isWorking })
        }, collapsing: Set(tabs.lazy.filter(\.collapsesAgentsTabs).map(\.workspaceID)))
    }

    /// Collapses the tabs `workspaceID`'s agent opened under it, or shows them again (D126; the owner, 2026-12-20: "We
    /// should be able to 'turn up' a tab with kids to simplify the tab display"). Kept with the tab. Tabs it hides
    /// leave the selection; the tab shown stays in sight (`GlassAgentFold`).
    func setCollapsesAgentsTabs(_ collapsed: Bool, of workspaceID: UUID) {
        guard let tab = tabs.first(where: { $0.workspaceID == workspaceID }), tab.collapsesAgentsTabs != collapsed else { return }
        tab.collapsesAgentsTabs = collapsed
        if collapsed {
            let shown = Set(agentFold.shown)
            let kept = selectedTabIDs.filter(shown.contains)
            if kept != selectedTabIDs {
                selectedTabIDs = kept
                selectionOrder = selectionOrder.filter(kept.contains)
            }
        }
        persist()
    }

    /// Told when a tab's Allow Coordination changes, to write it on its tmux session (D124). Set by the app as it
    /// launches (`MacAgentTabs.recordCoordination`); nil in tests, which reach no tmux.
    static var coordinationChanged: ((MacWorkspaceController) -> Void)?

    /// A tab that takes the name its tmux session was given on another device, or loses it there,
    /// has its window save it (W19), as Rename does.
    private func saveNamesTakenFromSessions() {
        for tab in tabs {
            tab.nameTakenFromSession = { [weak self, weak tab] in
                guard let self, let tab, tabs.contains(where: { $0 === tab }) else { return }
                persist()
            }
            tab.agentRoleChanged = { [weak self, weak tab] in
                guard let self, let tab, tabs.contains(where: { $0 === tab }) else { return }
                persist()
            }
        }
    }

    @discardableResult
    func removeTab(
        _ workspaceID: UUID,
        sessionManager: SessionManager,
        closeSessions: Bool = true
    ) -> Bool {
        guard let index = tabs.firstIndex(where: { $0.workspaceID == workspaceID }) else {
            return false
        }
        // Closing a tab discards its saved layout, read or not: a record left behind was a layout
        // a window could come back to empty (W7b). A tab kept running elsewhere is not closed.
        if tabs.count == 1 {
            cancelPendingTransfer(for: workspaceID)
            if closeSessions {
                tabs[0].closeAllSessions(sessionManager: sessionManager)
                tabs[0].discardSavedState()
            }
            forgetSavedWindow()
            return true
        }
        cancelPendingTransfer(for: workspaceID)
        let controller = takeOut(at: index)
        if closeSessions {
            controller.closeAllSessions(sessionManager: sessionManager)
            controller.discardSavedState()
        }
        guard !tabs.isEmpty else {
            forgetSavedWindow()
            return true
        }
        persist()
        return false
    }

    /// Closes several tabs, each as closing it alone would: a terminal in tmux detaches and keeps
    /// running (W8). True when that was every tab, and the window closes.
    @discardableResult
    func removeTabs(_ ids: Set<UUID>, sessionManager: SessionManager) -> Bool {
        for id in tabs.map(\.workspaceID) where ids.contains(id) {
            if removeTab(id, sessionManager: sessionManager) { return true }
        }
        return false
    }

    /// What closing these tabs should ask, or nil when none would stop anything. Each tab is
    /// judged by the rules for closing it alone (D44), so a terminal kept in tmux never counts.
    func closeWarning(forTabs ids: Set<UUID>) -> String? {
        Self.closeWarning(combining: tabs.filter { ids.contains($0.workspaceID) }.map(\.closeWarning))
    }

    /// One tab's own warning; for several, the one that would stop something, or how many would.
    static func closeWarning(combining warnings: [String?]) -> String? {
        let asking = warnings.compactMap { $0 }
        guard let first = asking.first else { return nil }
        if warnings.count == 1 { return first }
        if asking.count == 1 {
            let single = "This tab "
            return first.hasPrefix(single) ? "One of these tabs " + first.dropFirst(single.count) : first
        }
        return "\(asking.count) of these tabs have SSH sessions, running commands, a recording or a connection still starting. Closing them will stop those."
    }

    // MARK: Dragging tabs between windows (2026-10-08)

    /// Set when this window's last tab was dragged into another: its view closes the window. A
    /// placeholder tab stands in until then, so nothing ever reads an empty list of tabs, and
    /// closing this window cannot touch the terminals that moved.
    private(set) var closesAfterLastTabLeft = false

    /// A tab dropped on this window's tab list at `index`: reordered when it is from this window,
    /// moved here, running, when it is from another. False when it cannot be taken.
    ///
    /// The source is the controller the dragging window shows (`MacWorkspacePreviewRegistry`),
    /// never another made for the same id: taking a copy's tab left the real one in place, still
    /// attached, and with tmux the two windows mirrored one session (2026-10-08).
    @discardableResult
    func acceptDroppedTab(_ drag: MacWorkspaceTabDrag, at index: Int) -> Bool {
        acceptDroppedTabs([drag], at: index)
    }

    /// Tabs dragged together from one window's sidebar — the selected rows — dropped at `index`:
    /// reordered as a block within this window, or moved here running, in their sidebar order,
    /// from another (W8). All of them or none: false when this window can't take them all.
    @discardableResult
    func acceptDroppedTabs(_ drags: [MacWorkspaceTabDrag], at index: Int) -> Bool {
        guard !closesAfterLastTabLeft, let sourceID = drags.first?.windowID,
              drags.allSatisfy({ $0.windowID == sourceID }) else { return false }
        let ids = drags.map(\.workspaceID)
        if sourceID == windowID {
            return moveTabs(ids, to: index)
        }
        guard restorationFailure == nil,
              let source = MacWorkspacePreviewRegistry.shared.shownController(windowID: sourceID) else { return false }
        // An agent's tabs come with it (`GlassAgentFamily`), all of them or none, as for the rows dragged.
        let carried = source.withAgentsTabs(Set(ids))
        guard tabs.count + carried.count <= MacWorkspaceWindowRestorationState.maximumTabCount else { return false }
        let moving = source.detachTabsForMove(Array(carried))
        guard !moving.isEmpty else { return false }
        adoptTabs(moving, at: index, selecting: Set(ids))
        return true
    }

    /// Reorders: `index` is where the tab lands in the list as it was before the move.
    @discardableResult
    func moveTab(_ workspaceID: UUID, to index: Int) -> Bool {
        moveTabs([workspaceID], to: index)
    }

    /// Reorders several tabs as a block, in their sidebar order; `index` is counted in the list as
    /// it was before the move.
    @discardableResult
    func moveTabs(_ ids: [UUID], to index: Int) -> Bool {
        let moving = Set(ids)
        let block = tabs.filter { moving.contains($0.workspaceID) }
        guard !block.isEmpty else { return false }
        let target = min(max(index, 0), tabs.count)
        let movedFromAbove = tabs.prefix(target).filter { moving.contains($0.workspaceID) }.count
        tabs.removeAll { moving.contains($0.workspaceID) }
        tabs.insert(contentsOf: block, at: min(target - movedFromAbove, tabs.count))
        // An agent's tab moves with the tabs it opened; one of those moves among them.
        tabs = Self.keepingAgentsTogether(tabs)
        persist()
        return true
    }

    /// Lets a tab go to another window, its terminals untouched. The last tab leaves a
    /// placeholder and closes the window.
    func detachTabForMove(_ workspaceID: UUID) -> MacWorkspaceController? {
        detachTabsForMove([workspaceID]).first
    }

    /// Lets tabs go to another window, in sidebar order, their terminals untouched, and saves the
    /// tabs left. When none is left, a placeholder stands in and the window closes.
    func detachTabsForMove(_ ids: [UUID]) -> [MacWorkspaceController] {
        guard !closesAfterLastTabLeft else { return [] }
        let leaving = Set(ids)
        var moved: [MacWorkspaceController] = []
        for id in tabs.map(\.workspaceID) where leaving.contains(id) {
            cancelPendingTransfer(for: id)
            guard let index = tabs.firstIndex(where: { $0.workspaceID == id }) else { continue }
            if tabs.count == 1 {
                moved.append(tabs[0])
                standInForLastTab()
                return moved
            }
            moved.append(takeOut(at: index))
        }
        if !moved.isEmpty { persist() }
        return moved
    }

    /// The last tab has gone to another window: a placeholder stands in until the view closes the
    /// window, so nothing reads an empty list, and the window's record goes.
    private func standInForLastTab() {
        let placeholder = MacWorkspaceController(
            request: MacWorkspaceTabRequest(workspaceID: UUID(), startsEmpty: true),
            startupCommandBroker: startupCommandBroker,
            liveSessionBroker: liveSessionBroker,
            defaults: defaults
        )
        tabs = [placeholder]
        selectedTabID = placeholder.workspaceID
        collapseSelection()
        closesAfterLastTabLeft = true
        forgetSavedWindow()
    }

    /// Takes in a tab another window let go of, at `index`, and shows it.
    func adoptTab(_ controller: MacWorkspaceController, at index: Int) {
        adoptTabs([controller], at: index)
    }

    /// Takes in tabs another window let go of, at `index` in their order, selects them all and
    /// shows the first.
    /// `selecting`: the tabs dragged, when an agent's tabs came with them; nil selects every tab that came.
    func adoptTabs(_ controllers: [MacWorkspaceController], at index: Int, selecting: Set<UUID>? = nil) {
        let chosen = selecting.map { ids in controllers.filter { ids.contains($0.workspaceID) } } ?? controllers
        guard let first = chosen.first ?? controllers.first else { return }
        tabs.insert(contentsOf: controllers, at: min(max(index, 0), tabs.count))
        selectedTabID = first.workspaceID
        selectedTabIDs = Set((chosen.isEmpty ? controllers : chosen).map(\.workspaceID))
        selectionOrder = (chosen.isEmpty ? controllers : chosen).reversed().map(\.workspaceID)
        saveNamesTakenFromSessions()
        persist()
    }

    /// Move Tab to New Window, for the tabs selected in the sidebar.
    func transferSelectedTab() -> MacWorkspaceLaunchRequest? {
        transferTabs(selectedTabIDs)
    }

    /// Move Tabs to New Window: a request for a window holding these tabs, in sidebar order and
    /// still running, showing the one picked last. Nothing leaves this window until that window
    /// claims them; then this one saves the tabs left, or closes when none is (W8, W7b).
    func transferTabs(_ ids: Set<UUID>) -> MacWorkspaceLaunchRequest? {
        // An agent's tabs go with it (`GlassAgentFamily`).
        let ids = withAgentsTabs(ids)
        guard canTransferTabs(ids) else { return nil }
        let moving = tabs.filter { ids.contains($0.workspaceID) }
        let movingIDs = moving.map(\.workspaceID)
        // Emptying the window was asked for only if every tab was chosen. One that would empty
        // because the others closed meanwhile keeps its tab, and the new window fails closed.
        let takesEveryTab = moving.count == tabs.count
        let ticketID = transferBroker.issue(
            controllers: moving,
            commit: { [weak self] ticketID in
                self?.commitTransfer(movingIDs, ticketID: ticketID, mayEmptyWindow: takesEveryTab) ?? false
            },
            invalidate: { [weak self] ticketID in
                self?.invalidateTransfer(movingIDs, ticketID: ticketID)
            }
        )
        for id in movingIDs { pendingTransferTicketsByWorkspaceID[id] = ticketID }
        var request = MacWorkspaceLaunchRequest(
            windowID: UUID(),
            tabs: moving.map(\.restorationDescriptor.request),
            transferredTabTicketID: ticketID
        )
        request.initialSelectedTabID = selectionOrder.last(where: movingIDs.contains) ?? movingIDs[0]
        // The new window looks like the one they left, as a Safari profile's tab keeps its
        // profile in a new window (W20, W22). Dragged into another window, a tab takes that one's.
        request.windowSettings = windowSettings
        return request
    }

    func closeAllSessions(sessionManager: SessionManager) {
        let pendingTickets = Array(pendingTransferTicketsByWorkspaceID.values)
        for ticketID in pendingTickets {
            transferBroker.discard(ticketID)
        }
        pendingTransferTicketsByWorkspaceID.removeAll()
        for tab in tabs {
            tab.closeAllSessions(sessionManager: sessionManager)
        }
    }

    /// The new window claimed its tabs: they leave this one, which saves the tabs left.
    private func commitTransfer(_ ids: [UUID], ticketID: UUID, mayEmptyWindow: Bool) -> Bool {
        guard ids.allSatisfy({ pendingTransferTicketsByWorkspaceID[$0] == ticketID }) else {
            return false
        }
        for id in ids { pendingTransferTicketsByWorkspaceID.removeValue(forKey: id) }
        guard !closesAfterLastTabLeft,
              ids.allSatisfy({ id in tabs.contains { $0.workspaceID == id } }),
              mayEmptyWindow || tabs.count > ids.count else {
            return false
        }
        return detachTabsForMove(ids).count == ids.count
    }

    private func invalidateTransfer(_ ids: [UUID], ticketID: UUID) {
        for id in ids where pendingTransferTicketsByWorkspaceID[id] == ticketID {
            pendingTransferTicketsByWorkspaceID.removeValue(forKey: id)
        }
    }

    private func cancelPendingTransfer(for workspaceID: UUID) {
        guard let ticketID = pendingTransferTicketsByWorkspaceID[workspaceID] else {
            return
        }
        transferBroker.discard(ticketID)
    }

    /// Saves the window's tabs, and the layouts of new ones. Never over a record that couldn't be
    /// read, and never for a window whose last tab has left. When the list of tabs changes, the
    /// record it replaces is kept as the one previous generation (W7b).
    private func persist() {
        guard restorationFailure == nil, !closesAfterLastTabLeft else { return }
        for tab in tabs { tab.saveIfUnsaved() }
        let state = MacWorkspaceWindowRestorationState(
            tabs: tabs.map(\.restorationDescriptor),
            selectedTabID: selectedTabID,
            placement: placement,
            windowSettings: windowSettings
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard state.validated() != nil,
              let data = try? encoder.encode(state),
              data.count <= Self.maximumEncodedBytes else {
            assertionFailure("Refusing to persist invalid macOS window tabs")
            return
        }
        hasUnsavedState = false
        let key = Self.defaultsKey(for: windowID)
        let saved = defaults.data(forKey: key)
        guard saved != data else { return }
        // One generation back, bounded to one record per window: enough to undo a bad write.
        // Only when the tabs themselves change, so selecting a tab never pushes it out.
        if let saved, let previous = Self.decode(saved), previous.tabs.map(\.id) != state.tabs.map(\.id) {
            defaults.set(saved, forKey: Self.previousGenerationKey(for: windowID))
        }
        defaults.set(data, forKey: key)
        NotificationCenter.default.post(name: .macWorkspaceRecordSaved, object: defaults)
    }

    /// The window is going for good: its record and the generation kept behind it.
    private func forgetSavedWindow() {
        defaults.removeObject(forKey: Self.defaultsKey(for: windowID))
        defaults.removeObject(forKey: Self.previousGenerationKey(for: windowID))
    }

    enum SavedWindow {
        case restored(MacWorkspaceWindowRestorationState)
        /// A record exists but neither it nor the generation before it can be read.
        case unreadable(String)
        case absent
    }

    /// The saved window, or the generation before it when the record itself can't be read.
    static func load(windowID: UUID, defaults: UserDefaults) -> SavedWindow {
        guard let data = defaults.data(forKey: defaultsKey(for: windowID)) else {
            return defaults.object(forKey: defaultsKey(for: windowID)) == nil
                ? .absent : .unreadable("This window's saved tabs couldn't be read.")
        }
        if let state = decode(data) { return .restored(state) }
        let previous = defaults.data(forKey: previousGenerationKey(for: windowID)).flatMap(decode)
        Logger.workspaceRestoration.error(
            "Couldn't read terminal window \(windowID.uuidString, privacy: .public)'s saved tabs (\(data.count, privacy: .public) bytes). \(previous == nil ? "No earlier generation can be read either; the record is kept unchanged." : "Restoring the generation before it.", privacy: .public)"
        )
        if let previous { return .restored(previous) }
        return .unreadable("This window's saved tabs couldn't be read.")
    }

    private static func decode(_ data: Data) -> MacWorkspaceWindowRestorationState? {
        guard data.count <= maximumEncodedBytes else { return nil }
        return (try? JSONDecoder().decode(MacWorkspaceWindowRestorationState.self, from: data))?.validated()
    }

    /// The saved window without `ending` (2026-11-19), whose records go too. False when no tab is left: the window's
    /// record went with them, and the window doesn't come back.
    static func forgetTabs(_ ending: Set<UUID>, of windowID: UUID, saved: MacWorkspaceWindowRestorationState,
                           defaults: UserDefaults) -> Bool {
        for id in ending { MacWorkspaceController.forgetSavedTab(id, defaults: defaults) }
        let kept = saved.tabs.filter { !ending.contains($0.id) }
        guard let first = kept.first else {
            defaults.removeObject(forKey: defaultsKey(for: windowID))
            defaults.removeObject(forKey: previousGenerationKey(for: windowID))
            return false
        }
        let selected = kept.contains { $0.id == saved.selectedTabID } ? saved.selectedTabID : first.id
        let state = MacWorkspaceWindowRestorationState(tabs: kept, selectedTabID: selected, placement: saved.placement,
                                                       windowSettings: saved.windowSettings)
        if state.validated() != nil, let data = try? JSONEncoder().encode(state), data.count <= maximumEncodedBytes {
            defaults.set(data, forKey: defaultsKey(for: windowID))
        }
        return true
    }

    private static func defaultsKey(for windowID: UUID) -> String {
        "\(UserDefaultsKeys.macWorkspaceRestoration).window.\(windowID.uuidString.lowercased())"
    }

    static func previousGenerationKey(for windowID: UUID) -> String {
        defaultsKey(for: windowID) + ".previous"
    }
}
#endif

#endif
