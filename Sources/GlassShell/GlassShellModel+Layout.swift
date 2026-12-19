//
//  GlassShellModel+Layout.swift
//  Glass Power Tools — GlassShell
//
//  The shared layout in the library (phase 1, 2026-11-22): what this device has open, gathered from every capability
//  and published whenever it changes; the other devices' windows, for Active. Plan:
//  memory-bank/tasks/2026-11/2026-11-21_shared-layout.md.
//

import Foundation
import Observation
import GlassConnectionKit
import GlassLayers

public extension GlassShellModel {
    /// The setting: this device's windows in the layout, and the other devices' in Active. On unless turned off.
    static let sharesLayoutKey = "com.glasspowertools.layout.sharesWindows"

    static var sharesLayout: Bool {
        (GlassUITestRun.settingsDefaults.object(forKey: sharesLayoutKey) as? Bool) ?? true
    }

    /// Starts the shared layout's sync through `backend`: CloudKit in the app, a store in memory in a test.
    func enableLayoutSync(_ backend: any GlassLayoutSyncBackend) {
        guard layoutSync == nil else { return }
        let sync = GlassLayoutSync(
            backend: backend,
            snapshot: { [weak self] in self?.layoutSnapshot() },
            loadPublished: { [weak self] in self?.layoutPublished ?? [] },
            savePublished: { [weak self] in self?.layoutPublished = $0 },
            device: { [weak self] in (self?.thisDeviceKey ?? "", self?.deviceName ?? "") })
        layoutSync = sync
        Task { [weak self] in
            try? await backend.subscribeToChanges()
            self?.listenForLayoutChanges()
        }
        watchLayout()
        keepLayoutPresence()
    }

    /// The setting changed: this device's windows go into the layout or leave it.
    func layoutSettingChanged() {
        layoutSync?.publishSoon(after: .zero)
        keepLayoutPresence()
    }

    /// The layout's sync in a few words, as the library's is said (`catalogSyncStatusDescription`).
    static func layoutStatusDescription(_ status: GlassCatalogSyncStatus) -> String {
        switch status {
        case .idle: "Waiting to sync"
        case .syncing: "Syncing…"
        case .synced(let date): "Synced \(date.formatted(date: .omitted, time: .shortened))"
        case .unavailable(let reason, _): reason
        case .failed(let message): "Not synced — \(message)"
        }
    }

    /// Every other device's open windows with their tabs: what Active lists under the machines that confirm them
    /// (`GlassActiveLayout`, 2026-12-02), and what a window here holding the same tmux sessions is called there (the
    /// owner, 2026-12-01: "not the name assigned to them on Mac"). Nothing while the setting is off, and nothing while
    /// iCloud refuses the layout (its record type not yet in production): no device's window reaches the account then,
    /// so every window keeps its own name.
    func layoutWindowsElsewhere() -> [GlassLayoutWindowElsewhere] {
        #if DEBUG
        if let demoWindowsElsewhere { return demoWindowsElsewhere }
        #endif
        guard Self.sharesLayout, let account = layoutSync?.account else { return [] }
        return account.openWindows(elsewhereThan: thisDeviceKey)
    }
}

extension GlassShellModel {
    /// What every capability has open here; nil while any can't say yet. With the setting off, nothing: this device's
    /// windows leave the layout.
    ///
    /// Nil too while this device's preferences couldn't be read (locked, damaged, or from a newer build): its device id
    /// is then a stand-in made for this run, and windows published under it would be another device's to every device,
    /// this one included, and nothing would ever close them (the ghosts, 2026-12-01).
    func layoutSnapshot() -> GlassLayoutSnapshot? {
        guard isLoaded, !preferencesReadOnly else { return nil }
        guard Self.sharesLayout else { return GlassLayoutSnapshot(windows: []) }
        return registry.layoutSnapshot()
    }

    /// Tells the capabilities which windows this device has open, as the layout knows them: a Mac's terminal keeps
    /// them on its own machine, where every device asking what runs there reads them (2026-12-02). Nothing while the
    /// windows can't be said yet; each capability leaves alone what it has kept already.
    func keepLayoutPresence() {
        guard let snapshot = layoutSnapshot() else { return }
        registry.layoutPresenceChanged(device: thisDeviceKey, windows: snapshot.windows.map(\.id))
    }

    /// A tab not kept in tmux, under its machine in Active: "Not in tmux · Opens only on Mac" — the device whose app it
    /// lives in, which alone can show it.
    func layoutDetail(of tab: GlassLayoutTab) -> String {
        // Its device is its row's icon (2026-12-02); the line says why it doesn't open here.
        "Not in tmux · Opens only on \(tab.shellDeviceName ?? "its device")"
    }

    /// Publishes a moment after anything a snapshot reads changes, and watches again.
    func watchLayout() {
        withObservationTracking {
            _ = layoutSnapshot()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.layoutSync?.publishSoon()
                self?.keepLayoutPresence()
                // Watched again after a second: a terminal printing changes its title many times a second, and each
                // change needn't build the snapshot again to be noticed.
                try? await Task.sleep(for: .seconds(1))
                self?.watchLayout()
            }
        }
    }

    /// Reads the layout again whenever iCloud says something changed elsewhere: the same notice the library's sync
    /// hears (every push in the container is one).
    func listenForLayoutChanges() {
        guard layoutChangesTask == nil else { return }
        layoutChangesTask = Task { [weak self] in
            guard let notices = self.map({ GlassRemoteChangeReceiver.notices(for: $0) }) else { return }
            for await notice in notices {
                // A push waits until this is done with its notice, as for the library's sync.
                defer { notice.delivery?.release() }
                // Gone: what is queued is let go, and the stream ends at the next notice.
                guard let self, !Task.isCancelled else { continue }
                guard notice.isAddressed(to: self) else { continue }
                await layoutSync?.synchronize()
            }
        }
    }
}
