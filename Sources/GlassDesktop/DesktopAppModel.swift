import Foundation
import Darwin
import Observation
import GlassConnectionKit
import GlassShell
import GlassHostCatalog
import GlasSecretStore
import os

/// Synchronous credential boundary. Production delegates directly to the family
/// store; tests can exercise transaction failures without creating secret items.
@MainActor
public struct DesktopCredentialAccess {
    public var retrieve: (UUID, SecretStoreConfiguration, String?) throws -> RDPCredential
    public var save: (RDPCredential, UUID, SecretStoreConfiguration) throws -> Void
    public var delete: (UUID, SecretStoreConfiguration) throws -> Void
    public var availability: (UUID, SecretStoreConfiguration) -> RDPCredentialAvailability
    public var migrate: (UUID, SecretStoreConfiguration, SecretStoreConfiguration) throws -> Void

    public init(retrieve: @escaping (UUID, SecretStoreConfiguration, String?) throws -> RDPCredential,
                save: @escaping (RDPCredential, UUID, SecretStoreConfiguration) throws -> Void,
                delete: @escaping (UUID, SecretStoreConfiguration) throws -> Void,
                availability: @escaping (UUID, SecretStoreConfiguration) -> RDPCredentialAvailability,
                migrate: @escaping (UUID, SecretStoreConfiguration, SecretStoreConfiguration) throws -> Void) {
        self.retrieve = retrieve; self.save = save; self.delete = delete
        self.availability = availability; self.migrate = migrate
    }

    public static var live: Self {
        Self(retrieve: { try RDPCredentialStore.retrieve(for: $0, config: $1, authenticationPrompt: $2) },
             save: { try RDPCredentialStore.save($0, for: $1, config: $2) },
             delete: { try RDPCredentialStore.delete(for: $0, config: $1) },
             availability: { RDPCredentialStore.availability(for: $0, config: $1) },
             migrate: { _ = try RDPCredentialStore.prepareMobilityMigration(for: $0, from: $1, to: $2) })
    }

    /// A store that lives in memory for the duration of a test. Exists so the desktop's own tests
    /// can exercise the real save path without writing into the user's Keychain — the same
    /// isolation the UI tests needed after they filled the real saved-server list.
    public static func inMemory() -> Self {
        final class Box: @unchecked Sendable {
            var values: [UUID: RDPCredential] = [:]
        }
        let box = Box()
        return Self(
            retrieve: { id, _, _ in
                guard let credential = box.values[id] else { throw SecretStoreError.notFound }
                return credential
            },
            save: { credential, id, _ in box.values[id] = credential },
            delete: { id, _ in box.values.removeValue(forKey: id) },
            availability: { id, _ in box.values[id] == nil ? .missing : .available },
            migrate: { _, _, _ in }
        )
    }
}

@MainActor @Observable
public final class DesktopAppModel {
    private static let logger = Logger(subsystem: "com.glasspowertools", category: "desktop")
    public private(set) var connections: [DesktopConnection] = []
    /// The sessions that are on screen, for Active. Each window makes its own model, so until
    /// 2026-09-22 nothing in the capability could see a desktop at all (*"Desktops aren't
    /// showing in the Active section"*). A model joins on its first attempt and leaves when it
    /// closes; a dropped connection stays listed with its state, so Active can close it.
    public private(set) var liveSessions: [DesktopSessionModel] = []

    func noteLive(_ session: DesktopSessionModel) {
        guard !liveSessions.contains(where: { $0 === session }) else { return }
        liveSessions.append(session)
    }

    func noteClosed(_ session: DesktopSessionModel) {
        liveSessions.removeAll { $0 === session }
    }

    /// The open session for a desktop, which its desktop window and display windows share (W30).
    public func liveSession(for id: EndpointID) -> DesktopSessionModel? {
        liveSessions.first { $0.connection.id == id }
    }
    public private(set) var isLoaded = false
    public var errorMessage: String?
    public let notices: DesktopNotices
    /// Each desktop window's own settings on this device (W25), by the desktop's endpoint id.
    public let windowSettings: DesktopWindowSettingsStore
    public let storageDirectory: URL
    private var repository: DesktopRepository?
    private let accessGroup: String?
    private let credentials: DesktopCredentialAccess
    private var mutationLocked = false
    private var mutationWaiters: [CheckedContinuation<Void, Never>] = []

    /// `store` is the shell's catalog (D26); `storageDirectory` survives only for the managed
    /// files a desktop record can still point at, not for the records themselves.
    /// `windowSettings` defaults to memory only: the app passes one over this device's defaults
    /// (`GlassDesktopRuntime`), and a test or preview keeps nothing.
    public init(storageDirectory: URL? = nil, accessGroup: String? = nil,
                repository: DesktopRepository? = nil,
                credentialAccess: DesktopCredentialAccess? = nil, notices: DesktopNotices = .shared,
                windowSettings: DesktopWindowSettingsStore? = nil) {
        self.notices = notices
        self.windowSettings = windowSettings ?? DesktopWindowSettingsStore(defaults: nil)
        let directory = storageDirectory ?? URL.applicationSupportDirectory
            .appendingPathComponent("GlassPowerTools/Desktop", isDirectory: true)
        self.storageDirectory = directory
        // Nil until the composition root attaches the catalog: a model with no store reads and
        // writes nothing, which is what a preview or a unit test with no shell should do.
        self.repository = repository
        self.accessGroup = accessGroup
        self.credentials = credentialAccess ?? .live
    }

    /// The catalog-backed store, or a clear error when the composition root has not attached one.
    /// Preferable to an optional chain at nine call sites, which would quietly read as "no
    /// desktops" when the truth is "no library".
    private func requireRepository() throws -> DesktopRepository {
        guard let repository else { throw DesktopError.libraryUnavailable }
        return repository
    }

    /// D26: points this model at the shell's catalog. Called once, by the composition root.
    public func attach(store: any GlassServiceStore) async {
        repository = DesktopRepository(store: store)
        isLoaded = false
        await load()
    }

    public func load() async {
        // Not readable yet means *unknown*, not empty (D26): the composition root attaches the
        // store while the app is being built, and the catalog is read later. Loading anyway
        // replaces the saved desktops with nothing, and the next write makes that permanent.
        guard repository?.isCatalogLoaded ?? true else { return }
        await acquireMutation()
        defer { releaseMutation() }
        do {
            connections = try await requireRepository().load()
            isLoaded = true
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }

    /// The saved desktop for an endpoint — from memory when it has been read, and from the catalog
    /// when it has not. `load()` is deferred to a `Task` by `catalogDidLoad()`, so there is a window
    /// just after launch where `connections` is empty and the catalog is not.
    public func storedConnection(for id: EndpointID) -> DesktopConnection? {
        if let held = connections.first(where: { $0.id == id }) { return held }
        return repository?.record(for: id)
    }

    public func configuration(for connection: DesktopConnection) -> SecretStoreConfiguration {
        SecretStoreConfiguration(serviceNamePrefix: "sh.glas", accessGroup: accessGroup,
                                 useDataProtectionKeychain: true, mobilityPolicy: connection.mobility)
    }

    public func credential(for connection: DesktopConnection) throws -> RDPCredential {
        let value = try connection.validated()
        let credential = try credentials.retrieve(value.credentialID.rawValue, configuration(for: value), "Connect to \(value.name)")
        guard credential.username == value.credentialAccountName, (credential.domain ?? "") == value.domain else {
            throw AppStorageError.credentialAccountMismatch
        }
        return credential
    }

    public func credentialAvailability(for connection: DesktopConnection) -> RDPCredentialAvailability {
        credentials.availability(connection.credentialID.rawValue, configuration(for: connection))
    }

    public func save(_ connection: DesktopConnection, password: String?) async throws {
        await acquireMutation()
        defer { releaseMutation() }
        try Task.checkCancellation()
        var value = try connection.validated()
        // Refused **before** the Keychain is touched, as glassDT refused. The repository would
        // refuse the write anyway, but only after a new credential had been saved — and deleted
        // again, a round trip iCloud Keychain syncs, orphaned if the delete fails (found porting
        // glassDT's storage tests, 2026-09-27).
        guard try requireRepository().isCatalogLoaded else { throw DesktopError.libraryUnavailable }
        let current = try await requireRepository().load()
        let previous = current.first { $0.id == value.id }
        if let previous {
            value.createdAt = previous.createdAt
            value.lastConnectedAt = previous.lastConnectedAt
            // A caller cannot rebind an existing profile to an arbitrary secret.
            value.credentialID = previous.credentialID
            if previous.host != value.host || previous.port != value.port || previous.authentication != value.authentication {
                value.certificateSHA256 = nil
            } else {
                // General edits cannot install a pin or restore an older one.
                value.certificateSHA256 = previous.certificateSHA256
            }
            if password == nil && (previous.username != value.username || previous.domain != value.domain) {
                throw AppStorageError.passwordRequiredForAccountChange
            }
        }
        // The shell owns host identity now, so nothing is derived from a catalog here. An edit
        // keeps whatever host the record already belongs to; a new record is placed by the
        // capability, which is the only thing that knows which host the shell is adding it to.
        value.hostID = value.hostID ?? previous?.hostID
        // A password typed for a saved desktop replaces the one under the desktop's existing
        // credential ID; only a new desktop gets a new ID. Changing the ID moved the record's
        // pointer, which syncs: every other device then looked for a credential it did not have —
        // never, for a device-only password, and not until iCloud Keychain caught up for a synced
        // one — and asked for the password again (2026-10-01, two desktops on the headset).
        var newCredentialID: UUID?
        var replaced: RDPCredential??
        if let password {
            if previous == nil { value.credentialID = CredentialID() }
            let id = value.credentialID.rawValue, config = configuration(for: value)
            if previous != nil { replaced = .some(try? credentials.retrieve(id, config, nil)) }
            let credential = RDPCredential(username: value.credentialAccountName, domain: value.domain, password: password)
            do { try credentials.save(credential, id, config) }
            catch SecretStoreError.unableToSave {
                throw AppStorageError.recovery("The password could not be saved in Keychain, so these desktop changes were not saved. Unlock the device and retry. If it still fails, check that this build has access to its configured Keychain group.")
            }
            newCredentialID = id
        } else if let previous, previous.mobility != value.mobility {
            // No availability preflight: locked/missing/failed migration must
            // abort the metadata update instead of silently losing access.
            try credentials.migrate(previous.credentialID.rawValue, configuration(for: previous), configuration(for: value))
        }
        do {
            connections = try await requireRepository().save(value, replacing: previous)
            // A new password saved under a different storage choice leaves the old item behind
            // (synced and device-only items are separate Keychain entries): remove it. Best
            // effort — the record already says where the password is.
            if newCredentialID != nil, let previous, previous.mobility != value.mobility {
                try? credentials.delete(previous.credentialID.rawValue, configuration(for: previous))
            }
        } catch {
            if let newCredentialID {
                // Put back what the new password overwrote; a new desktop's credential just goes.
                do {
                    if case .some(.some(let old)) = replaced { try credentials.save(old, newCredentialID, configuration(for: value)) }
                    else { try credentials.delete(newCredentialID, configuration(for: value)) }
                } catch { throw AppStorageError.recovery("The connection could not be saved, and the password typed for it could not be undone. Enter the password again before connecting.") }
            }
            throw error
        }
    }

    /// A desktop saved as Remote Desktop whose machine shares its screen instead — a Mac (2026-12-06):
    /// the same desktop as Screen Sharing on Screen Sharing's port, with the same account and password.
    /// RFB has no domain, so a record that had one is saved without it, and its password saved again
    /// under the account as it now reads, which `save` requires for an account change.
    public func useScreenSharing(for connection: DesktopConnection) async throws -> DesktopConnection {
        guard let stored = storedConnection(for: connection.id) else { throw DesktopError.missingConnection }
        var updated = stored
        updated.protocol = .vnc
        updated.port = DesktopProtocol.vnc.defaultPort
        var password: String?
        if !stored.domain.isEmpty {
            password = try credential(for: stored).password.toUTF8String()
            if password == nil { throw CredentialMobilityError.invalidCredential }
        }
        try await save(updated, password: password)
        guard let saved = connections.first(where: { $0.id == stored.id }) else { throw DesktopError.missingConnection }
        return saved
    }

    public func toggleFavorite(_ id: EndpointID) async {
        await acquireMutation()
        defer { releaseMutation() }
        do {
            guard var value = try await requireRepository().load().first(where: { $0.id == id }) else { throw DesktopError.missingConnection }
            let previous = value
            value.isFavorite.toggle()
            connections = try await requireRepository().save(value, replacing: previous)
        } catch { errorMessage = error.localizedDescription }
    }

    public func delete(_ connection: DesktopConnection) async {
        await acquireMutation()
        defer { releaseMutation() }
        do {
            // The shell removes the host record and cascades to this capability (D25); this
            // deletes only what the capability itself stored.
            connections = try await requireRepository().delete(connection.id)
            // What its window kept on this device goes with it (W25; D26: every store cleaned up).
            windowSettings.remove(connection.id)
            // And the password it held. Removing the record alone left the credential in the
            // Keychain — synced, on every device — with nothing pointing at it. Deleting an item
            // another device already removed is not an error.
            // A failure here does not undo the removal the person asked for; it is logged.
            //
            // **Unless another saved desktop still points at it.** Copies of a record made by an
            // older sync share one credential; when the library folds a duplicate away, deleting
            // "its" password deleted the survivor's — synced, so on every device, and every
            // desktop on that machine asked for its password again (2026-10-01).
            if connections.contains(where: { $0.credentialID == connection.credentialID && $0.mobility == connection.mobility }) {
                errorMessage = nil
                return
            }
            do { try credentials.delete(connection.credentialID.rawValue, configuration(for: connection)) }
            catch { Self.logger.error("Removed desktop \(connection.id.rawValue, privacy: .public) but not its credential: \(error.localizedDescription, privacy: .public)") }
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }

    public func recordConnected(_ id: EndpointID, expectedConnection: DesktopConnection? = nil, at date: Date = Date()) async {
        await acquireMutation()
        defer { releaseMutation() }
        do {
            try Task.checkCancellation()
            connections = try await requireRepository().recordConnection(id, at: date, expectedConnection: expectedConnection)
        } catch is CancellationError {
            // A canceled attempt cannot publish delayed success history.
        } catch DesktopError.connectionChanged where expectedConnection != nil {
            // The saved endpoint changed while this session's history awaited I/O.
        } catch { errorMessage = error.localizedDescription }
    }

    public func approveCertificate(_ fingerprint: String, for id: EndpointID,
                                   expectedConnection: DesktopConnection) async throws -> DesktopConnection {
        await acquireMutation()
        defer { releaseMutation() }
        guard var value = try await requireRepository().load().first(where: { $0.id == id }) else { throw DesktopError.missingConnection }
        let expected = try expectedConnection.validated()
        guard expected.id == id, value.host == expected.host, value.port == expected.port,
              value.authentication == expected.authentication,
              value.certificateSHA256 == expected.certificateSHA256 else { throw DesktopError.connectionChanged }
        let previous = value
        value.certificateSHA256 = fingerprint
        value = try value.validated()
        connections = try await requireRepository().save(value, replacing: previous)
        return value
    }

    /// The Clipboard menu's Sync Automatically, saved for the desktop at once: that one setting,
    /// whatever else a session holds of the record.
    public func setClipboardSyncsAutomatically(_ syncs: Bool, for id: EndpointID) async throws -> DesktopConnection {
        await acquireMutation()
        defer { releaseMutation() }
        guard var value = try await requireRepository().load().first(where: { $0.id == id }) else { throw DesktopError.missingConnection }
        let previous = value
        value.clipboardSyncsAutomatically = syncs
        value = try value.validated()
        connections = try await requireRepository().save(value, replacing: previous)
        return value
    }

    // The pairing surface, the dual local/shared catalog, its availability probe and the
    // publication journal all lived here. They existed so three separate processes could agree
    // on one library; there is one process now, and the shell owns the catalog.


    private func acquireMutation() async {
        if mutationLocked {
            await withCheckedContinuation { mutationWaiters.append($0) }
        } else { mutationLocked = true }
    }

    private func releaseMutation() {
        if mutationWaiters.isEmpty { mutationLocked = false }
        else { mutationWaiters.removeFirst().resume() }
    }
}

public enum AppStorageError: Error, LocalizedError {
    case recovery(String)
    case passwordRequiredForAccountChange
    case credentialAccountMismatch
    public var errorDescription: String? {
        switch self {
        case .recovery(let message): message
        case .passwordRequiredForAccountChange: "Enter the password to save an account or domain change. The previous credential is still preserved."
        case .credentialAccountMismatch: "This credential belongs to a different account. Save the account and password together before connecting."
        }
    }
}
