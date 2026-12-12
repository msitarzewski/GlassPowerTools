import AppIntents
import Foundation
import Testing
@testable import GlassWidgetData

/// The library as Siri, Shortcuts and Spotlight see it, and what each intent asks the app for
/// (D72, 2026-10-13). Serialized: the entity source and the request queue are the process's own.
@Suite("Entities and intents", .serialized)
@MainActor
struct GlassAppIntentsTests {
    private let alpha = UUID(), bravo = UUID(), alphaTerminal = UUID(), alphaOrders = UUID(), bravoDesktop = UUID()
    private let deploy = UUID(), lateOrders = UUID(), signups = UUID()

    private func library(namesInSearch: Bool) -> GlassWidgetSnapshot {
        GlassWidgetSnapshot(
            machines: [
                .init(id: alpha, name: "alpha", services: [
                    .init(id: alphaTerminal, kind: .terminal, name: "Terminal"),
                    .init(id: alphaOrders, kind: .database, name: "Orders"),
                ]),
                // The favourite sorts after alpha by name, so "favourites first" is something to see.
                .init(id: bravo, name: "bravo web", isFavorite: true, services: [.init(id: bravoDesktop, kind: .desktop, name: "Desktop")]),
            ],
            workgroups: [.init(id: deploy, name: "Deploy", terminals: 3)],
            savedQueries: [.init(id: signups, name: "Signups this week", database: "Orders"),
                           .init(id: lateOrders, name: "Late orders", database: "Orders")],
            showsNamesInSearch: namesInSearch)
    }

    /// Runs `body` with the library above — Show Machines in Search on unless said — catching what
    /// the intents ask for.
    private func withLibrary(namesInSearch: Bool = true, _ body: () async throws -> Void) async rethrows -> [GlassWidgetRequest] {
        let snapshot = library(namesInSearch: namesInSearch)
        let saved = GlassEntitySource.snapshot
        GlassEntitySource.snapshot = { snapshot }
        defer { GlassEntitySource.snapshot = saved }
        var asked: [GlassWidgetRequest] = []
        GlassWidgetRequests.shared.handle { asked.append($0) }
        try await body()
        return asked
    }

    @Test("machines are found by id, by any of the words typed, and suggested favourites first")
    func machineQueries() async throws {
        _ = try await withLibrary {
            let query = GlassMachineQuery()
            let byID = try await query.entities(for: [bravo, UUID()])
            let byWords = try await query.entities(matching: "web bravo")
            let none = try await query.entities(matching: "charlie")
            let suggested = try await query.suggestedEntities()
            #expect(byID.map(\.name) == ["bravo web"])
            #expect(byWords.map(\.id) == [bravo])
            #expect(none.isEmpty)
            #expect(suggested.map(\.name) == ["bravo web", "alpha"], "the favourite first, though alpha sorts before it")
        }
    }

    /// Siri's phrases are made from the queries' suggestions, and Apple may use their values to
    /// train its models (2026-12-10 audit): with Show Machines in Search off, nothing is offered
    /// ahead of time, but a name said or typed is still found, and a widget's settings still list
    /// every machine.
    @Test("with Show Machines in Search off, no names are suggested, but every name is still found")
    func namesFollowTheSetting() async throws {
        _ = try await withLibrary(namesInSearch: false) {
            let suggested = try await (GlassMachineQuery().suggestedEntities().count,
                                       GlassServiceQuery().suggestedEntities().count,
                                       GlassWorkgroupQuery().suggestedEntities().count,
                                       GlassSavedQueryQuery().suggestedEntities().count)
            #expect(suggested == (0, 0, 0, 0), "no machine, service, workgroup or query offered")

            let machine = try await GlassMachineQuery().entities(matching: "bravo")
            let byID = try await GlassMachineQuery().entities(for: [alpha])
            let service = try await GlassServiceQuery().entities(matching: "orders")
            let workgroup = try await GlassWorkgroupQuery().entities(matching: "deploy")
            let query = try await GlassSavedQueryQuery().entities(matching: "late")
            #expect(machine.map(\.id) == [bravo] && byID.map(\.name) == ["alpha"])
            #expect(service.map(\.id) == [alphaOrders])
            #expect(workgroup.map(\.id) == [deploy] && query.map(\.id) == [lateOrders])

            let options = try await GlassMachineOptions().results()
            #expect(options.map(\.name) == ["bravo web", "alpha"], "a widget's or a control's settings list every machine")
        }
        let before = #"{"schema":1,"writtenAt":"2026-10-12T10:00:00Z","machines":[],"active":[],"workgroups":[],"savedQueries":[]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(GlassWidgetSnapshot.self, from: Data(before.utf8)).showsNamesInSearch == false,
                "a snapshot written before the setting was carried reads as off")
    }

    @Test("a service is found by its own name, its machine's or its kind")
    func serviceQueries() async throws {
        _ = try await withLibrary {
            let query = GlassServiceQuery()
            let byName = try await query.entities(matching: "orders")
            let byMachineAndKind = try await query.entities(matching: "alpha database")
            let byKind = try await query.entities(matching: "desktop")
            let suggested = try await query.suggestedEntities()
            #expect(byName.map(\.id) == [alphaOrders])
            #expect(byMachineAndKind.map(\.id) == [alphaOrders])
            #expect(byKind.map(\.machineName) == ["bravo web"])
            #expect(suggested.count == 3)
        }
    }

    @Test("workgroups come from the snapshot; one written before them reads as none")
    func workgroups() async throws {
        _ = try await withLibrary {
            let found = try await GlassWorkgroupQuery().entities(matching: "dep")
            #expect(found.map(\.id) == [deploy])
        }
        let before = #"{"schema":1,"writtenAt":"2026-10-12T10:00:00Z","machines":[],"active":[]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(GlassWidgetSnapshot.self, from: Data(before.utf8)).workgroups.isEmpty)
    }

    @Test("saved queries come from the snapshot by name, with their database; one written before them reads as none")
    func savedQueries() async throws {
        _ = try await withLibrary {
            let query = GlassSavedQueryQuery()
            let byName = try await query.entities(matching: "late")
            let byID = try await query.entities(for: [signups, UUID()])
            let suggested = try await query.suggestedEntities()
            #expect(byName.map(\.id) == [lateOrders])
            #expect(byID.map(\.database) == ["Orders"])
            #expect(suggested.map(\.name) == ["Late orders", "Signups this week"])
        }
        let before = #"{"schema":1,"writtenAt":"2026-10-12T10:00:00Z","machines":[],"active":[],"workgroups":[]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(GlassWidgetSnapshot.self, from: Data(before.utf8)).savedQueries.isEmpty)
    }

    @Test("Open Saved Query asks for the query it names")
    func openSavedQuery() async throws {
        let asked = try await withLibrary {
            let late = try #require(try await GlassSavedQueryQuery().entities(for: [lateOrders]).first)
            _ = try await GlassOpenSavedQueryIntent(target: late).perform()
        }
        #expect(asked == [.openSavedQuery(lateOrders)])
    }

    @Test("Open Terminal and Open Desktop open the machine's service of that kind, or say it has none")
    func openByKind() async throws {
        let machines = try await GlassMachineQuery.entities(in: library(namesInSearch: true))
        let asked = try await withLibrary {
            _ = try await GlassOpenTerminalIntent(machine: machines[alpha]!).perform()
            _ = try await GlassOpenDesktopIntent(machine: machines[bravo]!).perform()
            await #expect(throws: GlassIntentError.self) {
                _ = try await GlassOpenDesktopIntent(machine: machines[alpha]!).perform()
            }
        }
        #expect(asked == [.connect(machine: alpha, service: alphaTerminal), .connect(machine: bravo, service: bravoDesktop)])
    }

    @Test("a service, a machine, a workgroup and files each ask for what they name")
    func eachAsks() async throws {
        let machines = try await GlassMachineQuery.entities(in: library(namesInSearch: true))
        let file = URL(fileURLWithPath: "/tmp/notes.md")
        let asked = try await withLibrary {
            let orders = try #require(try await GlassServiceQuery().entities(for: [alphaOrders]).first)
            _ = try await GlassOpenServiceIntent(service: orders).perform()
            _ = try await GlassOpenMachineIntent(target: machines[bravo]!).perform()
            _ = try await GlassOpenWorkgroupIntent(target: GlassWorkgroupEntity(id: deploy, name: "Deploy", terminals: 3)).perform()
            let open = GlassOpenInEditorIntent()
            open.files = [IntentFile(fileURL: file, filename: "notes.md")]
            _ = try await open.perform()
        }
        #expect(asked == [.connect(machine: alpha, service: alphaOrders), .showMachine(bravo), .openWorkgroup(deploy),
                          .openInEditor([file])])
    }

    @Test("the Open Terminal control opens its machine's terminal, or the library when none is chosen")
    func control() async throws {
        let machines = try await GlassMachineQuery.entities(in: library(namesInSearch: true))
        let asked = try await withLibrary {
            _ = try await GlassOpenTerminalControlIntent(machine: machines[alpha]!).perform()
            _ = try await GlassOpenTerminalControlIntent(machine: nil).perform()
        }
        #expect(asked == [.connect(machine: alpha, service: alphaTerminal), .showActive])
    }

    #if os(macOS)
    @Test("New Terminal Window asks for a terminal in the folder given, or none")
    func newTerminal() async throws {
        let folder = URL(fileURLWithPath: "/tmp", isDirectory: true)
        let asked = try await withLibrary {
            let inFolder = GlassNewTerminalIntent()
            inFolder.folder = IntentFile(fileURL: folder, filename: "tmp")
            _ = try await inFolder.perform()
            _ = try await GlassNewTerminalIntent().perform()
        }
        #expect(asked == [.newLocalTerminal(folder: folder), .newLocalTerminal(folder: nil)])
    }
    #endif
}

private extension GlassMachineQuery {
    /// The library's machines as entities, by id.
    @MainActor
    static func entities(in snapshot: GlassWidgetSnapshot) async throws -> [UUID: GlassMachineEntity] {
        Dictionary(uniqueKeysWithValues: snapshot.machines.map { ($0.id, GlassMachineEntity($0)) })
    }
}

/// Send Files to a Machine (D72).
@Suite("Sending files", .serialized)
@MainActor
struct GlassSendFilesIntentTests {
    @Test("a file with no path of its own is written to a staging folder; one on disk is used as it is")
    func localCopies() throws {
        let onDisk = FileManager.default.temporaryDirectory.appendingPathComponent("glass-\(UUID().uuidString).txt")
        try Data("on disk".utf8).write(to: onDisk)
        defer { try? FileManager.default.removeItem(at: onDisk) }
        let carried = IntentFile(data: Data("carried".utf8), filename: "carried.txt")

        let copies = try GlassSendFilesIntent.localCopies(of: [IntentFile(fileURL: onDisk, filename: "x"), carried])
        defer { if let staging = copies.staging { try? FileManager.default.removeItem(at: staging) } }
        #expect(copies.urls.first == onDisk)
        #expect(copies.urls.last?.lastPathComponent == "carried.txt")
        #expect(try String(contentsOf: copies.urls[1], encoding: .utf8) == "carried")
        #expect(copies.staging != nil)
        #expect(throws: GlassIntentError.self) { _ = try GlassSendFilesIntent.localCopies(of: []) }
    }

    @Test("it sends through the app's service and says what it said; a machine with no terminal is refused")
    func perform() async throws {
        let alpha = GlassMachineEntity(id: UUID(), name: "alpha", services: [.init(id: UUID(), kind: .terminal, name: "Terminal")])
        let bravo = GlassMachineEntity(id: UUID(), name: "bravo", services: [.init(id: UUID(), kind: .desktop, name: "Desktop")])
        let saved = GlassAppServices.shared.sendFiles
        defer { GlassAppServices.shared.sendFiles = saved }
        var asked: [(Int, UUID, String?)] = []
        GlassAppServices.shared.sendFiles = { files, machine, folder in
            asked.append((files.count, machine, folder))
            return "Sent 1 file."
        }
        let intent = GlassSendFilesIntent()
        intent.files = [IntentFile(data: Data("x".utf8), filename: "x.txt")]
        intent.machine = alpha
        intent.folder = "Uploads"
        _ = try await intent.perform()
        #expect(asked.count == 1 && asked[0].0 == 1 && asked[0].1 == alpha.id && asked[0].2 == "Uploads")

        intent.machine = bravo
        await #expect(throws: GlassIntentError.self) { _ = try await intent.perform() }
        #expect(asked.count == 1)
    }
}

/// What the system's search is given (D72): names and kinds of service, nothing else.
@Suite("Search")
struct GlassSpotlightTests {
    @Test("a machine is indexed by its name and its services' kinds; a workgroup by its name")
    func attributes() {
        let machine = GlassMachineEntity(id: UUID(), name: "alpha", services: [
            .init(id: UUID(), kind: .database, name: "Orders"), .init(id: UUID(), kind: .terminal, name: "Terminal"),
        ])
        let attributes = machine.attributeSet
        #expect(attributes.title == "alpha")
        #expect(attributes.contentDescription == "Terminal, Database")
        #expect(attributes.keywords?.contains("database") == true)
        #expect(attributes.contentURL == nil && attributes.url == nil, "no address of any kind")

        let workgroup = GlassWorkgroupEntity(id: UUID(), name: "Deploy", terminals: 3).attributeSet
        #expect(workgroup.title == "Deploy" && workgroup.contentDescription == "Workgroup · 3 terminals")
    }
}

/// "What's open in Glass Power Tools?" (D72).
@Suite("What's Open")
struct GlassWhatsOpenTests {
    @Test("one sentence: how much is open and running, and where")
    func sentence() {
        #expect(GlassWhatsOpenIntent.sentence(for: nil).hasPrefix("Open Glass Power Tools once"))
        #expect(GlassWhatsOpenIntent.sentence(for: GlassWidgetSnapshot()) == "Nothing is open or running.")
        let one = GlassWidgetSnapshot(active: [.init(machineID: UUID(), name: "alpha", open: 2, running: 0, kinds: [.terminal])])
        #expect(GlassWhatsOpenIntent.sentence(for: one) == "2 open on alpha.")
        let two = GlassWidgetSnapshot(active: [
            .init(machineID: UUID(), name: "alpha", open: 1, running: 3, kinds: [.terminal]),
            .init(machineID: nil, name: "Elsewhere", open: 0, running: 1, kinds: [.terminal]),
            .init(machineID: UUID(), name: "idle", open: 0, running: 0, kinds: []),
        ])
        #expect(GlassWhatsOpenIntent.sentence(for: two) == "1 open and 4 running on 2 machines.")
    }
}
