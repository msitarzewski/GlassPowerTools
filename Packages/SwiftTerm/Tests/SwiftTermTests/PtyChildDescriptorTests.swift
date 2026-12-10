#if os(macOS) || os(Linux)
import Dispatch
import Foundation
import XCTest

@testable import SwiftTerm

/// A program started under a pseudo-terminal starts as a new process would (PATCHES.md S8): only the terminal of the
/// host's descriptors, which forkpty and execve would otherwise hand it (a host's connections, and the primary side
/// of another terminal it runs, were among them), and default signals, none blocked.
///
/// Some tests change state the whole test process shares (the descriptor limit, a signal's disposition): only around
/// the fork, restored and checked as soon as it returns. XCTest runs a process's tests one at a time.
final class PtyChildDescriptorTests: XCTestCase {
    private struct Started {
        let pid: pid_t
        let primary: Int32
    }

    private struct Finished {
        let output: String
        let status: Int32

        var exitedCleanly: Bool { status & 0x7f == 0 && (status >> 8) & 0xff == 0 }
        /// The signal that ended it, if one did.
        var signal: Int32? {
            let number = status & 0x7f
            return number != 0 && number != 0x7f ? number : nil
        }
    }

    private struct ChildFailure: Error, CustomStringConvertible {
        let description: String
    }

    /// `/bin/sh -c script` under a pseudo-terminal; `listRoom` as `PseudoTerminalHelpers.fork`'s.
    private func start(_ script: String, listRoom: Int? = nil) throws -> Started {
        var size = winsize(ws_row: 24, ws_col: 80, ws_xpixel: 0, ws_ypixel: 0)
        let started = PseudoTerminalHelpers.fork(andExec: "/bin/sh", args: ["/bin/sh", "-c", script],
                                                 env: ["PATH=/usr/bin:/bin"], currentDirectory: nil,
                                                 desiredWindowSize: &size, descriptorListRoom: listRoom)
        let (pid, primary) = try XCTUnwrap(started, "not started (\(errno))")
        return Started(pid: pid, primary: primary)
    }

    /// What it printed and how it ended, within ten seconds by the monotonic clock; one still running then is killed
    /// and the test fails.
    private func finish(_ started: Started) throws -> Finished {
        let (pid, primary) = (started.pid, started.primary)
        defer { close(primary) }
        let deadline = DispatchTime.now().uptimeNanoseconds + 10_000_000_000
        func remainingMilliseconds() -> Int32 {
            let now = DispatchTime.now().uptimeNanoseconds
            return now >= deadline ? 0 : Int32(min((deadline - now) / 1_000_000, 10_000))
        }
        var reaped = false
        func stop(_ reason: String) -> ChildFailure {
            if !reaped {
                kill(pid, SIGKILL)
                var status: Int32 = 0
                while waitpid(pid, &status, 0) == -1 && errno == EINTR {}
            }
            return ChildFailure(description: reason)
        }
        guard fcntl(primary, F_SETFL, fcntl(primary, F_GETFL) | O_NONBLOCK) == 0 else {
            throw stop("couldn't make the terminal nonblocking (\(errno))")
        }

        var output = [UInt8]()
        var buffer = [UInt8](repeating: 0, count: 1024)
        reading: while true {
            let remaining = remainingMilliseconds()
            if remaining == 0 { throw stop("no end within ten seconds: \(String(decoding: output, as: UTF8.self))") }
            var request = pollfd(fd: primary, events: Int16(POLLIN), revents: 0)
            let ready = poll(&request, 1, remaining)
            if ready < 0 {
                if errno == EINTR { continue }
                throw stop("poll failed (\(errno))")
            }
            if ready == 0 { continue }
            while true {
                let count = read(primary, &buffer, buffer.count)
                if count > 0 {
                    output += buffer[0..<count]
                    if remainingMilliseconds() == 0 { continue reading }
                    continue
                }
                // The end: nothing more, or EIO once the terminal's last holder closed it.
                if count == 0 || errno == EIO { break reading }
                if errno == EAGAIN || errno == EINTR { continue reading }
                throw stop("read failed (\(errno))")
            }
        }

        var status: Int32 = 0
        while true {
            let result = waitpid(pid, &status, WNOHANG)
            if result == pid {
                reaped = true
                break
            }
            if result == -1 && errno == ECHILD {
                reaped = true
                throw stop("reaped elsewhere")
            }
            if result == -1 && errno != EINTR { throw stop("waitpid failed (\(errno))") }
            if remainingMilliseconds() == 0 { throw stop("no exit within ten seconds") }
            usleep(10_000)
        }
        return Finished(output: String(decoding: output, as: UTF8.self), status: status)
    }

    private func run(_ script: String, listRoom: Int? = nil) throws -> Finished {
        try finish(start(script, listRoom: listRoom))
    }

    /// `count` descriptors at `lowest` or above, copies of pipe ends, where the shell doesn't reach for numbers of its
    /// own; open across exec, as descriptors the host never marked.
    private func inheritableDescriptors(_ count: Int, atLeast lowest: Int32) throws -> [Int32] {
        var copies = [Int32]()
        do {
            while copies.count < count {
                var ends: [Int32] = [-1, -1]
                guard pipe(&ends) == 0 else { throw ChildFailure(description: "no pipe (\(errno))") }
                defer { close(ends[0]); close(ends[1]) }
                for end in ends where copies.count < count {
                    let copy = fcntl(end, F_DUPFD, lowest)
                    guard copy >= lowest else { throw ChildFailure(description: "no copy at \(lowest) or above (\(errno))") }
                    copies.append(copy)
                    guard fcntl(copy, F_GETFD) & FD_CLOEXEC == 0 else { throw ChildFailure(description: "\(copy) closes on exec") }
                }
            }
        } catch {
            copies.forEach { close($0) }
            throw error
        }
        return copies
    }

    private func probe(_ descriptors: [Int32]) -> String {
        "for n in \(descriptors.map(String.init).joined(separator: " ")); do if [ -e /dev/fd/$n ]; then echo kept-$n; else echo gone-$n; fi; done"
    }

    private func assertGone(_ descriptors: [Int32], _ finished: Finished, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(finished.exitedCleanly, "status \(finished.status): \(finished.output)", file: file, line: line)
        XCTAssertFalse(finished.output.contains("kept-"), finished.output, file: file, line: line)
        for descriptor in descriptors {
            XCTAssertTrue(finished.output.contains("gone-\(descriptor)"), finished.output, file: file, line: line)
        }
    }

    func testTheChildDoesNotKeepTheHostsDescriptors() throws {
        let descriptors = try inheritableDescriptors(2, atLeast: 200)
        defer { descriptors.forEach { close($0) } }
        let finished = try run(probe(descriptors) + "; [ -t 0 ] && echo terminal")
        assertGone(descriptors, finished)
        XCTAssertTrue(finished.output.contains("terminal"), "and its input is still the terminal: \(finished.output)")
    }

    func testAnotherTerminalsPrimarySideIsNotKept() throws {
        let first = try start("exec /bin/sleep 5")
        defer {
            kill(first.pid, SIGKILL)
            var status: Int32 = 0
            while waitpid(first.pid, &status, 0) == -1 && errno == EINTR {}
            close(first.primary)
        }
        XCTAssertEqual(fcntl(first.primary, F_GETFD) & FD_CLOEXEC, 0, "open across exec, as forkpty leaves it")
        assertGone([first.primary], try run(probe([first.primary])))
    }

#if os(macOS)
    /// A list with no room for every descriptor is taken again once those listed are closed.
    func testAFullListIsTakenAgain() throws {
        let descriptors = try inheritableDescriptors(24, atLeast: 200)
        defer { descriptors.forEach { close($0) } }
        assertGone(descriptors, try run(probe(descriptors), listRoom: 8))
    }

    /// `descriptors` at 1,500 or above, then a soft limit of 1,024 below them for the fork only, as a host that
    /// lowered its limit after opening them; the child, as `listRoom` has it.
    private func startAboveALoweredLimit(listRoom: Int?) throws -> (descriptors: [Int32], started: Started) {
        var original = rlimit()
        guard getrlimit(RLIMIT_NOFILE, &original) == 0 else { throw ChildFailure(description: "no limit (\(errno))") }
        if original.rlim_cur < 2048 {
            var raised = original
            raised.rlim_cur = min(2048, original.rlim_max)
            try XCTSkipUnless(raised.rlim_cur == 2048 && setrlimit(RLIMIT_NOFILE, &raised) == 0,
                              "no room for a descriptor at 1,500")
        }
        let descriptors: [Int32]
        do {
            descriptors = try inheritableDescriptors(2, atLeast: 1500)
        } catch {
            XCTAssertEqual(setrlimit(RLIMIT_NOFILE, &original), 0, "limit restored")
            throw error
        }
        var lowered = original
        lowered.rlim_cur = 1024
        guard setrlimit(RLIMIT_NOFILE, &lowered) == 0 else {
            descriptors.forEach { close($0) }
            XCTAssertEqual(setrlimit(RLIMIT_NOFILE, &original), 0, "limit restored")
            throw ChildFailure(description: "couldn't lower the limit (\(errno))")
        }
        let started = Result { try start(probe(descriptors), listRoom: listRoom) }
        XCTAssertEqual(setrlimit(RLIMIT_NOFILE, &original), 0, "limit restored")
        do {
            return (descriptors, try started.get())
        } catch {
            descriptors.forEach { close($0) }
            throw error
        }
    }

    /// A descriptor opened before the host lowered its limit stays open above it; closing every number up to the
    /// limit missed it. The list has it.
    func testADescriptorAboveALoweredLimitIsNotKept() throws {
        let (descriptors, started) = try startAboveALoweredLimit(listRoom: nil)
        defer { descriptors.forEach { close($0) } }
        assertGone(descriptors, try finish(started))
    }

    /// With no list, every number is closed up to the most a process may hold, not the soft limit.
    func testWithoutAListTheCeilingIsThePerProcessMaximum() throws {
        let (descriptors, started) = try startAboveALoweredLimit(listRoom: 0)
        defer { descriptors.forEach { close($0) } }
        assertGone(descriptors, try finish(started))
    }
#endif

    /// A signal the host ignores would stay ignored across exec, and one it blocks would stay blocked: the shell
    /// gets neither. Each script signals itself; a shell with default signals, none blocked, ends there.
    func testTheChildStartsWithDefaultSignalsNoneBlocked() throws {
        var ignore = sigaction()
#if canImport(Darwin)
        ignore.__sigaction_u.__sa_handler = SIG_IGN
#else
        ignore.__sigaction_handler.sa_handler = SIG_IGN
#endif
        sigemptyset(&ignore.sa_mask)
        var previousAction = sigaction()
        guard sigaction(SIGUSR1, &ignore, &previousAction) == 0 else { throw ChildFailure(description: "SIGUSR1 (\(errno))") }
        let ignored = Result { try start("kill -USR1 $$; echo survived") }
        XCTAssertEqual(sigaction(SIGUSR1, &previousAction, nil), 0, "SIGUSR1 restored")
        let whenIgnored = try finish(ignored.get())
        XCTAssertEqual(whenIgnored.signal, SIGUSR1, "status \(whenIgnored.status): \(whenIgnored.output)")
        XCTAssertFalse(whenIgnored.output.contains("survived"), whenIgnored.output)

        var held = sigset_t()
        sigemptyset(&held)
        sigaddset(&held, SIGUSR2)
        var previousMask = sigset_t()
        guard pthread_sigmask(SIG_BLOCK, &held, &previousMask) == 0 else { throw ChildFailure(description: "SIGUSR2 (\(errno))") }
        let blocked = Result { try start("kill -USR2 $$; echo survived") }
        XCTAssertEqual(pthread_sigmask(SIG_SETMASK, &previousMask, nil), 0, "mask restored")
        let whenBlocked = try finish(blocked.get())
        XCTAssertEqual(whenBlocked.signal, SIGUSR2, "status \(whenBlocked.status): \(whenBlocked.output)")
        XCTAssertFalse(whenBlocked.output.contains("survived"), whenBlocked.output)
    }
}
#endif
