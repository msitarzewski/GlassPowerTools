//
//  AgentPlanLimitsStore.swift
//  Glass Power Tools — GlassTerminal
//
//  Asking this Mac's coding agents how much of their plans is left (`AgentPlanLimits`), for the Coding Agent look's
//  ring and Get Info: each agent found as Settings ▸ Agents finds it, and asked by its own command.
//
//  - Claude Code in safe mode (`--safe-mode`): without it, every check started each MCP server the person has (twice
//    as slow) and ran their SessionStart and SessionEnd hooks, which report sessions elsewhere (seen 2026-12-15).
//    `--no-session-persistence`, or every check left a transcript.
//  - Codex's app server quits as soon as its input closes, before it answers, so it is spoken with (`GlassSpawn
//    .converse`). Its hooks don't run for this.
//  - Antigravity's `usage` runs no hook and no turn.
//
//  Paced: one read per agent at a time, at most every ten minutes while a ring shows it, and after the agent finishes
//  a turn at most every two. A failed read keeps the last answer for an hour, then shows nothing rather than a guess;
//  what went wrong goes to the log.
//

#if os(macOS)
import Foundation
import os
import Observation
import GlassTerminalHost

/// Reading one agent's limits, off the main thread.
nonisolated enum AgentPlanLimitsReader {
    /// The agents whose commands say their limits.
    static let agents: Set<TerminalAgent> = [.claudeCode, .codex, .antigravity]

    static let claudeArguments = ["-p", "/usage", "--output-format", "json", "--model", "haiku",
                                  "--no-session-persistence", "--safe-mode"]
    static let antigravityArguments = ["usage", "--json"]

    static func read(_ agent: TerminalAgent, home: URL = FileManager.default.homeDirectoryForCurrentUser,
                     now: Date = .now) throws -> AgentPlanLimits {
        guard agents.contains(agent), let tool = MacGlassAgent(agent),
              let executable = MacGlassAgentTools.locate(tool.command, home: home) else {
            throw AgentPlanLimits.ReadError.notInstalled
        }
        let environment = MacGlassAgentTools.environment(for: executable, home: home)
        switch agent {
        case .codex:
            guard let lines = GlassSpawn.converse(executable, ["app-server"], environment: environment,
                                                  input: AgentPlanLimits.codexRequests, timeout: 30,
                                                  until: { AgentPlanLimits.isCodexAnswer($0, id: 1) }) else {
                throw AgentPlanLimits.ReadError.failed("Codex's app server didn't answer")
            }
            return try AgentPlanLimits.codexRateLimits(try AgentPlanLimits.codexAnswer(lines, id: 1), now: now)
        case .claudeCode:
            let run = GlassSpawn.run(executable, claudeArguments, environment: environment, errors: false, timeout: 60)
            guard run.status == 0 else { throw AgentPlanLimits.ReadError.failed(Self.said(run)) }
            return try AgentPlanLimits.claudeUsage(Data(run.output.utf8), now: now)
        case .antigravity:
            let run = GlassSpawn.run(executable, antigravityArguments, environment: environment, errors: false,
                                     timeout: 60)
            guard run.status == 0 else { throw AgentPlanLimits.ReadError.failed(Self.said(run)) }
            return try AgentPlanLimits.antigravityUsage(Data(run.output.utf8), now: now)
        default:
            throw AgentPlanLimits.ReadError.notInstalled
        }
    }

    /// The model a terminal running `agent` uses, where its ring depends on it: Antigravity's, from its settings
    /// (`~/.gemini/antigravity-cli/settings.json`, `model`, which `/model` sets). Nil for the others: Claude Code's
    /// and Codex's windows are the whole plan's.
    static func model(of agent: TerminalAgent, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> String? {
        guard agent == .antigravity,
              let data = try? Data(contentsOf: home.appendingPathComponent(".gemini/antigravity-cli/settings.json")),
              let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return settings["model"] as? String
    }

    /// What a run said, for the log: its status and the end of its words.
    private static func said(_ run: (output: String, status: Int32?)) -> String {
        let status = run.status.map { "status \($0)" } ?? "stopped or didn't start"
        let words = run.output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(200)
        return words.isEmpty ? status : "\(status): \(words)"
    }
}

/// Every agent's limits as last read, for the rings and Get Info.
@MainActor @Observable
final class AgentPlanLimitsStore {
    static let shared = AgentPlanLimitsStore()
    nonisolated static let logger = Logger(subsystem: "com.glasspowertools", category: "PlanLimits")

    /// How often a ring's agent is asked while the ring shows; and after it finishes a turn.
    static let interval: TimeInterval = 600
    static let afterTurn: TimeInterval = 120
    /// How long an answer is kept when the reads after it fail.
    static let keptAfterFailure: TimeInterval = 3_600

    private(set) var limits: [TerminalAgent: AgentPlanLimits] = [:]
    /// The model each agent is set to, where its ring depends on it.
    private(set) var models: [TerminalAgent: String] = [:]

    @ObservationIgnored private var reading: Set<TerminalAgent> = []
    @ObservationIgnored private var lastAsked: [TerminalAgent: Date] = [:]

    // What it works through; tests replace them.
    @ObservationIgnored var read: @Sendable (TerminalAgent) throws -> (limits: AgentPlanLimits, model: String?) = {
        agent in
        (try AgentPlanLimitsReader.read(agent), AgentPlanLimitsReader.model(of: agent))
    }
    @ObservationIgnored var now: () -> Date = Date.init

    /// The ring for a terminal running `agent`; nil where nothing is known.
    func ring(for agent: TerminalAgent) -> AgentPlanRing? {
        limits[agent]?.ring(model: models[agent], now: now())
    }

    /// Asks `agent` for its limits, unless a read is under way or one began less than `age` seconds ago, or the agent
    /// says none. The task, for a test to wait on.
    @discardableResult
    func refresh(_ agent: TerminalAgent, ifOlderThan age: TimeInterval = interval) -> Task<Void, Never>? {
        guard AgentPlanLimitsReader.agents.contains(agent), !reading.contains(agent) else { return nil }
        let asked = now()
        if let last = lastAsked[agent], asked.timeIntervalSince(last) < age { return nil }
        reading.insert(agent)
        lastAsked[agent] = asked
        let read = read
        return Task {
            let result = await Task.detached(priority: .utility) { Result { try read(agent) } }.value
            finish(agent, result)
        }
    }

    private func finish(_ agent: TerminalAgent, _ result: Result<(limits: AgentPlanLimits, model: String?), any Error>) {
        reading.remove(agent)
        switch result {
        case .success(let answer):
            record(answer.limits, model: answer.model, for: agent)
        case .failure(let error):
            Self.logger.error("\(agent.rawValue, privacy: .public)'s plan limits: \(String(describing: error), privacy: .public)")
            if let kept = limits[agent], now().timeIntervalSince(kept.observedAt) > Self.keptAfterFailure {
                limits[agent] = nil
            }
        }
    }

    /// Keeps what `agent` said.
    func record(_ limits: AgentPlanLimits, model: String?, for agent: TerminalAgent) {
        self.limits[agent] = limits
        models[agent] = model
    }

    /// While a ring shows `agent`: asked now if due, and again each time it falls due, until the task is cancelled.
    func follow(_ agent: TerminalAgent) async {
        while !Task.isCancelled {
            refresh(agent)
            try? await Task.sleep(for: .seconds(60))
        }
    }
}
#endif
