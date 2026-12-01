//
//  CodexSubagents.swift
//  Glass Power Tools — GlassTerminal
//
//  How many sub-agents a Codex tab has at work (the owner, 2026-11-28: "do Codex's background agents too", after
//  Claude Code's count on a tab's mark). Codex 0.172 says nothing of them to the terminal: its OSC 7501 reports are
//  its own state only, its live list of them is in a sidebar it opens only when one is chosen, and its transcript's
//  "Waiting for 3 agents" scrolls away. Its own files say it, from Codex's source at `rust-v0.172.0` and this Mac's
//  files (2026-11-28):
//  - its terminal title is, by default, its activity, the thread's name and the project: "⠋ Fix the build | app",
//    the spinner joined by a space and the rest by " | ", the name cut to 48 characters with "…"
//    (`tui/src/chatwidget/status_surfaces.rs`, `bottom_pane/title_setup.rs`);
//  - `~/.codex/session_index.jsonl` names each thread: `{"id", "thread_name", "updated_at"}`, the newest last;
//  - a sub-agent's session file (`~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl`) begins with its `session_meta`,
//    whose `source` is `{"subagent": {"thread_spawn": {"parent_thread_id", "depth", "agent_path", …}}}` (Codex's own
//    approval reviewers are `{"subagent": {"other": "guardian"}}`, not agents it was asked for);
//  - each of its tasks is an `event_msg` of type `task_started`, then `task_complete` or `turn_aborted`.
//  Codex runs its threads in a background service that holds every session file, so a tab can't be tied to its
//  thread by its processes; its title is the tie. A title Codex wasn't left to set, or a thread not yet named, says
//  nothing, and the count is 0. This Mac's files only: a Codex on another machine isn't counted.
//

import Foundation

#if os(macOS)
nonisolated enum CodexSubagents {
    /// `~/.codex`, or where `CODEX_HOME` puts it.
    static func home(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        CodexPlanLimits.home(environment: environment)
    }

    /// Codex's spinner frames, which lead its title while it works.
    static let spinner: Set<Character> = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"]

    /// The thread's name in a title Codex set by its default items: what comes after its spinner (or another single
    /// glyph it puts there) and before the last " | " (the project). Nil when there is no project part, as for a
    /// thread not yet named, whose title is the project alone.
    static func threadName(fromTitle title: String) -> String? {
        var text = Substring(title.trimmingCharacters(in: .whitespaces))
        if let first = text.first, spinner.contains(first) || (!first.isLetter && !first.isNumber && text.dropFirst().first == " ") {
            text = text.dropFirst().drop { $0 == " " }
        }
        guard let bar = text.range(of: " | ", options: .backwards) else { return nil }
        let name = text[..<bar.lowerBound].trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// The newest thread so named in `session_index.jsonl` (its last lines read); a name cut short in the title
    /// matches a longer one that begins the same. Codex 0.172's title keeps 45 characters of a longer name and adds
    /// "..." (`truncate_terminal_title_part`, seen in the VM 2026-11-30: "Run the shell command glass list and tell
    /// me ..."); a name Codex itself cut ends "…".
    static func threadID(named name: String, index: URL, tail: Int = 256 * 1024) -> String? {
        readTail(of: index, bytes: tail).flatMap { threadID(named: name, inIndex: $0) }
    }

    /// The same, in the index's text already read.
    static func threadID(named name: String, inIndex text: String) -> String? {
        for line in text.split(separator: "\n").reversed() {
            guard let (id, named) = entry(line) else { continue }
            if title(name, shows: named) { return id }
        }
        return nil
    }

    /// How many threads the index has by this name now (each thread's newest line), matched as `threadID` matches.
    /// More than one, and two tabs can show the name of different threads; one, and two tabs showing it show the same.
    static func threadCount(named name: String, inIndex text: String) -> Int {
        var current: [String: String] = [:]
        for line in text.split(separator: "\n") {
            if let (id, named) = entry(line) { current[id] = named }
        }
        return current.values.filter { title(name, shows: $0) }.count
    }

    /// An index line's thread and name.
    private static func entry(_ line: Substring) -> (id: String, name: String)? {
        guard line.contains("\"thread_name\""),
              let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let id = object["id"] as? String, let named = object["thread_name"] as? String else { return nil }
        return (id, named)
    }

    /// Whether a name read from a title is `named`, whole or cut short.
    private static func title(_ name: String, shows named: String) -> Bool {
        let cut = name.hasSuffix("...") ? String(name.dropLast(3)) : name.hasSuffix("…") ? String(name.dropLast()) : nil
        return named == name || cut.map { !$0.isEmpty && named.hasPrefix($0) } == true
    }

    /// A session file's spawn: the thread whose agent spawned it; nil for a thread a person started, or Codex's own
    /// reviewers.
    static func parent(ofSessionMeta line: Substring) -> String? {
        guard line.contains("\"thread_spawn\""),
              let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              object["type"] as? String == "session_meta",
              let payload = object["payload"] as? [String: Any],
              let source = payload["source"] as? [String: Any],
              let subagent = source["subagent"] as? [String: Any],
              let spawn = subagent["thread_spawn"] as? [String: Any] else { return nil }
        return spawn["parent_thread_id"] as? String
    }

    /// The thread a session file holds: its `session_meta`'s `id`.
    static func id(ofSessionMeta line: Substring) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              object["type"] as? String == "session_meta",
              let payload = object["payload"] as? [String: Any] else { return nil }
        return payload["id"] as? String
    }

    /// Whether a session file's last task is under way: its last `task_started` after its last finish. Nil when its
    /// tail holds neither (a long task's output since).
    static func taskUnderway(in text: Substring) -> Bool? {
        for line in text.split(separator: "\n").reversed() where line.contains("\"event_msg\"") {
            if line.contains("\"type\":\"task_started\"") { return true }
            if line.contains("\"type\":\"task_complete\"") || line.contains("\"type\":\"turn_aborted\"") { return false }
        }
        return nil
    }

    /// A sub-agent's session: its thread, the thread that spawned it, and its file.
    struct Spawn: Equatable {
        var id: String
        var parent: String
        var file: URL
    }

    /// What the reader keeps between counts: each session file's spawn, read once (its first line never changes).
    final class Memory: @unchecked Sendable {
        private let lock = NSLock()
        private var spawns: [URL: Spawn?] = [:]

        func spawn(of file: URL) -> Spawn?? { lock.withLock { spawns[file] } }
        func remember(_ spawn: Spawn?, of file: URL) { lock.withLock { spawns[file] = spawn } }
    }

    /// How many of `thread`'s sub-agents — and theirs — are at work: their session files written in the last
    /// `window`, their last task under way (or, with no task in their tail, written in the last `quiet`).
    static func working(under thread: String, sessions: URL, memory: Memory, now: Date = .now,
                        window: TimeInterval = 2 * 3_600, quiet: TimeInterval = 600) -> Int {
        let manager = FileManager.default
        var spawns: [Spawn] = []
        for file in recentSessionFiles(in: sessions, since: now.addingTimeInterval(-window)) {
            let known: Spawn?
            if let remembered = memory.spawn(of: file) {
                known = remembered
            } else {
                let first = firstLine(of: file)
                known = first.flatMap { line in
                    parent(ofSessionMeta: line).flatMap { parent in
                        id(ofSessionMeta: line).map { Spawn(id: $0, parent: parent, file: file) }
                    }
                }
                // A file still being begun has no whole first line yet: asked again next time.
                if first != nil { memory.remember(known, of: file) }
            }
            if let known { spawns.append(known) }
        }
        // The thread's own, then theirs.
        var family: Set<String> = [thread]
        var grew = true
        while grew {
            grew = false
            for spawn in spawns where family.contains(spawn.parent) && !family.contains(spawn.id) {
                family.insert(spawn.id)
                grew = true
            }
        }
        return spawns.filter { family.contains($0.parent) }.filter { spawn in
            let written = (try? manager.attributesOfItem(atPath: spawn.file.path)[.modificationDate] as? Date) ?? .distantPast
            switch readTail(of: spawn.file, bytes: 256 * 1024).flatMap({ taskUnderway(in: Substring($0)) }) {
            case true?: return true
            case false?: return false
            case nil: return now.timeIntervalSince(written) < quiet
            }
        }.count
    }

    /// The count for a tab whose Codex set `title`: 0 when the title doesn't name a thread Codex knows.
    static func working(title: String, home: URL = home(), memory: Memory, now: Date = .now) -> Int {
        guard let name = threadName(fromTitle: title),
              let thread = threadID(named: name, index: home.appendingPathComponent("session_index.jsonl")) else { return 0 }
        return working(under: thread, sessions: home.appendingPathComponent("sessions"), memory: memory, now: now)
    }

    // MARK: The thread a tab shows

    /// Whether Codex's index has named `thread`. Codex names a new thread with a model call of its own once its first
    /// turn is under way, so a command early in that turn comes before the name (the VM on a local model,
    /// 2026-11-30: a command 3 s into the turn, the name 27 s after it).
    static func isNamed(_ thread: String, inIndex text: String) -> Bool {
        text.split(separator: "\n").contains { line in
            guard line.contains(thread),
                  let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return false }
            return object["id"] as? String == thread && (object["thread_name"] as? String)?.isEmpty == false
        }
    }

    /// The thread a person started that `thread` belongs to: itself, or for a sub-agent's, the thread that spawned it
    /// (and so on up), by the spawns its session files record. A thread whose file isn't among the last `days` days'
    /// is taken as the top.
    static func rootThread(of thread: String, sessions: URL, days: Int = 7, depth: Int = 8) -> String {
        var current = thread
        var seen: Set<String> = [thread]
        for _ in 0..<depth {
            guard let file = sessionFile(of: current, in: sessions, days: days),
                  let line = firstLine(of: file), let parent = parent(ofSessionMeta: line), seen.insert(parent).inserted
            else { break }
            current = parent
        }
        return current
    }

    /// The session file of `thread`: `rollout-<when>-<thread>.jsonl` in one of the last `days` days' folders.
    static func sessionFile(of thread: String, in sessions: URL, days: Int, calendar: Calendar = .current) -> URL? {
        guard !thread.isEmpty else { return nil }
        let suffix = "-" + thread + ".jsonl"
        for offset in 0..<max(1, days) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: .now) else { continue }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            guard let year = parts.year, let month = parts.month, let date = parts.day else { continue }
            let folder = sessions.appendingPathComponent(String(format: "%04d/%02d/%02d", year, month, date), isDirectory: true)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            if let name = names.first(where: { $0.hasPrefix("rollout-") && $0.hasSuffix(suffix) }) {
                return folder.appendingPathComponent(name)
            }
        }
        return nil
    }

    // MARK: Files

    /// Session files written since `since`: today's and yesterday's folders (a day folder is the file's start).
    static func recentSessionFiles(in sessions: URL, since: Date, calendar: Calendar = .current) -> [URL] {
        let manager = FileManager.default
        var days: [URL] = []
        for offset in [0, -1] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: .now) else { continue }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            guard let year = parts.year, let month = parts.month, let date = parts.day else { continue }
            days.append(sessions.appendingPathComponent(String(format: "%04d/%02d/%02d", year, month, date), isDirectory: true))
        }
        return days.flatMap { day in
            ((try? manager.contentsOfDirectory(at: day, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
                .filter { $0.pathExtension == "jsonl" }
                .filter { file in
                    let written = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return written >= since
                }
        }
    }

    /// A file's first line, when it has a whole one.
    static func firstLine(of file: URL, limit: Int = 512 * 1024) -> Substring? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: limit), let end = data.firstIndex(of: UInt8(ascii: "\n")) else { return nil }
        return Substring(String(decoding: data[..<end], as: UTF8.self))
    }

    static func readTail(of file: URL, bytes: Int) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        try? handle.seek(toOffset: size > UInt64(bytes) ? size - UInt64(bytes) : 0)
        guard let data = try? handle.readToEnd() else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
#endif
