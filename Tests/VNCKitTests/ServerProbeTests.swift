import Foundation
import Network
import Testing
@testable import VNCKit

/// What answers on a machine's Screen Sharing port (2026-12-06: a Mac saved as Remote Desktop).
struct ServerProbeTests {
    @Test func greetingsSayWhoAnswered() {
        #expect(RFBServerProbe.answer(greeting: Array("RFB 003.889\n".utf8)) == .mac)
        #expect(RFBServerProbe.answer(greeting: Array("RFB 003.008\n".utf8)) == .vnc)
        #expect(RFBServerProbe.answer(greeting: Array("RFB 003.003\n".utf8)) == .vnc)
        #expect(RFBServerProbe.answer(greeting: Array("SSH-2.0-Open".utf8)) == nil)
        #expect(RFBServerProbe.answer(greeting: Array("RFB 003.889".utf8)) == nil)
        #expect(RFBServerProbe.answer(greeting: []) == nil)
    }

    @Test(.timeLimit(.minutes(1))) func aMacsGreetingIsAMac() async throws {
        let server = try GreetingServer(Array("RFB 003.889\n".utf8))
        defer { server.stop() }
        let port = try await server.ready()
        #expect(await RFBServerProbe.probe(host: "127.0.0.1", port: port) == .mac)
        // Nothing is sent: the probe reads and closes, so no sign-in starts.
        #expect(await server.receivedBytes() == 0)
    }

    @Test(.timeLimit(.minutes(1))) func anotherServersGreetingIsVNC() async throws {
        let server = try GreetingServer(Array("RFB 003.008\n".utf8))
        defer { server.stop() }
        let port = try await server.ready()
        #expect(await RFBServerProbe.probe(host: "127.0.0.1", port: port) == .vnc)
    }

    @Test(.timeLimit(.minutes(1))) func nothingListeningIsNoAnswer() async throws {
        let server = try GreetingServer([])
        let port = try await server.ready()
        server.stop()
        try await Task.sleep(for: .milliseconds(100))
        #expect(await RFBServerProbe.probe(host: "127.0.0.1", port: port) == nil)
    }

    /// A server that takes the connection and says nothing is given up on at the timeout, not waited on.
    @Test(.timeLimit(.minutes(1))) func aSilentServerTimesOut() async throws {
        let server = try GreetingServer([])
        defer { server.stop() }
        let port = try await server.ready()
        let start = ContinuousClock.now
        #expect(await RFBServerProbe.probe(host: "127.0.0.1", port: port, timeout: .milliseconds(300)) == nil)
        #expect(ContinuousClock.now - start < .seconds(5))
    }
}

/// Sends `greeting` to each connection, holds it open, and counts what the client sent.
private final class GreetingServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "greeting-server")
    private let lock = NSLock()
    private var received = 0
    private var connections: [NWConnection] = []

    init(_ greeting: [UInt8]) throws {
        listener = try NWListener(using: .tcp, on: .any)
        listener.newConnectionHandler = { [weak self, queue] connection in
            guard let self else { return }
            lock.withLock { connections.append(connection) }
            connection.start(queue: queue)
            if !greeting.isEmpty { connection.send(content: Data(greeting), completion: .contentProcessed { _ in }) }
            receive(on: connection)
        }
    }

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] content, _, isComplete, error in
            guard let self else { return }
            lock.withLock { received += content?.count ?? 0 }
            if error == nil, !isComplete { receive(on: connection) }
        }
    }

    func ready() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UInt16, any Error>) in
            // The listener's queue is serial; the flag only stops a second resume.
            let resumed = ResumedFlag()
            listener.stateUpdateHandler = { [listener] state in
                guard !resumed.value else { return }
                switch state {
                case .ready:
                    resumed.value = true
                    continuation.resume(returning: listener.port?.rawValue ?? 0)
                case .failed(let error):
                    resumed.value = true
                    continuation.resume(throwing: error)
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }

    /// What the client sent, after a moment for it to arrive.
    func receivedBytes() async -> Int {
        try? await Task.sleep(for: .milliseconds(200))
        return lock.withLock { received }
    }

    func stop() {
        listener.cancel()
        lock.withLock { for connection in connections { connection.cancel() } }
    }
}

private final class ResumedFlag: @unchecked Sendable {
    var value = false
}
