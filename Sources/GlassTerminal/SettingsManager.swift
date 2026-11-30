//
//  SettingsManager.swift
//  glas.sh
//
//  Manages application settings persistence
//

import SwiftUI
import GlassShell
import GlassTerminalEmulator
import Foundation
import GlassLayers
import Observation
import os
import Security
#if canImport(CryptoKit)
import CryptoKit
#endif
import GlassSSHTransport
import GlasSecretStore

struct SSHKeyLifecycleStore {
    let retrieve: (UUID) throws -> SSHKeyMaterial?
    let delete: (UUID) throws -> Void
    let restore: (UUID, SSHKeyMaterial) throws -> Void
    let addIfAbsent: (UUID, SSHKeyMaterial) throws -> Bool
    let verifiesLegacySecureEnclaveBacking: (UUID, SSHKeyMaterial) throws -> Bool
    let hasAnyArtifacts: (UUID) throws -> Bool

    init(
        retrieve: @escaping (UUID) throws -> SSHKeyMaterial?,
        delete: @escaping (UUID) throws -> Void,
        restore: @escaping (UUID, SSHKeyMaterial) throws -> Void,
        addIfAbsent: @escaping (UUID, SSHKeyMaterial) throws -> Bool,
        verifiesLegacySecureEnclaveBacking: @escaping (UUID, SSHKeyMaterial) throws -> Bool = { _, _ in false },
        hasAnyArtifacts: ((UUID) throws -> Bool)? = nil
    ) {
        self.retrieve = retrieve
        self.delete = delete
        self.restore = restore
        self.addIfAbsent = addIfAbsent
        self.verifiesLegacySecureEnclaveBacking = verifiesLegacySecureEnclaveBacking
        self.hasAnyArtifacts = hasAnyArtifacts ?? { keyID in
            try retrieve(keyID) != nil
        }
    }

    static let live = SSHKeyLifecycleStore(
        retrieve: { keyID in
            do {
                return try KeychainManager.retrieveSSHKey(for: keyID)
            } catch SecretStoreError.notFound {
                return nil
            }
        },
        delete: { keyID in try KeychainManager.deleteSSHKey(for: keyID) },
        restore: { keyID, material in
            guard let privateKey = material.privateKey.toUTF8String() else {
                throw SecretStoreError.encodingFailed
            }
            let passphrase = material.passphrase?.toUTF8String()
            try KeychainManager.saveSSHKey(privateKey, passphrase: passphrase, for: keyID)
        },
        addIfAbsent: { keyID, material in
            try SSHKeyKeychainStore.addIfAbsent(
                privateKey: material.privateKey,
                passphrase: material.passphrase,
                for: keyID,
                config: KeychainManager.config
            )
        },
        verifiesLegacySecureEnclaveBacking: { keyID, material in
            try SSHKeyKeychainStore.verifiesLegacySecureEnclaveBacking(
                material,
                for: keyID,
                config: KeychainManager.config
            )
        },
        hasAnyArtifacts: { keyID in
            try SSHKeyKeychainStore.hasAnyArtifacts(
                for: keyID,
                config: KeychainManager.config
            )
        }
    )
}

enum SSHKeyDeletionPhase: String, Codable, Equatable {
    case prepared
    case metadataRemoved
    case recoveryRequired
}

struct SSHKeyDeletionJournal: Codable, Equatable {
    static let currentVersion = 1
    static let maximumEntries = 16
    static let maximumReferencedServers = 512
    static let maximumEncodedBytes = 64 * 1024

    struct Entry: Codable, Equatable {
        let key: StoredSSHKey
        let referencedServerIDs: [UUID]
        let createdAt: Date
        var phase: SSHKeyDeletionPhase
        var recoveryMessage: String?
    }

    let version: Int
    var entries: [Entry]
}

enum SettingsPersistenceError: LocalizedError {
    case invalidSSHKeyCatalog
    case readbackMismatch
    case rollbackFailed
    case invalidSSHKeyDeletionJournal
    case secretDeletionUnverified
    case sshKeyDeletionRecoveryRequired

    var errorDescription: String? {
        switch self {
        case .invalidSSHKeyCatalog:
            return "The persisted SSH key catalog is malformed, unreadable, or too large. No key changes were made."
        case .readbackMismatch:
            return "The SSH key catalog could not be verified after saving."
        case .rollbackFailed:
            return "The SSH key operation failed and its metadata or credential rollback could not be verified."
        case .invalidSSHKeyDeletionJournal:
            return "SSH key deletion recovery data is invalid. Keep the app data intact and contact support before deleting another key."
        case .secretDeletionUnverified:
            return "The SSH key secret deletion could not be verified. The recovery record was retained."
        case .sshKeyDeletionRecoveryRequired:
            return "An interrupted SSH key deletion was recovered conservatively. Review server key assignments and retry the deletion."
        }
    }
}

@MainActor
@Observable
class SettingsManager {
    private static let appearanceSchemaVersionKey = "appearanceSchemaVersion"
    private static let currentAppearanceSchemaVersion = 2
    private static let maximumScrollbackLines = 100_000
    static let maximumSSHKeyCatalogBytes = 1024 * 1024

    var currentTheme: TerminalTheme = .default
    var themeLibrary: TerminalThemeLibrary = .initial(at: .distantPast)
    private(set) var themeLibraryLoadError: String?
    var snippets: [CommandSnippet] = []
    var autoReconnect: Bool = true
    var confirmBeforeClosing: Bool = true
    var saveScrollback: Bool = true
    var maxScrollbackLines: Int = 10000
    var initialTerminalColumns: Int = TerminalGeometry.default.columns
    var initialTerminalRows: Int = TerminalGeometry.default.rows
    // Device-local paths deliberately stay out of portable iCloud preferences.
    var localShell: String = ""
    var localWorkingDirectory: String = ""
    /// D47: local terminals run in this Mac's tmux, so quitting or updating the app leaves them running.
    var localTmux: Bool = false
    /// Agent tabs (phase 2): agents may open and drive tabs from a tab allowed to coordinate. Off until turned on.
    var agentTabs: Bool = false
    var bellEnabled: Bool = false
    var visualBell: Bool = true
    var hostKeyVerificationMode: String = HostKeyVerificationMode.ask.rawValue
    var sshKeys: [StoredSSHKey] = []
    private(set) var sshKeyCatalogLoadError: SettingsPersistenceError?
    private(set) var sshKeyDeletionRecoveryError: String?
    var cursorStyle: String = "Block"
    var blinkingCursor: Bool = true
    /// When a printed path's file shows over a Mac terminal by itself (2026-10-16): the pointer
    /// resting on it by default; This Window can say otherwise.
    var pathPreviews: TerminalPathPreviews = .mouseover
    /// What resizing a terminal's window does (D75, 2026-10-16): its rows and columns follow it
    /// (as always, the default), or they stay and its text scales. This Window and the window's bar
    /// can say otherwise for one window.
    var whenResized: TerminalResizeBehavior = .changeGrid
    /// What surrounds the person in Focus Mode on Vision Pro (2026-10-26): an environment's
    /// identifier (`FocusEnvironment`). This Window can say otherwise for one window.
    var focusEnvironment: String = FocusEnvironment.defaultID
    /// The scheme from the Terminal Themes folder All Terminals draw with (`TerminalSchemeLibrary`,
    /// 2026-10-28), by its identifier; nil for your theme (`currentTheme`). This Window can say
    /// otherwise for one window.
    var terminalScheme: UUID?
    /// Focus Mode opening all the way around the person, instead of partway with the Digital Crown
    /// to dial it in (the owner, 2026-10-26: "Leave immersion to the user … [ ] Open Immersed").
    /// The Crown still brings the room back either way. Off by default, as Focus Mode always opened.
    var focusOpensImmersed: Bool = false
    /// How loud a room's own sounds are in Focus Mode, 0 (none) to 1 (2026-10-27: the living rooms'
    /// city, fans and clock, `FocusRoomSounds`).
    var focusEnvironmentSound: Double = 0.7
    /// Apple Intelligence explaining an error the output shows, with a fix to review (2026-10-04).
    /// On by default; off here, or from the card itself (the owner, 2026-10-14: "a need to pause on
    /// device AI suggestions … it's monitoring the output of an eval").
    var errorSuggestions: Bool = true
    /// The font's size grows and shrinks with the system's text size on an iPhone, an iPad and
    /// Vision Pro (`GlassSystemTextSize`; the owner, 2026-10-19). On by default. This device's, as
    /// its text size is: it stays out of the portable iCloud preferences.
    var fontFollowsSystemTextSize: Bool = true
    /// A paste of text a terminal program wrapped to fit its window has its lines joined again
    /// (`TerminalWrappedPaste`; the owner, 2026-10-19). The paste review's checkbox sets it, and it
    /// is on until someone turns it off there. This device's.
    var joinsWrappedPastes: Bool = true
    /// The one layering state (Stage 1's `GlassLayerStore`). glas.sh's three appearance settings
    /// are views over it so the terminal canvas, the shell's windows and Settings → Appearance all
    /// read and write the same values; nothing here persists a second copy.
    let layers: GlassLayerStore
    var glassFrost: String {
        get { layers.state.material.rawValue }
        set { layers.state.material = GlassLayerMaterial(rawValue: newValue) ?? GlassLayerState.default.material }
    }
    /// Theme-color coverage. Zero leaves the terminal canvas fully transparent.
    var windowOpacity: Double {
        get { layers.state.effectiveOpacity }
        set {
            layers.state.opacity = Self.unitValue(newValue)
        }
    }
    /// Strength of the independently composited system blur layer.
    var blurBackground: Double {
        get { layers.state.frost }
        set { layers.state.frost = Self.unitValue(newValue) }
    }
    var interactiveGlass: Bool = true
    var glassTint: String = "None"
    /// Compatibility alias for the short-lived glass redesign schema.
    var backgroundFill: Double {
        get { windowOpacity }
        set { windowOpacity = newValue }
    }
    var layoutPresets: [LayoutPreset] = []
    var tailscaleTailnet: String = ""
    private(set) var iCloudSyncEnabled: Bool = true
    private(set) var iCloudSyncStatusText: String = "Waiting to sync"
    private var hasLoadedPersistentState = false
    private var isApplyingICloudPayload = false
    private var iCloudSyncConfigured = false
    private var iCloudConfigurationTask: Task<Void, Never>?
    private var iCloudPushTask: Task<Void, Never>?
    private var iCloudSyncDirty = false
    private var iCloudRetryAttempt = 0
    private let settingsDefaults: UserDefaults
    private let sshKeyDefaults: UserDefaults
    private let sshKeyLifecycleStore: SSHKeyLifecycleStore
    private let sshKeyCatalogWriter: (Data) -> Void
    /// D26: where key records live. Defaults to the pre-D26 defaults store; the runtime attaches
    /// the Keychain one in production.
    var sshKeyCatalogStore: SSHKeyCatalogStore
    private let iCloudSettingsSyncService: ICloudSettingsSyncService
    private let workgroupsSyncService: GlassSettingsSyncService<ICloudWorkgroupsPayload>
    private var workgroupsSyncStarted = false

    init(
        loadImmediately: Bool = true,
        settingsDefaults: UserDefaults? = nil,
        sshKeyDefaults: UserDefaults? = nil,
        sshKeyLifecycleStore: SSHKeyLifecycleStore? = nil,
        sshKeyCatalogWriter: ((Data) -> Void)? = nil,
        iCloudSettingsSyncService: ICloudSettingsSyncService? = nil,
        workgroupsSyncService: GlassSettingsSyncService<ICloudWorkgroupsPayload>? = nil,
        layers: GlassLayerStore? = nil
    ) {
        // The person's own store, or the run's own suite while a UI test drives the app: a UI run
        // on the Mac wrote its themes and preferences into the real store (W35, 2026-10-11).
        let resolvedSettingsDefaults = settingsDefaults ?? GlassUITestRun.settingsDefaults
        self.settingsDefaults = resolvedSettingsDefaults
        // Without an injected store (tests, previews) the layer state lives in the same suite as
        // the rest of the settings, and the store performs glas.sh's one-time key migration from
        // that suite; `migrateLegacyAppearanceIfNeeded` only consumes the keys afterwards.
        self.layers = layers ?? GlassLayerStore(defaults: resolvedSettingsDefaults, legacyDefaults: [resolvedSettingsDefaults])
        let resolvedSSHKeyDefaults = sshKeyDefaults ?? SharedDefaults.defaults
        self.sshKeyDefaults = resolvedSSHKeyDefaults
        self.sshKeyLifecycleStore = sshKeyLifecycleStore ?? .live
        self.sshKeyCatalogWriter = sshKeyCatalogWriter ?? { data in
            resolvedSSHKeyDefaults.set(data, forKey: UserDefaultsKeys.sshKeys)
        }
        // The pre-D26 store by default, so an injected `sshKeyDefaults` or `sshKeyCatalogWriter`
        // still decides what happens. `attachKeychainKeyCatalog()` swaps it in production.
        self.sshKeyCatalogStore = .defaults(resolvedSSHKeyDefaults,
                                            maximumBytes: Self.maximumSSHKeyCatalogBytes,
                                            writer: sshKeyCatalogWriter)
        let writerID: UUID
        if let persistedWriterID = self.settingsDefaults.string(
            forKey: UserDefaultsKeys.iCloudSettingsWriterID
        ).flatMap(UUID.init(uuidString:)) {
            writerID = persistedWriterID
        } else {
            writerID = UUID()
            self.settingsDefaults.set(
                writerID.uuidString,
                forKey: UserDefaultsKeys.iCloudSettingsWriterID
            )
        }
        self.iCloudSettingsSyncService = iCloudSettingsSyncService
            ?? ICloudSettingsSyncService(writerID: writerID)
        self.workgroupsSyncService = workgroupsSyncService
            ?? GlassSettingsSyncService(workgroupsStore: GlassUbiquitousSettingsStore(), writerID: writerID)
        if loadImmediately {
            loadPersistentStateIfNeeded()
        }
    }

    /// Consumes glas.sh's own appearance keys. The one-time migration of their values into the
    /// shared layer state is `GlassLayerStore`'s (the app's store reads this domain among its
    /// legacy suites; the fallback store above is given it explicitly), so this never writes
    /// the state: a second writer here re-applied stale keys over a state the user had since
    /// changed in Appearance. Removing the keys keeps the migration from ever repeating.
    private func migrateLegacyAppearanceIfNeeded() {
        let legacyKeys = [UserDefaultsKeys.windowOpacity, UserDefaultsKeys.blurBackground, UserDefaultsKeys.glassFrost,
                          UserDefaultsKeys.backgroundFill, UserDefaultsKeys.glassMaterialStyle]
        for key in legacyKeys where settingsDefaults.object(forKey: key) != nil {
            settingsDefaults.removeObject(forKey: key)
        }
    }

    func loadPersistentStateIfNeeded() {
        guard !hasLoadedPersistentState else { return }
        hasLoadedPersistentState = true
        localShell = settingsDefaults.string(forKey: UserDefaultsKeys.localShell) ?? ""
        localWorkingDirectory = settingsDefaults.string(forKey: UserDefaultsKeys.localWorkingDirectory) ?? ""
        localTmux = settingsDefaults.bool(forKey: UserDefaultsKeys.localTmux)
        agentTabs = settingsDefaults.bool(forKey: UserDefaultsKeys.agentTabs)

        if settingsDefaults.object(forKey: UserDefaultsKeys.autoReconnect) != nil {
            autoReconnect = settingsDefaults.bool(forKey: UserDefaultsKeys.autoReconnect)
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.confirmBeforeClosing) != nil {
            confirmBeforeClosing = settingsDefaults.bool(forKey: UserDefaultsKeys.confirmBeforeClosing)
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.saveScrollback) != nil {
            saveScrollback = settingsDefaults.bool(forKey: UserDefaultsKeys.saveScrollback)
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.maxScrollbackLines) != nil {
            maxScrollbackLines = Self.clampedScrollbackLines(
                settingsDefaults.integer(forKey: UserDefaultsKeys.maxScrollbackLines)
            )
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.initialTerminalColumns) != nil,
           settingsDefaults.object(forKey: UserDefaultsKeys.initialTerminalRows) != nil {
            let geometry = TerminalGeometry(
                rows: settingsDefaults.integer(forKey: UserDefaultsKeys.initialTerminalRows),
                columns: settingsDefaults.integer(forKey: UserDefaultsKeys.initialTerminalColumns)
            )
            initialTerminalColumns = geometry.columns
            initialTerminalRows = geometry.rows
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.bellEnabled) != nil {
            bellEnabled = settingsDefaults.bool(forKey: UserDefaultsKeys.bellEnabled)
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.visualBell) != nil {
            visualBell = settingsDefaults.bool(forKey: UserDefaultsKeys.visualBell)
        }
        if let savedHostKeyMode = settingsDefaults.string(forKey: UserDefaultsKeys.hostKeyVerificationMode),
           let mode = HostKeyVerificationMode(rawValue: savedHostKeyMode) {
            hostKeyVerificationMode = mode.rawValue
        }
        if let savedCursorStyle = settingsDefaults.string(forKey: UserDefaultsKeys.cursorStyle) {
            cursorStyle = savedCursorStyle
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.blinkingCursor) != nil {
            blinkingCursor = settingsDefaults.bool(forKey: UserDefaultsKeys.blinkingCursor)
        }
        if let raw = settingsDefaults.string(forKey: UserDefaultsKeys.pathPreviews),
           let saved = TerminalPathPreviews(rawValue: raw) {
            pathPreviews = saved
        }
        if let raw = settingsDefaults.string(forKey: UserDefaultsKeys.whenResized),
           let saved = TerminalResizeBehavior(rawValue: raw) {
            whenResized = saved
        }
        if let saved = settingsDefaults.string(forKey: UserDefaultsKeys.focusEnvironment),
           FocusEnvironmentFiles.isValidID(saved) {
            focusEnvironment = saved
        }
        terminalScheme = settingsDefaults.string(forKey: UserDefaultsKeys.terminalScheme).flatMap(UUID.init(uuidString:))
        if settingsDefaults.object(forKey: UserDefaultsKeys.focusOpensImmersed) != nil {
            focusOpensImmersed = settingsDefaults.bool(forKey: UserDefaultsKeys.focusOpensImmersed)
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.focusEnvironmentSound) != nil {
            let saved = settingsDefaults.double(forKey: UserDefaultsKeys.focusEnvironmentSound)
            if saved.isFinite { focusEnvironmentSound = min(1, max(0, saved)) }
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.joinsWrappedPastes) != nil {
            joinsWrappedPastes = settingsDefaults.bool(forKey: UserDefaultsKeys.joinsWrappedPastes)
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.fontFollowsSystemTextSize) != nil {
            fontFollowsSystemTextSize = settingsDefaults.bool(forKey: UserDefaultsKeys.fontFollowsSystemTextSize)
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.errorSuggestions) != nil {
            errorSuggestions = settingsDefaults.bool(forKey: UserDefaultsKeys.errorSuggestions)
        }
        migrateLegacyAppearanceIfNeeded()
        if settingsDefaults.object(forKey: UserDefaultsKeys.interactiveGlass) != nil {
            interactiveGlass = settingsDefaults.bool(forKey: UserDefaultsKeys.interactiveGlass)
        } else if settingsDefaults.object(forKey: UserDefaultsKeys.interactiveGlassEffects) != nil {
            interactiveGlass = settingsDefaults.bool(forKey: UserDefaultsKeys.interactiveGlassEffects)
        }
        if let savedGlassTint = settingsDefaults.string(forKey: UserDefaultsKeys.glassTint) {
            glassTint = savedGlassTint
        }
        // W20: a terminal window owns its look now. The per-session overrides were kept by the id
        // of a live session, which no later session has, so every one left here belongs to a
        // connection that has ended; nothing reads them, and they go.
        settingsDefaults.removeObject(forKey: UserDefaultsKeys.sessionOverrides)

        if let savedTailnet = settingsDefaults.string(forKey: UserDefaultsKeys.tailscaleTailnet) {
            tailscaleTailnet = savedTailnet
        }
        if settingsDefaults.object(forKey: UserDefaultsKeys.iCloudSettingsSyncEnabled) != nil {
            iCloudSyncEnabled = settingsDefaults.bool(forKey: UserDefaultsKeys.iCloudSettingsSyncEnabled)
        }

        if settingsDefaults.integer(forKey: Self.appearanceSchemaVersionKey)
            < Self.currentAppearanceSchemaVersion {
            // Persist the canonical representation immediately so migration is
            // deterministic and idempotent even if the user changes nothing.
            saveSettings()
            settingsDefaults.set(
                Self.currentAppearanceSchemaVersion,
                forKey: Self.appearanceSchemaVersionKey
            )
        }

        loadTheme()
        loadSnippets()
        loadLayoutPresets()
        loadSSHKeys()
        reconcileSSHKeyDeletionJournalAtStartup()
        configureICloudSettingsSync()
    }

    func saveSettings() {
        maxScrollbackLines = Self.clampedScrollbackLines(maxScrollbackLines)
        let initialGeometry = TerminalGeometry(
            rows: initialTerminalRows,
            columns: initialTerminalColumns
        )
        initialTerminalColumns = initialGeometry.columns
        initialTerminalRows = initialGeometry.rows
        settingsDefaults.set(autoReconnect, forKey: UserDefaultsKeys.autoReconnect)
        settingsDefaults.set(confirmBeforeClosing, forKey: UserDefaultsKeys.confirmBeforeClosing)
        settingsDefaults.set(saveScrollback, forKey: UserDefaultsKeys.saveScrollback)
        settingsDefaults.set(maxScrollbackLines, forKey: UserDefaultsKeys.maxScrollbackLines)
        settingsDefaults.set(initialTerminalColumns, forKey: UserDefaultsKeys.initialTerminalColumns)
        settingsDefaults.set(initialTerminalRows, forKey: UserDefaultsKeys.initialTerminalRows)
        settingsDefaults.set(localShell, forKey: UserDefaultsKeys.localShell)
        settingsDefaults.set(localWorkingDirectory, forKey: UserDefaultsKeys.localWorkingDirectory)
        settingsDefaults.set(localTmux, forKey: UserDefaultsKeys.localTmux)
        settingsDefaults.set(agentTabs, forKey: UserDefaultsKeys.agentTabs)
        settingsDefaults.set(bellEnabled, forKey: UserDefaultsKeys.bellEnabled)
        settingsDefaults.set(visualBell, forKey: UserDefaultsKeys.visualBell)
        settingsDefaults.set(hostKeyVerificationMode, forKey: UserDefaultsKeys.hostKeyVerificationMode)
        settingsDefaults.set(cursorStyle, forKey: UserDefaultsKeys.cursorStyle)
        settingsDefaults.set(blinkingCursor, forKey: UserDefaultsKeys.blinkingCursor)
        settingsDefaults.set(pathPreviews.rawValue, forKey: UserDefaultsKeys.pathPreviews)
        settingsDefaults.set(whenResized.rawValue, forKey: UserDefaultsKeys.whenResized)
        settingsDefaults.set(focusEnvironment, forKey: UserDefaultsKeys.focusEnvironment)
        settingsDefaults.set(terminalScheme?.uuidString ?? "", forKey: UserDefaultsKeys.terminalScheme)
        settingsDefaults.set(focusOpensImmersed, forKey: UserDefaultsKeys.focusOpensImmersed)
        settingsDefaults.set(focusEnvironmentSound, forKey: UserDefaultsKeys.focusEnvironmentSound)
        settingsDefaults.set(errorSuggestions, forKey: UserDefaultsKeys.errorSuggestions)
        settingsDefaults.set(fontFollowsSystemTextSize, forKey: UserDefaultsKeys.fontFollowsSystemTextSize)
        settingsDefaults.set(joinsWrappedPastes, forKey: UserDefaultsKeys.joinsWrappedPastes)
        settingsDefaults.set(interactiveGlass, forKey: UserDefaultsKeys.interactiveGlass)
        settingsDefaults.set(glassTint, forKey: UserDefaultsKeys.glassTint)
        settingsDefaults.set(tailscaleTailnet, forKey: UserDefaultsKeys.tailscaleTailnet)
        settingsDefaults.set(
            Self.currentAppearanceSchemaVersion,
            forKey: Self.appearanceSchemaVersionKey
        )
        settingsDefaults.removeObject(forKey: UserDefaultsKeys.backgroundFill)
        settingsDefaults.removeObject(forKey: UserDefaultsKeys.glassMaterialStyle)
        settingsDefaults.removeObject(forKey: UserDefaultsKeys.interactiveGlassEffects)
        scheduleICloudSettingsPush()
    }

    nonisolated static func unitValue(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(1, max(0, value))
    }

    static func clampedScrollbackLines(_ value: Int) -> Int {
        min(maximumScrollbackLines, max(0, value))
    }

    func initialTerminalGeometry(for server: ServerConfiguration) -> TerminalGeometry {
        if let columns = server.initialTerminalColumns,
           let rows = server.initialTerminalRows,
           TerminalGeometry.contains(rows: rows, columns: columns) {
            return TerminalGeometry(rows: rows, columns: columns)
        }
        return TerminalGeometry(
            rows: initialTerminalRows,
            columns: initialTerminalColumns
        )
    }

    static func resolvedWindowOpacity(canonical: Any?, legacy: Any?) -> Double {
        guard let selected = canonical ?? legacy else { return 0 }
        return numericUnitValue(selected) ?? 0
    }

    static func resolvedBlurBackground(_ value: Any) -> Double {
        if isBoolean(value) {
            return (value as? Bool) == true ? 1 : 0
        }
        return numericUnitValue(value) ?? 0
    }

    private static func numericUnitValue(_ value: Any) -> Double? {
        guard !isBoolean(value), let number = value as? NSNumber else { return nil }
        return unitValue(number.doubleValue)
    }

    private static func isBoolean(_ value: Any) -> Bool {
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    /// Where the SSH key **records** live (D26).
    ///
    /// Two implementations, for the same reason the server and connection stores have two: the
    /// Keychain one is production, and the defaults one keeps the existing key tests meaningful
    /// instead of requiring a Keychain in every one of them.
    ///
    /// `load` returns nil for *nothing stored* and throws for *stored but unreadable*. That
    /// distinction is load-bearing: an empty library and a library that would not open look the
    /// same to a user about to conclude their keys are gone, and only one of them is safe to act on.
    struct SSHKeyCatalogStore {
        let load: () throws -> [StoredSSHKey]?
        /// One change: `all` is the list with it made, as this device knows it; `changed` the records
        /// added or edited; `removed` those deleted.
        let save: (_ all: [StoredSSHKey], _ changed: [StoredSSHKey], _ removed: Set<UUID>) throws -> Void
        /// `save` writes `all` as the whole catalog: a store this device alone writes. One whose records
        /// sync writes only what changed, and is checked only for that.
        let writesWholeList: Bool

        /// D26: records beside their material, routed to the same store the material went to.
        @MainActor
        static var keychain: SSHKeyCatalogStore {
            records(all: { try KeychainManager.allSSHKeyRecords() },
                    write: { try KeychainManager.saveSSHKeyRecord($0) },
                    delete: { try KeychainManager.deleteSSHKeyRecord(for: $0) })
        }

        /// A store of records, one per key, that other devices write too: each change writes and deletes
        /// only its own records (2026-10-30). Records sync through iCloud Keychain, and this device reads
        /// its list once per launch; saving the list whole deleted every record it didn't know about, so a
        /// key imported on another device since lost its record at this one's next change.
        static func records(all: @escaping () throws -> [StoredSSHKey],
                            write: @escaping (StoredSSHKey) throws -> Void,
                            delete: @escaping (UUID) throws -> Void) -> SSHKeyCatalogStore {
            SSHKeyCatalogStore(
                load: all,
                save: { _, changed, removed in
                    for id in removed { try delete(id) }
                    for key in changed { try write(key) }
                },
                writesWholeList: false
            )
        }

        /// The pre-D26 store. Retained for tests and for any context with no Keychain.
        static func defaults(_ defaults: UserDefaults, maximumBytes: Int,
                             writer: ((Data) -> Void)? = nil) -> SSHKeyCatalogStore {
            SSHKeyCatalogStore(
                load: {
                    guard let data = defaults.data(forKey: UserDefaultsKeys.sshKeys) else {
                        // A value of the wrong persisted type is corruption, not absence.
                        guard defaults.object(forKey: UserDefaultsKeys.sshKeys) == nil else {
                            throw SettingsPersistenceError.invalidSSHKeyCatalog
                        }
                        return nil
                    }
                    guard data.count <= maximumBytes else { throw SettingsPersistenceError.invalidSSHKeyCatalog }
                    return try JSONDecoder().decode([StoredSSHKey].self, from: data)
                },
                save: { keys, _, _ in
                    let data = try JSONEncoder().encode(keys)
                    guard data.count <= maximumBytes else { throw SettingsPersistenceError.readbackMismatch }
                    if let writer { writer(data) } else { defaults.set(data, forKey: UserDefaultsKeys.sshKeys) }
                },
                writesWholeList: true
            )
        }
    }

    /// D26: moves key records into the Keychain, beside the material they name, where they
    /// synchronize with it. Called once by the runtime; tests keep the defaults store.
    func attachKeychainKeyCatalog() {
        sshKeyCatalogStore = .keychain
        loadSSHKeys()
    }

    func loadSSHKeys() {
        do {
            sshKeys = try sshKeyCatalogStore.load() ?? []
            sshKeyCatalogLoadError = nil
        } catch {
            Logger.settings.error("Failed to load ssh keys: \(error)")
            // Retain the last verified in-memory view and block every metadata or
            // Keychain mutation until a subsequent load verifies the catalog.
            sshKeyCatalogLoadError = .invalidSSHKeyCatalog
        }
    }

    /// Writes one change to the key records and reads it back; returns the catalog as it now stands,
    /// with any keys other devices added since this one last read it.
    /// - Parameters:
    ///   - candidateKeys: the list with the change made, as this device knows it.
    ///   - changed: the records added or edited.
    ///   - removed: the records deleted.
    private func persistSSHKeysAndVerify(_ candidateKeys: [StoredSSHKey], changed: [StoredSSHKey] = [],
                                         removed: Set<UUID> = []) throws -> [StoredSSHKey] {
        try ensureSSHKeyCatalogAvailable()
        try sshKeyCatalogStore.save(candidateKeys, changed, removed)
        // Compared by identity rather than as an ordered list: the Keychain keys records by id and
        // returns them oldest first, so "the same keys" is the question, not "the same order". A store
        // whose records sync is checked only for what changed: other devices' keys are theirs.
        guard let persisted = try? sshKeyCatalogStore.load() else { throw SettingsPersistenceError.readbackMismatch }
        let byID = Dictionary(persisted.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let whole = sshKeyCatalogStore.writesWholeList
        guard (whole ? candidateKeys : changed).allSatisfy({ byID[$0.id] == $0 }),
              removed.allSatisfy({ byID[$0] == nil }),
              !whole || byID.count == Set(candidateKeys.map(\.id)).count else {
            throw SettingsPersistenceError.readbackMismatch
        }
        return persisted
    }

    private func verifiedPersistedSSHKeyCatalog() throws -> [StoredSSHKey] {
        // A catalog that cannot be read is ambiguous and must never be interpreted as a committed
        // destructive mutation — the deletion journal decides what to finish on the strength of it.
        guard let keys = try? sshKeyCatalogStore.load() else {
            throw SettingsPersistenceError.readbackMismatch
        }
        return keys
    }

    private func loadSSHKeyDeletionJournal() throws -> SSHKeyDeletionJournal? {
        guard let data = sshKeyDefaults.data(forKey: UserDefaultsKeys.sshKeyDeletionJournal) else {
            return nil
        }
        guard data.count <= SSHKeyDeletionJournal.maximumEncodedBytes,
              let journal = try? JSONDecoder().decode(SSHKeyDeletionJournal.self, from: data),
              journal.version == SSHKeyDeletionJournal.currentVersion,
              journal.entries.count <= SSHKeyDeletionJournal.maximumEntries,
              journal.entries.allSatisfy({
                  $0.referencedServerIDs.count <= SSHKeyDeletionJournal.maximumReferencedServers
              }) else {
            throw SettingsPersistenceError.invalidSSHKeyDeletionJournal
        }
        return journal
    }

    private func persistSSHKeyDeletionJournal(_ journal: SSHKeyDeletionJournal) throws {
        guard journal.version == SSHKeyDeletionJournal.currentVersion,
              journal.entries.count <= SSHKeyDeletionJournal.maximumEntries,
              journal.entries.allSatisfy({
                  $0.referencedServerIDs.count <= SSHKeyDeletionJournal.maximumReferencedServers
              }) else {
            throw SettingsPersistenceError.invalidSSHKeyDeletionJournal
        }
        let data = try JSONEncoder().encode(journal)
        guard data.count <= SSHKeyDeletionJournal.maximumEncodedBytes else {
            throw SettingsPersistenceError.invalidSSHKeyDeletionJournal
        }
        sshKeyDefaults.set(data, forKey: UserDefaultsKeys.sshKeyDeletionJournal)
        guard let readback = sshKeyDefaults.data(forKey: UserDefaultsKeys.sshKeyDeletionJournal),
              readback.count <= SSHKeyDeletionJournal.maximumEncodedBytes,
              let decoded = try? JSONDecoder().decode(SSHKeyDeletionJournal.self, from: readback),
              decoded == journal else {
            throw SettingsPersistenceError.readbackMismatch
        }
    }

    private func clearVerifiedSSHKeyDeletionJournal() throws {
        sshKeyDefaults.removeObject(forKey: UserDefaultsKeys.sshKeyDeletionJournal)
        guard sshKeyDefaults.data(forKey: UserDefaultsKeys.sshKeyDeletionJournal) == nil else {
            throw SettingsPersistenceError.readbackMismatch
        }
    }

    private static func sshKeyMaterialMatches(_ lhs: SSHKeyMaterial, _ rhs: SSHKeyMaterial) -> Bool {
        guard lhs.privateKey.toData() == rhs.privateKey.toData() else { return false }
        switch (lhs.passphrase, rhs.passphrase) {
        case (nil, nil):
            return true
        case let (left?, right?):
            return left.toData() == right.toData()
        default:
            return false
        }
    }

    private func verifySSHKeySecretDeleted(_ keyID: UUID) throws {
        guard !(try sshKeyLifecycleStore.hasAnyArtifacts(keyID)) else {
            throw SettingsPersistenceError.secretDeletionUnverified
        }
    }

    /// Asked at startup, to reconcile a key deletion that was interrupted part-way.
    ///
    /// Goes through `ServerManager` rather than reading the catalog's storage directly: D26 moves
    /// the catalog onto the service links, so a raw defaults read would find nothing and answer
    /// "not referenced" for every key — letting a key still in use be deleted on the strength of
    /// looking in the wrong place.
    /// The saved-server catalog, for the one question this type has to ask it: at startup, whether
    /// an interrupted key deletion left a key still referenced by a persisted server.
    ///
    /// Weak and optional because `SettingsManager` outlives nothing and owns nothing here — the
    /// runtime creates both and hands this over. Nil in tests and previews, where the answer is
    /// treated as ambiguous rather than "no".
    weak var serverManager: ServerManager?

    private func persistedServerMetadataReferences(_ entry: SSHKeyDeletionJournal.Entry) throws -> Bool {
        guard !entry.referencedServerIDs.isEmpty else { return false }
        guard let serverManager else { return true }
        do {
            // Nil means nothing is stored, which is ambiguous when the journal recorded references
            // — the same answer the old code gave for a missing defaults value.
            guard let referenced = try serverManager.persistedCatalogReferences(sshKeyID: entry.key.id) else {
                return true
            }
            return referenced
        } catch {
            throw SettingsPersistenceError.readbackMismatch
        }
    }

    private func reconcileSSHKeyDeletionJournalAtStartup() {
        if let catalogError = sshKeyCatalogLoadError {
            do {
                if try loadSSHKeyDeletionJournal() != nil {
                    sshKeyDeletionRecoveryError = catalogError.localizedDescription
                }
            } catch {
                sshKeyDeletionRecoveryError = error.localizedDescription
            }
            return
        }
        do {
            guard var journal = try loadSSHKeyDeletionJournal() else { return }
            let persistedKeys = try verifiedPersistedSSHKeyCatalog()
            var retained: [SSHKeyDeletionJournal.Entry] = []
            for var entry in journal.entries {
                if entry.phase == .recoveryRequired {
                    // The journal intentionally contains no secret material, so
                    // restart cannot prove that an arbitrary nonnil Keychain item
                    // is the exact private key and passphrase captured before the
                    // failed deletion. Preserve the warning until explicit retry.
                    entry.recoveryMessage = entry.recoveryMessage
                        ?? SettingsPersistenceError.sshKeyDeletionRecoveryRequired.localizedDescription
                    sshKeyDeletionRecoveryError = entry.recoveryMessage
                    retained.append(entry)
                    continue
                }

                let catalogContainsKey = persistedKeys.contains { $0.id == entry.key.id }
                let serverMetadataReferencesKey = try persistedServerMetadataReferences(entry)
                if catalogContainsKey || serverMetadataReferencesKey {
                    // Persisted metadata is the commit marker. If either side still refers to
                    // the key, the deletion never committed and its live secret must survive.
                    if !catalogContainsKey {
                        sshKeys = try persistSSHKeysAndVerify(sshKeys + [entry.key], changed: [entry.key])
                    }
                    guard try sshKeyLifecycleStore.retrieve(entry.key.id) != nil else {
                        entry.phase = .recoveryRequired
                        entry.recoveryMessage = SettingsPersistenceError
                            .sshKeyDeletionRecoveryRequired.localizedDescription
                        sshKeyDeletionRecoveryError = entry.recoveryMessage
                        retained.append(entry)
                        continue
                    }
                    // The deletion was safely aborted; omit its completed recovery record.
                } else {
                    try sshKeyLifecycleStore.delete(entry.key.id)
                    try verifySSHKeySecretDeleted(entry.key.id)
                    // Metadata removal committed, so omit only after verified secret deletion.
                }
            }
            journal.entries = retained
            if journal.entries.isEmpty {
                try clearVerifiedSSHKeyDeletionJournal()
            } else {
                try persistSSHKeyDeletionJournal(journal)
            }
        } catch {
            sshKeyDeletionRecoveryError = error.localizedDescription
            Logger.settings.error("SSH key deletion startup reconciliation requires attention: \(error.localizedDescription)")
        }
    }

    private func persistNewSSHKey(
        _ key: StoredSSHKey,
        material: SSHKeyMaterial
    ) throws {
        try ensureSSHKeyCatalogAvailable()
        let originalKeys = sshKeys
        var journal = try loadSSHKeyDeletionJournal()
            ?? SSHKeyDeletionJournal(
                version: SSHKeyDeletionJournal.currentVersion,
                entries: []
            )
        journal.entries.removeAll { $0.key.id == key.id }
        guard journal.entries.count < SSHKeyDeletionJournal.maximumEntries else {
            throw SettingsPersistenceError.invalidSSHKeyDeletionJournal
        }
        journal.entries.append(.init(
            key: key,
            referencedServerIDs: [],
            createdAt: Date(),
            phase: .prepared,
            recoveryMessage: nil
        ))
        // The secret-free journal makes a crash after secret creation recoverable.
        try persistSSHKeyDeletionJournal(journal)

        do {
            try sshKeyLifecycleStore.restore(key.id, material)
            guard let readback = try sshKeyLifecycleStore.retrieve(key.id),
                  Self.sshKeyMaterialMatches(readback, material) else {
                throw SettingsPersistenceError.readbackMismatch
            }
            sshKeys = try persistSSHKeysAndVerify(originalKeys + [key], changed: [key])

            journal.entries.removeAll { $0.key.id == key.id }
            if journal.entries.isEmpty {
                try clearVerifiedSSHKeyDeletionJournal()
            } else {
                try persistSSHKeyDeletionJournal(journal)
            }
        } catch {
            var rollbackSucceeded = true
            sshKeys = originalKeys
            do {
                sshKeys = try persistSSHKeysAndVerify(originalKeys, removed: [key.id])
            } catch {
                rollbackSucceeded = false
            }
            do {
                try sshKeyLifecycleStore.delete(key.id)
                try verifySSHKeySecretDeleted(key.id)
            } catch {
                rollbackSucceeded = false
            }
            if rollbackSucceeded {
                journal.entries.removeAll { $0.key.id == key.id }
                do {
                    if journal.entries.isEmpty {
                        try clearVerifiedSSHKeyDeletionJournal()
                    } else {
                        try persistSSHKeyDeletionJournal(journal)
                    }
                } catch {
                    rollbackSucceeded = false
                }
            }
            guard rollbackSucceeded else {
                throw SettingsPersistenceError.rollbackFailed
            }
            throw error
        }
    }

    func addSSHKey(name: String, privateKey: String, passphrase: String?) throws -> StoredSSHKey {
        // Header-only detection, as glas.sh did through Citadel: nothing is decrypted or derived
        // here, so ordering against the catalog checks below is unchanged.
        let keyType: SSHDeclaredKeyType
        do {
            keyType = try SSHPublicKeys.declaredKeyType(inOpenSSHPrivateKey: privateKey)
        } catch {
            throw SecretStoreError.unsupportedSSHKeyType
        }
        guard keyType == .ed25519 || keyType == .rsa else {
            throw SecretStoreError.unsupportedSSHKeyType
        }
        let keyTypeDescription = keyType.displayName
        let key = StoredSSHKey(
            id: UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            algorithm: keyTypeDescription,
            storageKind: .imported,
            algorithmKind: SSHKeyAlgorithmKind.fromLegacyDescription(keyTypeDescription),
            // This key is written directly to the canonical UUID-namespaced
            // Keychain account, so no migration remains outstanding.
            migrationState: .migrated,
            createdAt: Date()
        )
        try persistNewSSHKey(
            key,
            material: SSHKeyMaterial(
                privateKey: SecureBytes(Data(privateKey.utf8)),
                passphrase: passphrase.map { SecureBytes(Data($0.utf8)) }
            )
        )
        return key
    }

    func generateSecureEnclaveP256Key(name: String) throws -> StoredSSHKey {
        #if canImport(CryptoKit)
        let keyID = UUID()

        // Generate true Secure Enclave signing key — private key never leaves hardware
        guard SecureEnclave.isAvailable else {
            throw SecretStoreError.secureEnclaveUnavailable
        }
        var accessControlError: Unmanaged<CFError>?
        guard let accessControl = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            [.privateKeyUsage, .userPresence],
            &accessControlError
        ) else {
            if let error = accessControlError?.takeRetainedValue() {
                throw error
            }
            throw SecretStoreError.secureEnclaveUnavailable
        }
        let seKey = try SecureEnclave.P256.Signing.PrivateKey(
            compactRepresentable: false,
            accessControl: accessControl
        )
        let dataRep = seKey.dataRepresentation // opaque device-bound token, NOT raw key material

        // Store the opaque token via Keychain — prefixed so auth flow knows it's true SE
        let encoded = "TRUE_SE_P256:" + dataRep.base64EncodedString()
        let key = StoredSSHKey(
            id: keyID,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            algorithm: "ECDSA P-256",   // Citadel's SSHKeyType.ecdsaP256.description, kept for existing records
            storageKind: .secureEnclave,
            algorithmKind: .ecdsaP256,
            migrationState: .migrated,
            keyTag: nil,
            createdAt: Date()
        )
        try persistNewSSHKey(
            key,
            material: SSHKeyMaterial(
                privateKey: SecureBytes(Data(encoded.utf8)),
                passphrase: nil
            )
        )
        return key
        #else
        throw SecretStoreError.secureEnclaveUnavailable
        #endif
    }

    func renameSSHKey(_ keyID: UUID, name: String) {
        do {
            try renameSSHKeyOrThrow(keyID, name: name)
        } catch {
            Logger.settings.error("Failed to rename SSH key: \(error.localizedDescription)")
        }
    }

    func renameSSHKeyOrThrow(_ keyID: UUID, name: String) throws {
        try ensureSSHKeyCatalogAvailable()
        guard let index = sshKeys.firstIndex(where: { $0.id == keyID }) else {
            throw SecretStoreError.notFound
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw SSHKeyNameError.empty }
        // Deleted on another device since this one read its list: renaming it would bring its record back.
        if !sshKeyCatalogStore.writesWholeList, let current = try? sshKeyCatalogStore.load(),
           !current.contains(where: { $0.id == keyID }) {
            sshKeys = current
            throw SecretStoreError.notFound
        }
        var candidateKeys = sshKeys
        candidateKeys[index].name = trimmed
        sshKeys = try persistSSHKeysAndVerify(candidateKeys, changed: [candidateKeys[index]])
    }

    func openSSHPublicKey(for keyID: UUID) throws -> String {
        guard let keyMetadata = sshKeys.first(where: { $0.id == keyID }) else {
            throw SecretStoreError.notFound
        }
        let keyMaterial = try KeychainManager.retrieveSSHKey(for: keyID)
        do {
            return try SSHPublicKeys.openSSHLine(for: keyMaterial, comment: keyMetadata.name)
        } catch SSHTransportError.unsupportedKeyType, SSHTransportError.invalidPrivateKey,
                SSHTransportError.invalidCredentialEncoding {
            throw SecretStoreError.unsupportedSSHKeyType
        }
    }

    func deleteSSHKey(_ keyID: UUID, serverManager: ServerManager? = nil) async throws {
        try ensureSSHKeyCatalogAvailable()
        guard let keyMetadata = sshKeys.first(where: { $0.id == keyID }) else {
            throw SecretStoreError.notFound
        }
        let originalKeys = sshKeys
        let originalServers = serverManager?.servers
        let material = try sshKeyLifecycleStore.retrieve(keyID)
        let referencedServerIDs = (originalServers ?? [])
            .filter { $0.sshKeyID == keyID }
            .map(\.id)
            .sorted { $0.uuidString < $1.uuidString }
        guard referencedServerIDs.count <= SSHKeyDeletionJournal.maximumReferencedServers else {
            throw SettingsPersistenceError.invalidSSHKeyDeletionJournal
        }

        var journal = try loadSSHKeyDeletionJournal()
            ?? SSHKeyDeletionJournal(
                version: SSHKeyDeletionJournal.currentVersion,
                entries: []
            )
        journal.entries.removeAll { $0.key.id == keyID }
        guard journal.entries.count < SSHKeyDeletionJournal.maximumEntries else {
            throw SettingsPersistenceError.invalidSSHKeyDeletionJournal
        }
        journal.entries.append(.init(
            key: keyMetadata,
            referencedServerIDs: referencedServerIDs,
            createdAt: Date(),
            phase: .prepared,
            recoveryMessage: nil
        ))
        // The secret-free journal is durable before either catalog or reference mutation.
        try persistSSHKeyDeletionJournal(journal)

        sshKeys.removeAll { $0.id == keyID }
        if let serverManager {
            for index in serverManager.servers.indices where serverManager.servers[index].sshKeyID == keyID {
                serverManager.servers[index].sshKeyID = nil
            }
        }

        do {
            sshKeys = try persistSSHKeysAndVerify(sshKeys, removed: [keyID])
            try await serverManager?.persistServersOrThrow()
            if let index = journal.entries.firstIndex(where: { $0.key.id == keyID }) {
                journal.entries[index].phase = .metadataRemoved
            }
            try persistSSHKeyDeletionJournal(journal)
        } catch {
            sshKeys = originalKeys
            if let serverManager, let originalServers {
                serverManager.servers = originalServers
            }
            do {
                sshKeys = try persistSSHKeysAndVerify(originalKeys, changed: [keyMetadata])
                try await serverManager?.persistServersOrThrow()
            } catch {
                sshKeyDeletionRecoveryError = SettingsPersistenceError.rollbackFailed.localizedDescription
                throw SettingsPersistenceError.rollbackFailed
            }
            throw error
        }

        do {
            try sshKeyLifecycleStore.delete(keyID)
            try verifySSHKeySecretDeleted(keyID)

            journal.entries.removeAll { $0.key.id == keyID }
            if journal.entries.isEmpty {
                try clearVerifiedSSHKeyDeletionJournal()
            } else {
                try persistSSHKeyDeletionJournal(journal)
            }
        } catch {
            // A nil material snapshot means the original partial representation
            // cannot be reconstructed or compared after a failed delete. Even if
            // metadata rollback succeeds, retain a recovery-required journal and
            // fail closed instead of claiming that the secret was restored.
            var rollbackSucceeded = material != nil
            if let material {
                do {
                    try restoreSSHKeySecretIfUnchanged(keyID, original: material)
                } catch {
                    rollbackSucceeded = false
                }
            }
            sshKeys = originalKeys
            if let serverManager, let originalServers {
                serverManager.servers = originalServers
            }
            do {
                sshKeys = try persistSSHKeysAndVerify(originalKeys, changed: [keyMetadata])
                try await serverManager?.persistServersOrThrow()
            } catch {
                rollbackSucceeded = false
            }
            if let index = journal.entries.firstIndex(where: { $0.key.id == keyID }) {
                journal.entries[index].phase = .recoveryRequired
                journal.entries[index].recoveryMessage = rollbackSucceeded
                    ? "SSH key deletion failed; the secret and metadata were restored and verified. Retry the deletion."
                    : SettingsPersistenceError.rollbackFailed.localizedDescription
            }
            do {
                try persistSSHKeyDeletionJournal(journal)
                sshKeyDeletionRecoveryError = journal.entries
                    .first(where: { $0.key.id == keyID })?.recoveryMessage
            } catch {
                rollbackSucceeded = false
                sshKeyDeletionRecoveryError = SettingsPersistenceError.rollbackFailed.localizedDescription
            }
            guard rollbackSucceeded else { throw SettingsPersistenceError.rollbackFailed }
            throw error
        }
    }

    /// Restores a secret deleted by this transaction only when the account is
    /// still absent. A concurrent replacement is preserved and surfaced as a
    /// recovery-required rollback instead of being overwritten by stale bytes.
    private func restoreSSHKeySecretIfUnchanged(
        _ keyID: UUID,
        original: SSHKeyMaterial
    ) throws {
        if Self.isLegacySecureEnclaveMaterial(original) {
            guard try sshKeyLifecycleStore.verifiesLegacySecureEnclaveBacking(keyID, original),
                  let current = try sshKeyLifecycleStore.retrieve(keyID),
                  Self.sshKeyMaterialMatches(current, original) else {
                throw SettingsPersistenceError.rollbackFailed
            }
            return
        }

        if let current = try sshKeyLifecycleStore.retrieve(keyID) {
            guard Self.sshKeyMaterialMatches(current, original) else {
                throw SettingsPersistenceError.rollbackFailed
            }
            return
        }

        guard try sshKeyLifecycleStore.addIfAbsent(keyID, original) else {
            throw SettingsPersistenceError.rollbackFailed
        }
        guard let restored = try sshKeyLifecycleStore.retrieve(keyID),
              Self.sshKeyMaterialMatches(restored, original) else {
            throw SettingsPersistenceError.rollbackFailed
        }
    }

    private static func isLegacySecureEnclaveMaterial(_ material: SSHKeyMaterial) -> Bool {
        material.privateKey.toUTF8String()?.hasPrefix("SECURE_ENCLAVE_P256:") == true
    }

    func importSSHConfig(_ text: String, serverManager: ServerManager) async -> SSHConfigImportResult {
        serverManager.loadServersIfNeeded()
        let (entries, parserWarnings) = SSHConfigParser.parse(text)
        var warnings = parserWarnings
        var imported = 0
        var updated = 0
        var skipped = 0

        for entry in entries {
            let host = (entry.hostName ?? entry.alias).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !host.isEmpty else {
                warnings.append("Skipped Host '\(entry.alias)' because HostName resolved empty.")
                skipped += 1
                continue
            }
            guard let username = entry.user, !username.isEmpty else {
                warnings.append("Skipped Host '\(entry.alias)' because User is missing.")
                skipped += 1
                continue
            }

            let port = entry.port ?? 22
            let identityFile = entry.identityFile
            let matchedKeyID = resolveKeyID(for: identityFile)
            if identityFile != nil && matchedKeyID == nil {
                warnings.append("Skipped Host '\(entry.alias)': IdentityFile does not uniquely match an imported SSH key. Import the key in Settings, give it the file name, then retry. Private key files are not read by this importer.")
                skipped += 1
                continue
            }
            let authMethod: AuthenticationMethod = identityFile == nil ? .password : .sshKey

            let existing = serverManager.servers.filter { $0.name == entry.alias }
            guard existing.count <= 1 else {
                warnings.append("Skipped Host '\(entry.alias)' because multiple saved profiles have that name. Rename them before importing.")
                skipped += 1
                continue
            }
            do {
                if var server = existing.first {
                    server.host = host
                    server.port = port
                    server.username = username
                    server.authMethod = authMethod
                    server.sshKeyPath = identityFile
                    server.sshKeyID = matchedKeyID
                    try await serverManager.updateServerOrThrow(server)
                    updated += 1
                } else {
                    // D27: each imported `Host` becomes a machine in the library, reusing an
                    // existing record when one already has this address rather than standing a
                    // second one beside it.
                    let adopted = try await serverManager.adoptedIdentity(
                        hostName: entry.alias, address: host, serviceName: "Terminal")
                    let server = ServerConfiguration(
                        id: adopted.id,
                        name: entry.alias,
                        host: host,
                        port: port,
                        username: username,
                        authMethod: authMethod,
                        sshKeyPath: identityFile,
                        sshKeyID: matchedKeyID,
                        tags: ["imported"]
                    )
                    do {
                        try await serverManager.addServerOrThrow(server)
                    } catch {
                        await adopted.discard?()
                        throw error
                    }
                    imported += 1
                }
            } catch {
                // One bad `Host` is a warning, not a failed import: the other eleven still land.
                warnings.append("Could not save Host '\(entry.alias)': \(error.localizedDescription)")
                skipped += 1
            }
        }

        return SSHConfigImportResult(imported: imported, updated: updated, skipped: skipped, warnings: warnings)
    }

    private func resolveKeyID(for identityFile: String?) -> UUID? {
        guard let identityFile, !identityFile.isEmpty else { return nil }
        let normalized = identityFile.trimmingCharacters(in: .whitespacesAndNewlines)
        let basename = URL(fileURLWithPath: normalized).lastPathComponent.lowercased()

        let matches = sshKeys.filter {
            let keyName = $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return keyName == normalized.lowercased() || keyName == basename
        }
        return matches.count == 1 ? matches.first?.id : nil
    }

    private func ensureSSHKeyCatalogAvailable() throws {
        if let sshKeyCatalogLoadError {
            throw sshKeyCatalogLoadError
        }
    }

    func loadTheme() {
        if let libraryData = settingsDefaults.data(forKey: UserDefaultsKeys.themeLibrary) {
            do {
                var library = try JSONDecoder().decode(TerminalThemeLibrary.self, from: libraryData)
                guard library.schemaVersion == TerminalThemeLibrary.currentSchemaVersion else {
                    themeLibraryLoadError = "This theme library was created by a newer version of \(GlassProduct.displayName) and is read-only here."
                    return
                }
                var repairedLegacyColors = false
                for index in library.records.indices where !library.records[index].isDeleted {
                    if library.records[index].theme.hasCorruptedLegacyGlassTerminalColors {
                        library.records[index].theme.applyAppleClearDarkColors()
                        library.records[index].modifiedAt = Date()
                        repairedLegacyColors = true
                    }
                }
                // A library saved before the built-in theme's identifier changed: canonicalizing
                // rewrites it, and saving once keeps it rewritten.
                let hadLegacyIdentifier = library.selectedThemeID == TerminalTheme.legacyDefaultID
                    || library.records.contains { $0.id == TerminalTheme.legacyDefaultID }
                library.canonicalize()
                themeLibrary = library
                currentTheme = library.selectedTheme ?? .default
                themeLibraryLoadError = nil
                if repairedLegacyColors || hadLegacyIdentifier { persistThemeLibrary() }
                return
            } catch {
                Logger.settings.error("Failed to load theme library: \(error)")
                themeLibraryLoadError = "The saved theme library could not be read and was left untouched."
                return
            }
        }

        var migratedTheme = TerminalTheme.default
        var migrationTimestamp = Date.distantPast
        if let data = settingsDefaults.data(forKey: UserDefaultsKeys.theme) {
            do {
                migratedTheme = try JSONDecoder().decode(TerminalTheme.self, from: data)
                // A successfully decoded legacy theme represents real local
                // user state. A synthetic first-launch default does not and
                // must never defeat an existing iCloud selection.
                migrationTimestamp = Date()
                if migratedTheme.hasCorruptedLegacyGlassTerminalColors {
                    migratedTheme.applyAppleClearDarkColors()
                }
            } catch {
                Logger.settings.error("Failed to load legacy theme: \(error)")
            }
        }
        themeLibrary = .initial(theme: migratedTheme, at: migrationTimestamp)
        currentTheme = migratedTheme
        themeLibraryLoadError = nil
        persistThemeLibrary()
    }

    /// The scheme another device chose for All Terminals: empty is your theme; absent, a device
    /// from before schemes, which leaves this one's choice be.
    nonisolated static func scheme(synced: String?, current: UUID?) -> UUID? {
        guard let synced else { return current }
        return UUID(uuidString: synced)
    }

    /// What All Terminals draw with: the scheme chosen from the Terminal Themes folder, in your
    /// theme's font, while this device has it; else your theme. Read in a view's body, it follows
    /// both the choice and the folder.
    var allTerminalsTheme: TerminalTheme {
        guard let terminalScheme,
              let scheme = TerminalSchemeLibrary.shared.theme(forID: terminalScheme, font: currentTheme) else { return currentTheme }
        return scheme
    }

    /// All Terminals draw with a scheme from the Terminal Themes folder.
    func chooseScheme(_ id: UUID) {
        terminalScheme = id
        saveSettings()
    }

    /// All Terminals draw with one of your themes, and no scheme.
    func chooseTheme(_ id: UUID) {
        guard themeLibraryLoadError == nil, themeLibrary.select(id) else { return }
        terminalScheme = nil
        persistThemeLibrary()
        saveSettings()
    }

    /// One of your themes made from a scheme's colors, to change as you like (Themes); its name says
    /// where it came from. Nil when the library is full.
    @discardableResult
    func copyScheme(_ scheme: TerminalScheme) -> UUID? {
        guard let colors = scheme.theme else { return nil }
        var copy = colors.reidentified(name: scheme.name)
        copy.fontName = currentTheme.fontName
        copy.fontSize = currentTheme.fontSize
        guard let id = addImportedTheme(copy) else { return nil }
        // The copy, the same colors, is what All Terminals use now.
        terminalScheme = nil
        saveSettings()
        return id
    }

    func saveTheme(_ theme: TerminalTheme) {
        guard themeLibraryLoadError == nil, theme.isValidForPersistence else { return }
        themeLibrary.upsert(theme)
        _ = themeLibrary.select(theme.id)
        currentTheme = theme
        persistThemeLibrary()
    }

    var selectedThemeID: UUID {
        themeLibrary.selectedThemeID
    }

    @discardableResult
    func duplicateTheme(id: UUID) -> UUID? {
        guard themeLibraryLoadError == nil, canAddThemeRecord,
              let source = themeLibrary.activeRecords.first(where: { $0.id == id }) else {
            return nil
        }
        let copy = source.theme.reidentified(name: "\(source.theme.name) Copy")
        themeLibrary.upsert(copy, origin: .custom)
        _ = themeLibrary.select(copy.id)
        currentTheme = copy
        persistThemeLibrary()
        return copy.id
    }

    @discardableResult
    func deleteTheme(id: UUID) -> Bool {
        guard themeLibraryLoadError == nil else { return false }
        guard themeLibrary.delete(id), let selected = themeLibrary.selectedTheme else { return false }
        currentTheme = selected
        persistThemeLibrary()
        return true
    }

    @discardableResult
    func addImportedTheme(_ importedTheme: TerminalTheme) -> UUID? {
        guard themeLibraryLoadError == nil,
              canAddThemeRecord,
              importedTheme.isValidForPersistence else { return nil }
        let theme = importedTheme.reidentified()
        themeLibrary.upsert(theme, origin: .appleTerminal)
        _ = themeLibrary.select(theme.id)
        currentTheme = theme
        persistThemeLibrary()
        return theme.id
    }

    @discardableResult
    func replaceThemeLibrary(_ replacement: TerminalThemeLibrary) -> Bool {
        guard themeLibraryLoadError == nil,
              replacement.schemaVersion == TerminalThemeLibrary.currentSchemaVersion,
              replacement.records.count <= TerminalThemeLibrary.maximumRecordCount,
              replacement.activeRecords.count <= TerminalThemeLibrary.maximumThemeCount,
              replacement.activeRecords.allSatisfy({ $0.theme.isValidForPersistence }),
              replacement.activeRecords.filter(\.isBuiltIn).count == 1 else {
            return false
        }
        var canonical = replacement
        canonical.canonicalize()
        themeLibrary = canonical
        currentTheme = canonical.selectedTheme ?? currentTheme
        persistThemeLibrary()
        return true
    }

    private var canAddThemeRecord: Bool {
        themeLibrary.activeRecords.count < TerminalThemeLibrary.maximumThemeCount
            && themeLibrary.records.count < TerminalThemeLibrary.maximumRecordCount
    }

    private func persistThemeLibrary() {
        guard themeLibraryLoadError == nil else { return }
        do {
            themeLibrary.canonicalize()
            let data = try JSONEncoder().encode(themeLibrary)
            settingsDefaults.set(data, forKey: UserDefaultsKeys.themeLibrary)
            if let selected = themeLibrary.selectedTheme {
                currentTheme = selected
                settingsDefaults.set(
                    try JSONEncoder().encode(selected),
                    forKey: UserDefaultsKeys.theme
                )
            }
        } catch {
            Logger.settings.error("Failed to save theme library: \(error)")
        }
        scheduleICloudSettingsPush()
    }

    func setICloudSyncEnabled(_ enabled: Bool) {
        guard iCloudSyncEnabled != enabled else { return }
        iCloudSyncEnabled = enabled
        settingsDefaults.set(enabled, forKey: UserDefaultsKeys.iCloudSettingsSyncEnabled)
        configureICloudSettingsSync()
    }

    private func configureICloudSettingsSync() {
        iCloudConfigurationTask?.cancel()
        iCloudPushTask?.cancel()
        iCloudSyncConfigured = false

        // A UI-test run keeps its settings local: its themes and preferences are fixtures, and
        // the key-value store would carry them to the person's other devices.
        guard iCloudSyncEnabled, !SharedDefaults.isUITestRun else {
            iCloudSettingsSyncService.stop()
            workgroupsSyncService.stop()
            workgroupsSyncStarted = false
            iCloudSyncStatusText = "Off"
            return
        }
        startWorkgroupsSync()

        iCloudConfigurationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.iCloudSettingsSyncService.start(
                enabled: true,
                onMerge: { [weak self] payload in
                    self?.applyICloudSettingsPayload(payload)
                },
                onStatusChange: { [weak self] status, errorDescription in
                    self?.updateICloudSyncStatus(status, errorDescription: errorDescription)
                }
            )
            guard !Task.isCancelled, self.iCloudSyncEnabled else { return }
            guard self.iCloudSettingsSyncService.status == .unavailable else { return }
            self.iCloudSyncConfigured = true
            self.scheduleICloudSettingsPush()
        }
    }

    private func updateICloudSyncStatus(
        _ status: ICloudSettingsSyncStatus,
        errorDescription: String?
    ) {
        switch status {
        case .disabled:
            iCloudSyncStatusText = "Off"
        case .syncing:
            iCloudSyncStatusText = "Syncing…"
        case .synced:
            let needsInitialPush = !iCloudSyncConfigured
            iCloudSyncConfigured = true
            iCloudSyncStatusText = "Up to date"
            if needsInitialPush {
                scheduleICloudSettingsPush()
            } else if iCloudSyncDirty {
                scheduleICloudSettingsPush(markDirty: false)
            }
        case .unavailable:
            iCloudSyncStatusText = errorDescription ?? "iCloud sync is unavailable"
        case .quota:
            iCloudSyncStatusText = errorDescription ?? "iCloud storage quota exceeded"
        case .account:
            iCloudSyncConfigured = false
            iCloudPushTask?.cancel()
            iCloudSyncStatusText = errorDescription ?? "Sign in to iCloud to sync"
        case .error:
            iCloudSyncStatusText = errorDescription ?? "Sync failed"
        }
    }

    private func scheduleICloudSettingsPush(
        markDirty: Bool = true,
        delay: Duration = .milliseconds(400)
    ) {
        guard iCloudSyncConfigured, iCloudSyncEnabled, !isApplyingICloudPayload else { return }
        if markDirty {
            iCloudSyncDirty = true
            iCloudRetryAttempt = 0
        }
        iCloudPushTask?.cancel()
        iCloudPushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            self.iCloudSyncDirty = false
            do {
                _ = try await self.iCloudSettingsSyncService.push(
                    self.makeICloudSettingsPayload()
                )
            } catch is CancellationError {
                return
            } catch {
                self.iCloudSyncDirty = true
                // The service has logged it, case and detail, under this store's key: the
                // `\(error)` this line logged bridged to "GlassSettingsSyncError Code=3" (W18).
                if self.shouldRetryICloudSync(after: error), self.iCloudRetryAttempt < 5 {
                    self.iCloudRetryAttempt += 1
                    let seconds = min(30, 1 << self.iCloudRetryAttempt)
                    self.scheduleICloudSettingsPush(
                        markDirty: false,
                        delay: .seconds(seconds)
                    )
                }
            }
        }
    }

    private func shouldRetryICloudSync(after error: Error) -> Bool {
        guard let syncError = error as? ICloudSettingsSyncError else { return false }
        switch syncError {
        case .unavailable:
            return true
        default:
            return false
        }
    }

    private func applyICloudSettingsPayload(_ payload: ICloudSettingsSyncPayload) {
        guard (try? payload.validate()) != nil else { return }
        isApplyingICloudPayload = true
        defer { isApplyingICloudPayload = false }

        let incomingLibrary = TerminalThemeLibrary(
            records: payload.themeRecords.map(Self.localThemeRecord),
            selectedThemeID: payload.selectedThemeID,
            selectionModifiedAt: payload.selectionModifiedAt
        )
        themeLibrary.merge(incomingLibrary)
        currentTheme = themeLibrary.selectedTheme ?? currentTheme

        let preferences = payload.preferences
        autoReconnect = preferences.autoReconnect
        confirmBeforeClosing = preferences.confirmBeforeClosing
        saveScrollback = preferences.saveScrollback
        maxScrollbackLines = Self.clampedScrollbackLines(preferences.maximumScrollbackLines)
        if let columns = preferences.initialTerminalColumns,
           let rows = preferences.initialTerminalRows {
            let geometry = TerminalGeometry(rows: rows, columns: columns)
            initialTerminalColumns = geometry.columns
            initialTerminalRows = geometry.rows
        }
        bellEnabled = preferences.bellEnabled
        visualBell = preferences.visualBell
        cursorStyle = preferences.cursorStyle
        blinkingCursor = preferences.blinkingCursor
        if let raw = preferences.pathPreviews, let synced = TerminalPathPreviews(rawValue: raw) {
            pathPreviews = synced
        }
        if let raw = preferences.whenResized, let synced = TerminalResizeBehavior(rawValue: raw) {
            whenResized = synced
        }
        if let synced = preferences.focusEnvironment, FocusEnvironmentFiles.isValidID(synced) {
            focusEnvironment = synced
        }
        terminalScheme = Self.scheme(synced: preferences.terminalScheme, current: terminalScheme)
        if let synced = preferences.focusOpensImmersed {
            focusOpensImmersed = synced
        }
        if let synced = preferences.focusEnvironmentSound {
            focusEnvironmentSound = synced
        }
        // `glassFrost`, `windowOpacity` and `blurBackground` are the shell's layer state
        // (Settings → Appearance), still carried in the payload for glas.sh's readers but not
        // applied here: the store is shared with glas.sh (D3) and applying its payload at launch
        // overwrote the user's local Appearance choice on every relaunch.
        interactiveGlass = preferences.interactiveGlass
        glassTint = preferences.glassTint

        persistThemeLibrary()
        saveSettings()
    }

    private func makeICloudSettingsPayload() -> ICloudSettingsSyncPayload {
        ICloudSettingsSyncPayload(
            themeRecords: themeLibrary.records.map(Self.cloudThemeRecord),
            selectedThemeID: themeLibrary.selectedThemeID,
            selectionModifiedAt: themeLibrary.selectionModifiedAt,
            preferences: ICloudPortableTerminalPreferences(
                autoReconnect: autoReconnect,
                confirmBeforeClosing: confirmBeforeClosing,
                saveScrollback: saveScrollback,
                maximumScrollbackLines: maxScrollbackLines,
                initialTerminalColumns: initialTerminalColumns,
                initialTerminalRows: initialTerminalRows,
                bellEnabled: bellEnabled,
                visualBell: visualBell,
                cursorStyle: cursorStyle,
                blinkingCursor: blinkingCursor,
                glassFrost: glassFrost,
                windowOpacity: windowOpacity,
                blurBackground: blurBackground,
                interactiveGlass: interactiveGlass,
                glassTint: glassTint,
                pathPreviews: pathPreviews.rawValue,
                whenResized: whenResized.rawValue,
                focusEnvironment: Self.sentFromVisionPro(focusEnvironment),
                focusOpensImmersed: Self.sentFromVisionPro(focusOpensImmersed),
                focusEnvironmentSound: Self.sentFromVisionPro(focusEnvironmentSound),
                terminalScheme: terminalScheme?.uuidString ?? ""
            )
        )
    }

    /// Only Vision Pro has Focus Mode's environments (the owner, 2026-10-26: "only on visionOS"), so
    /// only it says which one and how it opens: a Mac's or an iPhone's unchosen default would undo
    /// the headset's choice.
    nonisolated static func sentFromVisionPro<Value>(_ chosen: Value) -> Value? {
        #if os(visionOS)
        chosen
        #else
        nil
        #endif
    }

    private static func cloudThemeRecord(_ record: TerminalThemeRecord) -> ICloudTerminalThemeRecord {
        ICloudTerminalThemeRecord(
            theme: cloudTheme(record.theme),
            origin: record.origin,
            modifiedAt: record.modifiedAt,
            deletedAt: record.deletedAt
        )
    }

    private static func localThemeRecord(_ record: ICloudTerminalThemeRecord) -> TerminalThemeRecord {
        TerminalThemeRecord(
            theme: localTheme(record.theme),
            origin: record.origin,
            modifiedAt: record.modifiedAt,
            deletedAt: record.deletedAt
        )
    }

    private static func cloudTheme(_ theme: TerminalTheme) -> ICloudTerminalTheme {
        ICloudTerminalTheme(
            id: theme.id,
            name: theme.name,
            background: cloudColor(theme.background),
            foreground: cloudColor(theme.foreground),
            cursor: cloudColor(theme.cursor),
            selection: cloudColor(theme.selection),
            ansiColors: theme.ansiColors.map(cloudColor),
            fontName: theme.fontName,
            fontSize: Double(theme.fontSize),
            preferredAppearance: theme.preferredAppearance
        )
    }

    private static func localTheme(_ theme: ICloudTerminalTheme) -> TerminalTheme {
        let colors = theme.ansiColors
        return TerminalTheme(
            id: theme.id,
            name: theme.name,
            background: localColor(theme.background),
            foreground: localColor(theme.foreground),
            cursor: localColor(theme.cursor),
            selection: localColor(theme.selection),
            black: localColor(colors[0]),
            red: localColor(colors[1]),
            green: localColor(colors[2]),
            yellow: localColor(colors[3]),
            blue: localColor(colors[4]),
            magenta: localColor(colors[5]),
            cyan: localColor(colors[6]),
            white: localColor(colors[7]),
            brightBlack: localColor(colors[8]),
            brightRed: localColor(colors[9]),
            brightGreen: localColor(colors[10]),
            brightYellow: localColor(colors[11]),
            brightBlue: localColor(colors[12]),
            brightMagenta: localColor(colors[13]),
            brightCyan: localColor(colors[14]),
            brightWhite: localColor(colors[15]),
            fontName: theme.fontName,
            fontSize: CGFloat(theme.fontSize),
            preferredAppearance: theme.preferredAppearance
        )
    }

    private static func cloudColor(_ color: CodableColor) -> ICloudTerminalColor {
        ICloudTerminalColor(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
    }

    private static func localColor(_ color: ICloudTerminalColor) -> CodableColor {
        CodableColor(sRGBRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
    }

    func loadSnippets() {
        guard let data = settingsDefaults.data(forKey: UserDefaultsKeys.snippets) else {
            snippets = []
            return
        }

        do {
            snippets = try JSONDecoder().decode([CommandSnippet].self, from: data)
        } catch {
            Logger.settings.error("Failed to load snippets: \(error)")
            snippets = []
        }
    }

    func saveSnippets() {
        do {
            let data = try JSONEncoder().encode(snippets)
            settingsDefaults.set(data, forKey: UserDefaultsKeys.snippets)
        } catch {
            Logger.settings.error("Failed to save snippets: \(error)")
        }
    }

    func addSnippet(_ snippet: CommandSnippet) {
        snippets.append(snippet)
        saveSnippets()
    }

    func updateSnippet(_ snippet: CommandSnippet) {
        if let index = snippets.firstIndex(where: { $0.id == snippet.id }) {
            snippets[index] = snippet
            saveSnippets()
        }
    }

    func deleteSnippet(_ snippet: CommandSnippet) {
        snippets.removeAll { $0.id == snippet.id }
        saveSnippets()
    }

    func useSnippet(_ snippetID: UUID) {
        if let index = snippets.firstIndex(where: { $0.id == snippetID }) {
            snippets[index].lastUsed = Date()
            snippets[index].useCount += 1
            saveSnippets()
        }
    }

    // MARK: - Workgroup Presets

    // Device-only preferences. Never included in the iCloud settings payload.
    func sshSubstitutions(for preset: LayoutPreset) -> [Int: WorkgroupSSHSubstitution] {
        let key = "workgroupSSHSubstitutions." + preset.id.uuidString
        guard let data = settingsDefaults.data(forKey: key),
              let saved = try? JSONDecoder().decode([Int: WorkgroupSSHSubstitution].self, from: data) else { return [:] }
        return saved.filter { index, replacement in
            preset.sessionIntents.indices.contains(index)
                && preset.sessionIntents[index].kind == .local
                // A tmux name the Mac wrote back does not undo this device's choice (W4b).
                && preset.sessionIntents[index].sameTerminal(as: replacement.source)
        }
    }

    func saveSSHSubstitutions(_ values: [Int: WorkgroupSSHSubstitution], for preset: LayoutPreset) {
        guard let data = try? JSONEncoder().encode(values) else { return }
        settingsDefaults.set(data, forKey: "workgroupSSHSubstitutions." + preset.id.uuidString)
    }

    func loadLayoutPresets() {
        guard let data = settingsDefaults.data(forKey: UserDefaultsKeys.layoutPresets) else {
            layoutPresets = []
            return
        }
        do {
            let decoded = try JSONDecoder().decode([LayoutPreset].self, from: data)
            let normalized = Self.validWorkgroupPresets(decoded)
            let requiresRewrite = decoded.contains(where: \.needsMigration)
                || normalized != decoded
            layoutPresets = normalized
            if requiresRewrite {
                // Rewrite legacy or invalid records once as canonical, bounded,
                // versioned workgroup recipes. Migration is idempotent.
                saveLayoutPresets()
            }
        } catch {
            Logger.settings.error("Failed to load layout presets: \(error)")
            layoutPresets = []
        }
    }

    func saveLayoutPresets() {
        do {
            layoutPresets = Self.validWorkgroupPresets(layoutPresets)
            let data = try JSONEncoder().encode(layoutPresets)
            settingsDefaults.set(data, forKey: UserDefaultsKeys.layoutPresets)
        } catch {
            Logger.settings.error("Failed to save layout presets: \(error)")
        }
    }

    func addLayoutPreset(_ preset: LayoutPreset) {
        upsertLayoutPreset(preset)
    }

    func upsertLayoutPreset(_ preset: LayoutPreset) {
        var normalized = preset.migratedToCurrentSchema()
        #if os(macOS)
        // A workgroup this Mac saves: its local terminals no Mac has claimed are this Mac's.
        if let thisMac = thisMacServerID?() {
            for index in normalized.sessionIntents.indices
            where normalized.sessionIntents[index].kind == .local && normalized.sessionIntents[index].macServerID == nil {
                normalized.sessionIntents[index].macServerID = thisMac
            }
        }
        #endif
        guard normalized.isValidForPersistence else {
            Logger.settings.error("Refusing to persist an invalid workgroup preset")
            return
        }
        normalized.modifiedAt = Date()
        if let index = layoutPresets.firstIndex(where: { $0.id == normalized.id }) {
            layoutPresets[index] = normalized
        } else {
            layoutPresets.append(normalized)
        }
        saveLayoutPresets()
        var tombstones = workgroupTombstones
        if tombstones.removeValue(forKey: normalized.id) != nil { workgroupTombstones = tombstones }
        pushWorkgroups()
    }

    func deleteLayoutPreset(_ preset: LayoutPreset) {
        layoutPresets.removeAll { $0.id == preset.id }
        saveLayoutPresets()
        var tombstones = workgroupTombstones
        tombstones[preset.id] = Date()
        workgroupTombstones = tombstones
        pushWorkgroups()
    }

    // MARK: Workgroups on every device (2026-10-08)

    /// Workgroups deleted here, and when, so the deletion travels. Kept for 90 days.
    private var workgroupTombstones: [UUID: Date] {
        get {
            guard let data = settingsDefaults.data(forKey: UserDefaultsKeys.layoutPresetTombstones),
                  let decoded = try? JSONDecoder().decode([UUID: Date].self, from: data) else { return [:] }
            return decoded
        }
        set {
            let cutoff = Date().addingTimeInterval(-90 * 24 * 60 * 60)
            let kept = newValue.filter { $0.value > cutoff }
            if let data = try? JSONEncoder().encode(kept) {
                settingsDefaults.set(data, forKey: UserDefaultsKeys.layoutPresetTombstones)
            }
        }
    }

    /// This device's workgroups as the sync carries them: without when each was last opened.
    var workgroupsPayload: ICloudWorkgroupsPayload {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var records = layoutPresets.compactMap { preset -> ICloudWorkgroupsPayload.Record? in
            var travelling = preset
            travelling.lastUsed = nil
            guard let data = try? encoder.encode(travelling) else { return nil }
            return .init(id: preset.id, changedAt: preset.modifiedAt ?? preset.createdAt, preset: data)
        }
        let present = Set(layoutPresets.map(\.id))
        records += workgroupTombstones.filter { !present.contains($0.key) }
            .map { .init(id: $0.key, changedAt: $0.value, preset: nil) }
        return ICloudWorkgroupsPayload(records: records.sorted { $0.id.uuidString < $1.id.uuidString })
    }

    /// Takes each newer workgroup, or deletion, from another device. When it was last opened
    /// here stays as it was.
    func applyWorkgroups(_ incoming: ICloudWorkgroupsPayload) {
        var tombstones = workgroupTombstones
        var changed = false
        let ours = Dictionary(workgroupsPayload.records.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for record in incoming.records {
            let local = ours[record.id]
            guard local == nil || (ICloudWorkgroupsPayload.newer(record, local!) == record && record != local) else { continue }
            if let data = record.preset,
               var preset = (try? JSONDecoder().decode(LayoutPreset.self, from: data))?.migratedToCurrentSchema(),
               preset.id == record.id, preset.isValidForPersistence {
                preset.lastUsed = layoutPresets.first(where: { $0.id == record.id })?.lastUsed
                preset.modifiedAt = record.changedAt
                if let index = layoutPresets.firstIndex(where: { $0.id == record.id }) {
                    layoutPresets[index] = preset
                } else {
                    layoutPresets.append(preset)
                }
                tombstones.removeValue(forKey: record.id)
                changed = true
            } else if record.preset == nil {
                let before = layoutPresets.count
                layoutPresets.removeAll { $0.id == record.id }
                tombstones[record.id] = record.changedAt
                changed = changed || before != layoutPresets.count || local?.preset != nil
            }
        }
        guard changed else { return }
        saveLayoutPresets()
        workgroupTombstones = tombstones
    }

    func startWorkgroupsSync() {
        guard !workgroupsSyncStarted else { return }
        workgroupsSyncStarted = true
        let service = workgroupsSyncService
        Task { @MainActor [weak self] in
            await service.start(onMerge: { [weak self] incoming in self?.applyWorkgroups(incoming) })
            self?.pushWorkgroups()
        }
    }

    private func pushWorkgroups() {
        guard workgroupsSyncStarted else { return }
        let payload = workgroupsPayload
        let service = workgroupsSyncService
        Task { try? await service.push(payload) }
    }

    // MARK: Workgroups keep their tmux sessions (W4b, 2026-10-08)

    /// This Mac's own Terminal service in the library (D86), set by the composition root; nil off
    /// a Mac, and on a Mac the library does not know as itself. Workgroups record it on the local
    /// terminals this Mac saves or runs (`SessionIntent.macServerID`).
    var thisMacServerID: (@MainActor () -> UUID?)?

    /// The tmux sessions saved workgroups hold on an SSH server — its SSH terminals' and, when the
    /// server is a Mac, that Mac's local terminals' — so a new terminal there skips them.
    func tmuxSessionsHeld(forServer serverID: UUID) -> Set<String> {
        LayoutPreset.tmuxSessionsHeld(in: layoutPresets, serverID: serverID, thisMac: thisMacServerID?())
    }

    /// The workgroups saved in `defaults`, read without a settings manager: the Mac's window
    /// controllers read their other settings from the same store.
    static func savedLayoutPresets(in defaults: UserDefaults) -> [LayoutPreset] {
        guard let data = defaults.data(forKey: UserDefaultsKeys.layoutPresets),
              let presets = try? JSONDecoder().decode([LayoutPreset].self, from: data) else { return [] }
        return presets
    }

    /// A terminal opened from a workgroup without a saved tmux session claimed `name`: the
    /// workgroup keeps it, so it attaches to that session the next time it opens, on any device.
    /// Once: a saved name is never replaced, and nothing is written when the pane at `index` is
    /// no longer the one that opened — the workgroup was edited meanwhile. This is the one change
    /// opening a workgroup sends (amends D51's "opening sends nothing").
    @discardableResult
    func recordWorkgroupTmuxSession(_ name: String, workgroupID: UUID, index: Int,
                                    opened: LayoutPreset.SessionIntent) -> Bool {
        guard TerminalTmux.isValidSessionName(name),
              let position = layoutPresets.firstIndex(where: { $0.id == workgroupID }),
              layoutPresets[position].sessionIntents.indices.contains(index) else { return false }
        var preset = layoutPresets[position]
        let saved = preset.sessionIntents[index]
        // The same machine, however it was reached: a Mac terminal opened over SSH on its Mac from
        // another device, or an SSH terminal to this Mac opened here as a local one (2026-10-29).
        let thisMac = thisMacServerID?()
        guard saved.tmuxSession == nil,
              saved.kind == opened.kind ? saved.serverID == opened.serverID
                                        : saved.machine(thisMac: thisMac) == opened.machine(thisMac: thisMac)
        else { return false }
        preset.sessionIntents[index].tmuxSession = name
        upsertLayoutPreset(preset)
        return true
    }

    /// A Mac's local terminal from a workgroup runs here: the workgroup records this Mac as its
    /// Mac, once, so other devices open it here rather than copies (2026-10-29). Only a local
    /// terminal no Mac has claimed, and only while the pane at `index` is still it (`session`, the
    /// tmux session the pane runs in, when the workgroup has one saved).
    @discardableResult
    func recordWorkgroupMac(workgroupID: UUID, index: Int, session: String?) -> Bool {
        guard let thisMac = thisMacServerID?(),
              let position = layoutPresets.firstIndex(where: { $0.id == workgroupID }),
              layoutPresets[position].sessionIntents.indices.contains(index) else { return false }
        let saved = layoutPresets[position].sessionIntents[index]
        guard saved.kind == .local, saved.macServerID == nil,
              saved.tmuxSession == nil || saved.tmuxSession == session else { return false }
        upsertLayoutPreset(layoutPresets[position])
        return layoutPresets[position].sessionIntents[index].macServerID == thisMac
    }

    /// A tmux session someone renamed (`%session-renamed`, 2026-10-29): every workgroup that saved
    /// it on that machine (`serverID`, nil for this Mac) keeps it by its new name. Otherwise the
    /// next open would make a new session under the old name and run its startup command again.
    @discardableResult
    func renameWorkgroupTmuxSession(from old: String, to new: String, serverID: UUID?) -> Bool {
        guard old != new, TerminalTmux.isValidSessionName(new) else { return false }
        let thisMac = thisMacServerID?()
        let machine = serverID == thisMac ? nil : serverID
        var renamed = false
        for var preset in layoutPresets {
            var changed = false
            for index in preset.sessionIntents.indices
            where preset.sessionIntents[index].tmuxSession == old
                && preset.sessionIntents[index].machine(thisMac: thisMac) == machine {
                preset.sessionIntents[index].tmuxSession = new
                changed = true
            }
            if changed {
                upsertLayoutPreset(preset)
                renamed = true
            }
        }
        return renamed
    }

    func updateLayoutPresetLastUsed(_ presetID: UUID) {
        if let index = layoutPresets.firstIndex(where: { $0.id == presetID }) {
            layoutPresets[index].lastUsed = Date()
            saveLayoutPresets()
        }
    }

    private static func validWorkgroupPresets(_ candidates: [LayoutPreset]) -> [LayoutPreset] {
        var seenIDs = Set<UUID>()
        let newestUnique: [LayoutPreset] = candidates.reversed().compactMap { candidate in
            let normalized = candidate.migratedToCurrentSchema()
            guard normalized.isValidForPersistence,
                  seenIDs.insert(normalized.id).inserted else { return nil }
            return normalized
        }
        return Array(newestUnique.reversed())
    }
}

/// Canonical, independently resolved levels for the terminal's two appearance
/// dimensions. Opacity paints the theme color; blur composites passthrough
/// frosting. Keeping them separate preserves all four endpoint combinations.
struct TerminalGlassAppearance: Equatable {
    let opacity: Double
    let blur: Double

    init(opacity: Double, blur: Double) {
        self.opacity = SettingsManager.unitValue(opacity)
        self.blur = SettingsManager.unitValue(blur)
    }

    /// The window's opacity and blur where it sets them — Appearance's opacity and frost, as the
    /// window overrides them (W22) — the settings' otherwise (W20).
    static func resolved(
        globalOpacity: Double,
        globalBlur: Double,
        window: GlassWindowOverrides
    ) -> Self {
        Self(
            opacity: window.value(of: GlassLayerSettings.opacity, over: globalOpacity),
            blur: window.value(of: GlassLayerSettings.frost, over: globalBlur)
        )
    }

    var paintsTheme: Bool { opacity > 0 }
    var compositesBlur: Bool { blur > 0 }
    var isFullyTransparent: Bool { !paintsTheme && !compositesBlur }
}

/// A key with no name cannot be told apart in the list or chosen in a form.
enum SSHKeyNameError: LocalizedError {
    case empty
    var errorDescription: String? { "A key needs a name." }
}
