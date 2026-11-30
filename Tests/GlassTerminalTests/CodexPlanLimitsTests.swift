//
//  CodexPlanLimitsTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  How much of the Codex plan is left, from Codex's own session files (agent tabs, phase 1f). The known answer is the
//  shape Codex 0.172 writes (a `token_count` event's `rate_limits`, as in a session file on this Mac, 2026-11-27),
//  with made-up numbers.
//

import Foundation
import Testing
@testable import GlassTerminal

#if os(macOS)
@Suite("Codex's plan limits, read from its session files")
struct CodexPlanLimitsTests {
    private func line(used: Double = 13, minutes: Int = 10_080, resets: Int = 1_796_261_792, secondary: String = "null",
                      credits: String = #"{"has_credits":true,"unlimited":false,"balance":"47589.72"}"#,
                      timestamp: String = "2026-11-27T22:43:10.123Z") -> String {
        #"{"timestamp":"\#(timestamp)","type":"event_msg","payload":{"type":"token_count","info":{"model_context_window":272000},"#
            + #""rate_limits":{"limit_id":"codex","primary":{"used_percent":\#(used),"window_minutes":\#(minutes),"#
            + #""resets_at":\#(resets)},"secondary":\#(secondary),"credits":\#(credits),"plan_type":"pro"}}}"#
    }

    @Test("a token_count record: its windows, credits, plan and time")
    func parse() throws {
        let limits = try #require(CodexPlanLimits.parse(line: Substring(line())))
        #expect(limits.windows == [CodexPlanLimits.Window(usedPercent: 13, minutes: 10_080,
                                                          resetsAt: Date(timeIntervalSince1970: 1_796_261_792))])
        #expect(limits.credits == 47_589.72 && !limits.unlimitedCredits && limits.plan == "pro")
        let written = try #require(ISO8601DateFormatter().date(from: "2026-11-27T22:43:10Z")).addingTimeInterval(0.123)
        #expect(abs(try #require(limits.seenAt).timeIntervalSince(written)) < 0.001)
    }

    @Test("both windows where the plan has two; credits absent or unlimited")
    func windowsAndCredits() throws {
        let both = try #require(CodexPlanLimits.parse(line: Substring(line(
            used: 41, minutes: 300, secondary: #"{"used_percent":23.0,"window_minutes":10080,"resets_at":1796400000}"#,
            credits: #"{"has_credits":false,"unlimited":false,"balance":null}"#))))
        #expect(both.windows.map(\.name) == ["5-hour", "Weekly"])
        #expect(both.windows.map(\.usedPercent) == [41, 23])
        #expect(both.credits == nil, "a plan without credits")
        let unlimited = try #require(CodexPlanLimits.parse(line: Substring(line(
            credits: #"{"has_credits":true,"unlimited":true,"balance":null}"#))))
        #expect(unlimited.unlimitedCredits)
    }

    @Test("window names: Codex's 5-hour and weekly; others by their length")
    func names() {
        func name(_ minutes: Int?) -> String { CodexPlanLimits.Window(usedPercent: 0, minutes: minutes).name }
        #expect(name(300) == "5-hour" && name(10_080) == "Weekly")
        #expect(name(1_440) == "1-day" && name(120) == "2-hour" && name(45) == "45-minute" && name(nil) == "Window")
    }

    @Test("other lines, broken lines, and limits with nothing in them say nothing")
    func notLimits() {
        let others = [
            #"{"type":"event_msg","payload":{"type":"agent_message","message":"rate_limits are fine"}}"#,
            #"{"type":"response_item","payload":{"type":"message"}}"#,
            #"{"payload":{"type":"token_count","rate_limits":{"primary":null,"secondary":null,"credits":null}}}"#,
            String(line().prefix(60)),
        ]
        for other in others { #expect(CodexPlanLimits.parse(line: Substring(other)) == nil, "\(other)") }
    }

    @Test("the newest record in a file's end wins; a line cut where the read began is skipped")
    func lastInText() throws {
        let text = String(line(used: 5).dropFirst(40)) + "\n" + line(used: 9) + "\n"
            + #"{"type":"response_item"}"# + "\n" + line(used: 12) + "\n"
        #expect(try #require(CodexPlanLimits.last(in: text)).windows.first?.usedPercent == 12)
    }

    @Test("across session files: the newest written holding limits; Codex's folder from CODEX_HOME")
    func acrossFiles() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("codex-limits-\(UUID())")
        defer { try? FileManager.default.removeItem(at: home) }
        func write(_ day: String, _ name: String, _ text: String, age: TimeInterval) throws {
            let folder = home.appendingPathComponent("sessions/\(day)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent(name)
            try Data(text.utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-age)], ofItemAtPath: file.path)
        }
        try write("2026/11/26", "rollout-a.jsonl", line(used: 70) + "\n", age: 86_400)
        // Names in the opposite order to the times written: only the times may decide.
        try write("2026/11/27", "rollout-a.jsonl", line(used: 50) + "\n", age: 3_600)
        try write("2026/11/27", "rollout-z.jsonl", line(used: 13) + "\n", age: 600)
        try write("2026/11/27", "rollout-m.jsonl", #"{"type":"session_meta"}"# + "\n", age: 10)
        #expect(CodexPlanLimits.newest(home: home)?.windows.first?.usedPercent == 13,
                "the newest file has no limits yet: the next newest written says them, whatever the names")
        // A session begun yesterday and resumed today (`codex resume`) writes in yesterday's folder.
        try write("2026/11/26", "rollout-resumed.jsonl", line(used: 31) + "\n", age: 5)
        #expect(CodexPlanLimits.newest(home: home)?.windows.first?.usedPercent == 31,
                "a resumed session's file, in the folder of the day it began, written last")
        #expect(CodexPlanLimits.home(environment: ["CODEX_HOME": home.path]).standardizedFileURL.path
                == home.standardizedFileURL.path)
        #expect(CodexPlanLimits.home(environment: [:]).lastPathComponent == ".codex")
        #expect(CodexPlanLimits.newest(home: home.appendingPathComponent("missing")) == nil)
    }

    @Test("said in one line: each window's use and reset, then credits")
    func summary() throws {
        let limits = try #require(CodexPlanLimits.parse(line: Substring(line())))
        let text = limits.summary(now: Date(timeIntervalSince1970: 1_796_000_000))
        #expect(text.hasPrefix("Weekly 13% used, resets "), "\(text)")
        #expect(text.hasSuffix(" credits"), "\(text)")
    }
}
#endif
