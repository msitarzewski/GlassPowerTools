//
//  File.swift
//  
//
//  Created by Miguel de Icaza on 3/4/20.
//

import Foundation
#if !os(iOS) && !os(tvOS) && !os(Windows)

/**
 * APIs to assist in controlling a Unix pseudo-terminal from Swift.
 *
 *This provides a wrapper for
 * the libc `forkpty`API in the form of `fork(andExec:args:env:desiredWindowSize:` method,
 * `setWinSize` and `availableBytes`
 */
public class PseudoTerminalHelpers {
    private struct CStringArray {
        let base: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>
        let count: Int
    }

    private static func allocateCStringArray(_ strings: [String]) -> CStringArray? {
        let base = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: strings.count + 1)
        var initializedCount = 0

        for (index, string) in strings.enumerated() {
            guard let duplicated = strdup(string) else {
                for cleanupIndex in 0..<initializedCount {
                    free(base[cleanupIndex])
                }
                base.deallocate()
                return nil
            }
            base[index] = duplicated
            initializedCount += 1
        }

        base[strings.count] = nil
        return CStringArray(base: base, count: strings.count)
    }

    private static func freeCStringArray(_ array: CStringArray) {
        for index in 0..<array.count {
            free(array.base[index])
        }
        array.base.deallocate()
    }

    /**
     * This method both forks and executes the provided command under a Pseudo Terminal (pty)
     * - Parameter andExec: the name of the executable to run
     * - Parameter args: arguments to be passed to the executable
     * - Parameter env: the environment variables for the child process
     * - Parameter desiredWindowSize: the window size that will be set on the pseudo terminal.
     *
     * - Returns: nil on error, or a tuple containing the process ID, and the file descriptor to the primary side of the newly created pseudo-terminal.
     */
    public static func fork (andExec: String, args: [String], env: [String], currentDirectory: String? = nil, desiredWindowSize: inout winsize) -> (pid: pid_t, masterFd: Int32)?
    {
        fork(andExec: andExec, args: args, env: env, currentDirectory: currentDirectory,
             desiredWindowSize: &desiredWindowSize, descriptorListRoom: nil)
    }

    /// `fork(andExec:args:env:currentDirectory:desiredWindowSize:)`, with the room of the child's list of open
    /// descriptors on macOS (PATCHES.md S8) given: nil, every descriptor open now and 256 more. Tests make it small,
    /// so the list is taken more than once, or 0, so there is none and every number up to the ceiling is closed.
    static func fork (andExec: String, args: [String], env: [String], currentDirectory: String?,
                      desiredWindowSize: inout winsize, descriptorListRoom: Int?) -> (pid: pid_t, masterFd: Int32)?
    {
        guard let cArgs = allocateCStringArray(args) else {
            return nil
        }
        guard let cEnv = allocateCStringArray(env) else {
            freeCStringArray(cArgs)
            return nil
        }
        guard let cExecutable = strdup(andExec) else {
            freeCStringArray(cEnv)
            freeCStringArray(cArgs)
            return nil
        }

        var cCurrentDirectory: UnsafeMutablePointer<CChar>?
        if let currentDirectory {
            guard let duplicatedCurrentDirectory = strdup(currentDirectory) else {
                free(cExecutable)
                freeCStringArray(cEnv)
                freeCStringArray(cArgs)
                return nil
            }
            cCurrentDirectory = duplicatedCurrentDirectory
        }

        defer {
            freeCStringArray(cArgs)
            freeCStringArray(cEnv)
            free(cExecutable)
            if let cCurrentDirectory {
                free(cCurrentDirectory)
            }
        }

        // Glass Power Tools (PATCHES.md S8): the child starts as a new process would, as GlassSpawn starts tmux:
        // default signals, none blocked, and none of the host's descriptors but the terminal. Without this the shell
        // and everything it runs kept every descriptor the app had open without close-on-exec: its connections,
        // and the primary side of every earlier tab's terminal, which reads that tab's output and types into it.
        // Everything is built before fork; the child makes only async-signal-safe calls until execve (checked in
        // the compiler's output, 2026-12-09: sigaction, close, proc_pidinfo's one system call, chdir, sigprocmask,
        // execve, _exit). The signal reset is upstream main's (2026-12); the rest is ours.
        var defaultAction = sigaction()
#if canImport(Darwin)
        defaultAction.__sigaction_u.__sa_handler = SIG_DFL
#elseif canImport(Musl)
        defaultAction.__sa_handler.sa_handler = SIG_DFL
#else
        defaultAction.__sigaction_handler.sa_handler = SIG_DFL
#endif
        sigemptyset(&defaultAction.sa_mask)
        defaultAction.sa_flags = 0
        var emptyMask = sigset_t()
        sigemptyset(&emptyMask)
        var everySignal = sigset_t()
        sigfillset(&everySignal)
        // Where the open descriptors can't be listed, every number is tried up to a ceiling: on macOS the most a
        // process may hold, since a descriptor opened before the soft limit was lowered stays open above it; elsewhere
        // the soft limit, as upstream.
        var descriptorCeiling = getdtablesize()
#if os(macOS)
        // The child lists its open descriptors and closes those, as tmux's and OpenSSH's closefrom do on macOS:
        // trying every number up to a 245,760 limit added 34 ms to a shell's start; the list takes 0.3 ms. Its room
        // is made here, since the child must not allocate: every descriptor open now, and 256 more opened meanwhile.
        // libproc's header calls its interfaces private and subject to change; proc_pidinfo has been exported since
        // macOS 10.5 and is one system call (xnu libsyscall/wrappers/libproc/libproc.c).
        let listEntrySize = MemoryLayout<proc_fdinfo>.stride
        let listRoom = descriptorListRoom
            ?? Int(max(proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, nil, 0), 0)) / listEntrySize + 256
        let listBytes = Int32(listRoom * listEntrySize)
        let openDescriptors = UnsafeMutablePointer<proc_fdinfo>.allocate(capacity: listRoom)
        defer { openDescriptors.deallocate() }
        var perProcessMaximum: Int32 = 0
        var perProcessMaximumSize = MemoryLayout<Int32>.size
        if sysctlbyname("kern.maxfilesperproc", &perProcessMaximum, &perProcessMaximumSize, nil, 0) == 0 {
            descriptorCeiling = max(descriptorCeiling, perProcessMaximum)
        }
#endif

        // Every signal is blocked across the fork, so none of the app's handlers can run in the child before the
        // reset; the parent's mask comes back as soon as forkpty returns, and the child's just before execve.
        var parentMask = sigset_t()
        guard pthread_sigmask(SIG_SETMASK, &everySignal, &parentMask) == 0 else {
            return nil
        }

        var master: Int32 = 0

        let pid = forkpty(&master, nil, nil, &desiredWindowSize)
        if pid == 0 {
            var number: Int32 = 1
            while number < NSIG {
                if number != SIGKILL && number != SIGSTOP {
#if canImport(Darwin)
                    // Every other signal below NSIG can be reset on Darwin: a failure is a shell that would start
                    // with the app's signals, so it doesn't start.
                    if sigaction(number, &defaultAction, nil) != 0 {
                        _exit(127)
                    }
#else
                    _ = sigaction(number, &defaultAction, nil)
#endif
                }
                number += 1
            }
            // forkpty left the terminal as 0, 1 and 2 and closed the primary side.
            var closedByList = false
#if os(macOS)
            // A full list may have left some out: those listed are closed and the list taken again, until one has
            // room to spare. A list that fails (none: 0, 1 and 2 are always open), or a full one of which nothing
            // closed, leaves it to the ceiling, best effort; every other round closes some, so this ends.
            while true {
                let listedBytes = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, openDescriptors, listBytes)
                let listedCount = listedBytes > 0 ? Int(listedBytes) / listEntrySize : 0
                if listedCount == 0 {
                    break
                }
                var closedCount = 0
                var index = 0
                while index < listedCount {
                    let descriptor = openDescriptors[index].proc_fd
                    if descriptor > STDERR_FILENO && close(descriptor) == 0 {
                        closedCount += 1
                    }
                    index += 1
                }
                if listedCount < listRoom {
                    closedByList = true
                    break
                }
                if closedCount == 0 {
                    break
                }
            }
#endif
            if !closedByList {
                var descriptor: Int32 = STDERR_FILENO + 1
                while descriptor < descriptorCeiling {
                    _ = close(descriptor)
                    descriptor += 1
                }
            }
            if let cCurrentDirectory {
                _ = chdir(cCurrentDirectory)
            }
            if sigprocmask(SIG_SETMASK, &emptyMask, nil) != 0 {
                _exit(127)
            }

            _ = execve(cExecutable, cArgs.base, cEnv.base)
            _exit(127)
        }
        // Fails only for an unknown first argument (EINVAL).
        _ = pthread_sigmask(SIG_SETMASK, &parentMask, nil)
        if pid < 0 {
            return nil
        }
        return (pid, master)
    }
    
    /**
     * Sets the window size of the underlying pseudo terminal.
     * - Parameter masterPtyDescriptor: a pseudo-terminal master file descriptor, as returned by fork(andExec:)
     * - Returns: the value from calling the ioctl
     */
    public static func setWinSize (masterPtyDescriptor: Int32, windowSize: inout winsize) -> Int32
    {
#if os(macOS)
        return ioctl(masterPtyDescriptor, TIOCSWINSZ, &windowSize)
#else
	return ioctl(masterPtyDescriptor, UInt(TIOCSWINSZ), &windowSize)
#endif
    }
    
    /**
     * Returns the number of available bytes to be read from the file descriptor
     */
    public static func availableBytes (fd: Int32) -> (status: Int32, size: Int32)
    {
        var size: Int32 = 0
        let status = ioctl (fd, 0x4004667f /* FIONREAD */, &size)
        return (status, size)
    }
}
#endif
