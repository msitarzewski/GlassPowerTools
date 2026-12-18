//
//  AgentPlanLimitsStoreTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  Asking this Mac's agents for their plan limits (Plan Limits, 2026-12-15): how often, what is kept when a read fails,
//  and speaking with a program that answers on its input (Codex's app server), which `GlassSpawn.converse` does. The
//  programs here are the system's own (`cat`, `sleep`, `true`, Python): no shell and no tmux. The agents themselves are
//  asked only by the live test, which runs when `GLASS_LIVE_PLAN_LIMITS` is set.
//

#if os(macOS)
import Darwin
import Foundation
import Testing
@testable import GlassTerminal
import GlassTerminalHost

@MainActor
@Suite("Plan limits, asked for and kept")
struct AgentPlanLimitsStoreTests {
    /// A store whose reads are counted and answered by `answer`, at a time the test moves.
    private final class Fixture {
        let store = AgentPlanLimitsStore()
        var now = Date(timeIntervalSince1970: 1_797_386_400)
        let reads = Counter()

        init(answer: @escaping @Sendable (TerminalAgent) throws -> (limits: AgentPlanLimits, model: String?)) {
            let reads = reads
            store.read = { agent in
                reads.add()
                return try answer(agent)
            }
            store.now = { [unowned self] in now }
        }
    }

    nonisolated private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func add() { lock.lock(); count += 1; lock.unlock() }
        var value: Int { lock.lock(); defer { lock.unlock() }; return count }
    }

    nonisolated private static func week(_ left: Double, at date: Date) -> AgentPlanLimits {
        AgentPlanLimits(windows: [AgentPlanLimits.Window(minutes: 10_080, left: left)], observedAt: date)
    }

    @Test("one read, then none until ten minutes have passed; after a turn, two")
    func pacing() async {
        let fixture = Fixture { _ in (Self.week(0.5, at: .now), nil) }
        await fixture.store.refresh(.claudeCode)?.value
        #expect(fixture.reads.value == 1)
        #expect(fixture.store.ring(for: .claudeCode) == AgentPlanRing(week: 0.5))
        fixture.now += 119
        #expect(fixture.store.refresh(.claudeCode) == nil)
        #expect(fixture.store.refresh(.claudeCode, ifOlderThan: AgentPlanLimitsStore.afterTurn) == nil)
        fixture.now += 2
        await fixture.store.refresh(.claudeCode, ifOlderThan: AgentPlanLimitsStore.afterTurn)?.value
        #expect(fixture.reads.value == 2)
        fixture.now += 599
        #expect(fixture.store.refresh(.claudeCode) == nil)
        fixture.now += 2
        await fixture.store.refresh(.claudeCode)?.value
        #expect(fixture.reads.value == 3)
    }

    @Test("each agent is asked for itself, and one that says no limits is never asked")
    func perAgent() async {
        let fixture = Fixture { agent in (Self.week(agent == .codex ? 0 : 0.9, at: .now), nil) }
        await fixture.store.refresh(.codex)?.value
        await fixture.store.refresh(.antigravity)?.value
        #expect(fixture.store.refresh(.pi) == nil && fixture.store.refresh(.copilot) == nil)
        #expect(fixture.reads.value == 2)
        #expect(fixture.store.ring(for: .codex) == AgentPlanRing(week: 0))
        #expect(fixture.store.ring(for: .pi) == nil)
    }

    @Test("a read under way isn't started again")
    func oneAtATime() async {
        let gate = Gate()
        let fixture = Fixture { _ in
            gate.wait()
            return (Self.week(0.5, at: .now), nil)
        }
        let first = fixture.store.refresh(.codex, ifOlderThan: 0)
        #expect(first != nil)
        #expect(fixture.store.refresh(.codex, ifOlderThan: 0) == nil)
        gate.open()
        await first?.value
        #expect(fixture.reads.value == 1)
    }

    nonisolated private final class Gate: @unchecked Sendable {
        private let semaphore = DispatchSemaphore(value: 0)
        func wait() { semaphore.wait() }
        func open() { semaphore.signal() }
    }

    @Test("a failed read keeps the last answer for an hour, then nothing rather than a guess")
    func failures() async {
        let failing = Flag()
        let fixture = Fixture { _ in
            if failing.isSet { throw AgentPlanLimits.ReadError.unreadable("changed") }
            return (Self.week(0.3, at: Date(timeIntervalSince1970: 1_797_386_400)), nil)
        }
        await fixture.store.refresh(.claudeCode)?.value
        failing.set()
        fixture.now += 601
        await fixture.store.refresh(.claudeCode)?.value
        #expect(fixture.store.ring(for: .claudeCode) == AgentPlanRing(week: 0.3), "kept: ten minutes old")
        fixture.now += 3_000
        await fixture.store.refresh(.claudeCode)?.value
        #expect(fixture.store.ring(for: .claudeCode) == nil, "over an hour old: gone")
    }

    nonisolated private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        func set() { lock.lock(); value = true; lock.unlock() }
        var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    }

    @Test("Antigravity's ring follows the model it is set to")
    func model() async throws {
        let limits = AgentPlanLimits(windows: [
            AgentPlanLimits.Window(group: "Gemini Models", models: ["Gemini 4 Neon"], minutes: 10_080, left: 0.4),
            AgentPlanLimits.Window(group: "Claude and GPT models", models: ["Claude Opus 5.5"], minutes: 10_080,
                                   left: 0.2),
        ], observedAt: .now)
        let fixture = Fixture { _ in (limits, "Claude Opus 5.5 (Thinking)") }
        await fixture.store.refresh(.antigravity)?.value
        #expect(fixture.store.ring(for: .antigravity) == AgentPlanRing(week: 0.2))
    }

    @Test("the model Antigravity is set to, from its settings; none for the others")
    func modelFromSettings() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("plan-limits-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let folder = home.appendingPathComponent(".gemini/antigravity-cli")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"model":"Gemini 4 Neon (High)","allowNonWorkspaceAccess":false}"#.utf8)
            .write(to: folder.appendingPathComponent("settings.json"))
        #expect(AgentPlanLimitsReader.model(of: .antigravity, home: home) == "Gemini 4 Neon (High)")
        #expect(AgentPlanLimitsReader.model(of: .claudeCode, home: home) == nil)
        #expect(AgentPlanLimitsReader.model(of: .antigravity, home: home.appendingPathComponent("none")) == nil)
    }

    @Test("Claude Code is asked in safe mode, keeping no session: no MCP servers, no hooks, no transcript")
    func claudeArguments() {
        let arguments = AgentPlanLimitsReader.claudeArguments
        #expect(arguments.starts(with: ["-p", "/usage"]))
        for flag in ["--safe-mode", "--no-session-persistence", "--output-format"] { #expect(arguments.contains(flag)) }
    }
}

// MARK: - Speaking with a program on its input

@Suite("A program spoken with on its input")
struct GlassSpawnConverseTests {
    private static let environment = ["PATH=/usr/bin:/bin", "LANG=en_US.UTF-8"]

    @Test("its input stays open until the line wanted arrives; every line before it is kept")
    func answered() {
        let input = Data("one\n{\"id\":0}\n{\"id\":1,\"result\":{}}\nafter\n".utf8)
        let lines = GlassSpawn.converse("/bin/cat", [], environment: Self.environment, input: input, timeout: 10) {
            $0.contains("\"id\":1")
        }
        #expect(lines == ["one", #"{"id":0}"#, #"{"id":1,"result":{}}"#])
    }

    @Test("a program that ends before the line wanted: nothing")
    func endedFirst() {
        let lines = GlassSpawn.converse("/bin/cat", [], environment: Self.environment, input: Data("one\n".utf8),
                                        timeout: 2) { $0 == "never" }
        // cat waits on its open input; the timeout ends it.
        #expect(lines == nil)
        let none = GlassSpawn.converse("/usr/bin/true", [], environment: Self.environment,
                                       input: Data(repeating: 0x61, count: 1 << 20), timeout: 5) { _ in true }
        // Ended without reading a megabyte of input: no SIGPIPE, no answer.
        #expect(none == nil)
    }

    @Test("a program that never answers is stopped at its timeout")
    func timeout() {
        let started = Date()
        let lines = GlassSpawn.converse("/bin/sleep", ["30"], environment: Self.environment, input: Data(), timeout: 1) {
            _ in true
        }
        #expect(lines == nil)
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test("what it started is stopped with it: its process group")
    func group() throws {
        // Python starts a child of its own, says its number, then echoes its input.
        let script = """
            import subprocess, sys
            child = subprocess.Popen(["/bin/sleep", "60"])
            print("child", child.pid, flush=True)
            for line in sys.stdin:
                print(line.strip(), flush=True)
            """
        let lines = try #require(GlassSpawn.converse("/usr/bin/python3", ["-I", "-c", script],
                                                     environment: Self.environment, input: Data("done\n".utf8),
                                                     timeout: 20) { $0 == "done" })
        let child = try #require(lines.first.flatMap { Int32($0.split(separator: " ").last ?? "") })
        var gone = false
        for _ in 0..<50 where !gone {
            gone = kill(child, 0) == -1 && errno == ESRCH
            if !gone { usleep(100_000) }
        }
        if !gone { kill(child, SIGKILL) }
        #expect(gone, "the child \(child) outlived the conversation")
    }
}

// MARK: - Live: this Mac's own agents

@Suite("Plan limits from this Mac's agents (live)",
       .enabled(if: ProcessInfo.processInfo.environment["GLASS_LIVE_PLAN_LIMITS"] != nil,
                "set GLASS_LIVE_PLAN_LIMITS to ask this Mac's signed-in agents"))
struct AgentPlanLimitsLiveTests {
    @Test("each agent installed here answers, with a week", arguments: [TerminalAgent.claudeCode, .codex, .antigravity])
    func live(agent: TerminalAgent) throws {
        let started = Date()
        let limits: AgentPlanLimits
        do {
            limits = try AgentPlanLimitsReader.read(agent)
        } catch AgentPlanLimits.ReadError.notInstalled {
            return
        }
        let seconds = Date().timeIntervalSince(started)
        print("PLAN-LIMITS \(agent.rawValue) \(String(format: "%.1f", seconds)) s: \(limits.summary())")
        #expect(limits.windows.contains { $0.isWeek })
        #expect(limits.windows.allSatisfy { (0...1).contains($0.left) })
    }
}
#endif
