import Foundation
import Testing
import GlassConnectionKit
import GlassLayers
@testable import GlassShell

/// A backend that records what it was asked to do. The real one needs CloudKit, an account and a
/// network; none of that is available to a unit test, which is why the backend is a protocol.
private final class RecordingBackend: GlassCatalogSyncBackend, @unchecked Sendable {
    var fetchCount = 0
    var subscribed = false
    var saved: [HostProfile] = []
    var subscribeError: (any Error)?
    /// Asked to subscribe, whether or not it could.
    var subscribeAttempts = 0

    func fetchChanges(since token: Data?) async throws -> (profiles: [HostProfile], token: Data?) {
        fetchCount += 1
        return ([], token)
    }
    func save(_ profiles: [HostProfile]) async throws { saved.append(contentsOf: profiles) }
    func subscribeToChanges() async throws {
        subscribeAttempts += 1
        if let subscribeError { throw subscribeError }
        subscribed = true
    }
}

private struct Boom: Error {}

/// A backend whose fetch waits while it is shut: a sync that stays running for as long as a test needs.
private final class GatedBackend: GlassCatalogSyncBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var shut = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var fetches = 0
    private var hasSubscribed = false

    var fetchCount: Int { lock.withLock { fetches } }
    var waitingCount: Int { lock.withLock { waiting.count } }
    var subscribed: Bool { lock.withLock { hasSubscribed } }

    func shutGate() { lock.withLock { shut = true } }
    func openGate() {
        let released = lock.withLock {
            shut = false
            defer { waiting = [] }
            return waiting
        }
        for fetch in released { fetch.resume() }
    }

    func fetchChanges(since token: Data?) async throws -> (profiles: [HostProfile], token: Data?) {
        await withCheckedContinuation { continuation in
            let waits = lock.withLock {
                fetches += 1
                if shut { waiting.append(continuation) }
                return shut
            }
            if !waits { continuation.resume() }
        }
        return ([], token)
    }
    func save(_ profiles: [HostProfile]) async throws {}
    func subscribeToChanges() async throws { lock.withLock { hasSubscribed = true } }
}

/// The layout's backend, held shut the same way: a layout sync that stays reading for as long as a test needs.
private final class GatedLayoutBackend: GlassLayoutSyncBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var shut = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var fetches = 0
    private var hasSubscribed = false

    var fetchCount: Int { lock.withLock { fetches } }
    var waitingCount: Int { lock.withLock { waiting.count } }
    var subscribed: Bool { lock.withLock { hasSubscribed } }

    func shutGate() { lock.withLock { shut = true } }
    func openGate() {
        let released = lock.withLock {
            shut = false
            defer { waiting = [] }
            return waiting
        }
        for fetch in released { fetch.resume() }
    }

    func fetchAll() async throws -> [GlassLayoutItem] {
        await withCheckedContinuation { continuation in
            let waits = lock.withLock {
                fetches += 1
                if shut { waiting.append(continuation) }
                return shut
            }
            if !waits { continuation.resume() }
        }
        return []
    }
    func save(_ items: [GlassLayoutItem]) async throws {}
    func remove(_ items: [GlassLayoutItem]) async throws {}
    func subscribeToChanges() async throws { lock.withLock { hasSubscribed = true } }
}

@Suite("Live catalog updates", .serialized)
@MainActor
struct GlassRemoteChangeTests {
    /// The catalog can take its lock after a test's own removal; this sweeps what that leaves.
    private let temporary = TestScratch("remote-change")

    private func makeModel() throws -> (GlassShellModel, URL) {
        let root = try temporary.folder()
        let model = GlassShellModel(storageDirectory: root.appendingPathComponent("app"),
                                    sharedContainerURL: root.appendingPathComponent("group"),
                                    resolveSharedContainer: false, accessGroup: "TEST.sh.glas.shared",
                                    layers: GlassLayerStore.forTest())
        return (model, root)
    }

    /// Until `condition` holds, for up to 30 s. These waited a fixed 150 ms, and a run whose other
    /// tests held the main actor longer than that failed them (2026-10-24).
    private func until(within limit: Duration = .seconds(30), _ condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + limit
        while !condition(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        return condition()
    }

    /// The defect this pins: a subscription can be registered and nothing listen for it, which is
    /// indistinguishable from working until two real devices are in front of you.
    @Test("Enabling sync registers for change notifications")
    func enablingSyncSubscribes() async throws {
        let (model, root) = try makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let backend = RecordingBackend()
        model.enableCatalogSync(backend)
        #expect(await until { backend.subscribed }, "a backend that is never asked to subscribe will never push")
    }

    @Test("A remote change notification reconciles the library")
    func remoteChangeTriggersASync() async throws {
        let (model, root) = try makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let backend = RecordingBackend()
        model.enableCatalogSync(backend)
        #expect(await until { backend.subscribed })
        let before = backend.fetchCount

        // Posted until a sync follows: the model starts listening a moment after it subscribes, and
        // a notification before that is not heard — as a push at launch isn't, before the library
        // reconciles on coming to the front.
        // Addressed to this model: the tests run side by side, and other tests' models listen too.
        #expect(await until {
            NotificationCenter.default.post(name: GlassShellModel.remoteChangeNotification, object: model)
            return backend.fetchCount > before
        }, "the push is only useful if something syncs on it")
    }

    @Test("A change notice addressed to another library doesn't sync this one; one for every library does")
    func remoteChangeForAnotherModel() async throws {
        let (model, root) = try makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let (other, otherRoot) = try makeModel()
        defer { try? FileManager.default.removeItem(at: otherRoot) }
        let backend = RecordingBackend()
        model.enableCatalogSync(backend)
        #expect(await until { backend.subscribed })
        // Heard at all: the listener starts a moment after it subscribes.
        #expect(await until {
            NotificationCenter.default.post(name: GlassShellModel.remoteChangeNotification, object: nil)
            return backend.fetchCount > 0
        })
        // Taken in order, each of this library's notices syncs it and each of another's is passed over. The
        // waits above can leave notices of their own queued, which sync after: one did after a bare 100 ms
        // under load (2026-11-02) and read as another library's notice syncing. So nothing here counts on
        // time: once the five are taken, the notices taken outnumber the syncs by them (and by any other
        // test's notice for its own library, taken here too). Each synced, they never would.
        for _ in 0..<5 {
            NotificationCenter.default.post(name: GlassShellModel.remoteChangeNotification, object: other)
        }
        #expect(await until { model.remoteChangesTaken - backend.fetchCount >= 5 },
                "another library's notice synced this one: \(model.remoteChangesTaken) taken, \(backend.fetchCount) syncs")
        withExtendedLifetime(other) {}
    }

    // MARK: A push waits for its syncs (2026-12-19)

    private var syncing: (GlassShellModel) -> Bool {
        { if case .syncing = $0.catalogSyncStatus { true } else { false } }
    }

    /// A model listening, with nothing left over from making sure it is: its notices taken and no sync running.
    private func listeningModel() async throws -> (GlassShellModel, GatedBackend, URL) {
        let (model, root) = try makeModel()
        let backend = GatedBackend()
        model.enableCatalogSync(backend)
        #expect(await until { backend.subscribed })
        let before = backend.fetchCount
        #expect(await until {
            NotificationCenter.default.post(name: GlassShellModel.remoteChangeNotification, object: model)
            return backend.fetchCount > before
        }, "the model never started listening")
        // Every notice still queued behind that one synced: one more, held until its turn has passed. Notices posted
        // before the listener started were never taken, so counting posts waited for them for good (the full suite,
        // 2026-12-19).
        let takenBefore = model.remoteChangesTaken
        let barrier = GlassRemoteChangeReceiver.post(addressedTo: model)
        let heldAtFirst = barrier.holds
        #expect(await barrier.finish(within: .seconds(30)),
                """
                the notices before this one were still syncing: held by \(barrier.holds) of \(heldAtFirst); \
                this model took \(model.remoteChangesTaken - takenBefore) since, syncing \(syncing(model))
                """)
        #expect(!syncing(model))
        return (model, backend, root)
    }

    @Test("A push waits until the sync it started has finished", .timeLimit(.minutes(1)))
    func pushWaitsForItsSync() async throws {
        let (model, backend, root) = try await listeningModel()
        defer { try? FileManager.default.removeItem(at: root) }
        backend.shutGate()
        defer { backend.openGate() }
        let fetchesBefore = backend.fetchCount
        var answered = false
        let push = Task { @MainActor in
            let finished = await GlassRemoteChangeReceiver.handleRemoteNotification([:], waitingUpTo: .seconds(30))
            answered = true
            return finished
        }
        #expect(await until { backend.waitingCount > 0 }, "the push started no sync")
        // The sync is in its fetch: a push that answered at once has answered by now.
        try await Task.sleep(for: .milliseconds(300))
        #expect(!answered, "the push answered while its sync was still fetching")
        #expect(syncing(model))
        backend.openGate()
        let finished = await push.value
        #expect(finished, "the push stopped waiting before its limit")
        #expect(!syncing(model), "the push answered before its sync had finished")
        #expect(backend.fetchCount > fetchesBefore)
    }

    /// The listener is still in the sync an earlier notice started when the push comes: the push is held from the
    /// moment it is posted, so it waits for that sync and for its own after it. A listener that held a notice only
    /// as it took it would leave this push held by nobody, and it answered at once.
    @Test("A push that comes during a sync waits for that sync and its own", .timeLimit(.minutes(1)))
    func pushDuringASyncWaitsForItsOwn() async throws {
        let (model, backend, root) = try await listeningModel()
        defer { try? FileManager.default.removeItem(at: root) }
        backend.shutGate()
        defer { backend.openGate() }
        let fetchesBefore = backend.fetchCount
        NotificationCenter.default.post(name: GlassShellModel.remoteChangeNotification, object: model)
        #expect(await until { backend.waitingCount > 0 }, "the earlier notice started no sync")
        var answered = false
        let push = Task { @MainActor in
            let finished = await GlassRemoteChangeReceiver.handleRemoteNotification([:], waitingUpTo: .seconds(30))
            answered = true
            return finished
        }
        try await Task.sleep(for: .milliseconds(300))
        #expect(!answered, "the push answered while the sync before its own was still fetching")
        backend.openGate()
        #expect(await push.value, "the push stopped waiting before its limit")
        #expect(backend.fetchCount >= fetchesBefore + 2, "the push answered before its own sync ran")
        #expect(!syncing(model))
    }

    /// Each wait here is watched, not trusted to end: a wait its limit doesn't end would hang the run, and a hang
    /// is no failure. The sync is let go after, so a wait that never ended does.
    @Test("A push stops waiting at its limit", .timeLimit(.minutes(1)))
    func pushStopsWaitingAtItsLimit() async throws {
        let (model, backend, root) = try await listeningModel()
        defer { try? FileManager.default.removeItem(at: root) }
        backend.shutGate()
        defer { backend.openGate() }
        var answer: (finished: Bool, waited: Duration)?
        let push = Task { @MainActor in
            let started = ContinuousClock.now
            let finished = await GlassRemoteChangeReceiver.handleRemoteNotification([:], waitingUpTo: .milliseconds(500))
            answer = (finished, ContinuousClock.now - started)
        }
        #expect(await until(within: .seconds(10)) { answer != nil }, "the push was still waiting 10 s into its 0.5 s")
        backend.openGate()
        await push.value
        #expect(answer?.finished == false, "a sync stuck in its fetch can't have finished")
        #expect((answer?.waited ?? .zero) >= .milliseconds(500), "waited \(String(describing: answer?.waited))")
        #expect(await until { !syncing(model) })
    }

    @Test("A notice for another library is let go of at once", .timeLimit(.minutes(1)))
    func anotherLibrarysNoticeIsReleased() async throws {
        let (model, backend, root) = try await listeningModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let (other, otherRoot) = try makeModel()
        defer { try? FileManager.default.removeItem(at: otherRoot) }
        let before = backend.fetchCount
        // Not held at all, here or anywhere (the other library doesn't listen): a hold taken and let go of as the
        // listener took it would pass a wait, not this (a second model's review, 2026-12-19).
        let delivery = GlassRemoteChangeReceiver.post(addressedTo: other)
        #expect(delivery.holds == 0, "another library's notice was held by \(delivery.holds)")
        // Behind it, one for this library: once that has synced, the other's has been taken and passed over.
        #expect(await GlassRemoteChangeReceiver.post(addressedTo: model).finish(within: .seconds(30)))
        #expect(backend.fetchCount == before + 1, "another library's notice synced this one too")
        withExtendedLifetime(other) {}
        withExtendedLifetime(model) {}
    }

    /// The layout's listener holds a push as the library's does. The tests ran the library's sync only, so the layout's
    /// release could have come before its sync and passed (a second model's review, 2026-12-19).
    @Test("A push waits for the layout's sync as well as the library's", .timeLimit(.minutes(1)))
    func pushWaitsForTheLayoutsSync() async throws {
        let (model, catalog, root) = try await listeningModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = GatedLayoutBackend()
        model.enableLayoutSync(layout)
        #expect(await until { layout.subscribed })
        let before = layout.fetchCount
        #expect(await until {
            NotificationCenter.default.post(name: GlassShellModel.remoteChangeNotification, object: model)
            return layout.fetchCount > before
        }, "the layout never started listening")
        #expect(await GlassRemoteChangeReceiver.post(addressedTo: model).finish(within: .seconds(30)),
                "the notices before this one were still syncing")
        // Both shut, and a notice for this library alone: held by its two listeners, and by nothing else.
        catalog.shutGate()
        defer { catalog.openGate() }
        layout.shutGate()
        defer { layout.openGate() }
        let catalogBefore = catalog.fetchCount
        let delivery = GlassRemoteChangeReceiver.post(addressedTo: model)
        #expect(delivery.holds == 2, "held by \(delivery.holds), not the library's listener and the layout's")
        #expect(await until { catalog.waitingCount > 0 && layout.waitingCount > 0 }, "a sync didn't start")
        // The library's sync finishes: the layout's hold is still on it, while the layout reads.
        catalog.openGate()
        #expect(await until { !syncing(model) }, "the library's sync never finished")
        #expect(catalog.fetchCount > catalogBefore)
        #expect(delivery.holds == 1, "the layout let go while still reading: held by \(delivery.holds)")
        layout.openGate()
        #expect(await delivery.finish(within: .seconds(30)), "the layout's sync never let go")
    }

    /// A library gone with its listener still waiting: the listener once stopped there and left its observer, which
    /// went on holding every push for good (the full suite, 2026-12-19: "held by 2 of 3", earlier tests' libraries).
    @Test("A library that's gone holds no push", .timeLimit(.minutes(1)))
    func aLibraryGoneHoldsNoPush() async throws {
        var (model, _, root): (GlassShellModel?, GatedBackend, URL) = try await listeningModel()
        defer { try? FileManager.default.removeItem(at: root) }
        weak var gone = model
        model = nil
        #expect(await until { gone == nil }, "the library was never let go")
        // Twice: the first is the one that finds the library gone.
        for round in 1...2 {
            let delivery = GlassRemoteChangeReceiver.post(addressedTo: nil)
            #expect(await delivery.finish(within: .seconds(5)), "push \(round) still held by \(delivery.holds)")
        }
    }

    /// Two pushes queued for the listener as its library goes: it lets both go though there is no library left to
    /// sync. A listener that stopped at the first left the second held for good.
    @Test("Pushes queued when their library goes are let go", .timeLimit(.minutes(1)))
    func pushesQueuedAsTheirLibraryGoesAreReleased() async throws {
        var (model, _, root): (GlassShellModel?, GatedBackend, URL) = try await listeningModel()
        defer { try? FileManager.default.removeItem(at: root) }
        weak var gone = model
        // On the main actor with nothing awaited between them: both are queued, then the library goes, before the
        // listener has had a turn.
        let first = GlassRemoteChangeReceiver.post(addressedTo: nil)
        let second = GlassRemoteChangeReceiver.post(addressedTo: nil)
        model = nil
        #expect(gone == nil, "something else kept the library")
        #expect(await first.finish(within: .seconds(5)), "the first was still held by \(first.holds)")
        #expect(await second.finish(within: .seconds(5)), "the second was still held by \(second.holds)")
    }

    @Test("A delivery is finished when every hold is released, and not before", .timeLimit(.minutes(1)))
    func deliveryCountsItsHolds() async {
        #expect(await GlassRemoteChangeDelivery().finish(within: .seconds(5)), "nothing held it")
        let delivery = GlassRemoteChangeDelivery()
        delivery.hold()
        delivery.hold()
        delivery.release()
        // Watched, as at a push's limit: one the limit doesn't end is let go by the releases below.
        var short: Bool?
        var passed: Bool?
        let early = Task { @MainActor in
            short = await delivery.finish(within: .milliseconds(100))
            passed = await delivery.finish(within: .zero)
        }
        #expect(await until(within: .seconds(10)) { passed != nil }, "a wait outlived its limit")
        #expect(short == false, "one hold is still on it")
        #expect(passed == false, "a limit already passed")
        let waiting = Task { await delivery.finish(within: .seconds(30)) }
        try? await Task.sleep(for: .milliseconds(50))
        delivery.release()
        #expect(await waiting.value, "the last release ends the wait")
        delivery.release()
        #expect(await delivery.finish(within: .seconds(5)), "a release too many changes nothing")
    }

    /// Two waits on one delivery: one ends at its limit, and the other still ends at the last release (a second
    /// model's review, 2026-12-19).
    @Test("Two waits on one delivery end each at its own time", .timeLimit(.minutes(1)))
    func twoWaitsEndEachAtItsOwnTime() async {
        let delivery = GlassRemoteChangeDelivery()
        delivery.hold()
        var short: Bool?
        var long: Bool?
        let shortWait = Task { @MainActor in short = await delivery.finish(within: .milliseconds(100)) }
        let longWait = Task { @MainActor in long = await delivery.finish(within: .seconds(30)) }
        #expect(await until(within: .seconds(10)) { short != nil }, "the short wait outlived its limit")
        #expect(short == false)
        #expect(long == nil, "the long wait ended with the short one")
        delivery.release()
        #expect(await until(within: .seconds(10)) { long != nil }, "the last release didn't end the long wait")
        #expect(long == true)
        _ = (await shortWait.value, await longWait.value)
    }

    /// Push is best-effort on every Apple platform. A device that cannot register must still be a
    /// working device — it simply reconciles at foreground instead.
    @Test("Failing to subscribe does not stop the library from syncing")
    func subscriptionFailureIsNotFatal() async throws {
        let (model, root) = try makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let backend = RecordingBackend()
        backend.subscribeError = Boom()
        model.enableCatalogSync(backend)
        #expect(await until { backend.subscribeAttempts > 0 }, "asked, and refused")
        #expect(!backend.subscribed)

        await model.synchronizeCatalog()
        #expect(backend.fetchCount >= 1, "sync is independent of whether push was available")
        #expect(model.catalogSyncStatusDescription.isEmpty == false)
    }
}
