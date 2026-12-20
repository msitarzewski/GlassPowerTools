//
//  TerminalCoordinationGrantTests.swift
//  Glass Power Tools — GlassTerminalTests
//
//  Allow Coordination from Vision Pro, iPad and iPhone (D124). What must hold: a Mac acts only on a request signed with
//  the key the person's devices share, meant for that run of its app, made within minutes, taken once; the signed form
//  survives a shell's single quotes; the device believes "done" only in the Mac app's signed word, and reads every other
//  way the Mac can answer in words that say what to do; a listing says which sessions' tabs are allowed without changing
//  the listing's own lines; the switch takes one request at a time.
//

import CryptoKit
import Foundation
import Testing
@testable import GlassTerminal

@Suite("Allow Coordination from another device")
struct TerminalCoordinationGrantTests {
    private let key = SymmetricKey(size: .bits256)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let app = TerminalCoordinationGrant.run(device: "D1", pid: 4_242)

    private func grant(allow: Bool = true, at date: Date? = nil, nonce: String = "n-1",
                       app: String? = nil) -> TerminalCoordinationGrant {
        TerminalCoordinationGrant(session: "glass-12", created: 1_799_999_000, allow: allow, app: app ?? self.app,
                                  device: "Vision Pro", issued: date ?? now, nonce: nonce)
    }

    private func opened(_ text: String, key: SymmetricKey? = nil, at date: Date? = nil)
        -> Result<TerminalCoordinationGrant, TerminalCoordinationGrant.Refusal> {
        TerminalCoordinationGrant.opened(text, key: key ?? self.key, app: app, now: date ?? now)
    }

    @Test("signed with the shared key, for this run, made within minutes: opened as it was made")
    func opens() throws {
        let signed = try #require(grant().signed(with: key))
        #expect(opened(signed, at: now.addingTimeInterval(4)) == .success(grant()))
        #expect(signed.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) },
                "only characters a shell's single quotes hold as they are")
    }

    @Test("another key, a changed byte, a changed code: refused as not signed")
    func notSigned() throws {
        let signed = try #require(grant().signed(with: key))
        #expect(opened(signed, key: SymmetricKey(size: .bits256)) == .failure(.notSigned))
        // An agent on the Mac rewriting a request it saw, to allow another session: the body changes, the code doesn't.
        let parts = signed.split(separator: ".")
        var other = grant()
        other.session = "glass-3"
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let forged = TerminalCoordinationGrant.base64URL(try encoder.encode(other)) + "." + parts[1]
        #expect(opened(forged) == .failure(.notSigned))
        var code = Array(parts[1])
        code[0] = code[0] == "A" ? "B" : "A"
        #expect(opened(parts[0] + "." + String(code)) == .failure(.notSigned))
    }

    @Test("meant for another Mac sharing the key, or for this app before it started again: refused")
    func anotherRun() throws {
        for run in [TerminalCoordinationGrant.run(device: "D2", pid: 4_242), TerminalCoordinationGrant.run(device: "D1", pid: 99)] {
            let signed = try #require(grant(app: run).signed(with: key))
            #expect(opened(signed) == .failure(.anotherRun), "\(run)")
        }
    }

    @Test("made more than five minutes before or after the Mac's time: refused")
    func outOfTime() throws {
        for offset in [-301.0, 301.0] {
            let signed = try #require(grant(at: now.addingTimeInterval(offset)).signed(with: key))
            #expect(opened(signed) == .failure(.outOfTime))
        }
        let signed = try #require(grant(at: now.addingTimeInterval(-299)).signed(with: key))
        #expect(opened(signed) == .success(grant(at: now.addingTimeInterval(-299))))
    }

    @Test("not the signed form, too long, no session time, or a session name tmux wouldn't take: unreadable")
    func unreadable() throws {
        for text in ["", "abc", "a.b.c", "a b.c", "@@@.###", String(repeating: "a.", count: 3_000)] {
            #expect(opened(text) == .failure(.unreadable), "\(text.prefix(20))")
        }
        var bad = grant()
        bad.session = "-t"
        #expect(opened(try #require(bad.signed(with: key))) == .failure(.unreadable))
        bad = grant()
        bad.created = 0
        #expect(opened(try #require(bad.signed(with: key))) == .failure(.unreadable))
        // Signed, but without when the session was made: a name alone could be any session made under it.
        let body = Data(#"{"allow":true,"app":"D1/4242","device":"Vision Pro","issued":1800000000,"nonce":"n","session":"glass-12"}"#.utf8)
        let code = Data(HMAC<SHA256>.authenticationCode(for: body, using: key))
        let unsigned = TerminalCoordinationGrant.base64URL(body) + "." + TerminalCoordinationGrant.base64URL(code)
        #expect(opened(unsigned) == .failure(.unreadable))
    }

    @Test("each request is taken once, for as long as it could still be in time")
    func takenOnce() {
        var nonces = TerminalCoordinationNonces()
        let first = nonces.take("a", now: now)
        let again = nonces.take("a", now: now.addingTimeInterval(500))
        let other = nonces.take("b", now: now.addingTimeInterval(500))
        // Made five minutes ahead of the Mac's clock and taken at once, it is in time for ten.
        let atTheEdge = nonces.take("a", now: now.addingTimeInterval(600))
        let later = nonces.take("a", now: now.addingTimeInterval(602))
        #expect(first && !again && other)
        #expect(!atTheEdge, "still in time at ten minutes")
        #expect(later, "older than any request still in time")
    }

    @Test("the Mac's word that it was done: only for that request, only with the key")
    func proof() {
        let done = grant().proof(with: key)
        #expect(grant().isProof(done, with: key))
        #expect(!grant(allow: false).isProof(done, with: key), "a stop isn't proved by an allow's word")
        #expect(!grant(nonce: "n-2").isProof(done, with: key), "nor another request's")
        #expect(!grant().isProof(done, with: SymmetricKey(size: .bits256)))
        #expect(!grant().isProof(nil, with: key) && !grant().isProof("AAAA", with: key))
    }

    @Test("the key: read where it is; a Mac makes it once, and keeps what another made first")
    func keyStore() {
        let store = KeyStore()
        let keys = TerminalCoordinationKey(read: { store.data }, addIfAbsent: { data in
            store.adds += 1
            if store.data == nil { store.data = data }
        })
        #expect(keys.key() == nil)
        let made = keys.keyMadeIfAbsent()
        #expect(made != nil && store.adds == 1)
        #expect(keys.keyMadeIfAbsent() == made && store.adds == 1, "made once")
        store.data = Data(repeating: 7, count: 16)
        #expect(keys.key() == nil, "a key of the wrong size is no key")
    }

    // MARK: The device's side

    @Test("the command runs glass device from the app's folder, with the request in single quotes")
    func command() throws {
        let command = TerminalCoordinationAsk.command("abc_-.DEF")
        #expect(command.hasPrefix("sh -c '"))
        #expect(command.contains("Library/Application Support/Glass Power Tools/agent-tabs/bin/glass"))
        #expect(command.contains(#"device '\''abc_-.DEF'\''"#), "the signed request, quoted inside the quoted script")
    }

    #if os(macOS)
    @Test("run by a real sh: the request reaches glass whole; no glass, or one too old, each says so")
    func commandInAShell() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("gca-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: home) }
        let signed = try #require(grant().signed(with: key))
        func run() throws -> String {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", TerminalCoordinationAsk.command(signed)]
            process.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin"]
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            process.waitUntilExit()
            return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        }
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        #expect(try run().contains(TerminalCoordinationAsk.noCommandMarker), "no glass there")

        let glass = home.appendingPathComponent(TerminalCoordinationAsk.commandPath)
        try FileManager.default.createDirectory(at: glass.deletingLastPathComponent(), withIntermediateDirectories: true)
        // A stand-in that answers as the app does only when given `device` and the request exactly as signed.
        let script = "#!/bin/sh\n[ \"$1\" = device ] && [ \"$2\" = '\(signed)' ] && [ $# -eq 2 ] || exit 3\n"
            + "echo '{\"ok\":true,\"proof\":\"\(grant().proof(with: key))\",\"text\":\"allowed\"}'\n"
        try script.write(to: glass, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: glass.path)
        let output = try run()
        #expect(TerminalCoordinationAsk.answer(output, machine: "alpha", to: grant(), key: key) == nil, "\(output)")

        // A glass from before `device`: it refuses an unknown verb.
        try "#!/bin/sh\necho 'glass: unknown command' >&2\nexit 2\n".write(to: glass, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: glass.path)
        #expect(TerminalCoordinationAsk.answer(try run(), machine: "alpha", to: grant(), key: key)?
            .contains("older than this one") == true)
    }
    #endif

    @Test("every way the Mac answers, read: done in its signed word, refused, not set up, not answering, too old, garbled")
    func answers() {
        func answer(_ output: String, to asked: TerminalCoordinationGrant? = nil) -> String? {
            TerminalCoordinationAsk.answer(output, machine: "alpha", to: asked ?? grant(), key: key)
        }
        let proof = grant().proof(with: key)
        #expect(answer(#"{"ok":true,"proof":"\#(proof)","text":"allowed"}"# + "\n") == nil)
        // Anything printing ok in glass's place, a stop it never did among them, isn't believed.
        #expect(answer(#"{"ok":true,"text":"not allowed"}"#, to: grant(allow: false))?.contains("wasn't signed") == true)
        #expect(answer(#"{"ok":true,"proof":"\#(proof)"}"#, to: grant(allow: false))?.contains("wasn't signed") == true)
        #expect(answer(#"{"ok":false,"text":"Agent tabs are off."}"#) == "Agent tabs are off.")
        #expect(answer(TerminalCoordinationAsk.noCommandMarker)?.contains("Agent tabs aren't set up on alpha") == true)
        #expect(answer(TerminalCoordinationAsk.unansweredMarker)?.contains("isn't answering") == true)
        #expect(answer(TerminalCoordinationAsk.oldCommandMarker)?.contains("older than this one") == true)
        #expect(answer("zsh: something\n")?.contains("can't read") == true)
    }

    // MARK: What the listing says, and the switch

    @Test("a listing's coordination lines mark those sessions, only with 1, and are never sessions themselves")
    func listing() {
        let output = "glass-1\t1\t1\t1790000000\nglass-2\t0\t1\t1790000000\nglass-3\t0\t1\t1790000000\n"
            + "\(TerminalTmux.coordinatingMarker)\tglass-1\t\n"
            + "\(TerminalTmux.coordinatingMarker)\tglass-2\t1\n"
            + "\(TerminalTmux.coordinatingMarker)\tglass-3\t0\n"
            + "__glass_tmux_list_complete__\n"
        guard case .sessions(let sessions) = TerminalTmux.parse(output, requireComplete: true) else {
            Issue.record("not a complete list")
            return
        }
        #expect(sessions.map(\.name) == ["glass-1", "glass-2", "glass-3"])
        #expect(sessions.map(\.coordinates) == [false, true, false])
        #expect(TerminalTmux.listScript(tmux: "tmux").contains(TerminalTmux.coordinatingMarker))
    }

    @Test("the switch: shown for a Mac whose app runs, as the Mac says; what was asked until answered; one at a time")
    @MainActor
    func switchState() {
        let follower = TerminalWorkerFollower()
        let machine = UUID()
        let session = TerminalFollowedSession(machine: machine, name: "glass-2")
        var allowed = TerminalTmux.Session(name: "glass-2", attachedClients: 0, windows: 1)
        allowed.coordinates = true
        follower.noteCoordination(on: machine, .init(sessions: [allowed], keepsItsOwn: true, appRun: app))
        #expect(follower.glassApps[machine] == app)
        #expect(follower.allowsCoordination(session))

        follower.beginAsking(false, for: session)
        #expect(follower.isAsking(session) && !follower.allowsCoordination(session), "what was asked, meanwhile")
        follower.finishAsking(for: session, done: false)
        #expect(!follower.isAsking(session) && follower.allowsCoordination(session), "refused: as the Mac said")
        follower.beginAsking(false, for: session)
        follower.finishAsking(for: session, done: true)
        #expect(!follower.allowsCoordination(session), "done: as asked, until the next look")

        follower.noteCoordination(on: machine, .init(sessions: [], keepsItsOwn: false))
        #expect(follower.glassApps[machine] == nil, "the app quit there: no switch")
    }
}

/// The Keychain, as the key store sees it: set from its `@Sendable` closures.
private nonisolated final class KeyStore: @unchecked Sendable {
    var data: Data?
    var adds = 0
}
