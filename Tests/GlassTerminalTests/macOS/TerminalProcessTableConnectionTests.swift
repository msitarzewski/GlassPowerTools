#if os(macOS)
import Darwin
import Foundation
import Testing
import GlassTerminalEmulator

/// What tells a server which of its SSH sessions a local tab's `ssh` made (2026-11-27): when the ssh process started
/// and its connection's port here, which the server sees as the session's client port. Read from this test's own
/// process, holding a real connection.
@Suite("This Mac's process table: when a process started, and its connections")
struct TerminalProcessTableConnectionTests {

    /// A listening socket on the loopback address and a socket connected to it, closed after `body`.
    private func withLoopbackConnection(_ body: (_ local: UInt16, _ remote: UInt16) throws -> Void) throws {
        let listener = socket(AF_INET, SOCK_STREAM, 0)
        try #require(listener >= 0)
        defer { close(listener) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        let length = socklen_t(MemoryLayout<sockaddr_in>.size)
        try #require(withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(listener, $0, length) }
        } == 0)
        try #require(listen(listener, 1) == 0)
        let remote = try port(of: listener)

        let client = socket(AF_INET, SOCK_STREAM, 0)
        try #require(client >= 0)
        defer { close(client) }
        address.sin_port = in_port_t(remote).bigEndian
        try #require(withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(client, $0, length) }
        } == 0)
        try body(try port(of: client), remote)
    }

    private func port(of descriptor: Int32) throws -> UInt16 {
        var address = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        try #require(withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        } == 0)
        return UInt16(bigEndian: address.sin_port)
    }

    @Test("a connection this process holds: its port here and the port it reaches")
    func aConnection() throws {
        try withLoopbackConnection { local, remote in
            let connections = TerminalProcessTable.connections(of: getpid())
            #expect(connections.contains(.init(localPort: local, remotePort: remote)), "\(connections) has no \(local)→\(remote)")
            // The listening socket is no connection.
            #expect(!connections.contains { $0.localPort == remote })
        }
        #expect(TerminalProcessTable.connections(of: 0).isEmpty)
    }

    @Test("when a process started: before now, and within the test run")
    func startTime() throws {
        let started = try #require(TerminalProcessTable.startTime(of: getpid()))
        #expect(started <= Date())
        #expect(started > Date().addingTimeInterval(-6 * 3600))
        #expect(TerminalProcessTable.startTime(of: 0) == nil)
    }
}
#endif
