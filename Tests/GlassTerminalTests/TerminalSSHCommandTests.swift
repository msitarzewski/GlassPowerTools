//
//  TerminalSSHCommandTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  A local terminal running ssh (2026-11-26): which programs put its shell on another machine, and the machine an
//  ssh command line names, as the process table gives it (arguments joined by spaces).
//

import Testing
@testable import GlassTerminal

@Suite("What a local terminal's ssh connects to")
struct TerminalSSHCommandTests {

    @Test("ssh, autossh and mosh put the shell on another machine; a shell, an editor or scp do not")
    func remoteShells() {
        for program in ["ssh", "/usr/bin/ssh", "autossh", "mosh", "mosh-client"] {
            #expect(TerminalSSHCommand.isRemoteShell(program), "\(program)")
        }
        for program in ["zsh", "-zsh", "vim", "scp", "sftp", "sshd", "ssh-agent", "node"] {
            #expect(!TerminalSSHCommand.isRemoteShell(program), "\(program)")
        }
        #expect(TerminalSSHCommand.knownName("mosh-client") == "mosh")
        #expect(TerminalSSHCommand.knownName("autossh") == "ssh")
    }

    @Test("the machine a command line names, past options and their values")
    func destinations() {
        let cases: [(String, String?)] = [
            ("ssh alpha", "alpha"),
            ("/usr/bin/ssh me@alpha", "alpha"),
            ("ssh -p 2222 me@alpha uptime", "alpha"),
            ("ssh -p2222 alpha", "alpha"),
            ("ssh -vt alpha top", "alpha"),
            ("ssh -i ~/.ssh/key -J bravo -o StrictHostKeyChecking=no alpha", "alpha"),
            ("ssh -L 8080:localhost:80 -N alpha", "alpha"),
            ("ssh -vl me alpha", "alpha"),           // -l takes the next word when it ends the flags
            ("ssh -lme alpha", "alpha"),             // …or the rest of its own
            ("ssh -A -X -- alpha", "alpha"),
            ("ssh ssh://me@alpha.example.com:2222", "alpha.example.com"),
            ("ssh ssh://[2001:db8::1]:22", "2001:db8::1"),
            ("ssh me@192.0.2.7", "192.0.2.7"),
            ("autossh -M 20000 -f -N alpha", "alpha"),  // autossh's -M takes a port
            ("ssh -M -S /tmp/control alpha", "alpha"),   // ssh's -M takes none
            ("ssh", nil),
            ("ssh -p 22", nil),
            ("zsh", nil),
            ("scp file alpha:", nil),
        ]
        for (line, host) in cases {
            #expect(TerminalSSHCommand.destination(in: line.split(separator: " ").map(String.init)) == host, "\(line)")
        }
    }

    @Test("an argument holding a space is one argument: the VM's ssh read as connecting to “600”")
    func argumentsWithSpaces() {
        #expect(TerminalSSHCommand.destination(in: ["ssh", "-o", "ProxyCommand=sleep 600", "alpha"]) == "alpha")
        #expect(TerminalSSHCommand.destination(in: ["ssh", "-i", "/Users/me/My Keys/id", "me@alpha", "ls -la"]) == "alpha")
        #expect(TerminalSSHCommand.destination(in: []) == nil)
    }

    @Test("the host name ssh -G gives a destination")
    func configuredHostName() {
        let dump = "user me\nhostname 192.0.2.7\nport 22\naddressfamily any\n"
        #expect(TerminalSSHCommand.hostName(fromConfiguration: dump) == "192.0.2.7")
        #expect(TerminalSSHCommand.hostName(fromConfiguration: "user me\nport 22\n") == nil)
        #expect(TerminalSSHCommand.hostName(fromConfiguration: "") == nil)
    }

    @Test("the account and port ssh -G gives a destination")
    func configuredAccountAndPort() {
        let dump = "user casey\nhostname 192.0.2.7\nport 2222\naddressfamily any\n"
        #expect(TerminalSSHCommand.configuration(from: dump) == .init(hostName: "192.0.2.7", user: "casey", port: 2222))
        #expect(TerminalSSHCommand.configuration(from: "port none\n") == .init())
    }
}
