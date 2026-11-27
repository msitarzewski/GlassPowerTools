//
//  GlassEditorOpeningTests.swift
//  Glass Power Tools — GlassEditorTests
//
//  A window opening something on another machine (2026-11-26). It showed nothing while its connection was made, and
//  could pass for another Editor window come forward; it now says what it is opening and where. And a folder the
//  machine names — its home, or where a local tab's ssh shell is there (2026-11-27): the window first, the path from
//  the machine, and the home folder, saying why, when the shell's folder can't be found.
//

import Foundation
import Testing
import GlassLayers
import GlassConnectionKit
@testable import GlassEditor

@MainActor
@Suite("An Editor window opening something on another machine")
struct GlassEditorOpeningTests {

    private func runtime() -> GlassEditorRuntime {
        GlassEditorRuntime(layers: GlassLayerStore.forTest(),
                           defaults: UserDefaults.forTest(suiteName: "editor.opening.\(UUID().uuidString)")!)
    }

    /// A machine whose connection waits until the test lets it through, so the window can be looked at while it
    /// connects. Its home folder is `home`.
    @MainActor private final class GatedMachine {
        var connections = 0
        var home: String? = "/home/me"
        var refuses = false
        /// What a command run there prints, and the command lines run.
        var answer = ""
        var commandLines: [String] = []
        private var waiting: [CheckedContinuation<Void, Never>] = []

        var isConnecting: Bool { !waiting.isEmpty }

        func access() async throws -> any GlassEditorFileAccess {
            connections += 1
            await withCheckedContinuation { waiting.append($0) }
            if refuses { throw GlassEditorRemoteAccessError.machineNotInLibrary }
            let home = home
            return GlassEditorRemoteFileAccess(
                listing: { _ in [] }, read: { _ in Data() }, write: { _, _, _ in nil }, stat: { _ in nil },
                command: { [self] line, _ in
                    commandLines.append(line)
                    return GlassEditorCommandOutput(exitStatus: 0, standardOutput: Data(answer.utf8))
                },
                realPath: { path in
                    guard let home else { return path }
                    return path == "." ? home : path
                }
            )
        }

        func letThrough() {
            let released = waiting
            waiting = []
            for continuation in released { continuation.resume() }
        }
    }

    private func settle(_ until: () -> Bool, turns: Int = 400) async {
        for _ in 0..<turns where !until() { await Task.yield() }
    }

    @Test("while it connects, the window says what it is opening and on which machine; then the folder takes its place")
    func sayingItIsConnecting() async throws {
        let runtime = runtime()
        let machine = GatedMachine()
        runtime.remoteAccess = { _ in try await machine.access() }

        let project = GlassEditorProject(hostID: HostID(), path: "/srv/app")
        let window = try #require(runtime.openProject(project, reach: .overSSH(host: "bravo")))
        let workspace = runtime.workspace(for: window)
        await settle { machine.isConnecting }

        #expect(workspace.opening == GlassEditorOpening(folder: "app", machine: "bravo"))
        #expect(workspace.opening?.title == "Opening “app” on bravo…")

        machine.letThrough()
        await settle { !workspace.projects.isEmpty }
        #expect(workspace.projects.map(\.path) == ["/srv/app"])
        #expect(workspace.opening == nil, "the window still said it was opening once the folder was there")
    }

    @Test("a connection that fails says why, and the window stops saying it is opening")
    func aFailedConnection() async throws {
        let runtime = runtime()
        let machine = GatedMachine()
        machine.refuses = true
        runtime.remoteAccess = { _ in try await machine.access() }

        let window = try #require(runtime.openProject(GlassEditorProject(hostID: HostID(), path: "/srv/app"),
                                                      reach: .overSSH(host: "bravo")))
        let workspace = runtime.workspace(for: window)
        await settle { machine.isConnecting }
        machine.letThrough()
        await settle { workspace.message != nil }

        #expect(workspace.message != nil)
        #expect(workspace.opening == nil)
    }

    @Test("a machine's home folder: the window first, connecting once, then the folder the machine names")
    func theHomeFolder() async throws {
        let runtime = runtime()
        let machine = GatedMachine()
        runtime.remoteAccess = { _ in try await machine.access() }
        let host = HostID()

        let window = try #require(runtime.openHomeFolder(on: host, reach: .overSSH(host: "bravo")))
        let workspace = runtime.workspace(for: window)
        await settle { machine.isConnecting }
        #expect(workspace.opening == GlassEditorOpening(folder: nil, machine: "bravo"))
        #expect(workspace.opening?.title == "Opening the home folder on bravo…")
        // Asked again while it connects: the same window, and no second connection.
        #expect(runtime.openHomeFolder(on: host, reach: .overSSH(host: "bravo")) == window)

        machine.letThrough()
        await settle { !workspace.projects.isEmpty }
        #expect(workspace.projects.map(\.path) == ["/home/me"])
        #expect(workspace.projects.first?.hostID == host)
        #expect(workspace.opening == nil)
        #expect(machine.connections == 1)
        // Asked again once it is open: the window that has it, as any project's.
        #expect(runtime.openHomeFolder(on: host, reach: .overSSH(host: "bravo")) == window)
        #expect(machine.connections == 1)
    }

    @Test("a home folder another window turns out to have: that one is shown, and this one goes")
    func aHomeFolderAlreadyOpen() async throws {
        let runtime = runtime()
        let machine = GatedMachine()
        runtime.remoteAccess = { _ in try await machine.access() }
        let host = HostID()

        // The home folder opened as a folder, from the Files browser, before anything knew it was home.
        let first = try #require(runtime.openProject(GlassEditorProject(hostID: host, path: "/home/me"),
                                                     reach: .overSSH(host: "bravo")))
        await settle { machine.isConnecting }
        machine.letThrough()
        let holder = runtime.workspace(for: first)
        await settle { !holder.projects.isEmpty }
        runtime.noteFrontmost(first)

        let second = try #require(runtime.openHomeFolder(on: host, reach: .overSSH(host: "bravo")))
        let workspace = runtime.workspace(for: second)
        #expect(second != first, "it can't know it is home until the machine says")
        await settle { machine.isConnecting }
        let requestsBefore = runtime.presentationSerial
        machine.letThrough()
        await settle { workspace.supersededBy != nil }

        #expect(workspace.supersededBy == first)
        #expect(workspace.projects.isEmpty, "the second window opened the folder too")
        #expect(runtime.presentationSerial == requestsBefore + 1)
        #expect(runtime.requestedWindowID == first)
    }

    @Test("a machine that can't say where home is says so in the window")
    func noHomeSaid() async throws {
        let runtime = runtime()
        let machine = GatedMachine()
        machine.home = nil
        runtime.remoteAccess = { _ in try await machine.access() }

        let window = try #require(runtime.openHomeFolder(on: HostID(), reach: .overSSH(host: "bravo")))
        let workspace = runtime.workspace(for: window)
        await settle { machine.isConnecting }
        machine.letThrough()
        await settle { workspace.message != nil }

        #expect(workspace.message == GlassEditorHomeFolderError.notSaid.errorDescription)
        #expect(workspace.projects.isEmpty)
        #expect(workspace.opening == nil)
    }

    // MARK: A folder the machine names

    /// Where a terminal's shell is (2026-11-27), as the composition root asks it: a command run over the window's own
    /// connection, whose output names the folder.
    private struct Unfound: LocalizedError {
        var errorDescription: String? { "No shell on bravo came from this tab." }
    }

    private func terminalLookup(key: String = "ssh 4242") -> GlassEditorFolderLookup {
        GlassEditorFolderLookup(place: .terminal, key: key) { access in
            guard let output = try await access.run("where-is-the-shell", timeLimit: .seconds(20)) else { throw Unfound() }
            let path = String(decoding: output.standardOutput, as: UTF8.self)
            guard !path.isEmpty else { throw Unfound() }
            return path
        }
    }

    @Test("a terminal's folder: the window says so, the machine is asked over that connection, and its answer opens")
    func aTerminalsFolder() async throws {
        let runtime = runtime()
        let machine = GatedMachine()
        machine.answer = "/srv/app/src/"
        runtime.remoteAccess = { _ in try await machine.access() }
        let host = HostID()

        let window = try #require(runtime.openFolder(on: host, reach: .overSSH(host: "bravo"), lookup: terminalLookup()))
        let workspace = runtime.workspace(for: window)
        await settle { machine.isConnecting }
        #expect(workspace.opening?.title == "Opening the terminal’s folder on bravo…")
        #expect(workspace.opening?.windowTitle == "bravo")
        // Asked again while it looks: the same window, one connection. Another terminal's: a window of its own.
        #expect(runtime.openFolder(on: host, reach: .overSSH(host: "bravo"), lookup: terminalLookup()) == window)
        let other = try #require(runtime.openFolder(on: host, reach: .overSSH(host: "bravo"),
                                                    lookup: terminalLookup(key: "ssh 5151")))
        #expect(other != window)

        machine.letThrough()
        await settle { !workspace.projects.isEmpty }
        #expect(workspace.projects.map(\.path) == ["/srv/app/src"])
        #expect(workspace.projects.first?.hostID == host)
        #expect(workspace.message == nil)
        #expect(workspace.opening == nil)
        #expect(machine.commandLines.first == "where-is-the-shell")
    }

    @Test("a terminal's folder the machine can't name: its home folder opens instead, and the window says why")
    func aTerminalsFolderNotFound() async throws {
        let runtime = runtime()
        let machine = GatedMachine()
        machine.answer = ""
        runtime.remoteAccess = { _ in try await machine.access() }

        let window = try #require(runtime.openFolder(on: HostID(), reach: .overSSH(host: "bravo"),
                                                     lookup: terminalLookup()))
        let workspace = runtime.workspace(for: window)
        await settle { machine.isConnecting }
        machine.letThrough()
        await settle { !workspace.projects.isEmpty }

        #expect(workspace.projects.map(\.path) == ["/home/me"])
        #expect(workspace.message == "No shell on bravo came from this tab. Your home folder on bravo is open instead.")
        #expect(workspace.opening == nil)
        #expect(machine.connections == 1, "home was asked over a second connection")
    }

    @Test("a terminal's folder the machine can't name, nor its home: the window says why, and opens nothing")
    func aTerminalsFolderNorHome() async throws {
        let runtime = runtime()
        let machine = GatedMachine()
        machine.answer = ""
        machine.home = nil
        runtime.remoteAccess = { _ in try await machine.access() }

        let window = try #require(runtime.openFolder(on: HostID(), reach: .overSSH(host: "bravo"),
                                                     lookup: terminalLookup()))
        let workspace = runtime.workspace(for: window)
        await settle { machine.isConnecting }
        machine.letThrough()
        await settle { workspace.message != nil }

        #expect(workspace.message == "No shell on bravo came from this tab.")
        #expect(workspace.projects.isEmpty)
        #expect(workspace.opening == nil)
    }
}
