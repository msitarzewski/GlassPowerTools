//
//  MacGlassAgentToolsTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  glass's tools in each agent (agent tabs, phase 3), and the notice an allowed tab shows when its agent can't use
//  glass. What must hold: each agent is given `glass mcp` by its own `mcp add`, by glass's full path, and a wait no
//  longer than that agent lets a tool call run; whether it has them is read from where it keeps its servers, never
//  assumed from a command's exit; when they were added is kept, so an agent that started before is told to restart;
//  a tab says nothing unless it is allowed and its agent can't use glass. No agent is run here: a stand-in plays each.
//

#if os(macOS)
import Foundation
import Testing
import GlassTerminalHost
@testable import GlassTerminal

@MainActor
@Suite("glass's tools in agents, and an allowed tab's notice", .serialized)
struct MacGlassAgentToolsTests {
    static let path = "/Users/me/Library/Application Support/Glass Power Tools/agent-tabs/bin/glass"

    // MARK: Each agent's words

    @Test("each agent's mcp add and remove, glass by its full path, its own longest wait (none for Claude Code)")
    func arguments() {
        #expect(MacGlassAgent.claudeCode.addArguments(command: Self.path)
                == ["mcp", "add", "--scope", "user", "glass", "--", Self.path, "mcp"])
        #expect(MacGlassAgent.codex.addArguments(command: Self.path)
                == ["mcp", "add", "glass", "--", Self.path, "mcp", "--longest-wait", "240"])
        #expect(MacGlassAgent.antigravity.addArguments(command: Self.path)
                == ["mcp", "add", "glass", "--", Self.path, "mcp", "--longest-wait", "55"])
        #expect(MacGlassAgent.pi.addArguments(command: Self.path)
                == ["mcp", "add", "glass", "--", Self.path, "mcp", "--longest-wait", "55"])
        #expect(MacGlassAgent.claudeCode.removeArguments == ["mcp", "remove", "--scope", "user", "glass"])
        #expect(MacGlassAgent.antigravity.removeArguments == ["mcp", "remove", "glass"])
        #expect(MacGlassAgent.allCases.map(\.command) == ["claude", "codex", "agy", "pi"])
        #expect(MacGlassAgent(.openCode) == nil, "OpenCode's service names no tab: it keeps the command")
        #expect(MacGlassAgent(.antigravity) == .antigravity)
    }

    @Test("where each keeps its servers; Codex's home where CODEX_HOME puts it")
    func configurations() {
        let home = URL(fileURLWithPath: "/Users/me")
        #expect(MacGlassAgent.claudeCode.configuration(home: home).path == "/Users/me/.claude.json")
        #expect(MacGlassAgent.codex.configuration(home: home).path == "/Users/me/.codex/config.toml")
        #expect(MacGlassAgent.codex.configuration(home: home, environment: ["CODEX_HOME": "/x/codex"]).path
                == "/x/codex/config.toml")
        #expect(MacGlassAgent.antigravity.configuration(home: home).path == "/Users/me/.gemini/config/mcp_config.json")
        #expect(MacGlassAgent.pi.configuration(home: home).path == "/Users/me/.pi/agent/mcp.json")
    }

    // MARK: Reading their lists

    private func json(_ servers: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: ["numStartups": 3, "mcpServers": servers])
    }

    @Test("JSON lists: absent, this app's glass, or another glass (another path, or not run as mcp)")
    func jsonRegistration() {
        for agent in [MacGlassAgent.claudeCode, .antigravity, .pi] {
            #expect(agent.registration(in: nil, command: Self.path) == .absent)
            #expect(agent.registration(in: Data("{}".utf8), command: Self.path) == .absent)
            #expect(agent.registration(in: json(["rea": ["command": "rea"]]), command: Self.path) == .absent)
            #expect(agent.registration(in: json(["glass": ["command": Self.path, "args": ["mcp", "--longest-wait", "55"]]]),
                                       command: Self.path) == .added)
            // Claude Code's as Settings adds it now, and as it did before (its longest wait since read from Claude Code).
            #expect(agent.registration(in: json(["glass": ["command": Self.path, "args": ["mcp"]]]), command: Self.path)
                    == .added)
            #expect(agent.registration(in: json(["glass": ["command": Self.path, "args": ["mcp", "--longest-wait", "240"]]]),
                                       command: Self.path) == .added)
            #expect(agent.registration(in: json(["glass": ["command": "/Applications/Old.app/glass", "args": ["mcp"]]]),
                                       command: Self.path) == .elsewhere)
            #expect(agent.registration(in: json(["glass": ["command": Self.path, "args": ["list"]]]),
                                       command: Self.path) == .elsewhere)
            #expect(agent.registration(in: Data("not json".utf8), command: Self.path) == .absent)
        }
    }

    @Test("Codex's TOML: its table, quoted or not, up to the next; strings basic or literal; comments")
    func tomlRegistration() {
        let added = """
            model = "gpt"
            [mcp_servers.playwright]
            command = "npx"
            args = ["@playwright/mcp@latest"]

            [mcp_servers.glass] # added by Glass Power Tools
            command = "\(Self.path)"
            args = ["mcp", "--longest-wait", "240"]

            [mcp_servers.glass.env]
            X = "1"

            [mcp_servers.chrome-devtools]
            command = "npx"
            args = ["chrome-devtools-mcp@latest"]
            """
        #expect(MacGlassAgent.codex.registration(in: Data(added.utf8), command: Self.path) == .added)
        let quoted = "[mcp_servers.\"glass\"]\ncommand = '\(Self.path)'\nargs = [ 'mcp' ]\n"
        #expect(MacGlassAgent.codex.registration(in: Data(quoted.utf8), command: Self.path) == .added)
        let other = "[mcp_servers.glass]\ncommand = \"/elsewhere/glass\"\nargs = [\"mcp\"]\n"
        #expect(MacGlassAgent.codex.registration(in: Data(other.utf8), command: Self.path) == .elsewhere)
        // Another table's command isn't glass's.
        let none = "[mcp_servers.glassy]\ncommand = \"\(Self.path)\"\nargs = [\"mcp\"]\n[mcp_servers.glass2]\n"
        #expect(MacGlassAgent.codex.registration(in: Data(none.utf8), command: Self.path) == .absent)
        #expect(MacGlassAgent.tomlString(#""a \"b\" \\c" # x"#) == #"a "b" \c"#)
        #expect(MacGlassAgent.tomlString("'C:\\no\\escapes'") == "C:\\no\\escapes")
        #expect(MacGlassAgent.tomlString("[1]") == nil)
    }

    // MARK: Adding and removing

    /// A home of its own, and a stand-in for each agent's command that writes its list as the agent would.
    nonisolated final class Agents: @unchecked Sendable {
        let lock = NSLock()
        var runs: [(String, [String])] = []
        /// Whether a stand-in's `mcp add` writes glass into its list.
        var adds = true
        /// Removed, home and all, when the test lets go of these.
        let temporary = TestScratch("agent-tools")
        let home: URL

        init() throws {
            home = try temporary.folder()
        }

        func write(_ agent: MacGlassAgent, glass command: String?) {
            let file = agent.configuration(home: home)
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let text: String
            if agent == .codex {
                text = command.map { "[mcp_servers.glass]\ncommand = \"\($0)\"\nargs = [\"mcp\"]\n" } ?? "model = \"x\"\n"
            } else {
                let servers: [String: Any] = command.map { ["glass": ["command": $0, "args": ["mcp"]]] } ?? [:]
                text = String(decoding: try! JSONSerialization.data(withJSONObject: ["mcpServers": servers]), as: UTF8.self)
            }
            try? text.write(to: file, atomically: true, encoding: .utf8)
        }

        func run(_ executable: String, _ arguments: [String]) -> (output: String, status: Int32?) {
            let agent = MacGlassAgent(rawValue: (executable as NSString).lastPathComponent)!
            lock.withLock { runs.append((agent.command, arguments)) }
            if arguments.starts(with: ["mcp", "add"]) {
                guard adds else { return ("Error: config is read-only\n", 1) }
                write(agent, glass: arguments[arguments.firstIndex(of: "--")! + 1])
            } else if arguments.starts(with: ["mcp", "remove"]) {
                write(agent, glass: nil)
            }
            return ("", 0)
        }
    }

    private func tools(_ agents: Agents, found: Set<String> = ["claude", "codex", "agy", "pi"],
                       defaults: UserDefaults) -> MacGlassAgentTools {
        let tools = MacGlassAgentTools()
        tools.home = agents.home
        tools.defaults = defaults
        tools.commandPath = { Self.path }
        tools.installCommand = {}
        tools.locate = { command, _ in found.contains(command) ? "/stand-in/\(command)" : nil }
        tools.runCommand = { executable, arguments, _ in agents.run(executable, arguments) }
        tools.now = { Date(timeIntervalSince1970: 5_000) }
        return tools
    }

    private func freshDefaults() -> UserDefaults {
        let name = "glass-tools-tests-\(UUID().uuidString)"
        return UserDefaults.forTest(suiteName: name)!
    }

    @Test("add: the agent's own mcp add, seen in its list, and when; remove takes it away and forgets when")
    func addAndRemove() async throws {
        let agents = try Agents()
        let tools = tools(agents, defaults: freshDefaults())
        await tools.refresh()
        #expect(tools.statuses[.antigravity] == .init(executable: "/stand-in/agy", registration: .absent))

        await tools.add(.antigravity)
        #expect(agents.runs.map(\.0) == ["agy"], "no remove before adding to a list without glass")
        #expect(agents.runs.last?.1 == MacGlassAgent.antigravity.addArguments(command: Self.path))
        #expect(tools.statuses[.antigravity]?.registration == .added)
        #expect(tools.addedAt(.antigravity) == Date(timeIntervalSince1970: 5_000))
        #expect(tools.problems[.antigravity] == nil)

        await tools.remove(.antigravity)
        #expect(agents.runs.last?.1 == ["mcp", "remove", "glass"])
        #expect(tools.statuses[.antigravity]?.registration == .absent)
        #expect(tools.addedAt(.antigravity) == nil)
    }

    @Test("another glass is removed first, then this app's added")
    func replace() async throws {
        let agents = try Agents()
        agents.write(.claudeCode, glass: "/Applications/Old.app/glass")
        let tools = tools(agents, defaults: freshDefaults())
        await tools.add(.claudeCode)
        #expect(agents.runs.map(\.1) == [MacGlassAgent.claudeCode.removeArguments,
                                         MacGlassAgent.claudeCode.addArguments(command: Self.path)])
        #expect(tools.statuses[.claudeCode]?.registration == .added)
    }

    @Test("an add the list doesn't show is a problem, in the agent's words and the command to run by hand")
    func failed() async throws {
        let agents = try Agents()
        agents.adds = false
        let tools = tools(agents, defaults: freshDefaults())
        await tools.add(.codex)
        #expect(tools.statuses[.codex]?.registration == .absent)
        #expect(tools.addedAt(.codex) == nil)
        let problem = tools.problems[.codex] ?? ""
        #expect(problem.hasPrefix("Couldn't add glass's tools to Codex (Error: config is read-only)."))
        #expect(problem.hasSuffix("codex mcp add glass -- '\(Self.path)' mcp --longest-wait 240"))
    }

    @Test("an agent not on this Mac: said so, nothing run")
    func notFound() async throws {
        let agents = try Agents()
        let tools = tools(agents, found: ["claude"], defaults: freshDefaults())
        await tools.add(.pi)
        #expect(agents.runs.isEmpty)
        #expect(tools.problems[.pi] == "Pi wasn't found on this Mac (its pi command).")
    }

    // MARK: The tab's notice

    private let started = Date(timeIntervalSince1970: 1_000)
    private let added = MacGlassAgentTools.Status(executable: "/x/agy", registration: .added)

    @Test("nothing unless allowed, not a worker, and running an agent; nothing before the lists are read")
    func noticeQuiet() {
        func notice(allowed: Bool = true, worker: Bool = false, agent: TerminalAgent? = .antigravity,
                    status: MacGlassAgentTools.Status? = nil) -> MacGlassToolsNotice? {
            MacGlassToolsNotice.of(allowed: allowed, isWorker: worker, agent: agent, started: started,
                                   status: status ?? MacGlassAgentTools.Status(executable: "/x", registration: .absent),
                                   addedAt: nil, beganWithoutCommand: { true })
        }
        #expect(notice() == .notAdded(.antigravity))
        #expect(notice(allowed: false) == nil)
        #expect(notice(worker: true) == nil)
        #expect(notice(agent: nil) == nil)
        #expect(MacGlassToolsNotice.of(allowed: true, isWorker: false, agent: .codex, started: started, status: nil,
                                       addedAt: nil, beganWithoutCommand: { true }) == nil)
    }

    @Test("an agent that started before its tools were added restarts; one after, or added before Glass looked, is fine")
    func noticeRestart() {
        func notice(addedAt: Date?, started: Date?) -> MacGlassToolsNotice? {
            MacGlassToolsNotice.of(allowed: true, isWorker: false, agent: .antigravity, started: started,
                                   status: added, addedAt: addedAt, beganWithoutCommand: { true })
        }
        #expect(notice(addedAt: started + 60, started: started) == .restart(.antigravity))
        #expect(notice(addedAt: started - 60, started: started) == nil)
        #expect(notice(addedAt: nil, started: started) == nil)
        #expect(notice(addedAt: started + 60, started: nil) == nil)
        let elsewhere = MacGlassAgentTools.Status(executable: "/x", registration: .elsewhere)
        #expect(MacGlassToolsNotice.of(allowed: true, isWorker: false, agent: .claudeCode, started: started,
                                       status: elsewhere, addedAt: nil, beganWithoutCommand: { false })
                == .notAdded(.claudeCode))
    }

    @Test("an agent without glass's tools: only in a tab whose shell has no glass on its PATH")
    func noticeNoCommand() {
        var asked = 0
        func notice(lacks: Bool) -> MacGlassToolsNotice? {
            MacGlassToolsNotice.of(allowed: true, isWorker: false, agent: .openCode, started: started, status: nil,
                                   addedAt: nil, beganWithoutCommand: { asked += 1; return lacks })
        }
        #expect(notice(lacks: true) == .noCommand(.openCode))
        #expect(notice(lacks: false) == nil)
        #expect(asked == 2)
        _ = MacGlassToolsNotice.of(allowed: true, isWorker: false, agent: .antigravity, started: started, status: added,
                                   addedAt: nil, beganWithoutCommand: { asked += 1; return true })
        #expect(asked == 2, "tmux isn't asked for an agent with tools")
    }

    @Test("the notice's words name the agent and what to do")
    func noticeWords() {
        #expect(MacGlassToolsNotice.restart(.antigravity).words
                == "Antigravity CLI started before it had glass's tools. Quit it and start it again in this tab.")
        #expect(MacGlassToolsNotice.notAdded(.codex).words
                == "Codex can't open or drive tabs yet: it doesn't have glass's tools.")
        #expect(MacGlassToolsNotice.noCommand(.openCode).words.contains("opencode here can't find glass"))
    }

    // MARK: Where a new tab starts

    @Test("open's folder: as asked, a relative one from the asking tab's, else the asking tab's")
    func folder() {
        #expect(MacAgentTabs.folder("/abs", tab: "/work") == "/abs")
        #expect(MacAgentTabs.folder("sub/dir", tab: "/work/app") == "/work/app/sub/dir")
        #expect(MacAgentTabs.folder("../other", tab: "/work/app") == "/work/other")
        #expect(MacAgentTabs.folder(nil, tab: "/work") == "/work")
        #expect(MacAgentTabs.folder("sub", tab: nil) == "sub")
    }

    @Test("a pane's program's start: none for a shell at its prompt")
    func programStarted() {
        #expect(MacLocalTmux.foregroundStarted(program: "zsh", shell: getpid()) == nil)
        #expect(MacLocalTmux.foregroundStarted(program: "-zsh", shell: getpid()) == nil)
        #expect(MacLocalTmux.foregroundStarted(program: nil, shell: getpid()) == nil)
        #expect(MacLocalTmux.foregroundStarted(program: "agy", shell: nil) == nil)
    }
}
#endif
