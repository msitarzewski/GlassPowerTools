import Foundation
import Testing
import GlassConnectionKit
@testable import GlassShell

/// Every window and set, under each machine it holds sessions on, as the machines confirm them (2026-12-02). The owner,
/// of the ghosts after a crash: "we could have dead tabs for 19 minutes and that's not OK … show what's really there and
/// actually open on the remote machine"; of the windows taken away for icons on each row: "Window and Set should still be
/// present! These are sessions (in a group: [window|set]) and should be represented as such. Just which device it's open
/// on is the icon use."
@Suite("Active's windows and sets, confirmed by the machines")
@MainActor
struct GlassActiveLayoutTests {
    // MARK: Two machines; a Mac, an iPhone and an iPad

    private let alphaService = EndpointID()
    private let bravoService = EndpointID()
    private var alpha: GlassActiveLayout.Machine { .init(key: "alpha", name: "alpha", endpointID: alphaService) }
    private var bravo: GlassActiveLayout.Machine { .init(key: "bravo", name: "bravo", endpointID: bravoService) }

    private func machine(_ endpoint: EndpointID) -> GlassActiveLayout.Machine? {
        endpoint == alphaService ? alpha : endpoint == bravoService ? bravo : nil
    }

    private let macWindow = UUID()
    private let otherMacWindow = UUID()
    private let phoneSet = UUID()
    private let here = GlassActiveDevice(id: GlassActiveDevice.hereID, name: "MacBook Pro", kind: .macLaptop)

    private func window(_ id: UUID, _ name: String, on device: String, deviceName: String, kind: GlassDeviceKind? = nil,
                        sharedID: UUID? = nil, tabs: [GlassLayoutTab]) -> GlassLayoutWindowElsewhere {
        GlassLayoutWindowElsewhere(window: GlassLayoutWindow(id: id, name: name, device: device, deviceName: deviceName,
                                                             deviceKind: kind?.rawValue, sharedID: sharedID,
                                                             updatedAt: .now),
                                   tabs: tabs)
    }

    private func tab(_ title: String, in window: UUID, on endpoint: EndpointID?, session: String?, created: Int? = 100,
                     shellOn device: String? = nil) -> GlassLayoutTab {
        GlassLayoutTab(id: UUID(), windowID: window, position: 0, title: title, endpointID: endpoint,
                       tmuxSession: session, tmuxCreated: session == nil ? nil : created,
                       shellDevice: device, shellDeviceName: device.map { _ in "Mac" }, splitGroup: nil, updatedAt: .now)
    }

    private func row(_ name: String, on endpoint: EndpointID, title: String? = nil, created: Int? = 100,
                     isOpenHere: Bool = false, presence: GlassRunningPresence? = .openElsewhere) -> GlassRunningSession {
        GlassRunningSession(id: "tmux:\(endpoint.rawValue.uuidString):\(name)", title: title ?? name, subtitle: "app · main",
                            symbolName: "terminal", endpointID: endpoint, isAttachedElsewhere: false,
                            isOpenHere: isOpenHere, open: {}, takeOver: {}, end: {},
                            attachment: GlassRunningAttachment(kind: .ssh, endpointID: endpoint, name: name,
                                                               created: created),
                            presence: presence)
    }

    private func shown(_ id: String, _ title: String, showing name: String, on endpoint: EndpointID,
                       tabs: [GlassOpenSession] = [], window: String? = nil,
                       lead: (name: String, created: Int?)? = nil) -> GlassOpenSession {
        GlassOpenSession(id: id, title: title, symbolName: "terminal", endpointIDs: [endpoint], activate: {}, close: {},
                         tabs: tabs, tabGroupID: window,
                         shows: GlassRunningAttachment(kind: .ssh, endpointID: endpoint, name: name, created: 100),
                         lead: lead.map {
                             GlassRunningAttachment(kind: .ssh, endpointID: endpoint, name: $0.name, created: $0.created)
                         })
    }

    private func answer(_ endpoint: EndpointID, _ sessions: [String], created: Int? = 100,
                        app: GlassAppPresence? = nil) -> GlassMachineAnswer {
        GlassMachineAnswer(endpointID: endpoint, sessions: sessions.map { .init(name: $0, created: created) }, app: app)
    }

    /// The groups by machine: `rows` are what Active lists; `running` what the machines listed, those held here too.
    private func grouped(here windows: [GlassLayoutSnapshot.Window] = [], _ elsewhere: [GlassLayoutWindowElsewhere] = [],
                         answers: [GlassMachineAnswer] = [], rows: [GlassRunningSession] = [],
                         open: [GlassOpenSession] = [], running: [GlassRunningSession]? = nil)
        -> [String: [GlassActiveGroup]] {
        GlassActiveLayout.groups(here: windows, device: here, elsewhere: elsewhere, answers: answers, rows: rows,
                                 open: open, running: running ?? rows, machine: machine,
                                 shellDetail: { _ in "Not in tmux · Opens only on Mac" },
                                 namesOnlyByDefault: { name, _ in ["alpha", "bravo", "Terminal on alpha"].contains(name) })
    }

    /// A machine's groups as "name [device symbol]: row, row".
    private func listed(_ groups: [String: [GlassActiveGroup]], _ key: String) -> [String] {
        (groups[key] ?? []).map { group in
            "\(group.name) [\(group.device.symbolName)]: " + group.rows.map(Self.title).joined(separator: ", ")
        }
    }

    private static func title(_ row: GlassActiveGroup.Row) -> String {
        switch row {
        case .running(let session): session.title
        case .open(let session): "(here) " + session.title
        case .shell(let shell): "(shell) " + shell.title
        }
    }

    // MARK: A tab is its machine's word

    @Test("A session is listed in a device's window only while it runs on its machine")
    func tabsAreConfirmed() {
        let windows = [window(macWindow, "Work", on: "mac", deviceName: "Mac", kind: .macDesktop, tabs: [
            tab("jobs", in: macWindow, on: alphaService, session: "glass-1"),
            tab("ended", in: macWindow, on: alphaService, session: "glass-2"),
        ])]
        let rows = [row("glass-1", on: alphaService, title: "jobs")]
        #expect(listed(grouped(windows, answers: [answer(alphaService, ["glass-1"])], rows: rows), "alpha")
                == ["Work [desktopcomputer]: jobs"], "the tab whose session ended isn't listed")

        // The Mac restarted: its tmux sessions ended with it. The layout still says the window is open.
        #expect(grouped(windows, answers: [answer(alphaService, [])], rows: rows)["alpha"] == nil)
    }

    @Test("A machine that didn't answer confirms nothing")
    func noAnswerNoTabs() {
        let windows = [window(phoneSet, "Ops", on: "iphone", deviceName: "iPhone", tabs: [
            tab("htop", in: phoneSet, on: alphaService, session: "glass-5"),
        ])]
        let rows = [row("glass-5", on: alphaService)]
        #expect(grouped(windows, rows: rows).isEmpty)
        #expect(grouped(windows, answers: [answer(bravoService, ["glass-5"])], rows: rows).isEmpty,
                "another machine's session by the same name isn't it")
    }

    @Test("A later session by the same name isn't the tab's (D111)")
    func laterSessionIsNotTheTab() {
        let windows = [window(phoneSet, "Ops", on: "iphone", deviceName: "iPhone", tabs: [
            tab("htop", in: phoneSet, on: alphaService, session: "glass-5", created: 100),
        ])]
        let later = grouped(windows, answers: [answer(alphaService, ["glass-5"], created: 200)],
                            rows: [row("glass-5", on: alphaService, created: 200)])
        #expect(later.isEmpty)
    }

    // MARK: A Mac's window is its app's word

    @Test("A Mac's window is listed only while its app runs there and holds it")
    func macWindowsNeedTheirApp() {
        let windows = [
            window(macWindow, "Work", on: "mac", deviceName: "Mac",
                   tabs: [tab("jobs", in: macWindow, on: alphaService, session: "glass-1")]),
            window(otherMacWindow, "Closed in a crash", on: "mac", deviceName: "Mac",
                   tabs: [tab("logs", in: otherMacWindow, on: alphaService, session: "glass-2")]),
        ]
        let rows = [row("glass-1", on: alphaService), row("glass-2", on: alphaService)]
        let holding = GlassAppPresence(device: "mac", windows: [macWindow], isRunning: true)
        let open = grouped(windows, answers: [answer(alphaService, ["glass-1", "glass-2"], app: holding)], rows: rows)
        #expect(open["alpha"]?.map(\.name) == ["Work"], "a window the app doesn't hold isn't listed, its session running")

        let crashed = GlassAppPresence(device: "mac", windows: [macWindow, otherMacWindow], isRunning: false)
        #expect(grouped(windows, answers: [answer(alphaService, ["glass-1", "glass-2"], app: crashed)], rows: rows).isEmpty,
                "with its app gone, none of the Mac's windows is, whatever it kept")
    }

    @Test("A device no machine speaks for is listed by its tabs alone: an iPhone's set")
    func setsAreListedByTheirTabs() {
        let windows = [window(phoneSet, "Ops", on: "iphone", deviceName: "iPhone", tabs: [
            tab("htop", in: phoneSet, on: alphaService, session: "glass-5"),
        ])]
        let mac = GlassAppPresence(device: "mac", windows: [], isRunning: true)
        let found = grouped(windows, answers: [answer(alphaService, ["glass-5"], app: mac)],
                            rows: [row("glass-5", on: alphaService, title: "htop")])
        #expect(listed(found, "alpha") == ["Ops [iphone]: htop"])
        #expect(found["alpha"]?.first?.device.groupNoun == "set", "an iPhone has sets, not windows")
    }

    // MARK: Windows and sets

    @Test("This device's windows first, then the others' by device; a session in two is listed in each")
    func listedInEach() {
        let ipadSet = UUID(), secondPhoneSet = UUID(), headset = UUID()
        let windows = [
            window(headset, "Lab", on: "vision", deviceName: "Vision Pro", kind: .visionPro,
                   tabs: [tab("jobs", in: headset, on: alphaService, session: "glass-1")]),
            window(phoneSet, "Ops", on: "iphone", deviceName: "iPhone", kind: .iPhone,
                   tabs: [tab("jobs", in: phoneSet, on: alphaService, session: "glass-1")]),
            window(secondPhoneSet, "More", on: "iphone", deviceName: "iPhone", kind: .iPhone,
                   tabs: [tab("build", in: secondPhoneSet, on: alphaService, session: "glass-2")]),
            window(ipadSet, "Desk", on: "ipad", deviceName: "Studio iPad", kind: .iPad,
                   tabs: [tab("jobs", in: ipadSet, on: alphaService, session: "glass-1")]),
            window(macWindow, "Work", on: "mac", deviceName: "Workshop", kind: .macDesktop,
                   tabs: [tab("jobs", in: macWindow, on: alphaService, session: "glass-1")]),
        ]
        let mine = GlassLayoutSnapshot.Window(id: UUID(), name: "Home", tabs: [
            .init(id: UUID(), title: "jobs", endpointID: alphaService, tmuxSession: "glass-1", tmuxCreated: 100,
                  isShellHere: false),
        ])
        let holding = GlassAppPresence(device: "mac", windows: [macWindow], isRunning: true)
        let rows = [row("glass-1", on: alphaService, title: "jobs", isOpenHere: true, presence: .openHereAndElsewhere),
                    row("glass-2", on: alphaService, title: "build")]
        let found = grouped(here: [mine], windows, answers: [answer(alphaService, ["glass-1", "glass-2"], app: holding)],
                            rows: rows)
        #expect(listed(found, "alpha") == [
            "Home [laptopcomputer]: jobs",
            "Work [desktopcomputer]: jobs",
            "Desk [ipad]: jobs",
            "Ops [iphone]: jobs",
            "More [iphone]: build",
            "Lab [vision.pro]: jobs",
        ], "here first; then Macs, iPads, iPhones, Vision Pros; one device's in the layout's order; jobs in each")
        #expect(found["alpha"]?.first?.device.isHere == true)
    }

    @Test("A window across machines is a group under each, and Open opens every session it holds that runs")
    func acrossMachines() {
        let windows = [window(macWindow, "Work", on: "mac", deviceName: "Mac", tabs: [
            tab("jobs", in: macWindow, on: alphaService, session: "glass-1"),
            tab("server", in: macWindow, on: bravoService, session: "main"),
            tab("build", in: macWindow, on: alphaService, session: "glass-2"),
            tab("gone", in: macWindow, on: bravoService, session: "ended"),
        ])]
        let rows = [row("glass-1", on: alphaService, title: "jobs"), row("glass-2", on: alphaService, title: "build"),
                    row("main", on: bravoService, title: "server")]
        let found = grouped(windows, answers: [answer(alphaService, ["glass-1", "glass-2"]), answer(bravoService, ["main"])],
                            rows: rows)
        #expect(listed(found, "alpha") == ["Work [desktopcomputer]: jobs, build"], "an earlier build's Mac, by its name")
        #expect(listed(found, "bravo") == ["Work [desktopcomputer]: server"])
        #expect(found["bravo"]?.first?.opens.map(\.title) == ["jobs", "server", "build"], "its ended tab isn't opened")
    }

    @Test("This device's windows and sets: a tab by what shows it here, a set by its own entry")
    func hereWindows() {
        let tabHere = shown("terminal-tab:1", "logs", showing: "glass-3", on: alphaService)
        let set = shown("terminal:set", "Ops", showing: "glass-3", on: alphaService, tabs: [tabHere], window: "set")
        let macTerminal = shown("terminal-session:2", "ssh", showing: "main", on: bravoService)
        let local = row("glass-1", on: alphaService, title: "jobs", isOpenHere: true, presence: .openHere)
        let windows = [
            GlassLayoutSnapshot.Window(id: UUID(), name: "Ops", tabs: [
                .init(id: UUID(), title: "logs", endpointID: alphaService, tmuxSession: "glass-3", tmuxCreated: 100,
                      isShellHere: false, openSessionID: tabHere.id),
            ], openSessionID: set.id),
            GlassLayoutSnapshot.Window(id: UUID(), name: "Home", tabs: [
                .init(id: UUID(), title: "jobs", endpointID: alphaService, tmuxSession: "glass-1", tmuxCreated: 100,
                      isShellHere: false),
                .init(id: UUID(), title: "ssh", endpointID: bravoService, tmuxSession: nil, tmuxCreated: nil,
                      isShellHere: true, openSessionID: macTerminal.id),
                .init(id: UUID(), title: "zsh", endpointID: nil, tmuxSession: nil, tmuxCreated: nil, isShellHere: true),
            ]),
        ]
        // What the machines listed, the session the set shows among them by its own name there.
        let listedThere = [local, row("glass-3", on: alphaService, title: "release notes")]
        let found = grouped(here: windows, rows: [local], open: [set, macTerminal], running: listedThere)
        #expect(listed(found, "alpha") == ["Ops [laptopcomputer]: (here) logs", "Home [laptopcomputer]: jobs"])
        #expect(listed(found, "bravo") == ["Home [laptopcomputer]: (here) ssh"], "a terminal not in tmux, by its entry")
        #expect(found["alpha"]?.first?.openHere?.id == "terminal:set", "the set's own entry switches to it and ends it")
        #expect(found["alpha"]?.last?.openHere == nil)
        #expect(found["alpha"]?.allSatisfy { $0.opens.isEmpty } == true, "nothing of this device's to open here")
    }

    @Test("Another device's tab shown here too is listed as what shows it here")
    func shownHereInAnotherWindow() {
        let tabHere = shown("terminal-tab:1", "logs", showing: "glass-3", on: alphaService)
        let set = shown("terminal:set", "Ops", showing: "glass-3", on: alphaService, tabs: [tabHere], window: "set")
        let windows = [window(macWindow, "Work", on: "mac", deviceName: "Mac", kind: .macDesktop, tabs: [
            tab("logs", in: macWindow, on: alphaService, session: "glass-3"),
            tab("jobs", in: macWindow, on: alphaService, session: "glass-1"),
        ])]
        let jobs = row("glass-1", on: alphaService, title: "jobs")
        let found = grouped(windows, answers: [answer(alphaService, ["glass-1", "glass-3"])], rows: [jobs], open: [set])
        #expect(listed(found, "alpha") == ["Work [desktopcomputer]: (here) logs, jobs"])
        #expect(found["alpha"]?.first?.opens.map(\.title) == ["jobs"], "what's here already stays where it is")
    }

    @Test("One window on several devices, as its machines keep it: one group, each device's icon, here's name (D113)")
    func oneWindowOnSeveralDevices() {
        let shared = UUID(), headset = UUID()
        let tabHere = shown("terminal-tab:1", "logs", showing: "glass-3", on: alphaService)
        let set = shown("terminal:set", "Ops", showing: "glass-3", on: alphaService, tabs: [tabHere], window: "set")
        let mine = GlassLayoutSnapshot.Window(id: UUID(), name: "Ops", tabs: [
            .init(id: UUID(), title: "logs", endpointID: alphaService, tmuxSession: "glass-3", tmuxCreated: 100,
                  isShellHere: false, openSessionID: tabHere.id),
        ], openSessionID: set.id, sharedID: shared)
        func copies(named lab: String, _ work: String) -> [GlassLayoutWindowElsewhere] {
            [window(headset, lab, on: "vision", deviceName: "Vision Pro", kind: .visionPro, sharedID: shared, tabs: [
                tab("logs", in: headset, on: alphaService, session: "glass-3"),
                tab("jobs", in: headset, on: alphaService, session: "glass-1"),
            ]),
             window(macWindow, work, on: "mac", deviceName: "Workshop", kind: .macDesktop, sharedID: shared, tabs: [
                tab("logs", in: macWindow, on: alphaService, session: "glass-3"),
                tab("jobs", in: macWindow, on: alphaService, session: "glass-1"),
             ]),
             window(otherMacWindow, "Else", on: "mac", deviceName: "Workshop", kind: .macDesktop, tabs: [
                tab("jobs", in: otherMacWindow, on: alphaService, session: "glass-1"),
             ])]
        }
        let jobs = row("glass-1", on: alphaService, title: "jobs")
        let logs = row("glass-3", on: alphaService, title: "release notes", isOpenHere: true,
                       presence: .openHereAndElsewhere)
        let answers = [answer(alphaService, ["glass-1", "glass-3"])]
        let found = grouped(here: [mine], copies(named: "Lab", "Work"), answers: answers, rows: [jobs], open: [set],
                            running: [jobs, logs])
        #expect(listed(found, "alpha") == ["Ops [laptopcomputer]: (here) logs, jobs",
                                           "Else [desktopcomputer]: jobs"],
                "once, by this device's name, with what the others hold that it doesn't yet; a window apart stays apart")
        let group = found["alpha"]?.first
        #expect(group?.devices.map(\.symbolName) == ["laptopcomputer", "desktopcomputer", "vision.pro"])
        #expect(group?.openHere?.id == "terminal:set", "this device's: Show switches to it")
        #expect(group?.lines["terminal-tab:1"] == "app · main", "a tab open here has its machine's line, not its own")
        #expect(group?.opens.map(\.title) == ["jobs"])

        let elsewhere = grouped(copies(named: "Lab", "Work"), answers: answers, rows: [jobs, logs])
        #expect(listed(elsewhere, "alpha").first == "Work [desktopcomputer]: release notes, jobs",
                "not open here: named as the Mac names it")
        #expect(elsewhere["alpha"]?.first?.devices.map(\.symbolName) == ["desktopcomputer", "vision.pro"])
    }

    @Test("A window named only after its machine goes by its first session's name; a name given stays")
    func names() {
        let windows = [
            window(phoneSet, "Terminal on alpha", on: "iphone", deviceName: "iPhone", kind: .iPhone, tabs: [
                tab("Terminal on alpha", in: phoneSet, on: alphaService, session: "glass-1"),
                tab("build", in: phoneSet, on: alphaService, session: "glass-2"),
            ]),
            window(macWindow, "Local Projects", on: "mac", deviceName: "Mac", kind: .macDesktop, tabs: [
                tab("jobs", in: macWindow, on: alphaService, session: "glass-1"),
            ]),
        ]
        let rows = [row("glass-1", on: alphaService, title: "Glass Power Tools"), row("glass-2", on: alphaService)]
        let found = grouped(windows, answers: [answer(alphaService, ["glass-1", "glass-2"])], rows: rows)
        #expect(found["alpha"]?.map(\.name) == ["Local Projects", "Glass Power Tools"],
                "its first session as its row names it, never 'Terminal on' its machine")
        let isDefault: (String) -> Bool = { ["alpha", "Terminal on alpha"].contains($0) }
        #expect(GlassActiveLayout.name("Terminal on alpha", sessions: ["alpha", "phase"], namesOnlyByDefault: isDefault)
                == "phase", "the first that says more than its machine")
        #expect(GlassActiveLayout.name("alpha", sessions: ["alpha"], namesOnlyByDefault: isDefault) == "alpha",
                "nothing says more: as it is")
        #expect(GlassActiveLayout.name("Ops", sessions: ["phase"], namesOnlyByDefault: isDefault) == "Ops")
    }

    @Test("A shell not in tmux is listed, in its window, only while its Mac's app holds that window")
    func shellsNeedTheirApp() {
        let windows = [
            window(macWindow, "Work", on: "mac", deviceName: "Mac",
                   tabs: [tab("zsh", in: macWindow, on: nil, session: nil, shellOn: "mac")]),
            window(phoneSet, "Ops", on: "iphone", deviceName: "iPhone",
                   tabs: [tab("ssh", in: phoneSet, on: bravoService, session: nil, shellOn: "iphone")]),
        ]
        let holding = GlassAppPresence(device: "mac", windows: [macWindow], isRunning: true)
        let found = grouped(windows, answers: [answer(alphaService, [], app: holding), answer(bravoService, [])])
        #expect(listed(found, "alpha") == ["Work [desktopcomputer]: (shell) zsh"], "under the machine whose Mac holds it")
        #expect(found["bravo"] == nil)
        #expect(found["alpha"]?.first?.opens.isEmpty == true, "a shell is never opened elsewhere")
        if case .shell(let shell) = found["alpha"]?.first?.rows.first {
            #expect(shell.detail == "Not in tmux · Opens only on Mac")
        } else {
            Issue.record("no shell row")
        }
    }

    @Test("A machine that didn't answer says when it last did: today by the time, earlier by the date too")
    func lastAnswered() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 15)))
        let today = now.addingTimeInterval(-3600)
        let yesterday = now.addingTimeInterval(-86_400)
        let earlier = GlassShellModel.lastAnsweredSentence(today, now: now, calendar: calendar)
        #expect(earlier.hasPrefix("Last answered at ") && earlier.hasSuffix("."))
        #expect(earlier.contains(today.formatted(date: .omitted, time: .shortened)))
        let before = GlassShellModel.lastAnsweredSentence(yesterday, now: now, calendar: calendar)
        #expect(before.hasPrefix("Last answered on ") && before.contains(yesterday.formatted(date: .abbreviated, time: .omitted)))
    }

    // MARK: An agent's tabs under it

    /// The owner, 2026-12-23, on his Duo: "the Active view doesn't reliably show sub tabs. It does in the terminal tab
    /// list": a window open on the device had its tabs listed flat.
    @Test("A tab open here is listed under the tab whose agent opened it, as in its window's tab list")
    func openTabsUnderTheirAgent() {
        let lead = shown("tab:lead", "Release", showing: "glass-1", on: alphaService)
        let first = shown("tab:first", "Tests", showing: "glass-2", on: alphaService, lead: ("glass-1", 100))
        let last = shown("tab:last", "Notes", showing: "glass-3", on: alphaService, lead: ("glass-1", nil))
        let other = shown("tab:other", "logs", showing: "glass-4", on: alphaService)
        let later = shown("tab:later", "Old", showing: "glass-5", on: alphaService, lead: ("glass-1", 7))
        let away = shown("tab:away", "Away", showing: "glass-6", on: alphaService, lead: ("glass-9", 100))
        let rows: [GlassActiveGroup.Row] = [lead, first, last, other, later, away].map { .open($0) }
        let leads = GlassActiveGroup.leads(in: rows)
        #expect(leads == ["open:tab:first": "open:tab:lead", "open:tab:last": "open:tab:lead"],
                "not one whose agent's session was another by that name, or isn't in the window")
        let tree = rows.map { (id: $0.id, driver: leads[$0.id]) }
        #expect(rows.indices.map { GlassAgentTreeBranch.of($0, in: tree) } == [.trunk, .tee, .last, .none, .none, .none])
    }

    @Test("A tab open here goes under its agent's session where only that is running, and running rows keep theirs")
    func mixedTabsUnderTheirAgent() {
        let lead = row("glass-1", on: alphaService, title: "Release")
        let here = shown("tab:here", "Tests", showing: "glass-2", on: alphaService, lead: ("glass-1", 100))
        let running = GlassRunningSession(id: "worker", title: "Notes", subtitle: nil, symbolName: "terminal",
                                          endpointID: alphaService, isAttachedElsewhere: false, open: {}, takeOver: {},
                                          end: {}, lead: lead.id)
        let rows: [GlassActiveGroup.Row] = [.running(lead), .open(here), .running(running)]
        #expect(GlassActiveGroup.leads(in: rows) == ["open:tab:here": "running:\(lead.id)",
                                                     "running:worker": "running:\(lead.id)"])
    }

    @Test("Searching keeps an agent and the tabs it opened together, open here too")
    func searchKeepsOpenFamilies() {
        let rows: [GlassActiveGroup.Row] = [
            .open(shown("tab:lead", "Release", showing: "glass-1", on: alphaService)),
            .open(shown("tab:kid", "Tests", showing: "glass-2", on: alphaService, lead: ("glass-1", 100))),
            .open(shown("tab:other", "logs", showing: "glass-3", on: alphaService)),
        ]
        let machine = GlassActiveMachine(id: "alpha", name: "alpha", sessions: [],
                                         groups: [GlassActiveGroup(id: UUID(), name: "Ops", device: here, rows: rows)])
        func found(_ text: String) -> [String] {
            GlassActiveSearch(text).filter([machine]).flatMap(\.groups).flatMap(\.rows).map(\.title)
        }
        #expect(found("tests") == ["Release", "Tests"])
        #expect(found("release") == ["Release", "Tests"])
        #expect(found("logs") == ["logs"])
    }

    // MARK: What is listed apart, and a row's line

    @Test("What a window or set lists isn't listed apart; a set's own entry neither")
    func apart() {
        let jobs = row("glass-1", on: alphaService, title: "jobs")
        let detached = row("glass-2", on: alphaService, title: "scratch", presence: .detached)
        let set = GlassOpenSession(id: "terminal:set", title: "Ops", symbolName: "terminal", activate: {}, close: {},
                                   tabGroupID: "set")
        let database = GlassOpenSession(id: "database:orders", title: "orders", symbolName: "cylinder", activate: {},
                                        close: {})
        let machine = GlassActiveMachine(
            id: "alpha", name: "alpha", sessions: [set, database], running: [jobs, detached],
            groups: [GlassActiveGroup(id: UUID(), name: "Ops", device: here, rows: [.running(jobs)], openHere: set)])
        #expect(machine.runningApart.map(\.title) == ["scratch"])
        #expect(machine.openApart.map(\.title) == ["orders"])
    }

    @Test("A row's line: in a window or set, where it is and when used; apart, how it is open too")
    func rowLine() {
        #expect(row("a", on: alphaService, presence: .openElsewhere).line(inGroup: true) == "app · main",
                "its group says where it's open")
        #expect(row("a", on: alphaService, presence: .openHereAndElsewhere).line(inGroup: true) == "app · main")
        #expect(row("a", on: alphaService, presence: .detached).line(inGroup: false) == "app · main · Detached")
        #expect(row("a", on: alphaService, presence: .openElsewhere).line(inGroup: false) == "app · main · Open elsewhere",
                "attached somewhere no group stands for: a terminal outside Glass")
        #expect(row("a", on: alphaService, presence: .openHere).line(inGroup: false) == "app · main · Open here")
        #expect(row("a", on: alphaService, presence: .openHereAndElsewhere).line(inGroup: false)
                == "app · main · Open here and elsewhere")
        #expect(row("a", on: alphaService, presence: nil).line(inGroup: false) == "app · main",
                "a row that says nothing of where it's open keeps its line")
    }

    // MARK: What kind of device

    @Test("A device's kind is its record's; an earlier build's record is guessed from its name")
    func deviceKinds() {
        #expect(GlassDeviceKind(record: "macLaptop", name: "iPhone") == .macLaptop, "the record wins")
        #expect(GlassDeviceKind(record: nil, name: "iPhone") == .iPhone)
        #expect(GlassDeviceKind(record: nil, name: "Apple Vision Pro") == .visionPro)
        #expect(GlassDeviceKind(record: nil, name: "iPad Pro") == .iPad)
        #expect(GlassDeviceKind(record: nil, name: "MacBook Air") == .macLaptop)
        #expect(GlassDeviceKind(record: nil, name: "Mac Studio") == .macDesktop)
        #expect(GlassDeviceKind(record: "toaster", name: "Kitchen") == nil, "a kind it doesn't know, and a name that says none")
        #expect(GlassActiveDevice(id: "x", name: "Kitchen", kind: nil).symbolName == "display")
    }
}
