//
//  MacAppPresence.swift
//  Glass Power Tools — GlassTerminal
//
//  This Mac's app, kept in a small file in its home folder (2026-12-02): its process, its device in the shared layout
//  and the windows it has open (`TerminalTmux.appFile`). Every device that asks this machine what runs there — Active,
//  on an iPhone, an iPad, a Vision Pro or another Mac — reads it in the same answer, and lists one of this Mac's windows
//  as open only while this app runs and holds it. A crash, a quit or a restart takes the process away, so the windows go
//  from every list at the next look, whatever the file still says (the owner, 2026-12-01, of windows a crash left listed:
//  "we need to make sure they're short lived"; then, of a 20-minute check-in: "we could have dead tabs for 19 minutes
//  and that's not OK").
//
//  Written when the windows change, never on a timer. A file rather than a tmux option: a Mac whose terminals aren't kept
//  in tmux runs no tmux server to hold one.
//

#if os(macOS)
import Foundation
import GlassLayers
import os

@MainActor
final class MacAppPresence {
    static let shared = MacAppPresence()
    private nonisolated static let logger = Logger(subsystem: "sh.glas", category: "layout-presence")

    /// What the file says now, as this app last wrote it.
    private var written: String?
    /// This Mac's device in the shared layout, as last kept: with this process, the run of the app a request from
    /// another device names (D124).
    private(set) var device: String?
    /// A write under way, and what to write after it.
    private var writing = false
    private var pending: String?

    /// The file, in this Mac's home folder.
    nonisolated static var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(TerminalTmux.appFile)
    }

    /// This app as kept for `device` with `windows`; nil when it can't be said (`TerminalTmux.App.fileContents`).
    nonisolated static func contents(device: String, windows: [UUID],
                                     pid: Int32 = ProcessInfo.processInfo.processIdentifier,
                                     executable: String? = Bundle.main.executableURL?.lastPathComponent) -> String? {
        guard let executable else { return nil }
        return TerminalTmux.App(pid: Int(pid), device: device, executable: executable, windows: windows,
                                running: nil).fileContents
    }

    /// Writes `contents` to `url`, its folder made if missing; false when it couldn't be.
    nonisolated static func write(_ contents: String, to url: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(contents.utf8).write(to: url, options: .atomic)
            return true
        } catch {
            logger.error("The open windows could not be kept for other devices: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Keeps `windows` as the ones this app holds, unless the file says so already. A UI test's run keeps nothing: it
    /// must never speak for the app this Mac runs.
    func keep(device: String, windows: [UUID]) {
        guard GlassUITestRun.identifier == nil, let contents = Self.contents(device: device, windows: windows) else {
            return
        }
        self.device = device
        guard contents != written else { return }
        write(contents)
    }

    private func write(_ contents: String) {
        guard !writing else {
            pending = contents
            return
        }
        writing = true
        let url = Self.fileURL
        Task { @MainActor in
            let done = await Task.detached(priority: .utility) { Self.write(contents, to: url) }.value
            writing = false
            if done { written = contents }
            if let next = pending {
                pending = nil
                if next != written { write(next) }
            }
        }
    }
}
#endif
