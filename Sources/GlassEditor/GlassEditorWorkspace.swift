//
//  GlassEditorWorkspace.swift
//  Glass Power Tools — GlassEditor
//
//  Every open document, and what the user can do to the set of them.
//
//  Deliberately free of SwiftUI: opening, closing, saving, the recents list and the find state are
//  all decisions about documents rather than about views, and keeping them here is what lets them
//  be tested without a window. The view above it is thin by design.
//

import CoreGraphics
import Foundation
#if os(iOS)
import UIKit
#endif
import Observation
import GlassConnectionKit
import GlassLayers
import GlassEditorCore
import GlassEditorUI

/// What the sidebar has selected. Documents and tree nodes share one selection because the list
/// they live in has one.
public enum GlassEditorSidebarSelection: Hashable, Sendable {
    case document(UUID)
    case node(UUID)
}

@MainActor @Observable
public final class GlassEditorWorkspace {
    /// The window this workspace is drawn in, as Show All Windows pictures it
    /// (`GlassEditorWindowPicture.swift`): an `NSWindow` or a `UIWindow`, held weakly.
    @ObservationIgnored weak var pictureWindow: AnyObject?
    @ObservationIgnored var rememberedPicture: CGImage?
    @ObservationIgnored var pictureAsked = false
    /// The open session this workspace was opened from (`GlassOpenSession.id`): a terminal window,
    /// by its folder button. Its orb shows the editor on its ring (D88). Nil when opened otherwise.
    public var openedFrom: String?
    /// Open documents, in the order they were opened — the order the tab list shows.
    public private(set) var documents: [GlassEditorDocument] = []
    public var selection: GlassEditorDocument.ID?
    /// What is selected in the sidebar — a document **or** a file or folder in a project tree.
    ///
    /// One value rather than two, so "a file is selected" and "a document is selected" cannot both
    /// be true and disagree. Selecting a document row keeps `selection` in step, because the detail
    /// pane reads that. Several files at once since 2026-12-23 (`GlassEditorFileSelection.swift`).
    public var sidebarSelections: Set<GlassEditorSidebarSelection> = [] {
        didSet {
            if case .document(let id) = sidebarSelection { selection = id }
        }
    }
    /// The one thing selected; nil for none, or for several.
    public var sidebarSelection: GlassEditorSidebarSelection? {
        get { sidebarSelections.count == 1 ? sidebarSelections.first : nil }
        set { sidebarSelections = newValue.map { [$0] } ?? [] }
    }
    /// Files to delete that need a yes first.
    public internal(set) var pendingDeletion: GlassEditorFileDeletion?
    /// Counts the deletions done, so a list being selected in knows to stop.
    public internal(set) var filesDeleted = 0
    /// Paths being deleted, so a second press doesn't ask for them again.
    @ObservationIgnored var deleting: Set<String> = []
    /// The window's, where moving files to the Trash can be undone.
    @ObservationIgnored weak var filesUndoManager: UndoManager?
    /// Folders the user has opened, by node id. Tracked here rather than left to `OutlineGroup`
    /// because the keyboard has to be able to open and close them, and because a folder is read
    /// from disk the first time it opens — a decision, not a drawing detail.
    public private(set) var expandedNodes: Set<UUID> = []
    /// Open projects — a folder on a machine (see `GlassEditorProject`). Kept beside the documents
    /// rather than owning them: a file can be opened without a project, and every file in a
    /// project is still an ordinary document.
    public private(set) var projects: [GlassEditorProject] = []
    /// The root node of each open project, by project id.
    public private(set) var projectRoots: [GlassEditorProject.ID: GlassEditorProjectNode] = [:]
    /// How each project is reached from this device, decided once when it opens.
    public private(set) var projectReach: [GlassEditorProject.ID: GlassEditorProjectReach] = [:]
    /// How each project's machine is reached — the file system for a project on this device, an
    /// SFTP session for one on another machine. Settled when the project opens, for the same reason
    /// `projectReach` is: neither the folder nor the device moves while the project is open, so
    /// deciding it at every draw would be deciding the same thing repeatedly and giving a view a
    /// choice it has no business making.
    private var projectAccess: [GlassEditorProject.ID: any GlassEditorFileAccess] = [:]
    /// What went wrong, for the one alert this surface has.
    public var message: String?
    /// A folder on another machine this window is waiting for while its connection is made; nil once it opens or
    /// fails. A window connecting showed nothing to say so, and could look like another Editor window come forward
    /// (2026-11-26, the owner's choice: "Say so").
    public internal(set) var opening: GlassEditorOpening?
    /// The window that turned out to have what this one was opening (`GlassEditorRuntime.openFolder`): it is shown,
    /// and this window, which has nothing, closes.
    public internal(set) var supersededBy: UUID?
    /// Whether the find bar is showing, and what it is looking for.
    public var findIsPresented = false
    public var findQuery = ""
    public var replacement = ""
    public var findIsCaseSensitive = false
    public var findUsesRegularExpression = false
    /// Only matches standing as words of their own (`FindQuery.wholeWord`): "red" not inside "bored". The engine had it
    /// from the start and the bar never asked (2026-11-22).
    public var findMatchesWholeWords = false

    /// Shared with every other window: text size, line numbers, wrapping, recents. This window's
    /// own text settings, where it keeps any, are in `windowSettings`.
    public let preferences: GlassEditorPreferences

    /// How access to a picked file or folder is asked for and given back. The system's, except in
    /// a test that counts it.
    @ObservationIgnored var securityScope = GlassEditorSecurityScope.system

    /// Set when a **file** is opened with no project in this window: the sidebar is a project's
    /// tree, and a tree of nothing beside one open file is a column of empty space. Opening a
    /// project clears it again.
    public private(set) var prefersCollapsedSidebar = false

    public init(preferences: GlassEditorPreferences? = nil, defaults: UserDefaults = GlassUITestRun.settingsDefaults) {
        self.preferences = preferences ?? GlassEditorPreferences(defaults: defaults)
    }

    /// Applies the shared appearance to every document this window holds. Called by the view when a
    /// preference changes, because the preferences are a value the window observes rather than an
    /// owner that reaches back into it.
    public func applyAppearance() {
        for document in documents { apply(to: document) }
    }

    private func apply(to document: GlassEditorDocument) {
        // **File over project over window over global.** One funnel, so no surface can apply the
        // levels in a different order than another (`GlassEditorTextOverrides`). The window takes
        // the app's place for everything in it (`GlassEditorWindowSettings`).
        let window = preferences.configuration(basedOn: document.model.configuration).overlaid(by: windowSettings)
        document.model.configuration = GlassEditorTextOverrides.resolve(
            global: window,
            project: projectOverrides(for: document),
            file: document.textOverrides)
        document.model.theme = preferences.theme
        // Only when it differs: the engine redraws every run when its surface is set.
        if document.model.surfaceCondition != textSurface { document.model.updateSurface(textSurface) }
    }

    // MARK: What the text is drawn on

    /// **The switch** for how an editor window shows Opacity on Vision Pro (W32): the theme colour
    /// edge to edge behind the window's columns, and the text on a ground at the same Opacity.
    static let navigationOpacity: GlassNavigationWindowOpacity = .behindColumns

    /// What this window's text is drawn on. On a Mac, an iPad and a phone the theme's own ground,
    /// as it always was (`.opaque`). On Vision Pro Apple's glass, with the theme colour at the
    /// window's Opacity under the text and nothing at 0, described as the SQL editor's is (W32):
    /// the owner, 2026-10-10, "Opacity is essential transparency is essential". The window says
    /// which, because only it knows its Appearance.
    public private(set) var textSurface: SurfaceCondition = .opaque

    /// Every document in this window is drawn on `surface` from now on.
    public func setTextSurface(_ surface: SurfaceCondition) {
        guard surface != textSurface else { return }
        textSurface = surface
        applyAppearance()
    }

    // MARK: This window's own settings

    /// What this window sets for itself over Settings ▸ Editor and Appearance (W23): its glass,
    /// which `GlassLayeredWindow` draws from the environment the window's root passes down, and its
    /// text, which its projects' and files' own settings still sit over. Empty is the window
    /// following every setting.
    public private(set) var windowSettings = GlassWindowOverrides()

    /// Keeps the window's settings with the project it shows, on this device: the runtime's
    /// (`GlassEditorProjectLibrary.setWindowSettings`). Nil in a workspace with no runtime.
    @ObservationIgnored var keepWindowSettings: ((GlassEditorProject.ID, GlassWindowOverrides) -> Void)?

    /// This window's settings, now: every document in it follows at once, and the window's project
    /// keeps them for the next time it opens here.
    public func setWindowSettings(_ settings: GlassWindowOverrides) {
        windowSettings = settings
        applyAppearance()
        if let project = projects.first { keepWindowSettings?(project.id, settings) }
    }

    /// A project arriving in this window brings what its window set last time on this device. A
    /// window that set something itself first — a blank window taking the project — keeps that,
    /// and takes the rest.
    func takeWindowSettings(_ saved: GlassWindowOverrides) {
        setWindowSettings(saved.merging(windowSettings))
    }

    /// The text this window starts every document from: Settings ▸ Editor with the window's own
    /// over it. What a project's "Default" follows in this window.
    public var windowTextConfiguration: GlassEditorConfiguration {
        preferences.configuration(basedOn: GlassEditorConfiguration()).overlaid(by: windowSettings)
    }

    /// Whether this window sets any of the text settings for itself.
    public var setsWindowText: Bool {
        !windowSettings.restricted(to: GlassEditorWindowSettings.textKeys).isEmpty
    }

    /// ⌘+ and ⌘−: the size this window's text follows — its own when it keeps one, else every
    /// window's, Settings ▸ Editor, as it always was. Changing every window's size in a window
    /// that keeps its own changed nothing in front of you.
    public func adjustFontSize(by points: Double) {
        if let own = windowSettings[GlassEditorWindowSettings.fontSize] {
            var settings = windowSettings
            settings[GlassEditorWindowSettings.fontSize] = own + points
            setWindowSettings(settings)
        } else if points > 0 {
            preferences.increaseFontSize()
        } else if points < 0 {
            preferences.decreaseFontSize()
        }
    }

    /// ⌘0, Actual Size, at the same level as ⌘+.
    public func resetFontSize() {
        if windowSettings.sets(GlassEditorWindowSettings.fontSize) {
            var settings = windowSettings
            settings[GlassEditorWindowSettings.fontSize] = GlassEditorConfiguration().fontSize
            setWindowSettings(settings)
        } else {
            preferences.resetFontSize()
        }
    }

    #if DEBUG
    /// Screenshots only (App/GlassDemoMode.swift): Editor Settings opens over this window as it
    /// first appears, once.
    @ObservationIgnored public var demoOpensSettings = false
    #endif

    /// The overrides of the project this document belongs to, if it belongs to one.
    func projectOverrides(for document: GlassEditorDocument) -> GlassEditorTextOverrides? {
        guard let path = document.path else { return nil }
        return project(owning: path)?.textOverrides
    }

    /// What the file inherits when it says nothing of its own — what a settings row calls
    /// "Default", and where that default comes from.
    public func inheritedConfiguration(for document: GlassEditorDocument) -> GlassEditorConfiguration {
        GlassEditorTextOverrides.resolve(
            global: preferences.configuration(basedOn: document.model.configuration).overlaid(by: windowSettings),
            project: projectOverrides(for: document),
            file: nil)
    }

    /// Sets this file's overrides. Not stored: a document holds them while it is open.
    public func setTextOverrides(_ overrides: GlassEditorTextOverrides,
                                 for document: GlassEditorDocument) {
        document.textOverrides = overrides
        apply(to: document)
    }

    /// Sets a project's overrides on this window's copy. The library is updated by the runtime,
    /// which owns the durable list — this keeps the open window in step immediately.
    public func setTextOverrides(_ overrides: GlassEditorTextOverrides,
                                 forProject id: GlassEditorProject.ID) {
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[index].textOverrides = overrides.isEmpty ? nil : overrides
        applyAppearance()
    }

    // MARK: The preview tab

    /// The document opened by a single click, if there is one.
    ///
    /// **The pattern every editor uses**, and the one a user coming from Xcode or VS Code already
    /// has in their hands: clicking a file in the list opens it *provisionally* — one slot, reused
    /// by the next single click, so walking a folder does not leave twenty tabs behind. The file
    /// stays the moment you commit to it: a double click, a keystroke that opens it deliberately,
    /// an edit, or a save.
    ///
    /// One id rather than a flag on each document, because "two documents are both the preview" is
    /// a state that must not be representable.
    public private(set) var previewDocumentID: GlassEditorDocument.ID?

    public func isPreview(_ id: GlassEditorDocument.ID) -> Bool { previewDocumentID == id }

    /// Keeps the document — the other half of the pattern. Idempotent, and called from everywhere
    /// that counts as committing to a file.
    public func makePermanent(_ id: GlassEditorDocument.ID) {
        if previewDocumentID == id { previewDocumentID = nil }
    }

    /// Empties the preview slot for a new occupant, and says where the old one sat so the new tab
    /// takes its place rather than appearing at the end — the tab must not move while you are
    /// clicking down a list.
    ///
    /// An **edited** preview is not evicted: editing is what makes a file worth keeping, so it is
    /// promoted and the new document is appended beside it.
    private func vacatePreviewSlot() -> Int? {
        guard let id = previewDocumentID,
              let index = documents.firstIndex(where: { $0.id == id }) else { return nil }
        previewDocumentID = nil
        guard !documents[index].isDirty else { return nil }
        _ = close(id, force: true)
        return min(index, documents.count)
    }

    // MARK: The open set

    public var selectedDocument: GlassEditorDocument? {
        guard let selection else { return nil }
        return documents.first { $0.id == selection }
    }

    public var hasUnsavedChanges: Bool { documents.contains { $0.isDirty } }

    /// Opens a file, or selects it when it is already open.
    ///
    /// Re-opening a file that is already open must never produce a second copy: two editors over
    /// one file is a way to lose work, and it is the first thing a user does by accident.
    ///
    /// **A picked or dropped file is security-scoped on iOS**, and reading it without asking for
    /// access fails — every file chosen through Open File on a phone, text and pictures alike,
    /// ended at "No Document" (2026-09-23). Access is asked for here and **held while the document
    /// is open**, because saving writes back to the same file; `close` gives it back. A URL that is
    /// not scoped answers false and nothing is held.
    ///
    /// **A folder becomes a project** in this window, rather than "not a file". Which one it is
    /// was decided by what was chosen, not by which command was used to choose it (2026-10-08:
    /// *"we've just asked the user to remember something that can be decided at selection
    /// time"*). Routing a folder to a window of its own is the runtime's job
    /// (`GlassEditorRuntime.open(urls:)`); this is what a window does with one handed to it.
    @discardableResult
    public func open(_ url: URL, asPreview: Bool = false) async -> GlassEditorDocument? {
        if securityScope.isFolder(url) {
            openProject(url)
            return nil
        }
        let scoped = securityScope.start(url)
        let document = await open(path: url.standardizedFileURL.path(percentEncoded: false), asPreview: asPreview)
        if scoped {
            if let document, securityScopedURLs[document.id] == nil {
                securityScopedURLs[document.id] = url
            } else {
                securityScope.stop(url)
            }
        }
        return document
    }

    /// Scoped access held for documents opened from a picker or a drop, returned on close.
    private var securityScopedURLs: [GlassEditorDocument.ID: URL] = [:]

    /// Opens a file on whichever machine its project is on.
    ///
    /// **One method for both**, because after "which machine" there is no second difference: the
    /// same duplicate check, the same encoding work, the same recents list, the same tab. The
    /// machine decides which `GlassEditorFileAccess` the bytes travel through and nothing else.
    @discardableResult
    public func open(path rawPath: String, asPreview: Bool = false) async -> GlassEditorDocument? {
        let path = GlassEditorProject.normalized(rawPath)
        let owner = project(owning: path)
        return await open(path: path,
                          through: owner.flatMap { projectAccess[$0.id] } ?? GlassEditorLocalFileAccess(),
                          machine: owner.flatMap { machineName(of: $0.id) },
                          asPreview: asPreview)
    }

    /// Opens a file with the machine named explicitly — a file on a server with no project around
    /// it, which is what **Edit** in the Files browser opens.
    ///
    /// The access is remembered against the document, because there is no project to look it up
    /// from later and saving has to go back the way the file came. Without that, a file opened
    /// this way would be read over SSH and written to a path on this Mac.
    @discardableResult
    public func open(path rawPath: String,
                     through access: any GlassEditorFileAccess,
                     machine: String?,
                     asPreview: Bool = false,
                     asText: Bool = false,
                     allowLargeRemote: Bool = false) async -> GlassEditorDocument? {
        let path = GlassEditorProject.normalized(rawPath)
        if let existing = documents.first(where: { $0.path == path && $0.machine == machine }),
           !(asText && existing.viewer != nil) {
            selection = existing.id
            // Opening it deliberately keeps it; a single click on a file already previewing
            // leaves it exactly where it is.
            if !asPreview { makePermanent(existing.id) }
            return existing
        }

        // Only this device's file system can be asked this, and only this device's needs to be:
        // a folder on a server fails the read below, which is where its reason comes from.
        if machine == nil {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
                  !isDirectory.boolValue else {
                message = GlassEditorWorkspaceError
                    .notAFile((path as NSString).lastPathComponent).localizedDescription
                return nil
            }
        }
        do {
            let document = try await GlassEditorDocument.open(path: path, through: access,
                                                             machine: machine, asText: asText,
                                                             allowLargeRemote: allowLargeRemote)
            apply(to: document)
            // Into the preview's place when there is one, so the tab does not jump while a user
            // clicks down a file list.
            if asPreview, let slot = vacatePreviewSlot() {
                documents.insert(document, at: slot)
            } else {
                documents.append(document)
            }
            if asPreview { previewDocumentID = document.id }
            // A phone cannot draw a line this long at all — its text view stays blank — so a file
            // that has a picture opens as the picture, with the text one press away (2026-09-23:
            // *"previews only on iOS, that's fine"*).
            if Self.isPhone, document.hasVeryLongLine, previewKind(for: document) != nil {
                previewModes[document.id] = .previewOnly
            }
            if machine != nil { documentAccess[document.id] = access }
            updateLineMarkers()
            selection = document.id
            // Recents are this device's list of files it can reopen. A file on another machine is
            // reopened through its project, so putting it here would offer a path that resolves to
            // nothing the next time the app starts.
            if machine == nil { preferences.noteRecent(URL(filePath: path)) }
            if projects.isEmpty { prefersCollapsedSidebar = true }
            return document
        } catch let error as GlassEditorOpenError {
            // A question, not a failure: the window asks, and `confirmLargeOpen` goes ahead.
            pendingLargeOpen = GlassEditorPendingOpen(path: path, access: access, machine: machine,
                                                      asPreview: asPreview, reason: error)
            return nil
        } catch {
            message = "\((path as NSString).lastPathComponent) could not be opened: \(error.localizedDescription)"
            return nil
        }
    }

    /// Whether this device is a phone, where a very long line opens in Preview.
    static var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    /// How each document with a preview is being shown (`GlassEditorPreviewMode`), text by default.
    public var previewModes: [GlassEditorDocument.ID: GlassEditorPreviewMode] = [:]

    /// The preview a document offers, if any. Viewers offer none: they already are the picture.
    public func previewKind(for document: GlassEditorDocument) -> GlassEditorPreviewKind? {
        guard document.isText else { return nil }
        return GlassEditorPreviewKind.kind(language: document.model.language, fileName: document.url?.lastPathComponent)
    }

    /// What a document's preview may read beside it: its project when it has one, else its folder.
    public func previewRoot(for document: GlassEditorDocument) -> String {
        if let path = document.path, let owner = project(owning: path) { return owner.path }
        return document.path.map { ($0 as NSString).deletingLastPathComponent } ?? "/"
    }

    /// A remote media file that asked before downloading (`GlassEditorOpenError.largeRemoteFile`).
    public private(set) var pendingLargeOpen: GlassEditorPendingOpen?

    /// The user said yes: download it and show it.
    public func confirmLargeOpen() async {
        guard let pending = pendingLargeOpen else { return }
        pendingLargeOpen = nil
        await open(path: pending.path, through: pending.access, machine: pending.machine,
                   asPreview: pending.asPreview, allowLargeRemote: true)
    }

    public func cancelLargeOpen() { pendingLargeOpen = nil }

    /// The not-text screen's **Open as Text**: the same file, decoded after all, in the viewer's
    /// place. Asked for deliberately, so it is the old behaviour on request rather than by accident.
    public func openAsText(_ document: GlassEditorDocument) async {
        guard document.viewer != nil, let path = document.path else { return }
        let access = access(for: document)
        let machine = document.machine
        let index = documents.firstIndex { $0.id == document.id }
        close(document.id, force: true)
        guard let reopened = await open(path: path, through: access, machine: machine, asText: true),
              let index, let now = documents.firstIndex(where: { $0.id == reopened.id }), now != index,
              documents.indices.contains(index) else { return }
        documents.move(fromOffsets: IndexSet(integer: now), toOffset: index)
    }

    /// The project a path belongs to, by the prefix its root shares with it.
    func project(owning path: String) -> GlassEditorProject? {
        projects.first { path == $0.path || path.hasPrefix($0.path + "/") }
    }

    /// The machine a project is on, when it is not this one.
    func machineName(of id: GlassEditorProject.ID) -> String? {
        switch projectReach[id] {
        case .overSSH(let host), .unreachable(let host): host
        case .thisMachine, nil: nil
        }
    }

    /// Where a standalone document's bytes travel, when no project answers for it.
    private var documentAccess: [GlassEditorDocument.ID: any GlassEditorFileAccess] = [:]

    /// How a document's bytes travel: the one it was opened with, or its project's, or this
    /// device's file system. In that order, because a file opened on its own has no project and
    /// falling through to the local disk would write it to the wrong machine.
    public func access(for document: GlassEditorDocument) -> any GlassEditorFileAccess {
        if let access = documentAccess[document.id] { return access }
        guard let path = document.path, let owner = project(owning: path),
              let access = projectAccess[owner.id] else {
            return GlassEditorLocalFileAccess()
        }
        return access
    }

    // MARK: Recovery (2026-11-22)

    /// Where this window's unsaved text is kept against a crash; the runtime's, set as the window is made.
    @ObservationIgnored var recovery: GlassEditorRecovery?

    /// What the window says once it is on screen, so the alert has a window to be shown in: the documents recovery
    /// brought back are found before their window exists (`GlassEditorRuntime.recoverUnsavedDocuments`).
    @ObservationIgnored var noticeOnAppear: String?

    /// Says `noticeOnAppear`, a moment after the window appears, once.
    func sayNoticeOnAppear() async {
        guard let notice = noticeOnAppear else { return }
        noticeOnAppear = nil
        try? await Task.sleep(for: .milliseconds(400))
        message = notice
    }

    /// A document the app last ended without saving, back in this window with its unsaved text: its file again, with
    /// that text over what is on disk, so Undo goes back to the file; or, when the file cannot be read here (gone, or on
    /// another machine), an untitled document holding the text. Unsaved either way, so it is saved or asked about like
    /// any other. Nil when the file already says what the copy says.
    func adoptRecovered(_ record: GlassEditorRecovery.Record) async -> GlassEditorDocument? {
        var document: GlassEditorDocument?
        if record.machine == nil, let path = record.path, FileManager.default.isReadableFile(atPath: path) {
            document = await open(URL(filePath: path))
            if let opened = document, opened.model.text == record.text {
                close(opened.id)
                return nil
            }
        }
        if document == nil {
            let language = LanguageID(rawValue: record.language) ?? .plaintext
            let untitled = GlassEditorDocument.untitled(named: record.name, language: language)
            apply(to: untitled)
            documents.append(untitled)
            selection = untitled.id
            document = untitled
        }
        guard let document else { return nil }
        do {
            try document.model.replaceAllContent(with: record.text, intent: .programmatic)
        } catch {
            return nil
        }
        return document
    }

    @discardableResult
    public func newDocument(language: LanguageID = .plaintext) -> GlassEditorDocument {
        let document = GlassEditorDocument.untitled(named: untitledName(), language: language)
        apply(to: document)
        documents.append(document)
        selection = document.id
        return document
    }

    /// Closes a document. Returns false when it has unsaved changes and `force` was not given, so
    /// the caller can ask first — losing an edit silently is the one thing an editor cannot do.
    @discardableResult
    public func close(_ id: GlassEditorDocument.ID, force: Bool = false) -> Bool {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return true }
        if documents[index].isDirty, !force { return false }
        if let project = documents[index].changesOfProject { repositories[project]?.showsDiffs = false }
        documentAccess[id] = nil
        seenOnReturn[id] = nil
        previewModes[id] = nil
        if let scoped = securityScopedURLs.removeValue(forKey: id) { securityScope.stop(scoped) }
        if previewDocumentID == id { previewDocumentID = nil }
        documents.remove(at: index)
        // Closed, saved or not: its unsaved text is not to come back (`GlassEditorRecovery`).
        recovery?.forget(id)
        updateLineMarkers()
        if selection == id {
            // The neighbour, not the first: closing a tab should leave you where you were looking.
            selection = documents.indices.contains(index) ? documents[index].id : documents.last?.id
        }
        return true
    }

    // MARK: Saving

    /// A save that stopped to ask, because the file changed underneath the editor.
    ///
    /// Held here rather than on the document so the window has exactly one of them to present: two
    /// documents conflicting at once is two questions in a queue, not two dialogs on top of
    /// each other.
    public private(set) var pendingConflict: GlassEditorConflict?

    /// Saves one document, on whichever machine it lives.
    ///
    /// **The check is the same on both.** A local file changes underneath an editor too — a
    /// checkout, a build, another editor — and the tier-1 stat comparison that catches it costs
    /// one `stat` call. Saving over a change without asking is the one failure an editor cannot
    /// come back from, so it is asked about wherever the file is.
    public func save(_ id: GlassEditorDocument.ID) async {
        guard let document = documents.first(where: { $0.id == id }) else { return }
        // Saving a file is committing to it, whatever opened it.
        makePermanent(id)
        await saveChecking(document)
    }

    /// Saves, then closes — but only if the save left the document clean. A save can stop to ask
    /// about a file that changed underneath, or fail; closing anyway lost the edits (2026-09-27).
    /// Returns whether the document closed.
    @discardableResult
    public func saveThenClose(_ id: GlassEditorDocument.ID) async -> Bool {
        await save(id)
        guard let document = documents.first(where: { $0.id == id }), !document.isDirty else {
            return documents.first(where: { $0.id == id }) == nil
        }
        return close(id)
    }

    private func saveChecking(_ document: GlassEditorDocument) async {
        writing.insert(document.id); defer { writing.remove(document.id) }
        let access = access(for: document)
        let check = await document.checkBeforeSaving(through: access)
        switch check.state {
        case .noConflict:
            await write(document, through: access, expecting: check.observed)
        case .remoteChangedLocalClean, .remoteChangedLocalDirty, .indeterminate:
            pendingConflict = GlassEditorConflict(documentID: document.id,
                                                  name: document.displayName,
                                                  machine: document.machine,
                                                  state: check.state,
                                                  observed: check.observed,
                                                  origin: document.model.snapshot.origin)
        }
    }

    // MARK: Coming forward

    /// Documents being saved or re-read. A check that overlaps one would see the editor's own write
    /// as somebody else's, so it stands down.
    private var writing: Set<GlassEditorDocument.ID> = []

    /// The file as it was last looked at on coming forward, per document: proven unchanged, or
    /// already asked about. Switching between windows asks a question once, not every time; a
    /// further change asks again, and a save always checks for itself.
    private var seenOnReturn: [GlassEditorDocument.ID: RemoteStat] = [:]

    /// Looks again at a document's file when its window comes forward, or when it is chosen in the
    /// window (B-X2), and asks — as a save would — if the file changed underneath it. The legacy
    /// SFTP sheet did this on becoming active; the editor that replaced it checked only at save, by
    /// which time the edits were made on a stale copy.
    ///
    /// Asks only on evidence. A file that could not be looked at (the machine not answering, the file
    /// gone) raises nothing here: an interruption every time the window comes forward over a dropped
    /// connection helps nobody, and the save still reports it as `.indeterminate`. A modification time
    /// that moved over the same bytes is not a change, as at save.
    public func checkForOutsideChange(_ id: GlassEditorDocument.ID) async {
        guard pendingConflict == nil, !writing.contains(id),
              let document = documents.first(where: { $0.id == id }),
              document.isText, let baseline = document.session, let path = document.path
        else { return }
        let access = access(for: document)
        guard let now = try? await access.stat(path), now != seenOnReturn[id] else { return }
        let check = await document.check(currentStat: now, through: access)
        // A save or a reload that ran while this looked has moved the baseline, and what this saw
        // may be the editor's own write.
        guard documents.contains(where: { $0.id == id }), !writing.contains(id),
              document.session == baseline, pendingConflict == nil else { return }
        seenOnReturn[id] = now
        guard check.state != .noConflict else { return }
        pendingConflict = GlassEditorConflict(documentID: document.id,
                                              name: document.displayName,
                                              machine: document.machine,
                                              state: check.state,
                                              observed: check.observed,
                                              cause: .cameForward,
                                              origin: document.model.snapshot.origin)
    }

    /// Goes ahead with a save the user was asked about.
    public func resolveConflict(_ resolution: ConflictResolution) async {
        guard let conflict = pendingConflict,
              let document = documents.first(where: { $0.id == conflict.documentID }) else {
            pendingConflict = nil
            return
        }
        let access = access(for: document)
        let authorized = conflict.observed
        pendingConflict = nil
        writing.insert(document.id); defer { writing.remove(document.id) }
        switch resolution {
        case .overwriteRemote:
            // Replacing what was on screen when the question was asked, not whatever is there by
            // the time it is answered.
            await write(document, through: access, expecting: authorized)
        case .discardLocalAndReload:
            do { try await document.reload(through: access) } catch {
                message = "\(document.displayName) could not be re-read: \(error.localizedDescription)"
            }
        case .saveLocalCopy, .keepEditing:
            // Nothing is written. "Save a copy" needs a file panel, which is the view's to raise.
            break
        }
    }

    private func write(_ document: GlassEditorDocument,
                       through access: any GlassEditorFileAccess,
                       expecting: RemoteStat?) async {
        do {
            try await document.save(through: access, expecting: expecting)
            if let path = document.path { refreshRepository(owning: path) }
        } catch {
            message = "\(document.displayName) could not be saved: \(error.localizedDescription)"
        }
    }

    public func save(_ id: GlassEditorDocument.ID, to url: URL) async {
        guard let document = documents.first(where: { $0.id == id }) else { return }
        do {
            try await document.save(to: url)
            preferences.noteRecent(url)
            refreshRepository(owning: url.path(percentEncoded: false))
            updateLineMarkers()
        } catch {
            message = "\(document.displayName) could not be saved: \(error.localizedDescription)"
        }
    }

    /// Saves everything that has a location and is dirty. Reports the ones it could not.
    public func saveAll() async {
        var failures: [String] = []
        for document in documents where document.isDirty {
            guard document.url != nil else { continue }
            let access = access(for: document)
            writing.insert(document.id); defer { writing.remove(document.id) }
            do {
                try await document.save(through: access)
                if let path = document.path { refreshRepository(owning: path) }
            } catch {
                failures.append(document.displayName)
            }
        }
        if !failures.isEmpty {
            message = "These documents could not be saved: \(failures.joined(separator: ", "))."
        }
    }

    // MARK: Find

    public var findQueryValue: FindQuery {
        FindQuery(pattern: findQuery,
                  kind: findUsesRegularExpression ? .regex : .literal,
                  caseSensitive: findIsCaseSensitive,
                  wholeWord: findMatchesWholeWords)
    }

    /// Moves the selection to the next match, wrapping. Nothing happens when there is no match,
    /// which is the honest response to a search that found nothing. A regular expression stopped
    /// for taking too long says so, since "nothing happened" would read as "no match".
    public func findNext(reverse: Bool = false) {
        guard let document = selectedDocument, !findQuery.isEmpty else { return }
        let from = document.model.selectedRange
        let match: Range<Int>?
        do {
            match = reverse
                ? try document.model.previousMatch(of: findQueryValue, before: from.lowerBound)
                : try document.model.nextMatch(of: findQueryValue, after: from.upperBound)
        } catch EditorError.findTookTooLong {
            message = "The search was stopped after a second: this pattern backtracks too much. Simplify it — nested repeats like (a+)+ are the usual cause."
            return
        } catch {
            return
        }
        guard let found = match else { return }
        document.model.reveal(found)
    }

    /// Bumped by each request to put the keyboard in the find field; the bar's field follows it.
    public private(set) var findFocusRequest = 0

    /// ⌘F: the find bar, with the keyboard in its field.
    public func presentFind() {
        findIsPresented = true
        findFocusRequest &+= 1
    }

    /// ⌘G and ⇧⌘G: the next match of the last term, with the bar open to show it, or the bar and
    /// its field when there is no term yet.
    public func findAgain(reverse: Bool = false) {
        guard !findQuery.isEmpty else { presentFind(); return }
        findIsPresented = true
        findNext(reverse: reverse)
    }

    /// Bumped by each request to put the keyboard in the Replace field (⌥⌘F).
    public private(set) var replaceFocusRequest = 0

    /// ⌥⌘F, Edit ▸ Find ▸ Find and Replace…: the find bar, with the keyboard in its Replace field (2026-11-03).
    public func presentFindAndReplace() {
        findIsPresented = true
        replaceFocusRequest &+= 1
    }

    /// ⌘E, Use Selection for Find: what is selected becomes what to find — as written, escaped when the bar finds by
    /// pattern. Nothing selected leaves the term as it was, as TextEdit does.
    public func useSelectionForFind() {
        guard let document = selectedDocument, !document.model.selectedRange.isEmpty,
              let selected = try? document.model.substring(in: document.model.selectedRange) else { return }
        findQuery = findUsesRegularExpression ? NSRegularExpression.escapedPattern(for: selected) : selected
    }

    /// ⌘J, Jump to Selection: the selection scrolled into view.
    public func jumpToSelection() {
        guard let document = selectedDocument else { return }
        document.model.reveal(document.model.selectedRange)
    }

    /// The find bar's Replace, TextEdit's Replace & Find: the match selected (else the next one) becomes the
    /// replacement, as one undo step ("Undo Replace"), and the next match is selected.
    @discardableResult
    public func replaceCurrent() -> Bool {
        guard let document = selectedDocument, !findQuery.isEmpty else { return false }
        do {
            guard let replaced = try document.model.replaceNext(
                of: findQueryValue, with: replacement, after: document.model.selectedRange.lowerBound) else { return false }
            document.model.reveal(replaced.upperBound..<replaced.upperBound)
            findNext()
            return true
        } catch {
            message = "Replace failed: \(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    public func replaceAll() -> Int {
        guard let document = selectedDocument, !findQuery.isEmpty else { return 0 }
        do {
            return try document.model.replaceAll(of: findQueryValue, with: replacement)
        } catch {
            message = "Replace failed: \(error.localizedDescription)"
            return 0
        }
    }

    // MARK: What a window holds

    /// Nothing in it worth keeping: no project and no document, or only the untouched Untitled a
    /// new window opens on (⇧⌘E). A window like that takes the next project opened, rather than a
    /// second window appearing beside an empty one.
    public var isBlank: Bool {
        guard projects.isEmpty, pendingLargeOpen == nil else { return false }
        return documents.isEmpty || isOnlyUntouchedUntitled
    }

    private var isOnlyUntouchedUntitled: Bool {
        guard documents.count == 1, let only = documents.first else { return false }
        return only.hasNeverBeenSaved && !only.isDirty
    }

    /// Lets go of the untouched Untitled before a project takes the window, so the window shows
    /// the project rather than an empty page in front of it. Nothing is lost: it was never typed in.
    func discardUntouchedUntitled() {
        guard isOnlyUntouchedUntitled, let only = documents.first else { return }
        close(only.id)
    }

    /// Whether this window has the folder at `path` open as a project — on this device when
    /// `hostID` is nil, else on that machine. The same folder reached two ways is the same project,
    /// and the reach is what says which machine it is on.
    func holdsProject(at path: String, on hostID: HostID?) -> Bool {
        let wanted = GlassEditorProject.normalized(path)
        return projects.contains { project in
            guard project.path == wanted else { return false }
            if case .thisMachine = projectReach[project.id] { return hostID == nil }
            return hostID != nil && project.hostID == hostID
        }
    }

    // MARK: Projects

    /// Opens a folder as a project on this device.
    ///
    /// The reach is settled here rather than at every draw: whether these files come off a disk or
    /// an SSH connection is a property of where the folder is and where you are, and neither moves
    /// while the project is open.
    ///
    /// **A folder picked from Files keeps its access for as long as the project is open**, and
    /// gives it back when the project closes. The tree is read asynchronously, folder by folder as
    /// they are opened, and every file in it is opened and saved through the same access — so
    /// giving it back as soon as this returned left a project that could read nothing.
    ///
    /// `known` is the project the list already has for this folder, so the window opens **that**
    /// project — its id, name, machine and text settings — rather than a new record for the same
    /// folder. A new one, remembered, replaced the list's name and text settings with the folder's
    /// own and none, and every setting kept by the project's id — its window's (W23) — was lost.
    @discardableResult
    public func openProject(_ url: URL, as known: GlassEditorProject? = nil,
                            access: any GlassEditorFileAccess = GlassEditorLocalFileAccess()) -> GlassEditorProject? {
        let standardized = url.standardizedFileURL
        let scoped = securityScope.start(url)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: standardized.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            if scoped { securityScope.stop(url) }
            message = "\(standardized.lastPathComponent) is not a folder."
            return nil
        }
        // Compared in the same spelling the project is stored in. `URL.path` on a directory keeps
        // its trailing slash, so comparing it against a stored path that has none matched nothing
        // and opened the same folder as a second project every time.
        let wanted = GlassEditorProject.normalized(standardized.path(percentEncoded: false))
        if let existing = projects.first(where: { $0.path == wanted }) {
            // Already held by the project that is open.
            if scoped { securityScope.stop(url) }
            return existing
        }
        var project = GlassEditorProject.local(standardized)
        if let known {
            project = GlassEditorProject(id: known.id, hostID: known.hostID, path: wanted,
                                         displayName: known.displayName, openedAt: known.openedAt,
                                         textOverrides: known.textOverrides)
        }
        projects.append(project)
        if scoped { securityScopedProjects[project.id] = url }
        prefersCollapsedSidebar = false
        let root = GlassEditorProjectNode(name: project.displayName, path: project.path, isDirectory: true)
        projectAccess[project.id] = access
        root.beginLoadingChildrenIfNeeded(using: access)
        projectRoots[project.id] = root
        projectReach[project.id] = .thisMachine
        startRepository(for: project, access: access)
        // Open Recent lists folders too (decided 2026-10-08), so a project is one menu away as a
        // file is. Only this device's: a folder on a server is reopened through Projects.
        preferences.noteRecent(URL(filePath: project.path, directoryHint: .isDirectory))
        return project
    }

    /// Scoped access held for projects opened from a picked folder, given back on close.
    @ObservationIgnored private var securityScopedProjects: [GlassEditorProject.ID: URL] = [:]

    /// Opens a project that already exists — a folder on another machine, or one from the library.
    ///
    /// The local entry point above asks the file system whether the folder is there; here the
    /// **reader** is the only thing that can answer that, so it is not asked twice. A folder that
    /// has gone, or a machine that is not answering, arrives as the root's `loadError` and is shown
    /// on the row rather than swallowed.
    @discardableResult
    public func openProject(_ project: GlassEditorProject,
                            access: any GlassEditorFileAccess,
                            reach: GlassEditorProjectReach) -> GlassEditorProject {
        // The same folder on the same machine is one project. Both halves matter: `/srv/app` on
        // two machines is two projects, and the path alone would merge them.
        if let existing = projects.first(where: {
            $0.path == project.path && $0.hostID == project.hostID
        }) {
            return existing
        }
        projects.append(project)
        prefersCollapsedSidebar = false
        let root = GlassEditorProjectNode(name: project.displayName, path: project.path,
                                          isDirectory: true)
        projectAccess[project.id] = access
        root.beginLoadingChildrenIfNeeded(using: access)
        projectRoots[project.id] = root
        projectReach[project.id] = reach
        startRepository(for: project, access: access)
        return project
    }

    // MARK: New files

    /// Why a new file could not be made, in words that say what to do.
    public enum CreateFileError: LocalizedError, Equatable {
        case invalidName
        case exists(String)

        public var errorDescription: String? {
            switch self {
            case .invalidName: "A file name can't be empty or contain a slash. Choose another name."
            case .exists(let name): "\(name) already exists in this folder. Choose another name."
            }
        }
    }

    /// Creates an empty file in a project folder — on this Mac or on a server, through the same
    /// file access the project was opened with — shows it in the tree and opens it.
    ///
    /// There was no way to start a new file on a server from the editor (2026-09-26). The folder's
    /// own listing is the existence check, not `stat`: `stat` answering nil means "not observed",
    /// and an existing file must never be replaced by a new, empty one.
    @discardableResult
    public func createFile(named rawName: String, inFolder folder: String) async throws -> GlassEditorDocument? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else {
            throw CreateFileError.invalidName
        }
        let folderPath = GlassEditorProject.normalized(folder)
        let path = GlassEditorProject.normalized(folderPath == "/" ? "/" + name : folderPath + "/" + name)
        let owner = project(owning: path)
        let access = owner.flatMap { projectAccess[$0.id] } ?? GlassEditorLocalFileAccess()
        let siblings = try await access.contents(ofDirectory: folderPath)
        guard !siblings.contains(where: { $0.name == name }) else { throw CreateFileError.exists(name) }
        try await access.write(Data(), to: path, expecting: nil)
        refreshFolder(at: folderPath)
        refreshRepository(owning: path)
        return await open(path: path)
    }

    /// Saves a never-saved document into a project folder — on this Mac or on a server — and
    /// adopts that location, so the tab takes the name and the next ⌘S goes there.
    public func saveNewDocument(_ id: GlassEditorDocument.ID, named rawName: String,
                                inFolder folder: String) async throws {
        guard let document = documents.first(where: { $0.id == id }) else { return }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else {
            throw CreateFileError.invalidName
        }
        let folderPath = GlassEditorProject.normalized(folder)
        let path = GlassEditorProject.normalized(folderPath == "/" ? "/" + name : folderPath + "/" + name)
        let owner = project(owning: path)
        let access = owner.flatMap { projectAccess[$0.id] } ?? GlassEditorLocalFileAccess()
        let siblings = try await access.contents(ofDirectory: folderPath)
        guard !siblings.contains(where: { $0.name == name }) else { throw CreateFileError.exists(name) }
        let machine = owner.flatMap { machineName(of: $0.id) }
        try await document.save(toPath: path, through: access, machine: machine)
        makePermanent(id)
        if machine == nil { preferences.noteRecent(URL(filePath: path)) }
        refreshFolder(at: folderPath)
        refreshRepository(owning: path)
        updateLineMarkers()
    }

    /// Every folder a new document could be saved into: each project's root and the folders
    /// already read below it, in tree order, with the project each belongs to.
    public var saveDestinations: [(project: GlassEditorProject, path: String)] {
        var result: [(GlassEditorProject, String)] = []
        func walk(_ node: GlassEditorProjectNode, in project: GlassEditorProject) {
            guard node.isDirectory else { return }
            result.append((project, node.path))
            for child in node.children ?? [] { walk(child, in: project) }
        }
        for project in projects {
            if let root = projectRoots[project.id] { walk(root, in: project) }
        }
        return result.map { (project: $0.0, path: $0.1) }
    }

    /// Re-reads a loaded folder so a change made from here shows in the tree.
    public func refreshFolder(at rawPath: String) {
        guard let folder = folderNode(at: rawPath) else { return }
        folder.invalidate()
        folder.beginLoadingChildrenIfNeeded(using: access(for: folder))
    }

    /// The folder at `path` in an open project, if it has been read.
    func folderNode(at rawPath: String) -> GlassEditorProjectNode? {
        let path = GlassEditorProject.normalized(rawPath)
        func search(_ node: GlassEditorProjectNode) -> GlassEditorProjectNode? {
            if node.path == path { return node }
            for child in node.children ?? [] where child.isDirectory {
                if let found = search(child) { return found }
            }
            return nil
        }
        return projectRoots.values.lazy.compactMap(search).first
    }

    // MARK: The tree, and where "here" is

    /// The node with this id, anywhere in any open project. Only loaded folders are searched: a
    /// folder nobody has opened has no children to find.
    public func node(_ id: UUID) -> GlassEditorProjectNode? {
        func search(_ node: GlassEditorProjectNode) -> GlassEditorProjectNode? {
            if node.id == id { return node }
            for child in node.children ?? [] {
                if let found = search(child) { return found }
            }
            return nil
        }
        for root in projectRoots.values {
            if let found = search(root) { return found }
        }
        return nil
    }

    public func isExpanded(_ id: UUID) -> Bool { expandedNodes.contains(id) }

    /// Opens or closes a folder, reading it the first time it opens through whichever reader its
    /// project was opened with.
    public func setExpanded(_ expanded: Bool, for id: UUID) {
        guard let node = node(id), node.isDirectory else { return }
        if expanded {
            expandedNodes.insert(id)
            node.beginLoadingChildrenIfNeeded(using: access(for: node))
        } else {
            expandedNodes.remove(id)
            // What it hides leaves the selection, so nothing unseen is deleted with the rest.
            func deselect(_ node: GlassEditorProjectNode) {
                for child in node.children ?? [] {
                    sidebarSelections.remove(.node(child.id))
                    deselect(child)
                }
            }
            if !sidebarSelections.isEmpty { deselect(node) }
        }
    }

    /// The machine a node is on when that machine is not this one, as a name to say out loud.
    /// Nil for a file on this device, which is the ordinary case and needs no sentence.
    public func machineOf(_ node: GlassEditorProjectNode) -> String? {
        let owner = projects.first {
            node.path == $0.path || node.path.hasPrefix($0.path + "/")
        }
        guard let owner, let reach = projectReach[owner.id] else { return nil }
        switch reach {
        case .thisMachine: return nil
        case .overSSH(let host), .unreachable(let host): return host
        }
    }

    /// The reader for the project this node belongs to, found by the path prefix its project root
    /// shares with it — which holds because a child's path is built from its parent's. Falls back
    /// to this device's file system, which is what a node with no project is.
    public func access(for node: GlassEditorProjectNode) -> any GlassEditorFileAccess { access(forPath: node.path) }

    func access(forPath path: String) -> any GlassEditorFileAccess {
        let owner = projects.first {
            path == $0.path || path.hasPrefix($0.path + "/")
        }
        guard let owner, let access = projectAccess[owner.id] else {
            return GlassEditorLocalFileAccess()
        }
        return access
    }

    /// The folder the user is in: the selected folder, the **parent** of the selected file, or the
    /// root when exactly one project is open and nothing is selected.
    ///
    /// Choosing a file and asking for something new should put it beside that file — what every
    /// file browser on this platform means by "here". With no projects open at all this is nil, and
    /// New means an untitled document with no home, which is still worth having.
    public var currentFolder: String? {
        let folders = Set(sidebarSelections.compactMap { chosen -> String? in
            guard case .node(let id) = chosen, let node = node(id) else { return nil }
            return node.isDirectory ? node.path : (node.path as NSString).deletingLastPathComponent
        })
        // Several files in one folder are in that folder; in different ones, nowhere in particular.
        if folders.count == 1 { return folders.first }
        if projects.count == 1, let only = projects.first, let root = projectRoots[only.id] {
            return root.path
        }
        return nil
    }

    /// Every project at once — what closing the window means. Projects are a view of a folder,
    /// not work in progress: there is nothing to lose by letting go of them, which is why they need
    /// no separate Close command (2026-09-17).
    public func closeAllProjects() {
        for project in projects { closeProject(project.id) }
    }

    public func closeProject(_ id: GlassEditorProject.ID) {
        // Its Changes tab is about a project that is no longer here.
        for document in documents where document.gitProject == id { close(document.id, force: true) }
        repositories[id] = nil
        if let root = projectRoots[id] { forget(root) }
        projects.removeAll { $0.id == id }
        updateLineMarkers()
        projectRoots[id] = nil
        // Closing the project is what ends the connection it opened. A local reader's close does
        // nothing, so there is no branch here.
        if let access = projectAccess.removeValue(forKey: id) {
            Task { await access.close() }
        }
        projectReach[id] = nil
        if let scoped = securityScopedProjects.removeValue(forKey: id) { securityScope.stop(scoped) }
    }

    /// Drops a closed project's nodes out of the expansion set and the selection, so neither grows
    /// without bound across a session of opening and closing projects.
    func forget(_ root: GlassEditorProjectNode) {
        func walk(_ node: GlassEditorProjectNode) {
            expandedNodes.remove(node.id)
            sidebarSelections.remove(.node(node.id))
            for child in node.children ?? [] { walk(child) }
        }
        walk(root)
    }

    /// What the user calls this project. The folder's own name is the default, not a rule.
    public func rename(_ id: GlassEditorProject.ID, to name: String) {
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        projects[index].displayName = trimmed.isEmpty
            ? (projects[index].path as NSString).lastPathComponent
            : trimmed
    }

    /// Re-reads a project's tree from disk — after a build, a checkout, anything that happened
    /// outside the editor.
    public func refreshProject(_ id: GlassEditorProject.ID) {
        guard let root = projectRoots[id] else { return }
        root.invalidate()
        root.beginLoadingChildrenIfNeeded(using: projectAccess[id] ?? GlassEditorLocalFileAccess())
        repositories[id]?.refresh()
    }

    // MARK: Git

    /// Each open project's git, where its machine has one to run (`GlassEditorFileAccess.gitRunner`).
    public private(set) var repositories: [GlassEditorProject.ID: GlassEditorGitRepository] = [:]

    private func startRepository(for project: GlassEditorProject, access: any GlassEditorFileAccess) {
        guard let runner = access.gitRunner else { return }
        let repository = GlassEditorGitRepository(projectPath: project.path, machine: machineName(of: project.id),
                                                  runner: runner, access: access)
        repositories[project.id] = repository
        repository.refresh()
        updateLineMarkers()
    }

    /// The marks beside each open file's lines (`GlassEditorLineMarker`), one for every text
    /// document in a project with git, started and stopped as documents and projects come and go.
    @ObservationIgnored private var lineMarkers: [GlassEditorDocument.ID: GlassEditorLineMarker] = [:]

    func updateLineMarkers() {
        var wanted: [GlassEditorDocument.ID: (document: GlassEditorDocument, repository: GlassEditorGitRepository,
                                              path: String)] = [:]
        for document in documents where document.isText {
            guard let path = document.path, let owner = project(owning: path),
                  document.machine == machineName(of: owner.id),
                  let repository = repositories[owner.id] else { continue }
            wanted[document.id] = (document, repository, path)
        }
        for (id, marker) in lineMarkers {
            if let still = wanted[id], still.repository === marker.repository, still.path == marker.path { continue }
            marker.stop()
            lineMarkers[id] = nil
        }
        for (id, want) in wanted where lineMarkers[id] == nil {
            let marker = GlassEditorLineMarker(document: want.document, repository: want.repository, path: want.path)
            lineMarkers[id] = marker
            marker.start()
        }
    }

    /// Waits for a document's marks to catch up (tests).
    func lineMarksSettled(_ id: GlassEditorDocument.ID) async {
        await lineMarkers[id]?.settled()
    }

    /// The git of the project a path is in, when it is in a repository.
    public func repository(owning path: String) -> GlassEditorGitRepository? {
        project(owning: GlassEditorProject.normalized(path)).flatMap { repositories[$0.id] }
    }

    /// How a file differs from the last commit, for its row in the tree.
    public func gitChange(at path: String) -> GlassEditorGitChange? {
        repository(owning: path)?.change(atPath: path)
    }

    /// Whether a folder has a changed file anywhere under it.
    public func folderHasGitChanges(_ path: String) -> Bool {
        repository(owning: path)?.folderHasChanges(path) ?? false
    }

    /// Whether a folder has a conflicted file anywhere under it.
    public func folderHasGitConflicts(_ path: String) -> Bool {
        repository(owning: path)?.folderHasConflicts(path) ?? false
    }

    /// What was deleted from a folder: files, and folders whose changes are all deletions.
    public func gitDeletions(in folder: String) -> (files: [String], folders: [String]) {
        repository(owning: folder)?.deletions(in: folder) ?? ([], [])
    }

    /// Whether `.gitignore` leaves a file or folder out.
    public func isGitIgnored(_ path: String) -> Bool {
        repository(owning: path)?.isIgnored(path) ?? false
    }

    /// Asks every project's git again: the window came forward, and anything may have changed
    /// while it was behind — a build, a checkout, a commit in a terminal.
    public func refreshRepositories() {
        for repository in repositories.values { repository.refresh() }
    }

    func refreshRepository(owning path: String) {
        repository(owning: path)?.refresh()
    }

    /// Pulls a project's repository, then reads again every open file the pull changed: one with no
    /// unsaved edits takes the new version at once; one with edits keeps them, and its save asks
    /// which to keep, as for any change made underneath it.
    public func pull(_ projectID: GlassEditorProject.ID) async {
        guard let repository = repositories[projectID] else { return }
        let changed = Set(await repository.pull().map(GlassEditorProject.normalized))
        guard !changed.isEmpty else { return }
        var kept: [String] = []
        for document in documents where document.isText {
            guard let path = document.path, changed.contains(GlassEditorProject.normalized(path)) else { continue }
            if document.isDirty {
                kept.append(document.displayName)
                continue
            }
            writing.insert(document.id)
            do {
                try await document.reload(through: access(for: document))
                seenOnReturn[document.id] = nil
            } catch {
                message = "\(document.displayName) changed in the pull and couldn't be read again: \(error.localizedDescription)"
            }
            writing.remove(document.id)
        }
        updateLineMarkers()
        if !kept.isEmpty {
            message = "The pull changed \(kept.joined(separator: ", ")) too. Your unsaved edits are kept; saving will ask which version to keep."
        }
    }

    /// The project's **Changes** tab: every changed file's lines since the last commit. Opened
    /// once per project and chosen again after that; it reads the lines while it is open.
    @discardableResult
    public func showChanges(of id: GlassEditorProject.ID? = nil) -> GlassEditorDocument? {
        guard let id = id ?? projects.first?.id, let repository = repositories[id],
              repository.state != .notARepository else { return nil }
        if let open = documents.first(where: { $0.changesOfProject == id }) {
            selection = open.id
            repository.refresh()
            return open
        }
        let document = GlassEditorDocument.changes(of: id)
        documents.append(document)
        selection = document.id
        repository.showsDiffs = true
        return document
    }

    /// Which part of each project's Source Control tab is showing, and a commit its History should
    /// show when asked from elsewhere (a line's Blame, a tag).
    public var gitSections: [GlassEditorProject.ID: GlassEditorSourceControlSection] = [:]
    public var gitShownCommits: [GlassEditorProject.ID: String] = [:]
    /// A question the Git menu asked for, which the project's Source Control tab puts.
    public var gitAsks: [GlassEditorProject.ID: GlassEditorGitAsk] = [:]

    /// The project's Source Control tab, at `section`, and at `commit` in History when given.
    @discardableResult
    public func showSourceControl(_ section: GlassEditorSourceControlSection, of id: GlassEditorProject.ID? = nil,
                                  commit: String? = nil) -> GlassEditorDocument? {
        guard let id = id ?? projects.first?.id else { return nil }
        gitSections[id] = section
        if let commit { gitShownCommits[id] = commit }
        let document = showChanges(of: id)
        document?.untitledName = section.title
        return document
    }

    /// A file's Blame or History tab: opened once per file, chosen again after that.
    @discardableResult
    public func showGit(_ page: GlassEditorGitPage, of path: String) -> GlassEditorDocument? {
        let path = GlassEditorProject.normalized(path)
        guard let owner = project(owning: path), let repository = repositories[owner.id],
              repository.state == .ready else { return nil }
        let normalized: GlassEditorGitPage = switch page {
        case .blame: .blame(path)
        case .history: .history(path)
        case .sourceControl: .sourceControl
        }
        if let open = documents.first(where: { $0.gitProject == owner.id && $0.gitPage == normalized }) {
            selection = open.id
            return open
        }
        let name = (path as NSString).lastPathComponent
        let title = switch normalized {
        case .blame: "Blame · \(name)"
        case .history: "History · \(name)"
        case .sourceControl: "Changes"
        }
        let document = GlassEditorDocument.git(normalized, of: owner.id, named: title)
        documents.append(document)
        selection = document.id
        return document
    }

    /// Runs something in a project's git that may change its files — a checkout, a merge, a stash,
    /// a discard, a conflict resolved — then reads again the open files it changed. Whether it worked.
    @discardableResult
    public func git(_ id: GlassEditorProject.ID,
                    _ operation: (GlassEditorGitRepository) async -> Bool) async -> Bool {
        guard let repository = repositories[id] else { return false }
        let worked = await operation(repository)
        await reloadChangedDocuments(in: id)
        return worked
    }

    /// Every open file of the project that changed on disk: one with no unsaved edits takes the new
    /// version at once; one with edits keeps them, and its save asks which to keep — as after a pull.
    func reloadChangedDocuments(in id: GlassEditorProject.ID) async {
        var kept: [String] = []
        for document in documents where document.isText {
            guard let path = document.path, project(owning: path)?.id == id,
                  document.machine == machineName(of: id), !writing.contains(document.id), document.session != nil
            else { continue }
            let access = access(for: document)
            guard let now = try? await access.stat(path) else { continue }
            let check = await document.check(currentStat: now, through: access)
            switch check.state {
            case .remoteChangedLocalClean:
                writing.insert(document.id)
                do {
                    try await document.reload(through: access)
                    seenOnReturn[document.id] = nil
                } catch {
                    message = "\(document.displayName) changed and couldn't be read again: \(error.localizedDescription)"
                }
                writing.remove(document.id)
            case .remoteChangedLocalDirty:
                kept.append(document.displayName)
            case .noConflict, .indeterminate:
                break
            }
        }
        updateLineMarkers()
        if !kept.isEmpty {
            message = "Git changed \(kept.joined(separator: ", ")) too. Your unsaved edits are kept; saving will ask which version to keep."
        }
    }

    /// The machine a path's project is on, nil for this Mac.
    public func machineName(owning path: String) -> String? {
        project(owning: GlassEditorProject.normalized(path)).flatMap { machineName(of: $0.id) }
    }

    /// Whether git can be run where a folder is: this Mac's, or a server's over its project's SSH.
    public func canRunGit(at path: String) -> Bool {
        project(owning: GlassEditorProject.normalized(path)).flatMap { projectAccess[$0.id]?.gitRunner } != nil
    }

    /// Clones a repository into a folder of a project — on this Mac or on a server, with that
    /// machine's own git and keys (2026-10-28) — and shows it in the tree. The new folder's path, or
    /// nil with `message` saying why.
    public func cloneRepository(_ address: String, intoFolder folder: String) async -> String? {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let folderPath = GlassEditorProject.normalized(folder)
        guard let owner = project(owning: folderPath), let access = projectAccess[owner.id],
              let runner = access.gitRunner else {
            message = "Git can't be run where this folder is."
            return nil
        }
        guard let name = GlassEditorGitRepository.cloneName(of: address) else {
            message = "“\(address)” doesn't look like a repository's address. Copy it from the repository's Clone or Code button."
            return nil
        }
        if let siblings = try? await access.contents(ofDirectory: folderPath), siblings.contains(where: { $0.name == name }) {
            message = "There's already something named \(name) in \((folderPath as NSString).lastPathComponent). Move it aside, or clone somewhere else."
            return nil
        }
        let cloner = GlassEditorGitRepository(projectPath: folderPath, machine: machineName(of: owner.id), runner: runner,
                                              access: access)
        guard await cloner.clone(address, named: name) else {
            message = cloner.actionProblem ?? "Git couldn't clone \(address)."
            return nil
        }
        refreshFolder(at: folderPath)
        let path = folderPath == "/" ? "/" + name : folderPath + "/" + name
        refreshRepository(owning: folderPath)
        return path
    }

    /// A changed file, opened from Changes — at `line` of it as it is now, when one was chosen. A
    /// line goes to the provisional tab, as a single click in the tree does, so stepping through
    /// the changes leaves one tab behind rather than one per file.
    public func openChangedFile(_ repositoryPath: String, in id: GlassEditorProject.ID, line: Int? = nil,
                                asPreview: Bool = false) async {
        guard let path = repositories[id]?.absolutePath(repositoryPath) else { return }
        await open(path: path, line: line, asPreview: asPreview)
    }

    /// A file of a project, at `line` (from 1) when given: from Blame, and a diff's lines.
    public func open(path: String, line: Int?, asPreview: Bool = false) async {
        guard let document = await open(path: path, asPreview: asPreview), document.isText, let line else { return }
        let index = min(max(line - 1, 0), max(0, document.model.lineCount - 1))
        let start = document.model.lineRange(ofLine: index).lowerBound
        document.model.reveal(start..<start)
    }

    // MARK: Recents

    /// "Untitled", then "Untitled 2" — never two documents with the same name in one window.
    private func untitledName() -> String {
        let taken = Set(documents.map(\.displayName))
        guard taken.contains("Untitled") else { return "Untitled" }
        var index = 2
        while taken.contains("Untitled \(index)") { index += 1 }
        return "Untitled \(index)"
    }
}

/// An open that stopped to ask, and everything needed to finish it.
public struct GlassEditorPendingOpen {
    public let path: String
    let access: any GlassEditorFileAccess
    public let machine: String?
    let asPreview: Bool
    public let reason: GlassEditorOpenError
}

