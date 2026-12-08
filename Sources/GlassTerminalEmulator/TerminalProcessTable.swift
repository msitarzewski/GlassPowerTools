//
//  TerminalProcessTable.swift
//  Glass Power Tools — GlassTerminalEmulator
//
//  What this Mac's process table says about a terminal's foreground program (2026-10-14): its
//  process group, from the terminal's shell, and that group leader's command line — how a local
//  terminal tells which AI agent it runs (`TerminalAgent`, in GlassTerminal). Read-only, and only
//  for processes this user may already inspect.
//

#if os(macOS)
import Darwin
import Foundation

public enum TerminalProcessTable {
    /// The foreground process group of the terminal `shell` runs on: its controlling terminal's.
    public static func foregroundGroup(ofShell shell: pid_t) -> pid_t? {
        guard shell > 0 else { return nil }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(shell, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        let group = pid_t(bitPattern: info.e_tpgid)
        return group > 0 ? group : nil
    }

    /// A process's parent; nil where it cannot be read (agent tabs, phase 2: who is asking).
    public static func parent(of process: pid_t) -> pid_t? {
        guard process > 0 else { return nil }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(process, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        let parent = pid_t(bitPattern: info.pbi_ppid)
        return parent > 0 ? parent : nil
    }

    /// A process and its ancestors, nearest first, up to launchd or `limit` steps: the chain a tab's pane is in when
    /// the process runs in that tab.
    public static func lineage(of process: pid_t, limit: Int = 64,
                               parent: (pid_t) -> pid_t? = { TerminalProcessTable.parent(of: $0) }) -> [pid_t] {
        var chain: [pid_t] = []
        var current: pid_t? = process
        while let pid = current, pid > 1, chain.count < limit, !chain.contains(pid) {
            chain.append(pid)
            current = parent(pid)
        }
        return chain
    }

    /// A process's command line, its arguments joined by spaces; nil where it cannot be read.
    public static func commandLine(of process: pid_t) -> String? {
        arguments(of: process)?.joined(separator: " ")
    }

    /// A process's arguments, each as it was given, its own name first: where one holds a space
    /// (`ssh -o ProxyCommand="sleep 600" alpha`) the joined command line can't say which word is
    /// which (2026-11-26). Nil where they cannot be read.
    public static func arguments(of process: pid_t) -> [String]? {
        guard process > 0 else { return nil }
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, process]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        // argc, then the executable's path, padding NULs, then argc NUL-terminated arguments.
        let argc = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
        guard argc > 0 else { return nil }
        var index = MemoryLayout<Int32>.size
        while index < size, buffer[index] != 0 { index += 1 }          // the executable path
        while index < size, buffer[index] == 0 { index += 1 }          // its padding
        var arguments: [String] = []
        while index < size, arguments.count < Int(argc) {
            let start = index
            while index < size, buffer[index] != 0 { index += 1 }
            arguments.append(String(decoding: buffer[start..<index], as: UTF8.self))
            index += 1
        }
        return arguments.isEmpty ? nil : arguments
    }

    /// When a process started, by this Mac's clock; nil where it cannot be read.
    public static func startTime(of process: pid_t) -> Date? {
        guard process > 0 else { return nil }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(process, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec)
                    + TimeInterval(info.pbi_start_tvusec) / 1_000_000)
    }

    /// The terminal device a process runs on, by its path (`/dev/ttys004`); nil for none, or where it cannot be read
    /// (AppleScript's `tty`, 2026-12-03).
    public static func terminalDevice(of process: pid_t) -> String? {
        guard process > 0 else { return nil }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(process, PROC_PIDTBSDINFO, 0, &info, size) == size,
              info.e_tdev != UInt32.max, info.e_tdev != 0,
              let name = devname(dev_t(bitPattern: info.e_tdev), S_IFCHR) else { return nil }
        return "/dev/" + String(cString: name)
    }

    /// The names of the processes on a terminal device, oldest process id first, as `ps -t` lists them; empty where
    /// the path is no terminal or the table can't be read (AppleScript's `processes`, 2026-12-03).
    public static func processNames(onTerminal path: String) -> [String] {
        guard let device = device(ofTerminal: path) else { return [] }
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_TTY, device]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        let stride = MemoryLayout<kinfo_proc>.stride
        // Room for a few started between the two calls.
        var found = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 8)
        size = found.count * stride
        guard sysctl(&mib, 4, &found, &size, nil, 0) == 0 else { return [] }
        return found.prefix(size / stride)
            .sorted { $0.kp_proc.p_pid < $1.kp_proc.p_pid }
            .map { process in
                withUnsafeBytes(of: process.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            }
    }

    /// The device number of a terminal device's path; nil for anything else. Only a character device: any other file's
    /// `st_rdev` is 0, which is `/dev/console`'s, and would list the processes on the console.
    static func device(ofTerminal path: String) -> dev_t? {
        var status = stat()
        guard stat(path, &status) == 0, status.st_mode & S_IFMT == S_IFCHR else { return nil }
        return status.st_rdev
    }

    /// A TCP connection a process holds: its port here and the port it reaches.
    public struct Connection: Equatable, Sendable {
        public let localPort: UInt16
        public let remotePort: UInt16

        public init(localPort: UInt16, remotePort: UInt16) {
            self.localPort = localPort
            self.remotePort = remotePort
        }
    }

    /// The TCP connections a process holds, established ones only: what tells which session on a server a local
    /// terminal's `ssh` made, the server seeing this port as the session's client port (2026-11-27). Empty where there
    /// are none or they cannot be read.
    public static func connections(of process: pid_t) -> [Connection] {
        guard process > 0 else { return [] }
        let needed = proc_pidinfo(process, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        // Room for a few opened since it was asked.
        var descriptors = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 8)
        let filled = descriptors.withUnsafeMutableBytes { buffer in
            proc_pidinfo(process, PROC_PIDLISTFDS, 0, buffer.baseAddress, Int32(buffer.count))
        }
        guard filled > 0 else { return [] }
        var connections: [Connection] = []
        for descriptor in descriptors.prefix(Int(filled) / stride)
        where descriptor.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var socket = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(process, descriptor.proc_fd, PROC_PIDFDSOCKETINFO, &socket, size) == size,
                  socket.psi.soi_kind == Int32(SOCKINFO_TCP) else { continue }
            let tcp = socket.psi.soi_proto.pri_tcp
            guard tcp.tcpsi_state == TSI_S_ESTABLISHED else { continue }
            // The ports are kept in network byte order.
            connections.append(Connection(
                localPort: UInt16(bigEndian: UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport)),
                remotePort: UInt16(bigEndian: UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_fport))
            ))
        }
        return connections
    }
}
#endif
