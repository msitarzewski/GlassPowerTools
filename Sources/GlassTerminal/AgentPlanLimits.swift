//
//  AgentPlanLimits.swift
//  Glass Power Tools — GlassTerminal
//
//  How much of a coding agent's plan is left, as the agent's own command says it (the owner, 2026-12-15: "poll an API
//  for each of the agents in use and show a simon like ring", then "what if it's a background image option? The agent
//  logo with a ring of availability around it?!" — in each tab, "just that agent"). Each agent answers with its own
//  sign-in; the app never reads a login or calls a vendor itself:
//
//  - Claude Code: `claude -p /usage`, which it answers itself, with no turn and nothing spent. Text: "Current week (all
//    models): 46% used · day 7 of 7 · resets Dec 16 at 7pm (America/Chicago)"; "Current session" is the 5-hour window.
//    Its words are its own and may change with a version, as its dialogs' did (2026-12-13): then nothing is read, and
//    nothing is shown.
//  - Codex: its app server's `account/rateLimits/read` (JSON-RPC; an experimental protocol, `codex app-server
//    generate-json-schema`): windows with the share used, their length and reset, and credits.
//  - Antigravity: `agy usage --json`: each group of models (Gemini; Claude and GPT) with weekly and 5-hour buckets.
//
//  The windows are the account's, not a terminal's: every tab running the same agent shares one answer.
//  `tasks/2026-12/2026-12-15_agent-plan-limits-ring.md`.
//

import Foundation

nonisolated struct AgentPlanLimits: Equatable, Sendable {
    struct Window: Equatable, Sendable {
        /// What it covers, as the agent names it ("Fable", "Claude and GPT models"); nil for the whole plan.
        var group: String?
        /// The models in `group`, where the agent lists them (Antigravity), to tell which a terminal's model is in.
        var models: [String] = []
        /// Its length in minutes: 300 for the 5-hour window, 10,080 for the week; nil where the agent doesn't say.
        var minutes: Int?
        /// The share left, 0 to 1.
        var left: Double
        var resetsAt: Date?

        var isWeek: Bool { minutes == 10_080 }
        var isFiveHours: Bool { minutes == 300 }

        /// "Weekly", "5-hour", or its length.
        var name: String {
            switch minutes {
            case 300?: "5-hour"
            case 10_080?: "Weekly"
            case let minutes? where minutes % 1_440 == 0: "\(minutes / 1_440)-day"
            case let minutes? where minutes % 60 == 0: "\(minutes / 60)-hour"
            case let minutes?: "\(minutes)-minute"
            case nil: "Window"
            }
        }
    }

    var windows: [Window]
    /// The credits left, where the plan has them (Codex).
    var credits: Double?
    var unlimitedCredits = false
    var plan: String?
    /// When the agent said it.
    var observedAt: Date

    enum ReadError: Error, Equatable, CustomStringConvertible {
        /// The agent's command isn't on this Mac.
        case notInstalled
        /// It ran and failed, or didn't answer in time; what it said.
        case failed(String)
        /// Its answer wasn't what it was read as: its words or format changed.
        case unreadable(String)
        /// It went to the model for this, which would spend the plan it reports: never asked that way again.
        case tookATurn

        var description: String {
            switch self {
            case .notInstalled: "not installed"
            case .failed(let words): "failed: \(words)"
            case .unreadable(let why): "unreadable: \(why)"
            case .tookATurn: "answered with a turn of the model"
            }
        }
    }
}

// MARK: - The ring

/// What a terminal's ring shows: the share of the week left and of the 5-hour window, each where the plan has it.
nonisolated struct AgentPlanRing: Equatable, Sendable {
    var week: Double?
    var fiveHours: Double?
}

nonisolated extension AgentPlanLimits {
    /// The ring for a terminal whose agent uses `model`, as the agent names it (nil where unknown): the windows of the
    /// group that model is in, else the whole plan's. A window whose reset has passed is full again until the next
    /// read. Nil when there's nothing to show: every window is a group's and the model is in none of them.
    func ring(model: String?, now: Date = .now) -> AgentPlanRing? {
        let group = model.flatMap(groupHolding)
        let chosen = windows.filter { $0.group == group }
        func share(_ window: Window?) -> Double? {
            guard let window else { return nil }
            if let resetsAt = window.resetsAt, resetsAt <= now { return 1 }
            return min(1, max(0, window.left))
        }
        let week = chosen.first(where: \.isWeek)
            ?? chosen.filter { ($0.minutes ?? 0) >= 1_440 }.max { ($0.minutes ?? 0) < ($1.minutes ?? 0) }
        let ring = AgentPlanRing(week: share(week), fiveHours: share(chosen.first(where: \.isFiveHours)))
        return ring.week == nil && ring.fiveHours == nil ? nil : ring
    }

    /// The group whose models include `model`: "Gemini 4 Neon (High)" is in a group that lists "Gemini 4 Neon".
    func groupHolding(_ model: String) -> String? {
        let name = Self.bareModelName(model)
        guard !name.isEmpty else { return nil }
        return windows.first { window in window.models.contains { Self.bareModelName($0) == name } }?.group
    }

    /// A model's name without its effort in brackets, in lower case: "gemini 4 neon".
    static func bareModelName(_ model: String) -> String {
        model.replacing(/\s*\([^)]*\)\s*$/, with: "").trimmingCharacters(in: .whitespaces).lowercased()
    }

    // MARK: Said in Get Info

    /// One line for Get Info: "Weekly 46% used, resets Wed 7:00 PM", with each group named where there are groups,
    /// and the credits.
    func summary(now: Date = .now, calendar: Calendar = .current) -> String {
        var parts: [String] = []
        var groups: [String?] = []
        for window in windows where !groups.contains(window.group) { groups.append(window.group) }
        for group in groups {
            let said = windows.filter { $0.group == group }.map { window in
                var text = "\(window.name) \(Int(((1 - window.left) * 100).rounded()))% used"
                if let resetsAt = window.resetsAt, resetsAt > now {
                    text += ", resets \(Self.when(resetsAt, now: now, calendar: calendar))"
                }
                return text
            }.joined(separator: ", ")
            parts.append(group.map { "\($0): \(said)" } ?? said)
        }
        if unlimitedCredits {
            parts.append("unlimited credits")
        } else if let credits {
            parts.append("\(credits.formatted(.number.precision(.fractionLength(0)))) credits")
        }
        return parts.joined(separator: " · ")
    }

    /// A reset time: the time today, else the weekday and time within the week, else the date.
    static func when(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return date.formatted(date: .omitted, time: .shortened) }
        if date > now, date.timeIntervalSince(now) < 6 * 86_400 {
            return date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

// MARK: - Claude Code: `claude -p /usage`

nonisolated extension AgentPlanLimits {
    /// Claude Code's `/usage` in print mode, as JSON (`--output-format json`): its `result` is the text the command
    /// shows. It must have been answered without a turn of the model.
    static func claudeUsage(_ data: Data, now: Date) throws -> AgentPlanLimits {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = object["result"] as? String else {
            throw ReadError.unreadable("not Claude Code's JSON")
        }
        let turns = (object["num_turns"] as? NSNumber)?.intValue ?? 0
        let cost = (object["total_cost_usd"] as? NSNumber)?.doubleValue ?? 0
        guard turns == 0, cost == 0 else { throw ReadError.tookATurn }
        let windows = result.split(whereSeparator: \.isNewline).compactMap { claudeWindow(String($0), now: now) }
        guard !windows.isEmpty else { throw ReadError.unreadable("no \"Current week\" or \"Current session\" line") }
        return AgentPlanLimits(windows: windows, observedAt: now)
    }

    /// One line of `/usage`: "Current week (all models): 46% used · day 7 of 7 · resets Dec 16 at 7pm
    /// (America/Chicago)", "Current week (Fable): 0% used · resets …", "Current session: 12% used · resets 3pm (…)".
    static func claudeWindow(_ line: String, now: Date) -> Window? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let match = trimmed.wholeMatch(of: /Current (session|week)(?: \(([^)]+)\))?: (\d{1,3})% used(.*)/),
              let used = Double(match.3) else { return nil }
        let group = match.2.map(String.init).flatMap { $0.lowercased() == "all models" ? nil : $0 }
        var resetsAt: Date?
        if let reset = match.4.firstMatch(of: /resets (.+) \(([^)]+)\)\s*$/) {
            resetsAt = claudeReset(String(reset.1), timeZone: TimeZone(identifier: String(reset.2)) ?? .current,
                                   now: now)
        }
        return Window(group: group, minutes: match.1 == "week" ? 10_080 : 300, left: max(0, 1 - used / 100),
                      resetsAt: resetsAt)
    }

    /// A reset time as `/usage` says it, in `timeZone`: "Dec 16 at 7pm", "Dec 16 at 7:30pm", "7pm" (the next 7 pm),
    /// "Dec 16" (its midnight). A date more than a day behind `now` is next year's: a reset in early January, read in
    /// late December.
    static func claudeReset(_ text: String, timeZone: TimeZone, now: Date) -> Date? {
        guard let match = text.trimmingCharacters(in: .whitespaces)
            .wholeMatch(of: /(?:([A-Za-z]{3}) (\d{1,2})(?: at )?)?(?:(\d{1,2})(?::(\d{2}))?(am|pm))?/),
            match.1 != nil || match.3 != nil else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var hour = 0, minute = 0
        if let hours = match.3.flatMap({ Int($0) }) {
            guard (1...12).contains(hours) else { return nil }
            hour = hours % 12 + (match.5 == "pm" ? 12 : 0)
            minute = match.4.flatMap { Int($0) } ?? 0
            guard minute < 60 else { return nil }
        }
        let today = calendar.dateComponents([.year, .month, .day], from: now)
        if let monthName = match.1, let day = match.2.flatMap({ Int($0) }) {
            let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
            guard let month = months.firstIndex(of: monthName.lowercased()).map({ $0 + 1 }), let year = today.year,
                  var date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour,
                                                                minute: minute)) else { return nil }
            if date < now.addingTimeInterval(-86_400),
               let next = calendar.date(from: DateComponents(year: year + 1, month: month, day: day, hour: hour,
                                                             minute: minute)) {
                date = next
            }
            return date
        }
        guard let date = calendar.date(from: DateComponents(year: today.year, month: today.month, day: today.day,
                                                            hour: hour, minute: minute)) else { return nil }
        return date > now ? date : calendar.date(byAdding: .day, value: 1, to: date)
    }
}

// MARK: - Codex: its app server's `account/rateLimits/read`

nonisolated extension AgentPlanLimits {
    /// The requests Codex's app server is sent, one JSON object a line: the handshake, then the account's limits as
    /// request 1.
    static let codexRequests: Data = {
        let lines: [[String: Any]] = [
            ["method": "initialize", "id": 0,
             "params": ["clientInfo": ["name": "glass-power-tools", "title": "Glass Power Tools", "version": "1"]]],
            ["method": "initialized"],
            ["method": "account/rateLimits/read", "id": 1],
        ]
        return lines.reduce(into: Data()) { data, line in
            data.append((try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])) ?? Data())
            data.append(UInt8(ascii: "\n"))
        }
    }()

    /// The answer to request `id` among the lines the app server printed.
    static func codexAnswer(_ lines: [String], id: Int) throws -> [String: Any] {
        for line in lines {
            guard let object = codexMessage(line), (object["id"] as? NSNumber)?.intValue == id else { continue }
            if let error = object["error"] as? [String: Any] {
                throw ReadError.failed((error["message"] as? String) ?? "an error")
            }
            guard let result = object["result"] as? [String: Any] else { throw ReadError.unreadable("no result") }
            return result
        }
        throw ReadError.unreadable("no answer to request \(id)")
    }

    /// One line as a JSON-RPC message; nil for anything else.
    static func codexMessage(_ line: some StringProtocol) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
    }

    /// Whether `line` is the answer to request `id`.
    static func isCodexAnswer(_ line: some StringProtocol, id: Int) -> Bool {
        line.contains("\"id\"") && (codexMessage(line)?["id"] as? NSNumber)?.intValue == id
    }

    /// The result of `account/rateLimits/read`: Codex's own bucket (`rateLimitsByLimitId.codex`, else the single
    /// `rateLimits`), its primary and secondary windows, and the credits.
    static func codexRateLimits(_ result: [String: Any], now: Date) throws -> AgentPlanLimits {
        let byID = result["rateLimitsByLimitId"] as? [String: Any]
        guard let snapshot = (byID?["codex"] as? [String: Any]) ?? (result["rateLimits"] as? [String: Any]) else {
            throw ReadError.unreadable("no rate limits")
        }
        let windows = ["primary", "secondary"].compactMap { key -> Window? in
            guard let window = snapshot[key] as? [String: Any], let used = number(window["usedPercent"]) else { return nil }
            return Window(minutes: number(window["windowDurationMins"]).map { Int($0) },
                          left: max(0, 1 - used / 100),
                          resetsAt: number(window["resetsAt"]).map { Date(timeIntervalSince1970: $0) })
        }
        let credits = snapshot["credits"] as? [String: Any]
        guard !windows.isEmpty || credits != nil else { throw ReadError.unreadable("no windows") }
        return AgentPlanLimits(
            windows: windows,
            credits: (credits?["hasCredits"] as? Bool) == true ? number(credits?["balance"]) : nil,
            unlimitedCredits: (credits?["unlimited"] as? Bool) == true,
            plan: snapshot["planType"] as? String,
            observedAt: now)
    }

    /// A number written as a number or, for credits, a string.
    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }
}

// MARK: - Antigravity: `agy usage --json`

nonisolated extension AgentPlanLimits {
    /// `agy usage --json`: `command.data.groups`, each with the models it covers ("Models within this group: Gemini 4
    /// Neon, …") and its buckets (`window` "weekly" or "5h", `remaining_fraction`, `reset_time`).
    static func antigravityUsage(_ data: Data, now: Date) throws -> AgentPlanLimits {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let command = object["command"] as? [String: Any],
              let groups = (command["data"] as? [String: Any])?["groups"] as? [[String: Any]] else {
            throw ReadError.unreadable("not Antigravity's usage JSON")
        }
        guard ((object["num_turns"] as? NSNumber)?.intValue ?? 0) == 0 else { throw ReadError.tookATurn }
        var windows: [Window] = []
        for group in groups {
            let name = group["name"] as? String
            let models = (group["description"] as? String).map(antigravityModels) ?? []
            for bucket in group["buckets"] as? [[String: Any]] ?? [] {
                guard let left = (bucket["remaining_fraction"] as? NSNumber)?.doubleValue else { continue }
                let minutes: Int? = switch bucket["window"] as? String {
                case "weekly": 10_080
                case "5h": 300
                default: nil
                }
                windows.append(Window(group: name, models: models, minutes: minutes, left: min(1, max(0, left)),
                                      resetsAt: (bucket["reset_time"] as? String).flatMap(isoDate)))
            }
        }
        guard !windows.isEmpty else { throw ReadError.unreadable("no buckets") }
        return AgentPlanLimits(windows: windows, observedAt: now)
    }

    /// "Models within this group: Gemini 4 Neon, Gemini 4 Carbon" → the names.
    static func antigravityModels(_ description: String) -> [String] {
        guard let colon = description.firstIndex(of: ":") else { return [] }
        return description[description.index(after: colon)...]
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))) }
            .filter { !$0.isEmpty }
    }

    private static func isoDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text)
    }
}
