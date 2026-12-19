#if os(macOS) || os(Linux)
import Foundation
import Testing

@testable import SwiftTerm

/// A local process's exit status, read when its exit event comes (PATCHES.md S9). The event can come a moment before
/// the child can be collected: under load, 6 of 18,000 children that exited 7 weren't collectable yet at the event
/// (2026-12-19, twelve probes at once), and each was then reported as a clean exit. The fake waits below stand in for
/// the kernel's timing, which a test can't arrange.
@Suite("A local process's exit status")
struct LocalProcessExitStatusTests {
    /// `waitpid`'s answers in turn, and the process and options each call was made with.
    private final class FakeWait {
        enum Answer { case notYet, collected(Int32), failed(Int32) }
        var answers: [Answer]
        var calls: [(pid: pid_t, options: Int32)] = []
        var options: [Int32] { calls.map(\.options) }
        var pids: Set<pid_t> { Set(calls.map(\.pid)) }

        init(_ answers: [Answer]) { self.answers = answers }

        func wait(_ pid: pid_t, _ status: UnsafeMutablePointer<Int32>, _ options: Int32) -> pid_t {
            calls.append((pid, options))
            switch answers.isEmpty ? .failed(ECHILD) : answers.removeFirst() {
            case .notYet:
                return 0
            case .collected(let value):
                status.pointee = value
                return pid
            case .failed(let code):
                errno = code
                return -1
            }
        }
    }

    private static let exited7: Int32 = 7 << 8

    @Test("collectable at once: read without blocking")
    func readsACollectableChildWithoutBlocking() {
        let fake = FakeWait([.collected(Self.exited7)])
        #expect(LocalProcess.collect(4242, wait: fake.wait) == .collected(Self.exited7))
        #expect(fake.options == [WNOHANG])
        #expect(fake.pids == [4242])
    }

    @Test("not collectable yet at the exit event: said so, not read as a clean exit")
    func aChildNotYetCollectableIsSaidSo() {
        let fake = FakeWait([.notYet])
        #expect(LocalProcess.collect(4242, wait: fake.wait) == .notYet)
        #expect(fake.options == [WNOHANG])
    }

    @Test("waited for when not collectable yet, and its own status read")
    func waitsForAChildNotYetCollectable() {
        let fake = FakeWait([.notYet, .collected(Self.exited7)])
        #expect(LocalProcess.exitStatus(of: 4242, wait: fake.wait) == Self.exited7, "read as a clean exit")
        #expect(fake.options == [WNOHANG, 0])
        #expect(fake.pids == [4242])
    }

    @Test("already collected: no status known, not a clean exit, and no wait")
    func anAlreadyCollectedChildHasNoStatus() {
        let fake = FakeWait([.failed(ECHILD)])
        #expect(LocalProcess.collect(4242, wait: fake.wait) == .collected(nil))
        #expect(fake.options == [WNOHANG])
        let again = FakeWait([.failed(ECHILD)])
        #expect(LocalProcess.exitStatus(of: 4242, wait: again.wait) == nil)
        #expect(again.options == [WNOHANG], "waited on after there was nothing to collect")
    }

    @Test("a wait a signal interrupts is made again")
    func anInterruptedWaitIsMadeAgain() {
        let fake = FakeWait([.failed(EINTR), .notYet, .failed(EINTR), .collected(Self.exited7)])
        #expect(LocalProcess.exitStatus(of: 4242, wait: fake.wait) == Self.exited7)
        #expect(fake.options == [WNOHANG, WNOHANG, 0, 0])
    }

    @Test("no process: nothing waited on (0 and -1 would wait on others)")
    func noProcessIsNeverWaitedOn() {
        for pid: pid_t in [0, -1] {
            let fake = FakeWait([.collected(Self.exited7)])
            #expect(LocalProcess.collect(pid, wait: fake.wait) == .collected(nil))
            #expect(LocalProcess.exitStatus(of: pid, wait: fake.wait) == nil)
            #expect(fake.calls.isEmpty, "waited on \(pid)")
        }
    }

    /// Starts `sh -c script` as a plain child (no terminal) and waits until it has exited, not yet collected: what
    /// the exit event says.
    private func exitedChild(_ script: String) throws -> pid_t {
        var pid: pid_t = 0
        let argv: [UnsafeMutablePointer<CChar>?] = [strdup("/bin/sh"), strdup("-c"), strdup(script), nil]
        defer { argv.forEach { free($0) } }
        try #require(posix_spawn(&pid, "/bin/sh", nil, nil, argv, environ) == 0)
        var info = siginfo_t()
        var waited: Int32
        repeat { waited = waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT) } while waited == -1 && errno == EINTR
        if waited != 0 {
            var status: Int32 = 0
            while waitpid(pid, &status, 0) == -1 && errno == EINTR {}
        }
        try #require(waited == 0)
        return pid
    }

    @Test("a real child that exited 7", .timeLimit(.minutes(1)))
    func aRealChild() throws {
        let pid = try exitedChild("exit 7")
        #expect(LocalProcess.exitStatus(of: pid) == Self.exited7)
        // Collected: nothing is left behind, and asking again knows no status.
        #expect(LocalProcess.exitStatus(of: pid) == nil)
    }

    private final class Delegate: LocalProcessDelegate {
        let lock = NSLock()
        var codes: [Int32?] = []
        func processTerminated(_ source: LocalProcess, exitCode: Int32?) { lock.withLock { codes.append(exitCode) } }
        func dataReceived(slice: ArraySlice<UInt8>) {}
        func getWindowSize() -> winsize { winsize(ws_row: 24, ws_col: 80, ws_xpixel: 0, ws_ypixel: 0) }
    }

    #if os(macOS)
    /// The whole way: a process started under a pseudo-terminal, its exit event, its status. macOS only: the exit
    /// event's source is made only there (a second model's review, 2026-12-19).
    @Test("a process that exits 7 is said to have exited 7", .timeLimit(.minutes(1)))
    func aStartedProcessReportsItsStatus() async throws {
        let delegate = Delegate()
        let process = LocalProcess(delegate: delegate, dispatchQueue: DispatchQueue(label: "exit-status-test"))
        process.startProcess(executable: "/bin/sh", args: ["-c", "exit 7"], environment: ["PATH=/usr/bin:/bin"])
        let deadline = ContinuousClock.now + .seconds(10)
        while delegate.lock.withLock({ delegate.codes.isEmpty }), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(delegate.lock.withLock { delegate.codes } == [Self.exited7])
        withExtendedLifetime(process) {}
    }
    #endif

    /// An exit event for a process this one no longer runs (its end of file came first, and a restart started
    /// another): the earlier child is collected, and nothing is said about the one running now.
    @Test("an earlier process's exit event says nothing of the one running now", .timeLimit(.minutes(1)))
    func anEarlierProcessesExitIsNotTheCurrentOnes() async throws {
        let delegate = Delegate()
        let queue = DispatchQueue(label: "exit-status-test")
        let process = LocalProcess(delegate: delegate, dispatchQueue: queue)
        let earlier = try exitedChild("exit 3")
        queue.sync { process.processTerminated(pid: earlier) }
        // Let a background wait, had one been started, come back.
        try await Task.sleep(for: .milliseconds(200))
        queue.sync {}
        #expect(delegate.lock.withLock { delegate.codes }.isEmpty, "reported as the running process's exit")
        var status: Int32 = 0
        #expect(waitpid(earlier, &status, WNOHANG) == -1 && errno == ECHILD, "the earlier child was left uncollected")
        withExtendedLifetime(process) {}
    }
}
#endif
