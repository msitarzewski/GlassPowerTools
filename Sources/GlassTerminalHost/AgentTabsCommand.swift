//
//  AgentTabsCommand.swift
//  Glass Power Tools — GlassTerminalHost
//
//  The `glass` command (agent tabs, phase 2: `tasks/2026-11/2026-11-27_agent-tabs.md`). An agent in a tab that is
//  allowed to coordinate opens tabs beside it, starts other agents in them and types its instructions into them, in
//  the real terminal, where the person can watch (the owner, 2026-11-27: "send it instructions through the actual
//  terminal - NO through shell piping tricks"). The command is the Terminal Host helper run by another name: small,
//  signed as the app is, nothing of the app's linked. It asks the app over a Unix socket in the app's folder, one
//  request a connection; the app knows the caller by the process that connected, never by anything the caller says,
//  except where an agent's commands run under its shared server, not its tab: OpenCode's pane, and Codex's thread
//  when Codex runs its background service (2026-11-30).
//

import Foundation

#if os(macOS)
public nonisolated enum AgentTabs {
    /// The name the helper answers to as the command.
    public static let commandName = "glass"

    /// The app's folder for the socket and the command's link: `~/Library/Application Support/Glass Power Tools/agent-tabs`.
    public static func folder(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Application Support/Glass Power Tools/agent-tabs", isDirectory: true)
    }

    /// The socket the app listens on: `GLASS_AGENT_SOCKET` where a tab was given it, else the folder's.
    public static func socketPath(environment: [String: String] = ProcessInfo.processInfo.environment) -> String {
        if let path = environment["GLASS_AGENT_SOCKET"], !path.isEmpty { return path }
        return folder().appendingPathComponent("control.sock").path
    }

    /// The largest request or reply read: a brief is text, not a file's worth.
    public static let maximumMessage = 1 << 20

    // MARK: The protocol

    public enum Verb: String, Codable, Sendable, CaseIterable {
        case open, send, read, wait, list, close
        /// The servers the person lets agents on this Mac open tabs on (D129).
        case servers
        /// One of the person's own devices asks, over SSH, to allow a tab to coordinate or stop it (D124): `glass device
        /// SIGNED`, run by Glass Power Tools on Vision Pro, iPad or iPhone, never by an agent. The app acts only on a
        /// request signed with the key its devices share in iCloud Keychain, which nothing else on the Mac can read.
        case device
    }

    /// What `wait` waits for.
    public enum Until: String, Codable, Sendable, CaseIterable {
        /// A permission, a question, a login.
        case needsInput = "needs-input"
        /// At rest, finished or not.
        case idle
        /// Finished a piece of work.
        case done
        /// Its program ended, or its tab closed.
        case exited
        /// Any of those.
        case any
    }

    public struct Request: Codable, Equatable, Sendable {
        public var verb: Verb
        /// The workers it names (send, read, wait, close: one, or several for wait).
        public var handles: [String] = []
        /// open: the agent to start by name (`codex`, `claude`, `pi`…), or a command line.
        public var agent: String?
        public var command: [String]?
        /// open: a command line typed as written, for an agent that gave `open_tab` its command as one string ("sleep
        /// 300"), not word by word (Pi on a local model, 2026-12-01: quoted as one word, the tab said "command not
        /// found"). Never set by the `glass` command, whose words come from a shell that has already split them.
        public var line: String?
        public var directory: String?
        public var name: String?
        /// open: the saved server the tab is on, by its name or address; nil for the machine the asking tab is on. Only
        /// one the person allowed (D129). `directory` is then the server's, as given.
        public var server: String?
        /// send: the text, and whether Enter follows it.
        public var text: String?
        public var submit: Bool = true
        /// read: how many lines.
        public var lines: Int?
        /// wait: what for, and for how long at most, in seconds.
        public var until: Until?
        public var timeout: Double?
        /// The caller's tmux pane, which the app takes only from OpenCode (`openCodeSession`), where the caller's own
        /// processes can't name its tab: its shared server hands each command its own tab's pane.
        public var tmuxPane: String?
        /// `OPENCODE_SESSION_ID`: the command is OpenCode's.
        public var openCodeSession: String?
        /// `CODEX_THREAD_ID`: the Codex thread that ran the command. Codex's background service, which serves every
        /// Codex on the Mac, runs its commands with its own environment, `TMUX_PANE` the tab it was started from (the
        /// owner's Mac, 2026-11-30), so the app goes by the thread instead.
        public var codexThread: String?
        /// wait: asked again after the app restarted during it (an update), which forgot when the last message was
        /// sent: a tab at rest now counts as there.
        public var resumed: Bool?
        /// device: the signed request, as the device gave it; read only by the app.
        public var grant: String?

        public init(verb: Verb) { self.verb = verb }
    }

    public struct Worker: Codable, Equatable, Sendable {
        public var handle: String
        public var name: String
        public var agent: String?
        public var state: String
        /// The permission mode its agent's footer shows (Claude Code's `auto`, `manual`…); nil where none is read.
        public var mode: String?
        /// The server the tab is on, by its saved name; nil for this Mac.
        public var server: String?

        public init(handle: String, name: String, agent: String?, state: String, mode: String? = nil, server: String? = nil) {
            self.server = server
            self.handle = handle
            self.name = name
            self.agent = agent
            self.state = state
            self.mode = mode
        }
    }

    public struct Reply: Codable, Equatable, Sendable {
        public var ok: Bool
        /// What to print: a refusal's reason, a handle, the screen's text.
        public var text: String?
        public var workers: [Worker]?
        /// servers: the ones allowed, by name.
        public var servers: [String]?
        /// wait: it ran out of time, and where each tab was then (`w7k2p: working, …`). `glass mcp` waits in shorter
        /// steps than an agent may ask for, under the agent's own limit for a tool call, and says to ask again.
        public var stillWaiting: String?
        /// wait: how what it waited for turned out, where that can be told (`WaitResult`).
        public var result: WaitResult?
        /// device: the app's signed word that it did what was asked (D124), which the asking device checks.
        public var proof: String?

        public init(ok: Bool, text: String? = nil, workers: [Worker]? = nil, stillWaiting: String? = nil,
                    proof: String? = nil, result: WaitResult? = nil, servers: [String]? = nil) {
            self.ok = ok
            self.servers = servers
            self.text = text
            self.workers = workers
            self.stillWaiting = stillWaiting
            self.proof = proof
            self.result = result
        }

        public static func refused(_ reason: String) -> Reply { Reply(ok: false, text: reason) }
    }

    /// How a tab turned out, for `wait`: the command it was opened with, by its exit status, or its agent stopped by an
    /// error. An agent that finished a turn has none: whether its work is right isn't glass's to say.
    public enum WaitResult: String, Codable, Sendable {
        case passed
        case failed
        /// It ended and its exit status wasn't heard: never taken for a pass.
        case unknown
    }

    /// What `glass` ends with when the app did what was asked: 0, but for a wait on something that failed (3) or whose
    /// result isn't known (4). 1 is a refusal or a wait that ran out of time, 2 misuse.
    public static func exitStatus(of reply: Reply) -> Int32 {
        guard reply.ok else { return 1 }
        switch reply.result {
        case .failed?: return 3
        case .unknown?: return 4
        case .passed?, nil: return 0
        }
    }

    // MARK: The command line

    /// On a server, whose accounts may not all be the person's.
    static let privateSend = """
        .
                Other accounts here can read TEXT in the list of processes meanwhile, but not
                what comes from a FILE or from standard input (-)
        """

    /// What `glass help` prints here.
    public static let usage = usage(onServer: false)

    /// On a server (D129), without what only a tab on the Mac can ask.
    public static func usage(onServer: Bool) -> String {
        let open = onServer ? """
              glass open [--agent NAME] [--cwd DIR] [--name NAME] [-- COMMAND…]
                    start a new tab next to this one, on this server; prints its handle
            """ : """
              glass open [--on SERVER] [--agent NAME] [--cwd DIR] [--name NAME] [-- COMMAND…]
                    start a new tab next to this one; prints its handle. With --on, the tab is on that
                    server (glass servers lists the ones you may use), and DIR is a folder there
              glass servers
                    the servers the person lets agents on this Mac open tabs on
            """
        let mcp = onServer ? "" : """

              glass mcp
                    the same, as an MCP server on standard input and output, for an agent to start itself
                    (Settings ▸ Connections ▸ Agents adds it to the agents on this Mac)
            """
        return """
            glass — open tabs beside this one, start agents in them and type into them (Glass Power Tools, beta).
            Allowed only in a tab whose Allow Coordination is on, with agent tabs turned on in Settings.

            \(open)
              glass list
                    the tabs this one opened: handle, name, agent, state, permission mode (Claude Code's, else -),
                    server\(onServer ? "" : " (- for this Mac)")
              glass send HANDLE TEXT | --file FILE | -   [--no-submit]
                    type TEXT into the tab and press Enter, once the agent there is at rest\(onServer ? Self.privateSend : "")
              glass read HANDLE [--lines N]
                    what the tab's screen shows (the last N lines, 60 by default)
              glass wait HANDLE… [--until needs-input|idle|done|exited|any] [--timeout SECONDS]
                    block until a tab gets there (counted from now); prints which and how. For a command, use
                    --until exited: "exited, status 0" is a pass. Ends with 0; 3 if the command or agent failed;
                    4 if it ended and its status isn't known; 1 if refused or out of time
              glass close HANDLE
                    end the tab and what runs in it\(mcp)

            A tab opened this way can't open or drive tabs itself. Its permission prompts are for the person to answer.
            """
    }

    /// The longest a wait may be asked for.
    public static let longestTimeout: Double = 7 * 24 * 60 * 60

    public enum ParseError: Error, Equatable {
        case usage(String)
    }

    /// Reads `glass`'s arguments (without the program name). `stdin` gives the text for `send -`, `file` for `send
    /// --file`: arguments that came from a server must never be read as a file of this Mac's.
    public static func parse(_ arguments: [String], onServer: Bool = false, stdin: () -> String? = { readStandardInput() },
                             file: (String) -> String? = { try? String(contentsOfFile: $0, encoding: .utf8) })
        throws(ParseError) -> Request {
        let usage = usage(onServer: onServer)
        guard let first = arguments.first else { throw .usage(usage) }
        guard let verb = Verb(rawValue: first) else {
            if ["help", "-h", "--help"].contains(first) { throw .usage(usage) }
            throw .usage("glass: no command \"\(first)\"\n\n" + usage)
        }
        var request = Request(verb: verb)
        var rest = Array(arguments.dropFirst())
        func value(_ option: String) throws(ParseError) -> String {
            guard let index = rest.firstIndex(of: option) else { return "" }
            guard index + 1 < rest.count else { throw .usage("glass \(verb.rawValue): \(option) needs a value") }
            let found = rest[index + 1]
            rest.removeSubrange(index...(index + 1))
            return found
        }
        func flag(_ option: String) -> Bool {
            guard let index = rest.firstIndex(of: option) else { return false }
            rest.remove(at: index)
            return true
        }
        func nonEmpty(_ text: String) -> String? { text.isEmpty ? nil : text }

        switch verb {
        case .open:
            if let dashes = rest.firstIndex(of: "--") {
                let command = Array(rest[(dashes + 1)...])
                rest.removeSubrange(dashes...)
                if !command.isEmpty { request.command = command }
            }
            request.agent = nonEmpty(try value("--agent"))
            request.directory = nonEmpty(try value("--cwd"))
            request.name = nonEmpty(try value("--name"))
            request.server = nonEmpty(try value("--on"))
        case .send:
            request.submit = !flag("--no-submit")
            if let path = nonEmpty(try value("--file")) {
                guard let text = file(path) else {
                    throw .usage("glass send: can't read \(path)")
                }
                request.text = text
            }
        case .read:
            if let lines = nonEmpty(try value("--lines")) {
                guard let count = Int(lines), count > 0 else { throw .usage("glass read: --lines takes a number") }
                request.lines = count
            }
        case .wait:
            if let until = nonEmpty(try value("--until")) {
                guard let parsed = Until(rawValue: until) else {
                    throw .usage("glass wait: --until is one of " + Until.allCases.map(\.rawValue).joined(separator: ", "))
                }
                request.until = parsed
            }
            if let timeout = nonEmpty(try value("--timeout")) {
                guard let seconds = Double(timeout), seconds > 0 else { throw .usage("glass wait: --timeout takes seconds") }
                // "inf" is a number too, which no clock counts to.
                request.timeout = min(seconds, longestTimeout)
            }
        case .list, .close, .servers:
            break
        case .device:
            guard rest.count == 1, !rest[0].isEmpty else { throw .usage("glass device: one signed request") }
            request.grant = rest[0]
            return request
        }
        if let unknown = rest.first(where: { $0.hasPrefix("--") }) {
            throw .usage("glass \(verb.rawValue): no option \(unknown)")
        }

        switch verb {
        case .send:
            guard let handle = rest.first else { throw .usage("glass send: which tab? (a handle from glass open)") }
            request.handles = [handle]
            let given = rest.dropFirst()
            if request.text == nil {
                if given.first == "-" {
                    request.text = stdin()
                } else if !given.isEmpty {
                    request.text = given.joined(separator: " ")
                }
            }
            guard let text = request.text, !text.isEmpty else { throw .usage("glass send: nothing to send") }
        case .read, .close:
            guard rest.count == 1 else { throw .usage("glass \(verb.rawValue): one handle") }
            request.handles = rest
        case .wait:
            guard !rest.isEmpty else { throw .usage("glass wait: which tabs?") }
            request.handles = rest
        case .open, .list, .servers:
            guard rest.isEmpty else { throw .usage("glass \(verb.rawValue): unexpected \(rest.joined(separator: " "))") }
        case .device:
            break
        }
        return request
    }

    public static func readStandardInput() -> String? {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        return data.isEmpty ? nil : String(decoding: data, as: UTF8.self)
    }

    /// What a reply prints.
    public static func output(of reply: Reply, verb: Verb) -> String {
        if let workers = reply.workers {
            guard !workers.isEmpty else { return "No tabs opened from this one." }
            return workers.map { worker in
                [worker.handle, worker.name, worker.agent ?? "-", worker.state, worker.mode ?? "-", worker.server ?? "-"]
                    .joined(separator: "\t")
            }.joined(separator: "\n")
        }
        if let servers = reply.servers {
            return servers.isEmpty ? noServers : servers.joined(separator: "\n")
        }
        return reply.text ?? (reply.ok ? "" : "glass \(verb.rawValue): refused")
    }

    /// None allowed: whose it is to change, and where.
    public static let noServers = "No servers are allowed. The person can allow them in Glass Power Tools' Settings, under Connections \u{25B8} Agents."

    // MARK: Running

    /// The command's whole program, ended with its status: `exitStatus(of:)`; 2 misused.
    public static func main(_ arguments: [String] = CommandLine.arguments) -> Never {
        if arguments.count > 1, arguments[1] == "mcp" { AgentTabsMCP.main(Array(arguments.dropFirst(2))) }
        var request: Request
        do throws(ParseError) {
            request = try parse(Array(arguments.dropFirst()))
        } catch {
            guard case .usage(let text) = error else { exit(2) }
            FileHandle.standardError.write(Data((text + "\n").utf8))
            exit(arguments.count > 1 && ["help", "-h", "--help"].contains(arguments[1]) ? 0 : 2)
        }
        let environment = ProcessInfo.processInfo.environment
        request.tmuxPane = environment["TMUX_PANE"]
        request.openCodeSession = environment["OPENCODE_SESSION_ID"]
        request.codexThread = environment["CODEX_THREAD_ID"]
        // A folder on a server is the server's: as given, or the account's home.
        if request.verb == .open, request.server == nil {
            request.directory = directory(request.directory, from: FileManager.default.currentDirectoryPath)
        }
        let answer = ask(request, dropped: {
            FileHandle.standardError.write(Data("glass: Glass Power Tools stopped answering (restarting?); waiting for it to come back…\n".utf8))
        })
        if request.verb == .device {
            print(deviceOutput(of: answer))
            exit(0)
        }
        switch answer {
        case .reply(let reply):
            let text = output(of: reply, verb: request.verb)
            if reply.ok {
                if !text.isEmpty { print(text) }
                exit(exitStatus(of: reply))
            }
            FileHandle.standardError.write(Data((text + "\n").utf8))
            exit(1)
        case .failure(let reason):
            FileHandle.standardError.write(Data((reason + "\n").utf8))
            exit(1)
        case .dropped:
            FileHandle.standardError.write(Data((droppedWords + "\n").utf8))
            exit(1)
        }
    }

    /// Asks the app, and for a wait the app dropped, again once it answers. The app quit while a wait was under way —
    /// an update restarts it, and the tabs keep running in tmux: the wait is asked again once it answers, for what's
    /// left of its time (the owner's live run, 2026-11-28: a wait cut off by an install). Never another verb: a send
    /// must not be typed twice. `dropped` is told once, as the wait starts over.
    public static func ask(_ request: Request,
                           exchange: (Request) -> Exchange = { exchange($0, socket: socketPath()) },
                           sleep: (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) },
                           now: () -> Date = Date.init,
                           dropped: () -> Void = {}) -> Exchange {
        var request = request
        let started = now()
        var answer = exchange(request)
        guard request.verb == .wait, answer == .dropped else { return answer }
        dropped()
        request.resumed = true
        let giveUp = now() + resumeWait
        let timeout = request.timeout
        repeat {
            sleep(1)
            if let timeout {
                let left = timeout - now().timeIntervalSince(started)
                guard left > 0 else { break }
                request.timeout = left
            }
            answer = exchange(request)
        } while answer.isUnanswered && now() < giveUp
        return answer
    }

    /// How long a wait cut off by the app quitting waits for it to come back: an update's restart takes seconds.
    public static let resumeWait: TimeInterval = 60

    /// What `glass device` prints, for the device that ran it over SSH to read: the reply's JSON on one line, or, where
    /// the app didn't answer, `unansweredMarker` (the device says why in its own words, naming the machine).
    public static let unansweredMarker = "__glass_unanswered__"

    public static func deviceOutput(of answer: Exchange) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard case .reply(let reply) = answer, let data = try? encoder.encode(reply),
              let line = String(data: data, encoding: .utf8) else { return unansweredMarker }
        return line
    }

    static let unreachableWords = "glass: Glass Power Tools isn't answering. Is the app running, with agent tabs turned on in Settings?"
    static let droppedWords = "glass: Glass Power Tools closed the connection without answering: it quit or is restarting. The tabs keep running; ask again in a moment."

    /// The folder a new tab starts in: `--cwd` as given, a relative one taken from where `glass` runs; else where
    /// `glass` runs, which is where the agent that ran it is now (its tab's last prompt may be elsewhere: an agent's
    /// own `cd`, or one earlier on the same command line).
    public static func directory(_ given: String?, from here: String) -> String {
        guard let given else { return here }
        if given.hasPrefix("~") { return (given as NSString).expandingTildeInPath }
        return URL(fileURLWithPath: given, relativeTo: URL(fileURLWithPath: here, isDirectory: true)).standardizedFileURL.path
    }

    /// What came back: the app's reply, or why there was none.
    public enum Exchange: Equatable, Sendable {
        case reply(Reply)
        case failure(String)
        /// The app took the request and closed the connection without a reply: it quit (or restarted) meanwhile.
        case dropped

        /// No reply: the app not there, or gone before it answered.
        public var isUnanswered: Bool {
            switch self {
            case .reply: false
            case .failure(let reason): reason == AgentTabs.unreachableWords
            case .dropped: true
            }
        }
    }

    /// Sends one request on a new connection and reads the one reply.
    public static func exchange(_ request: Request, socket path: String) -> Exchange {
        let unreachable = unreachableWords
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return .failure(unreachable) }
        defer { close(fd) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return .failure(unreachable) }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { return .failure(unreachable) }
        guard var body = try? JSONEncoder().encode(request) else { return .failure("glass: couldn't write the request") }
        body.append(UInt8(ascii: "\n"))
        guard writeAll(fd, body) else { return .failure(unreachable) }
        shutdown(fd, SHUT_WR)
        guard let reply = readAll(fd) else { return .dropped }
        guard let decoded = try? JSONDecoder().decode(Reply.self, from: reply) else {
            return .failure("glass: Glass Power Tools answered with something glass can't read. Are glass and the app the same version?")
        }
        return .reply(decoded)
    }

    public static func writeAll(_ fd: Int32, _ data: Data) -> Bool {
        data.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let written = write(fd, raw.baseAddress! + offset, raw.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                offset += written
            }
            return true
        }
    }

    public static func readAll(_ fd: Int32, limit: Int = maximumMessage) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while data.count <= limit {
            let count = read(fd, &buffer, buffer.count)
            if count < 0, errno == EINTR { continue }
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data.isEmpty || data.count > limit ? nil : data
    }
}
#endif
