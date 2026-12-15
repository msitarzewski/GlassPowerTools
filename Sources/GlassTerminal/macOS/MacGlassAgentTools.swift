//
//  MacGlassAgentTools.swift
//  Glass Power Tools — GlassTerminal (macOS)
//
//  glass's tools in the agents on this Mac (agent tabs, phase 3: `tasks/2026-11/2026-11-27_agent-tabs.md`). The owner,
//  2026-11-30, after an Antigravity in an allowed tab, restarted, still knew nothing of glass: "the mcp route is the
//  right one, and it can use the glass binary in the default location without the alias". Each agent is given
//  `glass mcp` (`AgentTabsMCP`) by its own `mcp add`, run by glass's full path in the app's folder, so the agent sees
//  glass's tools whenever it starts, in any tab, old or new. The tools do nothing outside a tab whose Allow
//  Coordination is on. Added only when the person asks, in Settings or on a tab's notice; taken away with Remove.
//  Whether an agent has them is read from where it keeps its MCP servers, never written here.
//

#if os(macOS)
import Foundation
import os
import SwiftUI
import GlassLayers
import GlassTerminalEmulator
import GlassTerminalHost

/// An agent glass's tools can be added to: its command, and its own words for adding and removing an MCP server.
/// OpenCode isn't one: run as its background service (`opencode serve`), it starts MCP servers there, for every tab
/// alike, and names no tab in a call; its agents keep the `glass` command.
nonisolated enum MacGlassAgent: String, CaseIterable, Identifiable, Sendable {
    case claudeCode = "claude"
    case codex
    case antigravity = "agy"
    case pi

    var id: String { rawValue }
    /// The command the agent is run by.
    var command: String { rawValue }

    var agent: TerminalAgent {
        switch self {
        case .claudeCode: .claudeCode
        case .codex: .codex
        case .antigravity: .antigravity
        case .pi: .pi
        }
    }

    var name: String { agent.displayName }

    init?(_ agent: TerminalAgent) {
        guard let found = Self.allCases.first(where: { $0.agent == agent }) else { return nil }
        self = found
    }

    /// The server's name in the agent's list (Claude Code shows its tools as `mcp__glass__open_tab`).
    static let serverName = "glass"

    /// The longest one `wait_for_tabs` call waits, under the agent's own limit for a tool call: Codex 0.172 allows 300
    /// seconds (`DEFAULT_TOOL_TIMEOUT`); Antigravity's and Pi's weren't found, so theirs is short. A longer wait is
    /// asked again (`AgentTabsMCP`). None for Claude Code: the server reads its limit from Claude Code's environment and
    /// waits as long as asked (`AgentTabsMCP.longestWait`); the 240 registered for it before then doesn't apply.
    var longestWait: Int? {
        switch self {
        case .claudeCode: nil
        case .codex: 240
        case .antigravity, .pi: 55
        }
    }

    /// What the agent runs: `glass mcp`, by its full path.
    func server(command path: String) -> [String] {
        [path, "mcp"] + (longestWait.map { ["--longest-wait", String($0)] } ?? [])
    }

    /// Its `mcp add`: options before the name, the server's words after `--`. Claude Code's into its user list, which
    /// every project reads.
    func addArguments(command path: String) -> [String] {
        let scope = self == .claudeCode ? ["--scope", "user"] : []
        return ["mcp", "add"] + scope + [Self.serverName, "--"] + server(command: path)
    }

    var removeArguments: [String] {
        let scope = self == .claudeCode ? ["--scope", "user"] : []
        return ["mcp", "remove"] + scope + [Self.serverName]
    }

    /// Where it keeps its MCP servers.
    func configuration(home: URL, environment: [String: String] = [:]) -> URL {
        switch self {
        case .claudeCode:
            return home.appendingPathComponent(".claude.json")
        case .codex:
            let codexHome = environment["CODEX_HOME"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
                ?? home.appendingPathComponent(".codex")
            return codexHome.appendingPathComponent("config.toml")
        case .antigravity:
            return home.appendingPathComponent(".gemini/config/mcp_config.json")
        case .pi:
            return home.appendingPathComponent(".pi/agent/mcp.json")
        }
    }

    /// Whether its list has glass, read from that file's text: `mcpServers.glass` in JSON (Claude Code, Antigravity,
    /// Pi), `[mcp_servers.glass]` in Codex's TOML. This app's when it runs `glass mcp` by `path`.
    func registration(in contents: Data?, command path: String) -> MacGlassToolsRegistration {
        guard let contents else { return .absent }
        switch self {
        case .codex:
            return Self.tomlRegistration(String(decoding: contents, as: UTF8.self), command: path)
        case .claudeCode, .antigravity, .pi:
            guard let root = try? JSONSerialization.jsonObject(with: contents) as? [String: Any],
                  let servers = root["mcpServers"] as? [String: Any],
                  let server = servers[Self.serverName] as? [String: Any] else { return .absent }
            let arguments = server["args"] as? [String] ?? []
            return server["command"] as? String == path && arguments.first == "mcp" ? .added : .elsewhere
        }
    }

    /// `[mcp_servers.glass]` (or `"glass"`), and its `command` and `args` up to the next table.
    static func tomlRegistration(_ text: String, command path: String) -> MacGlassToolsRegistration {
        var inTable = false
        var found = false
        var command: String?
        var firstArgument: String?
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") {
                let header = line.split(separator: "#", maxSplits: 1).first.map {
                    $0.trimmingCharacters(in: .whitespaces)
                } ?? line
                inTable = header == "[mcp_servers.\(serverName)]" || header == "[mcp_servers.\"\(serverName)\"]"
                found = found || inTable
                continue
            }
            guard inTable, let equals = line.firstIndex(of: "=") else { continue }
            let key = line[..<equals].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            if key == "command" {
                command = tomlString(value)
            } else if key == "args", value.hasPrefix("[") {
                firstArgument = tomlString(value.dropFirst().trimmingCharacters(in: .whitespaces))
            }
        }
        guard found else { return .absent }
        return command == path && firstArgument == "mcp" ? .added : .elsewhere
    }

    /// The first TOML string at the start of `value`: basic (`"…"`, with its escapes) or literal (`'…'`).
    static func tomlString(_ value: String) -> String? {
        guard let quote = value.first, quote == "\"" || quote == "'" else { return nil }
        var result = ""
        var escaped = false
        for character in value.dropFirst() {
            if quote == "'" {
                if character == "'" { return result }
                result.append(character)
                continue
            }
            if escaped {
                switch character {
                case "n": result.append("\n")
                case "t": result.append("\t")
                default: result.append(character)
                }
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "\"" {
                return result
            } else {
                result.append(character)
            }
        }
        return nil
    }
}

/// Whether an agent's MCP list has glass.
nonisolated enum MacGlassToolsRegistration: Equatable, Sendable {
    case absent
    /// This app's `glass mcp`.
    case added
    /// A server named glass that isn't this app's (another copy's, or something else).
    case elsewhere
}

/// glass's tools in each agent on this Mac, as last read, and adding or removing them.
@MainActor @Observable
final class MacGlassAgentTools {
    static let shared = MacGlassAgentTools()
    nonisolated static let logger = Logger(subsystem: "com.glasspowertools", category: "AgentTabs")

    struct Status: Equatable, Sendable {
        /// The agent's command, found on this Mac; nil where it isn't.
        var executable: String?
        var registration: MacGlassToolsRegistration
    }

    private(set) var statuses: [MacGlassAgent: Status] = [:]
    private(set) var working: Set<MacGlassAgent> = []
    private(set) var problems: [MacGlassAgent: String] = [:]

    // What it works through; tests replace them.
    @ObservationIgnored var home: URL = FileManager.default.homeDirectoryForCurrentUser
    @ObservationIgnored var defaults: UserDefaults = GlassUITestRun.settingsDefaults
    @ObservationIgnored var commandPath: () -> String = { MacAgentTabsServer.commandPath }
    /// Puts the command's link in the app's folder, which the agents run.
    @ObservationIgnored var installCommand: () -> Void = { MacAgentTabsServer.shared.installCommand() }
    @ObservationIgnored var locate: @Sendable (_ command: String, _ home: URL) -> String? = { command, home in
        MacGlassAgentTools.locate(command, home: home)
    }
    @ObservationIgnored var runCommand: @Sendable (_ executable: String, _ arguments: [String], _ home: URL)
        -> (output: String, status: Int32?) = { executable, arguments, home in
        GlassSpawn.run(executable, arguments, environment: MacGlassAgentTools.environment(for: executable, home: home),
                       errors: true, timeout: 60)
    }
    @ObservationIgnored var now: () -> Date = Date.init

    // MARK: When they were added

    /// When this app added glass's tools to `agent`; nil when it didn't (or they were there before it looked).
    func addedAt(_ agent: MacGlassAgent) -> Date? {
        (defaults.dictionary(forKey: UserDefaultsKeys.glassToolsAdded)?[agent.command] as? Date)
    }

    private func recordAdded(_ agent: MacGlassAgent, at date: Date?) {
        var added = defaults.dictionary(forKey: UserDefaultsKeys.glassToolsAdded) ?? [:]
        added[agent.command] = date
        defaults.set(added, forKey: UserDefaultsKeys.glassToolsAdded)
    }

    // MARK: Reading

    /// Reads each agent's list again, off the main thread.
    func refresh() async {
        let home = home, path = commandPath(), locate = locate
        let read = await Task.detached {
            Dictionary(uniqueKeysWithValues: MacGlassAgent.allCases.map { agent in
                (agent, Self.status(of: agent, home: home, command: path, locate: locate))
            })
        }.value
        statuses = read
    }

    nonisolated static func status(of agent: MacGlassAgent, home: URL, command path: String,
                                   locate: (String, URL) -> String?) -> Status {
        let contents = try? Data(contentsOf: agent.configuration(home: home))
        return Status(executable: locate(agent.command, home), registration: agent.registration(in: contents, command: path))
    }

    // MARK: Adding and removing

    /// Adds glass's tools to `agent` by its own `mcp add`, replacing a glass that isn't this app's; then reads its list
    /// to see that they are there.
    func add(_ agent: MacGlassAgent) async {
        await change(agent, adding: true)
    }

    func remove(_ agent: MacGlassAgent) async {
        await change(agent, adding: false)
    }

    private func change(_ agent: MacGlassAgent, adding: Bool) async {
        guard !working.contains(agent) else { return }
        working.insert(agent)
        problems[agent] = nil
        defer { working.remove(agent) }
        let home = home, path = commandPath(), locate = locate, run = runCommand
        if adding { installCommand() }
        // Off the main thread: finding the agent may ask the login shell, and its list may be a large file.
        let (after, said, found) = await Task.detached { () -> (Status, String, Bool) in
            let before = Self.status(of: agent, home: home, command: path, locate: locate)
            guard let executable = before.executable else { return (before, "", false) }
            var said = ""
            if !adding || before.registration != .absent {
                let removed = run(executable, agent.removeArguments, home)
                if !adding { said = removed.output }
            }
            if adding { said = run(executable, agent.addArguments(command: path), home).output }
            return (Self.status(of: agent, home: home, command: path, locate: locate), said, true)
        }.value
        statuses[agent] = after
        guard found else {
            problems[agent] = "\(agent.name) wasn't found on this Mac (its \(agent.command) command)."
            return
        }
        if adding {
            if after.registration == .added {
                recordAdded(agent, at: now())
            } else {
                Self.logger.error("glass tools: \(agent.command, privacy: .public) mcp add: \(said, privacy: .public)")
                problems[agent] = Self.failedWords(agent, adding: true, said: said, path: path)
            }
        } else {
            if after.registration == .absent {
                recordAdded(agent, at: nil)
            } else {
                Self.logger.error("glass tools: \(agent.command, privacy: .public) mcp remove: \(said, privacy: .public)")
                problems[agent] = Self.failedWords(agent, adding: false, said: said, path: path)
            }
        }
    }

    /// Why it didn't take, in the agent's own last words, and the command to run by hand.
    nonisolated static func failedWords(_ agent: MacGlassAgent, adding: Bool, said: String, path: String) -> String {
        let last = said.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .last { !$0.isEmpty }
        let words = (adding ? agent.addArguments(command: path) : agent.removeArguments).map(MacAgentTabs.shellQuoted)
        let what = adding ? "add glass's tools to" : "remove glass's tools from"
        return "Couldn't \(what) \(agent.name)\(last.map { " (\($0))" } ?? ""). In a terminal: "
            + ([agent.command] + words).joined(separator: " ")
    }

    // MARK: Finding an agent

    /// Folders agents are commonly put in, after the login shell's PATH.
    nonisolated static func folders(home: URL) -> [String] {
        [".local/bin", "bin", ".npm-global/bin", ".bun/bin", ".volta/bin", ".cargo/bin", ".pi/agent/bin", ".claude/local"]
            .map { home.appendingPathComponent($0).path }
            + MacLocalTmux.packageFolders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]
    }

    /// The PATH a login shell has (its profile run, not its interactive start-up), as a terminal's would begin; read once.
    nonisolated static func loginPath(home: URL) -> [String] {
        loginPathLock.lock(); defer { loginPathLock.unlock() }
        if let cachedLoginPath { return cachedLoginPath }
        let shell = getpwuid(getuid()).flatMap { $0.pointee.pw_shell.map { String(cString: $0) } } ?? "/bin/zsh"
        let marker = "__glass_path__"
        let run = GlassSpawn.run(shell, ["-l", "-c", "printf '\\n\(marker)%s' \"$PATH\""],
                                 environment: ["HOME=" + home.path, "USER=" + NSUserName(), "LOGNAME=" + NSUserName(),
                                               "SHELL=" + shell, "TERM=dumb", "PATH=/usr/bin:/bin:/usr/sbin:/sbin"],
                                 errors: false, timeout: 10)
        let path = run.status == 0
            ? run.output.components(separatedBy: marker).last.map { $0.split(separator: ":").map(String.init) } ?? []
            : []
        cachedLoginPath = path
        return path
    }
    nonisolated(unsafe) private static var cachedLoginPath: [String]?
    private nonisolated static let loginPathLock = NSLock()

    nonisolated static func locate(_ command: String, home: URL) -> String? {
        var seen = Set<String>()
        for folder in loginPath(home: home) + folders(home: home) where seen.insert(folder).inserted {
            let candidate = (folder as NSString).appendingPathComponent(command)
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    /// What an agent's command runs with: the person's home, and a PATH with its own folder first, so a script's
    /// interpreter (`node` for some) is found as in a terminal.
    nonisolated static func environment(for executable: String, home: URL) -> [String] {
        var path: [String] = [(executable as NSString).deletingLastPathComponent]
        for folder in loginPath(home: home) + folders(home: home) where !path.contains(folder) { path.append(folder) }
        var environment = ["HOME=" + home.path, "USER=" + NSUserName(), "LOGNAME=" + NSUserName(), "TERM=dumb",
                           "PATH=" + path.joined(separator: ":")]
        let inherited = ProcessInfo.processInfo.environment
        for name in ["TMPDIR", "LANG", "SHELL"] { if let value = inherited[name] { environment.append(name + "=" + value) } }
        return environment
    }
}

// MARK: - The tab's notice

/// What an allowed tab says when its agent can't use glass (the owner's pick, 2026-11-30: a banner across the top of
/// the tab, gone once the agent restarts): "we used to brag about uptime and now it's a liability" — a tab, its shell
/// and its agent can run for days, and each learns what it can do only as it starts.
nonisolated enum MacGlassToolsNotice: Equatable, Sendable {
    /// The agent has no glass tools; they can be added here.
    case notAdded(MacGlassAgent)
    /// They were added after the agent started.
    case restart(MacGlassAgent)
    /// An agent glass's tools aren't added to, in a tab whose shell began before agent tabs were on: no `glass` on its
    /// PATH.
    case noCommand(TerminalAgent)

    /// The notice for a pane: none unless its tab is allowed to coordinate (and isn't a worker) and runs an agent.
    static func of(allowed: Bool, isWorker: Bool, agent: TerminalAgent?, started: Date?,
                   status: MacGlassAgentTools.Status?, addedAt: Date?, beganWithoutCommand: () -> Bool) -> Self? {
        guard allowed, !isWorker, let agent else { return nil }
        guard let tools = MacGlassAgent(agent) else { return beganWithoutCommand() ? .noCommand(agent) : nil }
        // Not read yet: nothing, rather than a guess.
        guard let status else { return nil }
        guard status.registration == .added else { return .notAdded(tools) }
        if let addedAt, let started, started < addedAt { return .restart(tools) }
        return nil
    }

    var words: String {
        switch self {
        case .notAdded(let agent):
            "\(agent.name) can't open or drive tabs yet: it doesn't have glass's tools."
        case .restart(let agent):
            "\(agent.name) started before it had glass's tools. Quit it and start it again in this tab."
        case .noCommand(let agent):
            "This tab's shell started before agent tabs were on, so \(agent.displayName) here can't find glass. "
                + "Open a new tab for it, or put glass on every tab's PATH in Settings, under Agents."
        }
    }
}

/// The notice, a strip across the top of the pane.
struct MacGlassToolsBanner: View {
    let notice: MacGlassToolsNotice
    let adding: Bool
    let add: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(notice.words)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("glass-tools-notice")
            if case .notAdded(let agent) = notice {
                Button(adding ? "Adding…" : "Add glass's Tools") { add() }
                    .disabled(adding)
                    .help("Adds glass's tools to \(agent.name), as Settings ▸ Connections ▸ Agents does")
                    .accessibilityIdentifier("glass-tools-notice-add")
            }
            Button("Dismiss") { dismiss() }
                .accessibilityIdentifier("glass-tools-notice-dismiss")
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Settings

/// Settings, under Agents: glass's tools in each agent on this Mac.
struct MacGlassAgentToolsSettings: View {
    @State private var tools = MacGlassAgentTools.shared

    var body: some View {
        ForEach(MacGlassAgent.allCases) { agent in
            let status = tools.statuses[agent]
            LabeledContent(agent.name) {
                HStack(spacing: 8) {
                    Text(words(status)).foregroundStyle(.secondary)
                    if status?.executable != nil {
                        if tools.working.contains(agent) {
                            ProgressView().controlSize(.small)
                        } else if status?.registration == .added {
                            Button("Remove") { Task { await tools.remove(agent) } }
                                .accessibilityIdentifier("settings-glass-tools-remove-\(agent.command)")
                        } else {
                            Button(status?.registration == .elsewhere ? "Add Again" : "Add") {
                                Task { await tools.add(agent) }
                            }
                            .accessibilityIdentifier("settings-glass-tools-add-\(agent.command)")
                        }
                    }
                }
            }
            if let problem = tools.problems[agent] {
                Text(problem).font(.caption).foregroundStyle(.red).textSelection(.enabled)
            }
        }
        Text("An agent with glass's tools can open and drive tabs from a tab you allow, without being told about glass; elsewhere they do nothing. Each agent reads them when it starts. Added with the agent's own mcp add command.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .task { await tools.refresh() }
    }

    private func words(_ status: MacGlassAgentTools.Status?) -> String {
        guard let status else { return "Checking…" }
        guard status.executable != nil else { return status.registration == .added ? "Added (not found)" : "Not found" }
        switch status.registration {
        case .added: return "Added"
        case .absent: return "Not added"
        case .elsewhere: return "Another glass server"
        }
    }
}
#endif
