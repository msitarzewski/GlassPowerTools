//
//  GlassCatalogSuspensionGuard.swift
//  Glass Power Tools — GlassShell
//
//  UIKit's background time for the host library's lock, so iOS and visionOS never suspend the app
//  while it holds it (`HostCatalogSuspensionGuard`, which says why: 0xdead10cc crashes on the Duo,
//  2026-12-14 to 12-18). macOS suspends nothing and has no such guard.
//

#if canImport(UIKit)
import UIKit
import os
import GlassHostCatalog

extension HostCatalogSuspensionGuard {
    /// A background task from the moment before the store takes its lock until the moment after
    /// it lets go (`GlassCatalogBackgroundTime`).
    static let application = HostCatalogSuspensionGuard(begin: GlassCatalogBackgroundTime.begin)
}

/// One hold of background time for the library's lock.
///
/// **The application is looked up each time, on the main thread.** The shell's model makes its
/// stores in the SwiftUI app's `init`, before UIKit has made the application: one captured then was
/// nil, every request went to nil and came back 0, which is `.invalid`, and the library could not be
/// read at all (the iPhone simulator, 2026-12-19, before this went anywhere). Giving the time back
/// needs no hop: `endBackgroundTask` may be called from any thread.
private enum GlassCatalogBackgroundTime {

    /// Where one hold stands.
    enum Hold: Sendable {
        case starting
        case held(UIApplication, UIBackgroundTaskIdentifier)
        case over
    }

    /// What the main thread answered.
    struct Started: Sendable {
        let application: UIApplication
        let identifier: UIBackgroundTaskIdentifier
        let inBackground: Bool
    }

    /// Going ahead in front without time held.
    private static let nothingToGiveBack: @Sendable () -> Void = {}

    static func begin(_ reason: String) async -> (@Sendable () -> Void)? {
        let hold = OSAllocatedUnfairLock<Hold>(initialState: .starting)
        // Gives the time back once, whichever asks first: the store as it unlocks, or the system as
        // the time runs out. A second end of one task is an error in the system log.
        let giveBack: @Sendable () -> Void = { end(hold) }
        let started = await start(reason, expiration: giveBack)
        // In front the app is not suspended, so it goes ahead without; in the background, no time
        // means it may be put away at any moment, so it takes no lock.
        let goAhead: (@Sendable () -> Void)? = started.inBackground ? nil : nothingToGiveBack
        guard started.identifier != .invalid else {
            Logger.catalogSuspension.notice("No background time for the host library (in the background: \(started.inBackground, privacy: .public))")
            return goAhead
        }
        let kept: Bool = hold.withLock { state in
            // The time ran out before this line was reached: nothing to hold it with.
            guard case .starting = state else { return false }
            state = .held(started.application, started.identifier)
            return true
        }
        guard kept else {
            started.application.endBackgroundTask(started.identifier)
            return goAhead
        }
        return giveBack
    }

    @MainActor
    private static func start(_ reason: String, expiration: @escaping @Sendable () -> Void) -> Started {
        let application = UIApplication.shared
        let identifier = application.beginBackgroundTask(withName: reason, expirationHandler: expiration)
        return Started(application: application, identifier: identifier,
                       inBackground: application.applicationState == .background)
    }

    private static func end(_ hold: OSAllocatedUnfairLock<Hold>) {
        let held: Hold = hold.withLock { state in
            let was = state
            state = .over
            return was
        }
        if case .held(let application, let identifier) = held {
            application.endBackgroundTask(identifier)
        }
    }
}

private extension Logger {
    static let catalogSuspension = Logger(subsystem: "com.glasspowertools", category: "catalog-suspension")
}
#endif
