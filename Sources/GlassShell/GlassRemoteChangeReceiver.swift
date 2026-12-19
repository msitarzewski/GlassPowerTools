//
//  GlassRemoteChangeReceiver.swift
//  Glass Power Tools — GlassShell
//
//  The receiving half of D19's live sync. `GlassCloudKitCatalogBackend.subscribeToChanges` asks
//  CloudKit to send a silent push when the library changes on another device; this is what turns
//  that push into a sync.
//
//  It is deliberately two small functions rather than a delegate of its own. Each platform already
//  has exactly one application delegate, and taking a second one is not possible — so the app's
//  delegate calls these, and the layering stays honest: the shell never imports the terminal's.
//

import Foundation
import os

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Registration and delivery for the silent pushes that carry "the library changed elsewhere".
public enum GlassRemoteChangeReceiver {

    /// Asks the system for a push token. Silent pushes need no user permission and show nothing,
    /// so there is no prompt and nothing to decline.
    ///
    /// Failure here is not an error worth surfacing: a device with no push token still syncs on
    /// foreground, which is the fallback the whole design assumes.
    @MainActor
    public static func register() {
        #if canImport(UIKit)
        UIApplication.shared.registerForRemoteNotifications()
        #elseif canImport(AppKit)
        NSApplication.shared.registerForRemoteNotifications()
        #endif
    }

    /// Called by the Mac's app delegate when a silent push arrives. Posts the notification the shell
    /// model is listening for, and returns: a Mac doesn't suspend an app the moment it answers.
    ///
    /// Every CloudKit push in this container means the same thing — something in the host zone
    /// changed — so the payload is not inspected. The sync that follows fetches by change token
    /// and finds out what actually moved.
    public static func handleRemoteNotification(_ userInfo: [AnyHashable: Any]) {
        Logger.remoteChange.debug("Silent push received; reconciling the library")
        NotificationCenter.default.post(name: GlassShellModel.remoteChangeNotification, object: nil)
    }

    /// How long an iPhone's, an iPad's or a Vision Pro's push waits for its syncs: inside the 30 seconds the system
    /// gives a silent push before it suspends the app, with room to answer.
    public static let pushWaitLimit: Duration = .seconds(25)

    /// Called by the app delegate on iPhone, iPad and Vision Pro when a silent push arrives: posts the notification,
    /// then waits until every library and layout that took it has synced, for up to `limit`. True if they all
    /// finished.
    ///
    /// **Why it waits** (the owner, 2026-12-19: "yes, make it wait for the sync"). It answered at once, and the system
    /// suspended the app while the sync it had just started was reading the library: on the Duo that was also while
    /// the library's lock was held, and the app was ended for it (0xdead10cc, 2026-12-14 to 12-18; 0.4.709 keeps the
    /// app awake for the lock itself). The system gives a push 30 seconds; a sync is a fetch, a read and perhaps a
    /// save, so it now finishes inside them instead of at the app's next launch.
    @MainActor @discardableResult
    public static func handleRemoteNotification(_ userInfo: [AnyHashable: Any],
                                                waitingUpTo limit: Duration) async -> Bool {
        // The limit counts from the push's arrival here, before anything else runs.
        let started = ContinuousClock.now
        let delivery = post(addressedTo: nil)
        let finished = await delivery.finish(by: started.advanced(by: limit))
        let waited = ContinuousClock.now - started
        if finished {
            Logger.remoteChange.info("Silent push: the syncs it started finished in \(waited, privacy: .public)")
        } else {
            Logger.remoteChange.notice("Silent push: the syncs it started were still running after \(waited, privacy: .public); the next launch finishes them")
        }
        return finished
    }

    /// Posts a change notice carrying a delivery for the listeners to hold, addressed to one library (`owner`) or to
    /// every one (nil).
    static func post(addressedTo owner: AnyObject?) -> GlassRemoteChangeDelivery {
        let delivery = GlassRemoteChangeDelivery()
        NotificationCenter.default.post(name: GlassShellModel.remoteChangeNotification, object: owner,
                                        userInfo: [GlassRemoteChangeDelivery.key: delivery])
        return delivery
    }

    /// One change notice as a listener takes it: the library it is addressed to (nil, every one) and the push's
    /// delivery, if a push posted it.
    struct Notice: Sendable {
        let addressee: ObjectIdentifier?
        let delivery: GlassRemoteChangeDelivery?

        func isAddressed(to owner: AnyObject) -> Bool { addressee == nil || addressee == ObjectIdentifier(owner) }
    }

    /// The change notices in the order posted, for one listener of `owner`'s. **Each push's delivery is held inside
    /// `post`**, by a synchronous observer: a listener that took its notices from
    /// `NotificationCenter.notifications(named:)` would take them a moment later, and a push that looked in between
    /// would find nobody holding it and answer at once. Held only for a notice the listener acts on (its library's or
    /// every library's); the listener releases each one when it is done with it.
    ///
    /// **Once `owner` is gone the stream ends**, at the next notice, and nothing is held for it. The observer keeps
    /// the stream alive, so a listener that stopped when its library went left an observer that held every later
    /// push for good (the full suite, 2026-12-19: a test's notice "held by 2 of 3", the two being earlier tests'
    /// libraries). The listener goes on releasing what is queued until the stream ends.
    static func notices(for owner: AnyObject) -> AsyncStream<Notice> {
        let ownerID = ObjectIdentifier(owner)
        let weakOwner = WeakOwner(owner)
        return AsyncStream { continuation in
            let observer = NotificationCenter.default.addObserver(
                forName: GlassShellModel.remoteChangeNotification, object: nil, queue: nil
            ) { notification in
                guard weakOwner.value != nil else { continuation.finish(); return }
                let addressee = notification.object.map { ObjectIdentifier($0 as AnyObject) }
                let actsOnIt = addressee == nil || addressee == ownerID
                let delivery = actsOnIt
                    ? notification.userInfo?[GlassRemoteChangeDelivery.key] as? GlassRemoteChangeDelivery : nil
                delivery?.hold()
                if case .terminated = continuation.yield(Notice(addressee: addressee, delivery: delivery)) {
                    delivery?.release()
                }
            }
            let registration = ObserverRegistration(observer)
            continuation.onTermination = { _ in NotificationCenter.default.removeObserver(registration.observer) }
        }
    }

    /// Registration failed — logged, never surfaced. The app is fully usable without push; it
    /// simply reconciles at foreground instead of the moment a change lands.
    public static func registrationFailed(_ error: any Error) {
        Logger.remoteChange.notice("Push registration unavailable, falling back to sync on foreground: \(error.localizedDescription, privacy: .public)")
    }
}

/// One push's work: each listener that takes the push's notice holds it until it has synced, and the push waits for
/// every hold to be released (`GlassRemoteChangeReceiver.handleRemoteNotification(_:waitingUpTo:)`).
public final class GlassRemoteChangeDelivery: Sendable {
    static let key = "com.glasspowertools.catalog.remoteChange.delivery"

    private struct State {
        var held = 0
        var waiters: [UUID: CheckedContinuation<Bool, Never>] = [:]
        /// Each wait's limit, started once it is waiting, and stopped when the wait ends first.
        var timers: [UUID: Task<Void, Never>] = [:]
    }
    private let state = OSAllocatedUnfairLock(initialState: State())

    init() {}

    /// How many listeners still hold this: for a test's message when a wait runs out.
    var holds: Int { state.withLock { $0.held } }

    func hold() {
        state.withLock { $0.held += 1 }
    }

    func release() {
        let (waiters, timers) = state.withLock { state -> ([CheckedContinuation<Bool, Never>], [Task<Void, Never>]) in
            guard state.held > 0 else { return ([], []) }
            state.held -= 1
            guard state.held == 0 else { return ([], []) }
            defer { state.waiters = [:]; state.timers = [:] }
            return (Array(state.waiters.values), Array(state.timers.values))
        }
        for timer in timers { timer.cancel() }
        for waiter in waiters { waiter.resume(returning: true) }
    }

    /// Until nothing holds this, true; or false once `limit` has passed with something still holding it.
    func finish(within limit: Duration) async -> Bool {
        await finish(by: .now.advanced(by: limit))
    }

    /// Until nothing holds this, true; or false at `deadline` with something still holding it. A deadline, not a
    /// length: the timer's task can start late on a busy main actor, and a length counted from then would run past
    /// the 30 seconds a push is given (a second model's review, 2026-12-19). A deadline already passed ends the wait
    /// as soon as the timer runs. The answer says which came first, the last release or the timer: a release just
    /// after the deadline, before the timer has run, still answers true. The syncs have ended either way, and the push
    /// only logs it.
    func finish(by deadline: ContinuousClock.Instant) async -> Bool {
        let id = UUID()
        return await withCheckedContinuation { continuation in
            let finished = state.withLock { state -> Bool in
                if state.held == 0 { return true }
                state.waiters[id] = continuation
                return false
            }
            if finished { continuation.resume(returning: true); return }
            let timer = Task { [self] in
                try? await Task.sleep(until: deadline, clock: .continuous)
                guard !Task.isCancelled else { return }
                expire(id)
            }
            // Kept to be stopped by the last release, unless that came first.
            let kept = state.withLock { state -> Bool in
                guard state.waiters[id] != nil else { return false }
                state.timers[id] = timer
                return true
            }
            if !kept { timer.cancel() }
        }
    }

    private func expire(_ id: UUID) {
        let waiter = state.withLock { state -> CheckedContinuation<Bool, Never>? in
            state.timers[id] = nil
            return state.waiters.removeValue(forKey: id)
        }
        waiter?.resume(returning: false)
    }
}

/// An observer's token, to remove it when the stream it feeds ends.
private final class ObserverRegistration: @unchecked Sendable {
    let observer: any NSObjectProtocol
    init(_ observer: any NSObjectProtocol) { self.observer = observer }
}

/// The library a stream of notices is for, without keeping it: a weak reference reads safely from any thread.
private final class WeakOwner: @unchecked Sendable {
    weak var value: AnyObject?
    init(_ value: AnyObject) { self.value = value }
}

private extension Logger {
    static let remoteChange = Logger(subsystem: "com.glasspowertools", category: "remote-change")
}
