import Foundation
import Testing
import GlassLayers
import GlassConnectionKit
import GlassShell
@testable import GlassTerminal

/// A terminal window's own name (the owner, 2026-10-25, on the headset: "need a way to name windows
/// (They all say 'Terminal on [his Mac]'). Also moving a tab … only shows maximized windows (or it
/// grouped them since they all have the same name)").
@MainActor
@Suite("A terminal window's name")
struct TerminalWindowNameTests {
    private func server(_ name: String) -> ServerConfiguration {
        ServerConfiguration(name: name, host: "\(name).example.com", username: "ann")
    }

    private func withManager(_ servers: [ServerConfiguration], _ body: (SessionManager) throws -> Void) throws {
        let suite = "TerminalWindowName.\(UUID())"
        let defaults = try #require(UserDefaults.forTest(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let serverManager = ServerManager(loadImmediately: false, defaults: defaults,
                                          passwordStore: ServerPasswordStore(retrieve: { _ in "unused" },
                                                                             save: { _, _ in }, delete: { _ in }))
        serverManager.servers = servers
        let manager = SessionManager(serverManager: serverManager, loadImmediately: false)
        defer { manager.closeAllSessions() }
        try body(manager)
    }

    /// A window on `server` with one terminal in it, never connected.
    private func window(on server: ServerConfiguration, in manager: SessionManager) -> UUID {
        let id = manager.createWorkgroup(name: server.name, colorTag: .blue)
        let session = TerminalSession(server: server)
        manager.registerSession(session)
        manager.appendSession(session, toWorkgroup: id)
        return id
    }

    private func title(_ id: UUID, _ manager: SessionManager, elsewhere: TerminalWindowsElsewhere? = nil) throws -> String {
        GlassTerminalCapability.title(of: try #require(manager.workgroup(for: id)), live: manager.sessions(inWorkgroup: id),
                                      elsewhere: elsewhere)
    }

    @Test("a name given titles the window, trimmed; a blank one gives it back its own")
    func naming() throws {
        let alpha = server("alpha")
        try withManager([alpha]) { manager in
            let id = window(on: alpha, in: manager)
            let own = try title(id, manager)
            manager.renameWorkgroup(id, to: "  Builds ")
            #expect(try title(id, manager) == "Builds")
            #expect(manager.workgroup(for: id)?.displayName == "Builds")
            manager.renameWorkgroup(id, to: "   ")
            #expect(manager.workgroup(for: id)?.givenName == nil)
            #expect(try title(id, manager) == own)
            #expect(manager.workgroup(for: id)?.name == "alpha", "what it was opened as is untouched")
        }
    }

    /// Agent tabs (the owner, 2026-11-29, on the iPhone's Active: a lead and two workers under "Terminal on …"; "the
    /// window title should take the name of the orchestrating tab or the name assigned").
    @Test("a window holding a lead and its workers goes by the lead's name, unless the window was given one")
    func lead() throws {
        let alpha = server("alpha")
        try withManager([alpha]) { manager in
            let id = window(on: alpha, in: manager)
            for _ in 0..<2 {
                let worker = TerminalSession(server: alpha)
                manager.registerSession(worker)
                manager.appendSession(worker, toWorkgroup: id)
            }
            let terminals = manager.sessions(inWorkgroup: id)
            let workgroup = try #require(manager.workgroup(for: id))
            let lead = TerminalTmux.Lead(name: "glass-1", created: 1_790_000_000)
            for (index, terminal) in terminals.enumerated() {
                terminal.tmuxSessionName = "glass-\(index + 1)"
                terminal.tmuxSessionCreated = 1_790_000_000 + index
            }
            terminals[0].rename(to: "Release lead")
            terminals[1].rename(to: "Worker one")
            #expect(try title(id, manager) == "alpha", "not yet known as a lead's window")

            terminals[1].tmuxDriver = lead
            #expect(try title(id, manager) == "alpha", "one worker under it, another terminal beside")
            terminals[2].tmuxDriver = TerminalTmux.Lead(name: "glass-2", created: 1_790_000_001)
            #expect(try title(id, manager) == "Release lead", "a worker's worker is under the lead too")
            #expect(GlassTerminalCapability.windowName(of: workgroup, live: terminals) == "Release lead",
                    "the sidebar's heading says it too")
            terminals[2].tmuxDriver = lead
            #expect(try title(id, manager) == "Release lead")

            terminals[2].tmuxDriver = TerminalTmux.Lead(name: "glass-1", created: 1_700_000_000)
            #expect(try title(id, manager) == "alpha", "a session by the lead's name made at another time isn't it")
            terminals[1].tmuxDriver = TerminalTmux.Lead(name: "glass-3", created: 1_790_000_002)
            terminals[2].tmuxDriver = TerminalTmux.Lead(name: "glass-2", created: 1_790_000_001)
            #expect(try title(id, manager) == "alpha", "two that name each other aren't under the lead")
            terminals[1].tmuxDriver = lead
            terminals[2].tmuxDriver = lead

            manager.renameWorkgroup(id, to: "Builds")
            #expect(try title(id, manager) == "Builds", "the name given the window wins")
            manager.renameWorkgroup(id, to: nil)
            terminals[0].rename(to: nil)
            #expect(try title(id, manager) == "alpha", "a lead with no name of its own: its machine's")
        }
    }

    /// The owner, 2026-12-23: Active listed a window's tabs flat while its tab list drew them under their agent.
    @Test("a tab open here tells Active whose agent opened it, on its own machine")
    func tabsSayTheirLead() throws {
        let alpha = server("alpha")
        try withManager([alpha]) { manager in
            let id = window(on: alpha, in: manager)
            let worker = TerminalSession(server: alpha)
            manager.registerSession(worker)
            manager.appendSession(worker, toWorkgroup: id)
            let terminals = manager.sessions(inWorkgroup: id)
            terminals[0].tmuxSessionName = "glass-1"
            terminals[1].tmuxSessionName = "glass-2"
            #expect(GlassTerminalCapability.lead(of: worker) == nil)
            worker.tmuxDriver = TerminalTmux.Lead(name: "glass-1", created: 1_790_000_000)
            #expect(GlassTerminalCapability.lead(of: worker)
                    == GlassTerminalCapability.attachment(serverID: alpha.id, name: "glass-1", created: 1_790_000_000))
            #expect(GlassTerminalCapability.lead(of: terminals[0]) == nil)
        }
    }

    // MARK: The name its window has on another device

    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    /// A window open on another device, as the shared layout says it: a tab per tmux session, in order.
    private func there(_ name: String, id: UUID = UUID(), at date: Date? = nil,
                       holding sessions: [(endpoint: UUID, name: String, created: Int?)]) -> GlassLayoutWindowElsewhere {
        let updated = date ?? t0
        let window = GlassLayoutWindow(id: id, name: name, device: "mac", deviceName: "Mac", updatedAt: updated)
        let tabs = sessions.enumerated().map { index, session in
            GlassLayoutTab(id: UUID(), windowID: id, position: Double(index), title: session.name,
                           endpointID: EndpointID(rawValue: session.endpoint), tmuxSession: session.name,
                           tmuxCreated: session.created, shellDevice: nil, shellDeviceName: nil, splitGroup: nil,
                           updatedAt: updated)
        }
        return GlassLayoutWindowElsewhere(window: window, tabs: tabs)
    }

    /// The window's title with `windows` open elsewhere.
    private func named(_ id: UUID, _ manager: SessionManager, _ windows: [GlassLayoutWindowElsewhere],
                       servers: [ServerConfiguration] = []) throws -> String {
        try title(id, manager, elsewhere: TerminalWindowsElsewhere(windows: windows, servers: servers))
    }

    /// The owner, 2026-12-01, of the iPhone's Active: "windows with multiple tabs show as 'Terminal on [his Mac]' not the
    /// name assigned to them on Mac".
    @Test("several terminals named after their machine go by the name their window has on another device")
    func nameElsewhere() throws {
        let alpha = server("alpha")
        try withManager([alpha]) { manager in try nameElsewhere(alpha, manager) }
    }

    private func nameElsewhere(_ alpha: ServerConfiguration, _ manager: SessionManager) throws {
        let id = window(on: alpha, in: manager)
        for _ in 0..<2 {
            let more = TerminalSession(server: alpha)
            manager.registerSession(more)
            manager.appendSession(more, toWorkgroup: id)
        }
        let terminals = manager.sessions(inWorkgroup: id)
        for (index, terminal) in terminals.enumerated() {
            terminal.tmuxSessionName = "glass-\(index + 1)"
            terminal.tmuxSessionCreated = 1_790_000_000 + index
        }
        let held = terminals.map { (endpoint: alpha.id, name: $0.tmuxSessionName!, created: $0.tmuxSessionCreated) }
        #expect(try named(id, manager, []) == "alpha", "nothing elsewhere, as while iCloud refuses the layout: today's name")
        let mac = UUID()
        let dev = there("Glass Dev", id: mac, holding: held + [(alpha.id, "glass-9", 1_790_000_009)])
        #expect(try named(id, manager, [dev]) == "Glass Dev", "its terminals among that window's tabs")
        #expect(GlassTerminalCapability.windowName(
            of: try #require(manager.workgroup(for: id)), live: terminals,
            elsewhere: TerminalWindowsElsewhere(windows: [dev])) == "Glass Dev", "the sidebar's heading says it too")
        #expect(try named(id, manager, [there("Glass Ops", id: mac, at: t0 + 60, holding: held)]) == "Glass Ops",
                "renamed there: the new name")

        #expect(try named(id, manager, [there("Glass Dev", holding: Array(held.prefix(2)))]) == "alpha",
                "one of them not in that window")
        // The owner, 2026-12-02: a tab closed on his Mac ended its session, and the iPhone's copy of the window, still
        // holding that terminal, went back to "Terminal on [his Mac]".
        terminals[2].tmuxWhileDown = .ended
        #expect(try named(id, manager, [there("Glass Dev", holding: Array(held.prefix(2)))]) == "Glass Dev",
                "a terminal whose session has ended is in no window: the window holding the rest names it")
        #expect(try named(id, manager, [there("Glass Dev", holding: Array(held.prefix(1)))]) == "alpha",
                "the rest must all be there still")
        terminals[2].tmuxWhileDown = nil
        var otherTime = held
        otherTime[1].created = 1_700_000_000
        #expect(try named(id, manager, [there("Glass Dev", holding: otherTime)]) == "alpha",
                "a session by one's name made at another time isn't it")
        let bravo = UUID()
        #expect(try named(id, manager, [there("Glass Dev", holding: held.map { (bravo, $0.name, $0.created) })]) == "alpha",
                "the same names on another machine")

        // The same account at the same address, through another saved entry; another account there has its own tmux.
        let sameAccount = ServerConfiguration(name: "alpha over the LAN", host: "ALPHA.example.com.", username: "ann")
        let otherAccount = ServerConfiguration(name: "alpha as bob", host: "alpha.example.com", username: "bob")
        #expect(try named(id, manager, [there("Glass Dev", holding: held.map { (sameAccount.id, $0.name, $0.created) })],
                          servers: [sameAccount]) == "Glass Dev")
        #expect(try named(id, manager, [there("Glass Dev", holding: held.map { (otherAccount.id, $0.name, $0.created) })],
                          servers: [otherAccount]) == "alpha")

        #expect(try named(id, manager, [dev, there("alpha", at: t0 + 120, holding: held)]) == "Glass Dev",
                "another device's copy going by the machine's name says nothing more")
        #expect(try named(id, manager, [dev, there("Builds", at: t0 + 120, holding: held)]) == "Builds", "of two, the one named last")

        manager.renameWorkgroup(id, to: "Mine")
        #expect(try named(id, manager, [dev]) == "Mine", "the name given here wins")
        manager.renameWorkgroup(id, to: nil)
        #expect(try named(id, manager, [dev]) == "Glass Dev")

        terminals[2].tmuxSessionName = nil
        #expect(try named(id, manager, [dev]) == "alpha", "a terminal not in tmux is in no window there")
        terminals[2].tmuxSessionName = "glass-3"

        let lead = TerminalTmux.Lead(name: "glass-1", created: 1_790_000_000)
        terminals[0].rename(to: "Release lead")
        terminals[1].tmuxDriver = lead
        terminals[2].tmuxDriver = lead
        #expect(try named(id, manager, [dev]) == "Release lead", "a lead and its workers go by the lead's, as before")
    }

    @Test("one terminal keeps its own name; a saved Workgroup keeps its name")
    func nameElsewhereLeavesOthers() throws {
        let alpha = server("alpha")
        try withManager([alpha]) { manager in
            let one = window(on: alpha, in: manager)
            let only = try #require(manager.sessions(inWorkgroup: one).first)
            only.tmuxSessionName = "glass-1"
            only.rename(to: "Logs")
            let dev = TerminalWindowsElsewhere(windows: [there("Glass Dev", holding: [(alpha.id, "glass-1", nil)])])
            #expect(GlassTerminalCapability.title(of: try #require(manager.workgroup(for: one)), live: [only],
                                                  elsewhere: dev) == "Logs", "one tab of that window: its own name")
            #expect(GlassTerminalCapability.windowName(of: try #require(manager.workgroup(for: one)), live: [only],
                                                       elsewhere: dev) == "alpha", "nor does its heading take the window's")

            let saved = manager.createWorkgroup(name: "Release", colorTag: .blue)
            for name in ["glass-2", "glass-3"] {
                let terminal = TerminalSession(server: alpha)
                terminal.tmuxSessionName = name
                manager.registerSession(terminal)
                manager.appendSession(terminal, toWorkgroup: saved)
            }
            let both = TerminalWindowsElsewhere(windows: [there("Glass Dev", holding: [(alpha.id, "glass-2", nil),
                                                                                         (alpha.id, "glass-3", nil)])])
            #expect(GlassTerminalCapability.title(of: try #require(manager.workgroup(for: saved)),
                                                  live: manager.sessions(inWorkgroup: saved), elsewhere: both) == "Release")
        }
    }

    @Test("Move Tab To tells two windows on one machine apart by the names given them")
    func moveTabTo() throws {
        let alpha = server("alpha")
        try withManager([alpha]) { manager in
            let from = window(on: alpha, in: manager)
            let builds = window(on: alpha, in: manager)
            let logs = window(on: alpha, in: manager)
            manager.renameWorkgroup(builds, to: "Builds")
            manager.renameWorkgroup(logs, to: "Logs")
            let destinations = TerminalTabMoves.destinations(from: from, among: nil, in: manager)
            #expect(destinations.map(\.id) == [builds, logs])
            #expect(destinations.map(\.title) == ["Builds", "Logs"])
        }
    }

    @Test("the reopen list keeps the name given; a list written before it reads none")
    func reopened() throws {
        let record = TerminalWorkgroupReopenRecord(
            id: UUID(), name: "alpha", colorTag: .blue,
            terminals: [.init(serverID: UUID(), tmuxSession: "glass-1", label: nil, name: nil)],
            selectedIndex: 0, isShown: false, givenName: "Builds")
        let back = try JSONDecoder().decode(TerminalWorkgroupReopenRecord.self, from: JSONEncoder().encode(record))
        #expect(back.givenName == "Builds")
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        object.removeValue(forKey: "givenName")
        let earlier = try JSONDecoder().decode(TerminalWorkgroupReopenRecord.self,
                                               from: JSONSerialization.data(withJSONObject: object))
        #expect(earlier.givenName == nil && earlier.terminals == record.terminals)
    }
}
