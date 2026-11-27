//
//  LiveRemoteShellFolderTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  The folder a local tab's ssh shell is in, asked of a real server (2026-11-27): two interactive sessions made by
//  this Mac's own `ssh`, as a terminal tab makes them, each `cd`-ed somewhere; the script run over the app's own SSH
//  connection, as the Editor runs it; each session told apart and its folder named. Through the loopback tunnel the
//  live tests use, the server sees the tunnel's port, not this Mac's, so the start times are what tell the sessions
//  apart here; the port is checked by hand against a server reached directly (task note, 2026-11-27).
//
//  Gated on the same environment as the other live SSH tests, and a key file for `/usr/bin/ssh`:
//
//      GPT_SSH_TEST_HOST=127.0.0.1 GPT_SSH_TEST_PORT=2223 GPT_SSH_TEST_USER=casey \
//      GPT_SSH_TEST_KEY_PATH=$HOME/.ssh/<test VM key> swift test --filter LiveRemoteShellFolder
//
//  Makes a folder under /tmp on the server and removes it; the sessions end with the test. No shell or tmux runs on
//  this Mac: only ssh clients.
//

#if os(macOS)
import Foundation
import Testing
import GlasSecretStore
import GlassSSHTransport
import GlassTerminalEmulator
@testable import GlassTerminal

@Suite("A local tab's ssh shell found on a real server (gated)", .serialized,
       .enabled(if: LiveRemoteEnvironment.isConfigured && LiveRemoteEnvironment.keyPath != nil,
                "no test host: set GPT_SSH_TEST_HOST, GPT_SSH_TEST_USER and GPT_SSH_TEST_KEY_PATH"))
struct LiveRemoteShellFolderTests {

    /// An interactive session as a terminal tab holds one: this Mac's ssh, a terminal on the server, its input ours.
    final class TabSession {
        let process = Process()
        private let input = Pipe()
        private let output = Pipe()

        init(knownHosts: URL) throws {
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
            process.arguments = [
                "-tt", "-p", String(LiveRemoteEnvironment.port), "-i", LiveRemoteEnvironment.keyPath!,
                "-o", "BatchMode=yes", "-o", "IdentitiesOnly=yes", "-o", "LogLevel=ERROR",
                "-o", "UserKnownHostsFile=\(knownHosts.path)", "-o", "StrictHostKeyChecking=accept-new",
                "\(LiveRemoteEnvironment.user!)@\(LiveRemoteEnvironment.host!)",
            ]
            process.standardInput = input
            process.standardOutput = output
            process.standardError = output
            output.fileHandleForReading.readabilityHandler = { _ = $0.availableData }
            try process.run()
        }

        func type(_ line: String) {
            input.fileHandleForWriting.write(Data((line + "\n").utf8))
        }

        /// What the tab knows about its ssh, read as the app reads it.
        var clue: TerminalRemoteShellSession.Clue {
            let pid = process.processIdentifier
            let port = UInt16(LiveRemoteEnvironment.port)
            return TerminalRemoteShellSession.Clue(
                program: "ssh", process: pid, startedAt: TerminalProcessTable.startTime(of: pid),
                localPorts: TerminalProcessTable.connections(of: pid).filter { $0.remotePort == port }.map(\.localPort),
                user: LiveRemoteEnvironment.user
            )
        }

        func end() {
            type("exit")
            output.fileHandleForReading.readabilityHandler = nil
            if process.isRunning { process.terminate() }
        }
    }

    private func connect() async throws -> (SSHTransport, UUID) {
        let endpoint = SSHEndpoint(host: LiveRemoteEnvironment.host!, port: LiveRemoteEnvironment.port,
                                   username: LiveRemoteEnvironment.user!)
        let hop = SSHHop(displayName: "live shell folder test", endpoint: endpoint, credential: .custom("integration"),
                         options: SSHConnectionOptions(keepAliveInterval: 15))
        let transport = SSHTransport(route: SSHRoute(target: hop), credentials: LiveCredentialResolver(),
                                     trustStore: InMemoryHostTrustStore(), trustDecider: TrustThisRun())
        let owner = UUID()
        _ = await transport.acquire(owner: owner)
        try await transport.connect()
        return (transport, owner)
    }

    /// The folder `clue`'s shell is in, asked as the Editor asks it; asked again for a few seconds while the session
    /// starts and its `cd` arrives.
    @MainActor
    private func folder(for clue: TerminalRemoteShellSession.Clue, expecting expected: String,
                        transport: SSHTransport) async throws -> String {
        var last: Result<String, any Error> = .failure(TerminalRemoteShellSession.Failure(.notFound, on: "the VM"))
        for _ in 0..<20 {
            do {
                let found = try await TerminalRemoteShellSession.folder(for: clue, on: "the VM") { line, limit in
                    let output = try await transport.run(line, timeout: limit)
                    return (output.exitStatus, output.standardOutput)
                }
                last = .success(found)
                if found == expected { break }
            } catch {
                last = .failure(error)
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        return try last.get()
    }

    @Test("two sessions a few seconds apart, each in a folder of its own: each found, its folder named")
    @MainActor func twoSessions() async throws {
        let (transport, owner) = try await connect()
        let root = "/tmp/glass-shell-live-\(UUID().uuidString.prefix(8))"
        let first = root + "/first"
        let second = root + "/second folder"
        _ = try await transport.execute("mkdir -p '\(first)' '\(second)'")
        let knownHosts = FileManager.default.temporaryDirectory.appending(path: "glass-live-known-\(UUID().uuidString)")
        var sessions: [TabSession] = []
        do {
            let a = try TabSession(knownHosts: knownHosts)
            sessions.append(a)
            try await Task.sleep(for: .seconds(1))
            a.type("cd '\(first)'")
            // Far enough apart to be told apart by when they started: the server's start times are to the second.
            try await Task.sleep(for: .seconds(4))
            let b = try TabSession(knownHosts: knownHosts)
            sessions.append(b)
            try await Task.sleep(for: .seconds(1))
            b.type("cd '\(second)'")

            #expect(try await folder(for: a.clue, expecting: first, transport: transport) == first)
            #expect(try await folder(for: b.clue, expecting: second, transport: transport) == second)

            // tmux on the server, in the second session: the folder its pane is in.
            b.type("tmux -L glass-live new -s live")
            try await Task.sleep(for: .seconds(1))
            b.type("cd '\(first)'")
            #expect(try await folder(for: b.clue, expecting: first, transport: transport) == first)
            b.type("exit")
            _ = try? await transport.execute("tmux -L glass-live kill-server")
        } catch {
            sessions.forEach { $0.end() }
            _ = try? await transport.execute("rm -rf '\(root)'")
            await transport.release(owner: owner)
            try? FileManager.default.removeItem(at: knownHosts)
            throw error
        }
        sessions.forEach { $0.end() }
        _ = try? await transport.execute("rm -rf '\(root)'")
        await transport.release(owner: owner)
        try? FileManager.default.removeItem(at: knownHosts)
    }
}
#endif
