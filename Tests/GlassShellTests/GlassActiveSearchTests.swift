import Foundation
import Testing
import GlassConnectionKit
import GlassHostCatalog
import GlassLayers
@testable import GlassShell

/// Active's search (the owner, 2026-12-01: "We also need a search/filter in the active list on all devices. 50+
/// session is a lot to pilfer."): what each word finds, what stays together, and what stays chosen.
@Suite("Active's search")
@MainActor
struct GlassActiveSearchTests {
    // MARK: Made-up rows on two machines

    private func open(_ id: String, title: String, subtitle: String? = nil, tabs: [GlassOpenSession] = [],
                      words: [String] = [], window: String? = nil) -> GlassOpenSession {
        var terms: (@MainActor () -> [String])?
        if !words.isEmpty { terms = { words } }
        return GlassOpenSession(id: id, title: title, subtitle: subtitle, symbolName: "terminal", activate: {}, close: {},
                                tabs: tabs, tabGroupID: window, searchTerms: terms)
    }

    private func running(_ id: String, title: String, subtitle: String? = nil, words: [String] = [],
                         lead: String? = nil) -> GlassRunningSession {
        GlassRunningSession(id: id, title: title, subtitle: subtitle, symbolName: "terminal", endpointID: EndpointID(),
                            isAttachedElsewhere: false, open: {}, takeOver: {}, end: {}, lead: lead, searchTerms: words)
    }

    /// alpha, also called web-1: a window of two terminals and a session running Claude Code. bravo: a database
    /// window and a session running Codex.
    private var machines: [GlassActiveMachine] {
        [GlassActiveMachine(id: "alpha", name: "alpha",
                            sessions: [open("terminal:shop", title: "shop",
                                            tabs: [open("terminal-tab:1", title: "logs", words: ["htop"]),
                                                   open("terminal-tab:2", title: "build")],
                                            words: ["Release window"])],
                            running: [running("tmux:alpha:glass-1", title: "jobs", subtitle: "shop · main · Detached",
                                              words: ["node", "Claude Code", "glass-1"])],
                            otherNames: ["web-1"]),
         GlassActiveMachine(id: "bravo", name: "bravo",
                            sessions: [open("database:orders", title: "orders", subtitle: "PostgreSQL · connected")],
                            running: [running("tmux:bravo:glass-2", title: "release", subtitle: "Open elsewhere",
                                              words: ["codex", "Codex", "glass-2"])])]
    }

    /// What a search shows, as machine: rows.
    private func shown(_ search: String) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: GlassActiveSearch(search).filter(machines).map {
            ($0.id, $0.sessions.map(\.id) + $0.running.map(\.id))
        })
    }

    @Test("Nothing typed, or only spaces: everything shows")
    func emptyShowsEverything() {
        let all: [String: [String]] = ["alpha": ["terminal:shop", "tmux:alpha:glass-1"],
                                       "bravo": ["database:orders", "tmux:bravo:glass-2"]]
        #expect(shown("") == all)
        #expect(shown("   ") == all)
    }

    @Test("What runs in a session finds it: its coding agent, its program, whatever the case")
    func findsByAgentAndProgram() {
        #expect(shown("codex") == ["bravo": ["tmux:bravo:glass-2"]])
        #expect(shown("  CLAUDE ") == ["alpha": ["tmux:alpha:glass-1"]])
        #expect(shown("node") == ["alpha": ["tmux:alpha:glass-1"]])
    }

    @Test("A window is found by its tabs' names and what runs in them, and by its own name")
    func findsWindowsByTheirTabs() {
        #expect(shown("logs") == ["alpha": ["terminal:shop"]], "a tab's name")
        #expect(shown("htop") == ["alpha": ["terminal:shop"]], "what runs in a tab")
        #expect(shown("shop") == ["alpha": ["terminal:shop", "tmux:alpha:glass-1"]],
                "the window's name, and the folder under a running session's")
        #expect(shown("postgres") == ["bravo": ["database:orders"]], "the line under a row")
    }

    @Test("A machine's name and other names find everything on it")
    func findsByMachine() {
        #expect(shown("bravo") == ["bravo": ["database:orders", "tmux:bravo:glass-2"]])
        #expect(shown("web-1") == ["alpha": ["terminal:shop", "tmux:alpha:glass-1"]], "an other name")
    }

    @Test("Every word must be found, each anywhere in the row: a machine and an agent narrow together")
    func everyWordNarrows() {
        #expect(shown("bravo codex") == ["bravo": ["tmux:bravo:glass-2"]])
        #expect(shown("alpha codex").isEmpty)
        // "release" alone is bravo's session's name; with "window" only alpha's window has both.
        #expect(shown("release") == ["alpha": ["terminal:shop"], "bravo": ["tmux:bravo:glass-2"]])
        #expect(shown("release window") == ["alpha": ["terminal:shop"]])
    }

    @Test("Nothing found: no machine is left, so the list says so")
    func findsNothing() {
        #expect(GlassActiveSearch("nothing-like-this").filter(machines).isEmpty)
    }

    @Test("A driver and its workers stay together, whichever of them is found")
    func agentTreesStayWhole() {
        let machine = GlassActiveMachine(id: "alpha", name: "alpha", sessions: [], running: [
            running("lead", title: "Audit the relay", words: ["Claude Code"]),
            running("worker-1", title: "Relay review", words: ["Codex"], lead: "lead"),
            running("worker-2", title: "Path tests", words: ["Claude Code"], lead: "lead"),
            running("other", title: "notes", words: ["zsh"]),
        ])
        #expect(GlassActiveSearch("codex").filter([machine]).first?.running.map(\.id) == ["lead", "worker-1", "worker-2"],
                "a worker found brings its driver and the other workers")
        #expect(GlassActiveSearch("audit").filter([machine]).first?.running.map(\.id) == ["lead", "worker-1", "worker-2"],
                "a driver found brings its workers")
        #expect(GlassActiveSearch("notes").filter([machine]).first?.running.map(\.id) == ["other"])
    }

    @Test("A machine's notes show when the machine is searched for, not when a session on it is")
    func notesFollowTheMachine() {
        var machine = machines[0]
        machine.notChecked = "Not checked: signing in would need your password."
        machine.closed = GlassClosedTerminals(endpointID: EndpointID(), count: 1, reason: "tmux on alpha was restarted.")
        let byName = GlassActiveSearch("alpha").filter([machine]).first
        #expect(byName?.notChecked != nil && byName?.closed != nil)
        let bySession = GlassActiveSearch("claude").filter([machine]).first
        #expect(bySession?.notChecked == nil && bySession?.closed == nil)
        #expect(bySession?.running.map(\.id) == ["tmux:alpha:glass-1"])
    }

    @Test("A window or set is found by its name and its device's, with all it holds; else by what it holds (2026-12-02)")
    func findsGroups() {
        let jobs = running("tmux:alpha:glass-1", title: "jobs", words: ["node"])
        let todo = running("tmux:alpha:glass-3", title: "todo", words: ["vim"])
        let loose = running("tmux:alpha:glass-4", title: "scratch", words: ["zsh"])
        let ipad = GlassActiveDevice(id: "ipad", name: "iPad", kind: .iPad)
        let mac = GlassActiveDevice(id: "mac", name: "Workshop", kind: .macLaptop)
        let headset = GlassActiveDevice(id: "vision", name: "Lab Headset", kind: .visionPro)
        let notes = GlassActiveShell(id: UUID(), title: "notes", detail: "Not in tmux · Opens only on iPad")
        let machine = GlassActiveMachine(
            id: "alpha", name: "alpha", sessions: [], running: [jobs, todo, loose],
            groups: [GlassActiveGroup(id: UUID(), name: "Desk", device: ipad, rows: [.running(jobs), .shell(notes)]),
                     GlassActiveGroup(id: UUID(), name: "Work", device: mac, devices: [mac, headset],
                                      rows: [.running(todo), .running(jobs)])])
        /// What shows: each group with its rows' names, and the rows apart.
        func found(_ text: String) -> (groups: [String], apart: [String])? {
            GlassActiveSearch(text).filter([machine]).first.map { machine in
                (machine.groups.map { "\($0.name): " + $0.rows.map(Self.title).joined(separator: ", ") },
                 machine.runningApart.map(\.title))
            }
        }
        #expect(found("")?.groups == ["Desk: jobs, notes", "Work: todo, jobs"] && found("")?.apart == ["scratch"])
        #expect(found("ipad")?.groups == ["Desk: jobs, notes"], "the set on the iPad, all of it")
        #expect(found("workshop")?.groups == ["Work: todo, jobs"])
        #expect(found("headset")?.groups == ["Work: todo, jobs"], "by any device it's open on, not only the first")
        #expect(found("desk")?.groups == ["Desk: jobs, notes"], "by its name")
        #expect(found("vim")?.groups == ["Work: todo"] && found("vim")?.apart == [], "by what runs in it, as before")
        #expect(found("node")?.groups == ["Desk: jobs", "Work: jobs"], "a session in two windows, found in both")
        #expect(found("not in tmux")?.groups == ["Desk: notes"], "a shell by its line")
        #expect(found("ipad node")?.groups == ["Desk: jobs"], "by its set's device and its own words together")
        #expect(found("zsh")?.groups == [] && found("zsh")?.apart == ["scratch"])
        #expect(GlassActiveSearch("vim").filter([machine]).first?.running.map(\.title) == ["todo"],
                "a session found in a window can be chosen")
        #expect(found("nowhere") == nil)
    }

    private static func title(_ row: GlassActiveGroup.Row) -> String {
        switch row {
        case .running(let session): session.title
        case .open(let session): session.title
        case .shell(let shell): shell.title
        }
    }

    // MARK: Choosing while filtered

    @Test("A search that hides a chosen row unchooses it; End and Open act on what shows")
    func hiddenRowsAreUnchosen() {
        let selection = GlassActiveSelection()
        selection.isSelecting = true
        // Both running sessions chosen with nothing typed.
        _ = selection.listSelected(["tmux:alpha:glass-1", "tmux:bravo:glass-2"], plainClick: false, in: machines)
        #expect(selection.chosen(in: machines).count == 2)

        // "codex" shows only bravo's.
        let found = GlassActiveSearch("codex").filter(machines)
        selection.keep(onlyIn: found)
        #expect(selection.ids == ["tmux:bravo:glass-2"])
        #expect(GlassActiveSelection.endQuestion(for: selection.chosen(in: machines)).title == "End release?",
                "End asks about the one session showing")

        // Choosing among what shows still works, and the search cleared keeps that choice.
        _ = selection.listSelected(["tmux:bravo:glass-2"], plainClick: false, in: found)
        selection.keep(onlyIn: GlassActiveSearch("").filter(machines))
        #expect(selection.ids == ["tmux:bravo:glass-2"])
    }

    @Test("A gathered window chosen and then hidden by a search is unchosen too")
    func hiddenWindowsAreUnchosen() {
        let window = GlassActiveMachine(id: "alpha", name: "alpha",
                                        sessions: [open("terminal:a", title: "shop", window: "wg-a"),
                                                   open("terminal:b", title: "logs", window: "wg-b")])
        let selection = GlassActiveSelection()
        selection.isSelecting = true
        _ = selection.listSelected(["terminal:a", "terminal:b"], plainClick: false, in: [window])
        #expect(selection.chosenSets(in: [window]).map(\.id) == ["terminal:a", "terminal:b"])
        selection.keep(onlyIn: GlassActiveSearch("logs").filter([window]))
        #expect(selection.chosenSets(in: [window]).map(\.id) == ["terminal:b"])
    }

    // MARK: Through the library

    @Test("The machine's other names come from the library, so Active finds a machine by them")
    func otherNamesComeFromTheLibrary() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassActiveSearch-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = GlassShellModel(storageDirectory: root.appendingPathComponent("app"),
                                    sharedContainerURL: root.appendingPathComponent("group"),
                                    resolveSharedContainer: false, layers: GlassLayerStore.forTest())
        let store = HostCatalogStore(fileURL: root.appendingPathComponent("group/GlassHostCatalog/hosts.json"))
        let terminal = HostServiceLink(endpointID: EndpointID(), kind: .ssh, displayName: "Terminal on alpha")
        try await store.upsert(try HostProfile(displayName: "alpha", address: "198.51.100.1", aliases: ["web-1"],
                                               services: [terminal]))
        let capability = StubCapability()
        capability.sessions = [GlassOpenSession(id: "terminal:1", title: "shop", symbolName: "terminal",
                                                endpointIDs: [terminal.endpointID], activate: {}, close: {})]
        model.registry.register(capability)
        await model.load()

        #expect(model.activeMachines().first?.otherNames == ["web-1"])
        #expect(GlassActiveSearch("web-1").filter(model.activeMachines()).flatMap(\.sessions).map(\.id) == ["terminal:1"])
        #expect(GlassActiveSearch("web-2").filter(model.activeMachines()).isEmpty)
    }

    private final class StubCapability: GlassCapability {
        let kind: HostServiceKind = .ssh
        let displayName = "Terminal"
        let symbolName = "terminal"
        var sessions: [GlassOpenSession] = []
        func open(service: HostServiceLink, host: HostProfile,
                  report: @escaping @MainActor (GlassCapabilityOutcome) -> Void) { report(.dismissed) }
        func openSessions() -> [GlassOpenSession] { sessions }
    }
}
