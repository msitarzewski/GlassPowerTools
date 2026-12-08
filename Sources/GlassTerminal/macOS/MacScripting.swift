//
//  MacScripting.swift
//  Glass Power Tools — GlassTerminal (macOS)
//
//  AppleScript (2026-12-03). The owner, showing an agent's script that drove a Terminal tab: "Can we take AppleScript
//  instructions?" Asked which tabs a script may type into, his pick of three: "Every tab, like Terminal". So the
//  dictionary (`Platforms/macOS/GlassPowerTools.sdef`) is Terminal's, and a script written for Terminal runs here
//  with the application's name changed: windows and their tabs, a window's `selected tab`, a tab's `custom title`,
//  `contents`, `history`, `busy`, `processes`, `tty`, `number of rows` and `number of columns`, `selected`, `do script`
//  and `do script in new tab`. A script reaches every terminal tab, this Mac's and SSH ones, as one for Terminal
//  reaches every Terminal tab; macOS asks the person, once for each app, before it lets that app control this one.
//  What a script types goes in as typed input followed by Return, as Terminal's `do script` does, and each one is
//  logged with the app that sent it.
//  The windows are the terminal windows, front to back. A tab's terminal is its focused pane's. Glass's own additions:
//  a tab's `name`, the title its tab shows, and its `id`, which stays with it as it moves between windows; the
//  application's `tabs` are every tab, so `tab id "…"` finds one wherever it is.
//

#if os(macOS)
import AppKit
import os
import GlassShell
import GlassTerminalEmulator
import SwiftUI

@MainActor
final class MacScripting {
    static let shared = MacScripting()
    nonisolated static let logger = Logger(subsystem: "com.glasspowertools", category: "AppleScript")

    /// A terminal window and the controller it shows.
    struct Shown {
        let controller: MacWorkspaceWindowController
        let window: NSWindow?
    }

    // What it works through; tests replace them.
    /// The terminal windows, front to back.
    var windows: () -> [Shown] = { MacScripting.terminalWindowsFrontToBack() }
    var tmux: (_ arguments: [String]) -> String? = { arguments in
        MacLocalTmux.server.executablePath().flatMap { MacLocalTmux.run($0, ["-u"] + arguments) }
    }
    /// The process group in the foreground of the terminal a shell runs on.
    var foregroundGroup: (_ shell: pid_t) -> pid_t? = { TerminalProcessTable.foregroundGroup(ofShell: $0) }
    var terminalDevice: (pid_t) -> String? = { TerminalProcessTable.terminalDevice(of: $0) }
    var processNames: (_ terminal: String) -> [String] = { TerminalProcessTable.processNames(onTerminal: $0) }
    var servers: () -> [ServerConfiguration] = { GlassTerminalRuntime.current?.sessionManager.serverManager.servers ?? [] }
    /// A new terminal window for the request, as New Window opens one, from outside any window.
    var openWindow: (MacWorkspaceLaunchRequest) -> Void = { request in
        GlassWindowOpener.shared.perform { $0(id: "workspace", value: request) }
    }
    /// A tab added to a window as "+" adds one; false when the window can't take it.
    var addTab: (_ windowID: UUID, MacWorkspaceTabRequest) -> Bool = { windowID, request in
        MacWorkspacePreviewRegistry.shared.tabAdder(windowID: windowID)?.add(request) ?? false
    }
    /// Closes tabs as Close Tab does: a terminal in tmux detaches and keeps running, and the window closes with its
    /// last tab.
    var closeTabs: (_ windowID: UUID, Set<UUID>) -> Bool = { windowID, ids in
        guard let following = MacWorkspacePreviewRegistry.shared.following(windowID: windowID) else { return false }
        following.close(ids)
        return true
    }
    var issueTicket: (String) -> UUID? = { MacStartupCommandBroker.shared.issue(command: $0) }
    var pause: (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    /// How long a new window may take to open before `do script` answers without its tab.
    var openWait: Duration = .seconds(15)
    var now: () -> ContinuousClock.Instant = { ContinuousClock.now }

    /// Who sent the Apple event being handled, for the log.
    var sender: () -> String = { MacScripting.currentSender() }

    // MARK: The windows

    /// The terminal windows on screen or in the orb dock, in the app's window order, front to back; the others after,
    /// oldest first.
    static func terminalWindowsFrontToBack() -> [Shown] {
        var order: [ObjectIdentifier: Int] = [:]
        for (index, window) in NSApp.orderedWindows.enumerated() where order[ObjectIdentifier(window)] == nil {
            order[ObjectIdentifier(window)] = index
        }
        return MacWorkspacePreviewRegistry.shared.shownWindows.enumerated()
            .sorted { first, second in
                (order[ObjectIdentifier(first.element.window)] ?? .max, first.offset)
                    < (order[ObjectIdentifier(second.element.window)] ?? .max, second.offset)
            }
            .map { Shown(controller: $0.element.controller, window: $0.element.window) }
    }

    /// The window holding a tab now: tabs move between windows.
    func window(holding tab: MacWorkspaceController) -> Shown? {
        windows().first { $0.controller.tabs.contains { $0 === tab } }
    }

    func tab(id: UUID) -> MacWorkspaceController? {
        for shown in windows() {
            if let tab = shown.controller.tabs.first(where: { $0.workspaceID == id }) { return tab }
        }
        return nil
    }

    // MARK: A tab's terminal

    /// A tab's terminal: its focused pane's, as it runs now.
    enum Terminal {
        /// This Mac's, kept in tmux; with its runtime while this window runs one for it.
        case tmux(session: String, runtime: SwiftTermLocalProcessRuntime?)
        case local(SwiftTermLocalProcessRuntime)
        case ssh(TerminalSession)
        /// Still opening, or gone.
        case none
    }

    func terminal(of tab: MacWorkspaceController) -> Terminal {
        guard let pane = tab.focusedPaneID else { return .none }
        if let session = tab.session(for: pane) { return .ssh(session) }
        // Read, never made: `localRuntime(for:)` would start one.
        let runtime = tab.localRuntimesByPaneID[pane]
        if let session = tab.localTmuxSession(for: pane) { return .tmux(session: session, runtime: runtime) }
        return runtime.map(Terminal.local) ?? .none
    }

    /// What tmux says of a session's pane.
    struct Pane: Equatable {
        var process: pid_t
        var terminal: String
        var columns: Int
        var rows: Int
    }

    func pane(_ session: String) -> Pane? {
        let fields = (tmux(["display", "-p", "-t", "=" + session + ":",
                            "#{pane_pid}\t#{pane_tty}\t#{pane_width}\t#{pane_height}"]) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard fields.count == 4, let process = pid_t(fields[0]), process > 0,
              let columns = Int(fields[2]), let rows = Int(fields[3]) else { return nil }
        return Pane(process: process, terminal: fields[1], columns: columns, rows: rows)
    }

    func name(of tab: MacWorkspaceController) -> String {
        tab.windowIdentity(servers: servers()).title
    }

    func contents(of tab: MacWorkspaceController) -> String {
        switch terminal(of: tab) {
        case .tmux(let session, let runtime):
            if let screen = tmux(["capture-pane", "-p", "-J", "-t", "=" + session + ":"]) {
                return Self.text(screen.components(separatedBy: "\n"))
            }
            return Self.text(runtime?.model.screenLines() ?? [])
        case .local(let runtime): return Self.text(runtime.model.screenLines())
        case .ssh(let session): return Self.text(session.terminalHostModel.screenLines())
        case .none: return ""
        }
    }

    /// Everything the terminal keeps: tmux's whole history for a terminal in tmux, which is longer than what this
    /// window has seen of it.
    func history(of tab: MacWorkspaceController) -> String {
        switch terminal(of: tab) {
        case .tmux(let session, let runtime):
            if let all = tmux(["capture-pane", "-p", "-J", "-S", "-", "-E", "-", "-t", "=" + session + ":"]) {
                return Self.text(all.components(separatedBy: "\n"))
            }
            return Self.text(runtime?.model.historyLines() ?? [])
        case .local(let runtime): return Self.text(runtime.model.historyLines())
        case .ssh(let session): return Self.text(session.terminalHostModel.historyLines())
        case .none: return ""
        }
    }

    /// Rows as a script gets them: each ending in a newline, without the spaces after its text, and the blank rows
    /// below the last one with text left out.
    nonisolated static func text(_ rows: [String]) -> String {
        var rows = rows.map { row in String(row[..<(row.lastIndex { !$0.isWhitespace }.map(row.index(after:)) ?? row.startIndex)]) }
        while rows.last?.isEmpty == true { rows.removeLast() }
        return rows.map { $0 + "\n" }.joined()
    }

    /// Whether a program other than the shell has the terminal: Terminal's `busy`. For an SSH tab, what tmux on the
    /// machine says runs there; not busy where nothing says.
    func isBusy(_ tab: MacWorkspaceController) -> Bool {
        switch terminal(of: tab) {
        case .tmux(let session, _):
            guard let shell = pane(session)?.process else { return false }
            return foregroundGroup(shell).map { $0 != shell } ?? false
        case .local(let runtime):
            guard let shell = runtime.shellProcess else { return false }
            return foregroundGroup(shell).map { $0 != shell } ?? false
        case .ssh:
            return remoteProgram(of: tab).map { !Self.isShell($0) } ?? false
        case .none:
            return false
        }
    }

    /// The processes on the tab's terminal, oldest first. For an SSH tab, the program tmux on the machine says runs
    /// there, when it says.
    func processes(of tab: MacWorkspaceController) -> [String] {
        if case .ssh = terminal(of: tab) { return remoteProgram(of: tab).map { [$0] } ?? [] }
        return terminalPath(of: tab).map(processNames) ?? []
    }

    /// The tab's terminal device on this Mac; nil for an SSH tab, whose terminal is on its machine.
    func terminalPath(of tab: MacWorkspaceController) -> String? {
        switch terminal(of: tab) {
        case .tmux(let session, _): return pane(session).map(\.terminal).flatMap { $0.isEmpty ? nil : $0 }
        case .local(let runtime): return runtime.shellProcess.flatMap(terminalDevice)
        case .ssh, .none: return nil
        }
    }

    func grid(of tab: MacWorkspaceController) -> (columns: Int, rows: Int)? {
        switch terminal(of: tab) {
        case .tmux(let session, let runtime):
            if let pane = pane(session) { return (pane.columns, pane.rows) }
            return runtime?.model.grid
        case .local(let runtime): return runtime.model.grid
        case .ssh(let session): return session.terminalHostModel.grid
        case .none: return nil
        }
    }

    private func remoteProgram(of tab: MacWorkspaceController) -> String? {
        tab.focusedPaneID.flatMap { tab.paneContextByPaneID[$0]?.program }.flatMap { $0.isEmpty ? nil : $0 }
    }

    nonisolated static func isShell(_ program: String) -> Bool {
        MacAgentTabs.shells.contains((program as NSString).lastPathComponent.trimmingCharacters(in: ["-"]))
    }

    // MARK: Typing

    /// Types `text` and Return into the tab's terminal, as Terminal's `do script` does: what a person typing would
    /// send, wherever the program is. Nil when it went, else why not, in words that say what to do.
    func type(_ text: String, into tab: MacWorkspaceController) -> String? {
        let title = name(of: tab)
        guard !text.isEmpty else { return nil }
        if let refusal = Self.refusal(typing: text) { return refusal }
        let typed: Bool
        switch terminal(of: tab) {
        case .tmux(let session, let runtime):
            // Through the tab's own tmux client, so the window follows whoever types (`claimTmuxWindow`); straight to
            // the session where this window runs none for it.
            if runtime?.processState.sendCommand(text) == true {
                typed = true
            } else {
                typed = tmux(["send-keys", "-t", "=" + session + ":", "-l", "--", text]) != nil
                    && tmux(["send-keys", "-t", "=" + session + ":", "Enter"]) != nil
            }
        case .local(let runtime):
            typed = runtime.processState.sendCommand(text)
        case .ssh(let session):
            guard session.state == .connected else {
                return "The tab \u{2018}\(title)\u{2019} isn't connected to its machine. Connect it, then try again."
            }
            session.sendCommand(text)
            typed = true
        case .none:
            return "The tab \u{2018}\(title)\u{2019} has no terminal running yet. Try again in a moment."
        }
        guard typed else { return "The terminal in the tab \u{2018}\(title)\u{2019} has ended." }
        Self.logger.notice("""
            do script from \(self.sender(), privacy: .public): \(text.count) characters and Return typed into \
            \u{2018}\(title, privacy: .public)\u{2019}
            """)
        return nil
    }

    /// Why `text` can't be typed into a terminal; nil when it can.
    nonisolated static func refusal(typing text: String) -> String? {
        if text.utf8.contains(0) { return "The text holds a NUL character, which a terminal can't take." }
        if text.utf8.count > SwiftTermPastePolicy.maximumPayloadBytes {
            return "The text is longer than \(SwiftTermPastePolicy.maximumPayloadBytes / 1_024) KB. Send it in parts."
        }
        return nil
    }

    // MARK: New tabs

    enum Opened {
        case tab(MacWorkspaceController)
        case refused(String)
    }

    /// Why a new tab can't start with `command`; nil when it can. A new tab is started with its command, as a
    /// `.command` file is (`TerminalStartupCommandTicket`): one line, at most 4 KB.
    static func refusal(starting command: String) -> String? {
        if command.contains(where: \.isNewline) {
            return "A new tab starts with one line. Open it with the first, then type the rest with do script … in it."
        }
        if command.utf8.contains(0) { return "The command holds a NUL character, which a terminal can't take." }
        if command.utf8.count > TerminalStartupCommandTicket.maximumCommandBytes {
            return "A new tab starts with at most \(TerminalStartupCommandTicket.maximumCommandBytes / 1_024) KB. Open it with less, then type the rest with do script … in it."
        }
        return nil
    }

    /// A new tab of this Mac's, running `command` once its shell is ready: in the window `windowID` names, else in a
    /// new window. The tab once it's there. `sender` is who asked, read while their Apple event was being handled.
    func openTab(running command: String?, in windowID: UUID?, from sender: String? = nil) async -> Opened {
        let line = command.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        var ticket: UUID?
        if let line {
            if let refusal = Self.refusal(starting: line) { return .refused(refusal) }
            guard let issued = issueTicket(line) else {
                return .refused("The command couldn't be handed to a new tab. Open the tab, then type it with do script … in it.")
            }
            ticket = issued
        }
        let id = UUID()
        let intent = MacLocalTerminalStart.intent(in: nil)
        if let windowID {
            guard addTab(windowID, MacWorkspaceTabRequest(workspaceID: id, initialPaneIntent: intent,
                                                          startupTicketID: ticket)) else {
                return .refused("That window holds as many tabs as it can. Close one, or open the tab in another window.")
            }
        } else {
            openWindow(MacWorkspaceLaunchRequest(workspaceID: id, initialPaneIntent: intent, startupTicketID: ticket))
        }
        let deadline = now() + openWait
        while true {
            if let tab = tab(id: id) {
                Self.logger.notice("""
                    do script from \(sender ?? self.sender(), privacy: .public): a new tab\(line == nil ? "" : " running a command", privacy: .public)
                    """)
                return .tab(tab)
            }
            guard now() < deadline else { break }
            await pause(.milliseconds(50))
        }
        return .refused("The new window didn't open. Open one, then try again.")
    }

    // MARK: Closing

    /// Closes the tab as Close Tab does; nil when it closed, else why not. Never one whose closing would stop what
    /// runs in it — a terminal not kept in tmux, a pane still opening — which Close Tab would ask about first.
    func close(_ tab: MacWorkspaceController) -> String? {
        let title = name(of: tab)
        guard let shown = window(holding: tab) else { return "The tab \u{2018}\(title)\u{2019} is no longer open." }
        guard !tab.closeStopsWork else {
            return "Closing the tab \u{2018}\(title)\u{2019} would stop what runs in it. Close it in its window, which asks first."
        }
        guard closeTabs(shown.controller.windowID, [tab.workspaceID]) else {
            return "The tab \u{2018}\(title)\u{2019} couldn't be closed. Close it in its window."
        }
        Self.logger.notice("close from \(self.sender(), privacy: .public): \u{2018}\(title, privacy: .public)\u{2019}")
        return nil
    }

    // MARK: The commands

    /// `do script`: into a tab, or a window's selected tab; with neither, a new window, as Terminal's does.
    func doScript(_ command: NSScriptCommand) -> Any? {
        let text = (command.directParameter as? String) ?? ""
        let target = command.evaluatedArguments?["Target"]
        let tab: MacWorkspaceController?
        switch target {
        case let scripted as GlassScriptTab:
            tab = scripted.tab
        case let scripted as GlassScriptWindow:
            tab = scripted.controller.selectedTab
        default:
            return open(command, running: text, in: nil)
        }
        guard let tab, window(holding: tab) != nil else { return Self.fail(command, "That tab is no longer open.") }
        if let refusal = type(text, into: tab) { return Self.fail(command, refusal) }
        return reply(tab)
    }

    /// `do script in new tab`: in the window of the tab or window given, else the terminal window in front, else a
    /// new window.
    func doScriptInNewTab(_ command: NSScriptCommand) -> Any? {
        let text = (command.directParameter as? String) ?? ""
        let windowID: UUID?
        switch command.evaluatedArguments?["NewTabTarget"] {
        case let scripted as GlassScriptTab:
            guard let shown = window(holding: scripted.tab) else { return Self.fail(command, "That tab is no longer open.") }
            windowID = shown.controller.windowID
        case let scripted as GlassScriptWindow:
            windowID = scripted.controller.windowID
        default:
            windowID = windows().first?.controller.windowID
        }
        return open(command, running: text, in: windowID)
    }

    /// Opens the tab while the script waits, and answers with it.
    private func open(_ command: NSScriptCommand, running text: String, in windowID: UUID?) -> Any? {
        // Read now: once the command is suspended, its Apple event is no longer the one being handled.
        let from = sender()
        command.suspendExecution()
        Task { @MainActor in
            command.resumeExecution(withResult: answer(await openTab(running: text, in: windowID, from: from), to: command))
        }
        return nil
    }

    /// What a command that opened a tab answers: the tab, or why not.
    func answer(_ opened: Opened, to command: NSScriptCommand) -> Any? {
        switch opened {
        case .tab(let tab): return reply(tab)
        case .refused(let refusal): return Self.fail(command, refusal)
        }
    }

    /// A command's answer: the tab itself. AppKit asks the result for its `objectSpecifier` to make the reply; a
    /// specifier has none, so returning one raised an exception there (the macOS VM, 2026-12-03), which inside the Task
    /// that resumes a command ended the app.
    func reply(_ tab: MacWorkspaceController) -> GlassScriptTab {
        GlassScriptTab(tab, scripting: self)
    }

    static func fail(_ command: NSScriptCommand, _ message: String) -> Any? {
        // errAEEventFailed: AppleScript shows the message.
        command.scriptErrorNumber = -10_000
        command.scriptErrorString = message
        return nil
    }

    /// The app that sent the Apple event being handled, by name; else its process; else "a script".
    static func currentSender() -> String {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              let pid = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value, pid > 0 else {
            return "a script"
        }
        if let app = NSRunningApplication(processIdentifier: pid), let name = app.localizedName { return name }
        return TerminalProcessTable.arguments(of: pid)?.first.map { ($0 as NSString).lastPathComponent } ?? "process \(pid)"
    }
}

// MARK: - What AppleScript sees

/// A terminal window, as AppleScript has it: Terminal's `window`.
@objc(GlassScriptWindow)
final class GlassScriptWindow: NSObject {
    let controller: MacWorkspaceWindowController
    weak var window: NSWindow?
    /// Its window's number, as the window server gives it: its `id`.
    nonisolated let number: Int

    let scripting: MacScripting

    init(_ shown: MacScripting.Shown, scripting: MacScripting = .shared) {
        controller = shown.controller
        window = shown.window
        number = shown.window?.windowNumber ?? 0
        self.scripting = scripting
    }

    @objc var uniqueID: Int { number }
    @objc var name: String { window?.title ?? "" }

    /// Its place among the terminal windows, front to back, from 1. Set to 1, it comes to the front.
    @objc var scriptIndex: Int {
        (scripting.windows().firstIndex { $0.controller === controller } ?? 0) + 1
    }

    @objc func setScriptIndex(_ value: Any?) {
        guard let index = (value as? NSNumber)?.intValue, let window else { return }
        let others = scripting.windows().filter { $0.controller !== controller }
        if index <= 1 || others.isEmpty {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.orderFront(nil)
        } else if let behind = others[min(index - 2, others.count - 1)].window {
            window.order(.below, relativeTo: behind.windowNumber)
        }
    }

    /// Left, top, right and bottom, in points from the top left corner of the main screen, as AppleScript has bounds.
    @objc var scriptBounds: [NSNumber] {
        guard let window, let screen = NSScreen.screens.first else { return [] }
        return Self.bounds(of: window.frame, screenTop: screen.frame.maxY).map { NSNumber(value: $0) }
    }

    @objc func setScriptBounds(_ value: Any?) {
        guard let window, let screen = NSScreen.screens.first,
              let numbers = value as? [NSNumber], numbers.count == 4,
              let frame = Self.frame(of: numbers.map(\.doubleValue), screenTop: screen.frame.maxY) else { return }
        window.setFrame(frame, display: true)
    }

    nonisolated static func bounds(of frame: NSRect, screenTop: CGFloat) -> [Int] {
        [Int(frame.minX.rounded()), Int((screenTop - frame.maxY).rounded()),
         Int(frame.maxX.rounded()), Int((screenTop - frame.minY).rounded())]
    }

    nonisolated static func frame(of bounds: [Double], screenTop: CGFloat) -> NSRect? {
        guard bounds.count == 4, bounds[2] > bounds[0], bounds[3] > bounds[1] else { return nil }
        return NSRect(x: bounds[0], y: screenTop - bounds[3], width: bounds[2] - bounds[0], height: bounds[3] - bounds[1])
    }

    @objc var scriptVisible: Bool { window?.isVisible ?? false }

    @objc var scriptMiniaturized: Bool { window?.isMiniaturized ?? false }

    @objc func setScriptMiniaturized(_ value: Any?) {
        guard let miniaturize = (value as? NSNumber)?.boolValue, let window else { return }
        if miniaturize, !window.isMiniaturized { window.miniaturize(nil) }
        if !miniaturize, window.isMiniaturized { window.deminiaturize(nil) }
    }

    /// Whether it is the terminal window in front. Set, it comes to the front.
    @objc var scriptFrontmost: Bool { scripting.windows().first?.controller === controller }

    @objc func setScriptFrontmost(_ value: Any?) {
        guard (value as? NSNumber)?.boolValue == true else { return }
        setScriptIndex(NSNumber(value: 1))
    }

    @objc var scriptTabs: [GlassScriptTab] { controller.tabs.map { GlassScriptTab($0, scripting: scripting) } }

    @objc(valueInScriptTabsWithUniqueID:)
    func valueInScriptTabs(withUniqueID id: Any) -> GlassScriptTab? {
        scriptTabs.first { $0.uniqueID == id as? String }
    }

    @objc var scriptSelectedTab: GlassScriptTab? { GlassScriptTab(controller.selectedTab, scripting: scripting) }

    /// One of its own tabs: `select` takes no other.
    @objc func setScriptSelectedTab(_ value: Any?) {
        guard let tab = (value as? GlassScriptTab)?.tab else { return }
        controller.select(tab.workspaceID)
    }

    @objc func handleCloseScriptCommand(_ command: NSCloseCommand) -> Any? {
        window?.performClose(nil)
        return nil
    }

    nonisolated override var objectSpecifier: NSScriptObjectSpecifier? {
        guard let application = NSScriptClassDescription(for: NSApplication.self) else { return nil }
        return NSUniqueIDSpecifier(containerClassDescription: application, containerSpecifier: nil,
                                   key: "glassScriptWindows", uniqueID: NSNumber(value: number))
    }
}

/// A terminal tab, as AppleScript has it: Terminal's `tab`, with Glass's `name` and `id`.
@objc(GlassScriptTab)
final class GlassScriptTab: NSObject {
    let tab: MacWorkspaceController
    /// The tab's own id, which stays with it as it moves between windows: its `id`.
    nonisolated let identifier: String

    let scripting: MacScripting

    init(_ tab: MacWorkspaceController, scripting: MacScripting = .shared) {
        self.tab = tab
        identifier = tab.workspaceID.uuidString
        self.scripting = scripting
    }

    @objc var uniqueID: String { identifier }
    @objc var name: String { scripting.name(of: tab) }

    /// The title the tab shows, which is the name given it when it has one: what a script matching a tab by its title
    /// means.
    @objc var scriptCustomTitle: String { scripting.name(of: tab) }

    /// A name given, as Rename Tab gives one; a blank one returns the tab to the title it chooses itself.
    @objc func setScriptCustomTitle(_ value: Any?) {
        guard let title = value as? String, let shown = scripting.window(holding: tab) else { return }
        shown.controller.renameTab(tab.workspaceID, to: title)
    }

    @objc var scriptContents: String { scripting.contents(of: tab) }
    @objc var scriptHistory: String { scripting.history(of: tab) }
    @objc var scriptBusy: Bool { scripting.isBusy(tab) }
    @objc var scriptProcesses: [String] { scripting.processes(of: tab) }
    @objc var scriptTTY: String? { scripting.terminalPath(of: tab) }
    @objc var scriptNumberOfRows: Int { scripting.grid(of: tab)?.rows ?? 0 }
    @objc var scriptNumberOfColumns: Int { scripting.grid(of: tab)?.columns ?? 0 }

    /// Whether its window shows it. Set, its window shows it.
    @objc var scriptSelected: Bool { scripting.window(holding: tab)?.controller.selectedTabID == tab.workspaceID }

    @objc func setScriptSelected(_ value: Any?) {
        guard (value as? NSNumber)?.boolValue == true, let shown = scripting.window(holding: tab) else { return }
        shown.controller.select(tab.workspaceID)
    }

    @objc func handleCloseScriptCommand(_ command: NSCloseCommand) -> Any? {
        if let refusal = scripting.close(tab) { return MacScripting.fail(command, refusal) }
        return nil
    }

    nonisolated override var objectSpecifier: NSScriptObjectSpecifier? {
        guard let application = NSScriptClassDescription(for: NSApplication.self) else { return nil }
        return NSUniqueIDSpecifier(containerClassDescription: application, containerSpecifier: nil,
                                   key: "glassScriptTabs", uniqueID: identifier)
    }
}

/// The application's windows and tabs, for AppleScript: the terminal windows, front to back, and every tab of them.
extension NSApplication {
    @objc var glassScriptWindows: [GlassScriptWindow] { MacScripting.shared.windows().map { GlassScriptWindow($0) } }

    @objc var glassScriptTabs: [GlassScriptTab] { glassScriptWindows.flatMap(\.scriptTabs) }

    @objc(valueInGlassScriptWindowsWithUniqueID:)
    func valueInGlassScriptWindows(withUniqueID id: Any) -> GlassScriptWindow? {
        guard let number = (id as? NSNumber)?.intValue else { return nil }
        return glassScriptWindows.first { $0.uniqueID == number }
    }

    @objc(valueInGlassScriptTabsWithUniqueID:)
    func valueInGlassScriptTabs(withUniqueID id: Any) -> GlassScriptTab? {
        guard let id = (id as? String).flatMap(UUID.init(uuidString:)), let tab = MacScripting.shared.tab(id: id) else {
            return nil
        }
        return GlassScriptTab(tab)
    }
}

/// `do script`: Terminal's.
@objc(GlassDoScriptCommand)
nonisolated final class GlassDoScriptCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        nonisolated(unsafe) let command: NSScriptCommand = self
        let result = MacScriptingResult()
        MainActor.assumeIsolated { result.value = MacScripting.shared.doScript(command) }
        return result.value
    }
}

/// `do script in new tab`: Terminal's.
@objc(GlassDoScriptInNewTabCommand)
nonisolated final class GlassDoScriptInNewTabCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        nonisolated(unsafe) let command: NSScriptCommand = self
        let result = MacScriptingResult()
        MainActor.assumeIsolated { result.value = MacScripting.shared.doScriptInNewTab(command) }
        return result.value
    }
}

/// A command's answer, carried out of the main actor's closure: Apple events are handled on the main thread.
nonisolated final class MacScriptingResult: @unchecked Sendable {
    var value: Any?
}
#endif
