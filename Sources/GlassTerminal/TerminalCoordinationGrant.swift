//
//  TerminalCoordinationGrant.swift
//  Glass Power Tools — GlassTerminal
//
//  Agent tabs from Vision Pro, iPad and iPhone (D124, 2026-12-19). The owner, on the headset: "I can't create a new
//  terminal on [his Mac] and set it to allow agents. In fact I can't see that feature at all", then "build the
//  coordination from the headset and ios". Allow Coordination is the person's word that an agent in a Mac's tab may
//  open and drive tabs; on the Mac only the person's click gives it. From another device the word travels over SSH,
//  where any program of the person's on the Mac could say the same — an agent in a tab not allowed, giving itself
//  leave. So a device signs what it asks with a key only Glass Power Tools reads: kept in iCloud Keychain, in the
//  app's own access group, which no other program on the Mac can open. A Mac's app makes the key (`TerminalCoordinationKey`);
//  iCloud Keychain brings it to the person's other devices. The Mac checks the signature, that it is meant for this run
//  of its app, the time and that the request is new, and only then acts (`MacAgentTabs.fromDevice`); what it did, it
//  signs back (`proof`), so a stand-in for `glass` can't say a stop was done.
//
//  The request goes over the terminal's own SSH connection, to the `glass` command in the Mac's app folder
//  (`glass device`), which hands it to the app as `glass` hands an agent's.
//

import CryptoKit
import Foundation
import GlasSecretStore

/// One device's word for one tmux session on a Mac: let its tab coordinate, or stop.
nonisolated struct TerminalCoordinationGrant: Codable, Equatable, Sendable {
    /// The tmux session, and when tmux made it: a session made again under the name is another terminal.
    var session: String
    var created: Int
    var allow: Bool
    /// The run of the Mac's app it is meant for (`run(device:pid:)`), as its Open Windows file says: another Mac
    /// sharing the key, or the same app started again, refuses it, so a request seen once is spent with that run.
    var app: String
    /// The asking device's kind ("Vision Pro"), for the Mac's log.
    var device: String
    /// When it was asked, in whole seconds since 1970, and a value never sent again.
    var issued: Int
    var nonce: String

    /// How far a request's time may be from the Mac's: the request's way there takes seconds; devices set their
    /// clocks from the network.
    static let lifetime: TimeInterval = 300

    init(session: String, created: Int, allow: Bool, app: String, device: String, issued: Date = Date(),
         nonce: String = UUID().uuidString) {
        self.session = session
        self.created = created
        self.allow = allow
        self.app = app
        self.device = device
        self.issued = Int(issued.timeIntervalSince1970)
        self.nonce = nonce
    }

    /// A run of a Mac's app: its device in the shared layout and its process, as its Open Windows file says.
    static func run(device: String, pid: Int) -> String { "\(device)/\(pid)" }

    /// The Mac's word that it did what `self` asked: what a device trusts, never the `ok` beside it, which anything
    /// answering in `glass`'s place could print.
    func proof(with key: SymmetricKey) -> String {
        let said = ["done", session, String(created), allow ? "1" : "0", app, nonce].joined(separator: "\n")
        return Self.base64URL(Data(HMAC<SHA256>.authenticationCode(for: Data(said.utf8), using: key)))
    }

    func isProof(_ proof: String?, with key: SymmetricKey) -> Bool {
        guard let proof, let code = Self.data(base64URL: Substring(proof)) else { return false }
        let said = ["done", session, String(created), allow ? "1" : "0", app, nonce].joined(separator: "\n")
        return HMAC<SHA256>.isValidAuthenticationCode(code, authenticating: Data(said.utf8), using: key)
    }

    /// The signed form, made of base64url characters only, so a shell's single quotes hold it: the grant's JSON and its
    /// HMAC-SHA256, each base64url, joined by a dot. The Mac checks the bytes it was given, never a re-encoding.
    func signed(with key: SymmetricKey) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let body = try? encoder.encode(self) else { return nil }
        let code = Data(HMAC<SHA256>.authenticationCode(for: body, using: key))
        return Self.base64URL(body) + "." + Self.base64URL(code)
    }

    /// Why a Mac turned a request down, in words for the device that asked.
    enum Refusal: Error, Equatable {
        case unreadable
        case notSigned
        case anotherRun
        case outOfTime
        case usedAlready

        var words: String {
            switch self {
            case .unreadable:
                "The Mac couldn't read the request. Update Glass Power Tools on both devices, then try again."
            case .notSigned:
                "This device and the Mac don't share Glass Power Tools' key for this yet. iCloud Keychain brings it within a few minutes of the Mac's app opening with agent tabs on. If it doesn't, check that iCloud Keychain is on for both, in Settings, under your name, then iCloud."
            case .anotherRun:
                "Glass Power Tools on the Mac started again after this device last looked. Wait a few seconds, then try again."
            case .outOfTime:
                "The request was too old when it reached the Mac, or one device's clock is off. Check that both set their time automatically, then try again."
            case .usedAlready:
                "The Mac had already taken this request once. Try again."
            }
        }
    }

    /// The grant `text` carries, when `key` signed it, it is meant for `app` (this run of the Mac's app) and it was
    /// made within `lifetime` of `now`. Whether its nonce is new is the receiver's to remember.
    static func opened(_ text: String, key: SymmetricKey, app: String,
                       now: Date = Date()) -> Result<TerminalCoordinationGrant, Refusal> {
        // Measured before anything is split: the socket takes up to a megabyte.
        guard text.utf8.count <= 4_096 else { return .failure(.unreadable) }
        let parts = text.split(separator: ".", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 2, let body = data(base64URL: parts[0]), let code = data(base64URL: parts[1]) else {
            return .failure(.unreadable)
        }
        guard HMAC<SHA256>.isValidAuthenticationCode(code, authenticating: body, using: key) else {
            return .failure(.notSigned)
        }
        guard let grant = try? JSONDecoder().decode(TerminalCoordinationGrant.self, from: body),
              TerminalTmux.isValidSessionName(grant.session), grant.created > 0, !grant.nonce.isEmpty,
              grant.nonce.utf8.count <= 64, grant.device.utf8.count <= 64, grant.app.utf8.count <= 128
        else { return .failure(.unreadable) }
        guard grant.app == app else { return .failure(.anotherRun) }
        guard abs(now.timeIntervalSince1970 - Double(grant.issued)) <= lifetime else { return .failure(.outOfTime) }
        return .success(grant)
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func data(base64URL text: Substring) -> Data? {
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { return nil }
        var base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }
}

/// Requests this run of the Mac's app has taken, by nonce, for as long as one could still arrive in time: each is taken
/// once. In memory only: a request names the run it is for (`TerminalCoordinationGrant.app`), so the next run refuses
/// every one this run took.
nonisolated struct TerminalCoordinationNonces: Sendable {
    private var seen: [String: Date] = [:]

    /// Whether `nonce` is new; remembered when it is. Kept past the furthest a request can still be in time: made
    /// `lifetime` ahead of the Mac's clock and arriving at once, it is good for twice that.
    mutating func take(_ nonce: String, now: Date = Date()) -> Bool {
        seen = seen.filter { now.timeIntervalSince($0.value) <= 2 * TerminalCoordinationGrant.lifetime + 1 }
        guard seen[nonce] == nil else { return false }
        seen[nonce] = now
        return true
    }
}

/// The key a Mac's app makes and the person's other devices read, in iCloud Keychain (synchronized, the app's access
/// group, as saved passwords are: `KeychainManager.config`). Only a Mac makes it, so two devices never race to.
nonisolated struct TerminalCoordinationKey: Sendable {
    let read: @Sendable () -> Data?
    let addIfAbsent: @Sendable (Data) -> Void

    static let account = "terminal.agent-tabs.device-key"

    static var live: TerminalCoordinationKey {
        TerminalCoordinationKey(
            read: {
                try? KeychainOperations.retrieveData(account: account, service: KeychainManager.config.passwordsService,
                                                     config: KeychainManager.config, allowAuthenticationUI: false)
            },
            addIfAbsent: { data in
                _ = try? KeychainOperations.addDataIfAbsent(data, account: account,
                                                            service: KeychainManager.config.passwordsService,
                                                            config: KeychainManager.config)
            })
    }

    /// The key, when this device has it.
    func key() -> SymmetricKey? {
        guard let data = read(), data.count == 32 else { return nil }
        return SymmetricKey(data: data)
    }

    /// The key, made first if none is here yet: a Mac's, as agent tabs start. What another Mac may have made first
    /// wins: the one read back is the one used.
    func keyMadeIfAbsent() -> SymmetricKey? {
        if let key = key() { return key }
        addIfAbsent(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
        return key()
    }
}
