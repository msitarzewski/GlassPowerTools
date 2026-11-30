//
//  MacGlassCommandInstallTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  `glass` in /usr/local/bin (agent tabs, phase 2), for tabs that began before agent tabs were on. What must hold: what
//  is there is read without following it; the link is made in a folder the person can write and with their password
//  where they can't; a link to another copy of the app is replaced; something else named glass is never touched; a
//  closed password dialog is no failure. A temporary folder stands in for /usr/local/bin, and the password dialog is
//  never shown: the administrator's shell is a stand-in that records what it was given.
//

#if os(macOS)
import Foundation
import Testing
@testable import GlassTerminal

@Suite("glass in /usr/local/bin", .serialized)
struct MacGlassCommandInstallTests {
    /// The command as a copy of the app holds it, under `root`.
    private static func command(in root: URL, copy: String) throws -> URL {
        let executable = root.appendingPathComponent(
            "\(copy)/Glass Power Tools.app/Contents/Helpers/\(MacTmuxHostCopy.helperName)/Contents/MacOS/Glass Power Tools Terminal Host")
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: executable)
        return executable
    }

    private func withFolder(_ body: (URL) async throws -> Void) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("glass command \(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("bin"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try await body(root)
    }

    /// The administrator's shell, recording what it was asked and answering `answer`.
    nonisolated final class Admin: @unchecked Sendable {
        private let lock = NSLock()
        private var _asked: [(command: String, prompt: String)] = []
        var answer: String? = "done"
        var asked: [(command: String, prompt: String)] { lock.withLock { _asked } }
        var run: MacGlassCommandInstall.Privileged {
            { [self] command, prompt in
                lock.withLock { _asked.append((command, prompt)) }
                return answer
            }
        }
    }

    @Test("what is there: nothing, this copy's command, another copy's, or something else named glass")
    func states() async throws {
        try await withFolder { root in
            let manager = FileManager.default
            let here = try Self.command(in: root, copy: "here")
            let other = try Self.command(in: root, copy: "other")
            let link = root.appendingPathComponent("bin/glass")
            #expect(MacGlassCommandInstall.state(link: link, command: here) == .absent)
            try manager.createSymbolicLink(at: link, withDestinationURL: here)
            #expect(MacGlassCommandInstall.state(link: link, command: here) == .installed)
            try manager.removeItem(at: link)
            try manager.createSymbolicLink(at: link, withDestinationURL: other)
            #expect(MacGlassCommandInstall.state(link: link, command: here) == .elsewhere)
            try manager.removeItem(at: other)
            #expect(MacGlassCommandInstall.state(link: link, command: here) == .elsewhere, "a copy that's gone")
            try manager.removeItem(at: link)
            try manager.createSymbolicLink(atPath: link.path, withDestinationPath: "/bin/echo")
            #expect(MacGlassCommandInstall.state(link: link, command: here) == .taken, "a link to another program")
            try manager.removeItem(at: link)
            try Data("#!/bin/sh\n".utf8).write(to: link)
            #expect(MacGlassCommandInstall.state(link: link, command: here) == .taken, "a program of its own")
        }
    }

    @Test("a folder the person can write: linked there, no password; another copy's link replaced; another glass kept")
    func installHere() async throws {
        try await withFolder { root in
            let manager = FileManager.default
            let here = try Self.command(in: root, copy: "here")
            let other = try Self.command(in: root, copy: "other")
            let link = root.appendingPathComponent("bin/glass")
            let admin = Admin()
            #expect(await MacGlassCommandInstall.install(command: here, link: link, privileged: admin.run) == .done)
            #expect(try manager.destinationOfSymbolicLink(atPath: link.path) == here.path)
            try manager.removeItem(at: link)
            try manager.createSymbolicLink(at: link, withDestinationURL: other)
            #expect(await MacGlassCommandInstall.install(command: here, link: link, privileged: admin.run) == .done)
            #expect(MacGlassCommandInstall.state(link: link, command: here) == .installed, "another copy's link replaced")
            #expect(await MacGlassCommandInstall.remove(command: here, link: link, privileged: admin.run) == .done)
            #expect(MacGlassCommandInstall.state(link: link, command: here) == .absent)
            try Data("theirs\n".utf8).write(to: link)
            guard case .failed = await MacGlassCommandInstall.install(command: here, link: link, privileged: admin.run) else {
                Issue.record("installed over another program named glass")
                return
            }
            #expect(await MacGlassCommandInstall.remove(command: here, link: link, privileged: admin.run) == .done)
            #expect(try String(contentsOf: link, encoding: .utf8) == "theirs\n", "never touched")
            #expect(admin.asked.isEmpty, "no password asked")
        }
    }

    @Test("a folder the person can't write, or that isn't there: their password asked, the paths quoted; a cancel is no failure")
    func installAsAdministrator() async throws {
        try await withFolder { root in
            let here = try Self.command(in: root, copy: "here")
            let link = root.appendingPathComponent("not there/bin/glass")
            let admin = Admin()
            #expect(await MacGlassCommandInstall.install(command: here, link: link, privileged: admin.run) == .done)
            let asked = try #require(admin.asked.first)
            let folder = "'" + link.deletingLastPathComponent().path + "'"
            #expect(asked.command == "/bin/mkdir -p \(folder) && if [ -e '\(link.path)' ] && [ ! -L '\(link.path)' ]; then exit 3; fi"
                        + " && /bin/ln -sfh '\(here.path)' '\(link.path)'")
            #expect(asked.prompt.hasPrefix("Glass Power Tools wants to put the glass command in"))
            admin.answer = "canceled\n"
            #expect(await MacGlassCommandInstall.install(command: here, link: link, privileged: admin.run) == .canceled)
            admin.answer = "failed number 3: "
            guard case .failed(let taken) = await MacGlassCommandInstall.install(command: here, link: link, privileged: admin.run),
                  taken.hasPrefix("Something else named glass") else {
                Issue.record("the shell's refusal of a file that isn't a link wasn't said")
                return
            }
            admin.answer = nil
            guard case .failed(let words) = await MacGlassCommandInstall.install(command: here, link: link, privileged: admin.run) else {
                Issue.record("osascript not running wasn't a failure")
                return
            }
            #expect(words.contains("full path"), "says what still works")
        }
    }

    @Test("removing from a folder the person can't write: only a link, with their password")
    func removeAsAdministrator() async throws {
        try await withFolder { root in
            let manager = FileManager.default
            let here = try Self.command(in: root, copy: "here")
            let bin = root.appendingPathComponent("bin")
            let link = bin.appendingPathComponent("glass")
            try manager.createSymbolicLink(at: link, withDestinationURL: here)
            try manager.setAttributes([.posixPermissions: 0o555], ofItemAtPath: bin.path)
            defer { try? manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin.path) }
            #expect(MacGlassCommandInstall.needsPassword(link: link))
            let admin = Admin()
            #expect(await MacGlassCommandInstall.remove(command: here, link: link, privileged: admin.run) == .done)
            #expect(admin.asked.map(\.command) == ["if [ -L '\(link.path)' ]; then /bin/rm '\(link.path)'; fi"])
        }
    }
}
#endif
