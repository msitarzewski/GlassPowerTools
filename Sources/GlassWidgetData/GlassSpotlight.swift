//
//  GlassSpotlight.swift
//  Glass Power Tools — GlassWidgetData
//
//  Machines and workgroups in the system's search — Spotlight, and what Siri knows — on every
//  platform (D72, 2026-10-13). **Off until switched on** (Settings ▸ Privacy ▸ Show Machines in
//  Search; B-F48 planned it opt-in), because it puts machine names in the system's on-device index.
//  Names and the kinds of service only: no address, user or credential. Choosing one opens it in the
//  library (`GlassOpenMachineIntent`, `GlassOpenWorkgroupIntent`).
//

import AppIntents
import CoreSpotlight
import Foundation
import os

extension GlassMachineEntity: IndexedEntity {
    public var attributeSet: CSSearchableItemAttributeSet {
        let attributes = CSSearchableItemAttributeSet(contentType: .item)
        attributes.title = name
        let kinds = GlassWidgetSnapshot.ServiceKind.allCases.filter { kind in services.contains { $0.kind == kind } }
        attributes.contentDescription = kinds.map(\.title).joined(separator: ", ")
        attributes.keywords = ["machine", "server"] + kinds.map { $0.title.lowercased() }
        return attributes
    }
}

extension GlassWorkgroupEntity: IndexedEntity {
    public var attributeSet: CSSearchableItemAttributeSet {
        let attributes = CSSearchableItemAttributeSet(contentType: .item)
        attributes.title = name
        attributes.contentDescription = terminals == 1 ? "Workgroup · 1 terminal" : "Workgroup · \(terminals) terminals"
        attributes.keywords = ["workgroup", "terminal"]
        return attributes
    }
}

public enum GlassSpotlight {
    /// Settings ▸ Privacy ▸ Show Machines in Search. Off unless switched on.
    public static let settingKey = "com.glasspowertools.search.showsMachines"

    static let logger = Logger(subsystem: "sh.glas", category: "search")

    /// The app's own index (2026-12-10 audit). Apple: "use a named CSSearchableIndex type and not
    /// the default index. Use the default index only for prototyping and testing your code during
    /// development." Its files are unreadable while the device is locked (`.complete`), as the
    /// library's own are. A handle made when asked for — the index is its name — since a handle is
    /// not `Sendable` and so cannot be kept in a shared constant.
    public static var index: CSSearchableIndex {
        CSSearchableIndex(name: "com.glasspowertools.library", protectionClass: .complete)
    }

    /// Takes the machines and workgroups out of the default index, where builds up to 0.4.700 put
    /// them: once the app uses its own index, nothing else would ever remove them.
    public static func retireDefaultIndex() async {
        do {
            try await CSSearchableIndex.default().deleteAppEntities(ofType: GlassMachineEntity.self)
            try await CSSearchableIndex.default().deleteAppEntities(ofType: GlassWorkgroupEntity.self)
        } catch {
            logger.error("The default search index could not be cleared: \(String(describing: error), privacy: .public)")
        }
    }

    /// Which update is the newest. The library's changes and the setting each start one, and they
    /// overlap: on a freshly booted iOS 27.2 simulator Spotlight answered four updates at once, 20 to
    /// 44 s after they were made (2026-12-11). An older update that resumes late stops, so an "on"
    /// cannot put back what a newer "off" took out.
    private static let latest = OSAllocatedUnfairLock(initialState: 0)

    /// The index as the setting says: every machine and workgroup in `snapshot` when on — replacing
    /// whatever was there, so a removed machine leaves it — and nothing when off.
    public static func update(_ snapshot: GlassWidgetSnapshot?, enabled: Bool,
                              index: CSSearchableIndex = GlassSpotlight.index) async {
        let mine = latest.withLock { count -> Int in
            count += 1
            return count
        }
        do {
            logger.info("search index: updating, \(enabled ? "on" : "off", privacy: .public)")
            // One call, Spotlight's own, for the whole of the app's index, which holds only these.
            // Until 2026-12-11 this was App Intents' `deleteAppEntities(ofType:)`, once per type, each
            // awaited in turn. Right after a boot each answer can take tens of seconds, so the
            // second waited on the first: a run on a freshly booted simulator saw the setting
            // turned off and names still in Spotlight 30 s later.
            try await index.deleteAllSearchableItems()
            logger.info("search index: cleared")
            guard enabled, let snapshot, latest.withLock({ $0 }) == mine else { return }
            let machines = snapshot.machines.map(GlassMachineEntity.init)
            let workgroups = snapshot.workgroups.map(GlassWorkgroupEntity.init)
            if !machines.isEmpty { try await index.indexAppEntities(machines) }
            if !workgroups.isEmpty { try await index.indexAppEntities(workgroups) }
            logger.info("search index: \(machines.count, privacy: .public) machines, \(workgroups.count, privacy: .public) workgroups")
        } catch {
            logger.error("The search index could not be updated: \(String(describing: error), privacy: .public)")
        }
    }
}
