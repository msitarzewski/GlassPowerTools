//
//  TerminalProgramStatusTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  What a program says it is doing (OSC 7501, the Program Status Protocol; agent tabs, phase 1). The known answers are
//  the spec's own examples (https://www.superlogical.com/rex/docs/build/program-status), each of its limits and rules,
//  and the reports Codex 0.172, OpenCode 2.4.2 and Pi 1.7.0 sent from inside tmux in the VM runs of 2026-11-27.
//

import Foundation
import Testing
@testable import GlassTerminalEmulator
#if os(macOS)
import AppKit
import SwiftTerm
#endif

@MainActor
@Suite("OSC 7501: what a program says it is doing")
struct TerminalProgramStatusTests {
    private func parse(_ body: String) -> TerminalProgramReport? { TerminalProgramReport.parse(Array(body.utf8)) }
    private func b64(_ text: String) -> String { Data(text.utf8).base64EncodedString() }

    private func record(_ body: String) -> TerminalProgramRecord? {
        if case .set(let record)? = parse(body) { return record }
        return nil
    }

    // MARK: The spec's examples

    @Test("one program: working, blocked on a login, working, done — each report replaces the record")
    func oneProgram() throws {
        let status = TerminalProgramStatus()
        status.receive(Array("state=working:app=brew:msg=SW5zdGFsbGluZyB1cGRhdGVz".utf8))
        #expect(status.root == TerminalProgramRecord(state: .working, app: "brew", message: "Installing updates"))
        status.receive(Array("state=blocked:kind=auth:app=brew:msg=UGFzc3dvcmQgcmVxdWlyZWQgdG8gaW5zdGFsbCB1cGRhdGVz".utf8))
        #expect(status.root?.state == .blocked && status.root?.kind == .auth)
        #expect(status.root?.message == "Password required to install updates")
        status.receive(Array("state=done:app=brew:msg=VXBncmFkZWQgMTIgcGFja2FnZXM=".utf8))
        #expect(status.root == TerminalProgramRecord(state: .done, app: "brew", message: "Upgraded 12 packages"))
        #expect(status.root?.kind == nil, "a report replaces its record whole: the kind went with `blocked`")
    }

    @Test("several records: children take the root's app; clearing one leaves the rest")
    func severalRecords() throws {
        let status = TerminalProgramStatus()
        status.receive(Array("state=working:app=deploy:msg=RGVwbG95aW5nIHYyLjQuMQ==".utf8))
        status.receive(Array("state=working:id=us-east:title=VVMgRWFzdA==:progress=40:msg=UHVzaGluZyBpbWFnZQ==".utf8))
        status.receive(Array("state=blocked:kind=permission:id=eu-west:title=RVUgV2VzdA==:msg=QXBwcm92ZSBkZXBsb3kgdG8gZXUtd2VzdCAocHJvZHVjdGlvbik/".utf8))
        let east = try #require(status.records["us-east"])
        #expect(east.title == "US East" && east.progress == 40 && east.app == nil)
        #expect(status.app(of: east) == "deploy", "a record without app takes its nearest ancestor's")
        let west = try #require(status.records["eu-west"])
        #expect(west.state == .blocked && west.kind == .permission)
        #expect(west.message == "Approve deploy to eu-west (production)?")
        #expect(status.root?.state == .working, "while eu-west is blocked the root still says working: both are true")

        status.receive(Array("state=clear:id=us-east".utf8))
        status.receive(Array("state=clear:id=eu-west".utf8))
        status.receive(Array("state=done:app=deploy:msg=RGVwbG95ZWQgdG8gMyByZWdpb25z".utf8))
        #expect(status.records.count == 1 && status.root?.message == "Deployed to 3 regions")
    }

    @Test("terraform waiting for approval")
    func terraform() {
        let record = record("state=blocked:kind=permission:app=terraform:msg=QXBwbHkgMyB0byBhZGQsIDEgdG8gY2hhbmdlLCAwIHRvIGRlc3Ryb3k/")
        #expect(record == TerminalProgramRecord(state: .blocked, kind: .permission, app: "terraform",
                                                message: "Apply 3 to add, 1 to change, 0 to destroy?"))
    }

    // MARK: What the agents sent (VM, 2026-11-27)

    @Test("Codex, OpenCode and Pi, as they reported from inside tmux")
    func agents() {
        #expect(record("state=working:app=codex") == TerminalProgramRecord(state: .working, app: "codex"))
        #expect(record("state=blocked:app=codex:kind=permission")
                == TerminalProgramRecord(state: .blocked, kind: .permission, app: "codex"))
        #expect(record("state=done:app=codex")?.state == .done)

        let session = "ses_ddfce0db2ffedZGNBfjiSnebxz"
        let blocked = record("state=blocked:id=\(session):kind=permission:app=opencode"
                             + ":title=\(b64("bash echo PERMISSION-TEST command")):msg=\(b64("Permission needs input"))")
        #expect(blocked == TerminalProgramRecord(id: session, state: .blocked, kind: .permission, app: "opencode",
                                                 title: "bash echo PERMISSION-TEST command",
                                                 message: "Permission needs input"))
        #expect(parse("state=clear:id=\(session)") == .clear(id: session))

        #expect(record("state=blocked:app=pi:kind=question:msg=\(b64("⚠️ Dangerous command:"))")
                == TerminalProgramRecord(state: .blocked, kind: .question, app: "pi", message: "⚠️ Dangerous command:"))
        #expect(parse("state=clear") == .clear(id: nil))
    }

    // MARK: Syntax

    @Test("the support query, with or without the reply's extra pairs")
    func query() {
        #expect(parse("?") == .query)
        #expect(parse("?:states=idle,working,done,blocked,error") == .query)
    }

    @Test("malformed pairs are skipped and the rest kept; unknown keys ignored; a repeated key's last value wins")
    func malformedPairs() {
        #expect(record("state=idle:state=working") == TerminalProgramRecord(state: .working))
        #expect(record("state=working:noequals:App=x:=v:app=pi:future=1") == TerminalProgramRecord(state: .working, app: "pi"),
                "no `=`, a key not [a-z]+, an empty key: skipped; an unknown key: ignored")
        #expect(record("state=working:app=a;b") == TerminalProgramRecord(state: .working),
                "a byte outside the value set spoils only its pair")
        #expect(record(" state = working : app = pi ") == TerminalProgramRecord(state: .working, app: "pi"),
                "whitespace around keys and values is removed")
        #expect(TerminalProgramReport.parse([UInt8]("state=working:app=".utf8) + [0xFF, 0xFE])
                == .set(TerminalProgramRecord(state: .working)), "an undecodable byte spoils only its own pair")
    }

    @Test("no state, or one not recognised: the report is ignored")
    func state() {
        #expect(parse("app=pi") == nil)
        #expect(parse("state=sleeping:app=pi") == nil, "a state added later never turns into something else here")
    }

    @Test("kind only with blocked; progress 0–100 only with working or blocked; an app outside its set is absent")
    func keys() {
        #expect(record("state=working:kind=permission")?.kind == nil)
        #expect(record("state=blocked:kind=coffee")?.kind == nil)
        #expect(record("state=working:progress=40")?.progress == 40)
        #expect(record("state=blocked:progress=100")?.progress == 100)
        #expect(record("state=working:progress=101")?.progress == nil)
        #expect(record("state=done:progress=40")?.progress == nil)
        #expect(record("state=working:app=my/app")?.app == nil, "`/` is in the value set but not an app's")
        #expect(record("state=working:app=\(String(repeating: "a", count: 33))")?.app == nil)
    }

    @Test("an id that breaks the grammar drops the report: it never falls back to the root record")
    func ids() {
        #expect(record("state=working:id=build/test")?.id == "build/test")
        for bad in ["a//b", "/a", "a/", String(repeating: "a", count: 33),
                    Array(repeating: "a", count: 9).joined(separator: "/"),
                    Array(repeating: String(repeating: "a", count: 32), count: 4).joined(separator: "/") + "/b",
                    "a,b"] {
            #expect(parse("state=working:id=\(bad)") == nil, "\(bad)")
        }
        #expect(parse("state=clear:id=a//b") == nil, "nor clears everything")
    }

    // MARK: Text

    @Test("msg and title are base64 of UTF-8, padding optional")
    func text() {
        #expect(record("state=done:msg=aGk")?.message == "hi")
        #expect(record("state=done:msg=aGk=")?.message == "hi")
        #expect(parse("state=done:msg=a") == nil, "not base64: the report is dropped")
        #expect(parse("state=done:title=/w==") == nil, "not UTF-8: dropped")
    }

    @Test("decoded text with a control character drops the report: newline, tab, DEL, C1")
    func controlCharacters() {
        for text in ["two\nlines", "a\ttab", "del\u{7F}", "c1\u{85}", "esc\u{1B}[2J"] {
            #expect(parse("state=done:msg=\(b64(text))") == nil, "\(text.debugDescription)")
            #expect(parse("state=done:title=\(b64(text))") == nil, "\(text.debugDescription)")
        }
    }

    @Test("text is shown without what reorders or hides it")
    func disarmed() {
        let record = TerminalProgramRecord(state: .blocked, title: "safe\u{202E}txt.exe", message: "ok\u{200B}\u{2066}x")
        #expect(record.shownTitle == "safetxt.exe")
        #expect(record.shownMessage == "okx")
    }

    // MARK: Limits

    @Test("each limit drops the report whole")
    func limits() {
        #expect(parse("state=done:" + String(repeating: "x", count: 4096)) == nil, "the whole sequence")
        #expect(parse("state=done:abcdefghijklmnopq=1") == nil, "a key over 16 bytes")
        #expect(record("state=done:abcdefghijklmnop=1") != nil, "16 is allowed")
        #expect(record("state=done:msg=\(b64(String(repeating: "m", count: 2048)))")?.message?.count == 2048)
        #expect(parse("state=done:msg=\(b64(String(repeating: "m", count: 2049)))") == nil, "msg decoded over 2048")
        #expect(parse("state=done:msg=" + String(repeating: "A", count: 2736)) == nil, "msg encoded over 2732")
        #expect(record("state=done:title=\(b64(String(repeating: "t", count: 192)))")?.title?.count == 192)
        #expect(parse("state=done:title=\(b64(String(repeating: "t", count: 193)))") == nil, "title decoded over 192")
        #expect(parse("state=done:title=" + String(repeating: "A", count: 260)) == nil, "title encoded over 256")
    }

    // MARK: Records

    @Test("clearing an id takes its children and leaves its look-alikes; clearing with no id takes all")
    func clear() {
        let status = TerminalProgramStatus()
        for id in ["build", "build/test", "build/test/unit", "builder"] {
            status.receive(Array("state=working:id=\(id)".utf8))
        }
        status.receive(Array("state=working:app=make".utf8))
        status.receive(Array("state=clear:id=build".utf8))
        #expect(Set(status.records.keys) == ["", "builder"])
        status.receive(Array("state=clear".utf8))
        #expect(status.records.isEmpty)
    }

    @Test("past 256 records the least recently updated goes")
    func cap() {
        let status = TerminalProgramStatus()
        for n in 0..<256 { status.receive(Array("state=working:id=r\(n)".utf8)) }
        status.receive(Array("state=done:id=r0".utf8))
        status.receive(Array("state=working:id=r256".utf8))
        #expect(status.records.count == 256)
        #expect(status.records["r0"] != nil, "updated last but one: kept")
        #expect(status.records["r1"] == nil, "the least recently updated: gone")
    }

    @Test("when the program ends, working, blocked and idle go; done and error stay to be found")
    func lifetime() {
        let status = TerminalProgramStatus()
        status.receive(Array("state=working:app=a".utf8))
        status.receive(Array("state=blocked:id=b".utf8))
        status.receive(Array("state=idle:id=c".utf8))
        status.receive(Array("state=done:id=d".utf8))
        status.receive(Array("state=error:id=e".utf8))
        status.programEnded()
        #expect(Set(status.records.keys) == ["d", "e"])
    }

    @Test("a query changes no record")
    func queryKeepsRecords() {
        let status = TerminalProgramStatus()
        status.receive(Array("state=working:app=pi".utf8))
        #expect(status.receive(Array("?".utf8)) == .query)
        #expect(status.root?.state == .working)
    }

    // MARK: What a tab shows

    @Test("anything blocked shows as needing you, the latest first; else the root's state; else the children's")
    func activity() {
        let status = TerminalProgramStatus()
        #expect(status.activity == nil, "nothing reported: nothing to say")
        status.receive(Array("state=working:id=ses_a".utf8))
        #expect(status.activity == .working(detail: nil), "children alone: the busiest")
        status.receive(Array("state=idle:app=opencode".utf8))
        #expect(status.activity == .idle, "the root speaks for the program")
        status.receive(Array("state=blocked:id=ses_a:kind=permission:msg=\(b64("Permission needs input"))".utf8))
        #expect(status.activity == .needsYou(kind: .permission, detail: "Permission needs input"),
                "a blocked child means the user is needed, whatever the root says")
        status.receive(Array("state=blocked:id=ses_b:kind=question:title=\(b64("Pick one"))".utf8))
        #expect(status.activity == .needsYou(kind: .question, detail: "Pick one"), "the latest, its title if no message")
        status.receive(Array("state=clear:id=ses_b".utf8))
        status.receive(Array("state=clear:id=ses_a".utf8))
        status.receive(Array("state=done:app=pi:msg=\(b64("Refactored the parser"))".utf8))
        #expect(status.activity == .done(detail: "Refactored the parser"))
    }

    @Test("a finish out of sight is kept until seen: done, error, or OpenCode's working then idle; not one in sight")
    func finishedUnseen() {
        let status = TerminalProgramStatus()
        status.receive(Array("state=working:app=pi".utf8))
        status.receive(Array("state=done:app=pi".utf8))
        #expect(status.finishedUnseen, "finished with nobody looking")
        status.isInSight = true
        #expect(!status.finishedUnseen, "seen")

        status.receive(Array("state=working:app=pi".utf8))
        status.receive(Array("state=done:app=pi".utf8))
        #expect(!status.finishedUnseen, "finished in sight: seen as it happens")

        status.isInSight = false
        status.receive(Array("state=working:app=opencode".utf8))
        status.receive(Array("state=idle:app=opencode".utf8))
        #expect(status.finishedUnseen, "OpenCode never says done: working then idle is its finish")
        status.receive(Array("state=working:app=opencode".utf8))
        #expect(!status.finishedUnseen, "working again: the finish is history")

        status.receive(Array("state=blocked:app=codex:kind=permission".utf8))
        status.receive(Array("state=error:app=codex".utf8))
        #expect(status.finishedUnseen, "from waiting on the user to an error")

        let fresh = TerminalProgramStatus()
        fresh.receive(Array("state=idle:app=codex".utf8))
        #expect(!fresh.finishedUnseen, "idle from the start is no finish")
    }

    @Test("a wait begun out of sight is unseen until seen or over; one begun in sight, or already seen, never is")
    func needsYouUnseen() {
        var unseen = 0, seen = 0
        TerminalProgramStatus.onNeedsYouUnseen = { _ in unseen += 1 }
        TerminalProgramStatus.onNeedsYouSeen = { _ in seen += 1 }
        defer { TerminalProgramStatus.onNeedsYouUnseen = nil; TerminalProgramStatus.onNeedsYouSeen = nil }
        let status = TerminalProgramStatus()
        status.receive(Array("state=working:app=pi".utf8))
        status.receive(Array("state=blocked:app=pi:kind=question".utf8))
        #expect(status.needsYouUnseen && unseen == 1)
        status.receive(Array("state=blocked:app=pi:kind=permission".utf8))
        #expect(unseen == 1, "still the same wait")
        status.receive(Array("state=working:app=pi".utf8))
        #expect(!status.needsYouUnseen && seen == 1, "over: answered")
        status.receive(Array("state=blocked:app=pi".utf8))
        status.isInSight = true
        #expect(!status.needsYouUnseen && unseen == 2 && seen == 2, "seen")
        status.isInSight = false
        #expect(!status.needsYouUnseen && unseen == 2, "left again: a wait already seen")
        status.receive(Array("state=working:app=pi".utf8))
        status.isInSight = true
        status.receive(Array("state=blocked:app=pi".utf8))
        #expect(!status.needsYouUnseen && unseen == 2, "begun in sight")
    }

    @Test("the terminal's in-sight, said to its bell notice, reaches its program status")
    func inSightFromTheBellNotice() {
        let model = SwiftTermHostModel()
        model.programStatus.receive(Array("state=working:app=codex".utf8))
        model.programStatus.receive(Array("state=done:app=codex".utf8))
        #expect(model.programStatus.finishedUnseen)
        model.bellNotice.isInSight = true
        #expect(!model.programStatus.finishedUnseen, "its tab came into sight")
        #expect(model.programStatus.isInSight)
        model.bellNotice.isInSight = false
        #expect(!model.programStatus.isInSight)
    }

    #if os(macOS)
    /// The whole way in: SwiftTerm reading OSC 7501 in a terminal's output hands its body to the reader, with either
    /// terminator, and draws nothing of it.
    @Test("from a terminal's output, ST- or BEL-terminated, to the records")
    func fromOutput() {
        let view = TerminalView(frame: CGRect(x: 0, y: 0, width: 640, height: 400))
        let reader = TerminalProgramStatusReader(terminal: view.getTerminal())
        let status = TerminalProgramStatus()
        reader.onReport = { status.receive($0) }

        view.feed(text: "before\u{1B}]7501;state=working:app=codex\u{1B}\\after")
        #expect(status.root == TerminalProgramRecord(state: .working, app: "codex"))
        view.feed(text: "\u{1B}]7501;state=blocked:app=codex:kind=permission\u{07}")
        #expect(status.root?.state == .blocked && status.root?.kind == .permission)
        let line = view.getTerminal().getLine(row: 0)?.translateToString(trimRight: true) ?? ""
        #expect(line == "beforeafter", "the report is not drawn")
    }

    /// Claude Code, Antigravity and Pi ask before they report (`OSC 7501 ; ?`, then DA1, and take whichever answer comes
    /// first): a terminal the app emulates itself answers, so they report there. (In a tmux tab the engines drop the
    /// answer, as every answer the terminal makes while tmux's output is read: `isTmuxControlClient`.)
    @Test("the support query is answered `OSC 7501 ; ?`, through the host like any answer")
    func answersTheQuery() {
        let model = SwiftTermHostModel()
        var sent: [UInt8] = []
        let coordinator = SwiftTermHostView.Coordinator(model: model, onSendData: { sent += $0 }, onResize: { _, _ in },
                                                         onTitleChanged: { _ in }, onBell: {})
        let view = TerminalView(frame: CGRect(x: 0, y: 0, width: 640, height: 400))
        view.terminalDelegate = coordinator
        let reader = TerminalProgramStatusReader(terminal: view.getTerminal())
        view.feed(text: "\u{1B}]7501;?\u{1B}\\")
        #expect(String(decoding: sent, as: UTF8.self) == "\u{1B}]7501;?\u{1B}\\")
        sent = []
        view.feed(text: "\u{1B}]7501;state=working:app=claude-code\u{1B}\\")
        #expect(sent.isEmpty, "a report is not answered")
        _ = reader
    }
    #endif

    @Test("turns begun and ended are counted whoever is looking; a wait for a person mid-turn is the same turn")
    func turns() {
        let status = TerminalProgramStatus()
        status.isInSight = true
        for body in ["state=idle", "state=working", "state=blocked:kind=permission", "state=working", "state=idle"] {
            status.receive(Array(body.utf8))
        }
        #expect(status.turnsBegun == 1 && status.turnsEnded == 1)
        status.isInSight = false
        status.receive(Array("state=working".utf8))
        status.receive(Array("state=done".utf8))
        #expect(status.turnsBegun == 2 && status.turnsEnded == 2)
    }

}
