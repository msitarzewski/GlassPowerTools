//
//  MacScriptingTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  AppleScript (2026-12-03). The owner: "Can we take AppleScript instructions?"; his pick of three for which tabs a
//  script may type into: "Every tab, like Terminal". What must hold: the dictionary is valid and the Mac app declares
//  it; every word it shares with Terminal carries Terminal's code, read from Terminal's own dictionary; every word
//  reaches code that answers it; a tab's title, selection, screen, history, program and terminal device come from its
//  terminal; `do script` types the text and Return into a tab and says why when it can't; a new tab starts with one
//  line, in the window named or a new one; a tab whose closing would stop its work isn't closed. tmux is a stand-in
//  here: nothing reaches a real server, and nothing is typed into a real terminal.
//

#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import GlassTerminalEmulator
@testable import GlassTerminal

@MainActor
@Suite("AppleScript: Terminal's words, for every tab", .serialized)
struct MacScriptingTests {
    // MARK: The dictionary

    private static let project = URL(fileURLWithPath: #filePath)   // …/Tests/GlassTerminalTests/macOS/this file
        .deletingLastPathComponent()                                // …/macOS
        .deletingLastPathComponent()                                // …/GlassTerminalTests
        .deletingLastPathComponent()                                // …/Tests
        .deletingLastPathComponent()                                // the project
    private static let dictionaryURL = project.appendingPathComponent("Platforms/macOS/GlassPowerTools.sdef")
    private static let terminalDictionary = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app/Contents/Resources/Terminal.sdef")

    /// Ours, checked against Apple's sdef DTD as it is read.
    private func dictionary() throws -> XMLDocument {
        try XMLDocument(contentsOf: Self.dictionaryURL, options: [.documentValidate])
    }

    private func attribute(_ name: String, of node: XMLNode) -> String? {
        (node as? XMLElement)?.attribute(forName: name)?.stringValue
    }

    /// Name to code, for the nodes an XPath finds.
    private func codes(_ document: XMLDocument, _ path: String) throws -> [String: String] {
        var found: [String: String] = [:]
        for node in try document.nodes(forXPath: path) {
            guard let name = attribute("name", of: node), let code = attribute("code", of: node) else { continue }
            found[name] = code
        }
        return found
    }

    @Test("the dictionary is valid, and the Mac app declares it")
    func declared() throws {
        _ = try dictionary()
        let plist = try #require(NSDictionary(contentsOf: Self.project.appendingPathComponent("Platforms/macOS/Info.plist")))
        #expect(plist["NSAppleScriptEnabled"] as? Bool == true)
        #expect(plist["OSAScriptingDefinition"] as? String == Self.dictionaryURL.lastPathComponent)
    }

    /// A script run in a tab is the app's to macOS, which under the hardened runtime may ask to send Apple events only
    /// with the entitlement, and asks in the app's words; iTerm2 and Ghostty carry both (2026-12-03).
    @Test("a script run in a tab may ask to control apps, this one included, and the question says why")
    func scriptsInTabs() throws {
        let entitlements = try #require(NSDictionary(contentsOf: Self.project.appendingPathComponent("Platforms/macOS/macOS.entitlements")))
        #expect(entitlements["com.apple.security.automation.apple-events"] as? Bool == true)
        let plist = try #require(NSDictionary(contentsOf: Self.project.appendingPathComponent("Platforms/macOS/Info.plist")))
        let why = try #require(plist["NSAppleEventsUsageDescription"] as? String)
        #expect(why.contains("terminal tab"))
    }

    @Test("every word Terminal has too carries Terminal's code, read from Terminal's own dictionary")
    func terminalsCodes() throws {
        let ours = try dictionary()
        let terminal = try XMLDocument(contentsOf: Self.terminalDictionary, options: [])
        let commands = try codes(ours, "//command")
        let theirCommands = try codes(terminal, "//command")
        #expect(commands["do script"] != nil && commands["do script in new tab"] != nil)
        for (name, code) in commands {
            if let theirs = theirCommands[name] { #expect(code == theirs, "command \(name)") }
        }
        let classes = try codes(ours, "//class")
        let theirClasses = try codes(terminal, "//class")
        for (name, code) in classes {
            if let theirs = theirClasses[name] { #expect(code == theirs, "class \(name)") }
        }
        // The words a script for Terminal uses, each here and each with Terminal's code.
        let shared: [String: [String]] = [
            "tab": ["contents", "history", "busy", "processes", "selected", "custom title", "tty", "number of rows",
                    "number of columns"],
            "window": ["name", "id", "index", "bounds", "frontmost", "selected tab"],
        ]
        for (className, words) in shared {
            let mine = try codes(ours, "//class[@name='\(className)']/property")
            let theirs = try codes(terminal, "//class[@name='\(className)']/*[self::property or self::contents]")
            for word in words {
                #expect(mine[word] != nil, "\(className) has \(word)")
                #expect(mine[word] == theirs[word], "\(className) \(word): Terminal's code")
            }
        }
    }

    @Test("every word reaches code that answers it")
    func everyWordAnswered() throws {
        let ours = try dictionary()
        for node in try ours.nodes(forXPath: "//command/cocoa") {
            let name = try #require(attribute("class", of: node))
            let found = try #require(NSClassFromString(name) as? NSObject.Type, "command class \(name)")
            #expect(found.isSubclass(of: NSScriptCommand.self), "\(name) is a command")
        }
        for classNode in try ours.nodes(forXPath: "//class") {
            let cocoa = try classNode.nodes(forXPath: "cocoa").first
            let className = try #require(cocoa.flatMap { attribute("class", of: $0) })
            let found = try #require(NSClassFromString(className) as? NSObject.Type, "class \(className)")
            for word in try classNode.nodes(forXPath: "property | element") {
                // The application's name and version are AppKit's own.
                guard let key = try word.nodes(forXPath: "cocoa").first.flatMap({ attribute("key", of: $0) }) else { continue }
                #expect(found.instancesRespond(to: NSSelectorFromString(key)), "\(className) answers \(key)")
                if word.name == "property", attribute("access", of: word) != "r" {
                    let setter = "set" + key.prefix(1).uppercased() + key.dropFirst() + ":"
                    #expect(found.instancesRespond(to: NSSelectorFromString(setter)), "\(className) takes \(setter)")
                }
            }
            for method in try classNode.nodes(forXPath: "responds-to/cocoa") {
                let selector = try #require(attribute("method", of: method))
                #expect(found.instancesRespond(to: NSSelectorFromString(selector)), "\(className) answers \(selector)")
            }
        }
    }

    // MARK: The rig

    /// The stand-in tmux and app: what they were asked, and what they answer.
    final class Fake {
        var calls: [[String]] = []
        /// `#{pane_pid}\t#{pane_tty}\t#{pane_width}\t#{pane_height}`; nil, tmux not answering.
        var pane: String? = "1000\t/dev/ttys042\t120\t40"
        var capture: String? = "first  \nsecond\n\n\n"
        var history: String? = "older\n\nfirst\nsecond\n\n"
        var sendKeys = true
        var foreground: [pid_t: pid_t] = [:]
        var processesAsked: [String] = []
        var tickets: [String] = []
        var added: [MacWorkspaceTabRequest] = []
        var opened: [MacWorkspaceLaunchRequest] = []
        var closed: [(UUID, Set<UUID>)] = []
        /// Windows a new window request opened.
        var windows: [MacWorkspaceWindowController] = []
    }

    struct Rig {
        let scripting: MacScripting
        let window: MacWorkspaceWindowController
        let fake: Fake
        let defaults: UserDefaults

        /// Tabs 0 and 1 are in tmux (sessions s0 and s1); tab 2 is a terminal of this Mac's not kept in tmux.
        var inTmux: MacWorkspaceController { window.tabs[0] }
        var plain: MacWorkspaceController { window.tabs[2] }
    }

    private static func tmuxIntent(_ session: String) -> MacWorkspacePaneIntent {
        var intent = MacWorkspacePaneIntent.local
        intent.localTmuxSession = session
        return intent
    }

    private func withRig(_ body: (Rig) async throws -> Void) async throws {
        let suite = "MacScriptingTests.\(UUID())"
        let defaults = try #require(UserDefaults.forTest(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        // The tabs' sessions are running on a stand-in server: this Mac's is never asked.
        let server = MacLocalTmuxTests.FakeServer()
        server.running = ["s0", "s1"]
        let previous = MacLocalTmux.server
        MacLocalTmux.server = server.server
        defer { MacLocalTmux.server = previous }
        let window = MacWorkspaceWindowController(
            request: MacWorkspaceLaunchRequest(initialPaneIntent: Self.tmuxIntent("s0")), defaults: defaults)
        window.addTab(MacWorkspaceTabRequest(initialPaneIntent: Self.tmuxIntent("s1")))
        window.addTab(MacWorkspaceTabRequest(initialPaneIntent: .local))
        window.select(window.tabs[0].workspaceID)
        let fake = Fake()
        let scripting = MacScripting()
        scripting.windows = { [MacScripting.Shown(controller: window, window: nil)]
            + fake.windows.map { MacScripting.Shown(controller: $0, window: nil) } }
        scripting.servers = { [] }
        scripting.tmux = { arguments in
            fake.calls.append(arguments)
            switch arguments.first {
            case "display": return fake.pane
            case "capture-pane": return arguments.contains("-S") ? fake.history : fake.capture
            case "send-keys": return fake.sendKeys ? "" : nil
            default: return ""
            }
        }
        scripting.foregroundGroup = { fake.foreground[$0] }
        scripting.terminalDevice = { _ in nil }
        scripting.processNames = { terminal in
            fake.processesAsked.append(terminal)
            return ["zsh", "sleep"]
        }
        scripting.issueTicket = { command in
            fake.tickets.append(command)
            return UUID()
        }
        scripting.addTab = { windowID, request in
            fake.added.append(request)
            return windowID == window.windowID && window.addTab(request) != nil
        }
        scripting.openWindow = { request in
            fake.opened.append(request)
            fake.windows.append(MacWorkspaceWindowController(request: request, defaults: defaults))
        }
        scripting.closeTabs = { windowID, ids in
            fake.closed.append((windowID, ids))
            return true
        }
        scripting.pause = { _ in }
        scripting.sender = { "a test" }
        try await body(Rig(scripting: scripting, window: window, fake: fake, defaults: defaults))
    }

    // MARK: A tab's words

    @Test("custom title: the name given the tab, else the title it shows; set, it names the tab; empty gives the title back")
    func customTitle() async throws {
        try await withRig { rig in
            let tab = GlassScriptTab(rig.inTmux, scripting: rig.scripting)
            let own = tab.scriptCustomTitle
            #expect(own == MacWorkspaceTabNaming.tmuxDisplayName("s0"), "no name given: the title it shows")
            tab.setScriptCustomTitle("deploy")
            #expect(rig.inTmux.tabLabel == "deploy")
            #expect(tab.scriptCustomTitle == "deploy")
            tab.setScriptCustomTitle("  ")
            #expect(rig.inTmux.tabLabel == nil, "blank: the tab chooses its own title again")
            #expect(tab.scriptCustomTitle == own)
        }
    }

    @Test("selected: the tab its window shows; set, the window shows it; a window's selected tab the same, its own tabs only")
    func selection() async throws {
        try await withRig { rig in
            let window = GlassScriptWindow(MacScripting.Shown(controller: rig.window, window: nil), scripting: rig.scripting)
            #expect(window.scriptSelectedTab?.tab === rig.window.tabs[0])
            #expect(GlassScriptTab(rig.window.tabs[0], scripting: rig.scripting).scriptSelected)
            window.setScriptSelectedTab(GlassScriptTab(rig.window.tabs[1], scripting: rig.scripting))
            #expect(rig.window.selectedTabID == rig.window.tabs[1].workspaceID)
            #expect(!GlassScriptTab(rig.window.tabs[0], scripting: rig.scripting).scriptSelected)
            GlassScriptTab(rig.window.tabs[2], scripting: rig.scripting).setScriptSelected(NSNumber(value: true))
            #expect(rig.window.selectedTabID == rig.window.tabs[2].workspaceID)
            #expect(window.scriptTabs.map(\.tab.workspaceID) == rig.window.tabs.map(\.workspaceID), "its tabs, in order")
            let other = MacWorkspaceWindowController(request: MacWorkspaceLaunchRequest(), defaults: rig.defaults)
            window.setScriptSelectedTab(GlassScriptTab(other.tabs[0], scripting: rig.scripting))
            #expect(rig.window.selectedTabID == rig.window.tabs[2].workspaceID, "another window's tab: nothing changes")
        }
    }

    @Test("contents and history: tmux's for a tab in tmux, as text with a newline after each row")
    func screen() async throws {
        try await withRig { rig in
            let tab = GlassScriptTab(rig.inTmux, scripting: rig.scripting)
            #expect(tab.scriptContents == "first\nsecond\n")
            #expect(rig.fake.calls.last == ["capture-pane", "-p", "-J", "-t", "=s0:"])
            #expect(tab.scriptHistory == "older\n\nfirst\nsecond\n", "blank rows between kept")
            #expect(rig.fake.calls.last == ["capture-pane", "-p", "-J", "-S", "-", "-E", "-", "-t", "=s0:"],
                    "tmux's whole history")
            rig.fake.capture = nil
            #expect(tab.scriptContents == "", "tmux not answering, and no terminal here: nothing")
        }
        #expect(MacScripting.text([]) == "")
        #expect(MacScripting.text(["a \t", "", "b", " ", ""]) == "a\n\nb\n")
    }

    @Test("busy: a program other than the shell has the terminal; processes and tty: tmux's pane's; rows and columns too")
    func program() async throws {
        try await withRig { rig in
            let tab = GlassScriptTab(rig.inTmux, scripting: rig.scripting)
            rig.fake.foreground = [1000: 1000]
            #expect(!tab.scriptBusy, "the shell has it")
            rig.fake.foreground = [1000: 1234]
            #expect(tab.scriptBusy)
            rig.fake.foreground = [:]
            #expect(!tab.scriptBusy, "nothing known")
            #expect(tab.scriptTTY == "/dev/ttys042")
            #expect(tab.scriptProcesses == ["zsh", "sleep"])
            #expect(rig.fake.processesAsked == ["/dev/ttys042"])
            #expect(tab.scriptNumberOfColumns == 120 && tab.scriptNumberOfRows == 40)
            rig.fake.pane = nil
            rig.fake.foreground = [1000: 1234]
            #expect(tab.scriptTTY == nil && tab.scriptProcesses.isEmpty && !tab.scriptBusy, "tmux not answering")
            #expect(tab.scriptNumberOfRows == 0)
        }
        #expect(MacScripting.isShell("-zsh") && MacScripting.isShell("/bin/bash") && !MacScripting.isShell("claude"))
    }

    // MARK: do script

    @Test("do script types the text and Return into a tab in tmux, as typed; empty text types nothing")
    func typing() async throws {
        try await withRig { rig in
            #expect(rig.scripting.type("echo hi", into: rig.inTmux) == nil)
            #expect(rig.fake.calls == [["send-keys", "-t", "=s0:", "-l", "--", "echo hi"],
                                       ["send-keys", "-t", "=s0:", "Enter"]])
            rig.fake.calls = []
            #expect(rig.scripting.type("", into: rig.inTmux) == nil)
            #expect(rig.fake.calls.isEmpty)
            rig.fake.sendKeys = false
            let ended = try #require(rig.scripting.type("echo hi", into: rig.inTmux))
            #expect(ended.contains("has ended"))
        }
    }

    @Test("what a terminal can't take, or a tab with no terminal yet: refused, saying why")
    func typingRefused() async throws {
        try await withRig { rig in
            let nul = try #require(rig.scripting.type("a\u{0}b", into: rig.inTmux))
            #expect(nul.contains("NUL"))
            let long = String(repeating: "x", count: SwiftTermPastePolicy.maximumPayloadBytes + 1)
            let tooLong = try #require(rig.scripting.type(long, into: rig.inTmux))
            #expect(tooLong.contains("KB"))
            #expect(rig.fake.calls.isEmpty, "nothing typed")
            let none = try #require(rig.scripting.type("ls", into: rig.plain))
            #expect(none.contains("no terminal running yet"))
        }
        #expect(MacScripting.refusal(typing: "make deploy") == nil)
    }

    // MARK: do script in new tab

    @Test("a new tab: in the window named, starting with its one line; the tab once it's there")
    func newTab() async throws {
        try await withRig { rig in
            guard case .tab(let tab) = await rig.scripting.openTab(running: "make deploy", in: rig.window.windowID) else {
                Issue.record("no tab")
                return
            }
            let request = try #require(rig.fake.added.last)
            #expect(tab.workspaceID == request.workspaceID)
            #expect(rig.window.tabs.contains { $0 === tab })
            #expect(rig.fake.tickets == ["make deploy"])
            #expect(request.startupTicketID != nil, "started with its command, as a .command file is")
            guard case .tab = await rig.scripting.openTab(running: "  ", in: rig.window.windowID) else {
                Issue.record("no tab")
                return
            }
            #expect(rig.fake.tickets == ["make deploy"], "nothing to run: no ticket")
            #expect(rig.fake.added.last?.startupTicketID == nil)
        }
    }

    @Test("a new tab: with no window named, a new window; the tab once it opens, or why not")
    func newWindow() async throws {
        try await withRig { rig in
            guard case .tab(let tab) = await rig.scripting.openTab(running: "top", in: nil) else {
                Issue.record("no tab")
                return
            }
            let request = try #require(rig.fake.opened.last)
            #expect(tab.workspaceID == request.workspaceID)
            #expect(request.startupTicketID != nil)
            rig.scripting.openWindow = { _ in }
            rig.scripting.openWait = .zero
            guard case .refused(let why) = await rig.scripting.openTab(running: nil, in: nil) else {
                Issue.record("a tab from a window that never opened")
                return
            }
            #expect(why.contains("didn't open"))
        }
    }

    @Test("a new tab starts with one line of at most 4 KB, and a full window says so; nothing opens then")
    func newTabRefused() async throws {
        try await withRig { rig in
            let before = rig.window.tabs.count
            guard case .refused(let lines) = await rig.scripting.openTab(running: "cd /tmp\nls", in: rig.window.windowID) else {
                Issue.record("two lines opened a tab")
                return
            }
            #expect(lines.contains("one line"))
            let long = String(repeating: "x", count: TerminalStartupCommandTicket.maximumCommandBytes + 1)
            guard case .refused(let size) = await rig.scripting.openTab(running: long, in: rig.window.windowID) else {
                Issue.record("a command over 4 KB opened a tab")
                return
            }
            #expect(size.contains("KB"))
            #expect(rig.fake.tickets.isEmpty && rig.fake.added.isEmpty && rig.window.tabs.count == before)
            rig.scripting.addTab = { _, _ in false }
            guard case .refused(let full) = await rig.scripting.openTab(running: "ls", in: rig.window.windowID) else {
                Issue.record("a full window took a tab")
                return
            }
            #expect(full.contains("as many tabs"))
        }
    }

    // MARK: close, and finding tabs

    @Test("close: a tab in tmux closes as Close Tab closes it; one whose closing would stop its work is refused")
    func closing() async throws {
        try await withRig { rig in
            #expect(rig.scripting.close(rig.inTmux) == nil)
            #expect(rig.fake.closed.count == 1)
            #expect(rig.fake.closed.first?.0 == rig.window.windowID)
            #expect(rig.fake.closed.first?.1 == [rig.inTmux.workspaceID])
            // A shell of this Mac's not kept in tmux ends with its tab.
            let pane = try #require(rig.plain.focusedPaneID)
            _ = try #require(rig.plain.localRuntime(for: pane))
            let refusal = try #require(rig.scripting.close(rig.plain))
            #expect(refusal.contains("would stop"))
            #expect(rig.fake.closed.count == 1, "not closed")
        }
    }

    @Test("a tab is found by its id in whichever window holds it")
    func findById() async throws {
        try await withRig { rig in
            guard case .tab(let tab) = await rig.scripting.openTab(running: nil, in: nil) else {
                Issue.record("no tab")
                return
            }
            #expect(rig.scripting.tab(id: tab.workspaceID) === tab)
            #expect(rig.scripting.window(holding: tab)?.controller === rig.fake.windows.first)
            #expect(rig.scripting.tab(id: UUID()) == nil)
            #expect(GlassScriptTab(tab, scripting: rig.scripting).uniqueID == tab.workspaceID.uuidString)
        }
    }

    /// The dictionary loaded into Cocoa scripting as the app's is, so its classes and keys are known here. The public
    /// `loadSuites(from:)` reads only the old `.scriptSuite` files; AppKit reads a main bundle's sdef with
    /// `_loadSuitesFromSDEFData:bundle:`, used here, in a test only (registry-probe, 2026-12-03).
    private static let dictionaryLoaded: Bool = {
        let registry = NSScriptSuiteRegistry.shared()
        let loader = NSSelectorFromString("_loadSuitesFromSDEFData:bundle:")
        guard registry.suiteNames.contains("Terminal Suite") || registry.responds(to: loader),
              let data = try? Data(contentsOf: dictionaryURL) else { return false }
        if !registry.suiteNames.contains("Terminal Suite") { _ = registry.perform(loader, with: data as NSData, with: Bundle.main) }
        return NSScriptClassDescription(for: GlassScriptTab.self) != nil
    }()

    /// The macOS VM, 2026-12-03: the commands answered with a tab's specifier, AppKit asked it for its own specifier to
    /// make the reply, got none and raised an exception, which ended the app when a new tab was answered.
    @Test("a command answers with the tab, which a reply can name: its id, in the application's tabs")
    func replyNamesTheTab() async throws {
        try #require(Self.dictionaryLoaded, "the dictionary loads into Cocoa scripting")
        try await withRig { rig in
            let reply = rig.scripting.reply(rig.inTmux)
            let specifier = try #require(reply.objectSpecifier as? NSUniqueIDSpecifier)
            #expect(specifier.key == "glassScriptTabs")
            #expect(specifier.uniqueID as? String == rig.inTmux.workspaceID.uuidString)
            #expect(specifier.descriptor != nil, "as an Apple event's reply holds it")
            let window = GlassScriptWindow(MacScripting.Shown(controller: rig.window, window: nil), scripting: rig.scripting)
            #expect((window.objectSpecifier as? NSUniqueIDSpecifier)?.key == "glassScriptWindows")
        }
    }

    private static func code(_ text: String) -> FourCharCode {
        text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) }
    }

    /// A command as an Apple event makes it: from the loaded dictionary's description of it.
    private func command(_ eventClass: String, _ eventID: String) throws -> NSScriptCommand {
        let description = try #require(NSScriptSuiteRegistry.shared()
            .commandDescription(withAppleEventClass: Self.code(eventClass), andAppleEventCode: Self.code(eventID)))
        return description.createCommandInstance()
    }

    @Test("do script in a tab, or in a window for the tab it shows: typed there, answered with that tab, named in the reply")
    func doScriptAnswers() async throws {
        try #require(Self.dictionaryLoaded, "the dictionary loads into Cocoa scripting")
        try await withRig { rig in
            let command = try command("core", "dosc")
            #expect(command is GlassDoScriptCommand)
            command.directParameter = "make deploy"
            command.arguments = ["Target": GlassScriptTab(rig.window.tabs[1], scripting: rig.scripting)]
            let answer = try #require(rig.scripting.doScript(command) as? GlassScriptTab)
            #expect(answer.tab === rig.window.tabs[1])
            #expect(answer.objectSpecifier?.descriptor != nil, "what AppKit makes the reply from")
            #expect(rig.fake.calls.first == ["send-keys", "-t", "=s1:", "-l", "--", "make deploy"])
            rig.fake.calls = []
            rig.window.select(rig.window.tabs[1].workspaceID)
            command.arguments = ["Target": GlassScriptWindow(MacScripting.Shown(controller: rig.window, window: nil),
                                                             scripting: rig.scripting)]
            let shown = try #require(rig.scripting.doScript(command) as? GlassScriptTab)
            #expect(shown.tab === rig.window.tabs[1], "a window: the tab it shows")
            #expect(rig.fake.calls.first?.prefix(3) == ["send-keys", "-t", "=s1:"])
            rig.fake.sendKeys = false
            #expect(rig.scripting.doScript(command) == nil)
            #expect(command.scriptErrorNumber == -10_000)
            #expect(command.scriptErrorString?.contains("has ended") == true, "the reason, shown by AppleScript")
        }
    }

    @Test("a command that opened a tab answers with it, named in the reply; one that couldn't, with why")
    func newTabAnswers() async throws {
        try #require(Self.dictionaryLoaded, "the dictionary loads into Cocoa scripting")
        try await withRig { rig in
            let command = try command("trmx", "dstb")
            #expect(command is GlassDoScriptInNewTabCommand)
            let answer = try #require(rig.scripting.answer(.tab(rig.inTmux), to: command) as? GlassScriptTab)
            #expect(answer.tab === rig.inTmux)
            #expect(answer.objectSpecifier?.descriptor != nil, "what AppKit makes the reply from")
            #expect(rig.scripting.answer(.refused("Not now."), to: command) == nil)
            #expect(command.scriptErrorNumber == -10_000 && command.scriptErrorString == "Not now.")
        }
    }

    @Test("bounds: left, top, right and bottom from the main screen's top left, and back")
    func bounds() {
        let frame = NSRect(x: 100, y: 150, width: 800, height: 600)
        #expect(GlassScriptWindow.bounds(of: frame, screenTop: 1_000) == [100, 250, 900, 850])
        #expect(GlassScriptWindow.frame(of: [100, 250, 900, 850], screenTop: 1_000) == frame)
        #expect(GlassScriptWindow.frame(of: [10, 10, 5, 20], screenTop: 1_000) == nil, "right of left")
        #expect(GlassScriptWindow.frame(of: [10, 10, 20], screenTop: 1_000) == nil)
    }

    @Test("the process table: no terminal for no process, no processes on what is no terminal")
    func processTable() {
        #expect(TerminalProcessTable.terminalDevice(of: -1) == nil)
        #expect(TerminalProcessTable.processNames(onTerminal: "/no/such/terminal").isEmpty)
        #expect(TerminalProcessTable.processNames(onTerminal: "/etc/hosts").isEmpty, "a file")
        // A file's device number is 0, the console's: only a character device is a terminal's.
        #expect(TerminalProcessTable.device(ofTerminal: "/etc/hosts") == nil)
        #expect(TerminalProcessTable.device(ofTerminal: "/dev/null") != nil, "a character device")
    }
}
#endif
