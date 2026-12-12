//
//  GlassWidgetBridge.swift
//  Glass Power Tools
//
//  The widgets' side of the app (2026-10-12): it keeps the snapshot the Machines and Active widgets
//  read current, and carries out what a tap on one asks for. Both read the library, so both live
//  here at the composition root, where the library is.
//

import AppIntents
import os
import Observation
import SwiftUI
import WidgetKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import GlassConnectionKit
import GlassConnectionUI
import GlassLayers
import GlassShell
import GlassTerminal
import GlassWidgetData

/// The intents — the widgets' and Shortcuts', Siri's and Spotlight's (D72) — as part of the app.
struct GlassPowerToolsAppIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [GlassWidgetIntents.self] }
}

@MainActor
enum GlassWidgetBridge {
    /// What the bridge asks of the capabilities, given by the composition root, which holds them.
    struct Actions {
        var openWorkgroup: @MainActor (UUID) -> Void
        /// The Mac: a terminal window, in a folder when there is one.
        var newLocalTerminal: @MainActor (URL?, OpenWindowAction) -> Void
        /// The Mac: a tab in the terminal window in front, in a folder.
        var newLocalTerminalTab: @MainActor (URL, OpenWindowAction) -> Void
        /// The Mac: a `.command` script run in a new tab.
        var runInTerminal: @MainActor (URL, OpenWindowAction) -> Void
        var openInEditor: @MainActor ([URL], OpenWindowAction) -> Void
        /// An `ssh://` link.
        var openSSHLink: @MainActor (URL) -> Void
        /// Files to a machine's folder; what happened, in a sentence.
        var sendFiles: GlassAppServices.SendFiles
        /// A terminal continued from another device in its tmux session.
        var continueTerminal: @MainActor (_ server: UUID, _ tmux: String) -> GlassTerminalContinuation
        /// The Mac: a local terminal window attached to this Mac's tmux session.
        var attachLocalTerminal: @MainActor (_ tmux: String, OpenWindowAction) -> Void
        /// The saved workgroups, for the snapshot (Shortcuts and Siri name them).
        var workgroups: @MainActor () -> [GlassWidgetSnapshot.Workgroup]
        /// The database's saved queries, for the snapshot: names and databases, never SQL.
        var savedQueries: @MainActor () -> [GlassWidgetSnapshot.SavedQuery]
        /// A saved query into a new SQL tab: the connection to connect when none is live, else nil.
        var openSavedQuery: @MainActor (UUID) -> UUID?
        /// Terminal profiles into the terminal's Terminal Themes; what happened, in words.
        var importTerminalThemes: @MainActor ([URL]) async -> String
    }

    private static var started = false
    private static var actions: Actions?
    private static weak var model: GlassShellModel?

    /// Carries out every intent's request from now on — a widget's tap, Shortcuts, Siri, Spotlight;
    /// any that launched the app first included — and keeps the snapshot current for as long as the
    /// app runs.
    static func start(model: GlassShellModel, actions: Actions) {
        guard !started else { return }
        started = true
        self.actions = actions
        self.model = model
        GlassWidgetRequests.shared.handle { carryOut($0, model: model) }
        // Answered in place, for Shortcuts to say: a connection that may need its host trusted,
        // which the Connections window asks about.
        GlassAppServices.shared.sendFiles = { files, machine, folder in
            ensureLibrary()
            return try await actions.sendFiles(files, machine, folder)
        }
        Task { await keepSnapshotCurrent(model: model) }
        takeExternalRequests()
        Task { await GlassSpotlight.retireDefaultIndex() }
        // The search index and Siri's names follow the setting, both ways, as soon as it changes.
        updateSearch(force: false)
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { searchSettingMayHaveChanged() }
        }
        // What the Finder's toolbar button or a Quick Action left in the App Group, whenever the
        // app comes forward — which is how they bring it forward.
        NotificationCenter.default.addObserver(forName: becameActive, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { takeExternalRequests() }
        }
    }

    #if os(macOS)
    private static let becameActive = NSApplication.didBecomeActiveNotification
    #else
    private static let becameActive = UIApplication.didBecomeActiveNotification
    #endif

    /// Machines and workgroups in the system's search, as Settings ▸ Privacy says (D72): indexed
    /// when the library changes, and again — or cleared — when the setting does.
    private static var searchShown: Bool?

    /// Settings ▸ Privacy ▸ Show Machines in Search.
    private static var searchSetting: Bool {
        GlassUITestRun.settingsDefaults.bool(forKey: GlassSpotlight.settingKey)
    }

    /// Any setting changed; when it was this one, the snapshot says so at once — the entity queries,
    /// in the app or the widget extension, read it there before offering Siri a name — and the
    /// write tells Siri to ask again (`write`), which updates the index too.
    private static func searchSettingMayHaveChanged() {
        guard searchSetting != searchShown else { return }
        if let model { write(snapshot(model: model)) }
        updateSearch(force: false)
    }

    private static func updateSearch(_ snapshot: GlassWidgetSnapshot? = GlassWidgetStore.read(), force: Bool = true) {
        let enabled = searchSetting
        guard force || enabled != searchShown else { return }
        searchShown = enabled
        Task { await GlassSpotlight.update(snapshot, enabled: enabled) }
    }

    /// The share extension's copies, once sent: the request's own staging folder goes.
    private static func removeStaged(_ files: [URL]) {
        guard let staging = GlassExternalRequests.stagingFolder()?.standardizedFileURL.path else { return }
        for folder in Set(files.map { $0.deletingLastPathComponent().standardizedFileURL })
        where folder.path.hasPrefix(staging + "/") {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    /// What a request did, said where the person is: an alert on the Mac.
    private static func say(_ message: String, title: String = "Send to a Machine") {
        #if os(macOS)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        NSApp.activate()
        alert.runModal()
        #else
        GlassWidgetBridgeLog.logger.notice("\(message, privacy: .private)")
        #endif
    }

    /// Requests extensions left for the app (`GlassExternalRequests`), carried out as Siri's are.
    private static func takeExternalRequests() {
        for request in GlassExternalRequests.take() { GlassWidgetRequests.shared.post(request) }
        GlassExternalRequests.clearStaleStaging()
    }

    static func carryOut(_ request: GlassWidgetRequest, model: GlassShellModel) {
        switch request {
        case let .connect(machine, service):
            ensureLibrary()
            model.connect(hostID: HostID(rawValue: machine), endpointID: EndpointID(rawValue: service))
        case .showMachine(let machine):
            showLibrary()
            model.hostToShow = HostID(rawValue: machine)
        case .showActive:
            showLibrary()
            model.showActiveConnections()
        case .showAllWindows:
            #if os(macOS)
            GlassWindowOpener.shared.perform { GlassShowAllWindows.toggle?($0) }
            #elseif os(visionOS)
            GlassWindowOpener.shared.perform { GlassShowAllWindows.presentOverview(openWindow: $0) }
            #else
            GlassShowAllWindows.presentOverview()
            #endif
        case .openWorkgroup(let workgroup):
            ensureLibrary()
            actions?.openWorkgroup(workgroup)
        case .openSavedQuery(let query):
            // The database asks for passwords and says what failed from the library's window.
            ensureLibrary()
            if let connection = actions?.openSavedQuery(query) {
                let endpoint = EndpointID(rawValue: connection)
                if let host = model.host(owningEndpoint: endpoint) {
                    model.connect(hostID: host.id, endpointID: endpoint)
                }
            }
        case .newLocalTerminal(let folder):
            GlassWindowOpener.shared.perform { actions?.newLocalTerminal(folder, $0) }
        case .newLocalTerminalTab(let folder):
            GlassWindowOpener.shared.perform { actions?.newLocalTerminalTab(folder, $0) }
        case .runInTerminal(let script):
            GlassWindowOpener.shared.perform { actions?.runInTerminal(script, $0) }
        case .openInEditor(let urls):
            GlassWindowOpener.shared.perform { actions?.openInEditor(urls, $0) }
        case .openSSHLink(let link):
            ensureLibrary()
            actions?.openSSHLink(link)
        case .importTerminalThemes(let profiles):
            Task { @MainActor in
                guard let message = await actions?.importTerminalThemes(profiles), !message.isEmpty else { return }
                Self.say(message, title: "Terminal Themes")
            }
        case let .sendFiles(files, machine, folder):
            // From the Mac's share extension: sent as Shortcuts' Send Files is, then said.
            Task { @MainActor in
                defer { Self.removeStaged(files) }
                ensureLibrary()
                let message: String
                do {
                    message = try await actions?.sendFiles(files, machine, folder) ?? "Glass Power Tools could not send the files."
                } catch {
                    message = error.localizedDescription
                }
                Self.say(message)
            }
        case let .continueSession(endpoint, tmux):
            // Handoff names the service; this device's library knows its machine (D26).
            guard let host = model.host(owningEndpoint: EndpointID(rawValue: endpoint)) else {
                GlassWidgetBridgeLog.logger.notice("A continued session names a service this library does not have")
                return
            }
            // A terminal in tmux continues in that session: the tab showing it, or one attached.
            if let tmux, host.services.contains(where: { $0.endpointID.rawValue == endpoint && $0.kind == .ssh }) {
                switch actions?.continueTerminal(endpoint, tmux) {
                case .revealed:
                    break
                case .attachLocally(let name):
                    GlassWindowOpener.shared.perform { actions?.attachLocalTerminal(name, $0) }
                case .connecting, nil:
                    ensureLibrary()
                }
                return
            }
            ensureLibrary()
            model.connect(hostID: host.id, endpointID: EndpointID(rawValue: endpoint))
        }
    }

    /// The Connections window, brought forward or opened.
    private static func showLibrary() {
        #if os(macOS)
        if !GlassLibraryWindows.bringForward() { GlassWindowOpener.shared.perform { $0.openConnections() } }
        #elseif os(visionOS)
        // The one Connections window, brought forward (`openConnections`).
        GlassWindowOpener.shared.perform { $0.openConnections() }
        #endif
    }

    /// A Connections window to carry a connection out: the capabilities run their requests — and
    /// ask for passwords and host trust — from its views. With only terminal windows open, a widget's
    /// Connect waited for a library window that never came (found building D72, 2026-10-13). One
    /// already open stays where it is.
    private static func ensureLibrary() {
        #if os(macOS)
        if !GlassLibraryWindows.isOpen { GlassWindowOpener.shared.perform { $0.openConnections() } }
        #elseif os(visionOS)
        GlassWindowOpener.shared.perform { $0.openConnections() }
        #endif
    }

    /// What the widgets, Shortcuts and Siri read: the library's machines and Active, the
    /// terminal's workgroups and the database's saved queries.
    private static func snapshot(model: GlassShellModel) -> GlassWidgetSnapshot {
        var snapshot = model.widgetSnapshot()
        snapshot.workgroups = actions?.workgroups() ?? []
        snapshot.savedQueries = actions?.savedQueries() ?? []
        snapshot.showsNamesInSearch = searchSetting
        return snapshot
    }

    /// How long a quiet library goes before the snapshot is written anyway: a running session's
    /// count changes where nothing observable says so.
    static let refreshInterval: Duration = .seconds(60)

    private static func keepSnapshotCurrent(model: GlassShellModel) async {
        while !Task.isCancelled {
            write(snapshot(model: model))
            await nextChange(in: model, orAfter: refreshInterval)
            // A burst of changes — a workgroup opening six terminals — is one write.
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// Writes the snapshot when it changed, and only then wakes the widgets and tells Siri and
    /// Shortcuts the names their phrases can use.
    static func write(_ snapshot: GlassWidgetSnapshot) {
        do {
            if try GlassWidgetStore.write(snapshot) {
                WidgetCenter.shared.reloadAllTimelines()
                GlassPowerToolsShortcuts.updateAppShortcutParameters()
                updateSearch(snapshot)
            }
        } catch {
            GlassWidgetBridgeLog.logger.error("The widgets' snapshot could not be written: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Returns when anything the snapshot is built from changes, or after `timeout`.
    private static func nextChange(in model: GlassShellModel, orAfter timeout: Duration) async {
        let gate = Gate()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            gate.continuation = continuation
            withObservationTracking {
                _ = snapshot(model: model)
            } onChange: {
                Task { @MainActor in gate.open() }
            }
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                gate.open()
            }
        }
    }

    /// Opened once, by whichever comes first.
    private final class Gate {
        var continuation: CheckedContinuation<Void, Never>?
        func open() {
            continuation?.resume()
            continuation = nil
        }
    }
}

extension GlassWidgetBridge {
    enum SendError: LocalizedError {
        case notInLibrary

        var errorDescription: String? {
            switch self {
            case .notInLibrary: "That machine is no longer in your library, or has no Terminal service to send through."
            }
        }
    }
}

enum GlassWidgetBridgeLog {
    static let logger = Logger(subsystem: "sh.glas", category: "widgets")
}

/// The library window's `openWindow`, for opening windows from outside any window
/// (`GlassWindowOpener`); every other kind of window registers its own.
struct GlassWidgetLibraryOpener: ViewModifier {
    func body(content: Content) -> some View {
        content.glassRegistersWindowOpener()
    }
}
