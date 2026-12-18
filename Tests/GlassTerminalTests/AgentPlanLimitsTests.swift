//
//  AgentPlanLimitsTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  How much of a coding agent's plan is left, as its own command says it (Plan Limits, 2026-12-15). The known answers
//  are the shapes read on this Mac that day — Claude Code 2.1.348's `/usage` text, Codex 0.177.4's app-server answer,
//  Antigravity 1.5.31's `usage --json` — with made-up numbers and nothing of the account (no ids, addresses or paths).
//

import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import GlassLayers
@testable import GlassTerminal

@Suite("Plan limits, as each agent says them")
struct AgentPlanLimitsTests {
    /// 2026-12-15 20:00 in Chicago (02:00 UTC on the 16th).
    private static let evening = Date(timeIntervalSince1970: 1_797_386_400)
    private static let chicago = TimeZone(identifier: "America/Chicago")!

    private static func utc(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    // MARK: Claude Code

    private static func claudeJSON(_ result: String, turns: Int = 0, cost: Double = 0) -> Data {
        let object: [String: Any] = ["type": "result", "subtype": "success", "is_error": false, "num_turns": turns,
                                     "total_cost_usd": cost, "result": result]
        return try! JSONSerialization.data(withJSONObject: object)
    }

    private static let usageText = """
        You are currently using your subscription to power your Claude Code usage

        Current week (all models): 46% used · day 7 of 7 · resets Dec 16 at 7pm (America/Chicago)
        Current week (Fable): 0% used · resets Dec 16 at 7pm (America/Chicago)

        What's contributing to your usage?
        Approximate · sessions on this machine only · shares overlap

        Last 24h · 120 requests · 3 sessions
          40%  Start fresh when you switch tasks · run /clear
        """

    private static func close(_ value: Double?, _ expected: Double) -> Bool {
        value.map { abs($0 - expected) < 1e-9 } ?? false
    }

    @Test("Claude Code's /usage: the whole plan's week, a model's own week, each reset in its time zone")
    func claudeUsage() throws {
        let limits = try AgentPlanLimits.claudeUsage(Self.claudeJSON(Self.usageText), now: Self.evening)
        let reset = Self.utc("2026-12-17T01:00:00Z")
        #expect(limits.windows.map(\.group) == [nil, "Fable"])
        #expect(limits.windows.map(\.minutes) == [10_080, 10_080])
        #expect(limits.windows.map(\.resetsAt) == [reset, reset])
        #expect(Self.close(limits.windows[0].left, 0.54) && limits.windows[1].left == 1)
        #expect(limits.observedAt == Self.evening)
        let ring = try #require(limits.ring(model: nil, now: Self.evening))
        #expect(Self.close(ring.week, 0.54) && ring.fiveHours == nil)
    }

    @Test("Claude Code's 5-hour window is its current session")
    func claudeSession() throws {
        let text = """
            Current session: 12% used · resets 3pm (America/Chicago)
            Current week (all models): 30% used · resets Dec 18 at 9:30am (America/Chicago)
            """
        let limits = try AgentPlanLimits.claudeUsage(Self.claudeJSON(text), now: Self.evening)
        #expect(limits.windows.map(\.minutes) == [300, 10_080])
        // 3 pm has passed today in Chicago: tomorrow's.
        #expect(limits.windows[0].resetsAt == Self.utc("2026-12-16T21:00:00Z"))
        #expect(limits.windows[1].resetsAt == Self.utc("2026-12-18T15:30:00Z"))
        let ring = try #require(limits.ring(model: nil, now: Self.evening))
        #expect(abs((ring.week ?? 0) - 0.7) < 1e-9 && abs((ring.fiveHours ?? 0) - 0.88) < 1e-9)
    }

    @Test("an answer that took a turn of the model is refused: it would spend the plan it reports")
    func claudeTookATurn() {
        #expect(throws: AgentPlanLimits.ReadError.tookATurn) {
            try AgentPlanLimits.claudeUsage(Self.claudeJSON(Self.usageText, turns: 1), now: Self.evening)
        }
        #expect(throws: AgentPlanLimits.ReadError.tookATurn) {
            try AgentPlanLimits.claudeUsage(Self.claudeJSON(Self.usageText, cost: 0.01), now: Self.evening)
        }
    }

    @Test("words that changed read as nothing, never a guess")
    func claudeWordsChanged() {
        #expect(throws: AgentPlanLimits.ReadError.self) {
            try AgentPlanLimits.claudeUsage(Self.claudeJSON("This week: 46% of your plan"), now: Self.evening)
        }
        #expect(throws: AgentPlanLimits.ReadError.self) {
            try AgentPlanLimits.claudeUsage(Data("not json".utf8), now: Self.evening)
        }
    }

    @Test("reset times as /usage says them", arguments: [
        ("Dec 16 at 7pm", "2026-12-17T01:00:00Z"),
        ("Dec 16 at 7:30pm", "2026-12-17T01:30:00Z"),
        ("Dec 16 at 12am", "2026-12-16T06:00:00Z"),
        ("Dec 16 at 12pm", "2026-12-16T18:00:00Z"),
        ("Dec 16", "2026-12-16T06:00:00Z"),
        ("9pm", "2026-12-16T03:00:00Z"),
        ("7am", "2026-12-16T13:00:00Z"),
        // Read in mid-December, early January is next year's.
        ("Jan 2 at 9am", "2027-01-02T15:00:00Z"),
    ])
    func claudeReset(text: String, expected: String) {
        #expect(AgentPlanLimits.claudeReset(text, timeZone: Self.chicago, now: Self.evening) == Self.utc(expected))
    }

    @Test("reset times that aren't times", arguments: ["13pm", "7:75pm", "Foo 16 at 7pm", "", "soon"])
    func claudeResetRefused(text: String) {
        #expect(AgentPlanLimits.claudeReset(text, timeZone: Self.chicago, now: Self.evening) == nil)
    }

    // MARK: Codex

    @Test("Codex's app server is sent its handshake, then the account's limits as request 1")
    func codexRequests() throws {
        let lines = String(decoding: AgentPlanLimits.codexRequests, as: UTF8.self).split(separator: "\n")
        #expect(lines.count == 3)
        let messages = lines.compactMap { AgentPlanLimits.codexMessage($0) }
        #expect(messages.map { $0["method"] as? String } == ["initialize", "initialized", "account/rateLimits/read"])
        #expect((messages[2]["id"] as? Int) == 1)
        #expect(((messages[0]["params"] as? [String: Any])?["clientInfo"] as? [String: Any])?["name"] != nil)
    }

    private static let codexAnswer = #"{"id":1,"result":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":5,"windowDurationMins":10080,"resetsAt":1797655035}},"rateLimitsByLimitId":{"codex":{"limitId":"codex","planType":"pro","primary":{"usedPercent":100,"windowDurationMins":10080,"resetsAt":1797655035},"secondary":{"usedPercent":20,"windowDurationMins":300,"resetsAt":1797400000},"credits":{"hasCredits":true,"unlimited":false,"balance":"1699.63"}}},"ordinaryUsageAllowed":false}}"#

    @Test("the answer to request 1, among what else the server prints")
    func codexAnswer() throws {
        let lines = [#"{"id":0,"result":{"userAgent":"x"}}"#, #"{"method":"remoteControl/status/changed","params":{}}"#,
                     Self.codexAnswer]
        #expect(AgentPlanLimits.isCodexAnswer(Self.codexAnswer, id: 1))
        #expect(!AgentPlanLimits.isCodexAnswer(lines[0], id: 1) && !AgentPlanLimits.isCodexAnswer(lines[1], id: 1))
        let limits = try AgentPlanLimits.codexRateLimits(try AgentPlanLimits.codexAnswer(lines, id: 1), now: Self.evening)
        // Codex's own bucket, not the single view's.
        #expect(limits.windows.map(\.minutes) == [10_080, 300])
        #expect(limits.windows.map(\.resetsAt) == [Date(timeIntervalSince1970: 1_797_655_035),
                                                   Date(timeIntervalSince1970: 1_797_400_000)])
        #expect(limits.windows[0].left == 0 && Self.close(limits.windows[1].left, 0.8))
        #expect(limits.credits == 1_699.63 && !limits.unlimitedCredits && limits.plan == "pro")
        let ring = try #require(limits.ring(model: nil, now: Self.evening))
        #expect(ring.week == 0 && Self.close(ring.fiveHours, 0.8))
    }

    @Test("an error from the server is a failed read; no answer at all is unreadable")
    func codexError() {
        let error = #"{"id":1,"error":{"code":-32600,"message":"not signed in"}}"#
        #expect(throws: AgentPlanLimits.ReadError.failed("not signed in")) {
            try AgentPlanLimits.codexAnswer([error], id: 1)
        }
        #expect(throws: AgentPlanLimits.ReadError.self) { try AgentPlanLimits.codexAnswer([#"{"id":0}"#], id: 1) }
    }

    @Test("only the single view: read from it; unlimited credits")
    func codexSingleView() throws {
        let result: [String: Any] = ["rateLimits": ["primary": ["usedPercent": 25, "windowDurationMins": 10_080],
                                                    "credits": ["hasCredits": true, "unlimited": true]]]
        let limits = try AgentPlanLimits.codexRateLimits(result, now: Self.evening)
        #expect(limits.windows == [AgentPlanLimits.Window(minutes: 10_080, left: 0.75)])
        #expect(limits.unlimitedCredits && limits.credits == nil)
    }

    // MARK: Antigravity

    private static let antigravityJSON = Data(#"""
        {"conversation_id":"x","status":"SUCCESS","response":"","num_turns":0,"usage":{"total_tokens":0},
         "command":{"name":"usage","data":{"description":"Within each group, models share a weekly limit and a 5-hour limit.",
          "groups":[
           {"name":"Gemini Models","description":"Models within this group: Gemini 4 Neon, Gemini 4 Carbon, Orchestrator (Neon)",
            "buckets":[{"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0.42,"reset_time":"2026-12-16T20:40:18Z"},
                       {"id":"gemini-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":0.96,"reset_time":"2026-12-16T05:09:22.5Z"}]},
           {"name":"Claude and GPT models","description":"Models within this group: Claude Opus 5.5, Claude Sonnet 5.5",
            "buckets":[{"id":"3p-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0.22,"reset_time":"2026-12-21T23:43:46Z"},
                       {"id":"3p-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":1}]}]}}}
        """#.utf8)

    @Test("Antigravity's groups, their models and buckets")
    func antigravityUsage() throws {
        let limits = try AgentPlanLimits.antigravityUsage(Self.antigravityJSON, now: Self.evening)
        #expect(limits.windows.count == 4)
        #expect(limits.windows.map(\.group) == ["Gemini Models", "Gemini Models", "Claude and GPT models",
                                                "Claude and GPT models"])
        #expect(limits.windows[0].models == ["Gemini 4 Neon", "Gemini 4 Carbon", "Orchestrator (Neon)"])
        #expect(limits.windows.map(\.minutes) == [10_080, 300, 10_080, 300])
        #expect(limits.windows[0].resetsAt == Self.utc("2026-12-16T20:40:18Z"))
        #expect(limits.windows[1].resetsAt != nil, "a reset time with fractions of a second")
        #expect(limits.windows[3].resetsAt == nil && limits.windows[3].left == 1)
    }

    @Test("a tab's ring is the group of the model it uses", arguments: [
        ("Claude Opus 5.5", AgentPlanRing(week: 0.22, fiveHours: 1)),
        ("Gemini 4 Neon (High)", AgentPlanRing(week: 0.42, fiveHours: 0.96)),
        ("gemini 4 carbon", AgentPlanRing(week: 0.42, fiveHours: 0.96)),
    ])
    func antigravityRing(model: String, expected: AgentPlanRing) throws {
        let limits = try AgentPlanLimits.antigravityUsage(Self.antigravityJSON, now: Self.evening)
        #expect(limits.ring(model: model, now: Self.evening) == expected)
    }

    @Test("no ring when the model is unknown and every window is a group's: never a guess")
    func antigravityUnknownModel() throws {
        let limits = try AgentPlanLimits.antigravityUsage(Self.antigravityJSON, now: Self.evening)
        #expect(limits.ring(model: nil, now: Self.evening) == nil)
        #expect(limits.ring(model: "Some New Model", now: Self.evening) == nil)
    }

    @Test("a window whose reset has passed is full again")
    func resetPassed() {
        let limits = AgentPlanLimits(windows: [AgentPlanLimits.Window(minutes: 10_080, left: 0.1,
                                                                      resetsAt: Self.evening.addingTimeInterval(-60))],
                                     observedAt: Self.evening.addingTimeInterval(-600))
        #expect(limits.ring(model: nil, now: Self.evening) == AgentPlanRing(week: 1, fiveHours: nil))
    }

    @Test("Get Info's line: each window used, a group named where there are groups, the credits")
    func summary() throws {
        let claude = try AgentPlanLimits.claudeUsage(Self.claudeJSON(Self.usageText), now: Self.evening)
        let said = claude.summary(now: Self.evening)
        #expect(said.hasPrefix("Weekly 46% used, resets "))
        #expect(said.contains(" · Fable: Weekly 0% used, resets "))
        let codex = try AgentPlanLimits.codexRateLimits(try AgentPlanLimits.codexAnswer([Self.codexAnswer], id: 1),
                                                        now: Self.evening)
        #expect(codex.summary(now: Self.evening).hasSuffix(" · 1,700 credits"))
    }

    // MARK: The look

    @MainActor
    @Test("Plan Limits is on unless a window turns it off, and is part of the look Start From replaces")
    func setting() {
        #expect(TerminalLookStyle.resolved(GlassWindowOverrides()).planLimits)
        var window = GlassWindowOverrides()
        window[TerminalWindowSettings.backdropPlanLimits] = false
        #expect(!TerminalLookStyle.resolved(window).planLimits)
        #expect(TerminalWindowSettings.lookStyleKeys.contains(TerminalWindowSettings.backdropPlanLimits.key))
        #expect(TerminalLookStyle.resolved(TerminalLookPreset.agent.applied(to: window)).planLimits)
    }

    @MainActor
    @Test("only the Coding Agent look on this Mac's terminals rings, with Plan Limits on, never in a picture")
    func ringedAgent() {
        let agentLook = TerminalLookStyle.resolved(TerminalLookPreset.agent.applied(to: GlassWindowOverrides()))
        func ringed(_ style: TerminalLookStyle, here: Bool = true, still: Bool = false) -> TerminalAgent? {
            TerminalBackdropView.ringedAgent(style: style, agent: .claudeCode, ringsPlanLimits: here, still: still)
        }
        #expect(ringed(agentLook) == .claudeCode)
        #expect(ringed(agentLook, here: false) == nil)
        #expect(ringed(agentLook, still: true) == nil)
        var off = agentLook
        off.planLimits = false
        #expect(ringed(off) == nil)
        #expect(ringed(TerminalLookStyle.resolved(TerminalLookPreset.aurora.applied(to: GlassWindowOverrides()))) == nil)
        var faint = agentLook
        faint.intensity = 0
        #expect(ringed(faint) == nil)
    }
}

// MARK: - The ring, drawn

@MainActor
@Suite("The Coding Agent look's ring, drawn")
struct AgentPlanRingRenderTests {
    private static let color = Color(red: 0.85, green: 0.47, blue: 0.34)

    /// The red channel, 0 to 1, of each 400 × 300 drawing at the points given.
    private static func reds(ring: AgentPlanRing?, at points: [CGPoint]) throws -> [Double] {
        let view = TerminalAgentBackdrop(agent: .claudeCode, color: color, working: false, still: true,
                                         frameInterval: 1.0 / 30, intensity: 1, ring: ring)
            .frame(width: 400, height: 300)
            .background(Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        let width = image.width, height = image.height
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        try #require(drawn && width == 400 && height == 300, "the drawing is \(width) × \(height)")
        // The brightest red within a pixel of each point: the line is a few points wide.
        return points.map { point in
            var brightest = 0
            for dx in -1...1 {
                for dy in -1...1 {
                    let x = Int(point.x.rounded()) + dx, y = Int(point.y.rounded()) + dy
                    brightest = max(brightest, Int(pixels[(y * width + x) * 4]))
                }
            }
            return Double(brightest) / 255
        }
    }

    /// A point on the week's ring, `degrees` clockwise from twelve o'clock, in a 400 × 300 drawing: the mark is 0.42 of
    /// the shorter side across, the ring 1.5 times that.
    private static func onTheWeek(_ degrees: Double) -> CGPoint {
        let radius = 300 * 0.42 * TerminalAgentBackdrop.ringDiameter / 2
        let angle = degrees * .pi / 180
        return CGPoint(x: 200 + radius * sin(angle), y: 150 - radius * cos(angle))
    }

    @Test("a quarter of the week left: lit from twelve to three o'clock, a faint track elsewhere, none without a ring")
    func quarter() throws {
        let points = [Self.onTheWeek(45), Self.onTheWeek(135), Self.onTheWeek(225), Self.onTheWeek(315)]
        let ringed = try Self.reds(ring: AgentPlanRing(week: 0.25), at: points)
        let plain = try Self.reds(ring: nil, at: points)
        #expect(ringed[0] - plain[0] > 0.35, "lit at half past one: \(ringed[0]) over \(plain[0])")
        for index in 1..<4 {
            let added = ringed[index] - plain[index]
            #expect(added > 0.03 && added < 0.25, "the track only at point \(index): \(ringed[index]) over \(plain[index])")
        }
    }

    @Test("the 5-hour window is a thinner ring inside the week's")
    func fiveHours() throws {
        let radius = 300 * 0.42 * TerminalAgentBackdrop.ringDiameter / 2
        let width = TerminalAgentBackdrop.ringWidth(side: 300 * 0.42)
        let inner = radius - width * 1.9
        let point = CGPoint(x: 200 + inner * sin(.pi / 4), y: 150 - inner * cos(.pi / 4))
        let both = try Self.reds(ring: AgentPlanRing(week: 0, fiveHours: 1), at: [point])
        let weekOnly = try Self.reds(ring: AgentPlanRing(week: 0), at: [point])
        #expect(both[0] - weekOnly[0] > 0.3, "the inner ring at half past one: \(both[0]) over \(weekOnly[0])")
    }
}
