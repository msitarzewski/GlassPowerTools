//
//  CodexPlanLimits.swift
//  Glass Power Tools — GlassTerminal
//
//  How much of the Codex plan is left (agent tabs, phase 1f: `tasks/2026-11/2026-11-27_agent-tabs.md`; the owner,
//  2026-11-27: "how much weekly / 5 hour, etc. token usage do I have left?"). Codex writes its limits into its own
//  session files with every response (`~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl`, an `event_msg` of type
//  `token_count` whose `rate_limits` holds `primary` and `secondary` windows — used percent, window length, reset time —
//  plus `credits` and `plan_type`). The windows are the account's, not a session's, so the newest record of any session
//  says them; no Codex process keeps its file open (checked 2026-11-27), so a tab couldn't be tied to its own file
//  anyway. Read from this Mac's files only: never the vendor, never the user's login.
//

import Foundation

#if os(macOS)
nonisolated struct CodexPlanLimits: Equatable, Sendable {
    struct Window: Equatable {
        var usedPercent: Double
        var minutes: Int?
        var resetsAt: Date?

        /// "5-hour", "Weekly": what Codex's plans call them; else the length in hours or days.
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
    /// The credits left, as Codex writes them; nil for a plan without.
    var credits: Double?
    var unlimitedCredits = false
    var plan: String?
    /// When Codex wrote them: the record's own time.
    var seenAt: Date?

    /// One session file line, if it is a `token_count` event with limits.
    static func parse(line: Substring) -> CodexPlanLimits? {
        guard line.contains("\"rate_limits\""),
              let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let payload = object["payload"] as? [String: Any],
              payload["type"] as? String == "token_count",
              let limits = payload["rate_limits"] as? [String: Any] else { return nil }
        let windows = ["primary", "secondary"].compactMap { key -> Window? in
            guard let window = limits[key] as? [String: Any], let used = number(window["used_percent"]) else { return nil }
            return Window(usedPercent: used, minutes: number(window["window_minutes"]).map { Int($0) },
                          resetsAt: number(window["resets_at"]).map { Date(timeIntervalSince1970: $0) })
        }
        let credits = limits["credits"] as? [String: Any]
        guard !windows.isEmpty || credits != nil else { return nil }
        return CodexPlanLimits(
            windows: windows,
            credits: (credits?["has_credits"] as? Bool) == true ? number(credits?["balance"]) : nil,
            unlimitedCredits: (credits?["unlimited"] as? Bool) == true,
            plan: limits["plan_type"] as? String,
            seenAt: (object["timestamp"] as? String).flatMap(timestamp))
    }

    /// A number Codex writes as a number or, for credits, a string.
    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }

    private static func timestamp(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    /// The last limits in `text`, a session file's end: the newest record wins; a line cut at the start is skipped.
    static func last(in text: String) -> CodexPlanLimits? {
        for line in text.split(separator: "\n").reversed() {
            if let limits = parse(line: line) { return limits }
        }
        return nil
    }

    // MARK: Read from this Mac's session files

    /// Codex's folder: `$CODEX_HOME`, as Codex itself honours, else `~/.codex`.
    static func home(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let home = environment["CODEX_HOME"], !home.isEmpty { return URL(fileURLWithPath: home) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    }

    /// The newest limits any session file holds: the most recently written files first, each read from its end.
    static func newest(home: URL = home(), files: Int = 4, tail: Int = 512 * 1024) -> CodexPlanLimits? {
        for file in newestSessionFiles(in: home.appendingPathComponent("sessions"), count: files) {
            if let text = readTail(of: file, bytes: tail), let limits = last(in: text) { return limits }
        }
        return nil
    }

    /// The session files written most recently, by the time each was written. A session lives in the folder of the day
    /// it began (`YYYY/MM/DD`) and `codex resume` goes on writing there, so the last `days` day folders are all looked
    /// through, not just the newest.
    static func newestSessionFiles(in sessions: URL, count: Int, days: Int = 14) -> [URL] {
        let manager = FileManager.default
        func children(_ url: URL) -> [URL] {
            ((try? manager.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey],
                                               options: [.skipsHiddenFiles])) ?? [])
        }
        func newestFirst(_ urls: [URL]) -> [URL] { urls.sorted { $0.lastPathComponent > $1.lastPathComponent } }
        var dayFolders: [URL] = []
        outer: for year in newestFirst(children(sessions)) {
            for month in newestFirst(children(year)) {
                for day in newestFirst(children(month)) {
                    dayFolders.append(day)
                    if dayFolders.count >= days { break outer }
                }
            }
        }
        func written(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        let found = dayFolders.flatMap { children($0).filter { $0.pathExtension == "jsonl" } }
        return Array(found.sorted { written($0) > written($1) }.prefix(count))
    }

    private static func readTail(of url: URL, bytes: Int) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        try? handle.seek(toOffset: size > UInt64(bytes) ? size - UInt64(bytes) : 0)
        guard let data = try? handle.readToEnd() else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: Said

    /// One line for Get Info: "Weekly 13% used, resets Tue 2:10 PM · 47,590 credits".
    func summary(now: Date = .now, calendar: Calendar = .current) -> String {
        var parts = windows.map { window in
            var text = "\(window.name) \(Int(window.usedPercent.rounded()))% used"
            if let resetsAt = window.resetsAt { text += ", resets \(Self.when(resetsAt, now: now, calendar: calendar))" }
            return text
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
#endif
