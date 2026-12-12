//
//  GlassAppEntities.swift
//  Glass Power Tools — GlassWidgetData
//
//  The library's machines, services and workgroups as the system sees them — Siri, Shortcuts,
//  Spotlight, widgets — so an intent can name one ("Open a terminal on alpha") on every platform
//  (D72, 2026-10-13: "App intents, all of the modern stuff").
//
//  Read from the snapshot the app writes for the widgets (`GlassWidgetSnapshot`), which is metadata
//  only and is in the App Group for the app and its extensions alike: the same answer in the app,
//  a widget or an extension, and nothing here that a lock screen should not show.
//

import AppIntents
import Foundation

/// Where entity queries read the library. Tests replace it.
enum GlassEntitySource {
    nonisolated(unsafe) static var snapshot: @Sendable () -> GlassWidgetSnapshot? = { GlassWidgetStore.read() }

    static var machines: [GlassWidgetSnapshot.Machine] {
        snapshot()?.machines(limit: .max) ?? []
    }

    /// Whether the queries offer the library's names before anyone names one: Settings ▸ Privacy ▸
    /// Show Machines in Search. A query's suggestions are what Siri's phrases are made from
    /// (`updateAppShortcutParameters()`), and Apple says it may extract those phrases' values,
    /// anonymized, to train its models, so with the setting off — the default — there are none.
    /// Siri then asks which one, and a name said or typed is still found (`entities(matching:)`).
    static var offersNames: Bool {
        snapshot()?.showsNamesInSearch == true
    }

    /// Names that contain every word typed, as the library's search matches them.
    static func matches(_ name: String, _ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        return words.allSatisfy { name.localizedStandardContains($0) }
    }
}

// MARK: - Machines

/// A machine in the library: a host and its services.
public struct GlassMachineEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Machine"
    public static let defaultQuery = GlassMachineQuery()

    public let id: UUID
    public let name: String
    public let services: [GlassWidgetSnapshot.Service]

    public init(id: UUID, name: String, services: [GlassWidgetSnapshot.Service]) {
        self.id = id
        self.name = name
        self.services = services
    }

    init(_ machine: GlassWidgetSnapshot.Machine) {
        self.init(id: machine.id, name: machine.name, services: machine.services)
    }

    public var displayRepresentation: DisplayRepresentation {
        let kinds = GlassWidgetSnapshot.ServiceKind.allCases.filter { kind in services.contains { $0.kind == kind } }
        return DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(kinds.map(\.title).joined(separator: ", "))",
            image: .init(systemName: "server.rack"))
    }

    /// The machine's first service of `kind`, as the library's row orders them.
    public func service(_ kind: GlassWidgetSnapshot.ServiceKind) -> GlassWidgetSnapshot.Service? {
        services.first { $0.kind == kind }
    }
}

public struct GlassMachineQuery: EntityStringQuery {
    public init() {}

    public func entities(for identifiers: [UUID]) async throws -> [GlassMachineEntity] {
        let machines = GlassEntitySource.machines
        return identifiers.compactMap { id in machines.first { $0.id == id }.map(GlassMachineEntity.init) }
    }

    public func entities(matching string: String) async throws -> [GlassMachineEntity] {
        GlassEntitySource.machines.filter { GlassEntitySource.matches($0.name, string) }.map(GlassMachineEntity.init)
    }

    /// Favourites first, then by last use — the widget's order. None unless the setting offers names.
    public func suggestedEntities() async throws -> [GlassMachineEntity] {
        guard GlassEntitySource.offersNames else { return [] }
        return GlassEntitySource.machines.map(GlassMachineEntity.init)
    }
}

/// Every machine, whatever the setting: the list a widget's or a control's settings choose from,
/// on this device, by the person setting it up. Never a parameter Siri's phrases are made from.
public struct GlassMachineOptions: DynamicOptionsProvider {
    public init() {}

    public func results() async throws -> [GlassMachineEntity] {
        GlassEntitySource.machines.map(GlassMachineEntity.init)
    }
}

// MARK: - Services

/// One of a machine's services: its terminal, a database, its desktop.
public struct GlassServiceEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Service"
    public static let defaultQuery = GlassServiceQuery()

    /// The service's endpoint id, which Connect opens.
    public let id: UUID
    public let name: String
    public let kind: GlassWidgetSnapshot.ServiceKind
    public let machineID: UUID
    public let machineName: String

    public init(id: UUID, name: String, kind: GlassWidgetSnapshot.ServiceKind, machineID: UUID, machineName: String) {
        self.id = id
        self.name = name
        self.kind = kind
        self.machineID = machineID
        self.machineName = machineName
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(kind.title) on \(machineName)",
            image: .init(systemName: kind.symbolName))
    }

    static func all() -> [GlassServiceEntity] {
        GlassEntitySource.machines.flatMap { machine in
            machine.services.map {
                GlassServiceEntity(id: $0.id, name: $0.name, kind: $0.kind, machineID: machine.id, machineName: machine.name)
            }
        }
    }
}

public struct GlassServiceQuery: EntityStringQuery {
    public init() {}

    public func entities(for identifiers: [UUID]) async throws -> [GlassServiceEntity] {
        let services = GlassServiceEntity.all()
        return identifiers.compactMap { id in services.first { $0.id == id } }
    }

    /// A service by its own name or its machine's: "orders", "alpha", "alpha database".
    public func entities(matching string: String) async throws -> [GlassServiceEntity] {
        GlassServiceEntity.all().filter {
            GlassEntitySource.matches("\($0.name) \($0.machineName) \($0.kind.title)", string)
        }
    }

    public func suggestedEntities() async throws -> [GlassServiceEntity] {
        guard GlassEntitySource.offersNames else { return [] }
        return GlassServiceEntity.all()
    }
}

// MARK: - Workgroups

/// A saved workgroup: terminals that open together.
public struct GlassWorkgroupEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Workgroup"
    public static let defaultQuery = GlassWorkgroupQuery()

    public let id: UUID
    public let name: String
    public let terminals: Int

    public init(id: UUID, name: String, terminals: Int) {
        self.id = id
        self.name = name
        self.terminals = terminals
    }

    init(_ workgroup: GlassWidgetSnapshot.Workgroup) {
        self.init(id: workgroup.id, name: workgroup.name, terminals: workgroup.terminals)
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(terminals == 1 ? "1 terminal" : "\(terminals) terminals")",
            image: .init(systemName: "rectangle.3.group"))
    }
}

public struct GlassWorkgroupQuery: EntityStringQuery {
    public init() {}

    private var workgroups: [GlassWidgetSnapshot.Workgroup] {
        (GlassEntitySource.snapshot()?.workgroups ?? [])
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func entities(for identifiers: [UUID]) async throws -> [GlassWorkgroupEntity] {
        let all = workgroups
        return identifiers.compactMap { id in all.first { $0.id == id }.map(GlassWorkgroupEntity.init) }
    }

    public func entities(matching string: String) async throws -> [GlassWorkgroupEntity] {
        workgroups.filter { GlassEntitySource.matches($0.name, string) }.map(GlassWorkgroupEntity.init)
    }

    public func suggestedEntities() async throws -> [GlassWorkgroupEntity] {
        guard GlassEntitySource.offersNames else { return [] }
        return workgroups.map(GlassWorkgroupEntity.init)
    }
}

// MARK: - Saved queries

/// A database's saved query (D72): Siri and Shortcuts open it in a new SQL tab on its database. It is
/// never run from here — a query can change data, and that is decided at the keyboard.
public struct GlassSavedQueryEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Saved Query"
    public static let defaultQuery = GlassSavedQueryQuery()

    public let id: UUID
    public let name: String
    public let database: String

    public init(id: UUID, name: String, database: String) {
        self.id = id
        self.name = name
        self.database = database
    }

    init(_ query: GlassWidgetSnapshot.SavedQuery) {
        self.init(id: query.id, name: query.name, database: query.database)
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(database)",
                              image: .init(systemName: "doc.text.magnifyingglass"))
    }
}

public struct GlassSavedQueryQuery: EntityStringQuery {
    public init() {}

    private var queries: [GlassWidgetSnapshot.SavedQuery] {
        (GlassEntitySource.snapshot()?.savedQueries ?? [])
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func entities(for identifiers: [UUID]) async throws -> [GlassSavedQueryEntity] {
        let all = queries
        return identifiers.compactMap { id in all.first { $0.id == id }.map(GlassSavedQueryEntity.init) }
    }

    public func entities(matching string: String) async throws -> [GlassSavedQueryEntity] {
        queries.filter { GlassEntitySource.matches($0.name, string) }.map(GlassSavedQueryEntity.init)
    }

    public func suggestedEntities() async throws -> [GlassSavedQueryEntity] {
        guard GlassEntitySource.offersNames else { return [] }
        return queries.map(GlassSavedQueryEntity.init)
    }
}
