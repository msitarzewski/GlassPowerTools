import SwiftUI
import Combine
import SwiftTerm
#if canImport(UIKit)
import UIKit
import os
#if canImport(MetalKit)
import MetalKit
#endif
#elseif canImport(AppKit)
import AppKit
import Darwin
import os
#endif

public enum SwiftTermRendererBackend: String, Equatable, Sendable {
    case awaitingWindow
    case metal
    case coreGraphics
    case coreGraphicsFallback
}

public enum SwiftTermRendererPreference: Equatable, Sendable {
    case coreGraphics
    case metal

    public static var platformDefault: Self {
        #if os(visionOS)
        // Metal (D101, 2026-11-05), as on every other device. Tried on the headset on 2026-10-29
        // (0.4.552), the owner: "The text is far less legible and the refreshes more obvious! Its
        // like a jpg vs png" — SwiftTerm drew at half the headset's resolution there
        // (`backingScaleFactor` 1.0), fixed in our copy (Packages/SwiftTerm, S1). SwiftTerm counts
        // Metal's frames and falls back to Core Graphics by itself when they stop. Settings ▸
        // Terminal ▸ Diagnostics ▸ Draw with Metal still switches it, for comparing.
        let drawsWithMetal = UserDefaults.standard.object(forKey: visionMetalKey) as? Bool ?? visionDrawsWithMetal
        return drawsWithMetal ? .metal : .coreGraphics
        #else
        .metal
        #endif
    }

    /// Vision Pro's switch for Metal (`platformDefault`). A new key with D101: the old one,
    /// `terminal.drawsWithMetal`, may hold "off" from the half-resolution Metal of 2026-10-29.
    public static let visionMetalKey = "terminal.drawsWithMetalAtFullScale"
    /// The switch's default on Vision Pro.
    public static let visionDrawsWithMetal = true
    /// Posted when that switch changes: terminals on screen draw the new way at once.
    public static let changedNotification = Notification.Name("GlassTerminal.rendererPreferenceChanged")
}

public struct SwiftTermRendererDiagnostics: Equatable, Sendable {
    public let backend: SwiftTermRendererBackend
    public let isWindowAttached: Bool
    public let hostBackingIsClear: Bool?
    public let rendererBackingIsClear: Bool?
    public let failureDescription: String?

    public var preservesTransparentBacking: Bool? {
        guard let hostBackingIsClear else { return nil }
        guard hostBackingIsClear else { return false }
        guard backend == .metal else { return true }
        return rendererBackingIsClear
    }

    public static let awaitingWindow = SwiftTermRendererDiagnostics(
        backend: .awaitingWindow,
        isWindowAttached: false,
        hostBackingIsClear: nil,
        rendererBackingIsClear: nil,
        failureDescription: nil
    )
}

public struct SwiftTermPerformanceDiagnostics: Equatable, Sendable {
    public private(set) var lastOutputInstant: ContinuousClock.Instant?
    public private(set) var receivedChunkCount: UInt64 = 0
    public private(set) var receivedByteCount: UInt64 = 0
    public private(set) var emittedInputChunkCount: UInt64 = 0
    public private(set) var emittedInputByteCount: UInt64 = 0
    public private(set) var totalFeedDurationNanoseconds: UInt64 = 0
    public private(set) var maximumFeedDurationNanoseconds: UInt64 = 0

    public var averageFeedDurationNanoseconds: UInt64 {
        guard receivedChunkCount > 0 else { return 0 }
        return totalFeedDurationNanoseconds / receivedChunkCount
    }

    public init() {}

    fileprivate mutating func recordFeed(byteCount: Int, duration: Duration) {
        if byteCount > 0 { lastOutputInstant = .now }
        receivedChunkCount = Self.saturatingAdd(receivedChunkCount, 1)
        receivedByteCount = Self.saturatingAdd(receivedByteCount, Self.nonnegativeUInt64(byteCount))
        let nanoseconds = Self.nanoseconds(in: duration)
        totalFeedDurationNanoseconds = Self.saturatingAdd(totalFeedDurationNanoseconds, nanoseconds)
        maximumFeedDurationNanoseconds = max(maximumFeedDurationNanoseconds, nanoseconds)
    }

    fileprivate mutating func recordInput(byteCount: Int) {
        emittedInputChunkCount = Self.saturatingAdd(emittedInputChunkCount, 1)
        emittedInputByteCount = Self.saturatingAdd(emittedInputByteCount, Self.nonnegativeUInt64(byteCount))
    }

    private static func nanoseconds(in duration: Duration) -> UInt64 {
        let components = duration.components
        guard components.seconds >= 0, components.attoseconds >= 0 else { return 0 }
        let seconds = UInt64(components.seconds)
        let attoseconds = UInt64(components.attoseconds)
        return saturatingAdd(
            saturatingMultiply(seconds, 1_000_000_000),
            attoseconds / 1_000_000_000
        )
    }

    private static func nonnegativeUInt64(_ value: Int) -> UInt64 {
        value > 0 ? UInt64(value) : 0
    }

    private static func saturatingAdd(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        let (result, overflow) = lhs.addingReportingOverflow(rhs)
        return overflow ? .max : result
    }

    private static func saturatingMultiply(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        let (result, overflow) = lhs.multipliedReportingOverflow(by: rhs)
        return overflow ? .max : result
    }
}

/// Version 1 contains only values SwiftTerm's public delegate reports. SwiftTerm
/// 1.13 does not report OSC 133 prompt, command-boundary, or exit-status values,
/// so this schema deliberately has no cases for those unsupported semantics.
public enum SwiftTermSemanticEventKind: Equatable, Sendable {
    case workingDirectoryChanged(directory: String?)
    case fileReference(SwiftTermFileReference)
    case unhandledITermContent(command: String?, contentByteCount: Int)
    case displayRangeChanged(startY: Int, endY: Int)
    case osc52Denied(SwiftTermOSC52Decision)
}

public struct SwiftTermSemanticEvent: Identifiable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let sequence: UInt64
    public let kind: SwiftTermSemanticEventKind

    public var id: UInt64 { sequence }

    fileprivate init(sequence: UInt64, kind: SwiftTermSemanticEventKind) {
        self.schemaVersion = Self.currentSchemaVersion
        self.sequence = sequence
        self.kind = kind
    }
}

/// Metadata from an unhandled iTerm2 OSC 1337 `File` request. The encoded
/// payload is intentionally not retained or decoded by this event flow.
public struct SwiftTermFileReference: Equatable, Sendable {
    public let suggestedName: String?
    public let declaredByteCount: UInt64?
    public let encodedPayloadByteCount: Int
    public let requestsInlineDisplay: Bool
}

public enum SwiftTermOSC52Disposition: String, Equatable, Sendable {
    case deniedWrite
    case deniedReadQuery
    case deniedUnsupportedSelection
    case rejectedMalformed
    case rejectedOversized
}

public struct SwiftTermOSC52Decision: Equatable, Sendable {
    public static let schemaVersion = 1

    public let disposition: SwiftTermOSC52Disposition
    public let requestByteCount: Int
    public let encodedPayloadByteCount: Int?
}

public enum SwiftTermOSC52Policy {
    /// Equivalent to a maximum decoded payload of 256 KiB, including Base64 expansion.
    public static let maximumEncodedPayloadBytes = 349_528

    public static func evaluate(_ request: ArraySlice<UInt8>) -> SwiftTermOSC52Decision {
        guard request.count <= maximumEncodedPayloadBytes + 2 else {
            return decision(.rejectedOversized, request: request, payloadByteCount: nil)
        }
        guard let separator = request.firstIndex(of: UInt8(ascii: ";")) else {
            return decision(.rejectedMalformed, request: request, payloadByteCount: nil)
        }

        let selection = request[..<separator]
        let payload = request[request.index(after: separator)...]
        if payload.elementsEqual([UInt8(ascii: "?")]) {
            return decision(.deniedReadQuery, request: request, payloadByteCount: 1)
        }
        guard selection.elementsEqual([UInt8(ascii: "c")]) else {
            return decision(
                .deniedUnsupportedSelection,
                request: request,
                payloadByteCount: payload.count
            )
        }
        guard payload.count <= maximumEncodedPayloadBytes else {
            return decision(
                .rejectedOversized,
                request: request,
                payloadByteCount: payload.count
            )
        }
        guard isValidBase64(payload) else {
            return decision(
                .rejectedMalformed,
                request: request,
                payloadByteCount: payload.count
            )
        }
        return decision(.deniedWrite, request: request, payloadByteCount: payload.count)
    }

    private static func decision(
        _ disposition: SwiftTermOSC52Disposition,
        request: ArraySlice<UInt8>,
        payloadByteCount: Int?
    ) -> SwiftTermOSC52Decision {
        SwiftTermOSC52Decision(
            disposition: disposition,
            requestByteCount: request.count,
            encodedPayloadByteCount: payloadByteCount
        )
    }

    private static func isValidBase64(_ payload: ArraySlice<UInt8>) -> Bool {
        guard payload.count.isMultiple(of: 4) else { return false }
        var paddingCount = 0
        for byte in payload.reversed() where byte == UInt8(ascii: "=") {
            paddingCount += 1
        }
        guard paddingCount <= 2 else { return false }
        let dataEnd = payload.index(payload.endIndex, offsetBy: -paddingCount)
        guard payload[..<dataEnd].allSatisfy({ byte in
            (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
                || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
                || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
                || byte == UInt8(ascii: "+")
                || byte == UInt8(ascii: "/")
        }) else { return false }
        return payload[dataEnd...].allSatisfy { $0 == UInt8(ascii: "=") }
    }
}

public enum SwiftTermITermContentPolicy {
    public static let maximumSuggestedNameBytes = 4_096
    public static let maximumMetadataBytes = 16_384

    public static func semanticEventKind(
        for content: ArraySlice<UInt8>
    ) -> SwiftTermSemanticEventKind {
        let contentByteCount = content.count
        let metadataPrefix = content.prefix(maximumMetadataBytes + 1)
        guard let colonIndex = metadataPrefix.firstIndex(of: UInt8(ascii: ":")),
              content.distance(from: content.startIndex, to: colonIndex) <= maximumMetadataBytes else {
            return .unhandledITermContent(
                command: commandName(in: content),
                contentByteCount: contentByteCount
            )
        }

        let header = content[..<colonIndex]
        guard header.starts(with: Array("File=".utf8)) else {
            return .unhandledITermContent(
                command: commandName(in: header),
                contentByteCount: contentByteCount
            )
        }

        let optionBytes = header.dropFirst("File=".utf8.count)
        guard let optionString = String(bytes: optionBytes, encoding: .utf8) else {
            return .unhandledITermContent(
                command: "File",
                contentByteCount: contentByteCount
            )
        }
        let options = optionString
            .split(separator: ";", omittingEmptySubsequences: true)
            .reduce(into: [String: String]()) { result, part in
                let pair = part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard pair.count == 2 else { return }
                result[String(pair[0])] = String(pair[1])
            }

        return .fileReference(
            SwiftTermFileReference(
                suggestedName: decodedSuggestedName(options["name"]),
                declaredByteCount: options["size"].flatMap(UInt64.init),
                encodedPayloadByteCount: content.distance(
                    from: content.index(after: colonIndex),
                    to: content.endIndex
                ),
                requestsInlineDisplay: options["inline"] == "1"
            )
        )
    }

    private static func commandName(in content: ArraySlice<UInt8>) -> String? {
        let boundedPrefix = content.prefix(65)
        let boundary = boundedPrefix.firstIndex { byte in
            byte == UInt8(ascii: "=") || byte == UInt8(ascii: ";") || byte == UInt8(ascii: ":")
        } ?? boundedPrefix.endIndex
        let bytes = boundedPrefix[..<boundary]
        guard !bytes.isEmpty, bytes.count <= 64,
              let command = String(bytes: bytes, encoding: .utf8) else { return nil }
        return command
    }

    private static func decodedSuggestedName(_ value: String?) -> String? {
        guard let value,
              let encoded = value.data(using: .utf8),
              encoded.count <= maximumSuggestedNameBytes * 2,
              let decoded = Data(base64Encoded: encoded),
              !decoded.isEmpty,
              decoded.count <= maximumSuggestedNameBytes,
              let name = String(data: decoded, encoding: .utf8),
              !name.unicodeScalars.contains(where: { scalar in
                  switch scalar.properties.generalCategory {
                  case .control, .format, .lineSeparator, .paragraphSeparator:
                      return true
                  default:
                      return false
                  }
              }) else { return nil }
        return name
    }
}

@MainActor
public final class SwiftTermHostModel: ObservableObject {
    /// Presentation-only zoom belongs to the live terminal, not the saved theme.
    @Published public private(set) var fontSizeOverride: CGFloat?

    public func resolvedFontSize(defaultSize: CGFloat) -> CGFloat {
        fontSizeOverride ?? defaultSize
    }

    /// What ⌘+ and ⌘− reach, and what the system's text size can scale a terminal's to.
    public static let zoomRange: ClosedRange<CGFloat> = 10...72

    public func adjustFontSize(by delta: CGFloat, defaultSize: CGFloat) {
        fontSizeOverride = min(Self.zoomRange.upperBound,
                               max(Self.zoomRange.lowerBound, resolvedFontSize(defaultSize: defaultSize) + delta))
    }

    public func resetFontSize() {
        fontSizeOverride = nil
    }

    /// D75 — **Scale**: while set, the terminal keeps the rows and columns it had when Scale was
    /// turned on, whatever its window's size, and its drawing is scaled to fit the window. Nil
    /// under **Resize**, where the window's size sets the grid. Told a moment after the terminal
    /// takes its grid (never inside a layout pass), so a window can take the grid's shape.
    @Published public private(set) var scaledGrid: SwiftTermScaledGrid?
    private var wantsScaling = false

    /// Turns Scale on or off. On, the terminal keeps the grid it has now — or, before it has been
    /// laid out in a window, the one it takes there first.
    public func setScaling(_ enabled: Bool) {
        guard wantsScaling != enabled else { return }
        wantsScaling = enabled
        terminalEngine?.setScaling(enabled)
    }

    /// ⌘+, ⌘− and ⌘0 while the terminal scales: its font can't change without re-gridding it, so
    /// the window grows or shrinks by `factor` instead, or goes to the size where the text is at
    /// its font's own (nil). False where a window can't be sized from here: full screen, and on
    /// iPad any size smaller than the window's (only a larger one can be asked for there).
    @discardableResult
    public func zoomScaledWindow(by factor: CGFloat?) -> Bool {
        guard scaledGrid != nil else { return false }
        return terminalEngine?.zoomWindow(by: factor) ?? false
    }

    /// The grid kept under Scale, as SwiftTerm reports a size: any other is a font change passing,
    /// which the layout puts back, and the host never hears of it.
    fileprivate var keptGrid: SwiftTermScaledGrid? { terminalEngine?.keptGrid }
    /// The rows and columns the renderer has now; nil before there is one. For tests.
    var rendererGrid: (columns: Int, rows: Int)? { terminalEngine?.currentGrid }

    private func connectScaling(_ engine: any TerminalEngine) {
        engine.onScaledGridChange = { [weak self] grid in
            DispatchQueue.main.async {
                guard let self, self.scaledGrid != grid else { return }
                self.scaledGrid = grid
            }
        }
        engine.setScaling(wantsScaling)
    }

    public static let semanticEventHistoryLimit = 256
    /// Remote output can arrive before SwiftUI installs the first platform
    /// renderer. Bound that short bootstrap window so an untrusted host cannot
    /// grow process memory without limit.
    public static let maximumPendingRendererBytes = 4 * 1_024 * 1_024

    @Published public private(set) var currentDirectory: String?
    /// Told that output arrived, at most four times a second — a tab's activity indicator
    /// (2026-10-07). Not published: the listener keeps its own state.
    public var onOutputActivity: (@MainActor () -> Void)?
    private var lastOutputActivity: ContinuousClock.Instant?
    /// Whether output is arriving, for what draws behind the terminal (D84): observed on its own,
    /// so only those views follow it, never the whole window as this model's published changes do.
    public let outputActivity = SwiftTermOutputActivity()
    /// A bell rung while the terminal was out of sight, until it is in sight again: its tab, its orb and its card
    /// show it (2026-11-03).
    public let bellNotice = TerminalBellNotice()
    /// What the program in the terminal says it is doing (OSC 7501: agent tabs, phase 1), kept with the terminal like
    /// its bell notice.
    public let programStatus = TerminalProgramStatus()
    /// The commands that ended here, in order, as the shell marked them: what `glass wait` tells pass from fail by.
    public private(set) var endedCommands: [TerminalEndedCommand] = []
    public func noteEnded(_ command: TerminalEndedCommand) { endedCommands.append(command) }
    /// Whether a command runs, by the shell's marks (`TerminalPromptTracker.commandIsRunning`).
    public var commandIsRunning: Bool? { terminalEngine?.promptTracker.commandIsRunning }
    /// Whether a tmux session's output reaches this terminal yet (`TerminalPromptTracker.hearsSession`).
    public var hearsSession: Bool? { terminalEngine?.promptTracker.hearsSession?() }
    /// Whether something the shell started is in front of it (`TerminalPromptTracker.programIsInFront`).
    public var programIsInFront: Bool? { terminalEngine?.promptTracker.programIsInFront?() }

    /// When this terminal last had input or output, for the library's time in use (2026-10-20):
    /// a minute counts when its sessions had either. Not published, as above.
    public private(set) var lastActivityAt: Date?

    /// Output arrived. It counts as the terminal working once the screen's text shows it (2026-11-22): looked at a
    /// moment later, when the output has been drawn, at most five times a second. A program redrawing what was already
    /// there (a cursor blinking, a repaint) doesn't count; one changing its text or scrolling does.
    fileprivate func noteOutputActivity() {
        guard activityCheck == nil else { return }
        activityCheck = Task { @MainActor [weak self] in
            try? await Task.sleep(for: SwiftTermActivityGate.lookAfter)
            guard let self else { return }
            self.activityCheck = nil
            guard self.activityGate.changed(self.terminalEngine?.activityFingerprint()) else { return }
            self.readScreenRules()
            let now = ContinuousClock.now
            if let last = self.lastOutputActivity, now - last < .milliseconds(250) { return }
            self.lastOutputActivity = now
            self.lastActivityAt = Date()
            self.outputActivity.note(at: now)
            self.onOutputActivity?()
        }
    }
    private var activityCheck: Task<Void, Never>?
    private var activityGate = SwiftTermActivityGate()

    /// The program in front asked for pastes marked as such, as this terminal saw it: tmux before 3.7 can't be asked.
    public var takesBracketedPaste: Bool { terminalEngine?.isBracketedPasteMode == true }

    /// Agent tabs (phase 1e): what the agent in front shows on screen when it says nothing of itself (Claude Code and
    /// Antigravity in tmux), read into `programStatus` as output settles. Set by whoever knows the agent; nil for none.
    public var screenRules: TerminalScreenRules? {
        didSet {
            guard screenRules != oldValue else { return }
            readScreenRules()
            // Known now: an agent that takes a late answer gets the one tmux dropped; any other won't use it.
            if screenRules?.takesLateAnswer == true { answerProgramLate() } else if screenRules != nil { programAskedUnanswered = false }
        }
    }

    /// The program in front asked whether the terminal reports OSC 7501 while tmux stood between, so the answer the
    /// terminal made was dropped (tmux has answered the DA1 sent after it). Sent later to an agent whose rules say it
    /// takes a late answer (`TerminalScreenRules.takesLateAnswer`): Antigravity then reports for itself, in tabs
    /// opened before its switch was set (`AGY_CLI_OSC7501=on`) too.
    private var programAskedUnanswered = false
    /// Where a late answer goes: the terminal's engine; a test's stand-in.
    var answersProgram: ((String) -> Void)?

    func heardProgramReport(_ body: ArraySlice<UInt8>) {
        guard programStatus.receive(body) == .query, isTmuxControlClient else { return }
        programAskedUnanswered = true
        // After the output being read: an answer sent while tmux's drawing is read would be taken for one tmux made.
        Task { @MainActor [weak self] in self?.answerProgramLate() }
    }

    private func answerProgramLate() {
        guard programAskedUnanswered, screenRules?.takesLateAnswer == true else { return }
        programAskedUnanswered = false
        if let answersProgram { answersProgram(TerminalProgramStatusReader.queryAnswer) }
        else { terminalEngine?.answerProgram(TerminalProgramStatusReader.queryAnswer) }
    }

    /// Reads the screen by `screenRules` now, rather than when output next settles: a key just pressed may answer a
    /// prompt drawn a moment ago.
    public func readScreenNow() { readScreenRules() }

    private func readScreenRules() {
        guard let screenRules else {
            // No agent to read: what its screen said goes.
            if programStatus.readsScreen { programStatus.readScreen([], rules: nil) }
            return
        }
        // No screen to read (the terminal not drawn yet): nothing new to say, rather than a blank screen's "idle". Rules
        // that go by the title need none.
        guard let rows = terminalEngine?.liveScreenRows() ?? (screenRules.titleMarks.isEmpty ? nil : []) else { return }
        programStatus.readScreen(rows, title: programTitle, rules: screenRules)
    }

    /// The title of the program in front, for rules that read it (`TerminalScreenRules.titleMarks`): the last one
    /// heard here or read from tmux, whichever is newer. Gone when the program ends.
    private var programTitle: String?
    private var titleHeardAt: ContinuousClock.Instant?
    /// How long a title heard here stands against tmux's: a read begun before it may answer after it.
    static let titleReadGrace = Duration.seconds(3)

    private func takeProgramTitle(_ title: String?) {
        guard programTitle != title else { return }
        programTitle = title
        if screenRules?.titleMarks.isEmpty == false { readScreenRules() }
    }

    /// The title tmux keeps for this terminal's pane, as a read of its session brings it: a program's that set it
    /// before this terminal attached (the app reopened, another device) isn't sent again.
    public func noteSessionTitle(_ title: String?, at now: ContinuousClock.Instant = .now) {
        if let titleHeardAt, now - titleHeardAt < Self.titleReadGrace { return }
        takeProgramTitle(title)
    }

    /// Typing, a paste, or the mouse sent to the program.
    public func noteInputActivity() {
        lastActivityAt = Date()
    }

    /// Agent tabs (phase 2): a person typed or pasted into this terminal — not an answer the terminal made to a
    /// program's query, nor a focus or mouse report (`TerminalTypedInput`). A worker tab is then theirs until handed
    /// back.
    public var onUserInput: (@MainActor () -> Void)?

    /// The title the remote shell or program set (OSC 0/2): "user@host: ~/src" from Ubuntu's
    /// default prompt, a file name from vim. Nil until one is set. Names the terminal's tab.
    ///
    /// Not published. Programs animate it — Claude Code's spinner changes it several times a
    /// second — and every published change re-renders each view observing this model: the whole
    /// terminal window, its toolbar and ornaments. Only a tab that names itself listens.
    public private(set) var terminalTitle: String?
    public var onTerminalTitleChange: (@MainActor (String?) -> Void)?

    /// The folder the last prompt's title named (`TerminalShellTitle`), for a shell that reports none over OSC 7:
    /// bash on Debian, Ubuntu, Fedora or Arch. Kept while a program's own title stands in front of it (Codex, vim),
    /// since the shell is still where that prompt was. Not published, as the title isn't.
    public private(set) var titleFolder: TerminalShellTitle.Folder?

    /// Scrolling over a full-screen program that asked for no mouse, which a terminal otherwise
    /// sends as arrow keys — in tmux, Claude Code then steps through its earlier messages. A
    /// listener that takes it returns true: a local tmux pane scrolls tmux's own history instead
    /// (2026-10-08). `deltaY` is positive toward earlier output; `precise` means points, else lines.
    public var onAlternateScreenScroll: (@MainActor (_ deltaY: CGFloat, _ precise: Bool) -> Bool)?
    /// Everything a full-screen program keeps that the terminal does not, as text: a tmux
    /// session's history and screen, which never reach the terminal because tmux draws on the
    /// alternate screen. Select All on the Mac takes it, so Copy copies all of it (2026-10-11).
    public var onFullHistory: (@MainActor () async -> String?)?
    /// Watch Log File, on a path the terminal shows (`MacTerminalContextMenu`, 2026-10-14): the
    /// path as written — absolute, `~/…`, `$VAR/…` or relative to the shell's folder — for the
    /// host to follow in a tab of its own, on the same machine. Nil where the host cannot, and the
    /// menu leaves it out.
    public var onWatchFile: (@MainActor (String) -> Void)?
    /// Open in Editor on a path the terminal shows: a file as a tab, a folder as a project, on the
    /// machine it was printed on (2026-10-14). Nil where the host cannot.
    public var onOpenPath: (@MainActor (String) -> Void)?
    /// Show in Finder (this Mac) or Show in Files (a host) on a path: its folder. Nil where the
    /// host cannot. `revealPathTitle` names it.
    public var onRevealPath: (@MainActor (String) -> Void)?
    public var revealPathTitle = "Show in Files"
    /// Open in Preview on a path to a file the Mac's Preview opens (`MacPreviewApp`, 2026-10-29):
    /// the file here, or a copy of the host's. Nil off the Mac.
    public var onOpenInPreview: (@MainActor (String) -> Void)?
    /// The file a printed path names, ready to show on this Mac — the file, or a copy fetched from
    /// the terminal's machine — for Quick Look over the terminal (`TerminalPreviewFile`); nil when
    /// there is none to show. Set by the window for each of its panes, on the Mac and Vision Pro.
    public var previewFile: (@MainActor (String) async -> TerminalPreviewFile?)?
    /// What a file looks like in that preview: the editor's preview, from the composition root.
    public var previewContent: (@MainActor (URL) -> AnyView)?
    /// The databases SQL this terminal shows can open in (2026-10-20): its machine's, by the window
    /// that knows the machine; nil where the menu can't offer it, which leaves Open in SQL Editor out.
    public var sqlDestinations: (@MainActor () -> [SwiftTermSQLDestination])?
    /// Open in SQL Editor: the statement, and the database chosen from `sqlDestinations`.
    public var onOpenSQL: (@MainActor (_ sql: String, _ destination: UUID) -> Void)?
    @Published public private(set) var scrollPosition: Double = 1
    @Published public private(set) var pendingPasteReview: SwiftTermPasteReview?
    /// A paste rewritten before it is weighed, or nil to leave it: the terminal's settings join the
    /// lines of text a program wrapped to its window (`TerminalWrappedPaste`). Rewritten to one line
    /// it needs no review, and is typed (the owner, 2026-10-19: "skip the review when it joins to one
    /// line"). Anything else is reviewed as it came, and the review offers the joining.
    public var pasteRewrite: ((String) -> String?)?
    /// A paste of pictures or files, taken before any text is: true when the clipboard held some,
    /// which then go where the shell can read them (the window that knows the machine sends them up
    /// as a drop's, `TerminalRemoteDrops`). Nil, or false, and the paste is text.
    public var pasteFiles: (@MainActor () -> Bool)?
    /// A control-mode client of tmux (`TmuxControlClient`, D83): tmux hands the terminal every byte its
    /// pane's program writes, so the history is the terminal's own; and tmux has already answered
    /// every query the program sends, so the terminal's own answers are dropped. Set by the session,
    /// or the local pane, while it is one.
    public var isTmuxControlClient = false
    /// A local pane's tmux session was renamed (`%session-renamed`, 2026-10-29), to this name: the
    /// pane and its workgroup keep it, so neither makes the old one again.
    public var onTmuxSessionRenamed: (@MainActor (String) -> Void)?
    /// The colours this terminal answers a program that asks for its text and background (OSC 10 and 11):
    /// its theme's, noted as the theme is applied. A session's tmux client tells them to tmux, which answers
    /// for the terminal there (`TmuxControlClient.setColors`, 2026-11-24). Nil until a theme is.
    public private(set) var answeredColors: TerminalColors?
    /// The answered colours changed. Told after the view's update that changed them, never inside it.
    public var onAnsweredColorsChange: (@MainActor (TerminalColors) -> Void)?

    fileprivate func noteAnsweredColors(_ colors: TerminalColors) {
        guard colors != answeredColors else { return }
        answeredColors = colors
        guard onAnsweredColorsChange != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.answeredColors == colors else { return }
            self.onAnsweredColorsChange?(colors)
        }
    }
    /// The history is the terminal's own though it runs in tmux: Find, Select All and scrolling use it
    /// rather than tmux's.
    public var keepsHistoryUnderTmux: Bool { isTmuxControlClient }
    @Published public private(set) var pendingExternalLink: SwiftTermExternalLinkRequest?
    public private(set) var rendererDiagnostics = SwiftTermRendererDiagnostics.awaitingWindow
    public private(set) var semanticEvents: [SwiftTermSemanticEvent] = []
    public let semanticEventPublisher = PassthroughSubject<SwiftTermSemanticEvent, Never>()
    /// The emulator belongs to the live terminal session, not to a transient
    /// SwiftUI representable. Keeping this reference strong preserves the
    /// terminal buffer while adaptive tabs and sidebars reconstruct views.
    private weak var terminalEngine: (any TerminalEngine)?
    private var retainedRemoteEngine: (any TerminalEngine)?
    private var rendererDelegateOwner: AnyObject?
    private var attachedViewID: ObjectIdentifier?
    private var pendingChunks: [Data] = []
    private var pendingFlushTask: Task<Void, Never>?
    public private(set) var pendingRendererByteCount = 0
    public private(set) var droppedPendingRendererByteCount = 0
    private var lastNonce: UInt64 = 0
    private var focusRetryTask: Task<Void, Never>?
    public private(set) var allowsFocusOwnership = true
    private var nextSemanticEventSequence: UInt64 = 1

    /// Whether the terminal's keyboard accessory — Dismiss, Tools, the cursor pad, Keys — is on
    /// screen: with the software keyboard, or alone at the bottom of the screen while a hardware
    /// keyboard is in use. Told by the accessory itself as it joins or leaves a window, so no
    /// keyboard frame has to be converted between screens: on a folded iPhone Duo that conversion
    /// missed, and the terminal's own Tools stayed on screen above the accessory's (2026-10-12).
    @Published public private(set) var keyboardAccessoryShown = false

    func keyboardAccessoryMoved(shown: Bool) {
        if keyboardAccessoryShown != shown { keyboardAccessoryShown = shown }
    }

    #if canImport(UIKit)
    /// Presses one of the keys a software keyboard lacks, as the keyboard's accessory's Terminal
    /// Keys menu does. A Vision Pro shows no keyboard accessory to an app built for it (Apple's
    /// `inputAccessoryView`), so its terminal window's own Keys menu sends them through here (the
    /// owner, 2026-10-21: "the full key menu on terminal mode in visionPro").
    public func press(_ key: SwiftTermAccessoryKey) {
        // The terminal view's own accessory: UIKit's `inputAccessoryView` isn't there to ask on a
        // Vision Pro, SwiftTerm's is.
        terminalView?.terminalAccessory?.press(key)
    }

    #if os(visionOS) || os(iOS)
    /// Whether the terminal gives an empty keyboard in place of the system's when it takes the keys: while a
    /// hardware keyboard is connected, so visionOS's small keyboard doesn't float by the window (the owner,
    /// 2026-11-05: "hide the mini keyboard"); on iPhone and iPad too, and once a hardware keyboard has gone until a tap
    /// or Show Keyboard asks (2026-12-01: "no on screen keyboard unless I ask for it"). Set by the terminal's window
    /// from `GlassSystemKeyboard`.
    public var hidesSystemKeyboard = false {
        didSet {
            guard hidesSystemKeyboard != oldValue else { return }
            terminalView?.applySystemKeyboardChoice()
        }
    }

    #if os(iOS)
    /// The type-ahead chips' row floating just above iOS's keyboard (`TerminalWindowView`): the keyboard's slide
    /// (`SwiftTermKeyboardSlide`) keeps the cursor's row clear of it too. Zero while the row is empty.
    public var typeAheadRowHeight: CGFloat = 0 {
        didSet {
            guard abs(typeAheadRowHeight - oldValue) > 0.5 else { return }
            terminalView?.superview?.superview?.setNeedsLayout()
        }
    }
    #endif

    /// A tap on the terminal while it held the keys: the window passes it to `GlassSystemKeyboard`, where it may ask
    /// for the system keyboard (iPhone and iPad).
    public var onTapWhileHoldingKeys: (@MainActor () -> Void)?
    /// The keyboard bar's Show Keyboard, while the system's is held back (iPhone and iPad).
    public var onShowSystemKeyboard: (@MainActor () -> Void)?
    #endif

    /// The terminal's own view, found in the engine's.
    private var terminalView: ReviewingTerminalView? {
        func find(_ view: UIView) -> ReviewingTerminalView? {
            if let terminal = view as? ReviewingTerminalView { return terminal }
            return view.subviews.lazy.compactMap(find).first
        }
        return terminalEngine.flatMap { find($0.hostView) }
    }
    #endif

    #if os(iOS)
    /// Withholds the keyboard's accessory, or gives it back. An iPhone Duo stood like a small
    /// laptop has its keyboard in the bottom half, and iOS puts an accessory above the fold, where
    /// it takes rows from the terminal; the window draws its own bar below the fold instead, where
    /// the keyboard leaves room (2026-10-21). A keyboard that is up is put away and asked for
    /// again: the accessory can't change under it, as reloading input views while the keyboard
    /// moves between halves crashes inside UIKit (UTM's laptop mode found the same).
    public func setKeyboardAccessoryWithheld(_ withheld: Bool) {
        accessoryWithheldWanted = withheld
        applyKeyboardAccessoryWithheld()
    }

    /// What the window last asked for, kept for the terminal's view: a window that opens with the accessory withheld
    /// asks before the view exists (2026-12-01: an iPad opened with a hardware keyboard kept its accessory).
    private var accessoryWithheldWanted = false

    /// Withholds the accessory or gives it back, as asked, once the terminal's view is there. Asked again on attach.
    private func applyKeyboardAccessoryWithheld() {
        guard let terminal = terminalView else { return }
        let withheld = accessoryWithheldWanted
        if withheld {
            guard let accessory = terminal.inputAccessoryView else { return }
            terminal.withheldAccessory = accessory
            terminal.inputAccessoryView = nil
        } else {
            guard let accessory = terminal.withheldAccessory else { return }
            terminal.inputAccessoryView = accessory
            terminal.withheldAccessory = nil
        }
        guard terminal.isFirstResponder else { return }
        _ = terminal.resignFirstResponder()
        Task { @MainActor [weak self] in
            // Once the pose has settled.
            try? await Task.sleep(for: .milliseconds(350))
            self?.focus()
        }
    }

    /// Keeps the keyboard's accessory's middle clear: an iPhone Duo held like a book has its fold
    /// there.
    public func setKeyboardAccessoryKeepsOffMiddle(_ keeps: Bool) {
        terminalView?.terminalAccessory?.keepsOffMiddle = keeps
    }
    #endif

    #if os(iOS)
    private var keyboardToolsView: (UIView & UIContentView)?

    /// Keep application actions in the terminal's existing native accessory.
    public func setKeyboardTools<Content: View>(_ content: Content) {
        let configuration = UIHostingConfiguration { content }.margins(.all, 0)
        if let keyboardToolsView {
            keyboardToolsView.configuration = configuration
        } else {
            keyboardToolsView = configuration.makeContentView()
            keyboardToolsView?.backgroundColor = .clear
        }
        installKeyboardTools()
    }

    public func clearKeyboardTools() {
        keyboardToolsView?.removeFromSuperview()
        keyboardToolsView = nil
        installKeyboardTools()
    }

    public func keyboardOverlapsHost(_ screenFrame: CGRect) -> Bool {
        guard let view = terminalEngine?.hostView, let window = view.window,
              allowsFocusOwnership else { return false }
        let frame = window.convert(screenFrame, from: window.screen.coordinateSpace)
        return window.bounds.intersection(frame).height > 0
    }

    private func installKeyboardTools() {
        func visit(_ view: UIView) {
            if let accessory = view.inputAccessoryView as? MinimalTerminalAccessoryView {
                accessory.setToolsView(keyboardToolsView)
            }
            for child in view.subviews { visit(child) }
        }
        if let view = terminalEngine?.hostView { visit(view) }
    }
    #endif


    public init() {
        // In sight or not is said to the bell notice; the program's unseen finish follows the same.
        bellNotice.onSightChanged = { [weak programStatus] inSight in programStatus?.isInSight = inSight }
    }

    public var hasRetainedRenderer: Bool {
        retainedRemoteEngine != nil
    }

    fileprivate func retainedRenderer() -> (any TerminalEngine)? {
        retainedRemoteEngine
    }

    fileprivate func retainedDelegate<Delegate: AnyObject>(
        as type: Delegate.Type
    ) -> Delegate? {
        rendererDelegateOwner as? Delegate
    }

    fileprivate func attach(
        _ engine: any TerminalEngine,
        delegateOwner: AnyObject
    ) {
        retainedRemoteEngine = engine
        terminalEngine = engine
        rendererDelegateOwner = delegateOwner
        followPrompt(of: engine)
        #if os(iOS)
        installKeyboardTools()
        applyKeyboardAccessoryWithheld()
        #endif
        let viewID = engine.identity
        guard attachedViewID != viewID else {
            return
        }
        attachedViewID = viewID
        connectScaling(engine)
        publishRendererDiagnosticsIfChanged(engine.rendererDiagnostics)
        schedulePendingFlush()
        focus()
    }

    /// Local PTY renderers retain their engine through
    /// `SwiftTermLocalProcessRuntime`; keep this non-owning attachment so the
    /// established explicit local-process teardown remains authoritative.
    // MARK: - Type-ahead (D102)

    /// The line typed at the prompt changed, or can no longer be read: the terminal capability works out what to
    /// offer (`setTypeAhead`). `tasks/2026-11/2026-11-06_type-ahead.md`.
    public var onTypeAheadLine: ((TerminalTypedLine?) -> Void)?
    /// A command the shell ran: shell integration's mark, or Enter on a line the screen confirmed.
    public var onTerminalCommandRun: ((TerminalRanCommand) -> Void)?
    /// That command's exit status, where the shell gives one.
    public var onTerminalCommandFinished: ((Int?) -> Void)?
    /// The line as last read.
    public private(set) var typeAheadLine: TerminalTypedLine?
    /// What is offered: the grey text's command, and the chips' (most likely first).
    @Published public private(set) var typeAheadSuggestion: TerminalTypeAheadSuggestion?
    @Published public private(set) var typeAheadChoices: [String] = []
    /// Draw the best suggestion in grey after the cursor, and let → and ⌥→ take it (the Mac). Where it is off,
    /// the chips offer the suggestions.
    public var drawsTypeAheadGhost = false { didSet { drawTypeAheadGhost() } }
    /// Type-ahead is on, and offers its commands as chips (iPhone, iPad and Vision Pro): their row stands above the
    /// keyboard's bar for as long as the keyboard is up, so the terminal's size doesn't change with each line.
    @Published public var offersTypeAheadChips = false
    /// Whether this terminal's shell marks its prompts (shell integration).
    public var hasShellIntegration: Bool { terminalEngine?.promptTracker.hasShellIntegration ?? false }
    /// Whatever decides this terminal's suggestions, kept for as long as the terminal is.
    public var typeAheadOwner: AnyObject?
    private var typeAheadGhostShown = false

    /// What to offer for the line now; nil and none clears it.
    public func setTypeAhead(_ suggestion: TerminalTypeAheadSuggestion?, choices: [String]) {
        if typeAheadSuggestion != suggestion { typeAheadSuggestion = suggestion }
        if typeAheadChoices != choices { typeAheadChoices = choices }
        drawTypeAheadGhost()
    }

    /// A chip: types the rest of `command` after what's typed.
    public func takeTypeAheadChoice(_ command: String) {
        guard let line = typeAheadLine, line.cursorAtEnd, command.hasPrefix(line.text),
              command.count > line.text.count else { return }
        typeText(String(command.dropFirst(line.text.count)))
    }

    /// Types `text` as the keyboard would, the line typed following it (a chip; the live tests' keys).
    func typeText(_ text: String) {
        terminalEngine?.typeText(text)
    }

    private func typeAheadScreenChanged() {
        let line = terminalEngine?.promptTracker.currentLine()
        if line != typeAheadLine {
            typeAheadLine = line
            onTypeAheadLine?(line)
        }
        drawTypeAheadGhost()
    }

    /// The grey text, where the line ends at the cursor and the shell draws no suggestion of its own.
    private func drawTypeAheadGhost() {
        let line = typeAheadLine
        let suffix = drawsTypeAheadGhost && line?.cursorAtEnd == true && line?.othersSuggestion == false
            ? typeAheadSuggestion?.suffix : nil
        typeAheadGhostShown = suffix?.isEmpty == false
        terminalEngine?.showTypeAheadGhost(suffix, columnsLeft: line?.columnsLeft ?? 0)
    }

    /// The keys about to go to the shell, or what they take: → or ⌃E the grey suggestion's rest, ⌥→ its next
    /// word, while it shows. Either way the line typed is followed (`TerminalPromptTracker.noteSent`).
    func typeAheadOutgoing(_ bytes: [UInt8]) -> [UInt8] {
        var out = bytes
        if typeAheadGhostShown, let suffix = typeAheadSuggestion?.suffix,
           let replacement = TerminalTypeAheadKeys.replacement(for: bytes, suffix: suffix) {
            out = Array(replacement.utf8)
            // Hidden until the shell has echoed what was taken and the line is read again.
            typeAheadGhostShown = false
            terminalEngine?.showTypeAheadGhost(nil, columnsLeft: 0)
        }
        terminalEngine?.promptTracker.noteSent(out)
        return out
    }

    fileprivate func attach(_ engine: any TerminalEngine) {
        terminalEngine = engine
        followPrompt(of: engine)
        #if canImport(UIKit)
        engine.onLeavingWindow = { [weak self] in self?.rememberPreview() }
        #endif
        let viewID = engine.identity
        guard attachedViewID != viewID else { return }
        attachedViewID = viewID
        connectScaling(engine)
        publishRendererDiagnosticsIfChanged(engine.rendererDiagnostics)
        schedulePendingFlush()
        focus()
    }

    /// Type-ahead hears the shell through whichever engine draws this terminal: an SSH one (iPhone, iPad, Vision
    /// Pro, a Mac's SSH pane) attaches with its delegate's owner, a Mac's own shell without. Wired in the second
    /// alone at first, so no SSH terminal ever offered anything (2026-11-06, found in the Vision Pro simulator).
    private func followPrompt(of engine: any TerminalEngine) {
        engine.promptTracker.onCommandRun = { [weak self] in self?.onTerminalCommandRun?($0) }
        engine.promptTracker.onCommandFinished = { [weak self] in
            // The program that reported its state ended: what it said of its work goes (the spec's lifetime rule).
            self?.programStatus.programEnded()
            // Its title says nothing of the next one.
            self?.programTitle = nil
            // And a question it asked is no longer anyone's.
            self?.programAskedUnanswered = false
            self?.onTerminalCommandFinished?($0)
        }
        engine.promptTracker.onCommandEnded = { [weak self] in self?.noteEnded($0) }
        engine.onOutputRead = { [weak self] in self?.typeAheadScreenChanged() }
        engine.programStatusReader.onReport = { [weak self] body in self?.heardProgramReport(body) }
    }

    /// Explicit terminal-close authority releases the renderer and its complete
    /// in-memory scrollback. View disappearance intentionally never calls this.
    public func releaseRenderer() {
        #if os(iOS)
        clearKeyboardTools()
        #endif
        stopFocusMaintenance()
        pendingFlushTask?.cancel()
        pendingFlushTask = nil
        terminalEngine?.resignFocus()
        terminalEngine = nil
        retainedRemoteEngine = nil
        rendererDelegateOwner = nil
        attachedViewID = nil
        pendingChunks.removeAll(keepingCapacity: false)
        pendingRendererByteCount = 0
        droppedPendingRendererByteCount = 0
        pendingPasteReview = nil
        pendingExternalLink = nil
        publishRendererDiagnosticsIfChanged(.awaitingWindow)
    }

    #if os(macOS)
    /// Resizes the containing macOS window by the exact point delta between the
    /// renderer's current grid and the requested grid. The surrounding SwiftUI
    /// chrome keeps its existing size; only the terminal canvas delta is added.
    @discardableResult
    public func fitMacWindowToTerminalGrid(columns: Int, rows: Int) -> Bool {
        terminalEngine?.fitHostWindow(columns: columns, rows: rows) ?? false
    }
    #endif


    fileprivate func updateRendererDiagnostics(_ diagnostics: SwiftTermRendererDiagnostics) {
        publishRendererDiagnosticsIfChanged(diagnostics)
    }

    private func publishRendererDiagnosticsIfChanged(
        _ diagnostics: SwiftTermRendererDiagnostics
    ) {
        guard rendererDiagnostics != diagnostics else { return }
        rendererDiagnostics = diagnostics
    }

    /// The terminal took the keyboard, or its window became the key one (the owner, 2026-10-22: "do
    /// the focus claim"): a tmux session it shows is sized to it (`TmuxControlClient.claim`).
    public var onTerminalFocused: (@MainActor () -> Void)?

    /// The grid to show a tmux pane at (`TmuxControlAction.showGrid`, 2026-10-22): another client's
    /// while it has the session's window — the same session on another device — so the program's
    /// lines break where it broke them, the space past it dotted; the terminal's own again after.
    public func showTmuxGrid(columns: Int, rows: Int, own: Bool) {
        terminalEngine?.showTmuxGrid(columns: columns, rows: rows, own: own)
    }

    public func focus() {
        guard allowsFocusOwnership else {
            stopFocusMaintenance()
            return
        }
        focusRetryTask?.cancel()
        focusRetryTask = Task { @MainActor [weak self] in
            guard let self else { return }
            // First responder can fail transiently during window activation;
            // retry briefly, but only while this terminal's window is active.
            // Focus is otherwise driven explicitly by the host UI so sheets,
            // search fields, alerts, and IME composition retain ownership.
            for _ in 0..<3 {
                guard self.allowsFocusOwnership,
                      let engine = self.terminalEngine else { return }
                if engine.focusIfActive() {
                    self.onTerminalFocused?()
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    /// Takes the keyboard now if it can, and says whether it has it. It can only if this terminal may take it, its
    /// view is in the key window and nothing is being composed. For a caller that decides for itself how long to keep
    /// asking: a Mac tab clicked in the sidebar asks until the tab's terminal is in its window (the owner, 2026-12-03:
    /// the sidebar kept the keys, and the down arrow meant for Claude moved to the next tab).
    @discardableResult
    public func focusNow() -> Bool {
        guard allowsFocusOwnership, let engine = terminalEngine, engine.focusIfActive() else { return false }
        onTerminalFocused?()
        return true
    }

    public func setFocusOwnershipAllowed(_ allowed: Bool) {
        guard allowsFocusOwnership != allowed else { return }
        allowsFocusOwnership = allowed
        if allowed {
            focus()
        } else {
            stopFocusMaintenance()
            #if canImport(UIKit)
            // updateUIView can revoke ownership during a TabView transaction.
            // Resigning synchronously asks the hosting view for its next
            // responder, re-entering that same SwiftUI graph update. Vision Pro
            // too: its workgroup tabs revoke it the same way (W10).
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.allowsFocusOwnership else { return }
                self.terminalEngine?.resignFocus()
            }
            #else
            terminalEngine?.resignFocus()
            #endif
        }
    }

    public func dismissInputFocus() {
        stopFocusMaintenance()
        terminalEngine?.resignFocus()
    }

    public func stopFocusMaintenance() {
        focusRetryTask?.cancel()
        focusRetryTask = nil
    }

    public var isLikelyRunningInteractiveProgram: Bool {
        terminalEngine?.isLikelyRunningInteractiveProgram ?? false
    }

    public var isComposingText: Bool {
        terminalEngine?.isComposingText ?? false
    }

    public var performanceDiagnostics: SwiftTermPerformanceDiagnostics {
        terminalEngine?.performanceDiagnostics ?? SwiftTermPerformanceDiagnostics()
    }

    public func getVisibleText(lastNLines: Int = 20) -> [String] {
        terminalEngine?.visibleText(lastNLines: lastNLines) ?? []
    }

    /// The live screen's rows as text, top to bottom, blank ones included: AppleScript's `contents` (2026-12-03).
    /// Empty before the terminal has a view.
    public func screenLines() -> [String] {
        terminalEngine?.liveScreenRows() ?? []
    }

    /// Every row kept, the scrollback and then the live screen, oldest first: AppleScript's `history`.
    public func historyLines() -> [String] {
        terminalEngine?.historyRows() ?? []
    }

    /// The columns and rows the terminal has now; nil before it has a view.
    public var grid: (columns: Int, rows: Int)? {
        terminalEngine?.currentGrid
    }

    /// The Mermaid diagrams on screen now (2026-10-21), for the marks beside them: an object of its
    /// own, so a change redraws the marks and never the window, as this model's published changes do.
    public let diagrams = SwiftTermDiagrams()

    /// Looks at the screen again for diagrams: as output settles, as the terminal scrolls or resizes.
    public func refreshDiagrams() {
        guard let engine = terminalEngine else {
            diagrams.update(rows: [], cellSize: nil)
            return
        }
        diagrams.update(rows: engine.screenRows(), cellSize: engine.screenCellSize)
    }

    #if os(macOS)
    /// The size, in points, of what `previewImage` pictures: the terminal as it is on screen, so a
    /// preview can draw what surrounds it (D84's backdrop and glow) at the picture's scale.
    public var previewSourceSize: CGSize? {
        guard let view = terminalEngine?.hostView, view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        return view.bounds.size
    }

    /// An in-memory, bounded rendering of the existing viewport. Never reparents
    /// the terminal, changes its grid, starts a process, or acquires input focus.
    public func previewImage(maxPixelWidth: Int = 640) -> NSImage? {
        guard let view = terminalEngine?.hostView,
              view.bounds.width > 0, view.bounds.height > 0 else { return nil }
        let scale = min(1, CGFloat(max(1, min(maxPixelWidth, 1024))) / view.bounds.width,
                        640 / view.bounds.height)
        let width = max(1, Int(view.bounds.width * scale))
        let height = max(1, Int(view.bounds.height * scale))
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil,
            pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        context.cgContext.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.cgContext.scaleBy(x: scale, y: scale)
        view.displayIgnoringOpacity(view.bounds, in: context)
        let image = NSImage(size: NSSize(width: width, height: height))
        image.addRepresentation(bitmap)
        return image
    }
    #endif

    #if canImport(UIKit)
    /// Snapshot the existing UIKit viewport without moving it or changing PTY geometry.
    ///
    /// **`canImport(UIKit)`, not `os(visionOS)`.** Every call here — `UIGraphicsImageRenderer`,
    /// `layer.render(in:)` — is ordinary UIKit and has always worked on iPhone and iPad. The
    /// narrower fence was around the *feature* that happened to want it first (the spatial
    /// overview), so a terminal could not draw itself on a phone and the session gallery had
    /// nothing to show there. Rule 52: fence the API, not the capability.
    ///
    /// Asked from a SwiftUI body — an orb's, the dock's, All Windows' cards — drawing the terminal
    /// lays out the window it is in when that window has a layout pending: a SwiftUI update inside
    /// SwiftUI's own, and AttributeGraph aborted the app (seven times on the headset, 0.4.508 to
    /// 0.4.536). So it gives the picture drawn last, and draws the next just after, outside the
    /// update; the asker, drawn again each second, shows it then.
    public func previewImage(maxPixelWidth: Int = 640) -> UIImage? {
        if !previewAsked {
            previewAsked = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                previewAsked = false
                drawPreview(maxPixelWidth: maxPixelWidth)
            }
        }
        return rememberedPreview
    }

    /// One picture asked for and not yet drawn.
    private var previewAsked = false

    /// Draws the picture now; never from inside a SwiftUI update.
    @discardableResult
    private func drawPreview(maxPixelWidth: Int) -> UIImage? {
        // Off the screen — a terminal the person has left, on an iPhone — the view may draw
        // nothing current, so it gives the picture it last drew there (2026-10-14: All Windows'
        // cards; Blur previews softens it like every other).
        guard let view = terminalEngine?.hostView, view.window != nil,
              view.bounds.width > 0, view.bounds.height > 0 else { return rememberedPreview }
        #if os(visionOS)
        TerminalRefreshCounts.shared.note(.pictures)
        #endif
        let scale = min(1, CGFloat(max(1, min(maxPixelWidth, 1024))) / view.bounds.width,
                        640 / view.bounds.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        view.layoutIfNeeded()
        view.layer.displayIfNeeded()
        let size = CGSize(width: view.bounds.width * scale, height: view.bounds.height * scale)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            // What is on screen, as it is composited: on iPhone and iPad the terminal draws with
            // Metal, which `layer.render` cannot see — its pictures were empty (the owner,
            // 2026-10-14: "i didnt see a preview"). Vision Pro's Core Graphics drawing renders
            // either way; the layer is the fallback when a snapshot cannot be had.
            if !view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: false) {
                context.cgContext.scaleBy(x: scale, y: scale)
                view.layer.render(in: context.cgContext)
            }
        }
        rememberedPreview = image
        return image
    }

    /// The picture the terminal last drew on screen, for while it is not.
    private var rememberedPreview: UIImage?

    /// Takes the picture as the view leaves the screen, while it can still draw itself.
    fileprivate func rememberPreview() {
        drawPreview(maxPixelWidth: 800)
    }
    #endif

    // MARK: Find

    /// One find step in this terminal's buffer: toward older output from the hit, or from the
    /// newest line when there is none, so the first search finds the newest match. Nil when no
    /// renderer is attached yet, which is not the same as "no match".
    public func find(_ term: String, towardOlder: Bool) -> SwiftTermFindResult? {
        guard !term.isEmpty else {
            clearSearch()
            return SwiftTermFindResult(found: false, index: 0, total: 0)
        }
        return terminalEngine?.find(term, towardOlder: towardOlder)
    }

    /// Forgets the hit and clears its highlight.
    public func clearSearch() {
        terminalEngine?.clearSearch()
    }

    /// The line the current hit is on, while it is highlighted; nil when there is none.
    public var selectedFindLine: String? {
        terminalEngine?.selectedFindLine
    }

    public func resolvePendingPaste(approvedText: String?) {
        guard let request = pendingPasteReview else { return }
        pendingPasteReview = nil
        guard let approvedText,
              SwiftTermPastePolicy.isAllowed(approvedText),
              let engine = terminalEngine else { return }
        commitPaste(approvedText, bracketed: request.bracketedPasteMode, to: engine)
    }

    private static let pasteLogger = os.Logger(subsystem: "sh.glas", category: "terminal-paste")

    /// Sends a paste or drop, and says in the log how many control characters it left out
    /// (`SwiftTermPastePolicy.isSent`), so a paste that came out short can be told from one that arrived short.
    private func commitPaste(_ text: String, bracketed: Bool, to engine: any TerminalEngine) {
        let leftOut = SwiftTermPastePolicy.leftOutCount(text)
        if leftOut > 0 {
            Self.pasteLogger.notice("event=paste-controls-left-out count=\(leftOut, privacy: .public)")
        }
        engine.commitPaste(text, bracketed: bracketed)
    }

    /// What became of text dropped on a terminal.
    public enum DroppedTextOutcome: Equatable, Sendable {
        /// Sent to the terminal.
        case typed
        /// Waiting for the person to review it (long, or more than one line).
        case awaitingReview
        /// No terminal to type it into: the pane's terminal isn't drawn yet, or has closed.
        case noTerminal
        /// Too large to paste at all, or empty.
        case refused
    }

    /// Text dropped on the terminal — files from Finder, as their paths — typed in the way a paste
    /// is: bracketed when the program asked for it, and reviewed first when it is long or spans
    /// lines, by the same rules as ⌘V (2026-10-07). Says what became of it, for the drop to report.
    @discardableResult
    public func insertDroppedText(_ text: String) -> DroppedTextOutcome {
        guard let engine = terminalEngine else { return .noTerminal }
        return requestPaste(text, bracketed: engine.isBracketedPasteMode)
    }

    public func resolvePendingExternalLink(approved: Bool) -> URL? {
        guard let request = pendingExternalLink else { return nil }
        pendingExternalLink = nil
        return approved ? request.url : nil
    }

    /// A paste or drop, typed or held for review.
    ///
    /// **The newest wins.** A review still waiting when another paste or drop comes was never
    /// answered — on screen, its sheet takes the keys and the window under it takes no drops — and
    /// left there it turned away every paste and drop after it without a word (the owner,
    /// 2026-10-16: a screenshot dragged into a terminal "just disappears"; the file had arrived,
    /// and nothing was typed). It gives way to the newer one, and says so in the log.
    @discardableResult
    fileprivate func requestPaste(_ text: String, bracketed: Bool) -> DroppedTextOutcome {
        guard !text.isEmpty else { return .refused }
        if let stale = pendingPasteReview {
            Self.pasteLogger.notice("event=paste-review-replaced waiting-bytes=\(stale.byteCount, privacy: .public)")
            pendingPasteReview = nil
        }
        if let rewritten = pasteRewrite?(text), !SwiftTermPastePolicy.requiresReview(rewritten),
           SwiftTermPastePolicy.isAllowed(rewritten) {
            guard let engine = terminalEngine else { return .noTerminal }
            Self.pasteLogger.notice("event=paste-joined bytes=\(text.utf8.count, privacy: .public)")
            commitPaste(rewritten, bracketed: bracketed, to: engine)
            return .typed
        }
        if let review = SwiftTermPastePolicy.reviewRequest(for: text, bracketed: bracketed) {
            pendingPasteReview = review
            return .awaitingReview
        } else if SwiftTermPastePolicy.isAllowed(text) {
            guard let engine = terminalEngine else { return .noTerminal }
            commitPaste(text, bracketed: bracketed, to: engine)
            return .typed
        }
        return .refused
    }

    func requestExternalLink(_ link: String) {
        guard pendingExternalLink == nil,
              let request = SwiftTermExternalLinkPolicy.validatedRequest(for: link) else {
            return
        }
        pendingExternalLink = request
    }

    fileprivate func updateCurrentDirectory(_ directory: String?) {
        guard currentDirectory != directory else { return }
        currentDirectory = directory
        appendSemanticEvent(.workingDirectoryChanged(directory: directory))
    }

    func updateTerminalTitle(_ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed.isEmpty ? nil : trimmed
        titleHeardAt = .now
        takeProgramTitle(value)
        guard terminalTitle != value else { return }
        terminalTitle = value
        if let folder = TerminalShellTitle.folder(in: value) { titleFolder = folder }
        onTerminalTitleChange?(value)
    }

    fileprivate func updateScrollPosition(_ position: Double) {
        let clampedPosition = min(1, max(0, position))
        guard scrollPosition != clampedPosition else { return }
        scrollPosition = clampedPosition
    }

    fileprivate func recordITermEvent(_ kind: SwiftTermSemanticEventKind) {
        appendSemanticEvent(kind)
    }

    fileprivate func recordDisplayRange(startY: Int, endY: Int) {
        appendSemanticEvent(.displayRangeChanged(startY: startY, endY: endY))
    }

    fileprivate func recordOSC52Decision(_ decision: SwiftTermOSC52Decision) {
        appendSemanticEvent(.osc52Denied(decision))
    }

    private func appendSemanticEvent(_ kind: SwiftTermSemanticEventKind) {
        let event = SwiftTermSemanticEvent(sequence: nextSemanticEventSequence, kind: kind)
        semanticEvents.append(event)
        nextSemanticEventSequence += 1
        if semanticEvents.count > Self.semanticEventHistoryLimit {
            semanticEvents.removeFirst(semanticEvents.count - Self.semanticEventHistoryLimit)
        }
        semanticEventPublisher.send(event)
    }

    public func ingest(data: Data, nonce: UInt64) {
        guard nonce != lastNonce else { return }
        lastNonce = nonce
        noteOutputActivity()
        #if os(visionOS)
        TerminalRefreshCounts.shared.noteOutput(from: ObjectIdentifier(self), bytes: data.count)
        #endif
        guard let terminalEngine,
              pendingFlushTask == nil,
              pendingChunks.isEmpty,
              droppedPendingRendererByteCount == 0 else {
            enqueuePendingRendererData(data)
            schedulePendingFlush()
            return
        }
        terminalEngine.receive(data)
    }

    /// SwiftUI invokes representable creation during a view update. Deferring
    /// the bootstrap feed one main-actor turn avoids delegate-published model
    /// changes during that update. New bytes remain queued until this task
    /// drains the retained prefix, preserving transport order exactly.
    private func schedulePendingFlush() {
        guard pendingFlushTask == nil,
              terminalEngine != nil,
              !pendingChunks.isEmpty || droppedPendingRendererByteCount > 0 else {
            return
        }
        pendingFlushTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, !Task.isCancelled else { return }
            self.pendingFlushTask = nil
            self.flushPending()
        }
    }

    private func flushPending() {
        guard let terminalEngine else { return }
        for chunk in pendingChunks {
            terminalEngine.receive(chunk)
        }
        pendingChunks.removeAll(keepingCapacity: true)
        pendingRendererByteCount = 0
        if droppedPendingRendererByteCount > 0 {
            // CAN aborts an incomplete escape/control string and SGR 0 returns
            // the parser to a readable style before the truthful truncation
            // notice. The count is metadata; omitted remote bytes are not
            // fabricated or silently hidden.
            let notice = Data(
                (
                    "\u{18}\u{1B}[0m\r\n"
                        + "[omitted \(droppedPendingRendererByteCount) bytes "
                        + "received before the terminal renderer attached]\r\n"
                ).utf8
            )
            terminalEngine.receive(notice)
            droppedPendingRendererByteCount = 0
        }
        // Output that arrived before the terminal was on screen had settled before its diagrams'
        // marks were there to look (`TerminalDiagramMarks` looks again as output settles): look now
        // it has landed. Without it a diagram printed while the window was opening, or brought back,
        // went unmarked (the visionOS simulator, 2026-10-27).
        refreshDiagrams()
    }

    private func enqueuePendingRendererData(_ data: Data) {
        guard !data.isEmpty else { return }
        let available = max(
            0,
            Self.maximumPendingRendererBytes - pendingRendererByteCount
        )
        if available > 0 {
            let retained = Data(data.prefix(available))
            pendingChunks.append(retained)
            pendingRendererByteCount += retained.count
        }
        droppedPendingRendererByteCount += max(0, data.count - available)
    }
}

/// What one find step found, and where that match is among all of them.
public struct SwiftTermFindResult: Equatable, Sendable {
    public let found: Bool
    /// The match's place counted from the newest, 1 being the newest; 0 when it is not known.
    public let index: Int
    /// Every match in the buffer, up to SwiftTerm's limit of 1,000.
    public let total: Int

    public init(found: Bool, index: Int, total: Int) {
        self.found = found
        self.index = index
        self.total = total
    }
}

/// A find hit that survives output (2026-10-08).
///
/// SwiftTerm keeps a hit only as the selection, and `feedPrepare` clears the selection on every
/// chunk while mouse reporting is on, which is its default. The selection is also where the next
/// search starts, so one spinner frame erased the hit before it was drawn and sent the next search
/// back to the oldest line. Mouse reporting is not turned off for this: on iOS that makes a pan
/// send arrow keys. The hit is remembered in buffer terms instead, put back after each chunk and
/// before each find, and dropped when the scrollback trims past it or its text is gone.
@MainActor
private final class SwiftTermFindTracker {
    private struct Hit {
        var start: Position
        var end: Position
        /// `totalLinesTrimmed` when the hit was found: rows shift up by one per trimmed line.
        var trimmed: Int
        var buffer: ObjectIdentifier
        var term: String
    }

    private var hit: Hit?
    /// Where the hit was last selected. A selection anywhere else is someone else's, and wins.
    private var applied: (start: Position, end: Position)?

    func find(_ term: String, towardOlder: Bool, in view: TerminalView) -> SwiftTermFindResult {
        reapply(in: view)
        let found = towardOlder ? view.findPrevious(term) : view.findNext(term)
        guard found, let selection = view.selection, selection.active else {
            forget()
            return SwiftTermFindResult(found: false, index: 0, total: 0)
        }
        // Asked at once: SwiftTerm forgets its last result on the next chunk of output.
        let summary = view.searchMatchSummary(term)
        let buffer = view.getTerminal().buffer
        hit = Hit(start: selection.start, end: selection.end, trimmed: buffer.totalLinesTrimmed,
                  buffer: ObjectIdentifier(buffer), term: term)
        applied = (selection.start, selection.end)
        let index = summary.index > 0 ? summary.total - summary.index + 1 : 0
        return SwiftTermFindResult(found: true, index: index, total: max(summary.total, 1))
    }

    /// Puts the hit back after output cleared it.
    func reapply(in view: TerminalView) {
        guard let hit, let selection = view.selection else { return }
        let terminal = view.getTerminal()
        let buffer = terminal.buffer
        // The other screen is showing: the hit belongs to the one that comes back.
        guard ObjectIdentifier(buffer) == hit.buffer else { return }
        if let applied, selection.start != applied.start || selection.end != applied.end {
            forget()
            return
        }
        let shift = buffer.totalLinesTrimmed - hit.trimmed
        let start = Position(col: hit.start.col, row: hit.start.row - shift)
        let end = Position(col: hit.end.col, row: hit.end.row - shift)
        guard shift >= 0, start.row >= 0,
              Self.text(rows: start.row...max(start.row, end.row), in: terminal)
                .range(of: hit.term, options: .caseInsensitive) != nil else {
            forget()
            return
        }
        applied = (start, end)
        guard !selection.active || selection.start != start || selection.end != end else { return }
        selection.setSelection(start: start, end: end)
    }

    func clear(in view: TerminalView) {
        forget()
        view.clearSearch()
    }

    func selectedLine(in view: TerminalView) -> String? {
        guard hit != nil, let applied, let selection = view.selection, selection.active,
              selection.start == applied.start, selection.end == applied.end else { return nil }
        return Self.text(rows: applied.start.row...applied.start.row, in: view.getTerminal())
    }

    private func forget() {
        hit = nil
        applied = nil
    }

    /// The text of buffer rows, counted from the oldest line still kept.
    private static func text(rows: ClosedRange<Int>, in terminal: Terminal) -> String {
        let top = terminal.buffer.totalLinesTrimmed
        return rows.compactMap { row in
            terminal.getScrollInvariantLine(row: top + row).map { SwiftTermBufferText.text(of: $0, in: terminal) }
        }.joined()
    }
}

/// A terminal's last lines, read from its end: the cost is the lines read, not the history behind
/// them. A tab keeps up to 10,000 lines, and a tab in tmux keeps the pane's history from the start
/// (D83). Read whole for the screen reader after every line output scrolled, a pane of 2,000 lines
/// took 15 seconds to reattach, and 26 panes of 1,500 didn't in two minutes (2026-10-19, measured
/// in a debug build; the Mac's 26 tabs held the app for seconds after 0.4.482 launched).
@MainActor
enum SwiftTermBufferText {
    /// The rows on screen now, top to bottom, each with whether it carries on the row above: what
    /// is looked through for diagrams (`TerminalDiagramFinder`), a screen at a time.
    static func screenRows(of terminal: Terminal) -> [SwiftTermScreenRow] {
        let top = terminal.buffer.totalLinesTrimmed + terminal.getTopVisibleRow()
        return (0..<max(0, terminal.rows)).map { row in
            let line = terminal.getScrollInvariantLine(row: top + row)
            return SwiftTermScreenRow(line.map(cellText(of:)) ?? "", continuesAbove: line?.isWrapped ?? false)
        }
    }

    /// A row's text as it shows: each character once (a wide one's second cell is part of it), and a cell nothing was
    /// written to as the blank it shows as. SwiftTerm gives such a cell as NUL, and programs leave them between words
    /// by moving the cursor over their spaces: Claude Code's classic renderer (2.1.332, `"tui": "default"`) draws its
    /// footer as `⏵⏵ CSI 6G auto CSI 11G mode …`, so its "esc to interrupt" read as `esc\0to\0interrupt`, its tab
    /// never pulsed while it worked and `glass wait` never saw it work (the owner, 2026-11-28: "not pulsating while
    /// working"). The prompt tracker reads cells the same way (`TerminalPromptTracker.cellText`).
    static func text(of line: BufferLine, in terminal: Terminal) -> String {
        line.translateToString(trimRight: true, skipNullCellsFollowingWide: true,
                               characterProvider: { terminal.getCharacter(for: $0) })
            .replacingOccurrences(of: "\u{0}", with: " ")
    }

    /// The same, one character a cell (a wide one's second cell a blank), for text placed by its columns.
    static func cellText(of line: BufferLine) -> String {
        line.translateToString(trimRight: true).replacingOccurrences(of: "\u{0}", with: " ")
    }

    /// What the live screen says, for whether output did anything (2026-11-22): which screen it is, how far its text
    /// has scrolled, and the characters on it, wherever the view is scrolled to. Not colours, and not the cursor: an
    /// idle Antigravity CLI blinks its cursor by drawing the cell under it reversed and back about twice a second,
    /// which read as the terminal working without pause (the owner: "the Antigravity icon continues to pulse though
    /// the terminal session seems idle").
    static func activityFingerprint(of terminal: Terminal) -> Int {
        // The live screen's first row as `getScrollInvariantLine(row:)` counts: the cursor's, less its row on screen.
        let top = terminal.scrollInvariantCursorRow - terminal.getCursorLocation().y
        var hasher = Hasher()
        hasher.combine(terminal.isCurrentBufferAlternate)
        hasher.combine(top)
        for row in 0..<max(0, terminal.rows) {
            guard let line = terminal.getScrollInvariantLine(row: top + row) else {
                hasher.combine(-1)
                continue
            }
            for column in 0..<min(terminal.cols, line.count) {
                hasher.combine(line[column].getCharacter())
            }
        }
        return hasher.finalize()
    }

    /// The live screen's rows as text, top to bottom, wherever the view is scrolled to: what a program shows now.
    static func liveRows(of terminal: Terminal) -> [String] {
        let top = terminal.scrollInvariantCursorRow - terminal.getCursorLocation().y
        return (0..<max(0, terminal.rows)).map { row in
            terminal.getScrollInvariantLine(row: top + row).map { text(of: $0, in: terminal) } ?? ""
        }
    }

    /// Every row the terminal still keeps, oldest first: its scrollback, then the live screen, wherever the view is
    /// scrolled to. Blank rows stay, as they were printed: AppleScript's `history`, as Terminal gives it (2026-12-03).
    static func historyRows(of terminal: Terminal) -> [String] {
        let first = terminal.buffer.totalLinesTrimmed
        let last = terminal.scrollInvariantCursorRow - terminal.getCursorLocation().y + max(0, terminal.rows) - 1
        guard last >= first else { return [] }
        return (first...last).map { row in
            terminal.getScrollInvariantLine(row: row).map { text(of: $0, in: terminal) } ?? ""
        }
    }

    /// One cell at the view's font, in points: its grid's frame over its grid; nil before it is measured.
    static func cellSize(of view: TerminalView) -> CGSize? {
        let terminal = view.getTerminal()
        guard terminal.cols > 0, terminal.rows > 0 else { return nil }
        let optimal = view.getOptimalFrameSize().size
        let cell = CGSize(width: optimal.width / CGFloat(terminal.cols), height: optimal.height / CGFloat(terminal.rows))
        return cell.width > 0 && cell.height > 0 ? cell : nil
    }

    /// The last `count` lines with any text, oldest first: what `getBufferAsData` holds, as lines,
    /// with the empty ones left out.
    static func lastLines(_ count: Int, of terminal: Terminal) -> [String] {
        guard count > 0 else { return [] }
        let top = terminal.buffer.totalLinesTrimmed
        // The buffer's last line: the screen's last row, further down when scrolled back.
        var last = top + terminal.getTopVisibleRow() + terminal.rows - 1
        while last >= top, terminal.getScrollInvariantLine(row: last) == nil { last -= 1 }
        var step = 1
        while terminal.getScrollInvariantLine(row: last + step) != nil {
            last += step
            step *= 2
        }
        while step > 1 {
            step /= 2
            if terminal.getScrollInvariantLine(row: last + step) != nil { last += step }
        }
        var lines: [String] = []
        var row = last
        while row >= top, lines.count < count {
            if let text = terminal.getScrollInvariantLine(row: row).map({ text(of: $0, in: terminal) }),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append(text)
            }
            row -= 1
        }
        return lines.reversed()
    }
}

/// Keeps what someone selected while output arrives. SwiftTerm lets go of the selection at
/// every chunk of output while mouse reporting is allowed (`feedPrepare`), so with anything
/// printing — Claude Code's spinner, tmux's status line — a selection lasted until the next frame
/// (owner, 2026-10-09: "I can't select text in terminals... it seems to be deselected with a
/// refresh of screen"). Taken before a chunk and put back after it, where its text still is; a
/// selection whose text the output changed is gone, as SwiftTerm meant.
@MainActor
enum SwiftTermSelectionKeeper {
    struct Kept {
        let start: Position
        let end: Position
        /// `totalLinesTrimmed` when taken: rows shift up by one per trimmed line.
        let trimmed: Int
        let buffer: ObjectIdentifier
        let text: String
    }

    static func take(from view: TerminalView) -> Kept? {
        guard let selection = view.selection, selection.active else { return nil }
        let buffer = view.getTerminal().buffer
        return Kept(start: selection.start, end: selection.end, trimmed: buffer.totalLinesTrimmed,
                    buffer: ObjectIdentifier(buffer), text: selection.getSelectedText())
    }

    /// Puts the selection back where its text went, or lets it go where its text did. Output
    /// leaves it in place where it doesn't take it — with mouse reporting off, as a Vision Pro
    /// terminal turns it while it has a selection — and it is checked the same.
    static func restore(_ kept: Kept?, in view: TerminalView) {
        guard let kept, let selection = view.selection else { return }
        let buffer = view.getTerminal().buffer
        // The other screen is showing, or the selected lines were trimmed away.
        let shift = buffer.totalLinesTrimmed - kept.trimmed
        guard ObjectIdentifier(buffer) == kept.buffer, shift >= 0,
              min(kept.start.row, kept.end.row) - shift >= 0 else {
            selection.selectNone()
            return
        }
        if !selection.active || shift != 0 {
            selection.setSelection(start: Position(col: kept.start.col, row: kept.start.row - shift),
                                   end: Position(col: kept.end.col, row: kept.end.row - shift))
        }
        if selection.getSelectedText() != kept.text { selection.selectNone() }
    }
}

public struct SwiftTermExternalLinkRequest: Identifiable, Equatable {
    public let id: UUID
    public let url: URL
    public let normalizedHost: String
    public let port: Int?

    public var exactURL: String { url.absoluteString }

    fileprivate init(
        id: UUID = UUID(),
        url: URL,
        normalizedHost: String,
        port: Int?
    ) {
        self.id = id
        self.url = url
        self.normalizedHost = normalizedHost
        self.port = port
    }
}

public enum SwiftTermExternalLinkPolicy {
    public static let maximumURLBytes = 8_192

    private static func containsUnsafeDisplayScalar(_ value: String) -> Bool {
        value.unicodeScalars.contains { scalar in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .spaceSeparator:
                return true
            default:
                return false
            }
        }
    }

    public static func validatedRequest(for link: String) -> SwiftTermExternalLinkRequest? {
        guard !link.isEmpty,
              link.utf8.count <= maximumURLBytes,
              link == link.trimmingCharacters(in: .whitespacesAndNewlines),
              !link.unicodeScalars.contains(where: { scalar in
                  switch scalar.properties.generalCategory {
                  case .control, .format:
                      return true
                  default:
                      return false
                  }
              }),
              var components = URLComponents(string: link),
              let rawScheme = components.scheme,
              ["http", "https"].contains(rawScheme.lowercased()),
              components.user == nil,
              components.password == nil,
              let rawHost = components.host,
              !rawHost.isEmpty,
              !containsUnsafeDisplayScalar(rawHost) else {
            return nil
        }

        components.scheme = rawScheme.lowercased()
        guard let url = components.url,
              let normalizedURLHost = url.host?.lowercased(),
              !normalizedURLHost.isEmpty,
              !containsUnsafeDisplayScalar(normalizedURLHost) else {
            return nil
        }

        return SwiftTermExternalLinkRequest(
            url: url,
            normalizedHost: normalizedURLHost,
            port: components.port
        )
    }
}

public struct SwiftTermPasteReview: Identifiable, Equatable {
    public let id: UUID
    public let content: String
    public let byteCount: Int
    public let lineCount: Int
    public let bracketedPasteMode: Bool
    public let exceedsMaximumSize: Bool
}

public enum SwiftTermPastePolicy {
    public static let directPasteMaximumBytes = 4_096
    public static let maximumPayloadBytes = 262_144
    private static let bracketedPasteStart = Data([0x1b, 0x5b, 0x32, 0x30, 0x30, 0x7e])
    private static let bracketedPasteEnd = Data([0x1b, 0x5b, 0x32, 0x30, 0x31, 0x7e])

    public static func isAllowed(_ text: String) -> Bool {
        !text.isEmpty && text.utf8.count <= maximumPayloadBytes
    }

    public static func requiresReview(_ text: String) -> Bool {
        text.contains("\n")
            || text.contains("\r")
            || text.utf8.count > directPasteMaximumBytes
    }

    public static func reviewRequest(
        for text: String,
        bracketed: Bool
    ) -> SwiftTermPasteReview? {
        guard requiresReview(text) || !isAllowed(text) else { return nil }
        let byteCount = text.utf8.count
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        return SwiftTermPasteReview(
            id: UUID(),
            content: byteCount <= maximumPayloadBytes ? text : "",
            byteCount: byteCount,
            lineCount: normalized.split(separator: "\n", omittingEmptySubsequences: false).count,
            bracketedPasteMode: bracketed,
            exceedsMaximumSize: byteCount > maximumPayloadBytes
        )
    }

    /// Whether a paste sends `scalar`. A paste is text, never keys (2026-11-08): a pasted `ESC [ 201 ~` ended
    /// bracketed paste early and what followed ran as typed, and a Ctrl-O in a one-line paste, bash's
    /// operate-and-get-next, ran the line without a review. Every C0 control but tab, newline and return is left
    /// out, and DEL and the C1 controls (U+0080–U+009F, among them the one-character CSI), bracketed or not:
    /// xterm's default (`allowPasteControls` false).
    static func isSent(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09, 0x0A, 0x0D: true
        case 0x00...0x1F, 0x7F...0x9F: false
        default: true
        }
    }

    /// How many of `text`'s characters a paste leaves out, for the log.
    public static func leftOutCount(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { $0 + (isSent($1) ? 0 : 1) }
    }

    public static func framedData(for text: String, bracketed: Bool) -> Data {
        var data = Data()
        if bracketed {
            data.append(bracketedPasteStart)
        }
        var sent = String.UnicodeScalarView()
        sent.append(contentsOf: text.unicodeScalars.lazy.filter(isSent))
        data.append(Data(String(sent).utf8))
        if bracketed {
            data.append(bracketedPasteEnd)
        }
        return data
    }
}

/// Whether a terminal's output is arriving (D84): true from a chunk until it has been quiet
/// for `quiet`. Told at most four times a second (`noteOutputActivity`); changes only when it
/// starts or stops, so a view observing it redraws twice per burst, not per chunk.
@MainActor
@Observable
public final class SwiftTermOutputActivity {
    public private(set) var isActive = false
    @ObservationIgnored public var quiet: Duration = .milliseconds(1_200)
    @ObservationIgnored private var lastOutput: ContinuousClock.Instant?
    @ObservationIgnored private var watch: Task<Void, Never>?

    public init() {}

    public func note(at now: ContinuousClock.Instant = .now) {
        lastOutput = now
        if !isActive { isActive = true }
        guard watch == nil else { return }
        watch = Task { [weak self] in
            while let self {
                try? await Task.sleep(for: .milliseconds(300))
                guard let last = self.lastOutput, ContinuousClock.now - last < self.quiet else {
                    self.isActive = false
                    self.watch = nil
                    return
                }
            }
        }
    }
}

/// Whether output did anything (2026-11-22): the live screen's fingerprint (`SwiftTermBufferText.activityFingerprint`)
/// against the last one looked at. Changed text, or text scrolled, is the program working. The same text redrawn is
/// not: an idle Antigravity CLI blinks its cursor by redrawing its input line about twice a second, and its mark
/// pulsed as if it were working without pause.
nonisolated struct SwiftTermActivityGate {
    /// How long after output arrives the screen is looked at: by then it has been drawn, and a burst is one look.
    static let lookAfter: Duration = .milliseconds(200)
    private var last: Int?

    /// True when `fingerprint` differs from the last, taken as the last now. Nil (no screen yet, the terminal not
    /// drawn) can't be told apart from work, and counts, as all output did before.
    mutating func changed(_ fingerprint: Int?) -> Bool {
        guard let fingerprint else { return true }
        guard fingerprint != last else { return false }
        last = fingerprint
        return true
    }
}

/// A database SQL in a terminal can open in: a saved database, by its name.
public struct SwiftTermSQLDestination: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String

    public init(id: UUID, title: String) {
        self.id = id
        self.title = title
    }
}

public struct SwiftTermThemeColor: Equatable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

public struct SwiftTermTheme: Equatable {
    public var fontSize: CGFloat
    public var fontName: String
    public var foreground: (red: Double, green: Double, blue: Double)
    public var background: (red: Double, green: Double, blue: Double, alpha: Double)
    public var cursor: (red: Double, green: Double, blue: Double)
    public var selection: (red: Double, green: Double, blue: Double, alpha: Double)
    public var ansiColors: [SwiftTermThemeColor]

    public init(
        fontSize: CGFloat,
        foreground: (red: Double, green: Double, blue: Double),
        background: (red: Double, green: Double, blue: Double, alpha: Double),
        cursor: (red: Double, green: Double, blue: Double),
        fontName: String = "SF Mono",
        selection: (red: Double, green: Double, blue: Double, alpha: Double) = (0, 0.48, 1, 0.3),
        ansiColors: [SwiftTermThemeColor] = []
    ) {
        self.fontSize = fontSize
        self.fontName = fontName
        self.foreground = foreground
        self.background = background
        self.cursor = cursor
        self.selection = selection
        self.ansiColors = ansiColors
    }

    public static func == (lhs: SwiftTermTheme, rhs: SwiftTermTheme) -> Bool {
        lhs.fontSize == rhs.fontSize
            && lhs.fontName == rhs.fontName
            && lhs.foreground == rhs.foreground
            && lhs.background == rhs.background
            && lhs.cursor == rhs.cursor
            && lhs.selection == rhs.selection
            && lhs.ansiColors == rhs.ansiColors
    }

    /// What the terminal answers a program that asks for its colours (OSC 10 and 11): the text's, and the
    /// background's whatever its opacity — SwiftTerm's own answer outside tmux.
    public var answeredColors: TerminalColors {
        TerminalColors(foreground: .init(red: foreground.red, green: foreground.green, blue: foreground.blue),
                       background: .init(red: background.red, green: background.green, blue: background.blue))
    }

    #if os(macOS)
    /// The text's colour as the view draws it.
    var nativeText: NSColor {
        NSColor(srgbRed: foreground.red, green: foreground.green, blue: foreground.blue, alpha: 1)
    }
    /// The background as the view draws it: its opacity is the theme's (none: the glass behind shows).
    var nativeBackground: NSColor {
        NSColor(srgbRed: background.red, green: background.green, blue: background.blue, alpha: background.alpha)
    }
    #else
    var nativeText: UIColor {
        UIColor(red: foreground.red, green: foreground.green, blue: foreground.blue, alpha: 1)
    }
    var nativeBackground: UIColor {
        UIColor(red: background.red, green: background.green, blue: background.blue, alpha: background.alpha)
    }
    #endif
}

/// **A program gives the terminal its own colours back** (2026-11-24). OSC 110 and 111 ask for the text and the
/// background the terminal had before the program set its own (OSC 10 and 11); SwiftTerm ignores both, so what a
/// program set stayed after it left. GitHub Copilot's CLI sets GitHub's colours as it starts and asks for these
/// back as it quits. Handled here, where the theme is known: `restore` puts the theme's back, the text's (true)
/// or the background's (false). SwiftTerm has no handler of its own for either code.
enum TerminalColorReset {
    static func install(on terminal: Terminal, restore: @escaping @MainActor (_ text: Bool) -> Void) {
        terminal.parser.oscHandlers[110] = { _ in MainActor.assumeIsolated { restore(true) } }
        terminal.parser.oscHandlers[111] = { _ in MainActor.assumeIsolated { restore(false) } }
    }
}

public struct SwiftTermRuntimeSettings: Equatable {
    public var cursorStyle: String
    public var blinkingCursor: Bool
    public var scrollbackLines: Int
    public var optionAsMetaKey: Bool
    /// When a printed path's file shows by itself under the pointer (the Mac's, 2026-10-16).
    public var pathPreviews: TerminalPathPreviews

    public init(
        cursorStyle: String,
        blinkingCursor: Bool,
        scrollbackLines: Int,
        optionAsMetaKey: Bool = false,
        pathPreviews: TerminalPathPreviews = .mouseover
    ) {
        self.cursorStyle = cursorStyle
        self.blinkingCursor = blinkingCursor
        self.scrollbackLines = min(100_000, max(0, scrollbackLines))
        self.optionAsMetaKey = optionAsMetaKey
        self.pathPreviews = pathPreviews
    }
}

/// Narrow boundary between terminal transport/state and the concrete renderer.
/// The active implementation remains SwiftTerm; an alternate renderer only needs to
/// conform here and be selected by `SwiftTermHostView.makeEngine`.
/// A key the Terminal Keys menu presses: what a software keyboard lacks.
public enum SwiftTermAccessoryKey: Hashable, Sendable {
    case escape, tab
    /// Control held for the next key typed.
    case controlForNextKey
    case up, down, left, right
    /// F1–F12.
    case function(Int)
}

#if canImport(UIKit)
@MainActor
private protocol TerminalEngine: AnyObject {
    var identity: ObjectIdentifier { get }
    var hostView: UIView { get }
    var isLikelyRunningInteractiveProgram: Bool { get }
    var isComposingText: Bool { get }
    var rendererDiagnostics: SwiftTermRendererDiagnostics { get }
    var performanceDiagnostics: SwiftTermPerformanceDiagnostics { get }

    func configure(theme: SwiftTermTheme, runtimeSettings: SwiftTermRuntimeSettings)
    func updateDelegate(_ delegate: TerminalViewDelegate)
    func receive(_ data: Data)
    /// True while output is being read: what the terminal sends then answers the program.
    var isFeedingOutput: Bool { get }
    func recordInput(byteCount: Int)
    func focusIfActive() -> Bool
    func resignFocus()
    func refreshAccessibilityViewport()
    func visibleText(lastNLines: Int) -> [String]
    /// The rows on screen now, and one cell's size, for the diagram marks (`TerminalDiagramFinder`).
    func screenRows() -> [SwiftTermScreenRow]
    /// What the live screen says, for whether output did anything (`SwiftTermBufferText.activityFingerprint`).
    func activityFingerprint() -> Int
    /// The live screen's rows as text, top to bottom (agent tabs, phase 1e: `TerminalScreenRules`).
    func liveScreenRows() -> [String]
    /// Every row kept, the scrollback and then the live screen, oldest first (AppleScript's `history`).
    func historyRows() -> [String]
    var screenCellSize: CGSize? { get }
    func find(_ term: String, towardOlder: Bool) -> SwiftTermFindResult
    func clearSearch()
    var selectedFindLine: String? { get }
    func commitPaste(_ text: String, bracketed: Bool)
    /// Whether the program in the terminal asked for bracketed paste.
    var isBracketedPasteMode: Bool { get }
    /// Called as the view is about to leave the screen, while it can still draw itself.
    var onLeavingWindow: (@MainActor () -> Void)? { get set }
    /// D75: Scale on or off (`SwiftTermHostModel.setScaling`), and the grid it keeps.
    func setScaling(_ enabled: Bool)
    var keptGrid: SwiftTermScaledGrid? { get }
    /// The rows and columns SwiftTerm has now.
    var currentGrid: (columns: Int, rows: Int) { get }
    /// Under Scale, the window resized by `factor`, or to the font's own size for nil.
    func zoomWindow(by factor: CGFloat?) -> Bool
    var onScaledGridChange: ((SwiftTermScaledGrid?) -> Void)? { get set }
    /// The grid to show a tmux pane at (`TmuxControlAction.showGrid`): another client's while it
    /// has the window, the space past it dotted; the terminal's own frame either way.
    func showTmuxGrid(columns: Int, rows: Int, own: Bool)
    /// Type-ahead (D102): the shell's prompt, followed as output is read. Made with the terminal, before
    /// any output, so the first prompt's marks are seen.
    var promptTracker: TerminalPromptTracker { get }
    /// Agent tabs (phase 1): what the program says it is doing (OSC 7501), heard as output is read.
    var programStatusReader: TerminalProgramStatusReader { get }
    /// An answer to the program's own question, sent after the fact: where tmux stands between, the answer the
    /// terminal made as the question was read was dropped. Straight to the program, never as typing. Nothing where no
    /// tmux stands between (the terminal answered in time).
    func answerProgram(_ text: String)
    /// After each chunk of output has been read.
    var onOutputRead: (() -> Void)? { get set }
    /// The grey text after the cursor; nil hides it.
    func showTypeAheadGhost(_ text: String?, columnsLeft: Int)
    /// Types `text` as if keyed: a suggestion's chip.
    func typeText(_ text: String)
}

public enum SwiftTermHardwareKeyPolicy {
    /// SwiftTerm's legacy input path maps F10 to F9 and drops F12-F24. Keep
    /// Kitty protocol handling in SwiftTerm, but provide the standard xterm
    /// sequences when the remote has not enabled Kitty keyboard reporting.
    public static func legacyFunctionKeySequence(for keyCode: UIKeyboardHIDUsage) -> [UInt8]? {
        switch keyCode {
        case .keyboardF10:
            return EscapeSequences.cmdF[9]
        case .keyboardF12:
            return EscapeSequences.cmdF[11]
        case .keyboardF13:
            return csiTilde(25)
        case .keyboardF14:
            return csiTilde(26)
        case .keyboardF15:
            return csiTilde(28)
        case .keyboardF16:
            return csiTilde(29)
        case .keyboardF17:
            return csiTilde(31)
        case .keyboardF18:
            return csiTilde(32)
        case .keyboardF19:
            return csiTilde(33)
        case .keyboardF20:
            return csiTilde(34)
        case .keyboardF21:
            return csiTilde(42)
        case .keyboardF22:
            return csiTilde(43)
        case .keyboardF23:
            return csiTilde(44)
        case .keyboardF24:
            return csiTilde(45)
        default:
            return nil
        }
    }

    private static func csiTilde(_ number: Int) -> [UInt8] {
        Array("\u{1B}[\(number)~".utf8)
    }
}

public enum SwiftTermSpecialKey: Equatable, Sendable {
    case escape
    case tab
    case left(applicationCursor: Bool)
    case down(applicationCursor: Bool)
    case up(applicationCursor: Bool)
    case right(applicationCursor: Bool)
    case function(Int)
}

public enum SwiftTermSpecialKeyPolicy {
    public static func sequence(for key: SwiftTermSpecialKey) -> [UInt8]? {
        switch key {
        case .escape:
            return EscapeSequences.cmdEsc
        case .tab:
            return EscapeSequences.cmdTab
        case .left(let applicationCursor):
            return applicationCursor ? EscapeSequences.moveLeftApp : EscapeSequences.moveLeftNormal
        case .down(let applicationCursor):
            return applicationCursor ? EscapeSequences.moveDownApp : EscapeSequences.moveDownNormal
        case .up(let applicationCursor):
            return applicationCursor ? EscapeSequences.moveUpApp : EscapeSequences.moveUpNormal
        case .right(let applicationCursor):
            return applicationCursor ? EscapeSequences.moveRightApp : EscapeSequences.moveRightNormal
        case .function(let number):
            guard (1...EscapeSequences.cmdF.count).contains(number) else { return nil }
            return EscapeSequences.cmdF[number - 1]
        }
    }
}

public struct SwiftTermCursorScrubDelta: Equatable, Sendable {
    public let horizontal: Int
    public let vertical: Int

    public static let zero = SwiftTermCursorScrubDelta(horizontal: 0, vertical: 0)

    public init(horizontal: Int, vertical: Int) {
        self.horizontal = horizontal
        self.vertical = vertical
    }
}

public enum SwiftTermCursorScrubAxis: Equatable, Sendable {
    case horizontal
    case vertical
}

public enum SwiftTermCursorScrubPolicy {
    /// Both axes remain available for the entire drag, including direction changes.
    public static func freeformDelta(
        horizontalPoints: Double, verticalPoints: Double,
        cellWidth: Double, cellHeight: Double
    ) -> SwiftTermCursorScrubDelta {
        SwiftTermCursorScrubDelta(
            horizontal: quantizedSteps(points: horizontalPoints, cellSize: cellWidth),
            vertical: quantizedSteps(points: verticalPoints, cellSize: cellHeight)
        )
    }
    public static let maximumStepsPerAxis = 256
    public static let maximumStepsPerUpdate = 4
    public static let deadZoneInCells = 0.45

    public static func dominantAxis(
        horizontalPoints: Double,
        verticalPoints: Double,
        cellWidth: Double,
        cellHeight: Double
    ) -> SwiftTermCursorScrubAxis? {
        guard horizontalPoints.isFinite,
              verticalPoints.isFinite,
              cellWidth.isFinite,
              cellHeight.isFinite,
              cellWidth > 0,
              cellHeight > 0 else { return nil }

        let horizontalCells = abs(horizontalPoints / cellWidth)
        let verticalCells = abs(verticalPoints / cellHeight)
        guard max(horizontalCells, verticalCells) >= deadZoneInCells else { return nil }
        return horizontalCells >= verticalCells ? .horizontal : .vertical
    }

    public static func quantizedDelta(
        horizontalPoints: Double,
        verticalPoints: Double,
        cellWidth: Double,
        cellHeight: Double,
        lockedAxis: SwiftTermCursorScrubAxis
    ) -> SwiftTermCursorScrubDelta {
        switch lockedAxis {
        case .horizontal:
            return SwiftTermCursorScrubDelta(
                horizontal: quantizedSteps(points: horizontalPoints, cellSize: cellWidth),
                vertical: 0
            )
        case .vertical:
            return SwiftTermCursorScrubDelta(
                horizontal: 0,
                vertical: quantizedSteps(points: verticalPoints, cellSize: cellHeight)
            )
        }
    }

    public static func incrementalDelta(
        current: SwiftTermCursorScrubDelta,
        previouslyApplied: SwiftTermCursorScrubDelta
    ) -> SwiftTermCursorScrubDelta {
        SwiftTermCursorScrubDelta(
            horizontal: cappedDifference(current.horizontal, previouslyApplied.horizontal),
            vertical: cappedDifference(current.vertical, previouslyApplied.vertical)
        )
    }

    public static func adding(
        _ delta: SwiftTermCursorScrubDelta,
        to applied: SwiftTermCursorScrubDelta
    ) -> SwiftTermCursorScrubDelta {
        SwiftTermCursorScrubDelta(
            horizontal: applied.horizontal + delta.horizontal,
            vertical: applied.vertical + delta.vertical
        )
    }

    public static func keys(
        for delta: SwiftTermCursorScrubDelta,
        applicationCursor: Bool
    ) -> [SwiftTermSpecialKey] {
        var keys: [SwiftTermSpecialKey] = []
        let horizontalCount = boundedMagnitude(delta.horizontal)
        let verticalCount = boundedMagnitude(delta.vertical)
        keys.reserveCapacity(horizontalCount + verticalCount)

        if delta.horizontal < 0 {
            keys.append(contentsOf: repeatElement(
                .left(applicationCursor: applicationCursor),
                count: horizontalCount
            ))
        } else if delta.horizontal > 0 {
            keys.append(contentsOf: repeatElement(
                .right(applicationCursor: applicationCursor),
                count: horizontalCount
            ))
        }

        if delta.vertical < 0 {
            keys.append(contentsOf: repeatElement(
                .up(applicationCursor: applicationCursor),
                count: verticalCount
            ))
        } else if delta.vertical > 0 {
            keys.append(contentsOf: repeatElement(
                .down(applicationCursor: applicationCursor),
                count: verticalCount
            ))
        }

        return keys
    }

    public static func sequences(
        for delta: SwiftTermCursorScrubDelta,
        applicationCursor: Bool
    ) -> [[UInt8]] {
        keys(for: delta, applicationCursor: applicationCursor).compactMap {
            SwiftTermSpecialKeyPolicy.sequence(for: $0)
        }
    }

    private static func quantizedSteps(points: Double, cellSize: Double) -> Int {
        guard points.isFinite, cellSize.isFinite, cellSize > 0 else { return 0 }
        let rawSteps = points / cellSize
        guard rawSteps.isFinite else { return 0 }
        let boundedSteps = min(
            max(rawSteps, -Double(maximumStepsPerAxis)),
            Double(maximumStepsPerAxis)
        )
        return Int(boundedSteps.rounded(.towardZero))
    }

    private static func cappedDifference(_ current: Int, _ previous: Int) -> Int {
        let (difference, overflow) = current.subtractingReportingOverflow(previous)
        if overflow {
            return current >= previous ? maximumStepsPerUpdate : -maximumStepsPerUpdate
        }
        return min(max(difference, -maximumStepsPerUpdate), maximumStepsPerUpdate)
    }

    private static func boundedMagnitude(_ value: Int) -> Int {
        guard value != .min else { return maximumStepsPerAxis }
        return min(abs(value), maximumStepsPerAxis)
    }
}

/// A native keyboard toolbar replaces SwiftTerm's permanently expanded
/// engineering key row. UIKit supplies the accessory material and spacing;
/// only the drag-capable cursor control needs a custom view.
@MainActor
private final class MinimalTerminalAccessoryView: UIToolbar {
    private var baseItems: [UIBarButtonItem] = []
    private weak var installedToolsView: UIView?

    #if os(iOS)
    /// The system keyboard is held back (`SwiftTermHostModel.hidesSystemKeyboard`), and this bar stands alone at the
    /// foot of the screen: its leading button brings the keyboard rather than putting one away (2026-12-01: "no on
    /// screen keyboard unless I ask for it").
    var systemKeyboardHeld = false {
        didSet { if systemKeyboardHeld != oldValue { updateLeadingItem() } }
    }
    private weak var leadingItem: UIBarButtonItem?

    private func updateLeadingItem() {
        leadingItem?.image = UIImage(systemName: systemKeyboardHeld ? "keyboard" : "keyboard.chevron.compact.down")
        leadingItem?.accessibilityLabel = systemKeyboardHeld ? "Show Keyboard" : "Dismiss Keyboard"
        leadingItem?.accessibilityIdentifier = systemKeyboardHeld ? "terminal-accessory-show-keyboard" : nil
    }
    #endif

    #if os(iOS)
    func setToolsView(_ view: UIView?) {
        guard view !== installedToolsView else { return }
        installedToolsView = view
        toolsItem = view.map { view in
            view.frame = CGRect(x: 0, y: 0, width: 100, height: 44)
            view.widthAnchor.constraint(equalToConstant: 100).isActive = true
            view.heightAnchor.constraint(equalToConstant: 44).isActive = true
            return UIBarButtonItem(customView: view)
        }
        layOutItems()
    }

    private var toolsItem: UIBarButtonItem?

    /// An iPhone Duo held like a book has its fold down the middle of the bar: Tools and the cursor
    /// pad go beside Dismiss rather than across the fold (2026-10-21).
    var keepsOffMiddle = false {
        didSet { if keepsOffMiddle != oldValue { layOutItems() } }
    }

    /// Dismiss, then Tools and the cursor pad in the middle, then Keys; or, kept off the middle,
    /// Tools and the cursor pad beside Dismiss.
    private func layOutItems() {
        var updated = baseItems
        if let toolsItem { updated.insert(toolsItem, at: 2) }
        if keepsOffMiddle { updated.remove(at: 1) }
        items = updated
    }
    #endif
    private weak var terminalView: ReviewingTerminalView?
    private let onDismissKeyboard: @MainActor () -> Void
    private let onShownChange: @MainActor (Bool) -> Void
    private var appliedCursorDelta = SwiftTermCursorScrubDelta.zero
    private var lockedCursorAxis: SwiftTermCursorScrubAxis?
    private var cursorDrainTask: Task<Void, Never>?

    init(
        terminalView: ReviewingTerminalView,
        onDismissKeyboard: @escaping @MainActor () -> Void,
        onShownChange: @escaping @MainActor (Bool) -> Void
    ) {
        self.terminalView = terminalView
        self.onDismissKeyboard = onDismissKeyboard
        self.onShownChange = onShownChange
        super.init(frame: CGRect(x: 0, y: 0, width: 0, height: 44))
        sizeToFit()
        #if os(iOS)
        frame.size.height = 60
        #else
        frame.size.height = 44
        #endif
        autoresizingMask = [.flexibleWidth]

        let dismissItem = UIBarButtonItem(
            image: UIImage(systemName: "keyboard.chevron.compact.down"),
            style: .plain,
            target: self,
            action: #selector(dismissKeyboard)
        )
        dismissItem.accessibilityLabel = "Dismiss Keyboard"
        #if os(iOS)
        leadingItem = dismissItem
        #endif

        var cursorConfiguration = UIButton.Configuration.tinted()
        #if !os(iOS)
        cursorConfiguration.title = "Cursor"
        #endif
        cursorConfiguration.image = UIImage(
            systemName: "arrow.up.and.down.and.arrow.left.and.right"
        )
        cursorConfiguration.imagePadding = 5
        cursorConfiguration.cornerStyle = .capsule
        #if os(iOS)
        cursorConfiguration.titleLineBreakMode = .byTruncatingTail
        #endif
        let cursorPad = UIButton(configuration: cursorConfiguration)
        #if os(iOS)
        cursorPad.titleLabel?.numberOfLines = 1
        #endif
        cursorPad.accessibilityLabel = "Drag to move cursor"
        cursorPad.accessibilityHint = "Drag to move by terminal character cells."
        #if os(iOS)
        cursorPad.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Move left") { [weak self] _ in
                self?.sendArrow(.left); return self != nil
            },
            UIAccessibilityCustomAction(name: "Move right") { [weak self] _ in
                self?.sendArrow(.right); return self != nil
            },
            UIAccessibilityCustomAction(name: "Move up") { [weak self] _ in
                self?.sendArrow(.up); return self != nil
            },
            UIAccessibilityCustomAction(name: "Move down") { [weak self] _ in
                self?.sendArrow(.down); return self != nil
            },
        ]
        #endif
        cursorPad.isExclusiveTouch = true
        let cursorPan = UIPanGestureRecognizer(target: self, action: #selector(scrubCursor(_:)))
        cursorPan.maximumNumberOfTouches = 1
        cursorPad.addGestureRecognizer(cursorPan)
        #if os(iOS)
        cursorPad.frame.size = CGSize(width: 44, height: 32)
        cursorPad.widthAnchor.constraint(equalToConstant: 44).isActive = true
        #else
        cursorPad.frame.size = CGSize(width: 104, height: 32)
        cursorPad.widthAnchor.constraint(equalToConstant: 104).isActive = true
        #endif
        #if os(iOS)
        cursorPad.heightAnchor.constraint(equalToConstant: 44).isActive = true
        #else
        cursorPad.heightAnchor.constraint(equalToConstant: 32).isActive = true
        #endif
        let cursorItem = UIBarButtonItem(customView: cursorPad)

        let keysItem = UIBarButtonItem(
            image: UIImage(systemName: "keyboard.badge.ellipsis"),
            style: .plain,
            target: nil,
            action: nil
        )
        keysItem.menu = makeMenu()
        keysItem.accessibilityLabel = "Terminal Keys"
        keysItem.accessibilityHint = "Shows Escape, Control, navigation, and function keys."

        baseItems = [
            dismissItem,
            .flexibleSpace(),
            cursorItem,
            .flexibleSpace(),
            keysItem,
        ]
        items = baseItems
    }

    required init?(coder: NSCoder) {
        nil
    }

    #if os(iOS)
    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: 60)
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width, height: 60)
    }
    #endif

    deinit {
        cursorDrainTask?.cancel()
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil {
            cancelCursorScrub()
        }
        super.willMove(toWindow: newWindow)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onShownChange(window != nil)
    }

    private func makeMenu() -> UIMenu {
        let escape = action("Escape", image: "escape") { [weak self] in
            self?.send(.escape)
        }
        let tab = action("Tab", image: "arrow.right.to.line.compact") { [weak self] in
            self?.send(.tab)
        }
        let control = action("Control for Next Key", image: "control") { [weak self] in
            self?.armControlModifier()
        }
        let navigation = UIMenu(title: "Navigation", image: UIImage(systemName: "arrow.up.and.down.and.arrow.left.and.right"), children: [
            action("Left", image: "arrow.left") { [weak self] in self?.sendArrow(.left) },
            action("Down", image: "arrow.down") { [weak self] in self?.sendArrow(.down) },
            action("Up", image: "arrow.up") { [weak self] in self?.sendArrow(.up) },
            action("Right", image: "arrow.right") { [weak self] in self?.sendArrow(.right) },
        ])
        let functions = UIMenu(title: "Function Keys", image: UIImage(systemName: "f.square"), children: (1...12).map { number in
            action("F\(number)") { [weak self] in self?.send(.function(number)) }
        })
        #if os(iOS)
        return UIMenu(children: [escape, tab, control, functions])
        #else
        return UIMenu(children: [escape, tab, control, navigation, functions])
        #endif
    }

    private enum Arrow { case left, down, up, right }

    /// A key from a Keys menu outside the accessory: the window's own, where the accessory isn't
    /// shown (`SwiftTermHostModel.press`).
    func press(_ key: SwiftTermAccessoryKey) {
        switch key {
        case .escape: send(.escape)
        case .tab: send(.tab)
        case .controlForNextKey: armControlModifier()
        case .up: sendArrow(.up)
        case .down: sendArrow(.down)
        case .left: sendArrow(.left)
        case .right: sendArrow(.right)
        case .function(let number): send(.function(number))
        }
    }

    @objc private func dismissKeyboard() {
        cancelCursorScrub()
        #if os(iOS)
        if systemKeyboardHeld, let show = terminalView?.hostModel()?.onShowSystemKeyboard {
            show()
            return
        }
        #endif
        onDismissKeyboard()
    }

    @objc private func scrubCursor(_ gesture: UIPanGestureRecognizer) {
        guard let terminalView else { return }
        switch gesture.state {
        case .began:
            cancelCursorScrub()
        case .changed, .ended:
            let translation = gesture.translation(in: gesture.view)
            let terminal = terminalView.getTerminal()
            let cellWidth = Double(terminalView.bounds.width) / Double(max(terminal.cols, 1))
            let cellHeight = Double(terminalView.bounds.height) / Double(max(terminal.rows, 1))
            #if os(iOS)
            let currentDelta = SwiftTermCursorScrubPolicy.freeformDelta(
                horizontalPoints: Double(translation.x), verticalPoints: Double(translation.y),
                cellWidth: cellWidth, cellHeight: cellHeight
            )
            #else
            if lockedCursorAxis == nil {
                lockedCursorAxis = SwiftTermCursorScrubPolicy.dominantAxis(
                    horizontalPoints: Double(translation.x),
                    verticalPoints: Double(translation.y),
                    cellWidth: cellWidth,
                    cellHeight: cellHeight
                )
            }
            guard let lockedCursorAxis else { return }
            let currentDelta = SwiftTermCursorScrubPolicy.quantizedDelta(
                horizontalPoints: Double(translation.x),
                verticalPoints: Double(translation.y),
                cellWidth: cellWidth,
                cellHeight: cellHeight,
                lockedAxis: lockedCursorAxis
            )
            #endif
            let incrementalDelta = SwiftTermCursorScrubPolicy.incrementalDelta(
                current: currentDelta,
                previouslyApplied: appliedCursorDelta
            )
            appliedCursorDelta = SwiftTermCursorScrubPolicy.adding(
                incrementalDelta,
                to: appliedCursorDelta
            )
            sendCursorDelta(incrementalDelta)
            if gesture.state == .ended {
                finishCursorScrub(at: currentDelta)
            }
        case .cancelled, .failed:
            cancelCursorScrub()
        default:
            break
        }
    }

    fileprivate func cancelCursorScrub() {
        cursorDrainTask?.cancel()
        cursorDrainTask = nil
        appliedCursorDelta = .zero
        lockedCursorAxis = nil
    }

    private func finishCursorScrub(at target: SwiftTermCursorScrubDelta) {
        guard appliedCursorDelta != target else {
            appliedCursorDelta = .zero
            lockedCursorAxis = nil
            return
        }

        cursorDrainTask?.cancel()
        cursorDrainTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled, self.appliedCursorDelta != target {
                let incrementalDelta = SwiftTermCursorScrubPolicy.incrementalDelta(
                    current: target,
                    previouslyApplied: self.appliedCursorDelta
                )
                guard incrementalDelta != .zero else { break }
                self.appliedCursorDelta = SwiftTermCursorScrubPolicy.adding(
                    incrementalDelta,
                    to: self.appliedCursorDelta
                )
                self.sendCursorDelta(incrementalDelta)
                try? await Task.sleep(for: .milliseconds(8))
            }
            guard !Task.isCancelled else { return }
            self.appliedCursorDelta = .zero
            self.lockedCursorAxis = nil
            self.cursorDrainTask = nil
        }
    }

    private func armControlModifier() {
        guard let terminalView else { return }
        terminalView.controlModifier = true
        #if os(iOS)
        UIDevice.current.playInputClick()
        #endif
        UIAccessibility.post(
            notification: .announcement,
            argument: "Control is armed for the next key."
        )
    }

    private func sendArrow(_ arrow: Arrow) {
        let applicationCursor = terminalView?.getTerminal().applicationCursor ?? false
        switch arrow {
        case .left: send(.left(applicationCursor: applicationCursor))
        case .down: send(.down(applicationCursor: applicationCursor))
        case .up: send(.up(applicationCursor: applicationCursor))
        case .right: send(.right(applicationCursor: applicationCursor))
        }
    }

    private func sendCursorDelta(_ delta: SwiftTermCursorScrubDelta) {
        let applicationCursor = terminalView?.getTerminal().applicationCursor ?? false
        let keys = SwiftTermCursorScrubPolicy.keys(
            for: delta,
            applicationCursor: applicationCursor
        )
        guard !keys.isEmpty else { return }
        #if os(iOS)
        UIDevice.current.playInputClick()
        #endif
        for key in keys {
            send(key, playsInputClick: false)
        }
    }

    private func send(_ key: SwiftTermSpecialKey, playsInputClick: Bool = true) {
        guard let terminalView,
              let bytes = SwiftTermSpecialKeyPolicy.sequence(for: key) else { return }
        #if os(iOS)
        if playsInputClick {
            UIDevice.current.playInputClick()
        }
        #endif
        terminalView.terminalDelegate?.send(source: terminalView, data: bytes[...])
    }

    private func action(
        _ title: String,
        image: String? = nil,
        handler: @escaping @MainActor () -> Void
    ) -> UIAction {
        UIAction(title: title, image: image.flatMap(UIImage.init(systemName:))) { _ in
            MainActor.assumeIsolated { handler() }
        }
    }
}

#if os(visionOS) || os(iOS)
/// Where a Vision Pro terminal's holds and pinches are also written: the app points it at its
/// diagnostics file at launch (`VNCDiagnostics`), which can be copied off a headset.
@MainActor
public enum TerminalSelectionDiagnostics {
    public static var record: ((String) -> Void)?
}
#endif

@MainActor
private final class ReviewingTerminalView: TerminalView, @preconcurrency UIEditMenuInteractionDelegate {
    var onPasteRequest: ((String, Bool) -> Void)?
    /// The model whose link actions a held link offers (`TerminalLinkLookup`).
    var hostModel: () -> SwiftTermHostModel? = { nil }
    var onWindowAttachmentChanged: (() -> Void)?
    var onLeavingWindow: (() -> Void)?
    /// The keyboard's accessory while it is withheld (`SwiftTermHostModel.setKeyboardAccessoryWithheld`).
    var withheldAccessory: UIView?

    #if os(visionOS)
    /// The rows SwiftTerm reported changed just before it asks for its repaint (`rangeChanged`).
    var changedRows: (start: Int, end: Int)?
    /// What each screen row showed when last repainted, so only rows that really changed are
    /// repainted (`TerminalRowFingerprints`).
    private var fingerprints = TerminalRowFingerprints()
    /// The width and cell height the fingerprints were taken at: at another, every row draws anew.
    private var fingerprintedGeometry = CGSize.zero
    /// A selection changed: its highlight is no row's fingerprint, so its repaint is whole.
    private var repaintsWhole = false

    /// SwiftTerm 1.20 repaints the whole terminal for every update on iOS and visionOS
    /// (`updateDisplay`: `setNeedsDisplay(bounds)`, a "TODO iOS"); the Mac repaints the rows that
    /// changed. On Vision Pro every typed key showed as the screen refreshing (the owner,
    /// 2026-10-29). The rows reported just before are repainted instead (`TerminalRepaintBand`); a
    /// repaint with none reported — a selection, a resize, a theme — or while scrolled back stays
    /// whole. SwiftTerm's main still repaints whole there (`TerminalRenderOwner.prepareFrame`): for
    /// upstream.
    ///
    /// Of the rows named, only those that really changed: SwiftTerm names every row when a
    /// synchronized update ends, and Claude Code sends each frame, a typed letter's too, as one
    /// (`TerminalRowFingerprints`; the owner, 2026-10-29: "Every letter affects the screen"). Where
    /// none changed, nothing is repainted.
    override func setNeedsDisplay(_ rect: CGRect) {
        let rows = changedRows
        changedRows = nil
        guard rect == bounds else { return super.setNeedsDisplay(rect) }
        let terminal = getTerminal()
        let screen = 0...max(0, terminal.rows - 1)
        let fingerprint: (Int) -> Int = { TerminalRowFingerprint.of(terminal.getLine(row: $0), columns: terminal.cols) }
        let geometry = CGSize(width: bounds.width, height: cellSize?.height ?? 0)
        if geometry != fingerprintedGeometry {
            fingerprintedGeometry = geometry
            fingerprints.forget()
        }
        // The live screen shown, not lines scrolled back to: the rows SwiftTerm names count from the
        // live screen's top, and `getLine` and the drawing from the first line shown. They are the same
        // rows only here. SwiftTerm's own reading, not the scroll view's offset, which rests elsewhere
        // when the terminal has fewer rows than the view holds (`TerminalRepaintBand.rect`).
        let atBottom = !canScroll || scrollPosition >= 1
        let wantsWhole = repaintsWhole
        repaintsWhole = false
        guard let rows, !wantsWhole, TerminalRepaintBand.isOn, let cell = cellSize else {
            TerminalRefreshCounts.shared.note(.wholeRepaints)
            if atBottom { fingerprints.record(screen, fingerprint: fingerprint) } else { fingerprints.forget() }
            return super.setNeedsDisplay(rect)
        }
        // Where SwiftTerm draws the screen's first row (`TerminalRepaintBand.rect`).
        let screenTop = CGFloat(terminal.buffer.yDisp) * cell.height
        #if DEBUG
        Self.repaintLog.debug("repaint rows \(rows.start)-\(rows.end) of \(terminal.rows) bounds \(self.bounds.debugDescription, privacy: .public) content \(self.contentSize.height) cell \(cell.height) atBottom \(atBottom) screenTop \(screenTop) cursor at \(screenTop + CGFloat(terminal.getCursorLocation().y) * cell.height)")
        #endif
        guard atBottom else {
            TerminalRefreshCounts.shared.note(.wholeScrolledBack)
            fingerprints.forget()
            return super.setNeedsDisplay(rect)
        }
        // `updateFullScreen` — a theme, reverse colours — names a row past the last: all of it,
        // whatever the cells hold, as their colours' values are not in a fingerprint.
        guard rows.start >= 0, rows.start <= rows.end, rows.end < terminal.rows else {
            TerminalRefreshCounts.shared.note(.wholeAllRows)
            fingerprints.record(screen, fingerprint: fingerprint)
            return super.setNeedsDisplay(rect)
        }
        guard let changed = fingerprints.changed(in: rows.start...rows.end, fingerprint: fingerprint) else {
            TerminalRefreshCounts.shared.note(.unchangedRows)
            return
        }
        guard let band = TerminalRepaintBand.rect(rows: (changed.lowerBound, changed.upperBound), screenRows: terminal.rows,
                                                  cellHeight: cell.height, screenTop: screenTop, bounds: bounds),
              band != bounds else {
            TerminalRefreshCounts.shared.note(.wholeAllRows)
            return super.setNeedsDisplay(rect)
        }
        TerminalRefreshCounts.shared.note(.rowRepaints)
        // The case that hid typing until a resize (2026-11-03), counted for the headset's file.
        if abs(screenTop - bounds.minY) >= cell.height { TerminalRefreshCounts.shared.note(.screenLower) }
        #if DEBUG
        Self.repaintLog.debug("band \(band.debugDescription, privacy: .public)")
        #endif
        super.setNeedsDisplay(band)
    }

    /// Whether the system drew all of the terminal or only part of it, for the headset's file: a band
    /// asked for is drawn alone only where the system keeps what was drawn before. The visionOS
    /// simulator and the headset both drew the whole terminal each time (2026-11-03; on the headset
    /// 288 draws, none in part). With the repaints asked for, it also tells whether a terminal drew
    /// at all — the open question when typing stays unseen until a resize.
    override func draw(_ layer: CALayer, in ctx: CGContext) {
        let clip = ctx.boundingBoxOfClipPath
        TerminalRefreshCounts.shared.note(clip.height < bounds.height - 0.5 ? .drawnInPart : .drawnWhole)
        #if DEBUG
        Self.repaintLog.debug("draw \(clip.debugDescription, privacy: .public) of \(self.bounds.debugDescription, privacy: .public)")
        #endif
        super.draw(layer, in: ctx)
    }

    #if DEBUG
    private static let repaintLog = Logger(subsystem: "com.glasspowertools", category: "TerminalRepaint")
    #endif
    #endif

    /// The accessory, shown or withheld.
    var terminalAccessory: MinimalTerminalAccessoryView? {
        (inputAccessoryView ?? withheldAccessory) as? MinimalTerminalAccessoryView
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil, window != nil { onLeavingWindow?() }
        #if os(visionOS)
        if newWindow !== window { tellKeyboardHolder { $0.terminal($1, gaveUp: $2) } }
        #endif
        super.willMove(toWindow: newWindow)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        installHoldToSelect()
        onWindowAttachmentChanged?()
        watchKeyWindow()
    }

    /// Holding the keyboard, or its window made the key one with it doing so: a tmux session it
    /// shows is sized to it (`SwiftTermHostModel.onTerminalFocused`, 2026-10-22).
    override func becomeFirstResponder() -> Bool {
        #if os(visionOS) || os(iOS)
        // The keyboard that comes up with the keys: none of the system's while a hardware keyboard types.
        applySystemKeyboardChoice()
        #endif
        let became = super.becomeFirstResponder()
        #if os(visionOS)
        note("keyboard taken=\(became)")
        if became { tellKeyboardHolder { $0.terminal($1, took: $2) } }
        #endif
        if became { hostModel()?.onTerminalFocused?() }
        return became
    }

    #if !os(visionOS)
    /// SwiftTerm's drag for a program that asks for the mouse, made just now: a trackpad's or mouse's
    /// only. A finger's swipe up or down turns the program's wheel (`UIKitAlternateScreenScrollWatcher`,
    /// 2026-11-22); sent as the mouse's drag, it selected in Claude Code's full-screen mode and nothing
    /// scrolled. A tap still clicks. (Vision Pro's own, with its hold, is further down.)
    override func mouseModeChanged(source: Terminal) {
        let before = Set((gestureRecognizers ?? []).map(ObjectIdentifier.init))
        super.mouseModeChanged(source: source)
        for case let pan as UIPanGestureRecognizer in gestureRecognizers ?? []
            where !before.contains(ObjectIdentifier(pan)) && pan.delegate == nil {
            pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        }
        // That drag waits for a hold, as scrolling does (`pansWaitForTheHold`).
        pansWaitForTheHold()
        watchRecognizers()
    }
    #endif

    #if os(visionOS)
    /// Where the keyboard goes, beside a hand's pinches: a menu that would not take a pinch while
    /// the terminal worked (the owner, 2026-10-26) is read from the headset's file.
    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        note("keyboard given up=\(resigned)")
        if resigned { tellKeyboardHolder { $0.terminal($1, gaveUp: $2) } }
        return resigned
    }

    /// A key reached this terminal: the keys go here (`TerminalKeyboardHolder`), whatever was missed on the way. When
    /// that wasn't known, the headset's file says so, with whether its window was key: what visionOS did between the
    /// pinch and the key (2026-12-20).
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if let model = hostModel(), !TerminalKeyboardHolder.shared.holds(model) {
            note("key arrived where the keys weren't known to go key=\(window?.isKeyWindow ?? false)")
        }
        tellKeyboardHolder { $0.keyArrived(at: $1, in: $2) }
        super.pressesBegan(presses, with: event)
    }

    /// Tells the app's record of where the keys go about this terminal (its host model) in its window.
    private func tellKeyboardHolder(_ change: (inout TerminalKeyboardFocus, ObjectIdentifier, ObjectIdentifier) -> Void) {
        guard let model = hostModel(), let window else { return }
        let terminal = ObjectIdentifier(model), place = ObjectIdentifier(window)
        TerminalKeyboardHolder.shared.update { change(&$0, terminal, place) }
    }
    #endif

    #if os(visionOS) || os(iOS)
    /// An empty keyboard, given in place of the system's: the view keeps the keys and nothing comes up.
    private lazy var noSystemKeyboard = UIView(frame: .zero)

    /// Gives the system's keyboard or none, as the host model says, and swaps it at once while holding the keys.
    func applySystemKeyboardChoice() {
        let wanted: UIView? = hostModel()?.hidesSystemKeyboard == true ? noSystemKeyboard : nil
        #if os(iOS)
        // The keyboard bar's leading button: Show Keyboard while the system's is held back, else Dismiss.
        terminalAccessory?.systemKeyboardHeld = wanted != nil
        #endif
        guard inputView !== wanted else { return }
        inputView = wanted
        note("system keyboard \(wanted == nil ? "shown" : "hidden") holding=\(isFirstResponder)")
        if isFirstResponder { reloadInputViews() }
    }
    #endif

    private weak var observedWindow: UIWindow?

    private func watchKeyWindow() {
        if let observedWindow {
            NotificationCenter.default.removeObserver(self, name: UIWindow.didBecomeKeyNotification, object: observedWindow)
            #if os(visionOS)
            NotificationCenter.default.removeObserver(self, name: UIWindow.didResignKeyNotification, object: observedWindow)
            #endif
        }
        observedWindow = window
        guard let window else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(windowBecameKey),
                                               name: UIWindow.didBecomeKeyNotification, object: window)
        #if os(visionOS)
        NotificationCenter.default.addObserver(self, selector: #selector(windowResignedKey),
                                               name: UIWindow.didResignKeyNotification, object: window)
        TerminalKeyboardHolder.shared.watchKeyWindows()
        #endif
    }

    @objc private func windowBecameKey() {
        #if os(visionOS)
        note("window became key holding=\(isFirstResponder)")
        // Its window made key with this terminal holding its keys: the record says so, whatever was missed on the way
        // (2026-12-20: the button lit only once a key arrived).
        if isFirstResponder { tellKeyboardHolder { $0.terminal($1, took: $2) } }
        #endif
        guard isFirstResponder else { return }
        hostModel()?.onTerminalFocused?()
    }

    #if os(visionOS)
    /// Whether visionOS resigns a window as key when the person moves to another app's: the headset's file says
    /// (`TerminalKeyboardHolder`).
    @objc private func windowResignedKey() {
        note("window resigned key holding=\(isFirstResponder)")
    }
    #endif

    /// **While there is a selection, the program does not get the mouse** (the owner on the
    /// headset, 2026-10-15: "selecting text is still broken wholly in the terminal in visionOS with
    /// tmux"). With tmux's `mouse on`, SwiftTerm sent a pinch to tmux as a click and left the
    /// selection where it was, so nothing but new text under it ever cleared one; now a pinch
    /// clears it, as it does where no program has the mouse, and a drag can't start tmux's own
    /// selection over it. Cleared, the program has the mouse again. (Output taking a selection away
    /// is `SwiftTermSelectionKeeper`'s, which gives it back while its text is unchanged.)
    override func selectionChanged(source: Terminal) {
        super.selectionChanged(source: source)
        allowMouseReporting = !selection.active
        #if os(visionOS)
        repaintsWhole = true
        #endif
        // Output takes the selection away and `SwiftTermSelectionKeeper` gives it back: only what
        // happens outside that is worth a line.
        if !isFeeding, selection.active != noted {
            noted = selection.active
            note("selection \(selection.active ? "made" : "cleared")")
        }
        #if DEBUG
        // For `GlassTerminalSelectionUITests`, which cannot see the highlight.
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            accessibilityIdentifier = selection.active
                ? "terminal-selection-active-\(selection.getSelectedText().count)" : "terminal-selection-none"
        }
        #endif
    }

    /// Set by the engine while it feeds output in, around `SwiftTermSelectionKeeper`.
    var isFeeding = false
    /// The selection as last written to the diagnostics.
    private var noted = false

    /// A selection that output took away for good (its text changed, or the other screen showed):
    /// its menu goes with it, as its Copy would copy nothing.
    func noteFeedDropped(_ kept: Bool) {
        guard kept, !selection.active else { return }
        noted = false
        selectionMenu.dismissMenu()
        note("selection cleared by output \(state)")
    }

    /// The height of one row, or 0 before the font is measured.
    var rowHeight: CGFloat {
        let rows = getTerminal().rows
        guard rows > 0 else { return 0 }
        return getOptimalFrameSize().height / CGFloat(rows)
    }

    /// One cell at the terminal's font, from its grid's frame over its grid; nil before it is measured.
    var cellSize: CGSize? {
        let terminal = getTerminal()
        guard terminal.cols > 0, terminal.rows > 0 else { return nil }
        let optimal = getOptimalFrameSize().size
        let cell = CGSize(width: optimal.width / CGFloat(terminal.cols), height: optimal.height / CGFloat(terminal.rows))
        return cell.width > 0 && cell.height > 0 ? cell : nil
    }

    #if os(visionOS)
    /// A printed path's file over the terminal (`VisionTerminalPathPreviewer`, 2026-10-22).
    lazy var pathPreviewer = VisionTerminalPathPreviewer(view: self) { [weak self] in self?.hostModel() }

    /// **A pointer resting on a path previews its file** — a trackpad's or a mouse's: the eyes
    /// send an app nothing until they pinch.
    private lazy var pointerHover: UIHoverGestureRecognizer = {
        UIHoverGestureRecognizer(target: self, action: #selector(pointerHovered(_:)))
    }()

    @objc private func pointerHovered(_ gesture: UIHoverGestureRecognizer) {
        switch gesture.state {
        case .began, .changed:
            let point = gesture.location(in: self)
            let path: String? = bufferCell(at: point).flatMap { cell in
                guard case .path(let path)? = TerminalLinkLookup.target(at: cell, in: getTerminal()) else { return nil }
                return path
            }
            pathPreviewer.pointer(at: point, over: path)
        default:
            pathPreviewer.pointerLeft()
        }
    }

    /// Space with the pointer resting on a path, under Mouseover + Space: the preview, not a space.
    /// A key command offered only then (`keyCommands`): SwiftTerm's own presses can't be overridden.
    @objc fileprivate func previewSpacePressed() {
        _ = pathPreviewer.spacePressed()
    }
    #endif

    /// Where the held link's menu stands, for its Quick Look.
    private var heldLinkPoint: CGPoint = .zero

    /// **Pinch and hold, then drag, selects** — the way visionOS selects text (the owner on the
    /// headset, 2026-10-13: "the pinch drag select method doesn't work … I can triple click and get
    /// a whole line but I can't adjust it after"). SwiftTerm's long press only opened a menu, a
    /// pinch-drag scrolls, and a drag after a triple tap went to the scrolling too. Held, the
    /// selection starts at the character looked at — or, held on either end of the selection there
    /// is, moves that end; dragging while held extends it; letting go offers Copy. A plain
    /// pinch-drag still scrolls, and a double or triple tap still selects a word or a line.
    ///
    /// **A hand is not still** (the owner, 2026-10-15: "I have to triple pinch or click with the
    /// trackpad to get it to select at all"). With UIKit's 10 points of allowed movement, a hold
    /// whose hand drifted became a scroll; the scrolling waits for the hold to fail — a drag that
    /// moves at once still scrolls. Still no hold on his headset that evening ("text selection in
    /// vision pro is still not working"; not one in the log): it allows 60 points and counts at
    /// 0.4 s now, and the log says how long and how far each gesture went before it began.
    ///
    /// **As Apple's text does** (Apple Vision Pro User Guide: pinch and hold text and "the word you
    /// tap is highlighted"; pinch and drag either end of a selection to change it): a hold selects
    /// the word it lands on, and dragging while held grows the selection by words.
    ///
    /// **Touch and hold, on an iPhone or iPad, the same** (the owner, 2026-11-29: "Touch to copy is
    /// super finicky on iOS... Sometimes when they do it shows paste, not copy!"). There it was
    /// still SwiftTerm's: 0.7 s, and then a menu of Select, Select All and Paste with nothing
    /// selected, so no Copy; and a double tap went to a program that has the mouse (tmux, Claude
    /// Code full screen) as two clicks. A finger is steadier than a hand in the air: UIKit's half
    /// second and 10 points, so a swipe still scrolls at once. The keyboard stays as it was
    /// (`holdToSelectChanged`).
    private lazy var holdToSelect: UILongPressGestureRecognizer = {
        let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(holdToSelectChanged(_:)))
        #if os(visionOS)
        recognizer.minimumPressDuration = 0.4
        recognizer.allowableMovement = 60
        #endif
        return recognizer
    }()

    /// **An end of the selection, pinched and dragged, moves** — at once, with no hold first, as
    /// the ends of a selection in Apple's text do. A drag that starts anywhere else scrolls.
    private lazy var endDrag: UIPanGestureRecognizer = {
        let recognizer = UIPanGestureRecognizer(target: self, action: #selector(endDragged(_:)))
        // A trackpad's drag is `pointerDrag`'s, from an end or not.
        recognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue),
                                        NSNumber(value: UITouch.TouchType.indirect.rawValue),
                                        NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        return recognizer
    }()

    #if os(visionOS)
    /// **A trackpad selects as a Mac's does** (the owner, 2026-10-16: "The mouse interactions
    /// (trackpad) should work the same way"): a click and drag selects; scrolling is the trackpad's
    /// two-finger scroll, which arrives as scroll events, not touches. Only the pointer's touches
    /// (`indirectPointer`; a pinch is a `direct` touch on the headset — the log's `type=0`).
    private lazy var pointerDrag: UIPanGestureRecognizer = {
        let recognizer = UIPanGestureRecognizer(target: self, action: #selector(pointerDragged(_:)))
        recognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        return recognizer
    }()

    /// A secondary click: the menu for what is under the pointer — a link's actions, or Copy.
    private lazy var secondaryClick: UITapGestureRecognizer = {
        let recognizer = UITapGestureRecognizer(target: self, action: #selector(secondaryClicked(_:)))
        recognizer.buttonMaskRequired = .secondary
        recognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        return recognizer
    }()
    #endif

    /// Where and when the last touch went down, and its kind: each gesture's line in the log says
    /// how long and how far it had gone when it began.
    private var touchDown: (time: TimeInterval, point: CGPoint, type: Int)?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first {
            touchDown = (touch.timestamp, touch.location(in: self), touch.type.rawValue)
        }
        super.touchesBegan(touches, with: event)
    }

    /// "after=0.32s moved=12pt type=0" for a gesture now at `point`.
    private func sinceTouchDown(_ point: CGPoint) -> String {
        guard let touchDown else { return "after=- moved=- type=-" }
        let after = ProcessInfo.processInfo.systemUptime - touchDown.time
        let moved = hypot(point.x - touchDown.point.x, point.y - touchDown.point.y)
        return String(format: "after=%.2fs moved=%.0fpt type=%d", after, moved, touchDown.type)
    }

    /// A double pinch (on an iPhone or iPad, a double tap) selects the word, a triple the line, and
    /// Copy is offered — always here, on the terminal's own selection. SwiftTerm's sent both to a
    /// program that had the mouse (tmux with `mouse on`, whose double-click copies into tmux's own
    /// buffer and clears at once, so nothing seemed to happen), and its Copy menu
    /// (`UIMenuController`) never shows on visionOS. A single pinch or tap is still the program's
    /// when it has the mouse.
    private lazy var doublePinch: UITapGestureRecognizer = {
        let recognizer = UITapGestureRecognizer(target: self, action: #selector(doublePinched(_:)))
        recognizer.numberOfTapsRequired = 2
        return recognizer
    }()

    private lazy var triplePinch: UITapGestureRecognizer = {
        let recognizer = UITapGestureRecognizer(target: self, action: #selector(triplePinched(_:)))
        recognizer.numberOfTapsRequired = 3
        return recognizer
    }()

    /// The Copy menu, and a held link's actions: `UIMenuController`, which SwiftTerm uses, is
    /// deprecated on visionOS since 1.0 and on iOS since 16.
    private lazy var selectionMenu = UIEditMenuInteraction(delegate: self)

    /// Where the hold began, and the link there, if any: a hold that lets go without moving on a
    /// link offers its actions rather than a one-character selection.
    private var holdBegan: Position?
    private var heldLink: TerminalLinkTarget?

    private func installHoldToSelect() {
        guard holdToSelect.view == nil else { return }
        addInteraction(selectionMenu)
        // SwiftTerm's own long press (`setupGestures`, 0.7 s) shows a menu and would answer the
        // same hold; its double and triple taps are ours now. Its single tap is left, waiting for
        // ours to fail as it waited for its own. On an iPad a trackpad's double click selects here
        // too, as on the headset, rather than going to a program that has the mouse.
        for recognizer in gestureRecognizers ?? [] {
            if recognizer is UILongPressGestureRecognizer {
                recognizer.isEnabled = false
            } else if let tap = recognizer as? UITapGestureRecognizer, tap.numberOfTapsRequired > 1 {
                tap.isEnabled = false
            }
        }
        addGestureRecognizer(holdToSelect)
        addGestureRecognizer(doublePinch)
        addGestureRecognizer(triplePinch)
        addGestureRecognizer(endDrag)
        #if os(visionOS)
        addGestureRecognizer(pointerHover)
        addGestureRecognizer(pointerDrag)
        addGestureRecognizer(secondaryClick)
        #endif
        doublePinch.require(toFail: triplePinch)
        for recognizer in gestureRecognizers ?? [] {
            if let tap = recognizer as? UITapGestureRecognizer, tap.numberOfTapsRequired == 1, tap.isEnabled {
                tap.require(toFail: doublePinch)
                #if os(iOS) || os(visionOS)
                // SwiftTerm's own tap, heard here too: while the system keyboard is held back it may ask for it
                // (`onTapWhileHoldingKeys`).
                tap.addTarget(self, action: #selector(tappedWhileHoldingBack(_:)))
                #endif
            }
        }
        pansWaitForTheHold()
        watchRecognizers()
    }

    #if os(iOS) || os(visionOS)
    /// A tap on the terminal while the system keyboard is held back: after a hardware keyboard went, in Automatic, it
    /// asks for it, as a tap does with no keyboard ever connected (`GlassSystemKeyboard.tappedTerminal`).
    @objc private func tappedWhileHoldingBack(_ tap: UITapGestureRecognizer) {
        guard tap.state == .ended, let model = hostModel(), model.hidesSystemKeyboard else { return }
        model.onTapWhileHoldingKeys?()
    }
    #endif

    /// Scrolling — the view's own pan, and tmux's on the alternate screen — waits for the hold, and
    /// so does any pan made later, when a program asks for the mouse (`mouseModeChanged`): left
    /// out, a hold whose hand drifted became a drag in tmux, which selected in its own copy mode
    /// and cleared on letting go. Asking again of a pan already waiting changes nothing.
    private func pansWaitForTheHold() {
        guard holdToSelect.view != nil else { return }
        for case let pan as UIPanGestureRecognizer in gestureRecognizers ?? [] where pan !== endDrag {
            #if os(visionOS)
            guard pan !== pointerDrag else { continue }
            #endif
            pan.require(toFail: holdToSelect)
            // A drag from an end of the selection moves that end rather than scrolling.
            pan.require(toFail: endDrag)
            #if os(visionOS)
            // A trackpad's click and drag selects; its two-finger scroll still scrolls, as scroll
            // events these pans take whatever their touches.
            pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue),
                                     NSNumber(value: UITouch.TouchType.indirect.rawValue),
                                     NSNumber(value: UITouch.TouchType.pencil.rawValue)]
            #endif
        }
    }

    /// The end drag only from an end of the selection there is; everything else, as before.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === endDrag {
            guard selection.active, let start = dragStartCell(endDrag) else { return false }
            let near = Self.isNear(start, selection.end) || Self.isNear(start, selection.start)
            if !near {
                note("end drag refused row=\(start.row) col=\(start.col) selection=\(selection.start.row),\(selection.start.col)-\(selection.end.row),\(selection.end.col)")
            }
            return near
        }
        #if os(visionOS)
        if gestureRecognizer === pointerDrag { return true }
        // SwiftTerm's own pinch only (UIKit asks here of the views around it too).
        if let tap = gestureRecognizer as? UITapGestureRecognizer, tap.view === self, tap.numberOfTapsRequired == 1,
           pinchTakesTheKeys() {
            return false
        }
        #else
        // With the keyboard down, SwiftTerm's tap brings it up and leaves the selection standing
        // (`iOSTerminalView.singleTap`): the tap clears it instead, as it does with the keyboard up.
        // SwiftTerm's own tap only: UIKit asks here of taps on the views around it too, and a first
        // run cleared the selection on one of those, so SwiftTerm's, half a second later, found
        // none and brought the keyboard up (the simulator's log, 2026-11-29).
        if selection.active, !isFirstResponder, let tap = gestureRecognizer as? UITapGestureRecognizer,
           tap.view === self, tap.numberOfTapsRequired == 1 {
            selection.selectNone()
            selectionMenu.dismissMenu()
            note("tap cleared the selection \(state)")
            return false
        }
        #endif
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    #if os(visionOS)
    /// Whether this pinch only takes the keys (`TerminalPinchForKeys`).
    private var pinchForKeys = TerminalPinchForKeys()

    /// **A pinch on a terminal the keys don't go to takes them, clears a selection, and is nothing more** (`TerminalPinchForKeys`; the
    /// owner, 2026-12-20, on the headset: the green Keys button "doesn't actually light up until I type in a window").
    /// Each Vision Pro window keeps its own first responder, and visionOS moves the application key window, which the
    /// keys follow, only when a window asks to become key (UIKit's KeyWindow log, the visionOS 27.2 simulator: each
    /// window became key once, as it opened, and no pinch moved it). SwiftTerm's tap asks a terminal to become first
    /// responder only when it isn't one, so a pinch on a terminal used before asked for nothing. Now the pinch says
    /// this terminal holds its window's keys, whatever was missed, and asks for the window to be made key.
    private func pinchTakesTheKeys() -> Bool {
        guard let model = hostModel() else { return false }
        let holds = TerminalKeyboardHolder.shared.holds(model)
        guard pinchForKeys.pinch(holdsTheKeys: holds) else {
            if !holds { note("pinch asked for the keys last time and they didn't come: an ordinary pinch") }
            return false
        }
        note("pinch takes the keys holding=\(isFirstResponder) key=\(window?.isKeyWindow ?? false) selection=\(selection.active)")
        // A pinch clears a selection, as every pinch does.
        if selection.active {
            selection.selectNone()
            selectionMenu.dismissMenu()
        }
        if isFirstResponder {
            tellKeyboardHolder { $0.terminal($1, took: $2) }
        } else {
            _ = becomeFirstResponder()
        }
        window?.makeKey()
        return true
    }
    #endif

    /// The cell a drag started on: where it is now, less how far it has gone.
    private func dragStartCell(_ pan: UIPanGestureRecognizer) -> Position? {
        let location = pan.location(in: self), translation = pan.translation(in: self)
        return bufferCell(at: CGPoint(x: location.x - translation.x, y: location.y - translation.y))
    }

    /// Takes the end of the selection nearer `cell` as the one that moves.
    private func grabEnd(near cell: Position) {
        selection.selectionMode = .character
        if Self.isNear(cell, selection.end) {
            selection.pivot = selection.start
        } else {
            selection.pivot = selection.end
        }
    }

    @objc private func endDragged(_ pan: UIPanGestureRecognizer) {
        guard let cell = bufferCell(at: pan.location(in: self)) else { return }
        switch pan.state {
        case .began:
            note("end drag began row=\(cell.row) col=\(cell.col) \(sinceTouchDown(pan.location(in: self))) \(state)")
            selectionMenu.dismissMenu()
            if let start = dragStartCell(pan) { grabEnd(near: start) }
            selection.pivotExtend(bufferPosition: cell)
        case .changed:
            selection.pivotExtend(bufferPosition: cell)
        case .ended:
            selection.pivotExtend(bufferPosition: cell)
            note("end drag ended row=\(cell.row) col=\(cell.col) \(state)")
            showCopyMenu()
        default:
            break
        }
    }

    #if os(visionOS)
    @objc private func pointerDragged(_ pan: UIPanGestureRecognizer) {
        guard let cell = bufferCell(at: pan.location(in: self)) else { return }
        switch pan.state {
        case .began:
            _ = becomeFirstResponder()
            selectionMenu.dismissMenu()
            let start = dragStartCell(pan) ?? cell
            if selection.active, Self.isNear(start, selection.end) || Self.isNear(start, selection.start) {
                grabEnd(near: start)
            } else {
                selection.selectionMode = .character
                selection.setSelection(start: start, end: start)
                selection.pivot = start
            }
            selection.pivotExtend(bufferPosition: cell)
            note("pointer drag began row=\(cell.row) col=\(cell.col) \(state)")
        case .changed, .ended:
            selection.pivotExtend(bufferPosition: cell)
        default:
            break
        }
    }

    @objc private func secondaryClicked(_ click: UITapGestureRecognizer) {
        guard click.state == .ended, let cell = bufferCell(at: click.location(in: self)) else { return }
        _ = becomeFirstResponder()
        note("secondary click row=\(cell.row) col=\(cell.col) \(state)")
        if let link = TerminalLinkLookup.target(at: cell, in: getTerminal()) {
            heldLink = link
            presentMenu(at: cell)
        } else if selection.active {
            showCopyMenu()
        } else {
            heldLink = nil
            presentMenu(at: cell)
        }
    }

    override func mouseModeChanged(source: Terminal) {
        let before = Set((gestureRecognizers ?? []).map(ObjectIdentifier.init))
        super.mouseModeChanged(source: source)
        // SwiftTerm's drag for a program that asks for the mouse, made just now: off. On Vision Pro
        // a pinch-and-drag scrolls (`UIKitAlternateScreenScrollWatcher`); sent as a drag, tmux
        // selected in its own copy mode with it (yellow) and nothing scrolled. A pinch still clicks.
        for case let pan as UIPanGestureRecognizer in gestureRecognizers ?? []
            where !before.contains(ObjectIdentifier(pan)) && pan.delegate == nil {
            pan.isEnabled = false
        }
        pansWaitForTheHold()
        watchRecognizers()
        note("mouse mode \(source.mouseMode)")
    }
    #endif

    @objc private func doublePinched(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended, let cell = bufferCell(at: gesture.location(in: self)) else { return }
        takeTheKeysForTheHeadset()
        selection.selectWordOrExpression(at: cell, in: getTerminal().buffer)
        selection.selectionMode = .character
        note("double \(Self.press) row=\(cell.row) col=\(cell.col) \(state)")
        showCopyMenuUnlessBlank()
    }

    @objc private func triplePinched(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended, let cell = bufferCell(at: gesture.location(in: self)) else { return }
        takeTheKeysForTheHeadset()
        selection.select(row: cell.row)
        note("triple \(Self.press) row=\(cell.row) col=\(cell.col) \(state)")
        showCopyMenuUnlessBlank()
    }

    /// Whether the selection holds no text: blank cells, or only spaces.
    private var selectsNothing: Bool {
        !selection.active || selection.getSelectedText().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// A double or triple tap where there is no text selects nothing: no blank highlight, and no
    /// Copy of nothing.
    private func showCopyMenuUnlessBlank() {
        guard !selectsNothing else {
            selection.selectNone()
            return
        }
        showCopyMenu()
    }

    /// A pinch, or on an iPhone or iPad a tap, in the log's lines.
    #if os(visionOS)
    private static let press = "pinch"
    #else
    private static let press = "tap"
    #endif

    /// Selecting takes the keys on Vision Pro, as it always has. On an iPhone or iPad the keyboard
    /// stays as it was: brought up, it shrinks the terminal, the program redraws at the new size,
    /// and the selection went with the text it was over before Copy could be tapped.
    private func takeTheKeysForTheHeadset() {
        #if os(visionOS)
        _ = becomeFirstResponder()
        #endif
    }

    /// **What a hand did, kept where it can be read** (the owner, 2026-10-15: "selecting text is
    /// still broken wholly in the terminal in visionOS with tmux", after the simulator's runner
    /// passed every selection test). Into the system log and the app's diagnostics file
    /// (`TerminalSelectionDiagnostics`), which `devicectl` can copy off a headset when its system log
    /// can't be collected. Places and states only, never the text.
    private func note(_ message: String) {
        os.Logger(subsystem: "sh.glas", category: "terminal-selection").notice("\(message, privacy: .public)")
        #if os(visionOS)
        TerminalSelectionDiagnostics.record?(message)
        #endif
    }

    /// The terminal's state beside each line: the screen, whether a program has the mouse, the
    /// selection, the top row shown and how many rows there are (for "it jumps", 2026-11-08), and the
    /// keyboard it would bring up: the system's, or none (`applySystemKeyboardChoice`).
    private var state: String {
        let terminal = getTerminal()
        let rowHeight = getOptimalFrameSize().height / CGFloat(max(1, terminal.rows))
        let lines = rowHeight > 0 ? Int((contentSize.height / rowHeight).rounded()) : 0
        let keyboard = inputView == nil ? "system" : "none"
        return "alt=\(terminal.isCurrentBufferAlternate) mouse=\(terminal.mouseMode) selection=\(selection.active) first=\(isFirstResponder) top=\(terminal.buffer.yDisp) of=\(lines) keyboard=\(keyboard)"
    }

    /// Every other recognizer on the terminal — SwiftTerm's tap, the scroll view's pan, the drag sent
    /// to a program with the mouse, the scroll handed to tmux — as it starts and ends, so a hold that
    /// became something else says what it became.
    private let watched = NSHashTable<UIGestureRecognizer>.weakObjects()

    private func watchRecognizers() {
        var ours: [UIGestureRecognizer] = [holdToSelect, doublePinch, triplePinch, endDrag]
        #if os(visionOS)
        ours += [pointerDrag, secondaryClick]
        #endif
        for recognizer in gestureRecognizers ?? [] where !watched.contains(recognizer)
            && !ours.contains(where: { $0 === recognizer }) && !(recognizer is UIHoverGestureRecognizer) {
            watched.add(recognizer)
            recognizer.addTarget(self, action: #selector(watchedRecognizerChanged(_:)))
        }
    }

    @objc private func watchedRecognizerChanged(_ recognizer: UIGestureRecognizer) {
        guard recognizer.state != .changed else { return }
        // A pan with no delegate is SwiftTerm's: the drag sent to a program with the mouse.
        let kind = if let tap = recognizer as? UITapGestureRecognizer {
            "tap\(tap.numberOfTapsRequired)"
        } else if recognizer === panGestureRecognizer {
            "scroll"
        } else if recognizer is UIPanGestureRecognizer {
            "pan(\(recognizer.delegate.map { String(describing: type(of: $0)) } ?? "-"))"
        } else {
            String(describing: type(of: recognizer))
        }
        let cell = bufferCell(at: recognizer.location(in: self)).map { "\($0.row),\($0.col)" } ?? "-"
        let since = recognizer.state == .began ? " " + sinceTouchDown(recognizer.location(in: self)) : ""
        note("\(kind) \(Self.name(of: recognizer.state)) at=\(cell)\(since) \(state)")
    }

    #if os(visionOS)
    /// Where a flick's coast left the view, at the first move after it (2026-11-08: "it jumps"): the
    /// scroll's `ended` is the hand letting go, and the coast goes on after it.
    private var coasting = false

    override var contentOffset: CGPoint {
        didSet {
            if isDecelerating {
                coasting = true
            } else if coasting {
                coasting = false
                note("coast ended \(state)")
            }
            accessibleRowsFollowScroll()
        }
    }
    #endif

    #if os(iOS)
    /// Scrolled, by the person or by output: under iOS's keyboard the slide holds while the history is scrolled back
    /// and follows the cursor again once it is back at the live bottom (`TerminalHardwareKeyContainerView`).
    override var contentOffset: CGPoint {
        didSet {
            (superview?.superview as? TerminalHardwareKeyContainerView)?.followCursorUnderKeyboard()
            accessibleRowsFollowScroll()
        }
    }
    #endif

    /// The top row the accessibility value was last read from.
    private var accessibleTop: Int?

    /// A finger's scroll moves the rows shown without SwiftTerm telling its delegate (`setViewYDisp`), so what
    /// VoiceOver reads stayed the rows from before it until the next output (a terminal on an iPhone Duo's second
    /// page, 2026-12-04). Read again once the top row changes; output's own scrolling is refreshed when the chunk is
    /// read (`scrolled(source:position:)`).
    private func accessibleRowsFollowScroll() {
        // Not from inside `init`: UIScrollView sets the offset there, before SwiftTerm has made its terminal, which
        // `getTerminal()` traps on. In a window, the setup is done.
        guard window != nil, let renderer = hostModel()?.retainedRenderer(), !renderer.isFeedingOutput else { return }
        let top = getTerminal().buffer.yDisp
        guard top != accessibleTop else { return }
        accessibleTop = top
        renderer.refreshAccessibilityViewport()
    }

    private static func name(of state: UIGestureRecognizer.State) -> String {
        switch state {
        case .began: "began"
        case .ended: "ended"
        case .cancelled: "cancelled"
        case .failed: "failed"
        case .changed: "changed"
        case .possible: "possible"
        @unknown default: "other"
        }
    }

    /// The buffer cell under `point` (the view scrolls over the whole buffer, so rows count from
    /// its first line, as SwiftTerm's own hit test does), or nil before the font is measured.
    private func bufferCell(at point: CGPoint) -> Position? {
        let terminal = getTerminal()
        guard terminal.cols > 0, terminal.rows > 0 else { return nil }
        let size = getOptimalFrameSize()
        let width = size.width / CGFloat(terminal.cols), height = size.height / CGFloat(terminal.rows)
        guard width > 0, height > 0, width.isFinite, height.isFinite else { return nil }
        let column = min(max(0, Int(point.x / width)), terminal.cols - 1)
        let row = max(0, Int(point.y / height))
        return Position(col: column, row: row)
    }

    @objc private func holdToSelectChanged(_ gesture: UILongPressGestureRecognizer) {
        guard let cell = bufferCell(at: gesture.location(in: self)) else { return }
        switch gesture.state {
        case .began:
            note("hold began row=\(cell.row) col=\(cell.col) \(sinceTouchDown(gesture.location(in: self))) \(state)")
            takeTheKeysForTheHeadset()
            selectionMenu.dismissMenu()
            heldLink = nil
            holdBegan = cell
            if selection.active, Self.isNear(cell, selection.end) || Self.isNear(cell, selection.start) {
                // Held on an end of the selection there is: that end moves, by characters.
                grabEnd(near: cell)
                selection.pivotExtend(bufferPosition: cell)
            } else {
                // The word held, as Apple's text does; dragging on grows it by words.
                selection.selectWordOrExpression(at: cell, in: getTerminal().buffer)
            }
        case .changed:
            extendHeld(to: cell)
        case .ended:
            extendHeld(to: cell)
            let link = TerminalLinkLookup.target(at: cell, in: getTerminal())
            // Where the hold landed and what was there, never the text: for the next "it doesn't select".
            note("hold ended row=\(cell.row) col=\(cell.col) began=\(holdBegan.map { "\($0.row),\($0.col)" } ?? "-") link=\(link != nil) yDisp=\(getTerminal().buffer.yDisp) rows=\(getTerminal().rows) y=\(gesture.location(in: self).y) offset=\(contentOffset.y) \(state)")
            // Held on a link without moving: its actions, as the Mac's right-click offers them.
            if let began = holdBegan, began.col == cell.col, began.row == cell.row, let link {
                selection.selectNone()
                heldLink = link
                presentMenu(at: cell)
            } else if selectsNothing {
                // Held where there is no text: nothing to copy, so Paste, as Apple's text offers on
                // empty space. It selected the blank cells and offered a Copy of nothing, which would
                // have emptied the clipboard (the iPad simulator, 2026-11-29).
                selection.selectNone()
                presentMenu(at: cell)
            } else {
                showCopyMenu()
            }
            holdBegan = nil
        default:
            note("hold \(Self.name(of: gesture.state)) row=\(cell.row) col=\(cell.col) \(state)")
            holdBegan = nil
        }
    }

    /// A held selection follows the hand: by words from the word held, else by characters.
    private func extendHeld(to cell: Position) {
        if selection.selectionMode == .word {
            selection.dragExtend(bufferPosition: cell)
        } else {
            selection.pivotExtend(bufferPosition: cell)
        }
    }

    /// The menu at a cell, for a held link.
    private func presentMenu(at cell: Position) {
        let terminal = getTerminal()
        guard terminal.cols > 0, terminal.rows > 0 else { return }
        let size = getOptimalFrameSize()
        let width = size.width / CGFloat(terminal.cols), height = size.height / CGFloat(terminal.rows)
        heldLinkPoint = CGPoint(x: (CGFloat(cell.col) + 0.5) * width, y: CGFloat(cell.row) * height)
        selectionMenu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: heldLinkPoint))
    }

    /// Within reach of a selection's end for a hold aimed by the eyes: SwiftTerm's own drag asks
    /// for 3 columns and 2 rows.
    private static func isNear(_ cell: Position, _ end: Position) -> Bool {
        abs(cell.col - end.col) < 3 && abs(cell.row - end.row) < 2
    }

    private func showCopyMenu() {
        heldLink = nil
        let terminal = getTerminal()
        guard selection.active, terminal.cols > 0, terminal.rows > 0 else { return }
        let size = getOptimalFrameSize()
        let width = size.width / CGFloat(terminal.cols), height = size.height / CGFloat(terminal.rows)
        let start = selection.start, end = selection.end
        let region = CGRect(x: start.row == end.row ? CGFloat(start.col) * width : 0,
                            y: CGFloat(start.row) * height,
                            width: start.row == end.row ? CGFloat(end.col - start.col + 1) * width : bounds.width,
                            height: CGFloat(end.row - start.row + 1) * height)
        selectionMenu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil,
                                                                    sourcePoint: CGPoint(x: region.midX, y: region.minY)))
    }

    /// A picture or file copied goes up to the machine, as one dropped does, and its path is typed
    /// (the owner, 2026-10-25, on Vision Pro: "I tried to paste an image but it didn't paste"). This
    /// read text alone, so an image pasted did nothing at all.
    @objc override func paste(_ sender: Any?) {
        let pasteFiles = hostModel()?.pasteFiles
        os.Logger(subsystem: "sh.glas", category: "terminal-paste").notice(
            "event=paste files-taken-here=\(pasteFiles != nil, privacy: .public)")
        if pasteFiles?() == true { return }
        guard let text = UIPasteboard.general.string, !text.isEmpty else { return }
        onPasteRequest?(text, getTerminal().bracketedPasteMode)
    }

    /// Fills a held link's menu with its actions, as the Mac's right-click does; else the system's
    /// own (Copy, for a selection).
    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                             suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let heldLink else {
            // With nothing selected SwiftTerm also offers Select, which selects where its own long
            // press last opened its menu: nowhere, as the hold is ours.
            if selection.active { return UIMenu(children: suggestedActions) }
            return UIMenu(children: Self.removing(#selector(UIResponderStandardEditActions.select(_:)), from: suggestedActions))
        }
        var elements = TerminalLinkLookup.menuElements(for: heldLink, model: hostModel())
        #if os(visionOS)
        // Quick Look first on a path, as on the Mac (2026-10-22): the file, over the terminal.
        if case .path = heldLink {
            let model = hostModel()
            os.Logger(subsystem: "sh.glas", category: "path-preview").notice(
                "event=menu model=\(model != nil, privacy: .public) file=\(model?.previewFile != nil, privacy: .public) content=\(model?.previewContent != nil, privacy: .public)")
        }
        if case .path(let path) = heldLink, pathPreviewer.canPreview {
            let point = heldLinkPoint
            elements.insert(UIAction(title: "Quick Look", image: UIImage(systemName: "eye")) { [weak self] _ in
                Task { await self?.pathPreviewer.show(path: path, at: point, explicit: true) }
            }, at: 0)
        }
        #endif
        return UIMenu(children: elements)
    }

    /// `elements` without the command for `action`, in whatever group the system put it.
    private static func removing(_ action: Selector, from elements: [UIMenuElement]) -> [UIMenuElement] {
        elements.compactMap { element in
            if let command = element as? UICommand, command.action == action { return nil }
            if let menu = element as? UIMenu { return menu.replacingChildren(removing(action, from: menu.children)) }
            return element
        }
    }

    override var keyCommands: [UIKeyCommand]? {
        var commands = super.keyCommands ?? []
        commands.append(correctedFunctionKeyCommand(input: UIKeyCommand.f10))
        commands.append(correctedFunctionKeyCommand(input: UIKeyCommand.f12))
        // Not while text is being composed, nor under the Kitty keyboard protocol: SwiftTerm's own
        // handling of the press is the right one then.
        if markedTextRange == nil, getTerminal().keyboardEnhancementFlags.isEmpty {
            commands += Self.arrowCommands
            commands.append(Self.deleteCommand)
        }
        #if os(visionOS)
        if pathPreviewer.mode == .mouseoverAndSpace, pathPreviewer.pointerPath != nil {
            let space = UIKeyCommand(input: " ", modifierFlags: [], action: #selector(previewSpacePressed))
            space.wantsPriorityOverSystemBehavior = true
            commands.append(space)
        }
        #endif
        return commands
    }

    /// **Delete, held, repeats** (the owner on visionOS with a hardware keyboard, 2026-10-13: held
    /// delete deleted one character). SwiftTerm repeats the keys it takes in `pressesBegan` on a
    /// timer of its own, but delete is not one of them: it reaches `deleteBackward` through the
    /// text system, and on the headset nothing repeated it. As a key command with priority that
    /// may repeat, the system repeats it; the action is SwiftTerm's own `deleteBackward`, so the
    /// byte it sends and its text bookkeeping stay SwiftTerm's.
    private static let deleteCommand: UIKeyCommand = {
        let command = UIKeyCommand(input: UIKeyCommand.inputDelete, modifierFlags: [], action: #selector(deleteHeld(_:)))
        command.wantsPriorityOverSystemBehavior = true
        command.repeatBehavior = .repeatable
        return command
    }()

    @objc private func deleteHeld(_ command: UIKeyCommand) {
        deleteBackward()
    }

    /// **The arrow keys ahead of the system** (the owner on visionOS 27.2, 2026-10-11: no arrow
    /// worked in a terminal or a desktop, while Mac Virtual Display took them). A press reaches
    /// `pressesBegan` only after the system has passed on it, and visionOS uses arrows for its own
    /// navigation; a key command with priority is offered the press first, as F10 and F12 are. The
    /// bytes are SwiftTerm's own for each arrow (`iOSTerminalView.pressesBegan`); with marked text or
    /// the Kitty keyboard protocol the press goes to SwiftTerm as before.
    private static let arrowCommands: [UIKeyCommand] = {
        let inputs = [UIKeyCommand.inputUpArrow, UIKeyCommand.inputDownArrow, UIKeyCommand.inputLeftArrow, UIKeyCommand.inputRightArrow]
        let modifiers: [UIKeyModifierFlags] = [[], .shift, .alternate, .control]
        return inputs.flatMap { input in
            modifiers.map { flags in
                let command = UIKeyCommand(input: input, modifierFlags: flags, action: #selector(sendArrow(_:)))
                command.wantsPriorityOverSystemBehavior = true
                // Held, an arrow repeats, as SwiftTerm's own handling of it did (2026-10-13).
                command.repeatBehavior = .repeatable
                return command
            }
        }
    }()

    @objc private func sendArrow(_ command: UIKeyCommand) {
        guard let input = command.input,
              let bytes = SwiftTermArrowKeys.bytes(input: input, modifiers: command.modifierFlags,
                                                   applicationCursor: getTerminal().applicationCursor) else { return }
        send(bytes)
    }

    private func correctedFunctionKeyCommand(input: String) -> UIKeyCommand {
        let command = UIKeyCommand(
            input: input,
            modifierFlags: [],
            action: #selector(sendCorrectedFunctionKey(_:))
        )
        command.wantsPriorityOverSystemBehavior = true
        return command
    }

    @objc private func sendCorrectedFunctionKey(_ command: UIKeyCommand) {
        let keyCode: UIKeyboardHIDUsage
        switch command.input {
        case UIKeyCommand.f10: keyCode = .keyboardF10
        case UIKeyCommand.f12: keyCode = .keyboardF12
        default: return
        }
        _ = sendLegacyFunctionKeyIfEligible(keyCode)
    }

    /// Sends only legacy function keys SwiftTerm does not encode
    /// correctly. Marked text belongs to UIKit's input method, while Kitty
    /// keyboard mode remains wholly owned by SwiftTerm.
    fileprivate func sendLegacyFunctionKeyIfEligible(_ keyCode: UIKeyboardHIDUsage) -> Bool {
        guard markedTextRange == nil,
              getTerminal().keyboardEnhancementFlags.isEmpty,
              let bytes = SwiftTermHardwareKeyPolicy.legacyFunctionKeySequence(for: keyCode)
        else { return false }
        terminalDelegate?.send(source: self, data: bytes[...])
        return true
    }
}

/// SwiftTerm's iOS `pressesBegan` override is public but not open, so a
/// subclass cannot repair its legacy F13-F24 handling. Those keys are left
/// unhandled and forwarded through the public UIResponder chain; this parent
/// consumes just those events after SwiftTerm has declined them.
@MainActor
private final class TerminalHardwareKeyContainerView: UIView {
    private(set) weak var terminalView: ReviewingTerminalView?
    /// Holds the terminal; under Scale (D75) it is what is scaled, never the terminal itself, whose
    /// `frame` SwiftTerm reads for its grid whenever its font is set (`resetFont`). Unscaled under
    /// Resize, so the terminal's place in the responder chain is the same either way.
    private let scaler = UIView()
    /// Scale was asked for; the grid is taken once the terminal has been laid out in a window.
    private var wantsScaling = false
    private(set) var kept: SwiftTermScaledGrid?
    /// Told when the kept grid, or its size at the terminal's font, changes; nil when Scale ends.
    var onScaledGridChange: ((SwiftTermScaledGrid?) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        scaler.isOpaque = false
        scaler.backgroundColor = .clear
        addSubview(scaler)
        #if os(iOS)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillChangeFrame(_:)),
                                               name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide(_:)),
                                               name: UIResponder.keyboardWillHideNotification, object: nil)
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func install(_ terminalView: ReviewingTerminalView) {
        self.terminalView = terminalView
        scaler.addSubview(terminalView)
        scaler.addSubview(unusedArea)
        #if os(iOS)
        keepKeyboardAppearance()
        #endif
    }

    #if os(iOS)
    // MARK: The keyboard's slide
    //
    // **iOS's keyboard slides the terminal up; it never shortens it** (the owner, 2026-12-02: "On a mobile device, you
    // can't not see what you're typing"; `SwiftTermKeyboardSlide`). The terminal lies under the keyboard (its window
    // ignores the keyboard's safe area for it), so its grid is always its whole room's, and the program and tmux never
    // hear the keyboard come or go. Its drawing, at full size, moves up as far as the cursor's row needs to clear the
    // keyboard and the type-ahead chips on it. While the person has scrolled back into the history the slide holds
    // where it was, so what they are reading doesn't move under them as output comes; the oldest rows, above the
    // top, wait for the keyboard to go down. Back at the live bottom it follows the cursor again. Under Scale (D75)
    // it doesn't slide: Scale fits its grid into the room above the keyboard, as it did when the keyboard shortened
    // this view.

    /// Where iOS's keyboard is, in screen coordinates; nil while there is none.
    private var keyboardScreenFrame: CGRect?
    /// How far up the drawing is moved now, in points.
    private var keyboardSlide: CGFloat = 0
    /// What the keyboard covered when the slide was last worked out: a new cover (the keyboard came, went or the
    /// view turned) is worked out afresh, even with the history scrolled back.
    private var slideOverlap: CGFloat = 0
    /// Set while this view lays the terminal out, when a scroll it causes isn't the person's.
    private var placingTerminal = false
    /// What was last noted in the diagnostics file, so output that moves nothing writes nothing.
    private var lastSlideNote = ""
    /// The window whose light or dark the keyboard keeps, and the watch on it.
    private weak var styledWindow: UIWindow?
    private var windowStyleWatch: (any UITraitChangeRegistration)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard styledWindow !== window else { return }
        if let styledWindow, let windowStyleWatch { styledWindow.unregisterForTraitChanges(windowStyleWatch) }
        styledWindow = window
        windowStyleWatch = window?.registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
            [weak self] (_: UIWindow, _: UITraitCollection) in self?.keepKeyboardAppearance()
        }
        keepKeyboardAppearance()
    }

    /// The terminal is light or dark as its theme is drawn, not as the phone is set (`TerminalWindowView`), and iOS's
    /// keyboard would follow it: it keeps the phone's (the window's) instead, as it always had.
    func keepKeyboardAppearance() {
        guard let terminalView, let window else { return }
        let appearance: UIKeyboardAppearance = window.traitCollection.userInterfaceStyle == .dark ? .dark : .light
        guard terminalView.keyboardAppearance != appearance else { return }
        terminalView.keyboardAppearance = appearance
        if terminalView.isFirstResponder { terminalView.reloadInputViews() }
    }

    @objc private func keyboardWillChangeFrame(_ note: Notification) {
        guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        moveKeyboard(to: end.height > 0.5 ? end : nil, note: note)
    }

    @objc private func keyboardWillHide(_ note: Notification) {
        moveKeyboard(to: nil, note: note)
    }

    /// The keyboard came, went or moved: the drawing goes with it, in the keyboard's own time.
    private func moveKeyboard(to frame: CGRect?, note: Notification) {
        keyboardScreenFrame = frame
        guard window != nil else { return }
        setNeedsLayout()
        let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
        let curve = note.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? UInt ?? 7
        UIView.animate(withDuration: duration, delay: 0,
                       options: [UIView.AnimationOptions(rawValue: curve << 16), .beginFromCurrentState]) {
            self.layoutIfNeeded()
        } completion: { _ in
            self.keepLiveBottom()
            // iOS's own scroll of the caret clear of the keyboard can come a moment after.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.keepLiveBottom() }
        }
    }

    /// iOS scrolls a view that takes typing so its caret clears the keyboard. The terminal lies under the keyboard and
    /// its drawing moves instead, and that scroll left it a part of a row short of its live bottom, the row being
    /// typed on out of sight (the simulator, 2026-12-01: 35 of 51). Put back when it is that close; a history
    /// scrolled back further is the person's, and left.
    private func keepLiveBottom() {
        guard let terminalView, !terminalView.isDragging, !terminalView.isDecelerating else { return }
        let bottom = Self.liveBottom(of: terminalView)
        let short = bottom - terminalView.contentOffset.y
        guard short > 0.5, short < terminalView.rowHeight * 1.5 else { return }
        terminalView.contentOffset.y = bottom
    }

    /// The scroll offset of the history's live bottom, SwiftTerm's own (`maxContentOffsetY`).
    private static func liveBottom(of terminalView: ReviewingTerminalView) -> CGFloat {
        max(0, terminalView.contentSize.height - terminalView.bounds.height + terminalView.adjustedContentInset.bottom)
    }

    /// At the live bottom, within half a row, as SwiftTerm counts it: not scrolled back.
    private static func atLiveBottom(_ terminalView: ReviewingTerminalView) -> Bool {
        terminalView.contentOffset.y >= liveBottom(of: terminalView) - max(1, terminalView.rowHeight / 2)
    }

    /// How much of `drawing`'s foot the keyboard covers, with the type-ahead chips floating on it, in this view's
    /// points.
    private func keyboardOverlap(of drawing: CGRect) -> CGFloat {
        guard let frame = keyboardScreenFrame, let window else { return 0 }
        return SwiftTermKeyboardSlide.overlap(keyboard: convert(frame, from: window.screen.coordinateSpace),
                                              chipsHeight: terminalView?.hostModel()?.typeAheadRowHeight ?? 0,
                                              drawing: drawing)
    }

    /// Where the drawing goes for the keyboard now: worked out from the cursor's row, or held while the history is
    /// scrolled back and the keyboard hasn't moved.
    private func wantedSlide(_ terminalView: ReviewingTerminalView) -> (slide: CGFloat, overlap: CGFloat, held: Bool) {
        guard !wantsScaling, keyboardScreenFrame != nil else { return (0, 0, false) }
        let overlap = keyboardOverlap(of: CGRect(origin: bounds.origin, size: terminalView.frame.size))
        guard overlap > 0.5 else { return (0, 0, false) }
        if abs(overlap - slideOverlap) <= 0.5, !Self.atLiveBottom(terminalView) {
            return (min(keyboardSlide, overlap), overlap, true)
        }
        let row = terminalView.rowHeight
        let terminal = terminalView.getTerminal()
        let cursorRow = min(max(0, terminal.getCursorLocation().y), max(0, terminal.rows - 1))
        let slide = SwiftTermKeyboardSlide.offset(overlap: overlap, cursorRowBottom: CGFloat(cursorRow + 1) * row,
                                                  rowHeight: row, visibleHeight: terminalView.frame.height,
                                                  pixelScale: traitCollection.displayScale)
        return (slide, overlap, false)
    }

    /// Moves the drawing up by `slide`, kept inside this view: what goes above its top is clipped.
    private func placeSlide(_ terminalView: ReviewingTerminalView,
                            _ wanted: (slide: CGFloat, overlap: CGFloat, held: Bool)) {
        keyboardSlide = wanted.slide
        slideOverlap = wanted.overlap
        scaler.frame = bounds.offsetBy(dx: 0, dy: -wanted.slide)
        clipsToBounds = wanted.slide > 0
        noteSlide(terminalView, wanted)
    }

    /// Output came, the cursor moved or the history scrolled: the drawing follows the cursor's row, moved only when
    /// where it wants to be changes, so output that leaves the cursor's row where it was moves nothing.
    func followCursorUnderKeyboard() {
        guard !placingTerminal, let terminalView, window != nil else { return }
        if keyboardScreenFrame != nil, !wantsScaling {
            let wanted = wantedSlide(terminalView)
            if abs(wanted.slide - keyboardSlide) > 0.1 || abs(wanted.overlap - slideOverlap) > 0.5 {
                placeSlide(terminalView, wanted)
            }
        }
        #if DEBUG
        markCursorForUITests(terminalView)
        #endif
    }

    /// Sizes and the slide in the diagnostics file, as the grid is (`sizeChanged`), when they change.
    private func noteSlide(_ terminalView: ReviewingTerminalView,
                           _ wanted: (slide: CGFloat, overlap: CGFloat, held: Bool)) {
        guard let record = TerminalSelectionDiagnostics.record else { return }
        let terminal = terminalView.getTerminal()
        let line = """
            keyboard slide \(Int(wanted.slide.rounded())) of \(Int(wanted.overlap.rounded())) covered\
            \(wanted.held ? " held, scrolled back" : "") drawing \(Int(terminalView.frame.height)) grid \
            \(terminal.cols)x\(terminal.rows) cursor row \(terminal.getCursorLocation().y) chips \
            \(Int(terminalView.hostModel()?.typeAheadRowHeight ?? 0)) \
            \(terminalView.traitCollection.userInterfaceStyle == .dark ? "dark" : "light")
            """
        guard line != lastSlideNote else { return }
        lastSlideNote = line
        record(line)
    }

    #if DEBUG
    /// UI tests only (`TerminalOnScreenKeyboardUITests`), which can't see where the drawing was moved: an element over
    /// the cursor's row, inside what moves, so its frame on screen is where the row is drawn. Its value says the slide.
    private func markCursorForUITests(_ terminalView: ReviewingTerminalView) {
        guard Self.marksForUITests else { return }
        let mark = cursorMark ?? {
            let mark = UIView()
            mark.isUserInteractionEnabled = false
            mark.isAccessibilityElement = true
            mark.accessibilityLabel = "Cursor row"
            mark.accessibilityIdentifier = "terminal-cursor-row"
            scaler.addSubview(mark)
            cursorMark = mark
            return mark
        }()
        let row = terminalView.rowHeight
        let terminal = terminalView.getTerminal()
        let cursorRow = min(max(0, terminal.getCursorLocation().y), max(0, terminal.rows - 1))
        let frame = CGRect(x: terminalView.frame.minX, y: terminalView.frame.minY + CGFloat(cursorRow) * row,
                           width: terminalView.frame.width, height: row)
        if mark.frame != frame { mark.frame = frame }
        let value = "row \(cursorRow) of \(terminal.rows), slide \(Int(keyboardSlide.rounded())) of \(Int(slideOverlap.rounded()))"
        if mark.accessibilityValue != value { mark.accessibilityValue = value }
    }

    private var cursorMark: UIView?
    private static let marksForUITests = ProcessInfo.processInfo.arguments.contains("--ui-testing")
    #endif
    #endif

    /// The space past a tmux pane shown at another client's size, dotted (`TmuxUnusedAreaView`).
    private let unusedArea = TmuxUnusedAreaView()
    /// The pane's grid while it is another client's size; nil while it is the terminal's own.
    private var tmuxGrid: (columns: Int, rows: Int)?

    func markTmuxGrid(_ grid: (columns: Int, rows: Int)?) {
        tmuxGrid = grid
        placeUnusedArea()
    }

    private func placeUnusedArea() {
        guard let terminalView else { return }
        unusedArea.frame = terminalView.frame
        guard let grid = tmuxGrid, let cell = terminalView.cellSize else {
            unusedArea.used = nil
            return
        }
        unusedArea.cell = cell
        unusedArea.used = CGSize(width: CGFloat(grid.columns) * cell.width, height: CGFloat(grid.rows) * cell.height)
    }

    func setScaling(_ enabled: Bool) {
        guard enabled != wantsScaling else { return }
        wantsScaling = enabled
        if !enabled { kept = nil }
        #if os(visionOS)
        // Vision Pro's Core Graphics drawing redone at the size it is shown, not scaled as a
        // picture. An iPad's is drawn for its pixels instead (`drawForPixels`), the setting being
        // visionOS's alone.
        terminalView?.layer.wantsDynamicContentScaling = enabled
        #endif
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let terminalView else { return }
        #if os(iOS)
        placingTerminal = true
        defer { placingTerminal = false }
        #endif
        defer { placeUnusedArea() }
        if wantsScaling, kept == nil, terminalView.window != nil, bounds.width > 0, bounds.height > 0 {
            // Laid out as Resize lays it out first, so the grid taken is the window's own.
            fill(terminalView)
            terminalView.layoutIfNeeded()
            let terminal = terminalView.getTerminal()
            if terminal.cols > 0, terminal.rows > 0 {
                kept = SwiftTermScaledGrid(columns: terminal.cols, rows: terminal.rows, size: .zero)
            }
        }
        // Under Scale the room is what iOS's keyboard leaves, as when the keyboard shortened this view: it lies under
        // the keyboard now, for the slide (`SwiftTermKeyboardSlide`), and Scale's grid is fitted above it as before.
        #if os(iOS)
        let room = CGSize(width: bounds.width, height: max(1, bounds.height - keyboardOverlap(of: bounds)))
        #else
        let room = bounds.size
        #endif
        guard let grid = kept, let cell = terminalView.cellSize,
              case let content = SwiftTermScaleLayout.contentSize(cell: cell, columns: grid.columns, rows: grid.rows),
              let fit = SwiftTermScaleLayout.fit(content, in: room) else {
            fill(terminalView)
            return
        }
        #if os(iOS)
        keyboardSlide = 0
        slideOverlap = 0
        clipsToBounds = false
        #endif
        scaler.transform = .identity
        scaler.bounds = CGRect(origin: .zero, size: content)
        scaler.center = CGPoint(x: bounds.midX, y: bounds.minY + room.height / 2)
        scaler.transform = CGAffineTransform(scaleX: fit.scale, y: fit.scale)
        if terminalView.frame != scaler.bounds { terminalView.frame = scaler.bounds }
        #if !os(visionOS)
        drawForPixels(terminalView, shownAt: fit.scale)
        #endif
        #if DEBUG && !os(visionOS)
        markDrawingForUITests(terminalView)
        #endif
        let reported = SwiftTermScaledGrid(columns: grid.columns, rows: grid.rows, size: content)
        if reported != kept {
            kept = reported
            onScaledGridChange?(reported)
        }
    }

    /// ⌘+, ⌘− and ⌘0 under Scale (`SwiftTermScaleLayout.zoomedWindow`): the window asked for its new
    /// size. Vision Pro asks for it outright. iPadOS has no request that takes a size (its geometry
    /// preferences carry orientations only); what it acts on is a scene's minimum size, which a
    /// smaller window grows to. So an iPad window grows — its minimum raised to the size for a
    /// moment, then put back, so the person can resize it as before — and never shrinks: iPadOS
    /// leaves a window larger than its scene's maximum as it is (measured, iPadOS 27.2 simulator,
    /// Windowed Apps). False then, as under Full Screen Apps, where a window is the screen's size.
    func zoomWindow(by factor: CGFloat?) -> Bool {
        guard let kept, kept.size != .zero, let window, let scene = window.windowScene,
              let target = SwiftTermScaleLayout.zoomedWindow(window: window.bounds.size, space: bounds.size,
                                                             content: kept.size, factor: factor) else { return false }
        #if os(visionOS)
        scene.requestGeometryUpdate(.Vision(size: target)) { error in
            Logger(subsystem: "com.glasspowertools", category: "terminal-scale")
                .error("event=zoom error=\(error.localizedDescription, privacy: .public)")
        }
        return true
        #else
        guard let limits = scene.sizeRestrictions else { return false }
        let screen = scene.screen.bounds.size
        let size = CGSize(width: min(target.width, screen.width), height: min(target.height, screen.height))
        guard size.width > window.bounds.width + 0.5 || size.height > window.bounds.height + 0.5 else { return false }
        if raisedMinimum == nil { raisedMinimum = limits.minimumSize }
        limits.minimumSize = size
        raisedGeneration &+= 1
        // Put back a moment later: iPadOS grows the window as the minimum changes again, and a
        // minimum left raised would stop the person making the window smaller.
        let generation = raisedGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.raisedGeneration == generation, let minimum = self.raisedMinimum else { return }
            self.raisedMinimum = nil
            self.window?.windowScene?.sizeRestrictions?.minimumSize = minimum
        }
        return true
        #endif
    }

    #if !os(visionOS)
    /// The scene's own minimum size, while ⌘+ or ⌘0 has it raised to grow an iPad window.
    private var raisedMinimum: CGSize?
    private var raisedGeneration = 0
    #endif


    /// Resize: the terminal fills the container, unscaled.
    private func fill(_ terminalView: ReviewingTerminalView) {
        let wasScaled = !scaler.transform.isIdentity
        scaler.transform = .identity
        scaler.frame = bounds
        // **A whole number of rows, top-aligned.** SwiftTerm fits `floor(height / row)` rows and
        // then pins its scroll offset to the content's bottom edge, but draws from the first
        // visible row's top — so the spare fraction of a row pushed every line down by that much
        // and the last one, the prompt, went under the keyboard's accessory bar, out of reach of
        // scrolling (2026-09-27, on the phone with the keyboard up: 370pt, 21 rows of 17pt, the
        // prompt 13pt low). Sized to whole rows the two agree; the spare points stay blank below.
        var frame = scaler.bounds
        let row = terminalView.rowHeight
        if row > 0, bounds.height >= row {
            frame.size.height = (bounds.height / row).rounded(.down) * row
        }
        terminalView.frame = frame
        #if os(iOS)
        // Moved up as far as iOS's keyboard asks (`SwiftTermKeyboardSlide`); not at all without one.
        placeSlide(terminalView, wantedSlide(terminalView))
        #endif
        #if !os(visionOS)
        drawForPixels(terminalView, shownAt: 1)
        #endif
        #if DEBUG && !os(visionOS)
        markDrawingForUITests(terminalView)
        #endif
        #if DEBUG && os(iOS)
        markCursorForUITests(terminalView)
        #endif
        if wasScaled, !wantsScaling { onScaledGridChange?(nil) }
    }

    #if !os(visionOS)
    /// Under Scale an iPad terminal's Core Graphics drawing (`SwiftTermEngine.drawsForScale`) is made
    /// for the pixels it covers — the screen's scale times the scale it is shown at, rounded up to a
    /// sixteenth so a window being resized redraws it in steps rather than every frame — not drawn
    /// at the screen's and scaled as a picture. The caret, which draws its character, with it.
    /// Left alone under Resize, where UIKit gives a view its screen's scale, until Scale has set it.
    private func drawForPixels(_ terminalView: UIView, shownAt scale: CGFloat) {
        guard scale != 1 || drawsAtShownPixels, window != nil else { return }
        let screen = traitCollection.displayScale
        let wanted = scale == 1 ? screen : (screen * scale * 16).rounded(.up) / 16
        guard wanted > 0, wanted.isFinite else { return }
        drawsAtShownPixels = scale != 1
        for view in [terminalView] + terminalView.subviews
        where !(view.layer is CAMetalLayer) && view.contentScaleFactor != wanted {
            view.contentScaleFactor = wanted
        }
    }

    private var drawsAtShownPixels = false
    #endif

    #if DEBUG && !os(visionOS)
    /// For `GlassTerminalScaleIPadUITests`, which can't see how sharp the text is: what draws the
    /// terminal, and for how many pixels a point.
    private func markDrawingForUITests(_ terminalView: ReviewingTerminalView) {
        guard ProcessInfo.processInfo.arguments.contains("--ui-testing") else { return }
        let renderer = terminalView.isUsingMetalRenderer ? "metal" : "coreGraphics"
        accessibilityIdentifier = "terminal-drawing-\(renderer)-\(terminalView.contentScaleFactor)"
    }
    #endif

    #if DEBUG
    /// UI tests only: the grid SwiftTerm reports, as `terminal-grid-<columns>x<rows>` on the terminal's
    /// container, for checking that showing the sidebar leaves the terminal's rows and columns alone.
    /// Marked as SwiftTerm reports it: it re-grids after the container's layout, so a mark made there
    /// is the grid before. On iPhone and iPad on an element of its own inside the container, whose own
    /// identifier is the drawing mark (`markDrawingForUITests`): for checking that bars hiding and
    /// coming back leave them alone too (`GlassAutoHidingBarsUITests`).
    static func markGridForUITests(_ terminalView: UIView, columns: Int, rows: Int) {
        guard ProcessInfo.processInfo.arguments.contains("--ui-testing") else { return }
        var view = terminalView.superview
        while let candidate = view, !(candidate is TerminalHardwareKeyContainerView) { view = candidate.superview }
        #if os(visionOS)
        view?.accessibilityIdentifier = "terminal-grid-\(columns)x\(rows)"
        #else
        guard let container = view else { return }
        let tag = 0x67726964
        let mark = container.viewWithTag(tag) ?? {
            let mark = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
            mark.tag = tag
            mark.isUserInteractionEnabled = false
            mark.isAccessibilityElement = true
            mark.accessibilityLabel = "Grid"
            container.addSubview(mark)
            return mark
        }()
        mark.accessibilityIdentifier = "terminal-grid-\(columns)x\(rows)"
        os.Logger(subsystem: "sh.glas", category: "bars").info("terminal grid \(columns, privacy: .public)x\(rows, privacy: .public)")
        #endif
    }
    #endif

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandledPresses = presses
        for press in presses {
            guard let keyCode = press.key?.keyCode,
                  keyCode.rawValue >= UIKeyboardHIDUsage.keyboardF13.rawValue,
                  keyCode.rawValue <= UIKeyboardHIDUsage.keyboardF24.rawValue,
                  terminalView?.sendLegacyFunctionKeyIfEligible(keyCode) == true
            else { continue }
            unhandledPresses.remove(press)
        }

        if !unhandledPresses.isEmpty {
            super.pressesBegan(unhandledPresses, with: event)
        }
    }
}

@MainActor
/// A scroll over the terminal on the alternate screen goes to the model's `onAlternateScreenScroll`
/// (2026-10-08). SwiftTerm's iOS view does nothing with one there — it has no scrollback to move —
/// so in tmux a scroll was lost; this hands it to the session, which scrolls tmux's history. Where
/// the session takes none and a program has the mouse, the program is sent its wheel. A finger, a
/// trackpad's two-finger scroll and, on Vision Pro, a pinch-and-drag all arrive as this pan;
/// anywhere else the gesture never begins.
private final class UIKitAlternateScreenScrollWatcher: NSObject, UIGestureRecognizerDelegate {
    private weak var view: TerminalView?
    private let handler: () -> (@MainActor (CGFloat, Bool) -> Bool)?
    private var lastTranslation: CGFloat = 0

    init(view: TerminalView, handler: @escaping () -> (@MainActor (CGFloat, Bool) -> Bool)?) {
        self.view = view
        self.handler = handler
        super.init()
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.allowedScrollTypesMask = .all
        pan.maximumNumberOfTouches = 2
        pan.delegate = self
        view.addGestureRecognizer(pan)
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let view, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        let terminal = view.getTerminal()
        guard terminal.isCurrentBufferAlternate else { return false }
        // **A swipe scrolls whoever has the mouse**: on Vision Pro, a pinch-and-drag (the owner,
        // 2026-10-15: "Now I can't scroll at all in visionpro"); on iPhone and iPad, a finger (the
        // owner, 2026-11-22: a terminal running Claude Code full screen wouldn't scroll on the
        // iPhone). tmux 3.8 turns its mouse on with no config, and a program such as Claude Code's
        // full-screen mode, vim or htop asks for it too; SwiftTerm then sent the drag as the
        // mouse's, which tmux took as a selection in its own copy mode (the yellow one) and Claude
        // Code as a selection of its own, and nothing scrolled. That drag is off for a finger
        // (`ReviewingTerminalView.mouseModeChanged`), so this scrolls: tmux's history through the
        // session, or the program's own wheel where the session has no tmux to scroll.
        guard handler() != nil || terminal.mouseMode != .off else { return false }
        // Up and down only: a sideways drag stays the terminal's own.
        let velocity = pan.velocity(in: view)
        return abs(velocity.y) >= abs(velocity.x)
    }

    #if !os(visionOS)
    /// A trackpad's or mouse's click-and-drag over a program that has the mouse stays that program's
    /// drag, as on a Mac: it selects in Claude Code, say. Its two-finger scroll arrives as scroll
    /// events rather than touches, and still turns the wheel.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        !(touch.type == .indirectPointer && view?.getTerminal().mouseMode != .off)
    }
    #endif

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        guard let view else { return }
        switch pan.state {
        case .began:
            lastTranslation = 0
        case .changed:
            // Fingers moving down bring earlier output into view, as a scroll view does.
            let translation = pan.translation(in: view).y
            let delta = translation - lastTranslation
            lastTranslation = translation
            guard delta != 0 else { return }
            if handler()?(delta, true) == true { return }
            if view.getTerminal().mouseMode != .off { sendWheel(delta, at: pan.location(in: view), in: view) }
        default:
            lastTranslation = 0
            wheelSteps = 0
        }
    }

    /// Drag gathered toward the next wheel step.
    private var wheelSteps: CGFloat = 0

    /// A program that has the mouse and no tmux session to scroll — vim, htop, a tmux the app
    /// didn't start — is sent the mouse wheel, as a scroll wheel over a desktop terminal sends it:
    /// a step for every three rows of drag, about what one wheel step scrolls in most of them.
    private func sendWheel(_ delta: CGFloat, at point: CGPoint, in view: TerminalView) {
        let terminal = view.getTerminal()
        let size = view.getOptimalFrameSize()
        guard terminal.rows > 0, terminal.cols > 0, size.height > 0, size.width > 0 else { return }
        let rowHeight = size.height / CGFloat(terminal.rows)
        wheelSteps += delta / (rowHeight * 3)
        let steps = Int(wheelSteps.rounded(.towardZero))
        guard steps != 0 else { return }
        wheelSteps -= CGFloat(steps)
        let column = min(max(0, Int(point.x / (size.width / CGFloat(terminal.cols)))), terminal.cols - 1)
        let row = min(max(0, Int((point.y - view.contentOffset.y) / rowHeight)), terminal.rows - 1)
        // Fingers moving down bring earlier output into view: the wheel turned up, button 4.
        let flags = terminal.encodeButton(button: steps > 0 ? 4 : 5, release: false, shift: false, meta: false, control: false)
        for _ in 0..<abs(steps) { terminal.sendEvent(buttonFlags: flags, x: column, y: row) }
        #if os(visionOS)
        TerminalSelectionDiagnostics.record?("wheel \(steps > 0 ? "up" : "down") x\(abs(steps)) mouse=\(terminal.mouseMode)")
        #endif
    }
}

@MainActor
private final class SwiftTermEngine: TerminalEngine {
    var onLeavingWindow: (@MainActor () -> Void)?
    /// Black backgrounds show the glass (`TerminalClearBlacks`).
    private var clearBlacks = TerminalClearBlacks()
    var isBracketedPasteMode: Bool { terminalView.getTerminal().bracketedPasteMode }

    private(set) var isFeedingOutput = false

    let terminalView: ReviewingTerminalView
    private let containerView: TerminalHardwareKeyContainerView
    private let onPasteData: (Data) -> Void
    private let onRendererDiagnostics: (SwiftTermRendererDiagnostics) -> Void
    private let onOSC52Decision: (SwiftTermOSC52Decision) -> Void
    private let performanceClock = ContinuousClock()
    /// Read again at each activation: Vision Pro's can be switched (`platformDefault`).
    private var rendererPreference: SwiftTermRendererPreference { .platformDefault }
    private var metalActivationAttempted = false
    /// Metal could not be started here; Core Graphics draws from then on.
    private var metalUnavailable = false
    #if !os(visionOS)
    /// Under Scale (D75) an iPad terminal draws with Core Graphics, at the pixels it is
    /// shown at (`TerminalHardwareKeyContainerView`). SwiftTerm's Metal renderer draws at the
    /// screen's scale whatever the view's (`backingScaleFactor`, SwiftTerm 1.20.0), so its picture,
    /// scaled, was soft; Metal comes back when Scale ends.
    private var drawsForScale = false
    #endif
    private var configuredTheme: SwiftTermTheme?
    private(set) var rendererDiagnostics = SwiftTermRendererDiagnostics.awaitingWindow
    private(set) var performanceDiagnostics = SwiftTermPerformanceDiagnostics()
    let promptTracker: TerminalPromptTracker
    let programStatusReader: TerminalProgramStatusReader
    var onOutputRead: (() -> Void)?

    init(
        delegate: TerminalViewDelegate,
        onPasteRequest: @escaping (String, Bool) -> Void,
        onPasteData: @escaping (Data) -> Void,
        onRendererDiagnostics: @escaping (SwiftTermRendererDiagnostics) -> Void,
        onOSC52Decision: @escaping (SwiftTermOSC52Decision) -> Void,
        onDismissKeyboard: @escaping @MainActor () -> Void,
        onKeyboardAccessoryShown: @escaping @MainActor (Bool) -> Void,
        alternateScreenScroll: @escaping () -> (@MainActor (CGFloat, Bool) -> Bool)? = { nil },
        hostModel: @escaping () -> SwiftTermHostModel? = { nil }
    ) {
        let terminalView = ReviewingTerminalView(frame: .zero)
        terminalView.hostModel = hostModel
        let containerView = TerminalHardwareKeyContainerView(frame: .zero)
        terminalView.terminalDelegate = delegate
        terminalView.onPasteRequest = onPasteRequest
        terminalView.notifyUpdateChanges = true
        terminalView.isOpaque = false
        terminalView.backgroundColor = .clear
        #if os(visionOS)
        // A repaint of some rows (`TerminalRepaintBand`) starts from clear: what was there is drawn
        // over by the theme's background only where it is opaque.
        terminalView.clearsContextBeforeDrawing = true
        #else
        terminalView.clearsContextBeforeDrawing = false
        #endif
        terminalView.layer.cornerRadius = SwiftTermHostView.terminalViewCornerRadius
        terminalView.layer.masksToBounds = true
        terminalView.isAccessibilityElement = true
        terminalView.accessibilityLabel = "Terminal"
        terminalView.accessibilityHint = "Double-tap to enter terminal input."
        terminalView.accessibilityTraits.insert(.updatesFrequently)
        terminalView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        terminalView.inputAccessoryView = MinimalTerminalAccessoryView(
            terminalView: terminalView,
            onDismissKeyboard: onDismissKeyboard,
            onShownChange: onKeyboardAccessoryShown
        )
        #if os(iOS)
        // The terminal's place is the window's layout, never a scroll inset of UIKit's: with bars floating over it
        // (`GlassAutoHidingBars`), each time they showed UIKit gave the scroll view the bar's 44 points and moved the
        // text by as much, and back as they hid, so scrolling while output arrived jumped ("very choppy and max
        // headroom", the owner, 2026-12-01; measured in the simulator: offset 690 → 646 → 690 with each show and hide).
        terminalView.contentInsetAdjustmentBehavior = .never
        terminalView.automaticallyAdjustsScrollIndicatorInsets = false
        #endif
        containerView.isOpaque = false
        containerView.backgroundColor = .clear
        containerView.install(terminalView)
        self.terminalView = terminalView
        self.containerView = containerView
        self.onPasteData = onPasteData
        self.onRendererDiagnostics = onRendererDiagnostics
        self.onOSC52Decision = onOSC52Decision
        self.promptTracker = TerminalPromptTracker(terminal: terminalView.getTerminal())
        self.programStatusReader = TerminalProgramStatusReader(terminal: terminalView.getTerminal())
        terminalView.onWindowAttachmentChanged = { [weak self] in
            self?.activateRendererIfAttached()
        }
        terminalView.onLeavingWindow = { [weak self] in self?.onLeavingWindow?() }
        terminalView.getTerminal().parser.oscHandlers[52] = { [weak self] request in
            guard let self else { return }
            self.onOSC52Decision(SwiftTermOSC52Policy.evaluate(request))
        }
        TerminalColorReset.install(on: terminalView.getTerminal()) { [weak self] text in self?.restoreThemeColor(text: text) }
        scrollWatcher = UIKitAlternateScreenScrollWatcher(view: terminalView, handler: alternateScreenScroll)
        #if os(visionOS)
        rendererObservers = [
            NotificationCenter.default.addObserver(forName: SwiftTermRendererPreference.changedNotification,
                                                   object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.rendererPreferenceChanged() }
            },
            NotificationCenter.default.addObserver(forName: .terminalViewMetalRendererStatusDidChange,
                                                   object: terminalView, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.metalStatusChanged() }
            },
        ]
        #endif
    }

    private var scrollWatcher: UIKitAlternateScreenScrollWatcher?

    /// A closed terminal lets its view go (2026-11-08). SwiftTerm's view runs a display link whose target is the
    /// view, and a link holds its target until it is invalidated, which only `updateUiClosed()` does. Nothing called
    /// it, so every terminal closed on iPhone, iPad or Vision Pro kept its view, its `Terminal` and its scrollback
    /// until the app quit. The engine owns the view, and goes when the model drops it on close
    /// (`releaseRenderer`) or the model itself goes (`TerminalViewLifetimeTests`).
    isolated deinit {
        terminalView.updateUiClosed()
        #if os(visionOS)
        for observer in rendererObservers { NotificationCenter.default.removeObserver(observer) }
        #endif
    }

    #if os(visionOS)
    private var rendererObservers: [NSObjectProtocol] = []
    private var lastMetalStatus: MetalRendererStatus?

    /// Settings' switch: Metal tried again, or Core Graphics, now.
    private func rendererPreferenceChanged() {
        metalActivationAttempted = false
        metalUnavailable = false
        activateRendererIfAttached()
    }

    /// Each frame Metal presents, counted; its state, when it changes, written down: whether Metal
    /// really draws on the headset is what this proves.
    private func metalStatusChanged() {
        let status = terminalView.metalRendererStatus
        defer { lastMetalStatus = status }
        if status.presentedFrameCount != lastMetalStatus?.presentedFrameCount ?? 0 {
            TerminalRefreshCounts.shared.note(.metalFrames)
        }
        if status.state != lastMetalStatus?.state {
            TerminalSelectionDiagnostics.record?("renderer metal \(status.state) after \(status.presentedFrameCount) frames")
        }
        #if DEBUG
        markMetalDrawingForUITests()
        #endif
    }

    #if DEBUG
    /// For `GlassTerminalMetalUITests`, which can't see how sharp the text is: the pixels a point
    /// of the terminal gets in the frame Metal last drew, as `terminal-drawing-metal-<scale>`. 2 on
    /// Vision Pro; SwiftTerm 1.20 as released drew at 1 (Packages/SwiftTerm, S1). Only under
    /// `--ui-testing-mark-metal`, on an element of its own beside the terminal: the terminal's own
    /// identifier is `GlassTerminalSelectionUITests`' selection mark.
    private func markMetalDrawingForUITests() {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--ui-testing"), arguments.contains("--ui-testing-mark-metal"),
              let metal = terminalView.subviews.lazy.compactMap({ $0 as? MTKView }).first,
              metal.bounds.width > 0, metal.drawableSize.width > 0 else { return }
        let scale = (metal.drawableSize.width / metal.bounds.width * 100).rounded() / 100
        metalDrawingMark.accessibilityIdentifier = "terminal-drawing-metal-\(scale)"
    }

    private lazy var metalDrawingMark: UIView = {
        let mark = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        mark.isUserInteractionEnabled = false
        mark.isAccessibilityElement = true
        mark.accessibilityLabel = "Metal drawing"
        containerView.addSubview(mark)
        return mark
    }()
    #endif
    #endif

    var identity: ObjectIdentifier { ObjectIdentifier(terminalView) }
    var hostView: UIView { containerView }

    func setScaling(_ enabled: Bool) {
        containerView.setScaling(enabled)
        #if !os(visionOS)
        guard enabled != drawsForScale else { return }
        drawsForScale = enabled
        if !enabled, !metalUnavailable { metalActivationAttempted = false }
        activateRendererIfAttached()
        #endif
    }

    private var effectiveRendererPreference: SwiftTermRendererPreference {
        #if !os(visionOS)
        if drawsForScale { return .coreGraphics }
        #endif
        return rendererPreference
    }

    func zoomWindow(by factor: CGFloat?) -> Bool { containerView.zoomWindow(by: factor) }
    func showTmuxGrid(columns: Int, rows: Int, own: Bool) {
        // The grid alone: SwiftTerm fits it to its frame again only when the frame changes, and its
        // own size goes on to tmux then.
        let terminal = terminalView.getTerminal()
        if terminal.cols != columns || terminal.rows != rows {
            terminal.resize(cols: columns, rows: rows)
            terminalView.setNeedsDisplay()
        }
        containerView.markTmuxGrid(own ? nil : (columns, rows))
    }
    var currentGrid: (columns: Int, rows: Int) { (terminalView.getTerminal().cols, terminalView.getTerminal().rows) }
    var keptGrid: SwiftTermScaledGrid? { containerView.kept }
    var onScaledGridChange: ((SwiftTermScaledGrid?) -> Void)? {
        get { containerView.onScaledGridChange }
        set { containerView.onScaledGridChange = newValue }
    }
    var isLikelyRunningInteractiveProgram: Bool {
        terminalView.getTerminal().isCurrentBufferAlternate
    }
    var isComposingText: Bool { terminalView.markedTextRange != nil }

    func configure(theme: SwiftTermTheme, runtimeSettings: SwiftTermRuntimeSettings) {
        configuredTheme = theme
        applyTheme(theme)
        applyRuntimeSettings(runtimeSettings)
        activateRendererIfAttached()
    }

    func updateDelegate(_ delegate: TerminalViewDelegate) {
        terminalView.terminalDelegate = delegate
    }

    func receive(_ data: Data) {
        let start = performanceClock.now
        let kept = SwiftTermSelectionKeeper.take(from: terminalView)
        terminalView.isFeeding = true
        isFeedingOutput = true
        terminalView.feed(byteArray: clearBlacks.filter(ArraySlice(data)))
        isFeedingOutput = false
        // Find's hit first: it knows where its own selection went. Any other selection after.
        reapplyFindHit()
        SwiftTermSelectionKeeper.restore(kept, in: terminalView)
        terminalView.isFeeding = false
        terminalView.noteFeedDropped(kept != nil)
        performanceDiagnostics.recordFeed(
            byteCount: data.count,
            duration: start.duration(to: performanceClock.now)
        )
        refreshAccessibilityValue()
        onOutputRead?()
    }

    func showTypeAheadGhost(_ text: String?, columnsLeft: Int) {
        terminalView.showTypeAheadGhost(text, columnsLeft: columnsLeft)
    }

    /// No tmux stands between: the terminal answered as the question was read.
    func answerProgram(_ text: String) {}

    func typeText(_ text: String) {
        let bytes = Array(text.utf8)
        guard !bytes.isEmpty else { return }
        promptTracker.noteSent(bytes)
        recordInput(byteCount: bytes.count)
        onPasteData(Data(bytes))
    }

    func recordInput(byteCount: Int) {
        performanceDiagnostics.recordInput(byteCount: byteCount)
        terminalView.hostModel()?.noteInputActivity()
    }

    func refreshAccessibilityViewport() {
        refreshAccessibilityValue()
    }

    func focusIfActive() -> Bool {
        #if DEBUG
        // Screenshots (App/GlassDemoMode.swift): focus raises the on-screen keyboard over the shot.
        // `--demo-keyboard` keeps it, for checking the layout with the keyboard up.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--demo-open"), !arguments.contains("--demo-keyboard") { return false }
        #endif
        guard let window = terminalView.window, window.isKeyWindow else { return false }
        if terminalView.isFirstResponder {
            applyConfiguredCaretTheme()
            return true
        }
        guard !isComposingText else { return false }
        let focused = terminalView.becomeFirstResponder()
        if focused {
            // SwiftTerm creates its iOS caret view while becoming first responder.
            // The initial pre-attachment theme assignment therefore cannot color
            // the caret and must be replayed after focus is established.
            applyConfiguredCaretTheme()
        }
        return focused
    }

    func resignFocus() {
        (terminalView.inputAccessoryView as? MinimalTerminalAccessoryView)?.cancelCursorScrub()
        guard terminalView.isFirstResponder else { return }
        _ = terminalView.resignFirstResponder()
    }

    func visibleText(lastNLines: Int) -> [String] {
        SwiftTermBufferText.lastLines(lastNLines, of: terminalView.getTerminal())
    }

    func screenRows() -> [SwiftTermScreenRow] {
        SwiftTermBufferText.screenRows(of: terminalView.getTerminal())
    }

    func activityFingerprint() -> Int {
        SwiftTermBufferText.activityFingerprint(of: terminalView.getTerminal())
    }

    func liveScreenRows() -> [String] {
        SwiftTermBufferText.liveRows(of: terminalView.getTerminal())
    }

    func historyRows() -> [String] {
        SwiftTermBufferText.historyRows(of: terminalView.getTerminal())
    }

    var screenCellSize: CGSize? { SwiftTermBufferText.cellSize(of: terminalView) }

    private let findTracker = SwiftTermFindTracker()
    func find(_ term: String, towardOlder: Bool) -> SwiftTermFindResult {
        findTracker.find(term, towardOlder: towardOlder, in: terminalView)
    }
    func clearSearch() { findTracker.clear(in: terminalView) }
    var selectedFindLine: String? { findTracker.selectedLine(in: terminalView) }
    /// After each chunk of output, which clears the selection the hit is drawn with.
    func reapplyFindHit() { findTracker.reapply(in: terminalView) }
    func commitPaste(_ text: String, bracketed: Bool) {
        let data = SwiftTermPastePolicy.framedData(for: text, bracketed: bracketed)
        // Never a key that takes a suggestion: a paste goes as pasted, and the line typed follows it (D102).
        promptTracker.noteSent(Array(data))
        recordInput(byteCount: data.count)
        onPasteData(data)
    }

    private func refreshAccessibilityValue() {
        let terminal = terminalView.getTerminal()
        let maximumLines = 40
        let maximumCharacters = 4_096
        let firstRow = max(0, terminal.rows - maximumLines)
        var remainingCharacters = maximumCharacters
        var visibleLines: [String] = []
        visibleLines.reserveCapacity(min(maximumLines, terminal.rows))

        for row in firstRow..<terminal.rows where remainingCharacters > 0 {
            guard let line = terminal.getLine(row: row) else { continue }
            let text = SwiftTermBufferText.text(of: line, in: terminal)
            guard !text.isEmpty else { continue }
            let boundedText = String(text.prefix(remainingCharacters))
            visibleLines.append(boundedText)
            remainingCharacters -= boundedText.count
        }

        terminalView.accessibilityValue = visibleLines.isEmpty
            ? "No visible output"
            : visibleLines.joined(separator: "\n")
    }

    private func activateRendererIfAttached() {
        enforceClearBacking()

        guard terminalView.window != nil else {
            #if canImport(MetalKit)
            let detachedBackend: SwiftTermRendererBackend = terminalView.isUsingMetalRenderer
                ? .metal
                : .awaitingWindow
            #else
            let detachedBackend: SwiftTermRendererBackend = .awaitingWindow
            #endif
            publishRendererDiagnostics(
                backend: detachedBackend,
                failureDescription: rendererDiagnostics.failureDescription
            )
            return
        }

        #if canImport(MetalKit)
        if effectiveRendererPreference == .coreGraphics {
            if terminalView.isUsingMetalRenderer {
                do {
                    try terminalView.setUseMetal(false)
                } catch {
                    publishRendererDiagnostics(
                        backend: .coreGraphicsFallback,
                        failureDescription: String(describing: error)
                    )
                    return
                }
            }
            enforceClearBacking()
            publishRendererDiagnostics(backend: .coreGraphics, failureDescription: nil)
            return
        }

        if !terminalView.isUsingMetalRenderer && !metalActivationAttempted {
            metalActivationAttempted = true
            do {
                try terminalView.setUseMetal(true)
            } catch {
                metalUnavailable = true
                enforceClearBacking()
                publishRendererDiagnostics(
                    backend: .coreGraphicsFallback,
                    failureDescription: String(describing: error)
                )
                return
            }
        }

        if !terminalView.isUsingMetalRenderer { metalUnavailable = true }
        enforceClearBacking()
        publishRendererDiagnostics(
            backend: terminalView.isUsingMetalRenderer ? .metal : .coreGraphicsFallback,
            failureDescription: terminalView.isUsingMetalRenderer
                ? nil
                : "SwiftTerm did not activate its Metal renderer."
        )
        #else
        publishRendererDiagnostics(
            backend: .coreGraphicsFallback,
            failureDescription: "MetalKit is unavailable on this platform."
        )
        #endif
    }

    private func enforceClearBacking() {
        terminalView.isOpaque = false
        terminalView.backgroundColor = .clear
        terminalView.layer.backgroundColor = UIColor.clear.cgColor

        #if canImport(MetalKit)
        for metalView in terminalView.subviews.compactMap({ $0 as? MTKView }) {
            metalView.isOpaque = false
            metalView.backgroundColor = .clear
            metalView.clearColor = MTLClearColorMake(0, 0, 0, 0)
            (metalView.layer as? CAMetalLayer)?.isOpaque = false
        }
        #endif
    }

    private func publishRendererDiagnostics(
        backend: SwiftTermRendererBackend,
        failureDescription: String?
    ) {
        #if canImport(MetalKit)
        let metalViews = terminalView.subviews.compactMap { $0 as? MTKView }
        let rendererBackingIsClear: Bool? = metalViews.isEmpty
            ? nil
            : metalViews.allSatisfy { metalView in
                !metalView.isOpaque
                    && Self.alpha(of: metalView.backgroundColor) == 0
                    && metalView.clearColor.alpha == 0
                    && (metalView.layer as? CAMetalLayer)?.isOpaque == false
            }
        #else
        let rendererBackingIsClear: Bool? = nil
        #endif

        let diagnostics = SwiftTermRendererDiagnostics(
            backend: backend,
            isWindowAttached: terminalView.window != nil,
            hostBackingIsClear: !terminalView.isOpaque
                && Self.alpha(of: terminalView.backgroundColor) == 0
                && Self.alpha(of: terminalView.layer.backgroundColor) == 0
                && Self.alpha(of: terminalView.nativeBackgroundColor) == 0,
            rendererBackingIsClear: rendererBackingIsClear,
            failureDescription: failureDescription
        )
        #if os(visionOS)
        if diagnostics.backend != rendererDiagnostics.backend {
            TerminalSelectionDiagnostics.record?("renderer \(diagnostics.backend.rawValue)" + (failureDescription.map { " (\($0))" } ?? ""))
        }
        #endif
        rendererDiagnostics = diagnostics
        onRendererDiagnostics(diagnostics)
    }

    private static func alpha(of color: UIColor?) -> CGFloat {
        color?.cgColor.alpha ?? 0
    }

    private static func alpha(of color: CGColor?) -> CGFloat {
        color?.alpha ?? 0
    }

    /// The theme last applied: what a program's OSC 110 or 111 asks back (`TerminalColorReset`).
    private var appliedTheme: SwiftTermTheme?

    private func restoreThemeColor(text: Bool) {
        guard let appliedTheme else { return }
        if text {
            terminalView.nativeForegroundColor = appliedTheme.nativeText
        } else {
            terminalView.nativeBackgroundColor = appliedTheme.nativeBackground
            enforceClearBacking()
        }
    }

    private func applyTheme(_ theme: SwiftTermTheme) {
        clearBlacks.configure(theme)
        // For tmux to answer with: a session's tmux client takes them from here.
        terminalView.hostModel()?.noteAnsweredColors(theme.answeredColors)
        let fontSize = max(10, theme.fontSize)
        if theme.fontName == "SF Mono" {
            terminalView.font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        } else {
            terminalView.font = UIFont(name: theme.fontName, size: fontSize)
                ?? UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        }
        // Under Scale the grid's size at the font is what is scaled; it may have changed.
        containerView.setNeedsLayout()
        appliedTheme = theme
        terminalView.nativeForegroundColor = theme.nativeText
        terminalView.nativeBackgroundColor = theme.nativeBackground
        enforceClearBacking()
        terminalView.caretColor = UIColor(
            red: theme.cursor.red,
            green: theme.cursor.green,
            blue: theme.cursor.blue,
            alpha: 1
        )
        terminalView.selectedTextBackgroundColor = UIColor(
            red: theme.selection.red,
            green: theme.selection.green,
            blue: theme.selection.blue,
            alpha: theme.selection.alpha
        )
        if theme.ansiColors.count == 16 {
            terminalView.installColors(theme.ansiColors.map { color in
                SwiftTerm.Color(
                    red: Self.terminalColorComponent(color.red),
                    green: Self.terminalColorComponent(color.green),
                    blue: Self.terminalColorComponent(color.blue)
                )
            })
        }
    }

    private func applyConfiguredCaretTheme() {
        guard let theme = configuredTheme else { return }
        terminalView.caretColor = UIColor(
            red: theme.cursor.red,
            green: theme.cursor.green,
            blue: theme.cursor.blue,
            alpha: 1
        )
    }

    private static func terminalColorComponent(_ component: Double) -> UInt16 {
        UInt16((min(1, max(0, component)) * Double(UInt16.max)).rounded())
    }

    private func applyRuntimeSettings(_ settings: SwiftTermRuntimeSettings) {
        let normalizedStyle = settings.cursorStyle.lowercased()
        let cursorStyle: CursorStyle
        switch (normalizedStyle, settings.blinkingCursor) {
        case ("underline", true): cursorStyle = .blinkUnderline
        case ("underline", false): cursorStyle = .steadyUnderline
        case ("bar", true): cursorStyle = .blinkBar
        case ("bar", false): cursorStyle = .steadyBar
        case (_, true): cursorStyle = .blinkBlock
        case (_, false): cursorStyle = .steadyBlock
        }

        let terminal = terminalView.getTerminal()
        terminal.setCursorStyle(cursorStyle)
        terminal.changeScrollback(settings.scrollbackLines)
        terminalView.optionAsMetaKey = settings.optionAsMetaKey
        #if os(visionOS)
        terminalView.pathPreviewer.mode = settings.pathPreviews
        #endif
    }
}

/// The view SwiftUI holds for a terminal; the engine's view goes inside it, filling it. The
/// engine's view can arrive a turn later (see `makeUIView`) and moves between hosts as SwiftUI
/// rebuilds them, so it is never itself the view SwiftUI made.
@MainActor
private final class TerminalRendererHostView: UIView {
    init() {
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func install(_ view: UIView) {
        guard view.superview !== self else { return }
        view.frame = bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(view)
    }
}

public struct SwiftTermHostView: UIViewRepresentable {
    /// The terminal view's own corner: none on iPhone, and none on Vision Pro, where its rows sit
    /// square inside the canvas's corner (owner, 2026-10-10: "the inner radius on the terminal
    /// itself... remove that radius all together"); iPad keeps its 18.
    static var terminalViewCornerRadius: CGFloat {
        #if os(visionOS)
        0
        #else
        UIDevice.current.userInterfaceIdiom == .phone ? 0 : 18
        #endif
    }

    @ObservedObject var model: SwiftTermHostModel
    let theme: SwiftTermTheme
    let runtimeSettings: SwiftTermRuntimeSettings
    let allowsFocusOwnership: Bool
    let onSendData: (Data) -> Void
    let onResize: (Int, Int) -> Void
    let onTitleChanged: (String) -> Void
    let onBell: () -> Void

    public init(
        model: SwiftTermHostModel,
        theme: SwiftTermTheme,
        runtimeSettings: SwiftTermRuntimeSettings,
        allowsFocusOwnership: Bool = true,
        onSendData: @escaping (Data) -> Void,
        onResize: @escaping (Int, Int) -> Void,
        onTitleChanged: @escaping (String) -> Void = { _ in },
        onBell: @escaping () -> Void = {}
    ) {
        self.model = model
        self.theme = theme
        self.runtimeSettings = runtimeSettings
        self.allowsFocusOwnership = allowsFocusOwnership
        self.onSendData = onSendData
        self.onResize = onResize
        self.onTitleChanged = onTitleChanged
        self.onBell = onBell
    }

    public func makeCoordinator() -> Coordinator {
        if let coordinator = model.retainedDelegate(as: Coordinator.self) {
            coordinator.update(
                model: model,
                onSendData: onSendData,
                onResize: onResize,
                onTitleChanged: onTitleChanged,
                onBell: onBell
            )
            return coordinator
        }
        return Coordinator(
            model: model,
            onSendData: onSendData,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onBell: onBell
        )
    }

    public func makeUIView(context: Context) -> UIView {
        model.setFocusOwnershipAllowed(allowsFocusOwnership)
        context.coordinator.update(
            model: model,
            onSendData: onSendData,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onBell: onBell
        )
        context.coordinator.lastTheme = theme
        context.coordinator.lastRuntimeSettings = runtimeSettings
        let host = TerminalRendererHostView()
        if let engine = model.retainedRenderer() {
            #if os(visionOS)
            // **A terminal moving in from another window is installed after this update too**
            // (W15, 2026-10-09). Its view is still in the other window's host; taking it into
            // this one inside SwiftUI's layout moves a view with a keyboard accessory between
            // scenes, which is the focus change the headset's layout crash came from (rule 64).
            if engine.hostView.window != nil {
                let model = model
                DispatchQueue.main.async { [weak host, weak coordinator = context.coordinator] in
                    guard let host, let coordinator, let engine = model.retainedRenderer() else { return }
                    Self.install(engine, in: host, model: model, coordinator: coordinator)
                }
                return host
            }
            #endif
            Self.install(engine, in: host, model: model, coordinator: context.coordinator)
            return host
        }
        // **SwiftTerm's views are built after this update, never inside it** (W10, 2026-10-08).
        // Vision Pro's SwiftUI makes this view from inside its 3D stack layout. SwiftTerm's view
        // builds a keyboard accessory (a `UIInputView`); the first in a window makes UIKit create
        // the scene's text-effects window, whose focus update re-enters SwiftUI's view graph while
        // that stack layout still runs — leaving it with freed children, the headset's crashes in
        // `StackLayout` and `HVStack.updateCache`. Output arriving meanwhile is queued by the model.
        let model = model
        DispatchQueue.main.async { [weak host, weak coordinator = context.coordinator] in
            guard let host, let coordinator else { return }
            let engine = model.retainedRenderer() ?? Self.makeEngine(model: model, delegate: coordinator)
            Self.install(engine, in: host, model: model, coordinator: coordinator)
        }
        return host
    }

    /// Puts the engine's view in `host`, configured with the latest theme the view was given.
    private static func install(
        _ engine: any TerminalEngine,
        in host: TerminalRendererHostView,
        model: SwiftTermHostModel,
        coordinator: Coordinator
    ) {
        engine.updateDelegate(coordinator)
        if let theme = coordinator.lastTheme, let runtimeSettings = coordinator.lastRuntimeSettings {
            engine.configure(theme: theme, runtimeSettings: runtimeSettings)
        }
        host.install(engine.hostView)
        model.attach(engine, delegateOwner: coordinator)
    }

    public func updateUIView(_ uiView: UIView, context: Context) {
        model.setFocusOwnershipAllowed(allowsFocusOwnership)
        context.coordinator.update(
            model: model,
            onSendData: onSendData,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onBell: onBell
        )
        let cornerRadius = SwiftTermHostView.terminalViewCornerRadius
        if uiView.layer.cornerRadius != cornerRadius {
            uiView.layer.cornerRadius = cornerRadius
        }
        if !uiView.layer.masksToBounds {
            uiView.layer.masksToBounds = true
        }
        guard let engine = model.retainedRenderer() else {
            // Not built yet: the build after this update configures it with these.
            context.coordinator.lastTheme = theme
            context.coordinator.lastRuntimeSettings = runtimeSettings
            return
        }
        guard engine.hostView.superview === uiView else { return }
        engine.updateDelegate(context.coordinator)
        var needsConfiguration = false
        if context.coordinator.lastTheme != theme {
            context.coordinator.lastTheme = theme
            needsConfiguration = true
        }
        if context.coordinator.lastRuntimeSettings != runtimeSettings {
            context.coordinator.lastRuntimeSettings = runtimeSettings
            needsConfiguration = true
        }
        if needsConfiguration {
            engine.configure(theme: theme, runtimeSettings: runtimeSettings)
        }
        model.attach(engine, delegateOwner: context.coordinator)
    }

    public static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.prepareForDismantle()
    }

    private static func makeEngine(model: SwiftTermHostModel, delegate: Coordinator) -> any TerminalEngine {
        let engine = SwiftTermEngine(
            delegate: delegate,
            onPasteRequest: { [weak model] text, bracketed in
                model?.requestPaste(text, bracketed: bracketed)
            },
            onPasteData: { [weak delegate] data in
                delegate?.sendPasteData(data)
            },
            onRendererDiagnostics: { [weak model] diagnostics in
                DispatchQueue.main.async { [weak model] in
                    model?.updateRendererDiagnostics(diagnostics)
                }
            },
            onOSC52Decision: { [weak model] decision in
                model?.recordOSC52Decision(decision)
            },
            onDismissKeyboard: { [weak model] in
                model?.dismissInputFocus()
            },
            onKeyboardAccessoryShown: { [weak model] shown in
                model?.keyboardAccessoryMoved(shown: shown)
            },
            alternateScreenScroll: { [weak model] in model?.onAlternateScreenScroll },
            hostModel: { [weak model] in model }
        )
        // Dismiss an active edit menu on any tap. The eye+hand input model can
        // otherwise leave it visible after the selection interaction ends.
        let dismissMenuTap = UITapGestureRecognizer(
            target: delegate,
            action: #selector(Coordinator.dismissEditMenu(_:))
        )
        dismissMenuTap.cancelsTouchesInView = false
        engine.hostView.addGestureRecognizer(dismissMenuTap)
        return engine
    }

    @MainActor
    public final class Coordinator: NSObject, @preconcurrency TerminalViewDelegate {
        private weak var model: SwiftTermHostModel?
        private var onSendData: (Data) -> Void
        private var onResize: (Int, Int) -> Void
        private var onTitleChanged: (String) -> Void
        private var onBell: () -> Void
        fileprivate var lastTheme: SwiftTermTheme?
        fileprivate var lastRuntimeSettings: SwiftTermRuntimeSettings?

        init(
            model: SwiftTermHostModel,
            onSendData: @escaping (Data) -> Void,
            onResize: @escaping (Int, Int) -> Void,
            onTitleChanged: @escaping (String) -> Void,
            onBell: @escaping () -> Void
        ) {
            self.model = model
            self.onSendData = onSendData
            self.onResize = onResize
            self.onTitleChanged = onTitleChanged
            self.onBell = onBell
        }

        fileprivate func update(
            model: SwiftTermHostModel,
            onSendData: @escaping (Data) -> Void,
            onResize: @escaping (Int, Int) -> Void,
            onTitleChanged: @escaping (String) -> Void,
            onBell: @escaping () -> Void
        ) {
            self.model = model
            self.onSendData = onSendData
            self.onResize = onResize
            self.onTitleChanged = onTitleChanged
            self.onBell = onBell
        }

        fileprivate func prepareForDismantle() {
            model?.dismissInputFocus()
        }

        fileprivate func sendPasteData(_ data: Data) {
            onSendData(data)
        }

        @objc @MainActor func dismissEditMenu(_ sender: UITapGestureRecognizer) {
            sender.view?.interactions
                .compactMap { $0 as? UIEditMenuInteraction }
                .forEach { $0.dismissMenu() }
        }

        public func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            #if DEBUG
            TerminalHardwareKeyContainerView.markGridForUITests(source, columns: newCols, rows: newRows)
            #endif
            #if os(iOS)
            // Sizes only, in the diagnostics file: a phone with a hardware keyboard sized a tmux window it shared
            // with the Mac to 108×4 (2026-12-01), and the phone's system log keeps nothing that says why.
            let keyboard = source.keyboardLayoutGuide.layoutFrame.height
            TerminalSelectionDiagnostics.record?("""
                grid \(newCols)x\(newRows) view \(Int(source.bounds.width))x\(Int(source.bounds.height)) \
                window \(Int(source.window?.bounds.width ?? 0))x\(Int(source.window?.bounds.height ?? 0)) \
                keyboard \(Int(keyboard)) responder \(source.isFirstResponder) \
                accessory \(source.inputAccessoryView != nil)
                """)
            #endif
            // What VoiceOver reads is the lines on screen, and a new grid breaks them differently:
            // it kept the old size's lines until the next output (a larger text size, a rotation).
            model?.retainedRenderer()?.refreshAccessibilityViewport()
            // Under Scale (D75) the host hears only the kept grid.
            if let kept = model?.keptGrid, !kept.keeps(columns: newCols, rows: newRows) { return }
            onResize(newCols, newRows)
        }

        public func setTerminalTitle(source: TerminalView, title: String) {
            Task { @MainActor [weak model] in model?.updateTerminalTitle(title) }
            onTitleChanged(title)
        }

        public func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
            Task { @MainActor [weak model] in
                model?.updateCurrentDirectory(directory)
            }
        }

        public func send(source: TerminalView, data: ArraySlice<UInt8>) {
            // An answer to the program's query: tmux has answered it already (control mode, D83).
            let answering = model?.retainedRenderer()?.isFeedingOutput == true
            if let model, model.isTmuxControlClient, answering { return }
            // A key that takes the grey suggestion types the suggestion instead (D102); either way the line typed
            // is followed. An answer to a program's query, read with its output, is no key.
            let bytes = answering ? Array(data) : (model?.typeAheadOutgoing(Array(data)) ?? Array(data))
            model?.retainedRenderer()?.recordInput(byteCount: bytes.count)
            #if os(visionOS)
            if let model { TerminalRefreshCounts.shared.noteKeySent(to: ObjectIdentifier(model)) }
            #endif
            onSendData(Data(bytes))
        }

        public func scrolled(source: TerminalView, position: Double) {
            // Not at each line output scrolls: the engine refreshes once the chunk is read.
            if let renderer = model?.retainedRenderer(), !renderer.isFeedingOutput {
                renderer.refreshAccessibilityViewport()
            }
            Task { @MainActor [weak model] in
                model?.updateScrollPosition(position)
            }
        }

        public func requestOpenLink(source: TerminalView, link: String, params: [String : String]) {
            // Remote OSC data can request review, but only the app-owned host
            // UI may authorize navigation and call UIApplication.open.
            Task { @MainActor [weak model] in
                model?.requestExternalLink(link)
            }
        }
        public func bell(source: TerminalView) {
            // Kept with the terminal, for its tab, its orb and its card (`TerminalBellNotice`).
            model?.bellNotice.ring()
            onBell()
        }
        public func clipboardCopy(source: TerminalView, content: Data) {
            // Backstop only: the engine's OSC 52 override denies requests
            // before SwiftTerm decodes content or reaches this delegate.
        }
        public func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {
            // Record bounded metadata only. Remote file payloads are never
            // retained or persisted by the semantic event stream.
            let kind = SwiftTermITermContentPolicy.semanticEventKind(for: content)
            Task { @MainActor [weak model] in
                model?.recordITermEvent(kind)
            }
        }
        public func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
            #if os(visionOS)
            // Only an update's own report, its range not yet cleared, comes before a repaint; a
            // cursor's move alone reports with no range.
            if let view = source as? ReviewingTerminalView, source.getTerminal().getUpdateRange() != nil {
                view.changedRows = (startY, endY)
            }
            #endif
            #if os(iOS)
            // Output came or the cursor moved: under iOS's keyboard the drawing follows the cursor's row.
            (source.superview?.superview as? TerminalHardwareKeyContainerView)?.followCursorUnderKeyboard()
            #endif
            Task { @MainActor [weak model] in
                model?.recordDisplayRange(startY: startY, endY: endY)
            }
        }
    }
}
#elseif canImport(AppKit)
@MainActor
private protocol TerminalEngine: AnyObject {
    var identity: ObjectIdentifier { get }
    var hostView: NSView { get }
    var isLikelyRunningInteractiveProgram: Bool { get }
    var isComposingText: Bool { get }
    var rendererDiagnostics: SwiftTermRendererDiagnostics { get }
    var performanceDiagnostics: SwiftTermPerformanceDiagnostics { get }

    func configure(theme: SwiftTermTheme, runtimeSettings: SwiftTermRuntimeSettings)
    func updateDelegate(_ delegate: TerminalViewDelegate)
    func receive(_ data: Data)
    /// True while output is being read: what the terminal sends then answers the program.
    var isFeedingOutput: Bool { get }
    func recordInput(byteCount: Int)
    func focusIfActive() -> Bool
    func resignFocus()
    func refreshAccessibilityViewport()
    func visibleText(lastNLines: Int) -> [String]
    /// The rows on screen now, and one cell's size, for the diagram marks (`TerminalDiagramFinder`).
    func screenRows() -> [SwiftTermScreenRow]
    /// What the live screen says, for whether output did anything (`SwiftTermBufferText.activityFingerprint`).
    func activityFingerprint() -> Int
    /// The live screen's rows as text, top to bottom (agent tabs, phase 1e: `TerminalScreenRules`).
    func liveScreenRows() -> [String]
    /// Every row kept, the scrollback and then the live screen, oldest first (AppleScript's `history`).
    func historyRows() -> [String]
    var screenCellSize: CGSize? { get }
    func find(_ term: String, towardOlder: Bool) -> SwiftTermFindResult
    func clearSearch()
    var selectedFindLine: String? { get }
    func commitPaste(_ text: String, bracketed: Bool)
    func fitHostWindow(columns: Int, rows: Int) -> Bool
    /// Whether the program in the terminal asked for bracketed paste.
    var isBracketedPasteMode: Bool { get }
    /// D75: Scale on or off (`SwiftTermHostModel.setScaling`), and the grid it keeps.
    func setScaling(_ enabled: Bool)
    var keptGrid: SwiftTermScaledGrid? { get }
    /// The rows and columns SwiftTerm has now.
    var currentGrid: (columns: Int, rows: Int) { get }
    /// Under Scale, the window resized by `factor`, or to the font's own size for nil.
    func zoomWindow(by factor: CGFloat?) -> Bool
    var onScaledGridChange: ((SwiftTermScaledGrid?) -> Void)? { get set }
    /// The grid to show a tmux pane at (`TmuxControlAction.showGrid`): another client's while it
    /// has the window, the space past it dotted; the terminal's own frame either way.
    func showTmuxGrid(columns: Int, rows: Int, own: Bool)
    /// Type-ahead (D102): the shell's prompt, followed as output is read. Made with the terminal, before
    /// any output, so the first prompt's marks are seen.
    var promptTracker: TerminalPromptTracker { get }
    /// Agent tabs (phase 1): what the program says it is doing (OSC 7501), heard as output is read.
    var programStatusReader: TerminalProgramStatusReader { get }
    /// An answer to the program's own question, sent after the fact: where tmux stands between, the answer the
    /// terminal made as the question was read was dropped. Straight to the program, never as typing. Nothing where no
    /// tmux stands between (the terminal answered in time).
    func answerProgram(_ text: String)
    /// After each chunk of output has been read.
    var onOutputRead: (() -> Void)? { get set }
    /// The grey text after the cursor; nil hides it.
    func showTypeAheadGhost(_ text: String?, columnsLeft: Int)
    /// Types `text` as if keyed: a suggestion's chip.
    func typeText(_ text: String)
}

@MainActor
private func fitMacTerminalHostWindow(
    _ terminalView: TerminalView,
    columns: Int,
    rows: Int
) -> Bool {
    guard columns > 0,
          rows > 0,
          let window = terminalView.window,
          window.styleMask.contains(.resizable),
          !window.styleMask.contains(.fullScreen),
          terminalView.frame.width > 0,
          terminalView.frame.height > 0 else { return false }

    let terminal = terminalView.getTerminal()
    let currentColumns = max(1, terminal.cols)
    let currentRows = max(1, terminal.rows)
    guard currentColumns != columns || currentRows != rows else { return false }

    let optimalFrame = terminalView.getOptimalFrameSize()
    let scrollerWidth = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
    let cellWidth = (optimalFrame.width - scrollerWidth) / CGFloat(currentColumns)
    let cellHeight = optimalFrame.height / CGFloat(currentRows)
    guard cellWidth.isFinite,
          cellHeight.isFinite,
          cellWidth > 0,
          cellHeight > 0 else { return false }

    let targetTerminalSize = NSSize(
        width: cellWidth * CGFloat(columns) + scrollerWidth,
        height: cellHeight * CGFloat(rows)
    )
    let widthDelta = targetTerminalSize.width - terminalView.frame.width
    let heightDelta = targetTerminalSize.height - terminalView.frame.height
    guard abs(widthDelta) >= 0.5 || abs(heightDelta) >= 0.5 else { return false }

    let currentFrame = window.frame
    var targetFrame = NSRect(
        x: currentFrame.minX,
        y: currentFrame.maxY - (currentFrame.height + heightDelta),
        width: currentFrame.width + widthDelta,
        height: currentFrame.height + heightDelta
    )

    if let visibleFrame = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
        targetFrame.size.width = min(
            visibleFrame.width,
            max(window.minSize.width, targetFrame.width)
        )
        targetFrame.size.height = min(
            visibleFrame.height,
            max(window.minSize.height, targetFrame.height)
        )
        targetFrame.origin.x = min(
            max(targetFrame.minX, visibleFrame.minX),
            visibleFrame.maxX - targetFrame.width
        )
        targetFrame.origin.y = min(
            max(targetFrame.minY, visibleFrame.minY),
            visibleFrame.maxY - targetFrame.height
        )
    }

    window.setFrame(targetFrame, display: true, animate: false)
    window.contentView?.layoutSubtreeIfNeeded()
    return true
}

@MainActor
private final class ReviewingMacTerminalView: TerminalView, MacTerminalHistoryHolding, MacTerminalModelHolding, MacTerminalPreviewHolding {
    var onPasteRequest: ((String, Bool) -> Void)?
    var onWindowAttachmentChanged: (() -> Void)?

    // Select All over a program's history (`MacTerminalContextMenu.selectAll`).
    var heldSelection: String?
    var historyRead: Task<Void, Never>?
    var fullHistoryProvider: () -> (@MainActor () async -> String?)? = { nil }
    var fullHistory: (@MainActor () async -> String?)? { fullHistoryProvider() }
    // A link's actions in the menu (`MacTerminalContextMenu`): the model the view draws.
    var hostModelProvider: () -> SwiftTermHostModel? = { nil }
    var hostModel: SwiftTermHostModel? { hostModelProvider() }
    // Quick Look on a path (`MacTerminalPathPreviewer`), owned by the engine.
    weak var pathPreviewer: MacTerminalPathPreviewer?

    // ⌘A: SwiftTerm's Select All can't be overridden from here, so its key is taken first.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, MacTerminalContextMenu.isSelectAll(event) {
            MacTerminalContextMenu.selectAll(in: self)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    // ⌘C after a program that has the mouse copied a drag by itself (`MacProgramCopy`, 2026-11-23).
    let programCopy = MacProgramCopy()

    override func mouseDown(with event: NSEvent) {
        dropHeldSelection()
        programCopy.forget()
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        programCopy.released(programHadMouse: MacProgramCopy.programHasMouse(self, event: event))
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(copy(_:)), standsForProgramCopy { return true }
        return super.validateUserInterfaceItem(item)
    }

    /// No selection of the terminal's, and the clipboard holds what the program copied: ⌘C is done already.
    private var standsForProgramCopy: Bool {
        heldSelection == nil && !selection.active && programCopy.holdsProgramCopy
    }

    override func copy(_ sender: Any) {
        if let heldSelection {
            MacTerminalContextMenu.copy(heldSelection, to: MacTerminalContextMenu.copyPasteboard)
        } else if standsForProgramCopy {
            return
        } else {
            super.copy(sender)
        }
    }

    override var isOpaque: Bool { false }
    // Window chrome may drag, but terminal gestures belong to selection and
    // remote mouse reporting, including on a transparent terminal canvas.
    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowAttachmentChanged?()
        watchKeyWindow()
    }

    /// Its window made the key one with this terminal holding the keyboard: a tmux session it shows
    /// is sized to it (`SwiftTermHostModel.onTerminalFocused`). SwiftTerm's own first-responder
    /// changes can't be overridden here; a pane's focus comes through the model's `focus`.
    private weak var observedWindow: NSWindow?

    private func watchKeyWindow() {
        if let observedWindow {
            NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: observedWindow)
        }
        observedWindow = window
        guard let window else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(windowBecameKey),
                                               name: NSWindow.didBecomeKeyNotification, object: window)
    }

    @objc private func windowBecameKey() {
        guard window?.firstResponder === self else { return }
        hostModelProvider()?.onTerminalFocused?()
    }

    override func paste(_ sender: Any) {
        // A picture alone on the clipboard goes where a dropped one goes (the terminal capability's `pasteFiles`,
        // 2026-11-06): ⌘V read text alone, and a screenshot pasted nothing.
        if hostModelProvider()?.pasteFiles?() == true { return }
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return }
        onPasteRequest?(text, getTerminal().bracketedPasteMode)
    }

    // The contextual menu, and the selection handed to Services (`MacTerminalContextMenu`).
    override func menu(for event: NSEvent) -> NSMenu? {
        MacTerminalContextMenu.menu(for: self, event: event)
    }

    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? {
        MacTerminalContextMenu.servesSelection(of: self, sendType: sendType, returnType: returnType)
            ? self : super.validRequestor(forSendType: sendType, returnType: returnType)
    }
}

// AppKit asks for the selection on the main thread, from the Services menu.
extension ReviewingMacTerminalView: @preconcurrency NSServicesMenuRequestor {
    func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        MacTerminalContextMenu.writeSelection(of: self, to: pboard, types: types)
    }
}

@MainActor
private final class MacSwiftTermEngine: TerminalEngine {
    /// Black backgrounds show the glass (`TerminalClearBlacks`).
    private var clearBlacks = TerminalClearBlacks()
    var isBracketedPasteMode: Bool { terminalView.getTerminal().bracketedPasteMode }

    private(set) var isFeedingOutput = false

    let terminalView: ReviewingMacTerminalView
    private let onPasteData: (Data) -> Void
    private let onRendererDiagnostics: (SwiftTermRendererDiagnostics) -> Void
    private let onOSC52Decision: (SwiftTermOSC52Decision) -> Void
    private let performanceClock = ContinuousClock()
    private(set) var rendererDiagnostics = SwiftTermRendererDiagnostics.awaitingWindow
    private(set) var performanceDiagnostics = SwiftTermPerformanceDiagnostics()
    private var scrollWatcher: MacAlternateScreenScrollWatcher?
    private var pathPreviewer: MacTerminalPathPreviewer?
    let promptTracker: TerminalPromptTracker
    let programStatusReader: TerminalProgramStatusReader
    var onOutputRead: (() -> Void)?

    init(
        delegate: TerminalViewDelegate,
        onPasteRequest: @escaping (String, Bool) -> Void,
        onPasteData: @escaping (Data) -> Void,
        onRendererDiagnostics: @escaping (SwiftTermRendererDiagnostics) -> Void,
        onOSC52Decision: @escaping (SwiftTermOSC52Decision) -> Void,
        alternateScreenScroll: @escaping () -> (@MainActor (CGFloat, Bool) -> Bool)? = { nil },
        fullHistory: @escaping () -> (@MainActor () async -> String?)? = { nil },
        hostModel: @escaping () -> SwiftTermHostModel? = { nil }
    ) {
        terminalView = ReviewingMacTerminalView(frame: .zero)
        promptTracker = TerminalPromptTracker(terminal: terminalView.getTerminal())
        programStatusReader = TerminalProgramStatusReader(terminal: terminalView.getTerminal())
        scrollWatcher = MacAlternateScreenScrollWatcher(view: terminalView, handler: alternateScreenScroll)
        terminalView.fullHistoryProvider = fullHistory
        terminalView.hostModelProvider = hostModel
        pathPreviewer = MacTerminalPathPreviewer(view: terminalView, model: hostModel)
        terminalView.pathPreviewer = pathPreviewer
        self.onPasteData = onPasteData
        self.onRendererDiagnostics = onRendererDiagnostics
        self.onOSC52Decision = onOSC52Decision
        terminalView.terminalDelegate = delegate
        terminalView.onPasteRequest = onPasteRequest
        terminalView.notifyUpdateChanges = true
        terminalView.wantsLayer = true
        terminalView.layer?.backgroundColor = NSColor.clear.cgColor
        terminalView.setAccessibilityElement(true)
        terminalView.setAccessibilityLabel("Terminal")
        terminalView.setAccessibilityHelp("Interactive terminal input and output")
        terminalView.onWindowAttachmentChanged = { [weak self] in
            self?.publishRendererDiagnostics()
        }
        terminalView.getTerminal().parser.oscHandlers[52] = { [weak self] request in
            guard let self else { return }
            self.onOSC52Decision(SwiftTermOSC52Policy.evaluate(request))
        }
        TerminalColorReset.install(on: terminalView.getTerminal()) { [weak self] text in self?.restoreThemeColor(text: text) }
    }

    /// The theme last applied: what a program's OSC 110 or 111 asks back (`TerminalColorReset`).
    private var appliedTheme: SwiftTermTheme?

    private func restoreThemeColor(text: Bool) {
        guard let appliedTheme else { return }
        if text {
            terminalView.nativeForegroundColor = appliedTheme.nativeText
        } else {
            terminalView.nativeBackgroundColor = appliedTheme.nativeBackground
            terminalView.layer?.backgroundColor = NSColor.clear.cgColor
        }
    }

    var identity: ObjectIdentifier { ObjectIdentifier(terminalView) }
    var hostView: NSView { scaleView }
    var isLikelyRunningInteractiveProgram: Bool {
        terminalView.getTerminal().isCurrentBufferAlternate
    }
    var isComposingText: Bool { terminalView.hasMarkedText() }

    /// The terminal's place in its pane: filled under Resize, scaled under Scale (D75).
    private lazy var scaleView = MacTerminalScaleView(terminalView: terminalView)
    func setScaling(_ enabled: Bool) { scaleView.setScaling(enabled) }
    func zoomWindow(by factor: CGFloat?) -> Bool { scaleView.zoomWindow(by: factor) }
    func showTmuxGrid(columns: Int, rows: Int, own: Bool) {
        // The grid alone: SwiftTerm fits it to its frame again only when the frame changes, and its
        // own size goes on to tmux then.
        let terminal = terminalView.getTerminal()
        if terminal.cols != columns || terminal.rows != rows {
            terminal.resize(cols: columns, rows: rows)
            terminalView.needsDisplay = true
        }
        scaleView.markTmuxGrid(own ? nil : (columns, rows))
    }
    var currentGrid: (columns: Int, rows: Int) { (terminalView.getTerminal().cols, terminalView.getTerminal().rows) }
    var keptGrid: SwiftTermScaledGrid? { scaleView.kept }
    var onScaledGridChange: ((SwiftTermScaledGrid?) -> Void)? {
        get { scaleView.onScaledGridChange }
        set { scaleView.onScaledGridChange = newValue }
    }

    func configure(theme: SwiftTermTheme, runtimeSettings: SwiftTermRuntimeSettings) {
        applyTheme(theme)
        applyRuntimeSettings(runtimeSettings)
        publishRendererDiagnostics()
    }

    func updateDelegate(_ delegate: TerminalViewDelegate) {
        terminalView.terminalDelegate = delegate
    }

    func receive(_ data: Data) {
        let start = performanceClock.now
        let kept = SwiftTermSelectionKeeper.take(from: terminalView)
        isFeedingOutput = true
        terminalView.feed(byteArray: clearBlacks.filter(ArraySlice(data)))
        isFeedingOutput = false
        // Find's hit first: it knows where its own selection went. Any other selection after.
        reapplyFindHit()
        SwiftTermSelectionKeeper.restore(kept, in: terminalView)
        performanceDiagnostics.recordFeed(
            byteCount: data.count,
            duration: start.duration(to: performanceClock.now)
        )
        refreshAccessibilityViewport()
        onOutputRead?()
    }

    func showTypeAheadGhost(_ text: String?, columnsLeft: Int) {
        terminalView.showTypeAheadGhost(text, columnsLeft: columnsLeft)
    }

    /// No tmux stands between: the terminal answered as the question was read.
    func answerProgram(_ text: String) {}

    func typeText(_ text: String) {
        let bytes = Array(text.utf8)
        guard !bytes.isEmpty else { return }
        promptTracker.noteSent(bytes)
        recordInput(byteCount: bytes.count)
        onPasteData(Data(bytes))
    }

    func recordInput(byteCount: Int) {
        performanceDiagnostics.recordInput(byteCount: byteCount)
        terminalView.hostModel?.noteInputActivity()
    }

    func focusIfActive() -> Bool {
        guard let window = terminalView.window, window.isKeyWindow else { return false }
        if window.firstResponder === terminalView { return true }
        guard !isComposingText else { return false }
        return window.makeFirstResponder(terminalView)
    }

    func resignFocus() {
        guard let window = terminalView.window, window.firstResponder === terminalView else { return }
        window.makeFirstResponder(nil)
    }

    func refreshAccessibilityViewport() {
        let value = visibleText(lastNLines: 40).joined(separator: "\n")
        terminalView.setAccessibilityValue(value.isEmpty ? "No visible output" : value)
    }

    func visibleText(lastNLines: Int) -> [String] {
        SwiftTermBufferText.lastLines(lastNLines, of: terminalView.getTerminal())
    }

    func screenRows() -> [SwiftTermScreenRow] {
        SwiftTermBufferText.screenRows(of: terminalView.getTerminal())
    }

    func activityFingerprint() -> Int {
        SwiftTermBufferText.activityFingerprint(of: terminalView.getTerminal())
    }

    func liveScreenRows() -> [String] {
        SwiftTermBufferText.liveRows(of: terminalView.getTerminal())
    }

    func historyRows() -> [String] {
        SwiftTermBufferText.historyRows(of: terminalView.getTerminal())
    }

    var screenCellSize: CGSize? { SwiftTermBufferText.cellSize(of: terminalView) }

    private let findTracker = SwiftTermFindTracker()
    func find(_ term: String, towardOlder: Bool) -> SwiftTermFindResult {
        findTracker.find(term, towardOlder: towardOlder, in: terminalView)
    }
    func clearSearch() { findTracker.clear(in: terminalView) }
    var selectedFindLine: String? { findTracker.selectedLine(in: terminalView) }
    /// After each chunk of output, which clears the selection the hit is drawn with.
    func reapplyFindHit() { findTracker.reapply(in: terminalView) }

    func commitPaste(_ text: String, bracketed: Bool) {
        let data = SwiftTermPastePolicy.framedData(for: text, bracketed: bracketed)
        // Never a key that takes a suggestion: a paste goes as pasted, and the line typed follows it (D102).
        promptTracker.noteSent(Array(data))
        recordInput(byteCount: data.count)
        onPasteData(data)
    }

    func fitHostWindow(columns: Int, rows: Int) -> Bool {
        fitMacTerminalHostWindow(terminalView, columns: columns, rows: rows)
    }

    private func applyTheme(_ theme: SwiftTermTheme) {
        clearBlacks.configure(theme)
        // For tmux to answer with: a session's tmux client takes them from here.
        terminalView.hostModel?.noteAnsweredColors(theme.answeredColors)
        let fontSize = max(10, theme.fontSize)
        terminalView.font = theme.fontName == "SF Mono"
            ? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
            : NSFont(name: theme.fontName, size: fontSize)
                ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        // Under Scale the grid's size at the font is what is scaled; it may have changed.
        scaleView.cellsChanged()
        appliedTheme = theme
        terminalView.nativeForegroundColor = theme.nativeText
        terminalView.nativeBackgroundColor = theme.nativeBackground
        terminalView.caretColor = NSColor(
            srgbRed: theme.cursor.red,
            green: theme.cursor.green,
            blue: theme.cursor.blue,
            alpha: 1
        )
        terminalView.selectedTextBackgroundColor = NSColor(
            srgbRed: theme.selection.red,
            green: theme.selection.green,
            blue: theme.selection.blue,
            alpha: theme.selection.alpha
        )
        terminalView.layer?.backgroundColor = NSColor.clear.cgColor
        if theme.ansiColors.count == 16 {
            terminalView.installColors(theme.ansiColors.map { color in
                SwiftTerm.Color(
                    red: Self.terminalColorComponent(color.red),
                    green: Self.terminalColorComponent(color.green),
                    blue: Self.terminalColorComponent(color.blue)
                )
            })
        }
    }

    private func applyRuntimeSettings(_ settings: SwiftTermRuntimeSettings) {
        let normalizedStyle = settings.cursorStyle.lowercased()
        let cursorStyle: CursorStyle
        switch (normalizedStyle, settings.blinkingCursor) {
        case ("underline", true): cursorStyle = .blinkUnderline
        case ("underline", false): cursorStyle = .steadyUnderline
        case ("bar", true): cursorStyle = .blinkBar
        case ("bar", false): cursorStyle = .steadyBar
        case (_, true): cursorStyle = .blinkBlock
        case (_, false): cursorStyle = .steadyBlock
        }
        terminalView.getTerminal().setCursorStyle(cursorStyle)
        terminalView.changeScrollback(settings.scrollbackLines)
        terminalView.optionAsMetaKey = settings.optionAsMetaKey
        pathPreviewer?.mode = settings.pathPreviews
    }

    private func publishRendererDiagnostics() {
        let diagnostics = SwiftTermRendererDiagnostics(
            backend: .coreGraphicsFallback,
            isWindowAttached: terminalView.window != nil,
            hostBackingIsClear: terminalView.layer?.backgroundColor?.alpha == 0,
            rendererBackingIsClear: true,
            failureDescription: nil
        )
        rendererDiagnostics = diagnostics
        onRendererDiagnostics(diagnostics)
    }

    private static func terminalColorComponent(_ component: Double) -> UInt16 {
        UInt16((min(1, max(0, component)) * Double(UInt16.max)).rounded())
    }
}

public struct SwiftTermHostView: NSViewRepresentable {
    @ObservedObject var model: SwiftTermHostModel
    let theme: SwiftTermTheme
    let runtimeSettings: SwiftTermRuntimeSettings
    let allowsFocusOwnership: Bool
    let onSendData: (Data) -> Void
    let onResize: (Int, Int) -> Void
    let onTitleChanged: (String) -> Void
    let onBell: () -> Void

    public init(
        model: SwiftTermHostModel,
        theme: SwiftTermTheme,
        runtimeSettings: SwiftTermRuntimeSettings,
        allowsFocusOwnership: Bool = true,
        onSendData: @escaping (Data) -> Void,
        onResize: @escaping (Int, Int) -> Void,
        onTitleChanged: @escaping (String) -> Void = { _ in },
        onBell: @escaping () -> Void = {}
    ) {
        self.model = model
        self.theme = theme
        self.runtimeSettings = runtimeSettings
        self.allowsFocusOwnership = allowsFocusOwnership
        self.onSendData = onSendData
        self.onResize = onResize
        self.onTitleChanged = onTitleChanged
        self.onBell = onBell
    }

    public func makeCoordinator() -> Coordinator {
        if let coordinator = model.retainedDelegate(as: Coordinator.self) {
            coordinator.update(
                model: model,
                onSendData: onSendData,
                onResize: onResize,
                onTitleChanged: onTitleChanged,
                onBell: onBell
            )
            return coordinator
        }
        return Coordinator(
            model: model,
            onSendData: onSendData,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onBell: onBell
        )
    }

    public func makeNSView(context: Context) -> NSView {
        model.setFocusOwnershipAllowed(allowsFocusOwnership)
        context.coordinator.update(
            model: model,
            onSendData: onSendData,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onBell: onBell
        )
        let engine = resolveEngine(coordinator: context.coordinator)
        engine.updateDelegate(context.coordinator)
        engine.configure(theme: theme, runtimeSettings: runtimeSettings)
        context.coordinator.lastTheme = theme
        context.coordinator.lastRuntimeSettings = runtimeSettings
        model.attach(engine, delegateOwner: context.coordinator)
        return engine.hostView
    }

    /// Establish the session's sole renderer before its lazy workspace tab is
    /// displayed. Uses the already configured PTY grid; snapshots never resize it.
    public func prepareOffscreen(columns: Int, rows: Int) {
        guard !model.hasRetainedRenderer, columns > 0, rows > 0 else { return }
        model.setFocusOwnershipAllowed(false)
        let coordinator = makeCoordinator()
        let engine = resolveEngine(coordinator: coordinator)
        engine.configure(theme: theme, runtimeSettings: runtimeSettings)
        if let remote = engine as? MacSwiftTermEngine {
            remote.terminalView.getTerminal().resize(cols: columns, rows: rows)
            remote.hostView.setFrameSize(remote.terminalView.getOptimalFrameSize().size)
        }
        coordinator.lastTheme = theme
        coordinator.lastRuntimeSettings = runtimeSettings
        model.attach(engine, delegateOwner: coordinator)
    }

    private func resolveEngine(coordinator: Coordinator) -> any TerminalEngine {
        model.retainedRenderer() ?? MacSwiftTermEngine(
            delegate: coordinator,
            onPasteRequest: { [weak model] text, bracketed in
                model?.requestPaste(text, bracketed: bracketed)
            },
            onPasteData: { [weak coordinator] data in
                coordinator?.sendPasteData(data)
            },
            onRendererDiagnostics: { [weak model] diagnostics in
                model?.updateRendererDiagnostics(diagnostics)
            },
            onOSC52Decision: { [weak model] decision in
                model?.recordOSC52Decision(decision)
            },
            alternateScreenScroll: { [weak model] in model?.onAlternateScreenScroll },
            fullHistory: { [weak model] in model?.onFullHistory },
            hostModel: { [weak model] in model }
        )
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        model.setFocusOwnershipAllowed(allowsFocusOwnership)
        context.coordinator.update(
            model: model,
            onSendData: onSendData,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onBell: onBell
        )
        guard let engine = model.retainedRenderer(), engine.hostView === nsView else { return }
        engine.updateDelegate(context.coordinator)
        if context.coordinator.lastTheme != theme
            || context.coordinator.lastRuntimeSettings != runtimeSettings {
            context.coordinator.lastTheme = theme
            context.coordinator.lastRuntimeSettings = runtimeSettings
            engine.configure(theme: theme, runtimeSettings: runtimeSettings)
        }
        model.attach(engine, delegateOwner: context.coordinator)
    }

    public static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.prepareForDismantle()
    }

    @MainActor
    public final class Coordinator: NSObject, @preconcurrency TerminalViewDelegate {
        private weak var model: SwiftTermHostModel?
        private var onSendData: (Data) -> Void
        private var onResize: (Int, Int) -> Void
        private var onTitleChanged: (String) -> Void
        private var onBell: () -> Void
        fileprivate var lastTheme: SwiftTermTheme?
        fileprivate var lastRuntimeSettings: SwiftTermRuntimeSettings?

        init(
            model: SwiftTermHostModel,
            onSendData: @escaping (Data) -> Void,
            onResize: @escaping (Int, Int) -> Void,
            onTitleChanged: @escaping (String) -> Void,
            onBell: @escaping () -> Void
        ) {
            self.model = model
            self.onSendData = onSendData
            self.onResize = onResize
            self.onTitleChanged = onTitleChanged
            self.onBell = onBell
        }

        fileprivate func update(
            model: SwiftTermHostModel,
            onSendData: @escaping (Data) -> Void,
            onResize: @escaping (Int, Int) -> Void,
            onTitleChanged: @escaping (String) -> Void,
            onBell: @escaping () -> Void
        ) {
            self.model = model
            self.onSendData = onSendData
            self.onResize = onResize
            self.onTitleChanged = onTitleChanged
            self.onBell = onBell
        }

        fileprivate func prepareForDismantle() {
            model?.dismissInputFocus()
        }

        fileprivate func sendPasteData(_ data: Data) {
            model?.onUserInput?()
            onSendData(data)
        }

        public func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            // VoiceOver's lines follow the new grid (see the other coordinator's).
            model?.retainedRenderer()?.refreshAccessibilityViewport()
            // Under Scale (D75) the host hears only the kept grid.
            if let kept = model?.keptGrid, !kept.keeps(columns: newCols, rows: newRows) { return }
            onResize(newCols, newRows)
        }

        public func setTerminalTitle(source: TerminalView, title: String) {
            model?.updateTerminalTitle(title)
            onTitleChanged(title)
        }

        public func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
            model?.updateCurrentDirectory(directory)
        }

        public func send(source: TerminalView, data: ArraySlice<UInt8>) {
            // An answer to the program's query: tmux has answered it already (control mode, D83).
            let answering = model?.retainedRenderer()?.isFeedingOutput == true
            if let model, model.isTmuxControlClient, answering { return }
            // A key that takes the grey suggestion types the suggestion instead (D102); either way the line typed
            // is followed. An answer to a program's query, read with its output, is no key.
            let bytes = answering ? Array(data) : (model?.typeAheadOutgoing(Array(data)) ?? Array(data))
            model?.retainedRenderer()?.recordInput(byteCount: bytes.count)
            // Someone typed, as in a local terminal: an agent's tab is then theirs (D129).
            if !answering, TerminalTypedInput.isTyped(bytes) { model?.onUserInput?() }
            #if os(visionOS)
            if let model { TerminalRefreshCounts.shared.noteKeySent(to: ObjectIdentifier(model)) }
            #endif
            onSendData(Data(bytes))
        }

        public func scrolled(source: TerminalView, position: Double) {
            // Not at each line output scrolls: the engine refreshes once the chunk is read.
            if let renderer = model?.retainedRenderer(), !renderer.isFeedingOutput {
                renderer.refreshAccessibilityViewport()
            }
            Task { @MainActor [weak model] in
                await Task.yield()
                model?.updateScrollPosition(position)
            }
        }

        public func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
            model?.requestExternalLink(link)
        }

        public func bell(source: TerminalView) {
            // Kept with the terminal, for its tab, its orb and its card (`TerminalBellNotice`).
            model?.bellNotice.ring()
            onBell()
        }
        public func clipboardCopy(source: TerminalView, content: Data) {
            // Backstop only: the engine's OSC 52 override denies requests
            // before SwiftTerm decodes content or reaches this delegate.
        }

        public func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {
            model?.recordITermEvent(SwiftTermITermContentPolicy.semanticEventKind(for: content))
        }

        public func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
            model?.recordDisplayRange(startY: startY, endY: endY)
        }
    }
}

/// A local-process launch description that always passes the executable and
/// arguments to `exec` separately. No shell command string is constructed.
public struct SwiftTermLocalProcessConfiguration: Equatable, Sendable {
    public var executable: String
    public var arguments: [String]
    public var environment: [String]?
    public var executableName: String?
    public var currentDirectory: String?
    /// Where the process starts instead when `currentDirectory` is not a folder by the time it
    /// starts: deleted since it was chosen, or on a volume since unmounted. Nil fails the launch,
    /// saying so.
    public var fallbackDirectory: String?
    /// The process is tmux as a control-mode client on pipes (`-C`, D83; `TmuxControlPipe`): its
    /// protocol is read and written by `TmuxControlClient`, and no PTY is opened.
    public var tmuxControl: Bool

    public init(
        executable: String = "/bin/zsh",
        arguments: [String] = ["-l"],
        environment: [String]? = nil,
        executableName: String? = nil,
        currentDirectory: String? = nil,
        fallbackDirectory: String? = nil,
        tmuxControl: Bool = false
    ) {
        self.tmuxControl = tmuxControl
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.executableName = executableName
        self.currentDirectory = currentDirectory
        self.fallbackDirectory = fallbackDirectory
    }

    /// This launch with `fallbackDirectory` in place of a `currentDirectory` that is not a folder
    /// now; unchanged otherwise. Asked as the process starts, so a folder that went between
    /// choosing it and starting there is still caught.
    public func startingInAFolderThatExists(isFolder: (String) -> Bool = Self.isFolder) -> Self {
        guard let currentDirectory, let fallbackDirectory, currentDirectory != fallbackDirectory,
              !isFolder(currentDirectory) else { return self }
        var resolved = self
        resolved.currentDirectory = fallbackDirectory
        return resolved
    }

    public static func isFolder(_ path: String) -> Bool {
        var isDirectory = ObjCBool(false)
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    fileprivate var validationFailure: String? {
        guard !executable.isEmpty, executable.hasPrefix("/") else {
            return "The local terminal executable must be an absolute path."
        }
        guard !Self.containsNullByte(executable),
              !arguments.contains(where: Self.containsNullByte),
              executableName.map({ !$0.isEmpty && !Self.containsNullByte($0) }) ?? true,
              currentDirectory.map({ $0.hasPrefix("/") && !Self.containsNullByte($0) }) ?? true,
              fallbackDirectory.map({ $0.hasPrefix("/") && !Self.containsNullByte($0) }) ?? true else {
            return "The local terminal launch configuration contains an invalid path or argument."
        }
        if let environmentFailure = Self.environmentValidationFailure(environment) {
            return environmentFailure
        }
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            return "The local terminal executable does not exist or is not executable."
        }
        if let currentDirectory {
            var isDirectory = ObjCBool(false)
            guard FileManager.default.fileExists(atPath: currentDirectory, isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                return "The local terminal working directory does not exist or is not a directory."
            }
        }
        return nil
    }

    private static func containsNullByte(_ value: String) -> Bool {
        value.utf8.contains(0)
    }

    private static func environmentValidationFailure(_ environment: [String]?) -> String? {
        guard let environment else { return nil }
        var names = Set<Substring>()
        for entry in environment {
            guard !containsNullByte(entry),
                  let separator = entry.firstIndex(of: "="),
                  separator != entry.startIndex else {
                return "Each local terminal environment entry must use a non-empty NAME=value form."
            }
            let name = entry[..<separator]
            guard names.insert(name).inserted else {
                return "The local terminal environment contains a duplicate variable named \(name)."
            }
        }
        return nil
    }
}

@MainActor
private protocol SwiftTermLocalProcessControlling: AnyObject {
    func focusLocalProcess()
    func terminateLocalProcess()
    @discardableResult
    func restartLocalProcess(_ configuration: SwiftTermLocalProcessConfiguration) -> Bool
    @discardableResult
    func sendLocalCommand(_ command: String) -> Bool
    func clearLocalDisplay()
    func toggleLocalProcessFullScreen()
}

/// Observable lifecycle state for a local SwiftTerm process. The controller is
/// weak so retaining this model never keeps a window or shell process alive.
@MainActor
public final class SwiftTermLocalProcessState: ObservableObject {
    @Published public private(set) var isRunning = false
    @Published public private(set) var terminalTitle: String?
    @Published public private(set) var currentDirectory: String?
    @Published public private(set) var exitCode: Int32?
    @Published public private(set) var launchError: String?
    /// The process ran and has ended, its status known (`exitCode`) or not.
    @Published public private(set) var hasExited = false

    private weak var controller: (any SwiftTermLocalProcessControlling)?

    public init() {}

    public func focus() {
        controller?.focusLocalProcess()
    }

    public func terminate() {
        controller?.terminateLocalProcess()
    }

    /// Relaunches the configured local process in the existing terminal after
    /// the prior child has exited. A running process is never replaced.
    @discardableResult
    public func restart(_ configuration: SwiftTermLocalProcessConfiguration) -> Bool {
        controller?.restartLocalProcess(configuration) ?? false
    }

    /// Sends the exact command bytes followed by a carriage return to the
    /// existing PTY. This never invokes a second shell or constructs a
    /// `shell -c` command line; the running interactive process receives the
    /// same input it would receive from the keyboard.
    @discardableResult
    public func sendCommand(_ command: String) -> Bool {
        controller?.sendLocalCommand(command) ?? false
    }

    /// Clears only the local terminal emulator's display and scrollback. The
    /// shell process, working directory, environment, and PTY remain intact.
    public func clearDisplay() {
        controller?.clearLocalDisplay()
    }

    /// Toggles full screen on the NSWindow that owns this PTY, avoiding global
    /// key-window routing when several terminal windows are open.
    public func toggleFullScreen() {
        controller?.toggleLocalProcessFullScreen()
    }

    fileprivate func attach(_ controller: any SwiftTermLocalProcessControlling) {
        self.controller = controller
    }

    func beganRunning(currentDirectory: String?) {
        isRunning = true
        exitCode = nil
        hasExited = false
        launchError = nil
        terminalTitle = nil
        self.currentDirectory = currentDirectory
    }

    fileprivate func failedToLaunch(_ message: String) {
        isRunning = false
        exitCode = nil
        hasExited = false
        launchError = message
    }

    func processTerminated(exitCode: Int32?) {
        isRunning = false
        self.exitCode = exitCode
        hasExited = true
    }

    fileprivate func updateTitle(_ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed.isEmpty ? nil : trimmed
        guard terminalTitle != value else { return }
        terminalTitle = value
    }

    fileprivate func updateCurrentDirectory(_ directory: String?) {
        // Read again after every quiet spell of output, so publish only a change.
        guard currentDirectory != directory else { return }
        currentDirectory = directory
    }
}

@MainActor
private final class ReviewingMacLocalProcessTerminalView: LocalProcessTerminalView, MacTerminalHistoryHolding, MacTerminalModelHolding, MacTerminalPreviewHolding {
    var onPasteRequest: ((String, Bool) -> Void)?
    var onWindowAttachmentChanged: (() -> Void)?
    var onProcessOutput: ((ArraySlice<UInt8>, Duration) -> Void)?
    /// Black backgrounds show the glass (`TerminalClearBlacks`): the shell's output and the
    /// engine's own notices go through one filter, because they are one stream to the screen.
    var clearBlacks = TerminalClearBlacks()

    // Select All over a program's history (`MacTerminalContextMenu.selectAll`).
    var heldSelection: String?
    var historyRead: Task<Void, Never>?
    var fullHistoryProvider: () -> (@MainActor () async -> String?)? = { nil }
    var fullHistory: (@MainActor () async -> String?)? { fullHistoryProvider() }
    // A link's actions in the menu (`MacTerminalContextMenu`): the model the view draws.
    var hostModelProvider: () -> SwiftTermHostModel? = { nil }
    var hostModel: SwiftTermHostModel? { hostModelProvider() }
    // Quick Look on a path (`MacTerminalPathPreviewer`), owned by the engine.
    weak var pathPreviewer: MacTerminalPathPreviewer?

    // ⌘A: SwiftTerm's Select All can't be overridden from here, so its key is taken first.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, MacTerminalContextMenu.isSelectAll(event) {
            MacTerminalContextMenu.selectAll(in: self)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    // ⌘C after a program that has the mouse copied a drag by itself (`MacProgramCopy`, 2026-11-23).
    let programCopy = MacProgramCopy()

    override func mouseDown(with event: NSEvent) {
        dropHeldSelection()
        programCopy.forget()
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        programCopy.released(programHadMouse: MacProgramCopy.programHasMouse(self, event: event))
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(copy(_:)), standsForProgramCopy { return true }
        return super.validateUserInterfaceItem(item)
    }

    /// No selection of the terminal's, and the clipboard holds what the program copied: ⌘C is done already.
    private var standsForProgramCopy: Bool {
        heldSelection == nil && !selection.active && programCopy.holdsProgramCopy
    }

    override func copy(_ sender: Any) {
        if let heldSelection {
            MacTerminalContextMenu.copy(heldSelection, to: MacTerminalContextMenu.copyPasteboard)
        } else if standsForProgramCopy {
            return
        } else {
            super.copy(sender)
        }
    }

    override var isOpaque: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowAttachmentChanged?()
        watchKeyWindow()
    }

    /// Its window made the key one with this terminal holding the keyboard: a tmux session it shows
    /// is sized to it (`SwiftTermHostModel.onTerminalFocused`). SwiftTerm's own first-responder
    /// changes can't be overridden here; a pane's focus comes through the model's `focus`.
    private weak var observedWindow: NSWindow?

    private func watchKeyWindow() {
        if let observedWindow {
            NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: observedWindow)
        }
        observedWindow = window
        guard let window else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(windowBecameKey),
                                               name: NSWindow.didBecomeKeyNotification, object: window)
    }

    @objc private func windowBecameKey() {
        guard window?.firstResponder === self else { return }
        hostModelProvider()?.onTerminalFocused?()
    }

    override func paste(_ sender: Any) {
        // A picture alone on the clipboard goes where a dropped one goes (the terminal capability's `pasteFiles`,
        // 2026-11-06): ⌘V read text alone, and a screenshot pasted nothing.
        if hostModelProvider()?.pasteFiles?() == true { return }
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return }
        onPasteRequest?(text, getTerminal().bracketedPasteMode)
    }

    // The contextual menu, and the selection handed to Services (`MacTerminalContextMenu`).
    override func menu(for event: NSEvent) -> NSMenu? {
        MacTerminalContextMenu.menu(for: self, event: event)
    }

    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? {
        MacTerminalContextMenu.servesSelection(of: self, sendType: sendType, returnType: returnType)
            ? self : super.validRequestor(forSendType: sendType, returnType: returnType)
    }

    /// A pane kept in this Mac's tmux as a control-mode client (`TmuxControlClient`, D83), tmux on
    /// pipes (`TmuxControlPipe`): its bytes come to `receiveTmuxBytes`, and the client's commands go
    /// to `tmuxWriter`.
    var tmuxControl: TmuxControlClient?
    var tmuxWriter: ((Data) -> Void)?
    /// True while the client's drawing is read: what the terminal answers then, tmux has answered.
    private(set) var isFeedingControlOutput = false
    /// True while output is read, the process's own or tmux's.
    private(set) var isFeeding = false
    var onTmuxControlEvent: ((TmuxControlAction) -> Void)?

    func writeToTmux(_ data: Data) { tmuxWriter?(data) }

    /// What tmux wrote, through the client: drawn, answered, or told on.
    func receiveTmuxBytes(_ data: Data) {
        guard let actions = tmuxControl?.receive(data) else { return }
        let clock = ContinuousClock()
        let start = clock.now
        let kept = SwiftTermSelectionKeeper.take(from: self)
        for action in actions {
            switch action {
            case .terminal(let bytes):
                isFeedingControlOutput = true
                isFeeding = true
                super.dataReceived(slice: clearBlacks.filter(ArraySlice(bytes)))
                isFeeding = false
                isFeedingControlOutput = false
                // After Find's hit, which `onProcessOutput` puts back.
                onProcessOutput?(ArraySlice(bytes), start.duration(to: clock.now))
            case .transport(let bytes):
                writeToTmux(bytes)
            case .live, .exited, .showGrid, .renamed:
                onTmuxControlEvent?(action)
            case .optionChanged: break // Nothing is watched on this Mac's own sessions: glass has its socket here.
            }
        }
        SwiftTermSelectionKeeper.restore(kept, in: self)
    }

    /// SwiftTerm tells of a new size only while its own process runs; tmux on pipes is told here.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        guard tmuxControl != nil else { return }
        let terminal = getTerminal()
        resizeTmux(columns: terminal.cols, rows: terminal.rows)
    }

    /// Sizes on their way to tmux, held while the window's resize goes on (2026-11-21).
    private lazy var tmuxResizeHold = TmuxResizeHold { [weak self] columns, rows in
        self?.handTmuxSize(columns: columns, rows: rows)
    }

    /// The grid, for tmux: once the pane is followed, the last of a resize's sizes, as it ends.
    func resizeTmux(columns: Int, rows: Int) {
        guard let tmuxControl else { return }
        tmuxResizeHold.size(columns: columns, rows: rows, hold: tmuxControl.phase == .live)
    }

    private func handTmuxSize(columns: Int, rows: Int) {
        guard let actions = tmuxControl?.resize(columns: columns, rows: rows) else { return }
        for action in actions {
            switch action {
            case .transport(let bytes): writeToTmux(bytes)
            case .showGrid: onTmuxControlEvent?(action)
            default: break
            }
        }
    }

    override func dataReceived(slice: ArraySlice<UInt8>) {
        let clock = ContinuousClock()
        let start = clock.now
        let kept = SwiftTermSelectionKeeper.take(from: self)
        isFeeding = true
        super.dataReceived(slice: clearBlacks.filter(slice))
        isFeeding = false
        // After Find's hit, which `onProcessOutput` puts back.
        onProcessOutput?(slice, start.duration(to: clock.now))
        SwiftTermSelectionKeeper.restore(kept, in: self)
    }
}

// AppKit asks for the selection on the main thread, from the Services menu.
extension ReviewingMacLocalProcessTerminalView: @preconcurrency NSServicesMenuRequestor {
    func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        MacTerminalContextMenu.writeSelection(of: self, to: pboard, types: types)
    }
}

@MainActor
private final class MacLocalProcessDelegateProxy:
    NSObject,
    @preconcurrency TerminalViewDelegate,
    @preconcurrency LocalProcessTerminalViewDelegate
{
    weak var terminalView: ReviewingMacLocalProcessTerminalView?
    weak var engine: MacLocalProcessEngine?
    weak var hostModel: SwiftTermHostModel?
    weak var processState: SwiftTermLocalProcessState?

    var onResize: (Int, Int) -> Void
    var onTitleChanged: (String) -> Void
    var onCurrentDirectoryChanged: (String?) -> Void
    var onBell: () -> Void
    var onProcessTerminated: (Int32?) -> Void

    init(
        hostModel: SwiftTermHostModel,
        processState: SwiftTermLocalProcessState,
        onResize: @escaping (Int, Int) -> Void,
        onTitleChanged: @escaping (String) -> Void,
        onCurrentDirectoryChanged: @escaping (String?) -> Void,
        onBell: @escaping () -> Void,
        onProcessTerminated: @escaping (Int32?) -> Void
    ) {
        self.hostModel = hostModel
        self.processState = processState
        self.onResize = onResize
        self.onTitleChanged = onTitleChanged
        self.onCurrentDirectoryChanged = onCurrentDirectoryChanged
        self.onBell = onBell
        self.onProcessTerminated = onProcessTerminated
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        // Under Scale (D75) the shell hears only the kept grid.
        if let kept = engine?.keptGrid, !kept.keeps(columns: newCols, rows: newRows) { return }
        // Preserve LocalProcessTerminalView's ioctl-backed resize behavior after
        // replacing its delegate with this policy proxy.
        terminalView?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
        // tmux on pipes (D83) is told here too: a new font size changes the grid without a new
        // frame, and only a new frame reached tmux (2026-10-20).
        terminalView?.resizeTmux(columns: newCols, rows: newRows)
        // And the pane is told here: `LocalProcessTerminalView` reports a size only while its own
        // process runs, and tmux on pipes isn't it. A tab in tmux never said its size, so Scale Text,
        // which waits for one, never took hold: the button lit and the window resized the grid as if
        // it were off (2026-11-06, someone using the Mac release). A recording's size came from it too.
        if terminalView?.tmuxControl != nil { onResize(newCols, newRows) }
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        processState?.updateTitle(title)
        onTitleChanged(title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        hostModel?.updateCurrentDirectory(directory)
        processState?.updateCurrentDirectory(directory)
        onCurrentDirectoryChanged(directory)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        engine?.sendUserInput(data)
    }

    func scrolled(source: TerminalView, position: Double) {
        // Not at each line output scrolls: the engine refreshes once the chunk is read.
        if terminalView?.isFeeding != true { engine?.refreshAccessibilityViewport() }
        hostModel?.updateScrollPosition(position)
    }

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        // Never inherit SwiftTerm's macOS default, which opens NSWorkspace
        // immediately. The shared host model requires explicit user review.
        hostModel?.requestExternalLink(link)
    }

    func bell(source: TerminalView) {
        hostModel?.bellNotice.ring()
        onBell()
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        // Backstop only. OSC 52 is replaced at the parser before SwiftTerm can
        // decode or deliver clipboard content here.
    }

    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {
        hostModel?.recordITermEvent(SwiftTermITermContentPolicy.semanticEventKind(for: content))
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        hostModel?.recordDisplayRange(startY: startY, endY: endY)
    }

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        onResize(newCols, newRows)
    }

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        processState?.updateTitle(title)
        onTitleChanged(title)
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        if let engine {
            engine.processDidTerminate(waitStatus: exitCode)
        } else {
            let normalizedExitCode = Self.normalizedForkPTYExitCode(exitCode)
            processState?.processTerminated(exitCode: normalizedExitCode)
            onProcessTerminated(normalizedExitCode)
        }
    }

    fileprivate static func normalizedForkPTYExitCode(_ waitStatus: Int32?) -> Int32? {
        guard let waitStatus else { return nil }
        let terminatingSignal = waitStatus & 0x7f
        if terminatingSignal == 0 {
            return (waitStatus >> 8) & 0xff
        }
        if terminatingSignal == 0x7f {
            return nil
        }
        return 128 + terminatingSignal
    }
}

@MainActor
/// Scrolls over a terminal view on their way to it (SwiftTerm's `scrollWheel` cannot be overridden
/// from here): one on the alternate screen, where no program asked for the mouse, goes to the
/// model's `onAlternateScreenScroll` when something listens and takes it (2026-10-08).
private final class MacAlternateScreenScrollWatcher {
    private weak var view: TerminalView?
    private let handler: () -> (@MainActor (CGFloat, Bool) -> Bool)?
    private var monitor: Any?

    init(view: TerminalView, handler: @escaping () -> (@MainActor (CGFloat, Bool) -> Bool)?) {
        self.view = view
        self.handler = handler
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            // Local monitors run on the main thread.
            nonisolated(unsafe) let event = event
            let taken = MainActor.assumeIsolated { self?.takes(event) ?? false }
            return taken ? nil : event
        }
    }

    isolated deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }

    private func takes(_ event: NSEvent) -> Bool {
        guard event.scrollingDeltaY != 0, let view, let handler = handler(),
              let window = view.window, event.window === window,
              view.bounds.contains(view.convert(event.locationInWindow, from: nil)) else { return false }
        let terminal = view.getTerminal()
        guard terminal.isCurrentBufferAlternate, terminal.mouseMode == .off else { return false }
        return handler(event.scrollingDeltaY, event.hasPreciseScrollingDeltas)
    }
}

private let localProcessLogger = Logger(subsystem: "sh.glas", category: "terminal")

@MainActor
private final class MacLocalProcessEngine: TerminalEngine, SwiftTermLocalProcessControlling {
    var isBracketedPasteMode: Bool { terminalView.getTerminal().bracketedPasteMode }

    var isFeedingOutput: Bool { terminalView.isFeedingControlOutput }
    /// tmux on pipes, for a pane kept in tmux (`TmuxControlPipe`); nil for a PTY's process.
    private var controlPipe: TmuxControlPipe?
    private var isProcessRunning: Bool { controlPipe?.isRunning ?? terminalView.process.running }

    static let maximumRecordingCallbackBytes = 64 * 1024

    let terminalView: ReviewingMacLocalProcessTerminalView
    private let delegateProxy: MacLocalProcessDelegateProxy
    private weak var processState: SwiftTermLocalProcessState?
    private var onOutputData: (Data) -> Void
    private var onInputData: (Data) -> Void
    private var onProcessReady: () -> Void
    private var onProcessTerminated: (Int32?) -> Void
    private var onRendererDiagnostics: (SwiftTermRendererDiagnostics) -> Void
    private var onOSC52Decision: (SwiftTermOSC52Decision) -> Void
    private var didReportTermination = false
    /// Set by the first `start`, whether or not the process launched. A host view starts only an
    /// engine that never has, so an exited shell waits for Restart instead of coming back alone.
    private(set) var hasStarted = false
    private(set) var launchedShell: String?
    private(set) var rendererDiagnostics = SwiftTermRendererDiagnostics.awaitingWindow
    private(set) var performanceDiagnostics = SwiftTermPerformanceDiagnostics()
    private var scrollWatcher: MacAlternateScreenScrollWatcher?
    private var pathPreviewer: MacTerminalPathPreviewer?
    let promptTracker: TerminalPromptTracker
    let programStatusReader: TerminalProgramStatusReader
    var onOutputRead: (() -> Void)?

    init(
        hostModel: SwiftTermHostModel,
        processState: SwiftTermLocalProcessState,
        onPasteRequest: @escaping (String, Bool) -> Void,
        onOutputData: @escaping (Data) -> Void,
        onInputData: @escaping (Data) -> Void,
        onResize: @escaping (Int, Int) -> Void,
        onTitleChanged: @escaping (String) -> Void,
        onCurrentDirectoryChanged: @escaping (String?) -> Void,
        onBell: @escaping () -> Void,
        onProcessReady: @escaping () -> Void,
        onProcessTerminated: @escaping (Int32?) -> Void,
        onRendererDiagnostics: @escaping (SwiftTermRendererDiagnostics) -> Void,
        onOSC52Decision: @escaping (SwiftTermOSC52Decision) -> Void
    ) {
        let terminalView = ReviewingMacLocalProcessTerminalView(frame: .zero)
        let delegateProxy = MacLocalProcessDelegateProxy(
            hostModel: hostModel,
            processState: processState,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onCurrentDirectoryChanged: onCurrentDirectoryChanged,
            onBell: onBell,
            onProcessTerminated: onProcessTerminated
        )
        self.terminalView = terminalView
        self.delegateProxy = delegateProxy
        self.processState = processState
        self.onOutputData = onOutputData
        self.onInputData = onInputData
        self.onProcessReady = onProcessReady
        self.onProcessTerminated = onProcessTerminated
        self.onRendererDiagnostics = onRendererDiagnostics
        self.onOSC52Decision = onOSC52Decision
        self.promptTracker = TerminalPromptTracker(terminal: terminalView.getTerminal())
        self.programStatusReader = TerminalProgramStatusReader(terminal: terminalView.getTerminal())

        delegateProxy.terminalView = terminalView
        delegateProxy.engine = self
        promptTracker.shellIsInForeground = { [weak self] in self?.shellIsInForeground ?? false }
        promptTracker.hearsSession = { [weak self] in self?.terminalView.tmuxControl.map { $0.phase == .live } }
        promptTracker.programIsInFront = { [weak self] in
            self?.terminalView.tmuxControl?.panePID.flatMap(Self.programIsInFront(of:))
        }
        terminalView.terminalDelegate = delegateProxy
        terminalView.processDelegate = delegateProxy
        terminalView.onPasteRequest = onPasteRequest
        // Each chunk of output, the shell's own or tmux's (`receiveTmuxBytes`).
        terminalView.onProcessOutput = { [weak self] bytes, duration in
            self?.recordProcessOutput(bytes, duration: duration)
            self?.reapplyFindHit()
            self?.scheduleWorkingDirectoryCheck()
            self?.delegateProxy.hostModel?.noteOutputActivity()
            self?.onOutputRead?()
        }
        scrollWatcher = MacAlternateScreenScrollWatcher(view: terminalView) { [weak self] in
            self?.delegateProxy.hostModel?.onAlternateScreenScroll
        }
        terminalView.fullHistoryProvider = { [weak self] in self?.delegateProxy.hostModel?.onFullHistory }
        terminalView.hostModelProvider = { [weak self] in self?.delegateProxy.hostModel }
        pathPreviewer = MacTerminalPathPreviewer(view: terminalView) { [weak self] in self?.delegateProxy.hostModel }
        terminalView.pathPreviewer = pathPreviewer
        terminalView.onWindowAttachmentChanged = { [weak self] in
            self?.publishRendererDiagnostics()
        }
        terminalView.notifyUpdateChanges = true
        terminalView.wantsLayer = true
        terminalView.layer?.backgroundColor = NSColor.clear.cgColor
        terminalView.setAccessibilityElement(true)
        terminalView.setAccessibilityLabel("Local terminal")
        terminalView.setAccessibilityHelp("Interactive local process terminal input and output")

        terminalView.getTerminal().parser.oscHandlers[52] = { [weak self] request in
            guard let self else { return }
            self.onOSC52Decision(SwiftTermOSC52Policy.evaluate(request))
        }
        TerminalColorReset.install(on: terminalView.getTerminal()) { [weak self] text in self?.restoreThemeColor(text: text) }
    }

    var identity: ObjectIdentifier { ObjectIdentifier(terminalView) }
    var hostView: NSView { scaleView }
    var isLikelyRunningInteractiveProgram: Bool {
        terminalView.getTerminal().isCurrentBufferAlternate
    }
    var isComposingText: Bool { terminalView.hasMarkedText() }

    /// The terminal's place in its pane: filled under Resize, scaled under Scale (D75).
    private lazy var scaleView = MacTerminalScaleView(terminalView: terminalView)
    func setScaling(_ enabled: Bool) { scaleView.setScaling(enabled) }
    func zoomWindow(by factor: CGFloat?) -> Bool { scaleView.zoomWindow(by: factor) }
    func showTmuxGrid(columns: Int, rows: Int, own: Bool) {
        // The grid alone: SwiftTerm fits it to its frame again only when the frame changes, and its
        // own size goes on to tmux then.
        let terminal = terminalView.getTerminal()
        if terminal.cols != columns || terminal.rows != rows {
            terminal.resize(cols: columns, rows: rows)
            terminalView.needsDisplay = true
        }
        scaleView.markTmuxGrid(own ? nil : (columns, rows))
    }
    var currentGrid: (columns: Int, rows: Int) { (terminalView.getTerminal().cols, terminalView.getTerminal().rows) }
    var keptGrid: SwiftTermScaledGrid? { scaleView.kept }
    var onScaledGridChange: ((SwiftTermScaledGrid?) -> Void)? {
        get { scaleView.onScaledGridChange }
        set { scaleView.onScaledGridChange = newValue }
    }

    /// Local PTY input must continue through its ioctl/process delegate proxy.
    /// Remote hosts use this protocol hook to refresh presentation callbacks;
    /// the local runtime intentionally preserves its existing proxy.
    func updateDelegate(_ delegate: TerminalViewDelegate) {
        _ = delegate
    }

    func updateCallbacks(
        hostModel: SwiftTermHostModel,
        processState: SwiftTermLocalProcessState,
        onPasteRequest: @escaping (String, Bool) -> Void,
        onOutputData: @escaping (Data) -> Void,
        onInputData: @escaping (Data) -> Void,
        onResize: @escaping (Int, Int) -> Void,
        onTitleChanged: @escaping (String) -> Void,
        onCurrentDirectoryChanged: @escaping (String?) -> Void,
        onBell: @escaping () -> Void,
        onProcessReady: @escaping () -> Void,
        onProcessTerminated: @escaping (Int32?) -> Void,
        onRendererDiagnostics: @escaping (SwiftTermRendererDiagnostics) -> Void,
        onOSC52Decision: @escaping (SwiftTermOSC52Decision) -> Void
    ) {
        self.processState = processState
        self.onOutputData = onOutputData
        self.onInputData = onInputData
        self.onProcessReady = onProcessReady
        self.onProcessTerminated = onProcessTerminated
        self.onRendererDiagnostics = onRendererDiagnostics
        self.onOSC52Decision = onOSC52Decision
        delegateProxy.hostModel = hostModel
        delegateProxy.processState = processState
        delegateProxy.onResize = onResize
        delegateProxy.onTitleChanged = onTitleChanged
        delegateProxy.onCurrentDirectoryChanged = onCurrentDirectoryChanged
        delegateProxy.onBell = onBell
        delegateProxy.onProcessTerminated = onProcessTerminated
        terminalView.onPasteRequest = onPasteRequest
        terminalView.getTerminal().parser.oscHandlers[52] = { [weak self] request in
            guard let self else { return }
            self.onOSC52Decision(SwiftTermOSC52Policy.evaluate(request))
        }
    }

    /// The theme last applied: what a program's OSC 110 or 111 asks back (`TerminalColorReset`).
    private var appliedTheme: SwiftTermTheme?

    private func restoreThemeColor(text: Bool) {
        guard let appliedTheme else { return }
        if text {
            terminalView.nativeForegroundColor = appliedTheme.nativeText
        } else {
            terminalView.nativeBackgroundColor = appliedTheme.nativeBackground
            terminalView.layer?.backgroundColor = NSColor.clear.cgColor
        }
    }

    func configure(theme: SwiftTermTheme, runtimeSettings: SwiftTermRuntimeSettings) {
        applyTheme(theme)
        applyRuntimeSettings(runtimeSettings)
        publishRendererDiagnostics()
        updatePTYSize()
    }

    func start(_ requested: SwiftTermLocalProcessConfiguration) {
        guard let processState else { return }
        hasStarted = true
        let configuration = requested.startingInAFolderThatExists()
        if configuration.currentDirectory != requested.currentDirectory, let gone = requested.currentDirectory {
            localProcessLogger.notice("A local terminal starts in its fallback folder: its own is gone, \(gone, privacy: .private)")
        }
        if let failure = configuration.validationFailure {
            processState.failedToLaunch(failure)
            return
        }
        guard !isProcessRunning else { return }

        if configuration.tmuxControl {
            startControlPipe(configuration, processState: processState)
            return
        }
        didReportTermination = false
        terminalView.startProcess(
            executable: configuration.executable,
            args: configuration.arguments,
            environment: configuration.environment,
            execName: configuration.executableName,
            currentDirectory: configuration.currentDirectory
        )
        guard terminalView.process.running else {
            processState.failedToLaunch("The local terminal process could not be started.")
            return
        }
        processState.beganRunning(currentDirectory: configuration.currentDirectory)
        launchedShell = configuration.executable
        if let currentDirectory = configuration.currentDirectory {
            delegateProxy.hostCurrentDirectoryUpdate(
                source: terminalView,
                directory: currentDirectory
            )
        }
        updatePTYSize()
        onProcessReady()
    }

    /// tmux as a control-mode client on pipes, in place of a PTY's process (D83).
    private func startControlPipe(_ configuration: SwiftTermLocalProcessConfiguration,
                                  processState: SwiftTermLocalProcessState) {
        guard let pipe = TmuxControlPipe(executable: configuration.executable, arguments: configuration.arguments,
                                         environment: configuration.environment,
                                         currentDirectory: configuration.currentDirectory) else {
            processState.failedToLaunch("tmux could not be started.")
            return
        }
        let terminal = terminalView.getTerminal()
        terminalView.tmuxControl = TmuxControlClient(columns: terminal.cols, rows: terminal.rows, overPipe: true,
                                                     colors: appliedTheme?.answeredColors)
        terminalView.tmuxWriter = { [weak pipe] data in pipe?.write(data) }
        terminalView.onTmuxControlEvent = { [weak self] action in
            switch action {
            case .exited:
                self?.delegateProxy.hostModel?.isTmuxControlClient = false
                // Its own size again, whatever another client had.
                if let terminal = self?.terminalView.getTerminal() {
                    self?.showTmuxGrid(columns: terminal.cols, rows: terminal.rows, own: true)
                }
            case .showGrid(let columns, let rows, let own):
                self?.showTmuxGrid(columns: columns, rows: rows, own: own)
            case .renamed(let name):
                self?.delegateProxy.hostModel?.onTmuxSessionRenamed?(name)
            default:
                break
            }
        }
        // In front on this Mac while the headset has the session's size: this pane takes it.
        delegateProxy.hostModel?.onTerminalFocused = { [weak self] in self?.claimTmuxWindow() }
        pipe.onOutput = { [weak self] data in self?.terminalView.receiveTmuxBytes(data) }
        pipe.onExit = { [weak self] status in self?.controlPipeExited(status: status) }
        controlPipe = pipe
        delegateProxy.hostModel?.isTmuxControlClient = true
        // A pane laid out in its window before tmux started (its view starts the process after the
        // first layout) has its size already: said now, or Scale Text waited for the first resize.
        if terminalView.window != nil { delegateProxy.onResize(terminal.cols, terminal.rows) }
        didReportTermination = false
        processState.beganRunning(currentDirectory: configuration.currentDirectory)
        launchedShell = configuration.executable
        if let currentDirectory = configuration.currentDirectory {
            delegateProxy.hostCurrentDirectoryUpdate(source: terminalView, directory: currentDirectory)
        }
        pipe.start()
        onProcessReady()
    }

    private func controlPipeExited(status: Int32?) {
        controlPipe = nil
        terminalView.tmuxControl = nil
        terminalView.tmuxWriter = nil
        delegateProxy.hostModel?.isTmuxControlClient = false
        reportProcessTermination(exitCode: status.map { MacLocalProcessDelegateProxy.normalizedForkPTYExitCode($0) } ?? nil)
    }

    func receive(_ data: Data) {
        let clock = ContinuousClock()
        let start = clock.now
        let kept = SwiftTermSelectionKeeper.take(from: terminalView)
        terminalView.feed(byteArray: terminalView.clearBlacks.filter(ArraySlice(data)))
        // Find's hit first: it knows where its own selection went. Any other selection after.
        reapplyFindHit()
        SwiftTermSelectionKeeper.restore(kept, in: terminalView)
        performanceDiagnostics.recordFeed(
            byteCount: data.count,
            duration: start.duration(to: clock.now)
        )
        refreshAccessibilityViewport()
        onOutputRead?()
    }

    func showTypeAheadGhost(_ text: String?, columnsLeft: Int) {
        terminalView.showTypeAheadGhost(text, columnsLeft: columnsLeft)
    }

    func typeText(_ text: String) {
        sendUserInput(ArraySlice(text.utf8))
    }

    /// To the pane through tmux, as typing goes, but not as typing: no person typed it (`onUserInput`), and it isn't
    /// the line the shell's prompt follows. Without tmux the terminal answered as the question was read.
    func answerProgram(_ text: String) {
        guard isProcessRunning, let actions = terminalView.tmuxControl?.input(Data(text.utf8)) else { return }
        sendToTmux(actions)
    }

    func recordInput(byteCount: Int) {
        performanceDiagnostics.recordInput(byteCount: byteCount)
        delegateProxy.hostModel?.noteInputActivity()
    }

    func sendUserInput(_ incoming: ArraySlice<UInt8>) {
        guard isProcessRunning, !incoming.isEmpty else { return }
        // An answer to the program's query, while tmux's drawing is read: tmux has answered it.
        if terminalView.tmuxControl != nil, terminalView.isFeedingControlOutput { return }
        // A key that takes the grey suggestion types the suggestion instead (D102); either way the line typed is
        // followed. An answer to a program's query, read with its output, is no key.
        let bytes: ArraySlice<UInt8> = terminalView.isFeeding ? incoming
            : ArraySlice(delegateProxy.hostModel?.typeAheadOutgoing(Array(incoming)) ?? Array(incoming))
        recordInput(byteCount: bytes.count)
        // Someone typed: not an answer to the program's query, sent while its output is read, nor a focus or mouse
        // report the terminal sends by itself (`TerminalTypedInput`).
        if !terminalView.isFeeding, TerminalTypedInput.isTyped(bytes) { delegateProxy.hostModel?.onUserInput?() }
        emitBounded(Data(bytes), to: onInputData)
        claimTmuxWindow()
        if let actions = terminalView.tmuxControl?.input(Data(bytes)) {
            sendToTmux(actions)
        } else {
            terminalView.send(source: terminalView, data: bytes)
        }
    }

    /// tmux's window for this pane's session, sized to this pane when another client has it
    /// (`TmuxControlClient.claim`).
    private func claimTmuxWindow() {
        if let actions = terminalView.tmuxControl?.claim() { sendToTmux(actions) }
    }

    /// What the control-mode client has for tmux, written to the PTY tmux runs on.
    private func sendToTmux(_ actions: [TmuxControlAction]) {
        for case .transport(let data) in actions { terminalView.writeToTmux(data) }
    }


    func focusIfActive() -> Bool {
        guard let window = terminalView.window, window.isKeyWindow else { return false }
        if window.firstResponder === terminalView { return true }
        guard !isComposingText else { return false }
        return window.makeFirstResponder(terminalView)
    }

    func focusLocalProcess() {
        _ = focusIfActive()
    }

    @discardableResult
    func sendLocalCommand(_ command: String) -> Bool {
        guard isProcessRunning,
              !command.isEmpty,
              !command.utf8.contains(0),
              command.utf8.count <= SwiftTermPastePolicy.maximumPayloadBytes else {
            return false
        }
        var input = Data(command.utf8)
        input.append(0x0d)
        sendUserInput(ArraySlice(input))
        return true
    }

    func clearLocalDisplay() {
        terminalView.getTerminal().resetToInitialState()
        terminalView.needsDisplay = true
        refreshAccessibilityViewport()
    }

    func toggleLocalProcessFullScreen() {
        terminalView.window?.toggleFullScreen(nil)
    }

    func resignFocus() {
        guard let window = terminalView.window, window.firstResponder === terminalView else { return }
        window.makeFirstResponder(nil)
    }

    func terminateLocalProcess() {
        if let controlPipe {
            // The client detaches as its input closes; tmux keeps the session.
            controlPipe.terminate()
            reportProcessTermination(exitCode: nil)
            return
        }
        let processID = terminalView.process.shellPid
        guard processID > 0 else {
            reportProcessTermination(exitCode: nil)
            return
        }

        var waitStatus: Int32 = 0
        let waitResult = Self.nonblockingWait(processID, status: &waitStatus)
        if waitResult == processID {
            // PTY EOF can arrive before SwiftTerm's process source. Reap here
            // before the view disappears, without signalling a now-reusable PID.
            reportProcessTermination(
                exitCode: MacLocalProcessDelegateProxy.normalizedForkPTYExitCode(waitStatus)
            )
            return
        }
        if waitResult == -1, errno == ECHILD {
            // SwiftTerm's process source already won the waitpid race.
            reportProcessTermination(exitCode: nil)
            return
        }

        // SwiftTerm closes the PTY and sends SIGTERM, but also cancels its only
        // waitpid source. A dedicated reaper therefore owns this child from this
        // point forward and escalates only if the direct shell ignores SIGTERM.
        terminalView.terminate()
        reportProcessTermination(exitCode: nil)
        Self.reapTerminatedProcess(processID)
    }

    /// The shell this terminal started is the program reading its keys: nothing it started runs in front of it
    /// (type-ahead, `TerminalPromptTracker.shellIsInForeground`). In tmux, the shell tmux started in the pane, which
    /// is a process of this Mac's (`shellReadsItsTerminal`).
    var shellIsInForeground: Bool {
        if controlPipe != nil {
            // A tab in tmux, as every one of the owner's is (2026-11-06): asked "Never for tmux", none of them was
            // offered anything until its shell marked a prompt, and a shell running in tmux from before then
            // never would. The first prompt's marks also come before the tab attaches, and a re-read pane has none.
            guard let pid = terminalView.tmuxControl?.panePID else { return false }
            return Self.shellReadsItsTerminal(pid)
        }
        guard let shell = launchedShell,
              Self.shellNames.contains(URL(fileURLWithPath: shell).lastPathComponent),
              let process = terminalView.process, process.running, process.shellPid > 0, process.childfd >= 0
        else { return false }
        return tcgetpgrp(process.childfd) == process.shellPid
    }

    private static let shellNames: Set<String> = ["zsh", "bash", "fish", "sh", "dash", "ksh", "mksh", "tcsh", "csh"]

    /// Whether `pid` is a shell whose terminal's foreground process group is its own: nothing it runs is in front of
    /// it, so it reads the terminal's keys. From the process table (`e_tpgid`, as `ps -o tpgid` shows it), so it
    /// answers for a terminal that isn't this app's own, such as a tmux pane's.
    static func shellReadsItsTerminal(_ pid: pid_t) -> Bool {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard pid > 0, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return false }
        let name = withUnsafeBytes(of: info.pbi_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        guard shellNames.contains(name), info.e_tpgid > 0 else { return false }
        return info.e_tpgid == info.pbi_pgid
    }

    /// Whether the terminal `pid` runs in has another process group in front of it: a command it started, a shell
    /// script included, which goes by its shell's name everywhere else. nil when there's no such process.
    static func programIsInFront(of pid: pid_t) -> Bool? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard pid > 0, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.e_tpgid > 0 else { return nil }
        return info.e_tpgid != info.pbi_pgid
    }

    var hasActiveChildProcesses: Bool? {
        guard let process = terminalView.process,
              process.running, process.shellPid > 0, process.childfd >= 0 else { return nil }
        let foregroundGroup = tcgetpgrp(process.childfd)
        guard foregroundGroup > 0 else { return nil }
        if foregroundGroup != process.shellPid { return true }
        // Background jobs leave the shell in the foreground. Inspect its direct
        // children as well so closing a prompt does not silently kill a job.
        var children = [pid_t](repeating: 0, count: 64)
        errno = 0
        let bytes = children.withUnsafeMutableBytes { buffer in
            proc_listpids(UInt32(PROC_PPID_ONLY), UInt32(process.shellPid),
                         buffer.baseAddress, Int32(buffer.count))
        }
        guard bytes > 0 || (bytes == 0 && errno == 0) else { return nil }
        return children.contains { $0 > 0 }
    }

    var foregroundCommandLine: String? {
        foregroundArguments?.joined(separator: " ")
    }

    var foregroundArguments: [String]? {
        foregroundProcess.flatMap(TerminalProcessTable.arguments(of:))
    }

    /// The terminal's foreground process group, by its leader.
    var foregroundProcess: pid_t? {
        guard let process = terminalView.process, process.running, process.childfd >= 0 else { return nil }
        let group = tcgetpgrp(process.childfd)
        return group > 0 ? group : nil
    }

    /// The process the terminal started, while it runs.
    var shellProcess: pid_t? {
        guard let process = terminalView.process, process.running, process.shellPid > 0 else { return nil }
        return process.shellPid
    }

    var currentWorkingDirectory: String? {
        guard terminalView.process.running, terminalView.process.shellPid > 0 else { return nil }
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(terminalView.process.shellPid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else {
            return nil
        }
        return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { bytes in
            let path = String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
            return path.hasPrefix("/") ? path : nil
        }
    }

    @discardableResult
    func restartLocalProcess(_ configuration: SwiftTermLocalProcessConfiguration) -> Bool {
        guard !isProcessRunning else { return false }
        terminalView.getTerminal().resetToInitialState()
        terminalView.needsDisplay = true
        start(configuration)
        return isProcessRunning
    }

    fileprivate func processDidTerminate(waitStatus: Int32?) {
        reportProcessTermination(
            exitCode: MacLocalProcessDelegateProxy.normalizedForkPTYExitCode(waitStatus)
        )
    }

    private func reportProcessTermination(exitCode: Int32?) {
        guard !didReportTermination else { return }
        didReportTermination = true
        processState?.processTerminated(exitCode: exitCode)
        onProcessTerminated(exitCode)
    }

    nonisolated private static func nonblockingWait(
        _ processID: pid_t,
        status: inout Int32
    ) -> pid_t {
        while true {
            let result = waitpid(processID, &status, WNOHANG)
            if result == -1, errno == EINTR { continue }
            return result
        }
    }

    nonisolated private static func reapTerminatedProcess(_ processID: pid_t) {
        DispatchQueue.global(qos: .utility).async {
            let deadline = DispatchTime.now() + .seconds(2)
            var status: Int32 = 0
            while DispatchTime.now() < deadline {
                let result = nonblockingWait(processID, status: &status)
                if result == processID || (result == -1 && errno == ECHILD) {
                    return
                }
                if result == -1 { return }
                usleep(20_000)
            }

            if kill(processID, SIGKILL) == -1, errno == ESRCH { return }
            while waitpid(processID, &status, 0) == -1 {
                if errno == EINTR { continue }
                return
            }
        }
    }

    func refreshAccessibilityViewport() {
        let value = visibleText(lastNLines: 40).joined(separator: "\n")
        terminalView.setAccessibilityValue(value.isEmpty ? "No visible output" : value)
    }

    func visibleText(lastNLines: Int) -> [String] {
        SwiftTermBufferText.lastLines(lastNLines, of: terminalView.getTerminal())
    }

    func screenRows() -> [SwiftTermScreenRow] {
        SwiftTermBufferText.screenRows(of: terminalView.getTerminal())
    }

    func activityFingerprint() -> Int {
        SwiftTermBufferText.activityFingerprint(of: terminalView.getTerminal())
    }

    func liveScreenRows() -> [String] {
        SwiftTermBufferText.liveRows(of: terminalView.getTerminal())
    }

    func historyRows() -> [String] {
        SwiftTermBufferText.historyRows(of: terminalView.getTerminal())
    }

    var screenCellSize: CGSize? { SwiftTermBufferText.cellSize(of: terminalView) }

    private let findTracker = SwiftTermFindTracker()
    func find(_ term: String, towardOlder: Bool) -> SwiftTermFindResult {
        findTracker.find(term, towardOlder: towardOlder, in: terminalView)
    }
    func clearSearch() { findTracker.clear(in: terminalView) }
    var selectedFindLine: String? { findTracker.selectedLine(in: terminalView) }
    /// After each chunk of output, which clears the selection the hit is drawn with.
    func reapplyFindHit() { findTracker.reapply(in: terminalView) }

    func commitPaste(_ text: String, bracketed: Bool) {
        let data = SwiftTermPastePolicy.framedData(for: text, bracketed: bracketed)
        sendUserInput(ArraySlice(data))
    }

    func fitHostWindow(columns: Int, rows: Int) -> Bool {
        fitMacTerminalHostWindow(terminalView, columns: columns, rows: rows)
    }

    /// The shell's directory, read from the process itself shortly after output settles — a `cd`
    /// is followed by a new prompt — because macOS's zsh reports it (OSC 7) only to Terminal.app.
    /// It names the tab when nothing more specific does (2026-10-07). One read per quiet spell,
    /// never a timer, so a busy or idle shell costs nothing.
    private var workingDirectoryCheck: Task<Void, Never>?

    private func scheduleWorkingDirectoryCheck() {
        guard workingDirectoryCheck == nil else { return }
        workingDirectoryCheck = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self, !Task.isCancelled else { return }
            workingDirectoryCheck = nil
            if let directory = currentWorkingDirectory {
                delegateProxy.hostCurrentDirectoryUpdate(source: terminalView, directory: directory)
            }
        }
    }

    private func recordProcessOutput(_ bytes: ArraySlice<UInt8>, duration: Duration) {
        performanceDiagnostics.recordFeed(byteCount: bytes.count, duration: duration)
        emitBounded(Data(bytes), to: onOutputData)
        refreshAccessibilityViewport()
    }

    private func updatePTYSize() {
        guard terminalView.process.running else { return }
        let terminal = terminalView.getTerminal()
        terminalView.sizeChanged(
            source: terminalView,
            newCols: terminal.cols,
            newRows: terminal.rows
        )
    }

    private func applyTheme(_ theme: SwiftTermTheme) {
        terminalView.clearBlacks.configure(theme)
        // For tmux to answer with, while this pane is its client.
        delegateProxy.hostModel?.noteAnsweredColors(theme.answeredColors)
        if let actions = terminalView.tmuxControl?.setColors(theme.answeredColors) { sendToTmux(actions) }
        let fontSize = max(10, theme.fontSize)
        terminalView.font = theme.fontName == "SF Mono"
            ? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
            : NSFont(name: theme.fontName, size: fontSize)
                ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        // Under Scale the grid's size at the font is what is scaled; it may have changed.
        scaleView.cellsChanged()
        appliedTheme = theme
        terminalView.nativeForegroundColor = theme.nativeText
        terminalView.nativeBackgroundColor = theme.nativeBackground
        terminalView.caretColor = NSColor(
            srgbRed: theme.cursor.red,
            green: theme.cursor.green,
            blue: theme.cursor.blue,
            alpha: 1
        )
        terminalView.selectedTextBackgroundColor = NSColor(
            srgbRed: theme.selection.red,
            green: theme.selection.green,
            blue: theme.selection.blue,
            alpha: theme.selection.alpha
        )
        terminalView.layer?.backgroundColor = NSColor.clear.cgColor
        if theme.ansiColors.count == 16 {
            terminalView.installColors(theme.ansiColors.map { color in
                SwiftTerm.Color(
                    red: Self.terminalColorComponent(color.red),
                    green: Self.terminalColorComponent(color.green),
                    blue: Self.terminalColorComponent(color.blue)
                )
            })
        }
    }

    private func applyRuntimeSettings(_ settings: SwiftTermRuntimeSettings) {
        let normalizedStyle = settings.cursorStyle.lowercased()
        let cursorStyle: CursorStyle
        switch (normalizedStyle, settings.blinkingCursor) {
        case ("underline", true): cursorStyle = .blinkUnderline
        case ("underline", false): cursorStyle = .steadyUnderline
        case ("bar", true): cursorStyle = .blinkBar
        case ("bar", false): cursorStyle = .steadyBar
        case (_, true): cursorStyle = .blinkBlock
        case (_, false): cursorStyle = .steadyBlock
        }
        terminalView.getTerminal().setCursorStyle(cursorStyle)
        terminalView.changeScrollback(settings.scrollbackLines)
        terminalView.optionAsMetaKey = settings.optionAsMetaKey
        pathPreviewer?.mode = settings.pathPreviews
    }

    private func publishRendererDiagnostics() {
        let diagnostics = SwiftTermRendererDiagnostics(
            backend: .coreGraphicsFallback,
            isWindowAttached: terminalView.window != nil,
            hostBackingIsClear: terminalView.layer?.backgroundColor?.alpha == 0,
            rendererBackingIsClear: true,
            failureDescription: nil
        )
        rendererDiagnostics = diagnostics
        onRendererDiagnostics(diagnostics)
    }

    private func emitBounded(_ data: Data, to callback: (Data) -> Void) {
        guard !data.isEmpty else { return }
        var offset = data.startIndex
        while offset < data.endIndex {
            let end = data.index(
                offset,
                offsetBy: min(Self.maximumRecordingCallbackBytes, data.distance(from: offset, to: data.endIndex))
            )
            callback(Data(data[offset..<end]))
            offset = end
        }
    }

    private static func terminalColorComponent(_ component: Double) -> UInt16 {
        UInt16((min(1, max(0, component)) * Double(UInt16.max)).rounded())
    }
}

/// Explicit lifecycle owner for a local terminal engine. Workspace models keep
/// this object alive while SwiftUI replaces inactive tab content; only pane,
/// tab, or window closure calls `terminate()`.
@MainActor
public final class SwiftTermLocalProcessRuntime {
    public let model: SwiftTermHostModel
    public let processState: SwiftTermLocalProcessState
    public var launchedShell: String? { engine?.launchedShell }

    /// True for foreground or background jobs, false for an inspected idle
    /// shell, and nil when process inspection is unavailable.
    public var hasActiveChildProcesses: Bool? { engine?.hasActiveChildProcesses }

    /// The command line of the program in the terminal's foreground — the shell itself when it is
    /// idle; nil when it cannot be read. What tells which AI agent a terminal runs (2026-10-14).
    public var foregroundCommandLine: String? { engine?.foregroundCommandLine }

    /// The same program's arguments, each as it was given: what tells which word is which where one holds a space
    /// (`ssh -o ProxyCommand="sleep 600" alpha`, 2026-11-26).
    public var foregroundArguments: [String]? { engine?.foregroundArguments }

    /// The program in the terminal's foreground, by its process group's leader: the shell itself when it is idle; nil
    /// when it cannot be read.
    public var foregroundProcess: pid_t? { engine?.foregroundProcess }

    /// The process the terminal started — the shell, or tmux's client for a terminal in tmux — while it runs; nil
    /// before it starts and after it ends (AppleScript's `busy`, `processes` and `tty`, 2026-12-03).
    public var shellProcess: pid_t? { engine?.shellProcess }

    /// Read the owned shell's directory even when it has no OSC 7 integration.
    public var currentWorkingDirectory: String? {
        if let directory = engine?.currentWorkingDirectory { return directory }
        guard let reported = processState.currentDirectory else { return nil }
        if reported.hasPrefix("/") { return reported }
        guard let url = URL(string: reported), url.isFileURL else { return nil }
        return url.path
    }

    private var engine: MacLocalProcessEngine?

    public init(
        model: SwiftTermHostModel = SwiftTermHostModel(),
        processState: SwiftTermLocalProcessState = SwiftTermLocalProcessState()
    ) {
        self.model = model
        self.processState = processState
    }

    isolated deinit {
        engine?.terminateLocalProcess()
    }

    public var hasEngine: Bool { engine != nil }

    /// Starts a workspace-owned PTY without requiring the tab's SwiftUI view to
    /// exist. Presenting the tab later attaches to this same engine and buffer.
    /// Repeated calls do not restart the process or replay its ready callback.
    public func start(
        configuration: SwiftTermLocalProcessConfiguration = .init(),
        theme: SwiftTermTheme,
        runtimeSettings: SwiftTermRuntimeSettings,
        onOutputData: @escaping (Data) -> Void = { _ in },
        onInputData: @escaping (Data) -> Void = { _ in },
        onResize: @escaping (Int, Int) -> Void = { _, _ in },
        onTitleChanged: @escaping (String) -> Void = { _ in },
        onCurrentDirectoryChanged: @escaping (String?) -> Void = { _ in },
        onBell: @escaping () -> Void = {},
        onProcessReady: @escaping () -> Void = {},
        onProcessTerminated: @escaping (Int32?) -> Void = { _ in }
    ) {
        guard engine == nil else { return }
        model.setFocusOwnershipAllowed(false)
        let resolved = resolveEngine(
            onPasteRequest: { [weak model] text, bracketed in
                model?.requestPaste(text, bracketed: bracketed)
            },
            onOutputData: onOutputData,
            onInputData: onInputData,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onCurrentDirectoryChanged: onCurrentDirectoryChanged,
            onBell: onBell,
            onProcessReady: onProcessReady,
            onProcessTerminated: onProcessTerminated,
            onRendererDiagnostics: { [weak model] diagnostics in
                model?.updateRendererDiagnostics(diagnostics)
            },
            onOSC52Decision: { [weak model] decision in
                model?.recordOSC52Decision(decision)
            }
        )
        // Give programs a usable initial grid before a window supplies its real
        // dimensions. The existing view resize delegate updates the PTY later.
        resolved.engine.hostView.setFrameSize(NSSize(width: 800, height: 480))
        model.attach(resolved.engine)
        processState.attach(resolved.engine)
        resolved.engine.configure(theme: theme, runtimeSettings: runtimeSettings)
        resolved.engine.start(configuration)
    }

    public func terminate() {
        engine?.terminateLocalProcess()
        engine = nil
    }

    fileprivate func resolveEngine(
        onPasteRequest: @escaping (String, Bool) -> Void,
        onOutputData: @escaping (Data) -> Void,
        onInputData: @escaping (Data) -> Void,
        onResize: @escaping (Int, Int) -> Void,
        onTitleChanged: @escaping (String) -> Void,
        onCurrentDirectoryChanged: @escaping (String?) -> Void,
        onBell: @escaping () -> Void,
        onProcessReady: @escaping () -> Void,
        onProcessTerminated: @escaping (Int32?) -> Void,
        onRendererDiagnostics: @escaping (SwiftTermRendererDiagnostics) -> Void,
        onOSC52Decision: @escaping (SwiftTermOSC52Decision) -> Void
    ) -> (engine: MacLocalProcessEngine, isNew: Bool) {
        if let engine {
            engine.updateCallbacks(
                hostModel: model,
                processState: processState,
                onPasteRequest: onPasteRequest,
                onOutputData: onOutputData,
                onInputData: onInputData,
                onResize: onResize,
                onTitleChanged: onTitleChanged,
                onCurrentDirectoryChanged: onCurrentDirectoryChanged,
                onBell: onBell,
                onProcessReady: onProcessReady,
                onProcessTerminated: onProcessTerminated,
                onRendererDiagnostics: onRendererDiagnostics,
                onOSC52Decision: onOSC52Decision
            )
            return (engine, false)
        }

        let engine = MacLocalProcessEngine(
            hostModel: model,
            processState: processState,
            onPasteRequest: onPasteRequest,
            onOutputData: onOutputData,
            onInputData: onInputData,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onCurrentDirectoryChanged: onCurrentDirectoryChanged,
            onBell: onBell,
            onProcessReady: onProcessReady,
            onProcessTerminated: onProcessTerminated,
            onRendererDiagnostics: onRendererDiagnostics,
            onOSC52Decision: onOSC52Decision
        )
        self.engine = engine
        return (engine, true)
    }
}

/// An AppKit SwiftTerm host backed by a real local pseudo-terminal. A workspace
/// runtime keeps the PTY alive across representable reconstruction. The legacy
/// initializer retains view-owned teardown for standalone hosts and tests.
public struct SwiftTermLocalProcessHostView: NSViewRepresentable {
    let runtime: SwiftTermLocalProcessRuntime
    let terminatesOnDismantle: Bool
    @ObservedObject var model: SwiftTermHostModel
    @ObservedObject var processState: SwiftTermLocalProcessState
    let configuration: SwiftTermLocalProcessConfiguration
    let theme: SwiftTermTheme
    let runtimeSettings: SwiftTermRuntimeSettings
    let onOutputData: (Data) -> Void
    let onInputData: (Data) -> Void
    let onResize: (Int, Int) -> Void
    let onTitleChanged: (String) -> Void
    let onCurrentDirectoryChanged: (String?) -> Void
    let onBell: () -> Void
    let onProcessReady: () -> Void
    let onProcessTerminated: (Int32?) -> Void

    public init(
        model: SwiftTermHostModel,
        processState: SwiftTermLocalProcessState,
        configuration: SwiftTermLocalProcessConfiguration = .init(),
        theme: SwiftTermTheme,
        runtimeSettings: SwiftTermRuntimeSettings,
        onOutputData: @escaping (Data) -> Void = { _ in },
        onInputData: @escaping (Data) -> Void = { _ in },
        onResize: @escaping (Int, Int) -> Void = { _, _ in },
        onTitleChanged: @escaping (String) -> Void = { _ in },
        onCurrentDirectoryChanged: @escaping (String?) -> Void = { _ in },
        onBell: @escaping () -> Void = {},
        onProcessReady: @escaping () -> Void = {},
        onProcessTerminated: @escaping (Int32?) -> Void = { _ in }
    ) {
        self.runtime = SwiftTermLocalProcessRuntime(
            model: model,
            processState: processState
        )
        self.terminatesOnDismantle = true
        self.model = model
        self.processState = processState
        self.configuration = configuration
        self.theme = theme
        self.runtimeSettings = runtimeSettings
        self.onOutputData = onOutputData
        self.onInputData = onInputData
        self.onResize = onResize
        self.onTitleChanged = onTitleChanged
        self.onCurrentDirectoryChanged = onCurrentDirectoryChanged
        self.onBell = onBell
        self.onProcessReady = onProcessReady
        self.onProcessTerminated = onProcessTerminated
    }

    public init(
        runtime: SwiftTermLocalProcessRuntime,
        configuration: SwiftTermLocalProcessConfiguration = .init(),
        theme: SwiftTermTheme,
        runtimeSettings: SwiftTermRuntimeSettings,
        onOutputData: @escaping (Data) -> Void = { _ in },
        onInputData: @escaping (Data) -> Void = { _ in },
        onResize: @escaping (Int, Int) -> Void = { _, _ in },
        onTitleChanged: @escaping (String) -> Void = { _ in },
        onCurrentDirectoryChanged: @escaping (String?) -> Void = { _ in },
        onBell: @escaping () -> Void = {},
        onProcessReady: @escaping () -> Void = {},
        onProcessTerminated: @escaping (Int32?) -> Void = { _ in }
    ) {
        self.runtime = runtime
        self.terminatesOnDismantle = false
        self.model = runtime.model
        self.processState = runtime.processState
        self.configuration = configuration
        self.theme = theme
        self.runtimeSettings = runtimeSettings
        self.onOutputData = onOutputData
        self.onInputData = onInputData
        self.onResize = onResize
        self.onTitleChanged = onTitleChanged
        self.onCurrentDirectoryChanged = onCurrentDirectoryChanged
        self.onBell = onBell
        self.onProcessReady = onProcessReady
        self.onProcessTerminated = onProcessTerminated
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(terminatesOnDismantle: terminatesOnDismantle)
    }

    public func makeNSView(context: Context) -> NSView {
        let resolved = runtime.resolveEngine(
            onPasteRequest: { [weak model] text, bracketed in
                model?.requestPaste(text, bracketed: bracketed)
            },
            onOutputData: onOutputData,
            onInputData: onInputData,
            onResize: onResize,
            onTitleChanged: onTitleChanged,
            onCurrentDirectoryChanged: onCurrentDirectoryChanged,
            onBell: onBell,
            onProcessReady: onProcessReady,
            onProcessTerminated: onProcessTerminated,
            onRendererDiagnostics: { [weak model] diagnostics in
                model?.updateRendererDiagnostics(diagnostics)
            },
            onOSC52Decision: { [weak model] decision in
                model?.recordOSC52Decision(decision)
            }
        )
        let engine = resolved.engine
        let coordinator = context.coordinator
        coordinator.engine = engine
        coordinator.lastTheme = theme
        coordinator.lastRuntimeSettings = runtimeSettings
        DispatchQueue.main.async {
            guard coordinator.engine === engine else { return }
            model.attach(engine)
            processState.attach(engine)
            engine.configure(theme: theme, runtimeSettings: runtimeSettings)
            // Any engine that has never started, not only one this call made: a view torn down
            // before this block ran left its engine unstarted, and every later view found it
            // already made, so the pane showed a terminal with no shell (2026-10-08).
            if !engine.hasStarted {
                engine.start(configuration)
            }
            coordinator.isReady = true
        }
        return engine.hostView
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        guard let engine = context.coordinator.engine,
              engine.hostView === nsView,
              context.coordinator.isReady else { return }
        if context.coordinator.lastTheme != theme
            || context.coordinator.lastRuntimeSettings != runtimeSettings {
            context.coordinator.lastTheme = theme
            context.coordinator.lastRuntimeSettings = runtimeSettings
            engine.configure(theme: theme, runtimeSettings: runtimeSettings)
        }
        model.attach(engine)
        processState.attach(engine)
    }

    public static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        if coordinator.terminatesOnDismantle {
            coordinator.engine?.terminateLocalProcess()
        } else {
            coordinator.engine?.resignFocus()
        }
        coordinator.engine = nil
        coordinator.isReady = false
    }

    @MainActor
    public final class Coordinator {
        fileprivate let terminatesOnDismantle: Bool
        fileprivate var engine: MacLocalProcessEngine?
        fileprivate var isReady = false
        fileprivate var lastTheme: SwiftTermTheme?
        fileprivate var lastRuntimeSettings: SwiftTermRuntimeSettings?

        fileprivate init(terminatesOnDismantle: Bool) {
            self.terminatesOnDismantle = terminatesOnDismantle
        }
    }
}
#endif

#if canImport(UIKit)
/// What SwiftTerm sends for each arrow (`iOSTerminalView.pressesBegan`): the cursor keys in normal or
/// application mode, and Option or Control with Left and Right as a word back or forward.
enum SwiftTermArrowKeys {
    static func bytes(input: String, modifiers: UIKeyModifierFlags, applicationCursor: Bool) -> [UInt8]? {
        switch input {
        case UIKeyCommand.inputUpArrow:
            return applicationCursor ? EscapeSequences.moveUpApp : EscapeSequences.moveUpNormal
        case UIKeyCommand.inputDownArrow:
            return applicationCursor ? EscapeSequences.moveDownApp : EscapeSequences.moveDownNormal
        case UIKeyCommand.inputLeftArrow:
            if modifiers.contains(.alternate) { return EscapeSequences.emacsBack }
            if modifiers.contains(.control) { return EscapeSequences.controlLeft }
            return applicationCursor ? EscapeSequences.moveLeftApp : EscapeSequences.moveLeftNormal
        case UIKeyCommand.inputRightArrow:
            if modifiers.contains(.alternate) { return EscapeSequences.emacsForward }
            if modifiers.contains(.control) { return EscapeSequences.controlRight }
            return applicationCursor ? EscapeSequences.moveRightApp : EscapeSequences.moveRightNormal
        default:
            return nil
        }
    }
}
#endif
