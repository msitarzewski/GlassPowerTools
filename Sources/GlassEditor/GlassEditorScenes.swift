//
//  GlassEditorScenes.swift
//  Glass Power Tools — GlassEditor
//
//  The editor's window, and the File menu items that belong to it.
//
//  One scene on every platform: the Mac opens a window, the iPad opens a window, the headset opens
//  a panel in space, and an iPhone gets the same scene full-screen. The workspaces live on the
//  runtime, one per window, and the runtime is what decides which window something opens in:
//  one project per window, loose files as tabs in the window in front.
//

import SwiftUI
import os
import GlassConnectionKit
#if canImport(UIKit)
import UIKit
#endif
#if os(macOS)
import AppKit
#endif
import GlassShell
import GlassLayers
import GlassEditorCore
import GlassEditorUI

/// Owns the editor for the process. One per app, created in the composition root — the same shape
/// as every other capability's runtime.
@MainActor @Observable
public final class GlassEditorRuntime {
    /// **One workspace per window**, not one per app.
    ///
    /// It was one, and a second window was a second view of the same open documents — so ⇧⌘E
    /// produced a window with the same tabs already in it (reported 2026-09-17: *"I'd expect a new
    /// empty editor"*). A window full of tabs is what a Mac editor *is*; two windows sharing one
    /// set of tabs is a panel pretending to be a window.
    ///
    /// Preferences and recents stay shared, because they are true of the editor rather than of one
    /// window: text size set in one window is set everywhere, and a file opened in one is recent in
    /// all of them.
    private var workspaces: [UUID: GlassEditorWorkspace] = [:]
    /// The window most recently in front, so a file opened from the menu bar lands where the user
    /// is rather than in whichever window happens to be first in a dictionary.
    private(set) var frontmostWorkspaceID: UUID?
    public let preferences: GlassEditorPreferences
    /// Every project this person has, on any device — the list that outlives a window, and the
    /// editor's entry point in the library. See `GlassEditorProjectLibrary`.
    public let projects: GlassEditorProjectLibrary
    public let layers: GlassLayerStore
    private let defaults: UserDefaults

    /// Unsaved text kept against a crash (`GlassEditorRecovery`, 2026-11-22).
    public let recovery: GlassEditorRecovery

    public init(layers: GlassLayerStore? = nil, defaults: UserDefaults = GlassUITestRun.settingsDefaults,
                recoveryDirectory: URL? = nil) {
        self.layers = layers ?? GlassLayerStore()
        self.defaults = defaults
        self.preferences = GlassEditorPreferences(defaults: defaults)
        self.projects = GlassEditorProjectLibrary(defaults: defaults)
        self.recovery = GlassEditorRecovery(directory: recoveryDirectory)
    }

    // MARK: Recovery (2026-11-22)

    @ObservationIgnored private var keepingUnsavedText: Task<Void, Never>?
    @ObservationIgnored private var didRecover = false
    /// Set by Quit Without Saving: nothing is kept after it. The app going inactive on its way out kept the documents
    /// again, and the next launch brought back what was let go (seen in the macOS VM, 2026-11-22).
    @ObservationIgnored private var lettingGo = false

    /// Keeps unsaved text every two seconds while the app runs: one write per document whose text moved on.
    public func startKeepingUnsavedText() {
        guard keepingUnsavedText == nil else { return }
        keepingUnsavedText = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                self?.keepUnsavedTextNow()
            }
        }
    }

    /// Keeps it now: the app is going to the background, where the system may end it without a word.
    public func keepUnsavedTextNow() {
        guard !lettingGo else { return }
        recovery.sweep(workspaces.sorted { $0.key.uuidString < $1.key.uuidString }.map { ($0.key, $0.value) })
    }

    /// Quit Without Saving: the unsaved text was let go on purpose, and none of it comes back.
    public func discardUnsavedText() {
        lettingGo = true
        keepingUnsavedText?.cancel()
        keepingUnsavedText = nil
        recovery.forgetAll()
    }

    /// The documents the app last ended without saving, opened again, each in a window with the others it shared one
    /// with, and the windows to show. Once per launch. Each window says what came back and what to do with it.
    public func recoverUnsavedDocuments() async -> [UUID] {
        guard !didRecover else { return [] }
        didRecover = true
        let records = recovery.recordsFromEarlierRuns()
        guard !records.isEmpty else { return [] }
        var windows: [UUID: UUID] = [:]
        var recovered: [UUID: [String]] = [:]
        var order: [UUID] = []
        for record in records {
            let windowID: UUID
            if let existing = windows[record.windowID] {
                windowID = existing
            } else {
                windowID = newWindowID()
                windows[record.windowID] = windowID
                order.append(windowID)
            }
            let document = await workspace(for: windowID).adoptRecovered(record)
            // Recovered or not, the old copy has done its work; an unsaved document is kept again as itself.
            recovery.forget(record.documentID)
            if document != nil {
                recovered[windowID, default: []].append(record.machine.map { "\(record.name) (from \($0))" } ?? record.name)
            }
        }
        let shown = order.filter { recovered[$0] != nil }
        for id in shown {
            guard let names = recovered[id], let workspace = workspaces[id] else { continue }
            workspace.noticeOnAppear = Self.recoveryMessage(names)
        }
        keepUnsavedTextNow()
        return shown
    }

    /// What a window of recovered documents says: what came back, and the two ways to settle it.
    static func recoveryMessage(_ names: [String]) -> String {
        let what = names.count == 1 ? names[0] : ListFormatter.localizedString(byJoining: names)
        return "Recovered unsaved changes to \(what) from when \(GlassProduct.displayName) last closed. Save to keep them, or close without saving to let them go."
    }

    /// The workspace for a window, made the first time anything asks for it.
    ///
    /// Asking from here counts as this launch wanting that window (`issuedWindowIDs`). The
    /// window's own scene asks through `windowWorkspace(for:)`, which does not.
    public func workspace(for id: UUID) -> GlassEditorWorkspace {
        issuedWindowIDs.insert(id)
        return windowWorkspace(for: id)
    }

    /// The workspace a window shows, **without** counting as a request for that window — so a
    /// window SwiftUI brings back from an earlier launch can be told from one this launch opened.
    func windowWorkspace(for id: UUID) -> GlassEditorWorkspace {
        if let existing = workspaces[id] { return existing }
        let workspace = GlassEditorWorkspace(preferences: preferences, defaults: defaults)
        workspace.securityScope = securityScope
        workspace.recovery = recovery
        // A window's own settings are kept with its project, on this device (W23).
        workspace.keepWindowSettings = { [weak self] project, settings in
            self?.projects.setWindowSettings(settings, for: project)
        }
        workspaces[id] = workspace
        return workspace
    }

    /// Every window id this launch has asked for: opened, prepared, presented or made new.
    /// Not observed: it is written while scenes draw, and nothing draws from it.
    @ObservationIgnored private var issuedWindowIDs: Set<UUID> = []

    /// A new window's id, counted as asked for — what the scene opens when it is given no value.
    func newWindowID() -> UUID {
        let id = UUID()
        issuedWindowIDs.insert(id)
        return id
    }

    /// A new window holding one new, empty document, ready to type into — what ⇧⌘E opens on a Mac
    /// and **New Document** in Projects opens elsewhere. The caller shows it: a Mac's menu opens the
    /// window directly, the library asks through `present`.
    ///
    /// Off the Mac this was missing altogether: a blank document, or a file without its folder,
    /// could be had only from inside an editor window, and an editor window only by opening a
    /// project (2026-10-09, Vision Pro).
    public func prepareNewEditorWindow() -> UUID {
        let id = newWindowID()
        workspace(for: id).newDocument()
        return id
    }

    /// A window this launch never asked for, with nothing in it — one the system brought back from
    /// an earlier launch. A workspace is never saved, so such a window can only come back empty,
    /// and blank editor windows are not restored (decided 2026-10-08). Windows with something in
    /// them are this launch's own and are never closed by this.
    func isRestoredBlankWindow(_ id: UUID) -> Bool {
        !issuedWindowIDs.contains(id) && isBlank(id)
    }

    /// How access to a picked file or folder is asked for, handed to every workspace. The system's,
    /// except in a test that counts it.
    @ObservationIgnored var securityScope = GlassEditorSecurityScope.system {
        didSet { for workspace in workspaces.values { workspace.securityScope = securityScope } }
    }

    /// Windows that are actually on screen.
    ///
    /// **Not the same set as `workspaces`.** A workspace is made the first time a window *asks*
    /// for one, which is a side effect of SwiftUI rendering — so a workspace can exist with no
    /// window in front of it, and asking `workspaces` whether a window is open answers about the
    /// wrong thing. A file opened then went into a workspace nobody was looking at, and the second
    /// Edit after closing the editor appeared to do nothing at all.
    private var liveWindows: Set<UUID> = []

    /// The window in front, or the only one, or none — counting only windows that exist.
    public var frontmostWorkspace: GlassEditorWorkspace? {
        if let id = frontmostWorkspaceID, liveWindows.contains(id), let workspace = workspaces[id] {
            return workspace
        }
        guard liveWindows.count == 1, let only = liveWindows.first else { return nil }
        return workspaces[only]
    }

    func noteFrontmost(_ id: UUID) {
        liveWindows.insert(id)
        frontmostWorkspaceID = id
    }

    /// Whether a workspace ends when its window leaves the screen.
    ///
    /// **True where windows exist and false on a phone**, and the difference is the whole point.
    /// On a Mac, closing a window closes the editor and taking the documents with it is correct.
    /// A phone has no window to close: the cover's Connections button means "go back to the
    /// library", and discarding the workspace there threw the open documents away — unsaved
    /// edits included — with nothing said and no way back to them.
    ///
    /// Settable so a test can be a phone. `GlassWindowPresentation` answers from `UIApplication`,
    /// which on the machine the suite runs on always says a Mac.
    ///
    /// **Asked when it is needed, not stored at init.** As a stored default this read
    /// `GlassWindowPresentation.canOpenWindows` inside `GlassPowerToolsApp.init` — before any
    /// scene had connected, when `UIDevice.current.userInterfaceIdiom` is still `.unspecified`.
    /// `.unspecified != .phone`, so an iPhone answered "this device has windows", the workspace
    /// was discarded on every dismissal exactly as before, and the session switcher had nothing
    /// to list. A device capability read during app construction is read before the device has
    /// answered (rules 43 and 54).
    private var closesWorkspaceWithItsWindowOverride: Bool?
    public var closesWorkspaceWithItsWindow: Bool {
        get { closesWorkspaceWithItsWindowOverride ?? GlassWindowPresentation.canOpenWindows }
        set { closesWorkspaceWithItsWindowOverride = newValue }
    }

    func forget(_ id: UUID) {
        liveWindows.remove(id)
        if frontmostWorkspaceID == id { frontmostWorkspaceID = nil }
        // Kept on a phone: the switcher is how it is reached again, and `closeWorkspace` is how
        // it is ended on purpose. **Kept anywhere while it has unsaved changes** (2026-10-17): an
        // iPad's or Vision Pro's window can be dismissed with no way to ask first, and its edits
        // went with it. Active lists it, "1 unsaved", and choosing it brings the window back. A
        // Mac asks before its window closes (`GlassWindowCloseGate`), so only a quit gets here
        // with changes, and the app goes too.
        if closesWorkspaceWithItsWindow, workspaces[id]?.hasUnsavedChanges != true, !Self.isDocked(id) { workspaces[id] = nil }
    }

    /// Gone into the orb dock (D88): the window is closed and the workspace waits for its orb.
    private static func isDocked(_ id: UUID) -> Bool {
        #if os(visionOS)
        GlassOrbDockModel.shared.isDocked(sessionID(windowID: id))
        #else
        false
        #endif
    }

    /// What closing this workspace would lose, as a sentence; nil when nothing is unsaved.
    static func unsavedChanges(in workspace: GlassEditorWorkspace) -> String? {
        let names = workspace.documents.filter(\.isDirty).map(\.displayName)
        switch names.count {
        case 0: return nil
        case 1: return "\(names[0]) has changes that haven't been saved."
        default:
            let list = ListFormatter.localizedString(byJoining: names)
            return "\(names.count) documents have changes that haven't been saved: \(list)."
        }
    }

    /// Every document with unsaved changes, in every editor window: what a quit would lose.
    public var unsavedDocumentNames: [String] {
        workspaces.sorted { $0.key.uuidString < $1.key.uuidString }
            .flatMap { $0.value.documents.filter(\.isDirty).map(\.displayName) }
    }

    /// Brings forward the first window with unsaved changes — where a quit that was called off
    /// takes the person, to save them.
    public func presentFirstUnsaved() {
        guard let id = workspaces.keys.sorted(by: { $0.uuidString < $1.uuidString })
            .first(where: { workspaces[$0]?.hasUnsavedChanges == true }) else { return }
        present(id)
    }

    /// Ends a workspace deliberately: the switcher's swipe, and the only way to close one on a
    /// device with no windows. Unlike `forget`, this always discards.
    public func closeWorkspace(_ id: UUID) {
        liveWindows.remove(id)
        if frontmostWorkspaceID == id { frontmostWorkspaceID = nil }
        // Closing the projects is what releases the readers behind them — an SFTP session for a
        // project on another machine. On a Mac `onDisappear` had already done it; on a phone this
        // is the only place it happens, so dropping the workspace without it would leak the
        // connection.
        workspaces[id]?.closeAllProjects()
        for document in workspaces[id]?.documents ?? [] { recovery.forget(document.id) }
        workspaces[id] = nil
    }

    /// The editor's contribution to the session switcher (D1). Registered by the composition root
    /// through `registerSessionProvider`, because a file is not a service and the editor is not a
    /// `GlassCapability` — the third feature to need that escape hatch, after settings pages and
    /// library panels.
    ///
    /// An empty workspace is not listed. One is made the first time a window *asks* for one, so
    /// listing them all would offer rows for windows that never held anything.
    public func openSessions() -> [GlassOpenSession] {
        workspaces
            .sorted { $0.key.uuidString < $1.key.uuidString }
            .compactMap { id, workspace in
                guard let title = Self.sessionTitle(of: workspace) else { return nil }
                return GlassOpenSession(
                    id: Self.sessionID(windowID: id),
                    title: title,
                    subtitle: Self.sessionSubtitle(of: workspace),
                    // A folder when it is a project and a page when it is loose files: the row
                    // should look like the thing it returns to.
                    symbolName: workspace.projects.isEmpty ? "doc.text" : "folder",
                    // The machine the files are on: the project's, or this device for a project
                    // or loose file here.
                    hostID: workspace.projects.first?.hostID ?? GlassLocalHost.id,
                    activate: { [weak self] in self?.present(id) },
                    close: { [weak self] in self?.closeWorkspace(id) },
                    // The window as it is, file list and all (2026-10-29; `GlassEditorWindowPicture`).
                    snapshot: { [weak workspace] in
                        workspace?.previewImage().map { Image(decorative: $0, scale: 1) }
                    },
                    unsavedChanges: { [weak workspace] in workspace.flatMap(Self.unsavedChanges(in:)) },
                    openedFrom: workspace.openedFrom
                )
            }
    }

    /// The id the switcher gives an editor window; its own chrome excludes itself with it.
    public static func sessionID(windowID: UUID) -> String { "editor:\(windowID.uuidString)" }

    /// What to call a window: its project, or the document in front. Nil for a workspace holding
    /// neither, which is not a session anyone can be sent back to.
    static func sessionTitle(of workspace: GlassEditorWorkspace) -> String? {
        if let project = workspace.projects.first { return project.displayName }
        if let selected = workspace.selection,
           let document = workspace.documents.first(where: { $0.id == selected }) {
            return document.displayName
        }
        return workspace.documents.first?.displayName
    }

    /// How many files, and whether any of them would be lost. The unsaved count is said out loud
    /// because keeping a workspace alive across a dismissal is precisely what protects it.
    static func sessionSubtitle(of workspace: GlassEditorWorkspace) -> String? {
        let unsaved = workspace.documents.filter(\.isDirty).count
        let files = workspace.documents.count
        let count = files == 1 ? "1 file" : "\(files) files"
        if unsaved > 0 { return "\(count) · \(unsaved) unsaved" }
        if files > 0 { return count }
        // A project row with nothing open said nothing at all, which left a name floating on its
        // own. What it is, is a project you have not opened a file in yet.
        return workspace.projects.isEmpty ? nil : "No files open"
    }

    // MARK: Where things open

    /// Opens what was chosen — files and folders together, from one Open… — and returns the
    /// windows to show, in order. The panel, the File menu, a drop, the Projects list and the Files
    /// browser all come through here, so there is one answer to "which window?".
    ///
    /// **One project per window** (owner, 2026-10-08: *"Each new project should appear in its own
    /// editor window"*). Every project used to go into the window in front, where nothing showed
    /// it: the title, the footer, the overview and the switcher read only the first project, so a
    /// second one "died in a silent whisper". A folder now goes
    /// 1. to the window that already has it open, which comes forward;
    /// 2. else to the window in front when that window is blank (`GlassEditorWorkspace.isBlank`);
    /// 3. else to a new window.
    ///
    /// **Files are tabs in the window in front**, as they always were, or a new window when there
    /// is none. They are placed first, so a blank window taking the files does not also take a
    /// folder chosen beside them: a window holding loose files does not take a project.
    ///
    /// `window` is the window asking, when one is — its own Open… or a drop on it — and it is "in
    /// front" for this call. Off the Mac the runtime cannot tell which window has focus.
    ///
    /// The window is decided now and the reading happens after: a window that appeared only once
    /// the bytes arrived would look like a click that did nothing.
    @discardableResult
    public func open(urls: [URL], from window: UUID? = nil) -> [UUID] {
        var files: [URL] = []
        var folders: [URL] = []
        for url in urls {
            if securityScope.isFolder(url) { folders.append(url) } else { files.append(url) }
        }
        var shown: [UUID] = []
        if !files.isEmpty {
            let id = window ?? frontmostWindowID ?? UUID()
            let workspace = workspace(for: id)
            beginPending(id)
            Task { @MainActor in
                // In the order chosen, so the tabs are too.
                for url in files { await workspace.open(url) }
                self.endPending(id)
            }
            shown.append(id)
        }
        for folder in folders {
            let id = openFolder(folder, from: window)
            if !shown.contains(id) { shown.append(id) }
        }
        return shown
    }

    /// One file or folder; see `open(urls:from:)`. The id is the window to show — including one
    /// already on screen, so the caller can bring it forward.
    @discardableResult
    public func open(_ url: URL) -> UUID? {
        open(urls: [url]).first
    }

    /// A folder on this device, opened as a project; see `open(urls:from:)`.
    @discardableResult
    public func openProject(_ url: URL) -> UUID? {
        openFolder(url, from: nil)
    }

    /// The window a file should land in: the one in front, or none when there is no window at all.
    private var frontmostWindowID: UUID? {
        if let id = frontmostWorkspaceID, liveWindows.contains(id) { return id }
        return liveWindows.count == 1 ? liveWindows.first : nil
    }

    /// Opens one file on another machine — **Edit** in the Files browser, with no project around
    /// it — as a tab in the window in front. Returns the window to show.
    @discardableResult
    public func open(path: String, on hostID: HostID, machine: String) -> UUID? {
        guard let remoteAccess else { return nil }
        let windowID = frontmostWindowID ?? UUID()
        let workspace = workspace(for: windowID)
        beginPending(windowID)
        Task { @MainActor in
            defer { self.endPending(windowID) }
            do {
                let access = try await remoteAccess(hostID)
                await workspace.open(path: path, through: access, machine: machine)
            } catch {
                workspace.message = error.localizedDescription
            }
        }
        return windowID
    }

    /// A folder on this device, in the window the rule picks.
    ///
    /// Opening a folder is what puts it in the library, so the two cannot disagree about what a
    /// project is: there is one way in. A folder that needed granted access — one picked from
    /// Files — also leaves this device a bookmark, so it opens again from the list after a
    /// relaunch.
    ///
    /// The folder opens as the project the list already has for it — `known`, or the one it lists
    /// at that path — so the window, the list and whatever is kept by the project's id agree on
    /// which project it is; and the window takes what it set last time it showed that project here.
    private func openFolder(_ url: URL, from asking: UUID?, known: GlassEditorProject? = nil) -> UUID {
        securityScope.withAccess(to: url) { scoped in
            let path = url.standardizedFileURL.path(percentEncoded: false)
            let place = ProjectPlace(path: path, hostID: nil)
            let holder = window(holding: place)
            let target = holder ?? windowForNewProject(from: asking)
            let workspace = workspace(for: target)
            let opened = workspace.openProject(url, as: known ?? projects.project(at: path, on: nil))
            if let opened {
                let kept = projects.remember(opened)
                if scoped { projects.keepBookmark(of: url, forPath: opened.path) }
                workspace.takeWindowSettings(projects.windowSettings(for: kept.id))
            }
            Self.openLog.notice("""
                folder on this device \(path, privacy: .private): \(holder == nil ? "window" : "already open in", privacy: .public) \
                \(Self.short(target), privacy: .public)\(opened == nil ? ", not opened" : "", privacy: .public)
                """)
            return target
        }
    }

    /// A folder on a machine, for telling whether it is already open somewhere. `hostID` nil is
    /// this device, whatever the project record calls it: the reach decides which machine it is.
    struct ProjectPlace: Hashable {
        let path: String
        let hostID: HostID?

        init(path: String, hostID: HostID?) {
            self.path = GlassEditorProject.normalized(path)
            self.hostID = hostID
        }
    }

    /// Windows waiting on something they were given: files still being read, or a project still
    /// connecting. Neither is in the workspace yet, and a window waiting for one is not blank.
    @ObservationIgnored private var pendingOpens: [UUID: Int] = [:]
    @ObservationIgnored private var pendingProjects: [UUID: ProjectPlace] = [:]

    private func beginPending(_ id: UUID) { pendingOpens[id, default: 0] += 1 }

    private func endPending(_ id: UUID) {
        let remaining = (pendingOpens[id] ?? 1) - 1
        pendingOpens[id] = remaining > 0 ? remaining : nil
    }

    /// The window with this folder open — or on its way to being open — in any workspace this
    /// device keeps. On a phone those are the switcher's sessions, kept after their screen goes.
    private func window(holding place: ProjectPlace) -> UUID? {
        if let pending = pendingProjects.first(where: { $0.value == place }) { return pending.key }
        return workspaces.first { $0.value.holdsProject(at: place.path, on: place.hostID) }?.key
    }

    /// The window in front when it is blank, emptied of its untouched Untitled; else a new one.
    private func windowForNewProject(from asking: UUID?) -> UUID {
        guard let front = asking ?? frontmostWindowID, isBlank(front) else { return UUID() }
        workspaces[front]?.discardUntouchedUntitled()
        return front
    }

    private func isBlank(_ id: UUID) -> Bool {
        guard pendingOpens[id] == nil, pendingProjects[id] == nil else { return false }
        return workspaces[id]?.isBlank ?? true
    }

    /// Where a project on this device is, as this device can reach it: through the bookmark kept
    /// when its folder was picked from Files, else its path.
    func localURL(for project: GlassEditorProject) -> URL {
        guard let found = projects.bookmarkedURL(forPath: project.path) else {
            return URL(filePath: project.path, directoryHint: .isDirectory)
        }
        if found.isStale {
            // Remade while access is held, which is the only time it can be.
            securityScope.withAccess(to: found.url) { scoped in
                if scoped { projects.keepBookmark(of: found.url, forPath: project.path) }
            }
        }
        return found.url
    }

    /// Whether a project's folder on this device is still there — asked with the access a folder
    /// picked from Files needs, which a plain look at its path does not have.
    public func localFolderExists(_ project: GlassEditorProject) -> Bool {
        securityScope.isFolder(localURL(for: project))
    }

    // MARK: A window's project and the durable list

    /// Whether a project a window has open is actually **in** the list.
    ///
    /// Every route in remembers it now — Open…, a drop, the Files browser and the library all go
    /// through `open(urls:from:)` or `openProject` (2026-10-08). It used not to: `Open Project…` in
    /// an editor window opened the folder straight into the workspace, and the folder was then a
    /// project you could work in and could not find again (reported 2026-09-18). A project can
    /// still be open and out of the list — removed from it while its window was open — and a
    /// window that notices offers to keep it rather than doing it silently: the list is the
    /// user's, and it syncs to their other devices.
    public func isRemembered(_ project: GlassEditorProject) -> Bool {
        projects.project(at: project.path, on: project.hostID) != nil
    }

    /// Keeps it — the act behind that offer.
    @discardableResult
    public func remember(_ project: GlassEditorProject) -> GlassEditorProject {
        projects.remember(project)
    }

    /// One project's name, changed in the window and in the list together. The sheet used to
    /// rename only the window's copy, so the new name was gone at the next launch.
    public func rename(_ id: GlassEditorProject.ID, to name: String,
                       in workspace: GlassEditorWorkspace) {
        workspace.rename(id, to: name)
        projects.rename(id, to: name)
    }

    /// One project's text settings, likewise: the open window follows immediately, the list keeps
    /// it and carries it to the other devices.
    public func setTextOverrides(_ overrides: GlassEditorTextOverrides,
                                 forProject id: GlassEditorProject.ID,
                                 in workspace: GlassEditorWorkspace) {
        workspace.setTextOverrides(overrides, forProject: id)
        projects.setTextOverrides(overrides, for: id)
    }

    /// How a machine other than this one is reached, supplied by whatever owns SSH.
    ///
    /// The editor does not import the terminal: SFTP belongs to the capability that owns the
    /// connection, the trust prompt and the session. Nil means this build has no way to reach
    /// another machine, and a remote project says so rather than failing quietly.
    public var remoteAccess: ((HostID) async throws -> any GlassEditorFileAccess)?

    /// Favorites, for a project's star (2026-10-13). Supplied by the composition root.
    public var favorites: GlassFavoritesAccess?

    /// The ⚡ in the editor's toolbar. Supplied by the composition root.
    public var showActiveConnections: GlassShowActiveConnections?

    /// Opens a project already in the library, wherever it lives, by the rule in
    /// `open(urls:from:)`: its own window, or the window that already has it.
    ///
    /// Returns the id of the window to show — one already on screen included, so it comes
    /// forward — or nil when this build cannot reach the machine at all. A project that could not
    /// be opened says why in the window.
    @discardableResult
    public func openProject(_ project: GlassEditorProject, reach: GlassEditorProjectReach) -> UUID? {
        let project = projects.remember(project)
        if case .thisMachine = reach {
            return openFolder(localURL(for: project), from: nil, known: project)
        }
        guard let hostID = project.hostID, let remoteAccess else {
            Self.openLog.error("project \(project.path, privacy: .private): no machine (\(project.hostID == nil ? "no host" : "no remote access", privacy: .public))")
            return nil
        }
        let place = ProjectPlace(path: project.path, hostID: hostID)
        // Already open, or still connecting: that window comes forward and nothing connects twice.
        if let holder = window(holding: place) {
            let pending = pendingProjects[holder] == place
            Self.openLog.notice("project \(project.path, privacy: .private) on another machine: \(pending ? "still connecting in" : "already open in", privacy: .public) \(Self.short(holder), privacy: .public)")
            return holder
        }
        // The window comes first and fills in, because connecting is not instant and an editor
        // that appears only once the SSH handshake finishes looks like a click that did nothing.
        let windowID = windowForNewProject(from: nil)
        let workspace = workspace(for: windowID)
        pendingProjects[windowID] = place
        let opening = GlassEditorOpening(folder: project.displayName, machine: reach.machineName ?? "another machine")
        workspace.opening = opening
        Self.openLog.notice("project \(project.path, privacy: .private) on another machine: connecting in \(Self.short(windowID), privacy: .public)")
        Task { @MainActor in
            defer {
                if self.pendingProjects[windowID] == place { self.pendingProjects[windowID] = nil }
                if workspace.opening == opening { workspace.opening = nil }
            }
            do {
                let access = try await remoteAccess(hostID)
                let opened = workspace.openProject(project, access: access, reach: reach)
                workspace.takeWindowSettings(self.projects.windowSettings(for: opened.id))
                Self.openLog.notice("project on another machine opened in \(Self.short(windowID), privacy: .public)")
            } catch {
                workspace.message = error.localizedDescription
                Self.openLog.error("project on another machine, \(Self.short(windowID), privacy: .public): \(String(describing: error), privacy: .private)")
            }
        }
        return windowID
    }

    /// The account's home folder on a machine, as a project (2026-11-26). `openFolder(on:reach:lookup:)` with `.home`.
    @discardableResult
    public func openHomeFolder(on hostID: HostID, reach: GlassEditorProjectReach) -> UUID? {
        openFolder(on: hostID, reach: reach, lookup: .home)
    }

    /// A folder on a machine whose path the machine has to say, as a project: its home folder, or the folder a local
    /// tab's `ssh` shell is in there (2026-11-27; until then that tab offered only the home folder, the owner's choice
    /// of 2026-11-26, and he found it opened the home rather than where the shell was). The window comes first and
    /// says what it is opening; the path is the machine's to say. Asked again while it looks, the same window; once
    /// the machine has said, the folder is opened as any project is, so a window that has it comes forward. A window
    /// that turns out to have it already, found only once the machine answered, is shown instead, and this one goes.
    /// A folder other than home that can't be found opens the home folder instead, saying why. Nil when this build
    /// cannot reach other machines.
    @discardableResult
    public func openFolder(on hostID: HostID, reach: GlassEditorProjectReach, lookup: GlassEditorFolderLookup) -> UUID? {
        if lookup.isHome, let home = homeFolders[hostID] {
            return openProject(GlassEditorProject(hostID: hostID, path: home), reach: reach)
        }
        let pending = PendingLookup(hostID: hostID, key: lookup.key)
        if let waiting = pendingLookups[pending] {
            Self.openLog.notice("folder on another machine: still looking in \(Self.short(waiting), privacy: .public)")
            return waiting
        }
        guard let remoteAccess else { return nil }
        let windowID = windowForNewProject(from: nil)
        let workspace = workspace(for: windowID)
        let machine = reach.machineName ?? "another machine"
        let opening = GlassEditorOpening(lookup.place, machine: machine)
        workspace.opening = opening
        pendingLookups[pending] = windowID
        beginPending(windowID)
        Self.openLog.notice("folder on another machine (\(lookup.key, privacy: .public)): connecting in \(Self.short(windowID), privacy: .public)")
        Task { @MainActor in
            defer {
                self.pendingLookups[pending] = nil
                self.endPending(windowID)
                if workspace.opening == opening { workspace.opening = nil }
            }
            do {
                let access = try await remoteAccess(hostID)
                var instead: String?
                var path: String
                do {
                    path = try await lookup.find(access)
                } catch where !lookup.isHome {
                    Self.openLog.notice("folder on another machine (\(lookup.key, privacy: .public)) not found: \(String(describing: error), privacy: .private)")
                    guard let home = try await access.homeFolder() else { throw error }
                    instead = "\(error.localizedDescription) Your home folder on \(machine) is open instead."
                    path = home
                }
                guard path.hasPrefix("/") else { throw GlassEditorHomeFolderError.notSaid }
                path = GlassEditorProject.normalized(path)
                if lookup.isHome || instead != nil { self.homeFolders[hostID] = path }
                if let holder = self.window(holding: ProjectPlace(path: path, hostID: hostID)), holder != windowID {
                    await access.close()
                    Self.openLog.notice("folder on another machine: already open in \(Self.short(holder), privacy: .public)")
                    if let instead { self.workspaces[holder]?.message = instead }
                    workspace.supersededBy = holder
                    self.present(holder)
                    return
                }
                let project = self.projects.remember(GlassEditorProject(hostID: hostID, path: path))
                let opened = workspace.openProject(project, access: access, reach: reach)
                workspace.takeWindowSettings(self.projects.windowSettings(for: opened.id))
                if let instead { workspace.message = instead }
                Self.openLog.notice("folder on another machine opened in \(Self.short(windowID), privacy: .public)\(instead == nil ? "" : ", its home instead", privacy: .public)")
            } catch {
                workspace.message = error.localizedDescription
                Self.openLog.error("folder on another machine, \(Self.short(windowID), privacy: .public): \(String(describing: error), privacy: .private)")
            }
        }
        return windowID
    }

    /// Each machine's home folder once it has said it, for this run of the app.
    @ObservationIgnored private var homeFolders: [HostID: String] = [:]
    /// A lookup on a machine, while it runs.
    private struct PendingLookup: Hashable {
        let hostID: HostID
        let key: String
    }
    /// The window waiting for each lookup.
    @ObservationIgnored private var pendingLookups: [PendingLookup: UUID] = [:]

    /// A window something has asked to be shown, and the count that makes a repeat request
    /// visible even when it names the same window.
    ///
    /// Requested rather than opened directly, because **not every platform can open a window.**
    /// An iPhone has one scene: `openWindow` there does nothing at all, silently, so a Projects
    /// panel that called it would list projects and refuse to open any of them. The bootstrap
    /// below decides — a window where windows exist, a full-screen presentation where they do not.
    public private(set) var requestedWindowID: UUID?
    public private(set) var presentationSerial = 0
    /// On a phone, where the window covers the screen, what its back button says it returns to:
    /// the screen that asked. Nil is Connections.
    public private(set) var requestedReturnTitle: String?

    /// Asks for a window. Nil is a request for a new, empty one.
    /// Notes the session these windows were opened from (`GlassEditorWorkspace.openedFrom`).
    public func note(_ windowIDs: [UUID?], openedFrom origin: String?) {
        guard let origin else { return }
        for id in windowIDs.compactMap({ $0 }) { workspaces[id]?.openedFrom = origin }
    }

    public func present(_ id: UUID?, returningTo returnTitle: String? = nil) {
        let id = id ?? newWindowID()
        issuedWindowIDs.insert(id)
        requestedWindowID = id
        requestedReturnTitle = returnTitle
        presentationSerial += 1
        Self.openLog.notice("asked to show \(Self.short(id), privacy: .public) (request \(self.presentationSerial, privacy: .public); \(self.liveWindows.count, privacy: .public) editor windows up)")
    }

    /// Where things open, for finding out why one didn't (2026-11-25: an SSH terminal's Open Folder in Editor
    /// brought another Editor window forward and opened nothing). Windows by their id's first eight characters;
    /// paths private.
    public nonisolated static let openLog = Logger(subsystem: "com.glasspowertools", category: "editor-open")

    public nonisolated static func short(_ id: UUID?) -> String {
        id.map { String($0.uuidString.prefix(8)) } ?? "none"
    }

    /// Shows the windows an open named: each as a window where windows exist; on a phone, the last
    /// of them in place, since only one is on screen. One rule for an editor window's own Open…
    /// and for the library's.
    public func show(_ windows: [UUID], with openWindow: OpenWindowAction) {
        Self.openLog.notice("showing \(windows.map { Self.short($0) }.joined(separator: ", "), privacy: .public)")
        if GlassWindowPresentation.canOpenWindows {
            for id in windows { openWindow(id: Self.windowID, value: id) }
        } else if let last = windows.last {
            present(last)
        }
    }

    /// Clears the request once something has shown it.
    public func clearPresentation() {
        requestedWindowID = nil
    }

    /// How many editor windows are on screen. Counted by the windows themselves, because SwiftUI
    /// will not say what scenes are open.
    public var openWindowCount: Int { liveWindows.count }

    public var hasOpenWindow: Bool { !liveWindows.isEmpty }
}

/// Wraps the library so the editor can be presented on a platform with no second window.
///
/// The three other capabilities each have one of these (`GlassTerminalBootstrap`,
/// `GlassDatabaseBootstrap`, `GlassDesktopBootstrap`) and for the same reason: a capability's
/// surface has to arrive *somewhere*, and where depends on the platform rather than on the
/// capability. `supportsMultipleScenes` is the runtime answer rather than an `#if`, because the
/// difference is iPhone against iPad and both are `os(iOS)`.
public struct GlassEditorBootstrap<Content: View>: View {
    private let runtime: GlassEditorRuntime
    private let content: Content
    @Environment(\.openWindow) private var openWindow

    public init(runtime: GlassEditorRuntime, @ViewBuilder content: () -> Content) {
        self.runtime = runtime
        self.content = content()
    }

    /// The window to show in place, held here rather than read back out of the runtime through a
    /// computed `Binding`.
    ///
    /// A binding's getter is a closure, so it does not run while the body is being evaluated and
    /// registers no dependency on what it reads. The presentation therefore never arrived: the
    /// runtime's request changed, and nothing in this view had asked to be told. `@State` set from
    /// an `onChange` is the shape the desktop's session uses, and it works because the change is
    /// observed where SwiftUI can see it.
    @State private var presented: GlassEditorWindowPresentation?
    /// On an iPhone Duo's two pages, only the page in use carries out requests (D93).
    @Environment(\.glassPageIsFocused) private var pageIsFocused
    @Environment(\.scenePhase) private var scenePhase

    public var body: some View {
        base
            // What the app last ended without saving, back as the app starts; then kept from here on
            // (`GlassEditorRecovery`, 2026-11-22). Once per launch, whichever window asks first.
            .task {
                let windows = await runtime.recoverUnsavedDocuments()
                runtime.startKeepingUnsavedText()
                guard !windows.isEmpty else { return }
                runtime.show(windows, with: openWindow)
            }
            // Out of sight the system may end the app without a word: what is unsaved is kept first.
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { runtime.keepUnsavedTextNow() }
            }
            .onChange(of: runtime.presentationSerial) { _, serial in
                guard pageIsFocused, let id = runtime.requestedWindowID else { return }
                if Self.canOpenWindows {
                    GlassEditorRuntime.openLog.notice("request \(serial, privacy: .public): the library opens \(GlassEditorRuntime.short(id), privacy: .public)")
                    openWindow(id: GlassEditorRuntime.windowID, value: id)
                    runtime.clearPresentation()
                } else {
                    presented = GlassEditorWindowPresentation(id: id,
                                                              returnTitle: runtime.requestedReturnTitle ?? "Connections")
                }
            }
    }

    @ViewBuilder
    private var base: some View {
        #if os(iOS)
        content
            // Over the library; on an iPhone Duo, inside its page, and on one page at a time (D93).
            .glassSessionCover(item: $presented, onDismiss: { runtime.clearPresentation() }) { window in
                let id = window.id
                if true {
                    // **No `NavigationStack` around it.** The editor is a `NavigationSplitView`,
                    // and one nested inside a navigation stack draws its toolbar and none of its
                    // content on an iPhone — a black screen under a working navigation bar. Done
                    // is the view's own toolbar item instead.
                    GlassEditorWorkspaceView(
                        workspace: runtime.workspace(for: id), windowID: id,
                        dismissal: GlassEditorDismissal(title: window.returnTitle) {
                            presented = nil
                        }
                    )
                        .environment(runtime)
                        .glassLayers(runtime.layers)
                }
            }
            .glassShownOnPage(presented.map { "editor-\($0.id)" }) { _ in presented = nil }
        #else
        content
        #endif
    }

    /// Whether this device has more than one scene to put a window in. Shared with every other
    /// capability that opens windows, because they all have to ask it.
    static var canOpenWindows: Bool { GlassWindowPresentation.canOpenWindows }
}

/// One editor window on its way to a full-screen presentation.
public struct GlassEditorWindowPresentation: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// What its back button returns to.
    public let returnTitle: String
    public init(id: UUID, returnTitle: String = "Connections") {
        self.id = id
        self.returnTitle = returnTitle
    }
}

/// Shows the editor window something asked for (`GlassEditorRuntime.present`), from whichever
/// window carries it.
///
/// **Not only the Connections window.** That was the one place a request was answered, so with
/// Connections closed, Open in Editor in the Files browser opened a project into a window nothing
/// ever showed. Every editor window and the Mac's Files window carry one too; the first to see a
/// request shows it and clears it, so the others find nothing to do.
struct GlassEditorWindowPresenter: ViewModifier {
    let runtime: GlassEditorRuntime
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content
            .onChange(of: runtime.presentationSerial) { _, serial in
                // Where there are no windows the bootstrap presents in place; this has nothing to add.
                guard GlassWindowPresentation.canOpenWindows,
                      let id = runtime.requestedWindowID else { return }
                GlassEditorRuntime.openLog.notice("request \(serial, privacy: .public): a window opens \(GlassEditorRuntime.short(id), privacy: .public)")
                openWindow(id: GlassEditorRuntime.windowID, value: id)
                runtime.clearPresentation()
            }
    }
}

public extension View {
    /// Lets this window show the editor windows other surfaces ask for — the Files browser's Open
    /// in Editor, the Projects list — while the Connections window is closed.
    func glassEditorWindowPresenter(_ runtime: GlassEditorRuntime) -> some View {
        modifier(GlassEditorWindowPresenter(runtime: runtime))
    }
}

/// Closes an editor window that turned out to be opening what another window already has
/// (`GlassEditorWorkspace.supersededBy`): that one is shown, and this one has nothing in it.
struct GlassEditorSupersededWindowCloser: ViewModifier {
    let workspace: GlassEditorWorkspace
    @Environment(\.dismissWindow) private var dismissWindow

    func body(content: Content) -> some View {
        content
            .onChange(of: workspace.supersededBy) { _, holder in
                guard holder != nil else { return }
                dismissWindow()
            }
    }
}

/// Closes an editor window the system brought back from an earlier launch with nothing in it.
///
/// Blank editor windows are not restored (decided 2026-10-08), and nothing in a workspace is
/// saved, so a restored editor window is always blank. The Mac and the headset are told not to
/// restore the scene at all; an iPad cannot be (`SceneRestorationBehavior.disabled` does not exist
/// there), so the window closes as it arrives. **Alone, it hands over to Connections first** — the
/// app's front door — rather than closing the only window and leaving nothing on screen.
struct GlassEditorRestoredWindowGuard: ViewModifier {
    let runtime: GlassEditorRuntime
    let windowID: UUID
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content
            #if os(iOS)
            .task {
                guard runtime.isRestoredBlankWindow(windowID) else { return }
                if UIApplication.shared.connectedScenes.count <= 1 { openWindow.openConnections() }
                dismissWindow()
            }
            #endif
    }
}

public struct GlassEditorScenes: Scene {
    private let runtime: GlassEditorRuntime

    public init(runtime: GlassEditorRuntime) { self.runtime = runtime }

    public var body: some Scene {
        // **Value-based, keyed by a window id.** That is what makes each window its own set of
        // documents: the id is the workspace's, and a new id is a new, empty editor. Opening a file
        // when no window is up creates the workspace first and then opens a window *for* it, so the
        // document is there before the window draws.
        //
        // **Still a value-keyed group on the headset**, never a singleton `Window`: visionOS once
        // handed the app two saved sessions for one, and SwiftUI stops the app on the second.
        WindowGroup("Editor", id: GlassEditorRuntime.windowID, for: UUID.self) { $id in
            // Never nil: `defaultValue` gives a window opened without one its id.
            let windowID = id
            // `windowWorkspace`, not `workspace`: drawing a window is not this launch asking for
            // it, which is how a window restored from an earlier launch is recognised.
            GlassEditorWorkspaceView(workspace: runtime.windowWorkspace(for: windowID), windowID: windowID)
                .environment(runtime)
                .glassLayers(runtime.layers)
                .glassEditorWindowPresenter(runtime)
                .glassRegistersWindowOpener()
                .modifier(GlassEditorRestoredWindowGuard(runtime: runtime, windowID: windowID))
                .modifier(GlassEditorSupersededWindowCloser(workspace: runtime.windowWorkspace(for: windowID)))
                #if !os(macOS)
                .background { GlassEditorNewWindowKey(runtime: runtime) }
                #endif
        } defaultValue: {
            runtime.newWindowID()
        }
        #if os(visionOS)
        .windowStyle(.plain)
        // Asked for from the orb dock, it comes back above the dock (D88).
        .glassComesBackByOrbDock()
        #endif
        #if !os(iOS)
        .defaultSize(width: GlassEditorWindowSize.width, height: GlassEditorWindowSize.height)
        // Not on launch: the library is the app's front door, and an editor with nothing open is
        // not a useful first thing to see.
        .defaultLaunchBehavior(.suppressed)
        // Nor after a relaunch (decided 2026-10-08). A workspace is never saved, so every editor
        // window brought back was a blank one; windows with work in them never came back with it.
        // An iPad cannot say this per scene, so there `GlassEditorRestoredWindowGuard` closes them.
        .restorationBehavior(.disabled)
        #endif
        #if os(macOS)
        // The size the last editor window was left at, the whole window's (`GlassEditorWindowSize`), and down and to
        // the right of the Editor window in front when there is one; else where the system puts it.
        .defaultWindowPlacement { _, context in
            let size = GlassEditorWindowSize.opening(remembered: runtime.preferences.windowSize,
                                                     screen: context.defaultDisplay.visibleRect.size)
            return WindowPlacement(GlassEditorWindowSize.openingOrigin(size: size), size: size)
        }
        .commands { GlassEditorCommands(runtime: runtime) }
        #endif
    }
}

#if !os(macOS)
/// ⇧⌘E off the Mac, with a hardware keyboard: a new editor on one new, empty document, as the Mac's File ▸ New Editor
/// Window (the owner, 2026-12-04: "There's already a shift command E for editor"). No menu bar holds it here, so a
/// window does, once: the Connections window, where an iPhone draws every session, and each editor window of its own
/// — as an editor window holds its other keys (`EditorKeyCommands`).
public struct GlassEditorNewWindowKey: View {
    private let runtime: GlassEditorRuntime
    @Environment(\.openWindow) private var openWindow

    public init(runtime: GlassEditorRuntime) { self.runtime = runtime }

    public var body: some View {
        // `.hidden()`, not opacity 0 and `accessibilityHidden`: those left the button in the accessibility tree, a
        // "New Editor Window" button of no size; hidden, it is out of it and still takes its key (2026-12-04, measured
        // on the iPhone simulator beside three other ways — see `EditorKeyCommands`).
        Button("New Editor Window") { runtime.show([runtime.prepareNewEditorWindow()], with: openWindow) }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .hidden()
            .frame(width: 0, height: 0)
    }
}
#endif

public extension GlassEditorRuntime {
    static let windowID = "editor"

    #if DEBUG
    /// Screenshots only (App/GlassDemoMode.swift): an editor window's own settings (W23) — lighter
    /// glass, larger text, long lines wrapped — over the demo's Appearance and Settings ▸ Editor.
    static var demoWindowSettings: GlassWindowOverrides {
        var window = GlassWindowOverrides()
        window[GlassLayerSettings.opacity] = 0.45
        window[GlassEditorWindowSettings.fontSize] = 17
        window[GlassEditorWindowSettings.wrapsLines] = true
        return window
    }
    #endif
}

#if os(macOS)
/// The editor's File items, **appended** to the shell's New group rather than replacing it
/// (rule 34). ⌘N stays the shell's one contextual New; when an editor window is focused it means
/// a new document, which is what `\.glassNewItem` is for.
struct GlassEditorCommands: Commands {
    let runtime: GlassEditorRuntime
    @Environment(\.openWindow) private var openWindow
    @FocusedValue(\.glassEditorActions) private var actions
    @FocusedValue(\.glassEditorFileDeletion) private var fileDeletion

    var body: some Commands {
        // The Finder's item and key (2026-12-23). The key is on it only while a project's file list has the keyboard, so
        // ⌘⌫ in text, a terminal or a desktop stays theirs.
        CommandGroup(after: .saveItem) {
            Button(fileDeletion?.label ?? "Move to Trash") { fileDeletion?.perform() }
                .keyboardShortcut(fileDeletion == nil ? nil : KeyboardShortcut(.delete, modifiers: .command))
                .disabled(fileDeletion == nil)
        }
        CommandGroup(after: .newItem) {
            // A new id is a new workspace, so ⇧⌘E is a fresh editor rather than a second view of
            // the documents already open — and it opens **on a new, empty document**, ready to
            // type into. An editor with nothing in it asked for a second step (⌘N) before it was
            // any use (2026-09-25: *"Shift-command-e should open a new blank text document, ready
            // to edit"*). Opening a file or project from there is File ▸ Open, as before.
            Button("New Editor Window") {
                openWindow(id: GlassEditorRuntime.windowID, value: runtime.prepareNewEditorWindow())
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            // **The panel first, a window only on a successful pick.**
            //
            // These used to call `openWindow` and then ask the focused window to present a
            // `fileImporter` — a view modifier, so a view had to exist before the panel could be
            // shown. That put an empty editor window on screen before the panel, and left it there
            // when the panel was cancelled. `NSOpenPanel` needs no window, so the order can be the
            // one a person expects: choose something, and only then does a window appear.
            // ⌘O, the key every Mac application opens something with. It runs its own panel, so it
            // works from any window in this app — including an editor with nothing in it, which is
            // where it was first found not to (2026-09-17).
            //
            // **One Open… for files and folders.** There was an Open Project… on ⌥⌘O beside it,
            // which asked the user to know in advance what the panel would decide anyway
            // (2026-10-08: *"we've just asked the user to remember something that can be decided
            // at selection time"*). A folder chosen here is a project in a window of its own.
            Button("Open…") { show(GlassEditorOpenPanel.run(runtime: runtime)) }
                .keyboardShortcut("o", modifiers: .command)
            // A repository from GitHub or anywhere, cloned into a folder on this Mac and opened as a
            // project (2026-10-28). A folder on a server clones from its tree: Clone Repository Here….
            Button("Clone Repository…") {
                Task { show(await GlassEditorClonePanel.run(runtime: runtime)) }
            }
            // **Open Recent belongs here**, not in the sidebar. The sidebar is a project's tree;
            // recents are the app's memory of what you have been in lately, which is a File-menu
            // fact on this platform and has been since long before this app (2026-09-17). Folders
            // are listed too, and open as the projects they were.
            Menu("Open Recent") {
                ForEach(runtime.preferences.recents, id: \.self) { url in
                    Button(url.lastPathComponent) { show(runtime.open(urls: [url])) }
                }
                if !runtime.preferences.recents.isEmpty { Divider() }
                Button("Clear Menu") { runtime.preferences.clearRecents() }
                    .disabled(runtime.preferences.recents.isEmpty)
            }
            .disabled(runtime.preferences.recents.isEmpty)
        }
        // TextEdit's Edit menu, the rest of it (the owner, 2026-11-03: "all of the expected text editor functions ...
        // like say TextEdit"). Each sends AppKit's own action to the text that has the keyboard, as TextEdit's items
        // do — the document, or the find bar's field — and is there while an editor window is in front. Not SwiftUI's
        // `TextEditingCommands`: its Find group fights the shell's for ⌘F and ⌘G (`GlassShellFindCommands`).
        CommandGroup(after: .pasteboard) {
            // A plain-text document pastes plain text anyway; the key is the one hands know.
            Button("Paste and Match Style") { send(#selector(NSTextView.pasteAsPlainText(_:))) }
                .keyboardShortcut("v", modifiers: [.command, .option, .shift])
                .disabled(actions == nil)
        }
        CommandGroup(after: .textEditing) {
            let checking = GlassTextChecking.shared
            Menu("Spelling and Grammar") {
                Button("Show Spelling and Grammar") { send(#selector(NSText.showGuessPanel(_:))) }
                    .keyboardShortcut(":", modifiers: .command)
                Button("Check Document Now") { send(#selector(NSText.checkSpelling(_:))) }
                    .keyboardShortcut(";", modifiers: .command)
                Divider()
                // Off until switched on: a code editor's identifiers are not words (`GlassTextChecking`).
                Toggle("Check Spelling While Typing", isOn: Binding(
                    get: { checking.checksSpellingWhileTyping }, set: { checking.checksSpellingWhileTyping = $0 }))
                Toggle("Check Grammar With Spelling", isOn: Binding(
                    get: { checking.checksGrammarWithSpelling }, set: { checking.checksGrammarWithSpelling = $0 }))
                Toggle("Correct Spelling Automatically", isOn: Binding(
                    get: { checking.correctsSpellingAutomatically }, set: { checking.correctsSpellingAutomatically = $0 }))
            }
            .disabled(actions == nil)
            Menu("Substitutions") {
                Button("Show Substitutions") { send(#selector(NSTextView.orderFrontSubstitutionsPanel(_:))) }
                Divider()
                Toggle("Smart Copy/Paste", isOn: Binding(
                    get: { checking.smartCopyPaste }, set: { checking.smartCopyPaste = $0 }))
                Toggle("Smart Quotes", isOn: Binding(get: { checking.smartQuotes }, set: { checking.smartQuotes = $0 }))
                Toggle("Smart Dashes", isOn: Binding(get: { checking.smartDashes }, set: { checking.smartDashes = $0 }))
                Toggle("Smart Links", isOn: Binding(get: { checking.smartLinks }, set: { checking.smartLinks = $0 }))
                Toggle("Data Detectors", isOn: Binding(
                    get: { checking.dataDetectors }, set: { checking.dataDetectors = $0 }))
                Toggle("Text Replacement", isOn: Binding(
                    get: { checking.textReplacement }, set: { checking.textReplacement = $0 }))
            }
            .disabled(actions == nil)
            Menu("Transformations") {
                Button("Make Upper Case") { send(#selector(NSResponder.uppercaseWord(_:))) }
                Button("Make Lower Case") { send(#selector(NSResponder.lowercaseWord(_:))) }
                Button("Capitalize") { send(#selector(NSResponder.capitalizeWord(_:))) }
            }
            .disabled(actions == nil)
            Menu("Speech") {
                Button("Start Speaking") { send(#selector(NSTextView.startSpeaking(_:))) }
                Button("Stop Speaking") { send(#selector(NSTextView.stopSpeaking(_:))) }
            }
            .disabled(actions == nil)
        }
        // No Save here: ⌘S is the shell's one File ▸ Save, and an editor window publishes
        // `\.glassSaveItem` so that there it saves the document in front. It was "Save Document"
        // on ⌥⌘S, which left ⌘S — the key everyone presses — beeping in an editor (2026-09-25).
        CommandMenu("Text") {
            // The terminal's shape, key for key (`MacWorkspaceCommands`): ⌘+ with a hidden ⌘=
            // alternate so the unshifted key works too, and ⌘− to go back down.
            Button("Increase Text Size") { actions?.increaseFontSize() }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(actions == nil)
            Button("Increase Text Size") { actions?.increaseFontSize() }
                .keyboardShortcut("=", modifiers: .command)
                .disabled(actions == nil)
                .hidden()
            Button("Decrease Text Size") { actions?.decreaseFontSize() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(actions == nil)
            Button("Actual Size") { actions?.resetFontSize() }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(actions == nil)

            Divider()

            Button("Go to Line…") { actions?.goToLine() }
                .keyboardShortcut("l", modifiers: [.command, .option])
                .disabled(actions == nil)

            Divider()

            // Xcode's keys for Shift Right and Shift Left (2026-11-22), to the text that has the keyboard, as the Edit
            // menu's Transformations are sent. Tab over lines and ⇧Tab do the same.
            Button("Indent") { send(#selector(GlassTextView.indentLines(_:))) }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(actions == nil)
            Button("Outdent") { send(#selector(GlassTextView.outdentLines(_:))) }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(actions == nil)
            // Xcode's and VS Code's key; by the document's language (`LanguageID.lineComment`).
            Button("Comment or Uncomment Lines") { send(#selector(GlassTextView.toggleLineComments(_:))) }
                .keyboardShortcut("/", modifiers: .command)
                .disabled(actions == nil)

            Divider()

            // Sublime Text's keys for moving lines: Xcode's ⌥⌘] is the terminal's Focus Next Pane, and ⌥↑ moves by
            // paragraph in every Mac text view. ⇧⌘K is VS Code's Delete Line. Duplicate has no key: ⌘D and ⇧⌘D are the
            // terminal's splits.
            Button("Move Lines Up") { send(#selector(GlassTextView.moveLinesUp(_:))) }
                .keyboardShortcut(.upArrow, modifiers: [.control, .command])
                .disabled(actions == nil)
            Button("Move Lines Down") { send(#selector(GlassTextView.moveLinesDown(_:))) }
                .keyboardShortcut(.downArrow, modifiers: [.control, .command])
                .disabled(actions == nil)
            Button("Duplicate Lines") { send(#selector(GlassTextView.duplicateLines(_:))) }
                .disabled(actions == nil)
            Button("Delete Lines") { send(#selector(GlassTextView.deleteLines(_:))) }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(actions == nil)
            Button("Join Lines") { send(#selector(GlassTextView.joinLines(_:))) }
                .disabled(actions == nil)
            Button("Sort Lines") { send(#selector(GlassTextView.sortLines(_:))) }
                .disabled(actions == nil)

        }
        // The project's git (2026-10-28): its Source Control tab's parts, the remote, and the file in
        // front's Blame and History. No new keys: ⌃⇧G, VS Code's for Changes, is the one it had.
        CommandMenu("Git") {
            // What changed since the last commit (2026-10-23), on VS Code's key for it.
            Button("Show Changes") { actions?.showChanges?() }
                .keyboardShortcut("g", modifiers: [.control, .shift])
                .disabled(actions?.showChanges == nil)
            Button("Show History") { actions?.git?.show(.history) }
                .disabled(actions?.git == nil)
            Button("Show Branches") { actions?.git?.show(.branches) }
                .disabled(actions?.git == nil)
            Button("Show Stashes") { actions?.git?.show(.stashes) }
                .disabled(actions?.git == nil)
            Button("Show Tags") { actions?.git?.show(.tags) }
                .disabled(actions?.git == nil)

            Divider()

            Button("Pull") { actions?.git?.pull?() }
                .disabled(actions?.git?.pull == nil)
            Button("Push") { actions?.git?.push?() }
                .disabled(actions?.git?.push == nil)
            Button("Fetch") { actions?.git?.fetch?() }
                .disabled(actions?.git?.fetch == nil)

            Divider()

            Button("New Branch…") { actions?.git?.ask(.newBranch) }
                .disabled(actions?.git == nil)
            Button("Stash Changes…") { actions?.git?.ask(.stash) }
                .disabled(actions?.git?.hasChanges != true)

            Divider()

            Button("Blame") { actions?.git?.blame?() }
                .disabled(actions?.git?.blame == nil)
            Button("File History") { actions?.git?.fileHistory?() }
                .disabled(actions?.git?.fileHistory == nil)
        }
    }
}

private extension GlassEditorCommands {
    /// An Edit menu action, to the first responder that answers it: the text with the keyboard.
    func send(_ action: Selector) {
        NSApp.sendAction(action, to: nil, from: nil)
    }

    /// Brings forward, or opens, each window an open named — the one in front included, which is
    /// where files go.
    func show(_ windows: [UUID]) {
        for id in windows { openWindow(id: GlassEditorRuntime.windowID, value: id) }
    }
}

/// The Mac's one Open…: files and folders in one panel, and what is chosen decides what happens to
/// it (`GlassEditorRuntime.open(urls:from:)`). The File menu and an empty editor window's own
/// Open… both run this, so they cannot drift apart.
@MainActor
enum GlassEditorOpenPanel {
    /// Runs the panel, then opens what came back, and returns the windows to show. Cancelling
    /// returns none — no window, no trace, which is the whole point of running the panel before
    /// anything is built.
    static func run(runtime: GlassEditorRuntime, from window: UUID? = nil) -> [UUID] {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Open"
        panel.message = "Choose files to open, or a folder to open as a project."
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return [] }
        return runtime.open(urls: panel.urls, from: window)
    }
}

/// File ▸ Clone Repository…: the address, then where, then a window on the clone. A clone can take a
/// while; a small panel says it is under way, and a failure says why in words that say what to do.
@MainActor
enum GlassEditorClonePanel {
    static func run(runtime: GlassEditorRuntime) async -> [UUID] {
        let ask = NSAlert()
        ask.messageText = "Clone Repository"
        ask.informativeText = "The repository's address, as its Clone or Code button gives it: git@github.com:owner/repo.git or https://github.com/owner/repo."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        field.placeholderString = "Address"
        if let copied = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           GlassEditorGitRepository.cloneName(of: copied) != nil, copied.contains("git") || copied.hasPrefix("https://") {
            field.stringValue = copied
        }
        ask.accessoryView = field
        ask.addButton(withTitle: "Next…")
        ask.addButton(withTitle: "Cancel")
        ask.window.initialFirstResponder = field
        guard ask.runModal() == .alertFirstButtonReturn else { return [] }
        let address = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name = GlassEditorGitRepository.cloneName(of: address) else {
            tell("That Isn't a Repository's Address", "Copy it from the repository's Clone or Code button, then try again.")
            return []
        }

        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Clone Here"
        panel.message = "Choose the folder to clone \(name) into."
        guard panel.runModal() == .OK, let parent = panel.url else { return [] }
        let destination = parent.appendingPathComponent(name, isDirectory: true)
        guard !FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) else {
            tell("\(name) Is Already There", "Choose another folder, or move the one that's there aside.")
            return []
        }

        let progress = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 64), styleMask: [.titled],
                               backing: .buffered, defer: false)
        progress.title = "Cloning \(name)…"
        let spinner = NSProgressIndicator(frame: NSRect(x: 144, y: 16, width: 32, height: 32))
        spinner.style = .spinning
        spinner.startAnimation(nil)
        progress.contentView?.addSubview(spinner)
        progress.center()
        progress.orderFront(nil)
        defer { progress.orderOut(nil) }

        let cloner = GlassEditorGitRepository(projectPath: parent.path(percentEncoded: false), machine: nil,
                                              runner: GlassEditorLocalGit.shared, access: GlassEditorLocalFileAccess())
        guard await cloner.clone(address, named: name) else {
            progress.orderOut(nil)
            tell("Couldn't Clone \(name)", cloner.actionProblem ?? "Git couldn't clone \(address).")
            return []
        }
        return runtime.open(urls: [destination])
    }

    private static func tell(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}

/// What the focused editor window can do, published so the menu bar can ask without holding a view.
/// Open… is not here: the menu runs its own panel, so it works with no editor window at all.
@MainActor
public struct GlassEditorActions {
    public let increaseFontSize: () -> Void
    public let decreaseFontSize: () -> Void
    public let resetFontSize: () -> Void
    public let goToLine: () -> Void
    /// The project's Changes tab; nil when the window's project is in no repository.
    public let showChanges: (() -> Void)?
    /// The rest of the Git menu; nil when the window's project has no repository ready.
    public let git: GlassEditorGitMenuActions?

    public init(increaseFontSize: @escaping () -> Void,
                decreaseFontSize: @escaping () -> Void,
                resetFontSize: @escaping () -> Void,
                goToLine: @escaping () -> Void,
                showChanges: (() -> Void)? = nil,
                git: GlassEditorGitMenuActions? = nil) {
        self.increaseFontSize = increaseFontSize
        self.decreaseFontSize = decreaseFontSize
        self.resetFontSize = resetFontSize
        self.goToLine = goToLine
        self.showChanges = showChanges
        self.git = git
    }
}

/// What the Git menu can do in the focused editor window; nil where there's nothing to do it to.
@MainActor
public struct GlassEditorGitMenuActions {
    let show: (GlassEditorSourceControlSection) -> Void
    let ask: (GlassEditorGitAsk) -> Void
    let hasChanges: Bool
    let pull: (() -> Void)?
    let push: (() -> Void)?
    let fetch: (() -> Void)?
    /// For the file in front, when it is in the repository.
    let blame: (() -> Void)?
    let fileHistory: (() -> Void)?
}

/// Deleting what is selected in the focused file list, in the menu's words.
struct GlassEditorFileDeletionAction {
    let label: String
    let perform: () -> Void
}

private struct GlassEditorFileDeletionKey: FocusedValueKey {
    typealias Value = GlassEditorFileDeletionAction
}

extension FocusedValues {
    var glassEditorFileDeletion: GlassEditorFileDeletionAction? {
        get { self[GlassEditorFileDeletionKey.self] }
        set { self[GlassEditorFileDeletionKey.self] = newValue }
    }
}

private struct GlassEditorActionsKey: FocusedValueKey {
    typealias Value = GlassEditorActions
}

public extension FocusedValues {
    var glassEditorActions: GlassEditorActions? {
        get { self[GlassEditorActionsKey.self] }
        set { self[GlassEditorActionsKey.self] = newValue }
    }
}
#endif

/// An editor window's size: the one it opens at, and the smallest it goes.
///
/// **A new Mac window opens at the size the last one was left at** (B-F45; the owner, 2026-09-17: the size "should
/// persist"), else 1100 × 720: SwiftUI makes it at that size (`defaultWindowPlacement`), and it is kept as the window is
/// resized and closed (`GlassEditorWindowFrameMemory`). The AppKit autosave name meant to keep it never did: SwiftUI
/// replaced it with its own.
///
/// **SwiftUI shrank every new window to its minimum** (the owner, 2026-11-22: "I can't resize a text editor created with
/// shift command E"; it opened at 820 × 520 and could only grow). Measured in the macOS VM: SwiftUI makes the window at
/// 1100 × 720; as it is ordered front, AppKit lays the window out, because the title band's frost is held in the
/// window's frame by constraints (`GlassWindowChrome.installTitlebarMaterial`); `NSHostingView.windowDidLayout` then
/// resizes the window to the content's minimum (`updateAnimatedWindowSize`) before it is first drawn. Without the frost,
/// or without the split view, or with the frost installed once the window is on screen, it is not resized. An ideal
/// size on the content did not change it. The editor puts its window back to the size it was made at, before it is
/// drawn (`undoing(shrinkOf:to:)`), rather than changing the frost every glass window shares.
///
/// Screenshots (2026-10-30): `--demo-editor-size <width>,<height>` in a `--ui-testing` run opens it at that size, as a
/// person could resize it, so Changes shows more than its first file.
enum GlassEditorWindowSize {
    static var width: CGFloat { demo?.width ?? 1100 }
    static var height: CGFloat { demo?.height ?? 720 }

    /// The smallest a Mac editor window's content goes, below its toolbar. It was 820 × 520: more than half a 13-inch
    /// screen's width, so a short note could not be a small window, and a window could not be tiled beside another on a
    /// small screen.
    static let minimum = CGSize(width: 480, height: 300)

    /// The frame a window still opening is put back to after SwiftUI shrinks it: the one it was made at, when it is now
    /// narrower or shorter; nil when it is not.
    static func undoing(shrinkOf made: CGRect, to now: CGRect) -> CGRect? {
        now.width < made.width || now.height < made.height ? made : nil
    }

    /// The size a new window opens at, the whole window's: the screenshots' size, else the last one kept, else the
    /// default; never smaller than the minimum, and never larger than the screen it opens on.
    static func opening(remembered: CGSize?, screen: CGSize?) -> CGSize {
        let wanted = demo ?? remembered ?? CGSize(width: width, height: height)
        var size = CGSize(width: max(wanted.width, minimum.width), height: max(wanted.height, minimum.height))
        if let screen, screen.width >= minimum.width, screen.height >= minimum.height {
            size = CGSize(width: min(size.width, screen.width), height: min(size.height, screen.height))
        }
        return size
    }

    /// How far down and to the right of the Editor window in front a new one opens.
    static let offset: CGFloat = 28

    /// Where a new window's top-left corner goes, as SwiftUI's placement takes it (from the top left of the main
    /// display, y downward): down and to the right of the Editor window in front, so a new window is plainly a new one
    /// (2026-11-26, the owner's choice: it had opened where the system put it, which could be exactly over another).
    /// Back at the top left of the screen when that would run off it; on a screen with no room for either, as near as
    /// fits, which can be where the one in front is. Frames are AppKit's, from the bottom left.
    static func origin(after front: CGRect, size: CGSize, visible: CGRect, mainTop: CGFloat) -> CGPoint {
        let fits = { (left: CGFloat, top: CGFloat) in
            left + size.width <= visible.maxX && top - size.height >= visible.minY
        }
        var left = front.minX + offset
        var top = front.maxY - offset
        if !fits(left, top) {
            if fits(visible.minX + offset, visible.maxY - offset) {
                left = visible.minX + offset
                top = visible.maxY - offset
            } else {
                left = max(visible.minX, min(left, visible.maxX - size.width))
                top = min(visible.maxY, max(top, visible.minY + size.height))
            }
        }
        return CGPoint(x: left, y: mainTop - top)
    }

    #if os(macOS)
    /// `origin(after:…)` for the Editor window in front, or nil (the system's place) when none is on screen. SwiftUI
    /// names an editor window `editor-AppWindow-<n>`.
    @MainActor static func openingOrigin(size: CGSize) -> CGPoint? {
        let isEditor: (NSWindow) -> Bool = {
            ($0.identifier?.rawValue ?? $0.frameAutosaveName).hasPrefix(GlassEditorRuntime.windowID + "-AppWindow")
        }
        guard let front = NSApp.orderedWindows.first(where: { $0.isVisible && !$0.isMiniaturized && isEditor($0) }),
              let main = NSScreen.screens.first, let screen = front.screen ?? NSScreen.main else {
            GlassEditorRuntime.openLog.notice("new window: no Editor window in front; the system places it")
            return nil
        }
        let placed = origin(after: front.frame, size: size, visible: screen.visibleFrame, mainTop: main.frame.maxY)
        GlassEditorRuntime.openLog.notice("""
            new window: after \(NSStringFromRect(front.frame), privacy: .public) on \(NSStringFromRect(screen.visibleFrame), privacy: .public), \
            at \(placed.x, privacy: .public),\(placed.y, privacy: .public)
            """)
        return placed
    }
    #endif

    private static let demo: CGSize? = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--ui-testing"), let flag = arguments.firstIndex(of: "--demo-editor-size"),
              arguments.indices.contains(flag + 1) else { return nil }
        let values = arguments[flag + 1].split(separator: ",").compactMap { Double($0) }
        guard values.count == 2, values.allSatisfy({ (400...3000).contains($0) }) else { return nil }
        return CGSize(width: values[0], height: values[1])
        #else
        return nil
        #endif
    }()
}
