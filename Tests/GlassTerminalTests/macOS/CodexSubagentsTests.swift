//
//  CodexSubagentsTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  Codex's sub-agents at work, from its own files. The known answers are Codex 0.172.0's: its title's default items
//  (`tui/src/chatwidget/status_surfaces.rs` at `rust-v0.172.0`), the lines of `session_index.jsonl`, a sub-agent's
//  `session_meta` and its task events, as this Mac's files had them on 2026-11-28 (their shape only; the files stand
//  in a temporary folder here).
//

#if os(macOS)
import Foundation
import Testing
import GlassTerminalEmulator
@testable import GlassTerminal

@Suite("Codex's sub-agents at work, from its files", .serialized)
struct CodexSubagentsTests {
    @Test("the thread's name in Codex's title: after its spinner, before the project")
    func names() {
        #expect(CodexSubagents.threadName(fromTitle: "⠋ Confirm agent status | phase") == "Confirm agent status")
        #expect(CodexSubagents.threadName(fromTitle: "Confirm agent status | phase") == "Confirm agent status")
        #expect(CodexSubagents.threadName(fromTitle: "Split a | b parser | app") == "Split a | b parser", "the last bar is the project's")
        #expect(CodexSubagents.threadName(fromTitle: "⠼ A long name cut short at forty-eight charact… | app")
                    == "A long name cut short at forty-eight charact…")
        #expect(CodexSubagents.threadName(fromTitle: "phase") == nil, "a thread not yet named: the project alone")
        #expect(CodexSubagents.threadName(fromTitle: "⠙ | app") == nil)
    }

    private func withHome(_ body: (URL) throws -> Void) throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("codex-home-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try body(home)
    }

    private func today(_ home: URL) throws -> URL {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        let day = home.appendingPathComponent(String(format: "sessions/%04d/%02d/%02d", parts.year!, parts.month!, parts.day!))
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        return day
    }

    /// A session file as Codex writes one: its `session_meta`, then its task events.
    private func session(_ id: String, in day: URL, source: String, events: [String], written: Date = .now) throws {
        var lines = [#"{"timestamp":"2026-11-28T04:36:15.000Z","type":"session_meta","payload":{"id":"\#(id)","source":\#(source),"cwd":"/src","base_instructions":{"text":"…"}}}"#]
        for (index, event) in events.enumerated() {
            lines.append(#"{"timestamp":"2026-11-28T04:40:00.000Z","ordinal":\#(index),"type":"event_msg","payload":{"type":"\#(event)","turn_id":"t\#(index)"}}"#)
            lines.append(#"{"timestamp":"2026-11-28T04:40:01.000Z","ordinal":\#(index),"type":"response_item","payload":{"type":"reasoning"}}"#)
        }
        let file = day.appendingPathComponent("rollout-2026-11-28T04-36-15-\(id).jsonl")
        try (lines.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: written], ofItemAtPath: file.path)
    }

    private func spawned(by parent: String) -> String {
        #"{"subagent":{"thread_spawn":{"parent_thread_id":"\#(parent)","depth":1,"agent_path":"/root/task","agent_nickname":"Ada"}}}"#
    }

    @Test("a thread by its name in Codex's index: the newest so named; a name cut short matches its beginning")
    func index() throws {
        try withHome { home in
            let index = home.appendingPathComponent("session_index.jsonl")
            try """
                {"id":"old","thread_name":"Confirm agent status","updated_at":"2026-11-27T01:00:00Z"}
                {"id":"other","thread_name":"Fix the build","updated_at":"2026-11-28T01:00:00Z"}
                {"id":"new","thread_name":"Confirm agent status","updated_at":"2026-11-29T01:40:25Z"}
                {"id":"long","thread_name":"A long name cut short at forty-eight characters, and more","updated_at":"2026-11-29T01:41:00Z"}

                """.write(to: index, atomically: true, encoding: .utf8)
            #expect(CodexSubagents.threadID(named: "Confirm agent status", index: index) == "new")
            #expect(CodexSubagents.threadID(named: "A long name cut short at forty-eight charact…", index: index) == "long")
            // Codex 0.172's own title: 45 characters and "..." (the VM, 2026-11-30).
            let title = "⠋ A long name cut short at forty-eight charac... | app"
            let name = try #require(CodexSubagents.threadName(fromTitle: title))
            #expect(CodexSubagents.threadID(named: name, index: index) == "long")
            #expect(CodexSubagents.threadID(named: "Nobody's", index: index) == nil)
        }
    }

    @Test("how many threads have a name now: each thread by its newest line, a name cut short by its beginning")
    func count() {
        let index = """
            {"id":"old","thread_name":"Confirm agent status","updated_at":"2026-11-27T01:00:00Z"}
            {"id":"new","thread_name":"Confirm agent status","updated_at":"2026-11-29T01:40:25Z"}
            {"id":"new","thread_name":"Confirm agent status","updated_at":"2026-11-29T02:00:00Z"}
            {"id":"moved","thread_name":"Fix the build","updated_at":"2026-11-28T01:00:00Z"}
            {"id":"moved","thread_name":"Renamed","updated_at":"2026-11-29T03:00:00Z"}
            {"id":"long","thread_name":"A long name cut short at forty-eight characters, and more","updated_at":"2026-11-29T01:41:00Z"}
            """
        #expect(CodexSubagents.threadCount(named: "Confirm agent status", inIndex: index) == 2, "two threads, one named twice")
        #expect(CodexSubagents.threadCount(named: "Fix the build", inIndex: index) == 0, "a name its thread has since left")
        #expect(CodexSubagents.threadCount(named: "Renamed", inIndex: index) == 1)
        #expect(CodexSubagents.threadCount(named: "A long name cut short at forty-eight charac...", inIndex: index) == 1)
    }

    @Test("its sub-agents at work, and theirs; not finished ones, others', Codex's reviewers, or old files")
    func working() throws {
        try withHome { home in
            let day = try today(home)
            try session("P", in: day, source: #""vscode""#, events: ["task_started"])
            try session("C1", in: day, source: spawned(by: "P"), events: ["task_started", "task_complete", "task_started"])
            try session("C2", in: day, source: spawned(by: "P"), events: ["task_started", "task_complete"])
            try session("C3", in: day, source: spawned(by: "P"), events: ["task_started", "turn_aborted"])
            try session("G1", in: day, source: spawned(by: "C1"), events: ["task_started"])
            try session("R", in: day, source: #"{"subagent":{"other":"guardian"}}"#, events: ["task_started"])
            try session("X", in: day, source: spawned(by: "Q"), events: ["task_started"])
            try session("OLD", in: day, source: spawned(by: "P"), events: ["task_started"], written: .now.addingTimeInterval(-3 * 3_600))
            try session("QUIET", in: day, source: spawned(by: "P"), events: [], written: .now.addingTimeInterval(-1_200))
            try session("FRESH", in: day, source: spawned(by: "P"), events: [])
            let memory = CodexSubagents.Memory()
            let sessions = home.appendingPathComponent("sessions")
            #expect(CodexSubagents.working(under: "P", sessions: sessions, memory: memory) == 3,
                    "C1 and its own G1 at work, and FRESH begun with no task yet")
            #expect(CodexSubagents.working(under: "C1", sessions: sessions, memory: memory) == 1)
            #expect(CodexSubagents.working(under: "Q", sessions: sessions, memory: memory) == 1)
            try session("C1", in: day, source: spawned(by: "P"), events: ["task_started", "task_complete"])
            #expect(CodexSubagents.working(under: "P", sessions: sessions, memory: memory) == 2, "C1 finished: read again")
        }
    }

    @Test("a tab's count from its title, end to end; a title that names no thread counts none")
    func fromTitle() throws {
        try withHome { home in
            try #"{"id":"P","thread_name":"Audit the relay","updated_at":"2026-11-29T01:40:25Z"}"#
                .appending("\n").write(to: home.appendingPathComponent("session_index.jsonl"), atomically: true, encoding: .utf8)
            let day = try today(home)
            try session("C1", in: day, source: spawned(by: "P"), events: ["task_started"])
            try session("C2", in: day, source: spawned(by: "P"), events: ["task_started"])
            let memory = CodexSubagents.Memory()
            #expect(CodexSubagents.working(title: "⠧ Audit the relay | app", home: home, memory: memory) == 2)
            #expect(CodexSubagents.working(title: "app", home: home, memory: memory) == 0)
            #expect(CodexSubagents.working(title: "Something else | app", home: home, memory: memory) == 0)
        }
    }

    @Test("told to the tab's terminal: Codex at rest with sub-agents at work pulses with a count; gone, none")
    @MainActor
    func toldToTheTab() async throws {
        let suite = "CodexSubagentsTests.\(UUID())"
        let defaults = try #require(UserDefaults.forTest(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let window = MacWorkspaceWindowController(request: MacWorkspaceLaunchRequest(), defaults: defaults)
        let tab = try #require(window.tabs.first)
        let model = try #require(tab.focusedPaneID.flatMap { tab.localRuntime(for: $0) }?.model)
        model.programStatus.receive(Array("state=done:app=codex".utf8))
        let watcher = MacCodexSubagents()
        watcher.panes = { [(model, "⠋ Audit the relay | app")] }
        watcher.count = { title in title.contains("Audit the relay") ? 3 : 0 }
        await watcher.refresh()
        #expect(tab.helpersWorking == 3 && tab.isWorking, "its own turn done, its sub-agents at work")
        watcher.panes = { [] }
        await watcher.refresh()
        #expect(tab.helpersWorking == 0 && !tab.isWorking, "Codex left the tab: none")
    }
}
#endif
