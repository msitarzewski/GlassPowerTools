import Foundation
import Darwin
import Testing
import GlassConnectionKit
import GlassHostCatalog

/// The library's lock is only ever held inside background time (`HostCatalogSuspensionGuard`).
///
/// iOS ended the app on the Duo on 2026-12-18 (0xdead10cc) for being suspended while it held the
/// lock in the App Group container. The guard is the system's background task in the app; here it
/// is a recorder that looks at the lock file itself each time it is asked for time and each time
/// the time is given back. Neither may find the lock held: taken before the time, or let go after
/// giving it back, is the moment the app can be put away holding it.
@Suite("The host library's lock is held only inside background time")
nonisolated struct HostCatalogSuspensionTests {
    private let scratch = TestScratch("catalog-suspension")

    /// What the recorder saw. Locked, because the store calls it from its own actor.
    private final class Record: @unchecked Sendable {
        private let lock = NSLock()
        private var _begins = 0, _ends = 0, _heldAt: [String] = []
        func began(lockHeld: Bool) { lock.withLock { _begins += 1; if lockHeld { _heldAt.append("begin \(_begins)") } } }
        func ended(lockHeld: Bool) { lock.withLock { _ends += 1; if lockHeld { _heldAt.append("end \(_ends)") } } }
        var begins: Int { lock.withLock { _begins } }
        var ends: Int { lock.withLock { _ends } }
        var heldAt: [String] { lock.withLock { _heldAt } }
    }

    /// Whether anyone holds `url`'s lock file now: another descriptor's exclusive lock, not waited for.
    private static func lockIsHeld(_ url: URL) -> Bool {
        let descriptor = open(url.appendingPathExtension("lock").path, O_CREAT | O_RDWR | O_CLOEXEC, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { return errno == EWOULDBLOCK }
        flock(descriptor, LOCK_UN)
        return false
    }

    private static func recording(_ record: Record, for url: URL) -> HostCatalogSuspensionGuard {
        HostCatalogSuspensionGuard { _ in
            record.began(lockHeld: lockIsHeld(url))
            return { record.ended(lockHeld: lockIsHeld(url)) }
        }
    }

    @Test("Each read and write asks for time before the lock and gives it back after, a failed one too")
    func lockInsideTheTime() async throws {
        let url = try scratch.folder().appendingPathComponent("hosts.json")
        let record = Record()
        let store = HostCatalogStore(fileURL: url, suspensionGuard: Self.recording(record, for: url))
        let host = try HostProfile(displayName: "Build machine")
        try await store.upsert(host)
        #expect(try await store.snapshot().map(\.id) == [host.id])
        try await store.delete(hostID: host.id)
        // A transaction whose body throws gives the time back all the same.
        await #expect(throws: HostCatalogError.hostDeleted(host.id)) { try await store.upsert(host) }

        #expect(record.begins == 4)
        #expect(record.ends == 4)
        #expect(record.heldAt.isEmpty, "the lock was held as time was asked for or given back: \(record.heldAt)")
    }

    @Test("When the system gives no time, no lock is taken and the library is left as it was")
    func refusedTimeTakesNoLock() async throws {
        let folder = try scratch.folder()
        let url = folder.appendingPathComponent("hosts.json")
        let refused = HostCatalogSuspensionGuard { _ in nil }
        let host = try HostProfile(displayName: "Build machine")

        let refusing = HostCatalogStore(fileURL: url, suspensionGuard: refused)
        await #expect(throws: HostCatalogError.suspending) { try await refusing.upsert(host) }
        // Nothing opened: taking the lock creates its file, and saving creates the library's.
        #expect(!FileManager.default.fileExists(atPath: url.appendingPathExtension("lock").path))
        #expect(!FileManager.default.fileExists(atPath: url.path))

        try await HostCatalogStore(fileURL: url).upsert(host)
        let before = try Data(contentsOf: url)
        var renamed = host
        renamed.displayName = "Renamed"
        await #expect(throws: HostCatalogError.suspending) { try await refusing.upsert(renamed) }
        await #expect(throws: HostCatalogError.suspending) { try await refusing.snapshot() }
        #expect(try Data(contentsOf: url) == before)
    }
}
