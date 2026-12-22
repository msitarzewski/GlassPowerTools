//
//  MacAgentTabOrderTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  Each agent's tabs stay after the agent's own tab, whatever order arrives (2026-12-19). The owner's Mac window took
//  its order from tmux places held twice at a launch, and each agent's tabs went under another agent: "Why are these
//  all jacked now?!"
//

#if os(macOS)
import AppKit
import Foundation
import Testing
import GlassShell
@testable import GlassTerminal

@MainActor
@Suite("Agent tabs stay after their agent")
struct MacAgentTabOrderTests {
    typealias Window = MacWorkspaceWindowController

    struct Tab: Equatable {
        let name: String
        let id = UUID()
        var driver: UUID?
    }

    static func order(_ tabs: [Tab]) -> [String] {
        Window.keepingAgentsTogether(tabs, id: \.id, driver: \.driver).map(\.name)
    }

    /// The owner's window as it came back, by the places tmux held for it: leads (L), plain tabs (P), each agent's tabs.
    @Test("the owner's window, as tmux's places put it, comes back with each agent's tabs after it")
    func theOwnersWindow() {
        let gpt = Tab(name: "Glass Power Tools"), bot = Tab(name: "Agency Agents Bot"), plain = Tab(name: "local inference")
        let bbs = Tab(name: "Organize projects"), agy = Tab(name: "baby-back-shak"), stripe = Tab(name: "Verify Stripe")
        func worker(_ name: String, of lead: Tab) -> Tab { Tab(name: name, driver: lead.id) }
        let came = [gpt, bot, plain, worker("agy review", of: gpt), worker("codex review", of: gpt), bbs,
                    worker("bot lane A", of: bot), worker("bot lane B", of: bot), agy, stripe,
                    worker("We Streaming Claude", of: stripe), worker("BBS Project", of: bbs),
                    worker("We Streaming Gemini", of: stripe), worker("BBS Review", of: bbs),
                    worker("Pitline API", of: bbs), worker("BBS Website", of: bbs)]
        #expect(Self.order(came) == [
            "Glass Power Tools", "agy review", "codex review",
            "Agency Agents Bot", "bot lane A", "bot lane B",
            "local inference",
            "Organize projects", "BBS Project", "BBS Review", "Pitline API", "BBS Website",
            "baby-back-shak",
            "Verify Stripe", "We Streaming Claude", "We Streaming Gemini",
        ])
        let grouped = Window.keepingAgentsTogether(came, id: \.id, driver: \.driver)
        #expect(Self.order(grouped) == grouped.map(\.name), "an order kept together is left as it is")
    }

    @Test("a tab whose agent isn't in the window, or names an agent's tab, stays where it comes")
    func tabsWithoutAnAgentHereStay() {
        let lead = Tab(name: "lead")
        let worker = Tab(name: "worker", driver: lead.id)
        let away = Tab(name: "away", driver: UUID())
        let underWorker = Tab(name: "under worker", driver: worker.id)
        let own = Tab(name: "own", driver: nil)
        #expect(Self.order([away, lead, own, underWorker, worker]) == ["away", "lead", "worker", "own", "under worker"])
        var itself = Tab(name: "itself")
        itself.driver = itself.id
        #expect(Self.order([lead, itself, worker]) == ["lead", "worker", "itself"])
        #expect(Self.order([]) == [])
    }

    // MARK: A window

    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "MacAgentTabOrderTests.\(UUID())"
        let defaults = try #require(UserDefaults.forTest(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    /// Empty tabs, each with the part given: a lead, a plain tab, a worker of the tab at that index.
    private func requests(_ parts: [Int?], leads: Set<Int>) -> [MacWorkspaceTabRequest] {
        let ids = parts.map { _ in UUID() }
        return parts.enumerated().map { index, driver in
            var request = MacWorkspaceTabRequest(workspaceID: ids[index], startsEmpty: true)
            if let driver {
                request.agentRole = MacAgentTabRole(driver: ids[driver], handle: "w\(index)")
            } else if leads.contains(index) {
                request.agentRole = MacAgentTabRole(allowsCoordination: true)
            }
            return request
        }
    }

    private func savedOrder(_ defaults: UserDefaults, _ windowID: UUID) -> [UUID]? {
        defaults.data(forKey: "\(UserDefaultsKeys.macWorkspaceRestoration).window.\(windowID.uuidString.lowercased())")
            .flatMap { try? JSONDecoder().decode(MacWorkspaceWindowRestorationState.self, from: $0) }
            .map { $0.tabs.map(\.id) }
    }

    @Test("a window saved with its agents' tabs apart comes back with them together, and saves that")
    func restored() throws {
        try withDefaults { defaults in
            // 0 lead, 1 plain, 2 worker of 0, 3 lead, 4 worker of 3, 5 worker of 0.
            let tabs = requests([nil, nil, 0, nil, 3, 0], leads: [0, 3])
            let windowID = UUID()
            let first = Window(request: MacWorkspaceLaunchRequest(windowID: windowID, tabs: tabs), defaults: defaults)
            first.windowDidOpen()
            let ids = tabs.map(\.workspaceID)
            let together = [ids[0], ids[2], ids[5], ids[1], ids[3], ids[4]]
            #expect(first.tabs.map(\.workspaceID) == together, "a new window's tabs too")
            // A record written with them apart, as an older build or tmux's places left it.
            let apart = try #require(defaults.data(forKey: "\(UserDefaultsKeys.macWorkspaceRestoration).window.\(windowID.uuidString.lowercased())"))
            var state = try JSONDecoder().decode(MacWorkspaceWindowRestorationState.self, from: apart)
            let byID = Dictionary(uniqueKeysWithValues: state.tabs.map { ($0.id, $0) })
            state = MacWorkspaceWindowRestorationState(tabs: ids.compactMap { byID[$0] }, selectedTabID: state.selectedTabID)
            defaults.set(try JSONEncoder().encode(state), forKey: "\(UserDefaultsKeys.macWorkspaceRestoration).window.\(windowID.uuidString.lowercased())")
            #expect(savedOrder(defaults, windowID) == ids)
            let again = Window(request: MacWorkspaceLaunchRequest(windowID: windowID, tabs: []), defaults: defaults)
            #expect(again.tabs.map(\.workspaceID) == together)
            #expect(savedOrder(defaults, windowID) == together, "saved as it is shown")
        }
    }

    @Test("following's order and a drag keep each agent's tabs after it")
    func followingAndDragging() throws {
        try withDefaults { defaults in
            let tabs = requests([nil, 0, 0, nil, 3, nil], leads: [0, 3])
            let ids = tabs.map(\.workspaceID)
            let window = Window(request: MacWorkspaceLaunchRequest(windowID: UUID(), tabs: tabs), defaults: defaults)
            window.windowDidOpen()
            #expect(window.tabs.map(\.workspaceID) == ids)
            // Following: tmux's order with the workers apart, the second lead first.
            window.arrangeTabs([ids[3], ids[0], ids[5], ids[2], ids[4], ids[1]])
            #expect(window.tabs.map(\.workspaceID) == [ids[3], ids[4], ids[0], ids[2], ids[1], ids[5]],
                    "the leads and the plain tab in following's order, each agent's tabs after it in theirs")
            // A lead dragged to the end takes its tabs with it.
            #expect(window.moveTab(ids[3], to: window.tabs.count))
            #expect(window.tabs.map(\.workspaceID) == [ids[0], ids[2], ids[1], ids[5], ids[3], ids[4]])
            // A worker dragged away from its agent goes back among its agent's tabs, first, where it was dragged.
            #expect(window.moveTab(ids[1], to: 0))
            #expect(window.tabs.map(\.workspaceID) == [ids[0], ids[1], ids[2], ids[5], ids[3], ids[4]])
            #expect(savedOrder(defaults, window.windowID) == window.tabs.map(\.workspaceID))
        }
    }

    // MARK: An agent's tabs go where it goes (the owner, 2026-12-20: "yes, make the kids follow everywhere")

    @Test("Move Tab to New Window on an agent's tab takes the tabs its agent opened; one of those goes alone")
    func agentsTabsToANewWindow() throws {
        try withDefaults { defaults in
            // 0 plain, 1 lead, 2 worker of 1, 3 plain, 4 worker of 1: kept together as 0, 1, 2, 4, 3.
            let tabs = requests([nil, nil, 1, nil, 1], leads: [1])
            let ids = tabs.map(\.workspaceID)
            let window = Window(request: MacWorkspaceLaunchRequest(windowID: UUID(), tabs: tabs), defaults: defaults)
            #expect(window.withAgentsTabs([ids[1]]) == [ids[1], ids[2], ids[4]])
            #expect(window.withAgentsTabs([ids[2]]) == [ids[2]], "a tab its agent opened, moved alone, goes alone")
            #expect(window.withAgentsTabs([ids[0]]) == [ids[0]])
            window.select(ids[1])
            #expect(window.movingSelectedTabCount == 3, "the menu says Move 3 Tabs to New Window")
            let request = try #require(window.transferTabs([ids[1]]))
            #expect(request.tabs.map(\.workspaceID) == [ids[1], ids[2], ids[4]], "in the window's order")
            #expect(request.initialSelectedTabID == ids[1], "the agent's tab shown there")
        }
    }

    @Test("an agent's tab dragged into another window brings the tabs its agent opened, and only it is selected there")
    func agentsTabsDragged() throws {
        try withDefaults { defaults in
            let tabs = requests([nil, nil, 1, nil, 1], leads: [1])
            let ids = tabs.map(\.workspaceID)
            let source = Window(request: MacWorkspaceLaunchRequest(windowID: UUID(), tabs: tabs), defaults: defaults)
            let destination = Window(request: MacWorkspaceLaunchRequest(windowID: UUID(), tabs: requests([nil], leads: [])),
                                     defaults: defaults)
            let there = try #require(destination.tabs.first).workspaceID
            // A drag comes from a window on screen: the registry knows the controller it shows.
            let shown = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled],
                                 backing: .buffered, defer: false)
            shown.isReleasedWhenClosed = false
            MacWorkspacePreviewRegistry.shared.register(source, window: shown)
            defer { MacWorkspacePreviewRegistry.shared.remove(source.windowID) }

            #expect(destination.acceptDroppedTabs([MacWorkspaceTabDrag(windowID: source.windowID, workspaceID: ids[1])], at: 1))
            #expect(destination.tabs.map(\.workspaceID) == [there, ids[1], ids[2], ids[4]])
            #expect(destination.selectedTabIDs == [ids[1]] && destination.selectedTabID == ids[1])
            #expect(source.tabs.map(\.workspaceID) == [ids[0], ids[3]])
            withExtendedLifetime(shown) {}
        }
    }

    // MARK: An agent's tabs collapsed under it (D126; the owner, 2026-12-20: "'turn up' a tab with kids")

    private func savedCollapse(_ defaults: UserDefaults, _ windowID: UUID) -> [Bool?]? {
        defaults.data(forKey: "\(UserDefaultsKeys.macWorkspaceRestoration).window.\(windowID.uuidString.lowercased())")
            .flatMap { try? JSONDecoder().decode(MacWorkspaceWindowRestorationState.self, from: $0) }
            .map { $0.tabs.map(\.request.collapsesAgentsTabs) }
    }

    @Test("an agent's tabs collapsed under it stay collapsed when the window comes back, and expand again")
    func collapsedSavedAndRestored() throws {
        try withDefaults { defaults in
            // 0 lead, 1 and 2 its workers, 3 plain.
            let tabs = requests([nil, 0, 0, nil], leads: [0])
            let ids = tabs.map(\.workspaceID)
            let windowID = UUID()
            let window = Window(request: MacWorkspaceLaunchRequest(windowID: windowID, tabs: tabs), defaults: defaults)
            window.windowDidOpen()
            #expect(window.agentFold.shown == ids && window.agentFold.folded(ids[0]) == false)
            window.setCollapsesAgentsTabs(true, of: ids[0])
            #expect(window.agentFold.shown == [ids[0], ids[3]])
            #expect(window.agentFold.collapsed[ids[0]]?.hidden == 2)
            #expect(savedCollapse(defaults, windowID) == [true, nil, nil, nil], "saved with the agent's tab")

            let again = Window(request: MacWorkspaceLaunchRequest(windowID: windowID, tabs: []), defaults: defaults)
            #expect(again.agentFold.shown == [ids[0], ids[3]], "it comes back collapsed")
            again.setCollapsesAgentsTabs(false, of: ids[0])
            #expect(again.agentFold.shown == ids)
            #expect(savedCollapse(defaults, windowID) == [nil, nil, nil, nil])
        }
    }

    @Test("collapsing takes the tabs it hides out of the selection, and leaves the tab shown in sight")
    func collapsingAndTheSelection() throws {
        try withDefaults { defaults in
            let tabs = requests([nil, 0, 0, nil], leads: [0])
            let ids = tabs.map(\.workspaceID)
            let window = Window(request: MacWorkspaceLaunchRequest(windowID: UUID(), tabs: tabs), defaults: defaults)
            window.select(ids[1])
            window.updateSelection([ids[1], ids[2]])
            #expect(window.selectedTabID == ids[2])
            window.setCollapsesAgentsTabs(true, of: ids[0])
            #expect(window.selectedTabIDs == [ids[2]], "the hidden worker leaves the selection")
            #expect(window.selectedTabID == ids[2])
            #expect(window.agentFold.shown == [ids[0], ids[2], ids[3]], "the worker shown stays in sight under its agent")
            #expect(window.agentFold.collapsed[ids[0]]?.hidden == 1)
        }
    }

    @Test("an agent's tab moved to a new window arrives with its tabs still collapsed under it")
    func collapsedMoves() throws {
        try withDefaults { defaults in
            let tabs = requests([nil, nil, 1, 1], leads: [1])
            let ids = tabs.map(\.workspaceID)
            let window = Window(request: MacWorkspaceLaunchRequest(windowID: UUID(), tabs: tabs), defaults: defaults)
            window.select(ids[1])
            window.setCollapsesAgentsTabs(true, of: ids[1])
            let request = try #require(window.transferTabs([ids[1]]))
            #expect(request.tabs.map(\.workspaceID) == [ids[1], ids[2], ids[3]])
            let moved = Window(request: request, defaults: defaults)
            #expect(moved.tabs.map(\.workspaceID) == [ids[1], ids[2], ids[3]])
            #expect(moved.agentFold.shown == [ids[1]], "still collapsed there")
            #expect(moved.agentFold.collapsed[ids[1]]?.hidden == 2)
        }
    }
}
#endif
