//
//  TerminalCoordinationAsk.swift
//  Glass Power Tools — GlassTerminal
//
//  Allow Coordination from Vision Pro, iPad and iPhone (D124): a terminal here on a Mac whose own Glass Power Tools runs
//  asks that Mac's app, over the terminal's own SSH connection, to allow the Mac's tab on its tmux session to coordinate,
//  or to stop. The request is signed (`TerminalCoordinationGrant`) and handed to the `glass` command in the Mac's app
//  folder, which passes it to the app; the app opens the session's window first when no tab there shows it.
//

import CryptoKit
import Foundation
import os
import GlassShell

@MainActor
enum TerminalCoordinationAsk {
    /// Where the `glass` command is, from the home folder of a Mac whose app has run with agent tabs on
    /// (`MacAgentTabsServer.commandPath`).
    nonisolated static let commandPath = "Library/Application Support/Glass Power Tools/agent-tabs/bin/glass"
    /// The answers that aren't the app's: no command there, a command too old to take this, and the app not answering
    /// (`AgentTabs.unansweredMarker`).
    nonisolated static let noCommandMarker = "__glass_no_agent_command__"
    nonisolated static let oldCommandMarker = "__glass_agent_command_failed__"
    nonisolated static let unansweredMarker = "__glass_unanswered__"

    /// Asks the Mac `terminal` runs on, whose app answered the last look as `app` (`TerminalCoordinationGrant.run`), to
    /// allow its tab to coordinate, or to stop. Nil when it did; else why not, in words that say what to do.
    static func ask(_ allow: Bool, for terminal: TerminalSession, app: String, key: TerminalCoordinationKey = .live,
                    device: String = GlassTailscaleReach.deviceName) async -> String? {
        let machine = terminal.server.name
        guard let name = terminal.tmuxSessionName, let created = terminal.tmuxSessionCreated else {
            return "This terminal isn't kept in tmux on \(machine) yet. Wait a moment, then try again."
        }
        guard let key = key.key() else { return noKey(machine: machine) }
        let grant = TerminalCoordinationGrant(session: name, created: created, allow: allow, app: app, device: device)
        guard let signed = grant.signed(with: key) else { return "The request couldn't be made. Try again." }
        do {
            // The Mac may open a window and wait for its tab first.
            let output = try await terminal.runTmuxCommand(command(signed), timeoutSeconds: 30)
            return answer(output, machine: machine, to: grant, key: key)
        } catch {
            Logger.ssh.notice("Allow Coordination not asked: \(error.localizedDescription, privacy: .public)")
            return "\(machine) couldn't be asked. \(TerminalListingSkip.classify(error).explanation)"
        }
    }

    /// The command run on the Mac: `glass device` with the signed request, which holds only base64url characters and a
    /// dot, so single quotes hold it. Never a failure on standard error: every way it can end prints a line.
    nonisolated static func command(_ signed: String) -> String {
        let script = "g=\"$HOME/\(commandPath)\"; [ -x \"$g\" ] || { echo \(noCommandMarker); exit 0; }; "
            + "\"$g\" device '\(signed)' 2>/dev/null || echo \(oldCommandMarker)"
        return "sh -c " + TerminalTmux.quoted(script)
    }

    /// What the Mac's answer to `grant` comes to: nil when it was done, else why not. Done only in the app's signed
    /// word (`TerminalCoordinationGrant.proof`): anything else on the Mac, a stand-in for `glass` among them, could print
    /// `ok`. A refusal needs no signature: believing one does nothing.
    nonisolated static func answer(_ output: String, machine: String, to grant: TerminalCoordinationGrant,
                                   key: SymmetricKey) -> String? {
        let lines = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        if lines.contains(noCommandMarker) {
            return """
                Agent tabs aren't set up on \(machine). In Glass Power Tools there, turn on "Let agents open and drive \
                tabs" in Settings, under Agents, then try again.
                """
        }
        if lines.contains(unansweredMarker) {
            return """
                Glass Power Tools on \(machine) isn't answering. It needs to be open there, with "Let agents open and \
                drive tabs" on in its Settings, under Agents.
                """
        }
        if lines.contains(oldCommandMarker) {
            return "Glass Power Tools on \(machine) is older than this one. Update it there, then try again."
        }
        struct Reply: Decodable {
            var ok: Bool
            var text: String?
            var proof: String?
        }
        for line in lines.reversed() where line.hasPrefix("{") {
            guard let reply = try? JSONDecoder().decode(Reply.self, from: Data(line.utf8)) else { continue }
            guard reply.ok else { return reply.text ?? "Glass Power Tools on \(machine) said no." }
            guard grant.isProof(reply.proof, with: key) else {
                return """
                    The answer from \(machine) wasn't signed by Glass Power Tools there, so it can't be trusted. Look at \
                    the terminal's tab on \(machine) to see whether it is allowed, and update Glass Power Tools there.
                    """
            }
            return nil
        }
        return "\(machine) answered with something Glass Power Tools can't read. Update it on both devices, then try again."
    }

    nonisolated static func noKey(machine: String) -> String {
        """
        This device doesn't have the key Glass Power Tools on \(machine) keeps in iCloud Keychain for this. iCloud \
        Keychain brings it within a few minutes of the app opening there with agent tabs on. If it doesn't, check that \
        iCloud Keychain is on for both, in Settings, under your name, then iCloud.
        """
    }
}
