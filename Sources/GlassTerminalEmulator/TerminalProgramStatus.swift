//
//  TerminalProgramStatus.swift
//  Glass Power Tools — GlassTerminalEmulator
//
//  What the program in a terminal says it is doing (agent tabs, phase 1: `tasks/2026-11/2026-11-27_agent-tabs.md`).
//  The Program Status Protocol (OSC 7501, https://www.superlogical.com/rex/docs/build/program-status): a program
//  reports idle, working, done, blocked on the user (and on what: permission, a question, a login) or error. Codex and
//  OpenCode send it inside tmux unasked; Pi does with `PI_PROGRAM_STATUS=1`; Claude Code and Antigravity send it only
//  where the terminal answered the protocol's query (VM runs, 2026-11-27).
//
//  The terminal keeps a set of records, one per id: a report with no id is the root record (the program itself), one
//  with an id a child (OpenCode reports one per session). Each report replaces its record whole; `clear` removes a
//  record and every record beneath it, or every record. Everything in a report is untrusted input from a program that
//  already controls the screen, so every limit the spec sets is kept, a report that breaks one is dropped whole, and
//  text with control characters is refused.
//

import Foundation
import Observation
import SwiftTerm

/// Hears OSC 7501 in a terminal's output. Made with the terminal, beside its prompt tracker, so the first report a
/// program sends is heard; the terminal's model takes what it hears (`SwiftTermHostModel.programStatus`).
@MainActor
public final class TerminalProgramStatusReader {
    /// Each report's body: what follows `7501;`.
    public var onReport: ((ArraySlice<UInt8>) -> Void)?

    /// The answer to the support query: `?` alone means the spec's five states and three kinds.
    public static let queryAnswer = "\u{1B}]7501;?\u{1B}\\"

    public init(terminal: Terminal) {
        // The app's handlers come before SwiftTerm's own codes; the parser calls them as output is read, on the main
        // actor (as `TerminalPromptTracker`'s).
        terminal.parser.oscHandlers[7501] = { [weak self, weak terminal] data in
            MainActor.assumeIsolated {
                // The support query is answered, as a supporting terminal must: Claude Code, Antigravity and Pi report
                // only then. Where tmux stands between (control mode, D83) the engines drop it as they drop every
                // answer the terminal makes there: tmux has answered DA1 already, and a late answer would arrive as
                // typing.
                if TerminalProgramReport.parse(data) == .query { terminal?.sendResponse(text: Self.queryAnswer) }
                self?.onReport?(data)
            }
        }
    }
}

/// One record's state.
public enum TerminalProgramState: String, Sendable, Equatable, CaseIterable {
    case idle, working, done, blocked, error
}

/// What a blocked program waits for.
public enum TerminalProgramBlockedKind: String, Sendable, Equatable {
    /// Approval to do something.
    case permission
    /// An answer the user must give.
    case question
    /// A login, token or credential.
    case auth
}

/// What a program said about itself or one of its parts.
public struct TerminalProgramRecord: Sendable, Equatable {
    /// Nil for the root record (the program itself); else a path such as `build/test`.
    public var id: String?
    public var state: TerminalProgramState
    /// With `blocked` only.
    public var kind: TerminalProgramBlockedKind?
    /// A stable name for the program (`codex`, `opencode`, `pi`); a child without one takes its nearest ancestor's.
    public var app: String?
    /// A short label, decoded.
    public var title: String?
    /// One line: what it is doing, waiting for or finished, decoded.
    public var message: String?
    /// 0–100, with `working` or `blocked` only.
    public var progress: Int?

    /// `title` and `message` as they may be shown outside the terminal's grid: without the invisible characters that
    /// reorder or hide text (bidirectional overrides and isolates, zero-width marks), which the spec says to disarm.
    public var shownTitle: String? { title.map(Self.disarmed) }
    public var shownMessage: String? { message.map(Self.disarmed) }

    static func disarmed(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { scalar in
            !((0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
              || (0x200B...0x200F).contains(scalar.value) || scalar.value == 0x061C || scalar.value == 0xFEFF)
        }))
    }

    public init(id: String? = nil, state: TerminalProgramState, kind: TerminalProgramBlockedKind? = nil,
                app: String? = nil, title: String? = nil, message: String? = nil, progress: Int? = nil) {
        self.id = id
        self.state = state
        self.kind = kind
        self.app = app
        self.title = title
        self.message = message
        self.progress = progress
    }
}

/// One OSC 7501 sequence, read.
public enum TerminalProgramReport: Sendable, Equatable {
    /// `OSC 7501 ; ?`: the program asks whether the terminal supports the protocol.
    case query
    /// Replace the record the report addresses.
    case set(TerminalProgramRecord)
    /// Remove the record with this id and every record beneath it; nil removes every record.
    case clear(id: String?)

    /// The spec's limits (its "Limits" table).
    enum Limit {
        /// The whole sequence, OSC through ST: the body is that less `ESC ] 7501 ;` and `ESC \`.
        static let body = 4096 - 7 - 2
        static let key = 16
        static let messageEncoded = 2732
        static let messageDecoded = 2048
        static let titleEncoded = 256
        static let titleDecoded = 192
        static let app = 32
        static let idTotal = 128
        static let idSegment = 32
        static let idDepth = 8
    }

    /// Reads the body of an OSC 7501 sequence (what follows `7501;`). Nil when the report is to be ignored whole: no
    /// recognised state, a malformed id, a limit broken, text that isn't base64 or carries a control character.
    public static func parse<Bytes: Collection>(_ body: Bytes) -> TerminalProgramReport? where Bytes.Element == UInt8 {
        guard body.count <= Limit.body else { return nil }
        // A stray byte only spoils its own pair: undecodable bytes become U+FFFD, which no key or value may hold.
        let text = String(decoding: body, as: UTF8.self)
        if text.trimmingCharacters(in: .whitespaces).hasPrefix("?") { return .query }

        var pairs: [String: String] = [:]
        for item in text.split(separator: ":", omittingEmptySubsequences: true) {
            guard let equals = item.firstIndex(of: "=") else { continue }   // no `=`: skipped
            let key = item[..<equals].trimmingCharacters(in: .whitespaces)
            let value = item[item.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, key.utf8.allSatisfy({ $0 >= 0x61 && $0 <= 0x7A }) else { continue }   // [a-z]+
            guard key.utf8.count <= Limit.key else { return nil }                                      // a limit
            guard value.utf8.allSatisfy(isValueByte) else { continue }                                 // a stray byte
            pairs[key] = value                                                                         // last wins
        }

        var id: String?
        if let raw = pairs["id"] {
            guard isValidID(raw) else { return nil }   // never falls back to the root record
            id = raw
        }
        guard let stateName = pairs["state"] else { return nil }
        if stateName == "clear" { return .clear(id: id) }
        guard let state = TerminalProgramState(rawValue: stateName) else { return nil }

        // Free text: the encoded size checked before decoding; undecodable or controlled text drops the report.
        var message: String?
        if let encoded = pairs["msg"] {
            guard encoded.utf8.count <= Limit.messageEncoded,
                  let decoded = decodeText(encoded), decoded.utf8.count <= Limit.messageDecoded else { return nil }
            message = decoded
        }
        var title: String?
        if let encoded = pairs["title"] {
            guard encoded.utf8.count <= Limit.titleEncoded,
                  let decoded = decodeText(encoded), decoded.utf8.count <= Limit.titleDecoded else { return nil }
            title = decoded
        }

        let app = pairs["app"].flatMap { value in
            (1...Limit.app).contains(value.utf8.count) && value.utf8.allSatisfy(isSegmentByte) ? value : nil
        }
        let kind = state == .blocked ? pairs["kind"].flatMap(TerminalProgramBlockedKind.init(rawValue:)) : nil
        let progress = state == .working || state == .blocked
            ? pairs["progress"].flatMap { Int($0) }.flatMap { (0...100).contains($0) ? $0 : nil }
            : nil
        return .set(TerminalProgramRecord(id: id, state: state, kind: kind, app: app, title: title, message: message,
                                          progress: progress))
    }

    /// `[A-Za-z0-9_.,+/=-]`: the value set, which excludes `:` and `;`.
    private static func isValueByte(_ byte: UInt8) -> Bool {
        isSegmentByte(byte) || byte == UInt8(ascii: ",") || byte == UInt8(ascii: "/") || byte == UInt8(ascii: "=")
    }

    /// `[A-Za-z0-9_.+-]`: an id segment's characters, and an app name's.
    private static func isSegmentByte(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
             UInt8(ascii: "0")...UInt8(ascii: "9"),
             UInt8(ascii: "_"), UInt8(ascii: "."), UInt8(ascii: "+"), UInt8(ascii: "-"):
            return true
        default:
            return false
        }
    }

    /// `segment ("/" segment)*`, 1–32 characters a segment, 128 in all, 8 deep.
    static func isValidID(_ id: String) -> Bool {
        guard !id.isEmpty, id.utf8.count <= Limit.idTotal else { return false }
        let segments = id.split(separator: "/", omittingEmptySubsequences: false)
        guard segments.count <= Limit.idDepth else { return false }
        return segments.allSatisfy { segment in
            (1...Limit.idSegment).contains(segment.utf8.count) && segment.utf8.allSatisfy(isSegmentByte)
        }
    }

    /// Standard base64 of UTF-8 text, padding optional; nil if it doesn't decode, isn't UTF-8, or holds a control
    /// character (C0, DEL, C1) — newline and tab included: these are single-line values.
    static func decodeText(_ encoded: String) -> String? {
        var padded = encoded
        let remainder = padded.utf8.count % 4
        if remainder == 1 { return nil }
        if remainder > 0 { padded += String(repeating: "=", count: 4 - remainder) }
        guard let data = Data(base64Encoded: padded), let text = String(data: data, encoding: .utf8) else { return nil }
        let controlled = text.unicodeScalars.contains { scalar in
            scalar.value < 0x20 || scalar.value == 0x7F || (0x80...0x9F).contains(scalar.value)
        }
        return controlled ? nil : text
    }
}

/// The one thing a tab says of its program, from its records (agent tabs, phase 1).
public enum TerminalProgramActivity: Equatable, Sendable {
    /// Something waits for the user: a permission, a question, a login. Shown apart from idle, which other tools'
    /// users complain look alike (the landscape study, 2026-11-27).
    case needsYou(kind: TerminalProgramBlockedKind?, detail: String?)
    case working(detail: String?)
    case done(detail: String?)
    case error(detail: String?)
    case idle

    /// Waiting on the user, or busy: a finish is what follows either.
    var isUnderway: Bool {
        switch self {
        case .needsYou, .working: true
        case .done, .error, .idle: false
        }
    }
}

/// The records a terminal holds (agent tabs, phase 1). Kept with the terminal, like its bell notice, so a terminal
/// whose window is in the Dock still has them.
@MainActor
@Observable
public final class TerminalProgramStatus {
    /// The records, by id; the root record's id is "".
    public private(set) var records: [String: TerminalProgramRecord] = [:]
    /// Least recently updated first, for the cap.
    @ObservationIgnored private var order: [String] = []

    /// The spec's cap on records per terminal: past it, the least recently updated goes.
    nonisolated static let recordCap = 256

    /// The program finished — went from working or waiting to done, error or idle — while the terminal was out of
    /// sight, and it hasn't been in sight since. OpenCode never says `done`: its working is followed by idle.
    public private(set) var finishedUnseen = false

    /// How many times the program has begun working or waiting, and how many times it has stopped (gone to done, error
    /// or idle from either): counted whoever is looking, so `glass wait` knows a turn ran and ended though it began
    /// and ended before the wait was asked (agent tabs, phase 2).
    @ObservationIgnored public private(set) var turnsBegun = 0
    @ObservationIgnored public private(set) var turnsEnded = 0

    /// The terminal is in front of someone (its tab chosen in a window on screen): set with its bell notice's.
    public var isInSight = false {
        didSet {
            guard isInSight else { return }
            finishedUnseen = false
            if needsYouUnseen { needsYouUnseen = false; Self.onNeedsYouSeen?(self) }
        }
    }

    /// The program began waiting for the user while the terminal was out of sight, and hasn't been seen or stopped
    /// waiting since: said outside its window as an unseen bell is (the Dock count, a notification). A wait already
    /// seen isn't said again when its tab is left.
    public private(set) var needsYouUnseen = false

    /// Told when a wait goes unseen, and when it is seen or over: the Mac's notification is posted, then taken back.
    public static var onNeedsYouUnseen: (@MainActor (TerminalProgramStatus) -> Void)?
    public static var onNeedsYouSeen: (@MainActor (TerminalProgramStatus) -> Void)?

    public init() {}

    /// The root record: the program itself.
    public var root: TerminalProgramRecord? { records[""] }

    /// How many helpers the program has at work in the background (Claude Code's background agents), as its screen
    /// lists them (`TerminalScreenRules.Helpers`); 0 where it shows none or speaks for itself. A tab shows the count on
    /// its mark (the owner, 2026-11-28: "It'd be cool to see how many background agents are running per tab").
    public private(set) var helpersWorking = 0

    /// The permission mode the program's footer last showed (`TerminalScreenRules.mode`: Claude Code's `auto`,
    /// `manual`…), kept while a dialog hides it; nil where none was read. What `glass list` says of a worker, so the
    /// agent that opened it can see whether it acts without asking (a lead's review, 2026-12-13).
    public private(set) var permissionMode: String?

    /// The program itself at rest (idle, or done with its own turn), its helpers at work: what it has on screen takes
    /// typing as at any rest.
    public var onlyHelpersWorking: Bool { helpersWorking > 0 && (root?.state == .idle || root?.state == .done) }

    /// The helpers at work as something other than the screen counts them (Codex's sub-agents, from its own files:
    /// `CodexSubagents`), for a program that speaks for itself. One change, so a turn is counted once.
    public func setHelpersWorking(_ count: Int) {
        guard count != helpersWorking else { return }
        let before = activity
        helpersWorking = max(0, count)
        followed(from: before)
    }

    /// What to show: anything blocked, the latest first; else the root's state; else the children's, busiest first.
    /// A program at rest whose helpers work is working: its mark pulses, and a wait for its finish waits for theirs
    /// (the owner's Claude Code tab, its four reviewers running, didn't pulse).
    public var activity: TerminalProgramActivity? {
        if let key = order.last(where: { records[$0]?.state == .blocked }), let blocked = records[key] {
            return .needsYou(kind: blocked.kind, detail: blocked.shownMessage ?? blocked.shownTitle)
        }
        if onlyHelpersWorking {
            return .working(detail: helpersWorking == 1 ? "1 background agent" : "\(helpersWorking) background agents")
        }
        if let root { return Self.activity(of: root) }
        let states = Set(records.values.map(\.state))
        for state in [TerminalProgramState.working, .error, .done, .idle] where states.contains(state) {
            return Self.activity(of: TerminalProgramRecord(state: state))
        }
        return nil
    }

    private static func activity(of record: TerminalProgramRecord) -> TerminalProgramActivity {
        let detail = record.shownMessage ?? record.shownTitle
        switch record.state {
        case .blocked: return .needsYou(kind: record.kind, detail: detail)
        case .working: return .working(detail: detail)
        case .done: return .done(detail: detail)
        case .error: return .error(detail: detail)
        case .idle: return .idle
        }
    }

    /// Notes a finish nobody saw, or that work started again; a wait that began out of sight, or ended.
    private func followed(from before: TerminalProgramActivity?) {
        let now = activity
        if now?.isUnderway == true, before?.isUnderway != true { turnsBegun += 1 }
        if before?.isUnderway == true, now?.isUnderway != true { turnsEnded += 1 }
        if now?.isUnderway == true {
            finishedUnseen = false
        } else if before?.isUnderway == true, now != nil, !isInSight {
            finishedUnseen = true
        }
        let waits = Self.waits(now)
        let waited = Self.waits(before)
        if waits, !waited, !isInSight, !needsYouUnseen {
            needsYouUnseen = true
            Self.onNeedsYouUnseen?(self)
        } else if !waits, needsYouUnseen {
            needsYouUnseen = false
            Self.onNeedsYouSeen?(self)
        }
    }

    private static func waits(_ activity: TerminalProgramActivity?) -> Bool {
        if case .needsYou = activity { return true }
        return false
    }

    /// Applies one report. A query changes nothing here (whoever can answer it does).
    public func apply(_ report: TerminalProgramReport) {
        let before = activity
        defer { followed(from: before) }
        change(report)
    }

    /// A report's change to the records, without noting what followed from it.
    private func change(_ report: TerminalProgramReport) {
        switch report {
        case .query:
            return
        case .clear(let id):
            guard let id else {
                records.removeAll()
                order.removeAll()
                return
            }
            let removed = records.keys.filter { $0 == id || $0.hasPrefix(id + "/") }
            for key in removed { records[key] = nil }
            order.removeAll { removed.contains($0) }
        case .set(let record):
            let key = record.id ?? ""
            order.removeAll { $0 == key }
            order.append(key)
            records[key] = record
            while order.count > Self.recordCap {
                records[order.removeFirst()] = nil
            }
        }
    }

    /// Reads one OSC 7501 body and applies it; what it was, for the caller to answer a query.
    @discardableResult
    public func receive<Bytes: Collection>(_ body: Bytes) -> TerminalProgramReport? where Bytes.Element == UInt8 {
        guard let report = TerminalProgramReport.parse(body) else { return nil }
        if report != .query {
            // The program speaks for itself: what its screen showed gives way, and is read no more.
            if readsScreen {
                let before = activity
                helpersWorking = 0
                change(.clear(id: nil))
                followed(from: before)
            }
            readsScreen = false
            if permissionMode != nil { permissionMode = nil }
            heardProgram = true
        }
        apply(report)
        return report
    }

    // MARK: Read from the screen (phase 1e)

    /// The program in front has reported over OSC 7501 since it started: its screen isn't read.
    public private(set) var heardProgram = false
    /// The root record is what the screen showed (`TerminalScreenRules`), not what the program said.
    public private(set) var readsScreen = false

    /// What the screen shows, for a program that reports nothing itself (Claude Code, Antigravity in tmux): kept as
    /// its root record, so the tab, its unseen finish and Get Info say it as they say a report. Nil rules, or rules
    /// that can't tell, take back what the screen said.
    /// `title` is the one the program set, for one that says its state there (`titleMarks`).
    public func readScreen(_ screen: [String], title: String? = nil, rules: TerminalScreenRules?) {
        guard !heardProgram else { return }
        guard let rules, let state = rules.state(ofTitle: title) ?? rules.state(of: screen) else {
            if permissionMode != nil { permissionMode = nil }
            if readsScreen {
                readsScreen = false
                let before = activity
                helpersWorking = 0
                change(.clear(id: nil))
                followed(from: before)
            }
            return
        }
        if let mode = rules.mode(of: screen), mode != permissionMode { permissionMode = mode }
        let helpers = rules.helpersWorking(in: screen)
        if readsScreen, root?.state == state, root?.app == rules.app, helpersWorking == helpers { return }
        // One change, the record and the count together, so a turn is counted once.
        let before = activity
        readsScreen = true
        if helpersWorking != helpers { helpersWorking = helpers }
        change(.set(TerminalProgramRecord(state: state, app: rules.app)))
        followed(from: before)
    }

    /// The program the records came from ended, or a shell prompt began: working, blocked and idle records go, as the
    /// spec says of a process exiting; done and error stay, for the user to find.
    public func programEnded() {
        // The next program in front may speak, or may need its screen read.
        heardProgram = false
        readsScreen = false
        if permissionMode != nil { permissionMode = nil }
        let gone = records.filter { $0.value.state != .done && $0.value.state != .error }.map(\.key)
        guard !gone.isEmpty || helpersWorking > 0 else { return }
        let before = activity
        defer { followed(from: before) }
        helpersWorking = 0
        for key in gone { records[key] = nil }
        order.removeAll { gone.contains($0) }
    }

    /// The app a record belongs to: its own, else its nearest ancestor's (the root being every record's last).
    public func app(of record: TerminalProgramRecord) -> String? {
        if let app = record.app { return app }
        guard var id = record.id else { return nil }
        while let slash = id.lastIndex(of: "/") {
            id = String(id[..<slash])
            if let app = records[id]?.app { return app }
        }
        return records[""]?.app
    }
}
