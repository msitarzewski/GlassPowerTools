//
//  TerminalSSHCommand.swift
//  Glass Power Tools — GlassTerminal
//
//  A local terminal running ssh (2026-11-26): its shell is on another machine, and the folder this Mac has for the
//  terminal is the one ssh was started in. Open Folder in Editor there brought forward the Editor window holding that
//  Mac folder, never the server's. What the terminal runs, and the machine its command line names.
//

import Foundation

nonisolated enum TerminalSSHCommand {
    /// Programs that put a terminal's shell on another machine, by the name tmux or the process table gives the
    /// foreground program.
    static func isRemoteShell(_ program: String) -> Bool {
        ["ssh", "autossh", "mosh", "mosh-client"].contains(name(program))
    }

    /// The name people know it by: "mosh" for mosh's client, "ssh" for autossh, which runs ssh.
    static func knownName(_ program: String) -> String {
        switch name(program) {
        case "mosh", "mosh-client": "mosh"
        default: "ssh"
        }
    }

    /// ssh's options that take a value (ssh(1), OpenSSH 10); `-M` is a flag there.
    private static let sshValued: Set<Character> = Set("BbcDEeFIiJLlmOoPpQRSWw")
    /// autossh's own `-M port`, on top of ssh's.
    private static let autosshValued: Set<Character> = sshValued.union(["M"])

    /// The machine an ssh or autossh command line names: `alpha` in `ssh -p 2222 me@alpha uptime`, with the user and
    /// an `ssh://` URI's port left off. Nil when the command line is not one of theirs or names no machine. The
    /// arguments as the process table gives them, each whole: joined by spaces, `-o ProxyCommand="sleep 600" alpha`
    /// read as connecting to `600` (seen in the VM, 2026-11-26).
    static func destination(in words: [String]) -> String? {
        guard let first = words.first else { return nil }
        let valued: Set<Character>
        switch name(first) {
        case "ssh": valued = sshValued
        case "autossh": valued = autosshValued
        default: return nil
        }
        var index = 1
        while index < words.count {
            let word = words[index]
            if word == "--" {
                index += 1
                break
            }
            guard word.hasPrefix("-"), word.count > 1 else { break }
            // Flags run together (`-vt`). The first that takes a value takes the rest of the word, or the next word
            // when it ends the word.
            var takesNextWord = false
            for (offset, flag) in word.dropFirst().enumerated() where valued.contains(flag) {
                takesNextWord = offset == word.count - 2
                break
            }
            index += takesNextWord ? 2 : 1
        }
        guard index < words.count else { return nil }
        return host(of: words[index])
    }

    /// `alpha` from `alpha`, `me@alpha`, `ssh://me@alpha:2222` and `ssh://[2001:db8::1]:22`.
    static func host(of destination: String) -> String? {
        var rest = Substring(destination)
        let isURI = rest.hasPrefix("ssh://")
        if isURI { rest = rest.dropFirst("ssh://".count) }
        if let at = rest.lastIndex(of: "@") { rest = rest[rest.index(after: at)...] }
        if isURI {
            if let slash = rest.firstIndex(of: "/") { rest = rest[..<slash] }
            if rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                rest = rest[rest.index(after: rest.startIndex)..<close]
            } else if let colon = rest.firstIndex(of: ":") {
                rest = rest[..<colon]
            }
        }
        return rest.isEmpty ? nil : String(rest)
    }

    /// The host name `ssh -G <destination>` says ssh would connect to: the configuration's `HostName` for an alias, the
    /// destination itself otherwise. `ssh -G` prints the configuration and connects to nothing.
    static func hostName(fromConfiguration output: String) -> String? {
        configuration(from: output).hostName
    }

    /// What `ssh -G` says ssh would do: connect to `hostName` on `port`, signed in as `user`.
    struct Configuration: Equatable, Sendable {
        var hostName: String?
        var user: String?
        var port: UInt16?
    }

    static func configuration(from output: String) -> Configuration {
        var configuration = Configuration()
        for line in output.split(whereSeparator: \.isNewline) {
            let words = line.split(separator: " ", maxSplits: 1)
            guard words.count == 2 else { continue }
            let value = words[1].trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty else { continue }
            switch words[0] {
            case "hostname" where configuration.hostName == nil: configuration.hostName = value
            case "user" where configuration.user == nil: configuration.user = value
            case "port" where configuration.port == nil: configuration.port = UInt16(value)
            default: break
            }
        }
        return configuration
    }

    private static func name(_ program: String) -> String {
        (program as NSString).lastPathComponent
    }
}
