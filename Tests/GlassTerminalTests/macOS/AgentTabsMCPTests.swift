//
//  AgentTabsMCPTests.swift
//  Glass Power Tools — GlassTerminalTests (macOS)
//
//  `glass mcp` (agent tabs, phase 3): the `glass` command's verbs as MCP tools, on MCP's stdio transport. What must
//  hold: it speaks the protocol an agent's client expects (one JSON-RPC message a line, versions agreed, the six tools
//  listed); each tool asks the app exactly what the command would, with who is asking (Codex's thread from the call's
//  own `_meta`); a wait never runs past the agent's limit for a tool call and says to call again, and under Claude Code,
//  which moves a long call to the background, runs as long as asked; refusals are the app's words. The app is a
//  stand-in here.
//

#if os(macOS)
import Foundation
import Testing
@testable import GlassTerminalHost

@Suite("glass mcp: the command's verbs as MCP tools")
nonisolated struct AgentTabsMCPTests {
    /// A server whose app answers `reply`, and what it was asked and wrote.
    nonisolated final class Rig: @unchecked Sendable {
        let lock = NSLock()
        var asked: [AgentTabs.Request] = []
        var written: [[String: Any]] = []
        /// Every message as it was written: each one line, ending in a line break and holding none.
        var raw: [Data] = []
        var wellFormed: Bool { lock.withLock { raw.allSatisfy { $0.last == 0x0A && !$0.dropLast().contains(0x0A) } } }
        var reply: AgentTabs.Exchange = .reply(AgentTabs.Reply(ok: true, text: "done"))
        var server: AgentTabsMCP!

        init(environment: [String: String] = [:], longestWait: TimeInterval = 55) {
            server = AgentTabsMCP(ask: { [unowned self] request in
                lock.withLock {
                    asked.append(request)
                    return reply
                }
            }, write: { [unowned self] data in
                let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                lock.withLock {
                    raw.append(data)
                    written.append(object ?? [:])
                }
            }, environment: environment, longestWait: longestWait, version: "9.9")
        }

        func send(_ message: [String: Any]) {
            server.receive(try! JSONSerialization.data(withJSONObject: message))
            server.finish()
        }

        func call(_ name: String, _ arguments: [String: Any] = [:], meta: [String: Any]? = nil, id: Int = 7) {
            var params: [String: Any] = ["name": name, "arguments": arguments]
            if let meta { params["_meta"] = meta }
            send(["jsonrpc": "2.0", "id": id, "method": "tools/call", "params": params])
        }

        var last: [String: Any] { lock.withLock { written.last ?? [:] } }
        var result: [String: Any] { last["result"] as? [String: Any] ?? [:] }
        var text: String {
            ((result["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
        }
        var isError: Bool? { result["isError"] as? Bool }
        var errorCode: Int? { (last["error"] as? [String: Any])?["code"] as? Int }
    }

    // MARK: The protocol

    @Test("initialize: the client's version when spoken, else the newest; named glass; tools only; instructions")
    func initialize() {
        let rig = Rig()
        rig.send(["jsonrpc": "2.0", "id": 1, "method": "initialize",
                  "params": ["protocolVersion": "2025-06-18", "capabilities": [:] as [String: Any],
                             "clientInfo": ["name": "claude-code", "version": "2"]]])
        #expect(rig.last["id"] as? Int == 1)
        #expect(rig.result["protocolVersion"] as? String == "2025-06-18")
        #expect((rig.result["serverInfo"] as? [String: Any])?["name"] as? String == "glass")
        #expect((rig.result["capabilities"] as? [String: Any])?.keys.sorted() == ["tools"])
        #expect((rig.result["instructions"] as? String)?.contains("Allow Coordination") == true)

        rig.send(["jsonrpc": "2.0", "id": "a", "method": "initialize", "params": ["protocolVersion": "2099-01-01"]])
        #expect(rig.last["id"] as? String == "a", "a string id comes back a string")
        #expect(rig.result["protocolVersion"] as? String == AgentTabsMCP.protocolVersions[0])
        #expect(rig.wellFormed)
    }

    @Test("tools/list: the seven tools, each with an object schema and its required words")
    func list() {
        let rig = Rig()
        rig.send(["jsonrpc": "2.0", "id": 2, "method": "tools/list"])
        let tools = rig.result["tools"] as? [[String: Any]] ?? []
        #expect(tools.compactMap { $0["name"] as? String }
                == ["open_tab", "list_tabs", "list_servers", "send_to_tab", "read_tab", "wait_for_tabs", "close_tab"])
        for tool in tools {
            let schema = tool["inputSchema"] as? [String: Any]
            #expect(schema?["type"] as? String == "object")
            #expect(!((tool["description"] as? String) ?? "").isEmpty)
        }
        let required = Dictionary(uniqueKeysWithValues: tools.map {
            ($0["name"] as! String, (($0["inputSchema"] as? [String: Any])?["required"] as? [String]) ?? [])
        })
        #expect(required["send_to_tab"] == ["handle", "text"])
        #expect(required["wait_for_tabs"] == ["handles"])
        #expect(required["open_tab"] == [])
    }

    @Test("ping answers; a notification, a reply and a blank line get nothing; bad input gets JSON-RPC's errors")
    func protocolEdges() {
        let rig = Rig()
        rig.send(["jsonrpc": "2.0", "id": 3, "method": "ping"])
        #expect(rig.last["id"] as? Int == 3)
        #expect((rig.last["result"] as? [String: Any])?.isEmpty == true)
        let count = rig.written.count
        rig.send(["jsonrpc": "2.0", "method": "notifications/initialized"])
        rig.send(["jsonrpc": "2.0", "id": 99, "result": [:] as [String: Any]])
        rig.server.receive(Data("   ".utf8))
        #expect(rig.written.count == count)

        rig.send(["jsonrpc": "2.0", "id": 4, "method": "resources/list"])
        #expect(rig.errorCode == -32601)
        rig.server.receive(Data("{not json".utf8))
        #expect(rig.errorCode == -32700)
        #expect(rig.last["id"] is NSNull)
        rig.call("rm_rf", id: 5)
        #expect(rig.errorCode == -32602)
        #expect(rig.asked.isEmpty, "nothing asked of the app")
    }

    // MARK: Each tool asks what the command would

    @Test("open_tab: its words as the command's, a ~ folder expanded, a relative one left for the app")
    func open() {
        let rig = Rig(environment: ["TMUX_PANE": "%3"])
        rig.reply = .reply(AgentTabs.Reply(ok: true, text: "w7k2p"))
        rig.call("open_tab", ["agent": "codex", "cwd": "~/work", "name": "review"])
        var request = rig.asked.last
        #expect(request?.verb == .open)
        #expect(request?.agent == "codex")
        #expect(request?.directory == (("~/work" as NSString).expandingTildeInPath))
        #expect(request?.name == "review")
        #expect(rig.text == "w7k2p")
        #expect(rig.isError == false)

        rig.call("open_tab", ["agent": "codex", "cwd": "~/work", "server": "alpha"])
        #expect(rig.asked.last?.server == "alpha" && rig.asked.last?.directory == "~/work", "the server's home, not this Mac's")
        rig.call("list_servers")
        #expect(rig.asked.last?.verb == .servers)
        rig.call("open_tab", ["command": ["pi", "--model", "x"], "cwd": "sub"])
        request = rig.asked.last
        #expect(request?.command == ["pi", "--model", "x"])
        #expect(request?.line == nil)
        #expect(request?.directory == "sub", "the app takes it from the asking tab's folder")
    }

    @Test("open_tab: a command written as one string is typed as a command line; a program's path stays one word")
    func openCommandLine() throws {
        let rig = Rig()
        rig.reply = .reply(AgentTabs.Reply(ok: true, text: "w7k2p"))
        // Pi on a local model (2026-12-01) wrote `command: "sleep 300"`, which its tool layer passed as one word.
        rig.call("open_tab", ["command": ["sleep 300"]])
        #expect(rig.asked.last?.line == "sleep 300")
        #expect(rig.asked.last?.command == nil)
        rig.call("open_tab", ["command": "npm run dev"])
        #expect(rig.asked.last?.line == "npm run dev", "a string where the words were expected, as written")
        rig.call("open_tab", ["command": "htop"])
        #expect(rig.asked.last?.command == ["htop"], "one word without a space is a program")
        #expect(rig.asked.last?.line == nil)

        // A program whose path has a space in it is run as that program, not split by the shell.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("glass mcp \(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let program = folder.appendingPathComponent("my tool").path
        #expect(FileManager.default.createFile(atPath: program, contents: Data("#!/bin/sh\n".utf8),
                                               attributes: [.posixPermissions: 0o755]))
        rig.call("open_tab", ["command": [program]])
        #expect(rig.asked.last?.command == [program])
        #expect(rig.asked.last?.line == nil)
        #expect(AgentTabsMCP.commandLine("/no such folder/tool --flag", isProgram: { _ in false })
                == "/no such folder/tool --flag", "a path to nothing is a command line, as a person would type it")

        let asked = rig.asked.count
        rig.call("open_tab", ["command": ["echo one\necho two"]])
        #expect(rig.isError == true)
        rig.call("open_tab", ["command": 3])
        #expect(rig.isError == true)
        #expect(rig.asked.count == asked, "refused here, before the app opens a tab")
    }

    @Test("send_to_tab: text and handle; Enter unless told; nothing to send is refused here")
    func send() {
        let rig = Rig()
        rig.call("send_to_tab", ["handle": "w7k2p", "text": "Review the diff."])
        #expect(rig.asked.last?.verb == .send)
        #expect(rig.asked.last?.handles == ["w7k2p"])
        #expect(rig.asked.last?.text == "Review the diff.")
        #expect(rig.asked.last?.submit == true)
        rig.call("send_to_tab", ["handle": "w7k2p", "text": "draft", "submit": false])
        #expect(rig.asked.last?.submit == false)

        let asked = rig.asked.count
        rig.call("send_to_tab", ["handle": "w7k2p"])
        #expect(rig.isError == true)
        #expect(rig.text.contains("nothing to send"))
        rig.call("send_to_tab", ["text": "x"])
        #expect(rig.text.contains("which tab"))
        rig.call("send_to_tab", ["handle": "w7k2p", "text": "x", "submit": "yes"])
        #expect(rig.isError == true)
        #expect(rig.asked.count == asked, "nothing asked of the app")
    }

    @Test("read_tab and close_tab: one handle; lines a number")
    func readAndClose() {
        let rig = Rig()
        rig.call("read_tab", ["handle": "w7k2p", "lines": 20])
        #expect(rig.asked.last?.verb == .read)
        #expect(rig.asked.last?.lines == 20)
        rig.call("read_tab", ["handle": "w7k2p", "lines": 0])
        #expect(rig.isError == true)
        rig.call("close_tab", ["handle": "w7k2p"])
        #expect(rig.asked.last?.verb == .close)
        #expect(rig.asked.last?.handles == ["w7k2p"])
    }

    @Test("who asks: OpenCode's pane and session from the environment; Codex's thread from the call, over the environment's")
    func caller() {
        let rig = Rig(environment: ["TMUX_PANE": "%9", "OPENCODE_SESSION_ID": "ses_1", "CODEX_THREAD_ID": "old"])
        rig.call("list_tabs", meta: ["threadId": "019a-thread", "sessionId": "s"])
        #expect(rig.asked.last?.tmuxPane == "%9")
        #expect(rig.asked.last?.openCodeSession == "ses_1")
        #expect(rig.asked.last?.codexThread == "019a-thread")
        rig.call("list_tabs")
        #expect(rig.asked.last?.codexThread == "old")
    }

    // MARK: Answers

    @Test("list_tabs: a header and a row a tab, with the permission mode its screen shows; none said in words")
    func listAnswer() {
        let rig = Rig()
        rig.reply = .reply(AgentTabs.Reply(ok: true, workers: [
            AgentTabs.Worker(handle: "w7k2p", name: "review", agent: "Codex", state: "idle"),
            AgentTabs.Worker(handle: "wq3rt", name: "docs", agent: nil, state: "working", server: "alpha"),
            AgentTabs.Worker(handle: "wz9cc", name: "fix", agent: "Claude Code", state: "working", mode: "auto"),
        ]))
        rig.call("list_tabs")
        #expect(rig.text == "handle\tname\tagent\tstate\tmode\tserver\nw7k2p\treview\tCodex\tidle\t-\t-\nwq3rt\tdocs\t-\tworking\t-\talpha\n"
                + "wz9cc\tfix\tClaude Code\tworking\tauto\t-")
        #expect(AgentTabs.output(of: AgentTabs.Reply(ok: true, workers: [
            AgentTabs.Worker(handle: "wz9cc", name: "fix", agent: "Claude Code", state: "idle", mode: "manual"),
        ]), verb: .list) == "wz9cc\tfix\tClaude Code\tidle\tmanual\t-", "glass list says it too")
        rig.reply = .reply(AgentTabs.Reply(ok: true, workers: []))
        rig.call("list_tabs")
        #expect(rig.text == "No tabs opened from this one.")
    }

    @Test("a worker's mode survives the app's reply as JSON, and an older reply without one reads as none")
    func workerMode() throws {
        let worker = AgentTabs.Worker(handle: "wz9cc", name: "fix", agent: "Claude Code", state: "idle", mode: "plan")
        let data = try JSONEncoder().encode(worker)
        #expect(try JSONDecoder().decode(AgentTabs.Worker.self, from: data) == worker)
        let older = Data(#"{"handle":"w1","name":"n","agent":null,"state":"idle"}"#.utf8)
        #expect(try JSONDecoder().decode(AgentTabs.Worker.self, from: older).mode == nil)
    }

    @Test("a refusal is the app's words, marked an error; no app, or one that quit, says so")
    func refusals() {
        let rig = Rig()
        rig.reply = .reply(.refused("This tab isn't allowed to coordinate."))
        rig.call("list_tabs")
        #expect(rig.isError == true)
        #expect(rig.text == "This tab isn't allowed to coordinate.")
        rig.reply = .failure("glass: Glass Power Tools isn't answering.")
        rig.call("list_tabs")
        #expect(rig.isError == true)
        #expect(rig.text.contains("isn't answering"))
        rig.reply = .dropped
        rig.call("list_tabs")
        #expect(rig.text.contains("closed the connection"))
    }

    @Test("wait_for_tabs: no step longer than the agent allows; out of step says call again, out of time says so; neither an error")
    func wait() {
        let rig = Rig(longestWait: 55)
        rig.reply = .reply(AgentTabs.Reply(ok: false, text: "Timed out waiting (w7k2p: working).",
                                           stillWaiting: "w7k2p: working"))
        rig.call("wait_for_tabs", ["handles": ["w7k2p", "wq3rt"], "until": "done"])
        #expect(rig.asked.last?.verb == .wait)
        #expect(rig.asked.last?.handles == ["w7k2p", "wq3rt"])
        #expect(rig.asked.last?.until == .done)
        #expect(rig.asked.last?.timeout == 55, "30 minutes asked, 55 seconds a step")
        #expect(rig.isError == false)
        #expect(rig.text == "Still waiting after 55 seconds (w7k2p: working). Call wait_for_tabs again to keep waiting.")

        rig.call("wait_for_tabs", ["handles": ["w7k2p"], "timeout_seconds": 10])
        #expect(rig.asked.last?.timeout == 10)
        #expect(rig.isError == false)
        #expect(rig.text == "Timed out waiting (w7k2p: working).")

        rig.reply = .reply(AgentTabs.Reply(ok: true, text: "w7k2p: done"))
        rig.call("wait_for_tabs", ["handles": ["w7k2p"]])
        #expect(rig.text == "w7k2p: done")

        let asked = rig.asked.count
        rig.call("wait_for_tabs", ["handles": [String]()])
        rig.call("wait_for_tabs", ["handles": ["w7k2p"], "until": "soon"])
        rig.call("wait_for_tabs", ["handles": ["w7k2p"], "timeout_seconds": -1])
        #expect(rig.asked.count == asked)
    }

    @Test("the longest step: Claude Code's own limit from its environment, whatever was registered; else --longest-wait")
    func longestWait() {
        let claude = ["CLAUDECODE": "1", "CLAUDE_CODE_ENTRYPOINT": "cli"]
        // A lead's review (2026-12-13): 15 minutes asked, "still waiting" every 4, under the 240 Settings registered.
        #expect(AgentTabsMCP.longestWait(arguments: ["--longest-wait", "240"], environment: claude) == 90_000,
                "Claude Code's 28-hour default, nine tenths of it")
        #expect(AgentTabsMCP.longestWait(arguments: [], environment: claude) == 90_000)
        #expect(AgentTabsMCP.longestWait(arguments: [], environment: claude.merging(["MCP_TOOL_TIMEOUT": "600000"]) { $1 })
                == 540, "its limit set to ten minutes")
        #expect(AgentTabsMCP.longestWait(arguments: [], environment: claude.merging(["MCP_TOOL_TIMEOUT": "500"]) { $1 })
                == 90_000, "under a second, which Claude Code ignores too")
        #expect(AgentTabsMCP.longestWait(arguments: [], environment: claude.merging(["MCP_TOOL_TIMEOUT": "soon"]) { $1 })
                == 90_000)
        // Codex passes its servers a short list of variables (HOME, PATH…), never CLAUDECODE.
        #expect(AgentTabsMCP.longestWait(arguments: ["--longest-wait", "240"], environment: ["HOME": "/Users/me"]) == 240)
        #expect(AgentTabsMCP.longestWait(arguments: [], environment: [:]) == AgentTabsMCP.defaultLongestWait)
        #expect(AgentTabsMCP.longestWait(arguments: ["--longest-wait", "0"], environment: ["CLAUDECODE": "0"])
                == AgentTabsMCP.defaultLongestWait)

        // Under Claude Code, 15 minutes asked is 15 minutes waited, in one call.
        let rig = Rig(longestWait: AgentTabsMCP.longestWait(arguments: ["--longest-wait", "240"], environment: claude))
        rig.reply = .reply(AgentTabs.Reply(ok: false, text: "Timed out waiting (w7k2p: working).",
                                           stillWaiting: "w7k2p: working"))
        rig.call("wait_for_tabs", ["handles": ["w7k2p"], "until": "done", "timeout_seconds": 900])
        #expect(rig.asked.last?.timeout == 900)
        #expect(rig.text == "Timed out waiting (w7k2p: working).")
        rig.call("wait_for_tabs", ["handles": ["w7k2p"]])
        #expect(rig.asked.last?.timeout == AgentTabsMCP.defaultWait, "none asked: the command's 30 minutes")
    }

    @Test("a call cancelled before its answer gets none; others still do")
    func cancel() {
        let rig = Rig()
        let gate = DispatchSemaphore(value: 0)
        let held = AgentTabsMCP(ask: { _ in
            gate.wait()
            return .reply(AgentTabs.Reply(ok: true, text: "w7k2p: done"))
        }, write: { data in
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            rig.lock.withLock { rig.written.append(object ?? [:]) }
        })
        let call: [String: Any] = ["jsonrpc": "2.0", "id": 11, "method": "tools/call",
                                   "params": ["name": "wait_for_tabs", "arguments": ["handles": ["w7k2p"]]]]
        held.receive(try! JSONSerialization.data(withJSONObject: call))
        held.receive(try! JSONSerialization.data(withJSONObject: [
            "jsonrpc": "2.0", "method": "notifications/cancelled", "params": ["requestId": 11]]))
        held.receive(try! JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 12, "method": "ping"]))
        gate.signal()
        held.finish()
        #expect(rig.written.compactMap { $0["id"] as? Int } == [12])
    }

    // MARK: The wait asked again after the app restarts

    @Test("a wait the app dropped (an update) is asked again for what's left; anything else never twice")
    func resume() {
        var answers: [AgentTabs.Exchange] = [.dropped, .failure(AgentTabs.unreachableWords), .reply(AgentTabs.Reply(ok: true, text: "w: done"))]
        var asked: [AgentTabs.Request] = []
        var clock = Date(timeIntervalSince1970: 1_000)
        var request = AgentTabs.Request(verb: .wait)
        request.timeout = 100
        var told = 0
        let answer = AgentTabs.ask(request, exchange: { asked.append($0); return answers.removeFirst() },
                                   sleep: { clock += $0 }, now: { clock }, dropped: { told += 1 })
        #expect(answer == .reply(AgentTabs.Reply(ok: true, text: "w: done")))
        #expect(told == 1)
        #expect(asked.map(\.resumed) == [nil, true, true])
        #expect(asked.map(\.timeout) == [100, 99, 98])

        asked = []
        answers = [.dropped]
        let send = AgentTabs.ask(AgentTabs.Request(verb: .send),
                                 exchange: { asked.append($0); return answers.isEmpty ? .dropped : answers.removeFirst() },
                                 sleep: { clock += $0 }, now: { clock })
        #expect(send == .dropped)
        #expect(asked.count == 1, "a send is never typed twice")
    }
}
#endif
