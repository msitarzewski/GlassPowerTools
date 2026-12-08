import Foundation
import Testing
import GlassConnectionKit
import GlassLayers
import GlassShell
@testable import GlassTerminal

/// A Mac's app kept on its own machine's tmux, read back by every device that asks the machine what runs there
/// (2026-12-02): Active lists one of that Mac's windows only while the app runs and holds it.
@Suite("A Mac's app on its own machine")
@MainActor
struct TerminalAppPresenceTests {
    private let work = UUID()
    private let logs = UUID()

    private func line(_ fields: [String]) -> String {
        ([TerminalTmux.appMarker] + fields).joined(separator: "\t")
    }

    @Test("A listing's app line is read on its own, never as a session")
    func appLineIsNotASession() throws {
        let output = "glass-1\t1\t1\t1790000000\nglass-2\t0\t1\t1790000000\n"
            + "__glass_home__\t/Users/ann\n"
            + line(["4242", "DEVICE-1", "Glass%20Power%20Tools", "\(work.uuidString),\(logs.uuidString)",
                    "/Applications/Glass Power Tools.app/Contents/MacOS/Glass Power Tools"]) + "\n"
            + "__glass_tmux_list_complete__\n"
        guard case .sessions(let sessions) = TerminalTmux.parse(output, requireComplete: true) else {
            Issue.record("not a complete list")
            return
        }
        #expect(sessions.map(\.name) == ["glass-1", "glass-2"])
        let app = try #require(TerminalTmux.parseApp(output))
        #expect(app.pid == 4242 && app.device == "DEVICE-1" && app.executable == "Glass Power Tools")
        #expect(app.windows == [work, logs])
        #expect(app.isRunning, "its process runs the app's executable")
    }

    @Test("An app whose process is gone, or now runs something else, isn't running")
    func goneOrReplaced() throws {
        let gone = try #require(TerminalTmux.parseApp(line(["4242", "DEVICE-1", "Glass%20Power%20Tools", "", ""])))
        #expect(!gone.isRunning, "no process by that id: the app quit or crashed")
        #expect(gone.windows.isEmpty)
        let replaced = try #require(TerminalTmux.parseApp(line(["4242", "DEVICE-1", "Glass%20Power%20Tools", "",
                                                                 "/usr/libexec/someone-else"])))
        #expect(!replaced.isRunning, "another program took its process id")
        let cut = try #require(TerminalTmux.parseApp(line(["4242", "DEVICE-1", "Glass%20Power%20Tools", "",
                                                            "Glass Power Tool"])))
        #expect(cut.isRunning, "the name cut to the kernel's 16 bytes is still the app")
        let short = try #require(TerminalTmux.parseApp(line(["4242", "DEVICE-1", "Glass%20Power%20Tools", "", "Glass"])))
        #expect(!short.isRunning, "a shorter name is another program")
        #expect(TerminalTmux.parseApp("glass-1\t0\t1\t1790000000\n") == nil, "a machine whose app keeps nothing")
        #expect(TerminalTmux.parseApp(line(["not-a-number", "DEVICE-1", "Glass", "", ""])) == nil)
    }

    @Test("What the app keeps is what a listing reads back, with tmux running or not")
    func keptContentsReadBack() throws {
        let kept = TerminalTmux.App(pid: 77, device: "DEVICE-1", executable: "Glass Power Tools", windows: [work],
                                    running: nil)
        let contents = try #require(kept.fileContents)
        #expect(contents == "77 DEVICE-1 Glass%20Power%20Tools \(work.uuidString)\n")
        // As `appScript` prints it: the file's words, then what runs as that process.
        let words = contents.split(whereSeparator: \.isWhitespace).map(String.init)
        let read = try #require(TerminalTmux.parseApp(line(words + ["/Applications/Glass Power Tools.app/Contents/MacOS/Glass Power Tools"])))
        #expect(read.pid == 77 && read.device == "DEVICE-1" && read.windows == [work] && read.isRunning)
        #expect(TerminalTmux.App(pid: 77, device: "two words", executable: "Glass", windows: [], running: nil)
            .fileContents == nil, "a device id the shell would split is never kept")
        let script = TerminalTmux.listScript(tmux: "tmux")
        let reads = script.components(separatedBy: "cat \"$HOME/\(TerminalTmux.appFile)\"").count - 1
        #expect(reads == 2, "read after a listing and when no tmux server runs: a Mac with no session still holds windows")

        // A machine with no tmux server answers its app and no session.
        let noServer = line(words + ["/Applications/Glass Power Tools.app/Contents/MacOS/Glass Power Tools"])
            + "\n__glass_tmux_list_complete__\n"
        #expect(TerminalTmux.parse(noServer, requireComplete: true) == .sessions([]))
        #expect(TerminalTmux.parseApp(noServer)?.windows == [work])
    }

    @Test("A machine's answer holds every session, those shown here too, and the app its Mac keeps there")
    func answerHoldsEverything() throws {
        let runtime = GlassTerminalRuntime(layers: GlassLayerStore.forTest())
        let capability = GlassTerminalCapability(runtime: runtime)
        let server = ServerConfiguration(name: "alpha", host: "192.0.2.10", port: 22, username: "casey")
        let shown = TerminalTmux.Session(name: "glass-1", attachedClients: 1, windows: 1, created: 100)
        let loose = TerminalTmux.Session(name: "glass-2", attachedClients: 0, windows: 1, created: 200)
        let app = TerminalTmux.App(pid: 77, device: "DEVICE-1", executable: "Glass Power Tools", windows: [work],
                                   running: "/Applications/Glass Power Tools.app/Contents/MacOS/Glass Power Tools")
        let report = capability.runningReport(local: nil, hosts: [(server, .sessions([shown, loose], app: app))])
        let answer = try #require(report.answered.first)
        #expect(answer.endpointID == EndpointID(rawValue: server.id))
        #expect(answer.sessions == [.init(name: "glass-1", created: 100), .init(name: "glass-2", created: 200)])
        #expect(answer.app == GlassAppPresence(device: "DEVICE-1", windows: [work], isRunning: true))
        #expect(report.sessions.compactMap(\.attachment?.created) == [100, 200],
                "a row says when its session was made, so a later one by its name isn't taken for it")

        let skipped = capability.runningReport(local: nil, hosts: [(server, .skipped("Not checked: it didn't answer."))])
        #expect(skipped.answered.isEmpty, "a machine that didn't answer confirms nothing")
    }

    #if os(macOS)
    @Test("This Mac's app as it keeps itself, in a file any device's listing reads")
    func macContents() throws {
        #expect(MacAppPresence.contents(device: "DEVICE-1", windows: [work], pid: 9, executable: "Glass Power Tools")
                == "9 DEVICE-1 Glass%20Power%20Tools \(work.uuidString)\n")
        #expect(MacAppPresence.contents(device: "DEVICE-1", windows: [], pid: 9, executable: nil) == nil)
        #expect(MacAppPresence.fileURL.path.hasSuffix("/Library/Application Support/Glass Power Tools/Open Windows"))

        // Written where it is asked for, its folder made: a temporary one, never this Mac's own.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Glass Power Tools/Open Windows")
        let contents = try #require(MacAppPresence.contents(device: "DEVICE-1", windows: [work, logs], pid: 9,
                                                            executable: "Glass Power Tools"))
        #expect(MacAppPresence.write(contents, to: url))
        #expect(try String(contentsOf: url, encoding: .utf8) == contents)
    }
    #endif
}
