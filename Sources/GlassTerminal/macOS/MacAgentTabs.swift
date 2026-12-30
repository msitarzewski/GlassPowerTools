//
//  MacAgentTabs.swift
//  Glass Power Tools — GlassTerminal (macOS)
//
//  The app's end of the `glass` command (agent tabs, phase 2: `tasks/2026-11/2026-11-27_agent-tabs.md`). An agent in
//  a tab the person allowed to coordinate opens tabs beside it, starts other agents in them and types into them, in
//  the real terminal, where the person watches (the owner, 2026-11-27). The rules, his:
//  - off until turned on in Settings ("I don't want to 'Force' ai on anyone"), and then only from a tab whose Allow
//    Coordination is on (his pick: Get Info and the tab's menu);
//  - one level: a tab an agent opened can't open or drive tabs; at most 8 a tab; this Mac's tabs only, never SSH;
//  - an agent drives only the tabs it opened, by handles only it can use; nothing lists other tabs;
//  - what it types arrives as a person's paste would — one bracketed paste and one Enter, never resent — and only
//    when the worker is at rest: never into a dialog (in the VM runs a blind Enter took dialogs' defaults, once an
//    `rm -rf`), never over a person who took the tab over by typing in it;
//  - every message says who sent it; the app never answers a worker's prompts; every action is logged;
//  - from Vision Pro, iPad and iPhone (D124, 2026-12-19: "build the coordination from the headset and ios"), Allow
//    Coordination is given or taken over SSH only with the person's devices' signature (`fromDevice`).
//  The caller is known by the process that connected, through its parents, up to a tab's pane. An agent's shared
//  server runs every tab's commands, so where the walk meets one it stops, and the agent's own word names the tab:
//  for OpenCode the pane its command names; for Codex, whose background service hands its commands the service's own
//  `TMUX_PANE` (the tab it was started from, days before: the owner's Mac, 2026-11-30, where a Codex in an allowed tab
//  was refused as that other tab), the one Codex tab whose title names the command's thread.
//

#if os(macOS)
import CryptoKit
import Foundation
import os
import GlassLayers
import GlassTerminalEmulator
import GlassTerminalHost

/// A tab's part in agent tabs, saved with its window.
struct MacAgentTabRole: Codable, Hashable, Sendable {
    /// The person allowed an agent in this tab to open and drive tabs.
    var allowsCoordination = false
    /// The tab whose agent opened this one, and the handle it knows it by.
    var driver: UUID?
    var handle: String?
    /// A person typed in it: the driver's sends wait until it is handed back.
    var takenOver = false

    var isWorker: Bool { driver != nil }
}

@MainActor
final class MacAgentTabs {
    static let shared = MacAgentTabs()
    static let maximumWorkers = 8
    nonisolated static let logger = Logger(subsystem: "com.glasspowertools", category: "AgentTabs")

    // What it works through; tests replace them.
    var windows: () -> [MacWorkspaceWindowController] = { MacWorkspacePreviewRegistry.shared.allControllers }
    var isEnabled: () -> Bool = { GlassUITestRun.settingsDefaults.bool(forKey: UserDefaultsKeys.agentTabs) }
    var tmux: (_ arguments: [String]) -> String? = { arguments in
        MacLocalTmux.server.executablePath().flatMap { MacLocalTmux.run($0, ["-u"] + arguments) }
    }
    var lineage: (pid_t) -> [pid_t] = { TerminalProcessTable.lineage(of: $0) }
    /// Whether a process is an agent's shared server, which runs commands for every tab of that agent.
    var isSharedServer: (pid_t) -> Bool = { pid in
        TerminalProcessTable.arguments(of: pid).map(MacAgentTabs.isSharedServer(arguments:)) ?? false
    }
    /// `~/.codex`, or where `CODEX_HOME` puts it.
    var codexHome: () -> URL = { CodexSubagents.home() }
    /// How long a Codex command whose thread Codex hasn't named yet waits for the name (`CodexSubagents.isNamed`).
    var codexNameWait: Duration = .seconds(30)
    var pause: (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    var makeHandle: () -> String = {
        "w" + String((0..<4).map { _ in "abcdefghjkmnpqrstuvwxyz23456789".randomElement()! })
    }
    var closeTab: (MacWorkspaceWindowController, UUID) -> Void = { window, id in
        // Through its window's view, which closes the window with its last tab: a tab moved to a window of its own.
        if let tab = window.tabs.first(where: { $0.workspaceID == id }),
           MacWorkspacePreviewRegistry.shared.closeTab(tab) { return }
        guard let sessionManager = GlassTerminalRuntime.current?.sessionManager else { return }
        _ = window.removeTab(id, sessionManager: sessionManager)
    }
    /// A tab's tmux session, once it has one.
    var sessionOf: (MacWorkspaceController) -> String? = { tab in tab.focusedPaneID.flatMap { tab.localTmuxSession(for: $0) } }
    /// Tests: the tabs and their sessions, without a tmux server.
    var placesOverride: (() -> [Place])?
    /// How long `send` waits for a worker to come to rest, and `wait` at most when not told.
    var restWait: Duration = .seconds(120)
    var defaultWait: Duration = .seconds(1_800)
    /// How long a tab's program may still be its shell after `open` typed a command into it: the agent starting.
    var startGrace: Duration = .seconds(20)
    /// Whether something runs in a tab in front of its shell, by the process table or the shell's own marks.
    var commandRuns: (Place) -> Bool = { place in
        let model = place.tab.localRuntime(for: place.paneID)?.model
        return model?.programIsInFront == true || model?.commandIsRunning == true
    }
    /// Whether a tab's terminal hears what its session prints now (`SwiftTermHostModel.hearsSession`).
    var hears: (MacWorkspaceController) -> Bool = { tab in
        tab.focusedPaneID.flatMap { tab.localRuntime(for: $0)?.model.hearsSession } == true
    }
    /// How long `open` waits for the tab's terminal to join its session before typing the command.
    var attachWait: Duration = .seconds(10)
    var now: () -> ContinuousClock.Instant = { ContinuousClock.now }

    // From the person's other devices (D124).
    /// The key their requests are signed with (`TerminalCoordinationKey`).
    var coordinationKey: () -> SymmetricKey? = { TerminalCoordinationKey.live.key() }
    /// This run of the app, as its Open Windows file tells other devices (`MacAppPresence`); nil before it is written.
    var appRun: () -> String? = {
        MacAppPresence.shared.device.map {
            TerminalCoordinationGrant.run(device: $0, pid: Int(ProcessInfo.processInfo.processIdentifier))
        }
    }
    var dateNow: () -> Date = { Date() }
    private var nonces = TerminalCoordinationNonces()
    /// Opens this Mac's tmux sessions as Active does: into a window here, else a new one.
    var openSessions: ([TerminalTmuxTarget], UUID?) -> Void = { targets, window in
        guard let runtime = GlassTerminalRuntime.current else { return }
        if let window {
            runtime.enqueue(.addTmuxSessions(targets, toWindow: window))
        } else {
            runtime.enqueue(.openTmuxSessions(targets))
        }
    }
    /// The window a window here is in the shared layout (`TerminalWorkerFollower.sharedWindow`).
    var sharedWindow: (UUID) -> UUID? = { TerminalWorkerFollower.shared.sharedWindow(of: $0) }
    var setRole: (MacWorkspaceWindowController, MacAgentTabRole, UUID) -> Void = { window, role, tab in
        window.setAgentRole(role, of: tab)
    }
    var refreshAgentTools: () -> Void = { Task { await MacGlassAgentTools.shared.refresh() } }
    /// How long a tab opened for another device's request may take to show its session.
    var openWait: Duration = .seconds(10)

    /// Turns a tab's agent has begun and ended (`MacWorkspaceController.programTurns`).
    struct Turns: Equatable {
        var begun = 0
        var ended = 0
    }

    /// Per worker tab: its turns when the last message's Enter was pressed, until a `wait` counts from them; and when
    /// `open` typed its command.
    private var sentAt: [UUID: Turns] = [:]
    private var startedAt: [UUID: ContinuousClock.Instant] = [:]
    /// Per worker tab: the command `open` typed, and how many had ended there before it, which makes it the next to end;
    /// the tabs whose command was seen running; and those whose end a `wait` for any change has told.
    private var typedCommands: [UUID: (line: String, endedBefore: Int)] = [:]
    private var seenRunning: Set<UUID> = []
    private var endTold: Set<UUID> = []

    /// A tab's terminal in this Mac's tmux.
    struct Place {
        let window: MacWorkspaceWindowController
        let tab: MacWorkspaceController
        let paneID: UUID
        let session: String
    }

    // MARK: Refusals, in words that say what to do

    static let off = "Agent tabs are off. Turn on \"Let agents open and drive tabs\" in Glass Power Tools' Settings, under Agents."
    static let notATab = "glass works only from a terminal tab of Glass Power Tools on this Mac, kept in tmux."
    static let worker = "This tab was opened by another tab's agent, so it can't open or drive tabs (one level only)."
    static let notAllowed = "This tab isn't allowed to coordinate. Turn on Allow Coordination in its right-click menu or Get Info."
    static let codexUnknown = """
        glass can't tell which tab this Codex is in. Codex runs its commands in its background service, so glass goes \
        by the thread's name in the tab's title, and no single Codex tab shows this thread's. Give the thread a name of \
        its own with /rename in Codex and try again, or start Codex with --no-daemon.
        """
    /// More than one tab shows the asking process's tmux session. Which is the user's to say.
    static func sessionInTabs(_ tabs: Int) -> String {
        """
        \(tabs) tabs are showing this tmux session, so glass can't tell which one is asking. Close the ones you don't \
        need (the session keeps running) and try again.
        """
    }
    /// The thread is open in more than one tab's session, each its own Codex: a new name would show in each, and
    /// which to keep is the user's to say.
    static func codexOpenTwice(_ name: String, tabs: Int) -> String {
        """
        This Codex thread, "\(name)", is open in \(tabs) tabs, each running its own Codex. Codex runs their commands in \
        its background service, so glass goes by the thread's name in the tab's title, and can't tell which tab is \
        asking. Close the tabs you don't need (their sessions keep running in Active), or quit Codex in them, and try \
        again.
        """
    }
    /// Another thread has the same name, and more than one tab shows it.
    static func codexNameShared(_ name: String) -> String {
        """
        glass can't tell which tab this Codex is in: another Codex thread is also named "\(name)", and more than one tab \
        shows that name. Codex runs its commands in its background service, so glass goes by the thread's name in the \
        tab's title. Give this thread a name of its own with /rename in Codex and try again, or start Codex with \
        --no-daemon.
        """
    }
    static let codexUnnamed = """
        glass can't tell which tab this Codex is in yet. Codex runs its commands in its background service, so glass \
        goes by the thread's name in the tab's title, and Codex hasn't named this thread. Try again in a moment, or \
        name it with /rename in Codex, or start Codex with --no-daemon.
        """

    // MARK: The requests

    func reply(to request: AgentTabs.Request, from pid: pid_t) async -> AgentTabs.Reply {
        guard isEnabled() else { return .refused(Self.off) }
        // Another device's: known by its signature, never by where it ran (`fromDevice`).
        if request.verb == .device { return await fromDevice(request.grant) }
        let pane = request.openCodeSession == nil ? nil : request.tmuxPane
        var found = caller(pid: pid, pane: pane, codexThread: request.codexThread)
        // A Codex command early in a new thread's first turn: Codex names the thread a moment later.
        let waitUntil = now() + codexNameWait
        while case .refused = found, let thread = request.codexThread, !codexThreadNamed(thread), now() < waitUntil {
            await pause(.milliseconds(500))
            found = caller(pid: pid, pane: pane, codexThread: thread)
        }
        let caller: Place
        switch found {
        case .tab(let place): caller = place
        case .refused(let why): return .refused(why)
        }
        guard !caller.tab.agentRole.isWorker else { return .refused(Self.worker) }
        guard caller.tab.agentRole.allowsCoordination else { return .refused(Self.notAllowed) }
        let reply: AgentTabs.Reply
        switch request.verb {
        case .open: reply = await open(request, from: caller)
        case .list: reply = AgentTabs.Reply(ok: true, workers: workers(of: caller).map(describe))
        case .send: reply = await send(request, from: caller)
        case .read: reply = read(request, from: caller)
        case .wait: reply = await wait(request, from: caller)
        case .close: reply = close(request, from: caller)
        case .device: reply = await fromDevice(request.grant)
        }
        Self.logger.info("""
            \(request.verb.rawValue, privacy: .public) from \(caller.session, privacy: .public) \
            \(request.handles.joined(separator: ","), privacy: .public): \(reply.ok ? "done" : "refused", privacy: .public)
            """)
        return reply
    }

    // MARK: Who is asking

    /// Every local tab's terminal, by its tmux session.
    func places() -> [Place] {
        if let placesOverride { return placesOverride() }
        return windows().flatMap { window in
            window.tabs.flatMap { tab in
                (tab.state.root?.panes ?? []).compactMap { pane -> Place? in
                    guard pane.intent.kind == .local, let session = tab.localTmuxSession(for: pane.id) else { return nil }
                    return Place(window: window, tab: tab, paneID: pane.id, session: session)
                }
            }
        }
    }

    /// The tab the connecting process runs in: the first of its ancestors that is a pane's own process, unless an
    /// agent's shared server comes first (it runs every tab's commands, and may itself have begun in some tab). Else,
    /// for a Codex command (`codexThread`), the one Codex tab showing its thread; else, for OpenCode's, the pane it
    /// names (`pane`, given only for OpenCode), when that is one of these tabs.
    /// The tab asking, or why glass can't name one.
    enum Asker {
        case tab(Place)
        case refused(String)
    }

    /// The one tab showing the session, or, with more than one, a refusal: which is the user's to say.
    private func tab(showing session: String, among all: [Place]) -> Asker? {
        let showing = all.filter { $0.session == session }
        switch showing.count {
        case 0: return nil
        case 1: return .tab(showing[0])
        default: return .refused(Self.sessionInTabs(showing.count))
        }
    }

    func caller(pid: pid_t, pane: String?, codexThread: String? = nil) -> Asker {
        let all = places()
        let panes = all.isEmpty ? Panes() : self.panes()
        for process in all.isEmpty ? [] : lineage(pid) {
            if let session = panes.sessionByProcess[process], let asker = tab(showing: session, among: all) { return asker }
            if isSharedServer(process) { break }
        }
        if let codexThread {
            let tabs = codexTabs(thread: codexThread, among: all, shown: panes.shown)
            return tabs.count == 1 ? .tab(tabs[0].place) : .refused(codexRefusal(thread: codexThread, tabs: tabs))
        }
        if let pane, let session = panes.sessionByPane[pane], let asker = tab(showing: session, among: all) { return asker }
        return .refused(Self.notATab)
    }

    /// Every tmux pane, as tmux has it now.
    struct Panes {
        var sessionByProcess: [pid_t: String] = [:]
        var sessionByPane: [String: String] = [:]
        var shown: [String: Shown] = [:]
    }

    func panes() -> Panes {
        var panes = Panes()
        let format = "#{session_name}\t#{pane_pid}\t#{pane_id}\t#{pane_current_command}\t#{pane_title}"
        for line in (tmux(["list-panes", "-a", "-F", format]) ?? "").split(separator: "\n") {
            // The title last, whole: a program may put a tab in it.
            let fields = line.split(separator: "\t", maxSplits: 4, omittingEmptySubsequences: false).map(String.init)
            guard fields.count >= 3, let process = pid_t(fields[1]) else { continue }
            panes.sessionByProcess[process] = fields[0]
            panes.sessionByPane[fields[2]] = fields[0]
            if fields.count == 5 { panes.shown[fields[0]] = Shown(program: fields[3], title: fields[4]) }
        }
        return panes
    }

    /// A session's pane as tmux has it now: its program and the title it set. The app's own copy of a title is read
    /// when the terminal comes to rest, which a working Codex's spinner doesn't let it do; tmux's is current.
    struct Shown {
        var program: String
        var title: String
    }

    /// The Codex tabs whose thread is `thread` (or, for a sub-agent's, the thread that spawned it), with the name their
    /// titles show: the title Codex sets names its thread (`CodexSubagents.threadName(fromTitle:)`), and Codex's index
    /// gives that name's newest thread. The caller only when there is exactly one.
    func codexTabs(thread: String, among all: [Place], shown: [String: Shown]) -> [(place: Place, name: String)] {
        let home = codexHome()
        let root = CodexSubagents.rootThread(of: thread, sessions: home.appendingPathComponent("sessions"))
        guard let index = CodexSubagents.readTail(of: home.appendingPathComponent("session_index.jsonl"), bytes: 256 * 1024)
        else { return [] }
        return all.compactMap { place in
            guard let pane = shown[place.session],
                  pane.program.lowercased().hasPrefix("codex") || place.tab.agent(for: place.paneID) == .codex,
                  let name = CodexSubagents.threadName(fromTitle: pane.title),
                  CodexSubagents.threadID(named: name, inIndex: index) == root else { return nil }
            return (place, name)
        }
    }

    /// Why a Codex command has no one tab, and what to do, given the tabs showing its thread's name (not one): no
    /// name yet; none showing it; one session shown in more than one tab; another thread of the same name shown too
    /// (a name of its own will do); or the thread open in more than one tab's session (a new name would show in each).
    func codexRefusal(thread: String, tabs: [(place: Place, name: String)]) -> String {
        guard codexThreadNamed(thread) else { return Self.codexUnnamed }
        guard let name = tabs.first?.name else { return Self.codexUnknown }
        let sessions = Set(tabs.map(\.place.session)).count
        if sessions == 1 { return Self.sessionInTabs(tabs.count) }
        let index = CodexSubagents.readTail(of: codexHome().appendingPathComponent("session_index.jsonl"), bytes: 256 * 1024)
        if let index, CodexSubagents.threadCount(named: name, inIndex: index) > 1 { return Self.codexNameShared(name) }
        return Self.codexOpenTwice(name, tabs: sessions)
    }

    /// Whether Codex has named the thread `thread` belongs to (itself, or for a sub-agent's, the one that spawned it).
    func codexThreadNamed(_ thread: String) -> Bool {
        let home = codexHome()
        let root = CodexSubagents.rootThread(of: thread, sessions: home.appendingPathComponent("sessions"))
        return CodexSubagents.readTail(of: home.appendingPathComponent("session_index.jsonl"), bytes: 256 * 1024)
            .map { CodexSubagents.isNamed(root, inIndex: $0) } ?? false
    }

    /// Whether a process's arguments are an agent's shared server: Codex's background service (`codex app-server …`,
    /// and its `daemon` keeper) or OpenCode's (`opencode serve`). The program or, run by an interpreter, its script.
    nonisolated static func isSharedServer(arguments: [String]) -> Bool {
        let programs = arguments.prefix(2).map { ($0 as NSString).lastPathComponent.lowercased() }
        let rest = Set(arguments.dropFirst())
        if programs.contains(where: { $0.hasPrefix("codex") }) { return rest.contains("app-server") }
        if programs.contains(where: { $0.hasPrefix("opencode") }) { return rest.contains("serve") }
        return false
    }

    // MARK: Tabs that began without the command

    /// Whether this Mac's tmux keeps a session's own environment (3.2 and later), where a tab's session says whether it
    /// began with agent tabs on.
    var sessionsKeepEnvironment: () -> Bool = {
        MacLocalTmux.server.executablePath().map(MacLocalTmux.takesSessionEnvironment) ?? false
    }

    /// Whether an agent in `tab` wouldn't find `glass` by its name: a terminal of it began before agent tabs were on (its
    /// tmux session has no `GLASS_AGENT_SOCKET`, which a session gets with the command's folder on its PATH), and the
    /// command isn't in /usr/local/bin, on every terminal's PATH (`MacGlassCommandInstall`). A program's PATH can't
    /// change once it runs, so such a tab's agent is given the command's full path (the owner's pick, 2026-11-28, from
    /// an agent in a tab opened before he turned agent tabs on: "glass not found"). Where it can't be told, no.
    func beganWithoutCommand(_ tab: MacWorkspaceController,
                             installed: Bool = MacGlassCommandInstall.state() == .installed) -> Bool {
        guard !installed, sessionsKeepEnvironment() else { return false }
        return places().filter { $0.tab === tab }.contains { place in
            Self.hasCommand(tmux(["show-environment", "-t", "=" + place.session])) == false
        }
    }

    /// The same for one session, for a tab's notice (`MacGlassToolsNotice.noCommand`), drawn often: tmux is asked once a
    /// session, whose environment is set as it is made and never changes.
    /// By its name and when it was made: a name is taken again by a later session.
    func lacksCommand(session: String?, created: Int?,
                      installed: Bool = MacGlassCommandInstall.state() == .installed) -> Bool {
        guard let session, !installed, sessionsKeepEnvironment() else { return false }
        let key = "\(session)|\(created.map(String.init) ?? "?")"
        if created != nil, let known = sessionHasCommand[key] { return !known }
        guard let has = Self.hasCommand(tmux(["show-environment", "-t", "=" + session])) else { return false }
        if created != nil { sessionHasCommand[key] = has }
        return !has
    }
    private var sessionHasCommand: [String: Bool] = [:]

    /// Whether a session's own environment, as `show-environment -t` lists it, has the command; nil when tmux didn't
    /// answer (the session gone).
    nonisolated static func hasCommand(_ environment: String?) -> Bool? {
        guard let environment else { return nil }
        return environment.split(separator: "\n").contains { $0.hasPrefix("GLASS_AGENT_SOCKET=") }
    }

    // MARK: The link, for every device

    /// Writes a worker's driver on its tmux session (`TerminalTmux.driverOption`), so every device's Active lists it
    /// under its driver and opening the driver anywhere opens it too (the owner, 2026-11-28). The driver's session by
    /// name and when it was made, which tells it from a later one by its name.
    func recordLink(worker: String, driver: String) {
        let created = tmux(["display", "-p", "-t", "=" + driver + ":", "#{session_created}"])
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        let lead = TerminalTmux.Lead(name: driver, created: created)
        // `=name:`: set-option takes a pane's target, which reads `=name` alone as no session (tmux 3.7c, the VM).
        _ = tmux(["set-option", "-t", "=" + worker + ":", TerminalTmux.driverOption, lead.optionValue])
    }

    /// Every worker tab's link, written again: the ones opened before links were kept, or whose session was made anew.
    /// A worker whose driver's tab is gone keeps what its session says: the driver's session may still run.
    func recordLinks() {
        let all = places()
        for worker in all where worker.tab.agentRole.isWorker {
            guard let driver = all.first(where: { $0.tab.workspaceID == worker.tab.agentRole.driver }) else { continue }
            recordLink(worker: worker.session, driver: driver.session)
        }
    }

    /// The tabs `caller`'s agent opened, in the window's order.
    func workers(of caller: Place) -> [Place] {
        var seen = Set<UUID>()
        return places().filter { place in
            place.tab.agentRole.driver == caller.tab.workspaceID && seen.insert(place.tab.workspaceID).inserted
        }
    }

    private func worker(_ handle: String?, of caller: Place) -> Place? {
        guard let handle else { return nil }
        return workers(of: caller).first { $0.tab.agentRole.handle == handle }
    }

    private static func unknownHandle(_ handle: String?) -> AgentTabs.Reply {
        .refused("No tab \"\(handle ?? "")\" was opened from this one. glass list shows the ones that were.")
    }

    private func title(of tab: MacWorkspaceController) -> String {
        tab.windowIdentity(servers: GlassTerminalRuntime.current?.sessionManager.serverManager.servers ?? []).title
    }

    private func describe(_ place: Place) -> AgentTabs.Worker {
        let activity = place.tab.programActivity
        let state = place.tab.agentRole.takenOver ? "taken over"
            : activity.map { $0 == .idle ? "idle" : $0.description.lowercased() }
                ?? (phase(of: place) == .exited ? "exited" : place.tab.isWorking ? "busy" : "unknown")
        let helpers = TerminalTabMark.helpersWords(place.tab.helpersWorking)
        return AgentTabs.Worker(handle: place.tab.agentRole.handle ?? "?", name: title(of: place.tab),
                                agent: place.tab.tabAgent?.displayName,
                                state: [state, helpers].compactMap { $0 }.joined(separator: ", "),
                                mode: place.tab.permissionMode)
    }

    // MARK: open

    private func open(_ request: AgentTabs.Request, from caller: Place) async -> AgentTabs.Reply {
        let existing = workers(of: caller)
        guard existing.count < Self.maximumWorkers else {
            return .refused("This tab has opened \(Self.maximumWorkers) tabs already; close one first (glass close).")
        }
        let command: String?
        switch Self.typedCommand(request) {
        case .typed(let typed): command = typed
        case .refused(let refusal): return refusal
        }
        var handle = makeHandle()
        while existing.contains(where: { $0.tab.agentRole.handle == handle }) { handle = makeHandle() }
        let directory = Self.folder(request.directory, tab: caller.tab.paneContextByPaneID[caller.paneID]?.directory)
        let role = MacAgentTabRole(driver: caller.tab.workspaceID, handle: handle)
        guard let tab = caller.window.addWorkerTab(after: caller.tab, directory: directory, label: request.name,
                                                   role: role) else {
            return .refused("This window can't take another tab.")
        }
        // Its tmux session is made with the tab; it may take a moment to answer.
        var session: String?
        for _ in 0..<40 {
            if let name = sessionOf(tab), tmux(["has-session", "-t", "=" + name]) != nil {
                session = name
                break
            }
            await pause(.milliseconds(250))
        }
        guard let session else {
            return .refused("Opened \(handle), but its terminal didn't start in tmux. Local terminals need \"Keep local terminals running with tmux\" in Settings.")
        }
        recordLink(worker: session, driver: caller.session)
        if let command {
            // Not before the tab's terminal has joined the session: tmux hands a client no output from before it
            // attached, so an agent's first reports (OpenCode's and Pi's idle) would never reach the tab (the VM run,
            // 2026-11-28: "unknown" until the agent next said something).
            let joinBy = now() + attachWait
            while now() < joinBy,
                  (Int(tmux(["display", "-p", "-t", "=" + session + ":", "#{session_attached}"])?
                      .trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0) < 1 {
                await pause(.milliseconds(100))
            }
            // Nor before it hears the session: joined, it still reads the screen, and a command over by then ended
            // unheard (the VM run, 2026-12-26: `true` and `false`, "status unknown").
            while now() < joinBy, !hears(tab) { await pause(.milliseconds(50)) }
            if hears(tab) {
                typedCommands[tab.workspaceID] = (command, tab.focusedPaneID
                    .flatMap { tab.localRuntime(for: $0)?.model.endedCommands.count } ?? 0)
            }
            // Typed into its shell as a person would, so the person sees what started.
            _ = tmux(["send-keys", "-t", "=" + session + ":", "-l", "--", command])
            _ = tmux(["send-keys", "-t", "=" + session + ":", "Enter"])
            startedAt[tab.workspaceID] = now()
        }
        return AgentTabs.Reply(ok: true, text: handle)
    }

    /// The folder a new tab starts in: the one asked for, a relative one taken from the asking tab's (`glass mcp` passes
    /// it as given: the server may run anywhere, Codex's in its service); else the asking tab's.
    nonisolated static func folder(_ asked: String?, tab: String?) -> String? {
        guard let asked else { return tab }
        guard !asked.hasPrefix("/"), let tab else { return asked }
        return URL(fileURLWithPath: asked, relativeTo: URL(fileURLWithPath: tab, isDirectory: true)).standardizedFileURL.path
    }

    enum Typed: Equatable {
        case typed(String?)
        case refused(AgentTabs.Reply)
    }

    /// What `open` types into the new tab's shell: the command's words, each as the shell reads it back; a command line
    /// an agent gave as one string (`AgentTabs.Request.line`), as written; or the agent's name. nil types nothing.
    nonisolated static func typedCommand(_ request: AgentTabs.Request) -> Typed {
        if let line = request.line {
            guard !line.contains(where: \.isNewline) else {
                return .refused(.refused("glass open: a command line is one line; send the rest to the tab"))
            }
            return .typed(line)
        }
        if let argv = request.command { return .typed(argv.map(Self.shellQuoted).joined(separator: " ")) }
        if let agent = request.agent {
            guard agent.allSatisfy({ $0.isLetter || $0.isNumber || "._+-".contains($0) }) else {
                return .refused(.refused("glass open: --agent takes a program's name, such as codex or claude"))
            }
            return .typed(agent)
        }
        return .typed(nil)
    }

    /// A word as a shell reads it back unchanged.
    nonisolated static func shellQuoted(_ word: String) -> String {
        if !word.isEmpty, word.allSatisfy({ $0.isLetter || $0.isNumber || "._+-/=:@,%".contains($0) }) { return word }
        return "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    // MARK: send

    enum Readiness: Equatable {
        case ready
        case busy(String)
        case refused(String)
    }

    /// Whether `place` may be typed into now: its agent at rest, nothing a person must answer on its screen, its
    /// terminal taking a paste and not scrolled back, and not taken over.
    func readiness(of place: Place, handle: String) -> Readiness {
        if place.tab.agentRole.takenOver {
            return .refused("Someone took over \(handle) by typing in it. Sends wait until it's handed back (Hand Back in its menu).")
        }
        switch place.tab.programActivity {
        case .needsYou?:
            return .refused("\(handle) is waiting for a person: a permission or a question on its screen. That's theirs to answer.")
        case .working? where place.tab.onlyHelpersWorking:
            // Its agent at its prompt while its background agents work: typing there is as at any rest.
            break
        case .working?:
            return .busy("working")
        case .finished?, .failed?, .idle?:
            break
        case nil:
            if place.tab.isWorking { return .busy("printing") }
        }
        let flags = (tmux(["display", "-p", "-t", "=" + place.session + ":",
                           "#{bracket_paste_flag} #{pane_in_mode} #{pane_current_command}"]) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ", maxSplits: 2)
        guard flags.count >= 2 else { return .refused("\(handle)'s terminal has ended.") }
        // Never into a shell: its prompt takes a paste too, and the Enter would run the message as commands (the VM
        // run, 2026-11-28: an agent that hadn't started ran "From …" and the text as commands). Just after `open`,
        // the shell is its agent still starting.
        let program = flags.count > 2 ? String(flags[2]) : ""
        if Self.shells.contains(program.trimmingCharacters(in: ["-"])) {
            if let started = startedAt[place.tab.workspaceID], now() < started + startGrace { return .busy("starting") }
            return .refused("Nothing is running in \(handle) but its shell, which would run the message as commands. Start the agent again: glass close \(handle), then glass open.")
        }
        if flags[1] == "1" { return .busy("scrolled back by someone") }
        if flags[0] != "1" { return .busy("not taking input yet") }
        return .ready
    }

    /// The line each message starts with, so the worker knows it isn't from the person (his decision 3).
    func senderLine(of caller: Place) -> String {
        "From \(caller.tab.tabAgent?.displayName ?? "an agent") in tab \u{2018}\(title(of: caller.tab))\u{2019}:"
    }

    private func send(_ request: AgentTabs.Request, from caller: Place) async -> AgentTabs.Reply {
        let handle = request.handles.first
        guard let place = worker(handle, of: caller), let handle else { return Self.unknownHandle(handle) }
        guard let text = request.text, !text.isEmpty else { return .refused("glass send: nothing to send") }
        let deadline = ContinuousClock.now + restWait
        var lastReason = ""
        while true {
            switch readiness(of: place, handle: handle) {
            case .ready:
                break
            case .refused(let reason):
                return .refused(reason)
            case .busy(let reason):
                lastReason = reason
                guard ContinuousClock.now < deadline else {
                    return .refused("\(handle) is still \(lastReason); nothing was sent. Try again later, or glass wait \(handle).")
                }
                await pause(.milliseconds(500))
                continue
            }
            break
        }
        // One bracketed paste of the whole message, a pause, one Enter: what a person pasting does (Phase 0: an Enter
        // too soon after the text becomes a newline in Claude Code). Never resent.
        let buffer = "glass-\(handle)"
        let message = senderLine(of: caller) + "\n" + text
        guard tmux(["set-buffer", "-b", buffer, "--", message]) != nil,
              tmux(["paste-buffer", "-p", "-r", "-d", "-b", buffer, "-t", "=" + place.session + ":"]) != nil else {
            return .refused("\(handle)'s terminal didn't take the text.")
        }
        guard request.submit else { return AgentTabs.Reply(ok: true, text: "Typed into \(handle); Enter not pressed.") }
        await pause(.milliseconds(400))
        // What the next `wait` counts from: a turn this Enter starts may be over before the wait is asked.
        sentAt[place.tab.workspaceID] = place.tab.programTurns
        _ = tmux(["send-keys", "-t", "=" + place.session + ":", "Enter"])
        return AgentTabs.Reply(ok: true, text: "Sent to \(handle).")
    }

    // MARK: read

    private func read(_ request: AgentTabs.Request, from caller: Place) -> AgentTabs.Reply {
        let handle = request.handles.first
        guard let place = worker(handle, of: caller) else { return Self.unknownHandle(handle) }
        let lines = min(max(request.lines ?? 60, 1), 2_000)
        guard let screen = tmux(["capture-pane", "-p", "-J", "-S", "-\(lines)", "-t", "=" + place.session + ":"]) else {
            return .refused("\(handle)'s terminal has ended.")
        }
        var rows = screen.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
        while let last = rows.last, last.trimmingCharacters(in: .whitespaces).isEmpty { rows.removeLast() }
        return AgentTabs.Reply(ok: true, text: rows.suffix(lines).joined(separator: "\n"))
    }

    // MARK: wait

    /// What a worker is, for `wait`.
    enum Phase: Equatable {
        case underway
        case needsInput
        case done
        case atRest
        case exited
    }

    func phase(of place: Place?) -> Phase {
        guard let place, windows().contains(where: { $0.tabs.contains { $0 === place.tab } }) else { return .exited }
        switch place.tab.programActivity {
        case .needsYou?: return .needsInput
        case .working?: return .underway
        case .finished?, .failed?: return .done
        case .idle?: return .atRest
        case nil:
            let id = place.tab.workspaceID
            // Asked before the program's name: a shell script goes by its shell's.
            if commandRuns(place) {
                seenRunning.insert(id)
                return place.tab.isWorking ? .underway : .atRest
            }
            if openedCommandEnd(of: place) != nil { return .exited }
            let program = place.tab.paneContextByPaneID[place.paneID]?.program
            if let program, Self.shells.contains((program as NSString).lastPathComponent.trimmingCharacters(in: ["-"])) {
                // Just after `open`, the shell is its command still starting.
                if !seenRunning.contains(id), let started = startedAt[id], now() < started + startGrace { return .underway }
                return .exited
            }
            return place.tab.isWorking ? .underway : .atRest
        }
    }

    /// How the command a tab was opened with ended; nil while it runs, or where its end wasn't heard. The first to end
    /// after `open` typed it, and only if it is that command: never one a person ran there later, though the opened
    /// one's end went unheard (the VM run, 2026-12-26: a later `true` read as a pass). Where which command was typed
    /// isn't known (the app started again since), only one that was running already when it was first heard counts.
    func openedCommandEnd(of place: Place) -> TerminalEndedCommand? {
        guard let ended = place.tab.localRuntime(for: place.paneID)?.model.endedCommands else { return nil }
        guard let typed = typedCommands[place.tab.workspaceID] else {
            return ended.first.flatMap { $0.wasRunningBefore ? $0 : nil }
        }
        guard ended.count > typed.endedBefore else { return nil }
        let next = ended[typed.endedBefore]
        func trimmed(_ line: String) -> String { line.trimmingCharacters(in: .whitespacesAndNewlines) }
        return next.command.map { trimmed($0) == trimmed(typed.line) } ?? next.wasRunningBefore ? next : nil
    }

    /// What `wait` answers of a tab that got there: its words, and how it turned out where that can be told.
    func outcome(of place: Place, now: Phase) -> (words: String, result: AgentTabs.WaitResult?) {
        switch now {
        case .exited:
            guard let status = openedCommandEnd(of: place)?.status else { return ("exited, status unknown", .unknown) }
            return ("exited, status \(status)", status == 0 ? .passed : .failed)
        case .done, .atRest:
            // From the program's own record, not the tab's bar, which an error leaves once the tab is seen.
            if case .error(let detail)? = place.tab.localRuntime(for: place.paneID)?.model.programStatus.activity {
                return (detail.map { "failed: \($0)" } ?? "failed", .failed)
            }
            return (Self.word(now), nil)
        case .underway, .needsInput:
            return (Self.word(now), nil)
        }
    }

    nonisolated static let shells: Set<String> = ["zsh", "bash", "fish", "sh", "dash", "ksh", "tcsh", "nu"]

    /// Whether `now` answers `until`, given what was seen since the call: work under way at some point (`sawUnderway`),
    /// a turn that ended (`ended`; OpenCode's working then idle, which a tab in sight never shows as done).
    static func reached(_ until: AgentTabs.Until, now: Phase, start: Phase, sawUnderway: Bool, ended: Bool = false) -> Bool {
        let atRest = now == .atRest || now == .done
        switch until {
        case .needsInput: return now == .needsInput
        case .exited: return now == .exited
        // Ended, it will never be done or idle: told so, rather than waited for until time runs out.
        case .done: return (now == .done && (sawUnderway || start != .done)) || (atRest && ended) || now == .exited
        case .idle: return (atRest && (sawUnderway || ended)) || now == .exited
        case .any: return now != start || ended
        }
    }

    private func wait(_ request: AgentTabs.Request, from caller: Place) async -> AgentTabs.Reply {
        var watched: [(handle: String, place: Place, start: Phase, from: Turns, sawUnderway: Bool)] = []
        for handle in request.handles {
            guard let place = worker(handle, of: caller) else { return Self.unknownHandle(handle) }
            let start = phase(of: place)
            // Counted from the last message's Enter until a wait on this tab is answered: its turn may be over already.
            // Kept through a wait that timed out, or that another tab answered (the owner's first live run, 2026-11-28:
            // a wait on Claude Code's tab never returned, though its turn had ended), and only then.
            let from = sentAt[place.tab.workspaceID] ?? place.tab.programTurns
            let begun = place.tab.programTurns.begun > from.begun
            watched.append((handle, place, start, from, begun || start == .underway || start == .needsInput))
        }
        // Asked again after the app restarted during the wait (`AgentTabs.Request.resumed`): when the last message went
        // is forgotten, and a turn may have ended meanwhile, so a tab at rest counts as there for idle and done; the
        // reply says which it is.
        let resumed = request.resumed == true
        let until = request.until ?? .any
        let limit = request.timeout.map { Duration.milliseconds(Int($0 * 1_000)) } ?? defaultWait
        let deadline = ContinuousClock.now + limit
        while ContinuousClock.now < deadline {
            for index in watched.indices {
                let now = phase(of: watched[index].place)
                let turns = watched[index].place.tab.programTurns
                if now == .underway || now == .needsInput || turns.begun > watched[index].from.begun {
                    watched[index].sawUnderway = true
                }
                let id = watched[index].place.tab.workspaceID
                // A command over before the wait was asked is a change too, told once: other tabs may be watched.
                let endedUntold = until == .any && now == .exited && !endTold.contains(id)
                    && openedCommandEnd(of: watched[index].place) != nil
                let restedSinceRestart = resumed && (until == .done || until == .idle) && (now == .atRest || now == .done)
                if restedSinceRestart || endedUntold
                    || Self.reached(until, now: now, start: watched[index].start, sawUnderway: watched[index].sawUnderway,
                                    ended: turns.ended > watched[index].from.ended) {
                    sentAt[id] = nil
                    if now == .exited { endTold.insert(id) }
                    let outcome = outcome(of: watched[index].place, now: now)
                    var reply = AgentTabs.Reply(ok: true, text: "\(watched[index].handle): \(outcome.words)")
                    reply.result = outcome.result
                    return reply
                }
            }
            await pause(.milliseconds(500))
        }
        let states = watched.map { "\($0.handle): \(Self.word(phase(of: $0.place)))" }.joined(separator: ", ")
        var reply = AgentTabs.Reply.refused("Timed out waiting (\(states)).")
        reply.stillWaiting = states
        return reply
    }

    static func word(_ phase: Phase) -> String {
        switch phase {
        case .underway: "working"
        case .needsInput: "needs input"
        case .done: "done"
        case .atRest: "idle"
        case .exited: "exited"
        }
    }

    // MARK: close

    private func close(_ request: AgentTabs.Request, from caller: Place) -> AgentTabs.Reply {
        let handle = request.handles.first
        guard let place = worker(handle, of: caller), let handle else { return Self.unknownHandle(handle) }
        _ = tmux(["kill-session", "-t", "=" + place.session])
        sentAt[place.tab.workspaceID] = nil
        startedAt[place.tab.workspaceID] = nil
        typedCommands[place.tab.workspaceID] = nil
        seenRunning.remove(place.tab.workspaceID)
        endTold.remove(place.tab.workspaceID)
        closeTab(place.window, place.tab.workspaceID)
        return AgentTabs.Reply(ok: true, text: "Closed \(handle).")
    }

    // MARK: From the person's other devices (D124)

    /// One of the person's devices — Vision Pro, iPad, iPhone — allowing a tab of this Mac's to coordinate, or
    /// stopping it, over SSH (`TerminalCoordinationGrant`). Acted on only when signed with the key the devices share in
    /// iCloud Keychain, meant for this run of this app, made within minutes, and never seen before. A session no tab
    /// here shows is opened first, in the window it is kept in, so the window the device shows is this Mac's too (D113)
    /// and the tabs its agent opens reach the device as they open.
    ///
    /// One request at a time, in the order they came: a stop that arrives while an allow waits for its tab is done
    /// after it, never before (Codex's review, 2026-12-19). What was done is signed back (`TerminalCoordinationGrant.proof`).
    func fromDevice(_ text: String?) async -> AgentTabs.Reply {
        let previous = deviceTurn
        let arrived = now()
        let turn = Task { @MainActor [weak self] () -> AgentTabs.Reply in
            _ = await previous?.value
            guard let self else { return .refused(Self.didNotOpen) }
            return await self.answerDevice(text, arrived: arrived)
        }
        deviceTurn = turn
        return await turn.value
    }

    private var deviceTurn: Task<AgentTabs.Reply, Never>?

    /// The app started again, for a test: its nonces forgotten, as a new process's are.
    func resetNoncesForTesting() { nonces = TerminalCoordinationNonces() }

    /// How long after a device's request arrives its tab may still be changed: under the 30 s the device waits
    /// (`TerminalCoordinationAsk`), so a device that gave up never finds it done later (the second review, 2026-12-19).
    static let deviceDeadline: Duration = .seconds(25)
    static let tooLate = """
        This Mac took too long to open the terminal's tab, so it left the tab as it was. Try again.
        """

    private func answerDevice(_ text: String?, arrived: ContinuousClock.Instant) async -> AgentTabs.Reply {
        guard let key = coordinationKey() else { return .refused(Self.noDeviceKey) }
        let grant: TerminalCoordinationGrant
        switch TerminalCoordinationGrant.opened(text ?? "", key: key, app: appRun() ?? "", now: dateNow()) {
        case .success(let opened): grant = opened
        case .failure(let refusal):
            Self.logger.notice("device request refused: \(String(describing: refusal), privacy: .public)")
            return .refused(refusal.words)
        }
        guard nonces.take(grant.nonce, now: dateNow()) else {
            return .refused(TerminalCoordinationGrant.Refusal.usedAlready.words)
        }
        let done = AgentTabs.Reply(ok: true, text: grant.allow ? Self.allowedWord : Self.notAllowedWord,
                                   proof: grant.proof(with: key))
        // The session as it runs now: one made since under the same name is another terminal.
        guard sessionCreated(grant.session) == grant.created else { return .refused(Self.sessionGone) }
        let showing = places().filter { $0.session == grant.session }
        guard Set(showing.map { ObjectIdentifier($0.tab) }).count <= 1 else {
            return .refused(Self.sessionInTabs(Set(showing.map { ObjectIdentifier($0.tab) }).count))
        }
        if showing.isEmpty {
            // Not allowed anywhere here: nothing to stop.
            guard grant.allow else { return done }
            guard await openForDevice(grant.session, created: grant.created) != nil else {
                return .refused(Self.didNotOpen)
            }
        }
        // All of it again as it is now: the wait for a tab let the person, and tmux, change things.
        guard isEnabled() else { return .refused(Self.off) }
        guard sessionCreated(grant.session) == grant.created else { return .refused(Self.sessionGone) }
        let showingNow = places().filter { $0.session == grant.session }
        let tabs = Set(showingNow.map { ObjectIdentifier($0.tab) })
        guard tabs.count == 1, let place = showingNow.first else {
            return .refused(tabs.isEmpty ? Self.didNotOpen : Self.sessionInTabs(tabs.count))
        }
        guard !place.tab.agentRole.isWorker else { return .refused(Self.workerFromDevice) }
        guard place.tab.canCoordinate else { return .refused(Self.notLocalFromDevice) }
        guard now() - arrived <= Self.deviceDeadline else { return .refused(Self.tooLate) }
        var role = place.tab.agentRole
        role.allowsCoordination = grant.allow
        setRole(place.window, role, place.tab.workspaceID)
        if grant.allow { refreshAgentTools() }
        Self.logger.notice("""
            coordination \(grant.allow ? "allowed" : "stopped", privacy: .public) for \(grant.session, privacy: .public), \
            asked from a \(grant.device, privacy: .public)
            """)
        return done
    }

    static let allowedWord = "allowed"
    static let notAllowedWord = "not allowed"
    static let noDeviceKey = """
        This Mac has no key for requests from your other devices yet. Turn agent tabs off and on again in Glass Power \
        Tools' Settings, under Agents, then try again.
        """
    static let sessionGone = "That terminal's tmux session isn't running on this Mac any more."
    static let didNotOpen = """
        This Mac couldn't open a tab for that terminal. Open it on the Mac from Active, then allow it there or try again.
        """
    static let workerFromDevice = "That tab was opened by another tab's agent, so it can't open or drive tabs (one level only)."
    static let notLocalFromDevice = "That tab on this Mac holds a terminal on another machine, so it can't coordinate."

    /// When tmux made `session`; nil when it isn't running.
    func sessionCreated(_ session: String) -> Int? {
        tmux(["display", "-p", "-t", "=" + session + ":", "#{session_created}"])
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    /// A tab here for `session`, opened as Active opens one: into the window here that is the one it is kept in, else
    /// a new window, which following then makes that window (D113). The tab once it shows the session.
    func openForDevice(_ session: String, created: Int) async -> Place? {
        let kept = tmux(["display", "-p", "-t", "=" + session + ":", "#{\(TerminalTmux.windowOption)}"])
            .flatMap { TerminalTmux.WindowPlace(optionValue: $0)?.windowID }
        let into = kept.flatMap { kept in
            windows().first { ($0.windowID == kept || sharedWindow($0.windowID) == kept) && $0.canAddTab }?.windowID
        }
        openSessions([TerminalTmuxTarget(serverID: nil, name: session, created: created)], into)
        let deadline = now() + openWait
        while true {
            if let place = places().first(where: { $0.session == session }) { return place }
            guard now() < deadline else { return nil }
            await pause(.milliseconds(100))
        }
    }

    /// Each tab's Allow Coordination, written on its tmux session for the person's other devices to show
    /// (`TerminalTmux.coordinationOption`). What it says is never read here: only the tab's own role allows.
    func recordCoordination(of tab: MacWorkspaceController) {
        for session in tab.tmuxSessionNames {
            if tab.agentRole.allowsCoordination {
                _ = tmux(["set-option", "-t", "=" + session + ":", TerminalTmux.coordinationOption, "1"])
            } else {
                _ = tmux(["set-option", "-u", "-t", "=" + session + ":", TerminalTmux.coordinationOption])
            }
        }
    }

    /// Every tab's, written again once the windows are back.
    func recordCoordination() {
        for window in windows() {
            for tab in window.tabs where tab.canCoordinate { recordCoordination(of: tab) }
        }
    }
}

// MARK: - The socket

/// Where `glass` reaches the app: a Unix socket in the app's folder, the folder only the person may open, the socket
/// theirs alone, and every connection checked to be theirs. One request a connection, one reply.
nonisolated final class MacAgentTabsServer: @unchecked Sendable {
    static let shared = MacAgentTabsServer()
    private let queue = DispatchQueue(label: "com.glasspowertools.agent-tabs")
    private var listener: Int32 = -1
    private var source: DispatchSourceRead?
    private let lock = NSLock()
    /// What answers a request from a process: the tabs' coordinator. Tests give their own.
    private let answer: @MainActor (AgentTabs.Request, pid_t) async -> AgentTabs.Reply

    let folder: URL

    init(folder: URL = AgentTabs.folder(),
         answer: @escaping @MainActor (AgentTabs.Request, pid_t) async -> AgentTabs.Reply = { request, pid in
             await MacAgentTabs.shared.reply(to: request, from: pid)
         }) {
        self.folder = folder
        self.answer = answer
    }
    var socketPath: String { folder.appendingPathComponent("control.sock").path }
    var binFolder: URL { folder.appendingPathComponent("bin", isDirectory: true) }

    /// Listening while agent tabs are on in Settings, closed while off.
    @MainActor func follow(enabled: Bool) {
        if enabled { _ = start() } else { stop() }
    }

    @discardableResult
    func start() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard listener < 0 else { return true }
        let manager = FileManager.default
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        chmod(folder.path, 0o700)
        installCommand()
        // The key the person's other devices sign their requests with (D124), made here once, for iCloud Keychain to
        // bring them. Not in a test's server, whose folder is its own.
        if folder == AgentTabs.folder() {
            let keyHere = TerminalCoordinationKey.live.keyMadeIfAbsent() != nil
            MacAgentTabs.logger.notice("The key for other devices' requests: \(keyHere ? "here" : "not here", privacy: .public)")
        }
        unlink(socketPath)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(socketPath.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { Darwin.close(fd); return false }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, chmod(socketPath, 0o600) == 0, listen(fd, 16) == 0 else {
            MacAgentTabs.logger.error("glass: couldn't listen (\(errno, privacy: .public))")
            Darwin.close(fd)
            return false
        }
        listener = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.accept() }
        source.setCancelHandler { Darwin.close(fd) }
        source.resume()
        self.source = source
        MacAgentTabs.logger.info("glass: listening")
        return true
    }

    func stop() {
        lock.lock(); defer { lock.unlock() }
        guard listener >= 0 else { return }
        source?.cancel()
        source = nil
        listener = -1
        unlink(socketPath)
    }

    /// The Terminal Host helper in this app, which answers to `glass` when run by that name.
    static var helperExecutable: URL? {
        Bundle(url: Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/\(MacTmuxHostCopy.helperName)"))?
            .executableURL
    }

    /// The command's full path, for a tab that began without it on its PATH: `bin/glass` in the app's folder.
    static var commandPath: String {
        AgentTabs.folder().appendingPathComponent("bin/\(AgentTabs.commandName)").path
    }

    /// `bin/glass`, linked to the Terminal Host helper in this app, which answers to that name.
    func installCommand() {
        guard let executable = Self.helperExecutable else { return }
        let manager = FileManager.default
        try? manager.createDirectory(at: binFolder, withIntermediateDirectories: true)
        let link = binFolder.appendingPathComponent(AgentTabs.commandName)
        if (try? manager.destinationOfSymbolicLink(atPath: link.path)) == executable.path { return }
        try? manager.removeItem(at: link)
        try? manager.createSymbolicLink(at: link, withDestinationURL: executable)
    }

    private func accept() {
        let client = Darwin.accept(listener, nil, nil)
        guard client >= 0 else { return }
        // Only the person's own processes.
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(client, &uid, &gid) == 0, uid == getuid() else { Darwin.close(client); return }
        var pid: pid_t = 0
        var length = socklen_t(MemoryLayout<pid_t>.size)
        guard getsockopt(client, SOL_LOCAL, LOCAL_PEERPID, &pid, &length) == 0 else { Darwin.close(client); return }
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var nosigpipe: Int32 = 1
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &nosigpipe, socklen_t(MemoryLayout<Int32>.size))
        let request = Self.readRequest(client)
        let answer = self.answer
        Task { @MainActor [queue] in
            let reply = if let request {
                await answer(request, pid)
            } else {
                AgentTabs.Reply.refused("glass: the request couldn't be read")
            }
            queue.async {
                if var data = try? JSONEncoder().encode(reply) {
                    data.append(UInt8(ascii: "\n"))
                    _ = AgentTabs.writeAll(client, data)
                }
                Darwin.close(client)
            }
        }
    }

    /// One request: a JSON line, or all that comes before the caller stops writing.
    static func readRequest(_ fd: Int32) -> AgentTabs.Request? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while data.count <= AgentTabs.maximumMessage {
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count < 0, errno == EINTR { continue }
            if count <= 0 { break }
            data.append(buffer, count: count)
            if buffer[..<count].contains(UInt8(ascii: "\n")) { break }
        }
        guard data.count <= AgentTabs.maximumMessage else { return nil }
        return try? JSONDecoder().decode(AgentTabs.Request.self, from: data)
    }
}
#endif
