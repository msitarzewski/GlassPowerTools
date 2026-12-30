//
//  MacAgentTabServers.swift
//  Glass Power Tools — GlassTerminal (macOS)
//
//  Agent tabs on servers (D129; `tasks/2026-12/2026-12-29_agent-tabs-servers.md`). An agent in an allowed tab on this
//  Mac opens a tab on a server the person has allowed, and drives it as it drives a local one. What differs is here:
//  which servers, kept on this Mac and off until the person says; and how tmux on a server is asked, over the tab's own
//  SSH connection, which can be down while everything there runs on.
//

#if os(macOS)
import Foundation
import GlassLayers
import GlassShell
import SwiftUI

/// The saved servers agents on this Mac may open tabs on.
@MainActor
enum MacAgentTabServers {
    static var allowed: Set<UUID> { allowed(in: GlassUITestRun.settingsDefaults) }

    static func allowed(in defaults: UserDefaults) -> Set<UUID> {
        Set((defaults.stringArray(forKey: UserDefaultsKeys.agentTabServers) ?? []).compactMap(UUID.init(uuidString:)))
    }

    static func set(_ server: UUID, allowed allow: Bool, in defaults: UserDefaults = GlassUITestRun.settingsDefaults) {
        var servers = allowed(in: defaults)
        if allow { servers.insert(server) } else { servers.remove(server) }
        defaults.set(servers.map(\.uuidString).sorted(), forKey: UserDefaultsKeys.agentTabServers)
    }

    /// The server an agent means by `name`: its saved name, in any case, else its address.
    static func named(_ name: String, among servers: [ServerConfiguration]) -> [ServerConfiguration] {
        let byName = servers.filter { $0.name.compare(name, options: .caseInsensitive) == .orderedSame }
        return byName.isEmpty ? servers.filter { $0.host.compare(name, options: .caseInsensitive) == .orderedSame } : byName
    }

    // MARK: tmux on a server

    /// What tmux there said.
    enum Answer: Equatable {
        case output(String)
        /// tmux refused: the session isn't there any more.
        case failed
        /// The machine couldn't be asked. What runs there may well still run.
        case unreachable
    }

    private nonisolated static let done = "__glass_done__"
    private nonisolated static let failed = "__glass_failed__"

    /// One tmux command as the account's shell runs it. Its own end says whether tmux did it: over SSH an exit status
    /// that isn't 0 and a word on standard error both read as the command not having run.
    nonisolated static func command(_ arguments: [String]) -> String {
        let run = (["tmux", "-u"] + arguments.map(TerminalTmux.quoted)).joined(separator: " ")
        return "sh -c " + TerminalTmux.quoted(
            TerminalTmux.searchPath + "if \(run) 2>/dev/null; then echo \(done); else echo \(failed); fi")
    }

    nonisolated static func answer(_ output: String) -> Answer {
        var lines = output.split(separator: "\n", omittingEmptySubsequences: false)
        while lines.last?.isEmpty == true { lines.removeLast() }
        switch lines.popLast() {
        case .some(let last) where last == done: return .output(lines.joined(separator: "\n"))
        case .some(let last) where last == failed: return .failed
        default: return .unreachable
        }
    }

    static func ask(_ terminal: TerminalSession, _ arguments: [String]) async -> Answer {
        guard terminal.state == .connected else { return .unreachable }
        // Up to 2,000 rows of a wide screen.
        guard let output = try? await terminal.runTmuxCommand(command(arguments), maxResponseBytes: 4 << 20) else {
            return .unreachable
        }
        return answer(output)
    }

    /// Whether a session's shell is the program in front there, by its terminal's process group. A script goes by its
    /// shell's name in tmux, so the name alone would take one still running for one that ended. nil where it can't be told.
    nonisolated static func shellInFrontCommand(session: String) -> String {
        "sh -c " + TerminalTmux.quoted(
            TerminalTmux.searchPath
                + "p=$(tmux -u display-message -p -t \(TerminalTmux.quoted("=" + session + ":")) '#{pane_pid}' 2>/dev/null); "
                // Linux says it in /proc, after the program's name in brackets; BusyBox's ps can't, and a small machine may
                // have no ps. Elsewhere, ps.
                + "[ -n \"$p\" ] || exit 0; s=$(cat \"/proc/$p/stat\" 2>/dev/null); "
                + "if [ -n \"$s\" ]; then set -- ${s##*) }; t=$6; else t=$(ps -o tpgid= -p \"$p\" 2>/dev/null | tr -d ' '); fi; "
                + "[ -n \"$t\" ] || exit 0; [ \"$t\" = \"$p\" ] && echo shell || echo program; exit 0")
    }

    static func shellInFront(_ terminal: TerminalSession, session: String) async -> Bool? {
        guard terminal.state == .connected,
              let output = try? await terminal.runTmuxCommand(shellInFrontCommand(session: session)) else { return nil }
        switch output.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "shell": return true
        case "program": return false
        default: return nil
        }
    }

    /// A folder on a server as `--cwd` gave it: a relative one is from the account's home, where SSH starts.
    nonisolated static func folder(_ asked: String?) -> String? {
        guard let asked, !asked.isEmpty else { return nil }
        return asked.hasPrefix("/") || asked == "~" || asked.hasPrefix("~/") ? asked : "~/" + asked
    }

    /// The same for an agent on the server itself: where it ran `glass`, unless it said; a relative one from there.
    nonisolated static func folder(_ asked: String?, from here: String) -> String? {
        guard let asked, !asked.isEmpty else { return folder(here) }
        return asked.hasPrefix("/") || asked == "~" || asked.hasPrefix("~/") || !here.hasPrefix("/")
            ? folder(asked) : (here == "/" ? "" : here) + "/" + asked
    }

    /// Whether the folder is there; nil when the machine couldn't be asked. tmux starts a session whose folder is
    /// missing in the home folder, without a word, and the command would run in the wrong place.
    static func hasFolder(_ folder: String, _ terminal: TerminalSession) async -> Bool? {
        let command = "sh -c " + TerminalTmux.quoted("[ -d \(TerminalTmux.shellPath(folder)) ] && echo yes || echo no")
        switch (try? await terminal.runTmuxCommand(command))?.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "yes": return true
        case "no": return false
        default: return nil
        }
    }
}

/// `glass` for an allowed tab on a server, as its notice says.
enum MacServerAgentCommand: Equatable {
    case ready(path: String)
    case notInstalled
    /// The terminal is a plain shell; the server has no tmux; its tmux is older than 3.2.
    case notInTmux, noTmuxThere, oldTmux

    /// The command's full path as typed there, once it is there.
    var path: String? { if case .ready(let path) = self { Self.shown(path) } else { nil } }

    /// The command as typed there: the account's own folder as `~`.
    static func shown(_ path: String) -> String {
        for folder in ["/.local/bin/glass", "/.glass/bin/glass"] where path.hasSuffix(folder) { return "~" + folder }
        return path
    }

    func words(server: String) -> String {
        switch self {
        case .ready(let path):
            "Agents in this tab can open and drive tabs on \(server). Tell yours: \u{201C}Run \(Self.shown(path)) help, and use it for this.\u{201D}"
        case .notInstalled:
            "The glass command couldn't be put on \(server), so agents here can't open tabs yet. Check that your account can write to its home folder there, then turn Allow Coordination off and on again."
        case .notInTmux:
            "Agents here can't open tabs: this terminal isn't kept in tmux. Turn on Keep Sessions Running with tmux for \(server), then open a new terminal there."
        case .noTmuxThere:
            "Agents here can't open tabs: \(server) has no tmux. Install tmux there, then open a new terminal."
        case .oldTmux:
            "Agents here can't open tabs: the tmux on \(server) is older than 3.2. Update it there, then open a new terminal."
        }
    }
}

/// The notice, across the top of the terminal as a local tab's is (`MacGlassToolsBanner`).
struct MacServerAgentBanner: View {
    let command: MacServerAgentCommand
    let server: String
    let dismiss: () -> Void
    @State private var copied = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(command.words(server: server))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityIdentifier("glass-server-notice")
            if case .ready(let path) = command {
                Button(copied ? "Copied" : "Copy") {
                    TerminalSessionInfo.copy("Run \(MacServerAgentCommand.shown(path)) help, and use it for this.")
                    copied = true
                }
                .help("Copies the words for your agent")
                .accessibilityIdentifier("glass-server-notice-copy")
            }
            Button("Dismiss") { dismiss() }
                .accessibilityIdentifier("glass-server-notice-dismiss")
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial)
        .accessibilityElement(children: .contain)
    }
}

/// Settings ▸ Connections ▸ Agents: the servers agents may open tabs on, each off until turned on.
struct MacAgentTabServersSettings: View {
    let servers: [ServerConfiguration]
    @State private var allowed = MacAgentTabServers.allowed

    var body: some View {
        DisclosureGroup {
            if servers.isEmpty {
                Text("No saved servers yet.").foregroundStyle(.secondary)
            }
            ForEach(servers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { server in
                Toggle(isOn: Binding(get: { allowed.contains(server.id) }, set: { allow in
                    MacAgentTabServers.set(server.id, allowed: allow)
                    allowed = MacAgentTabServers.allowed
                })) {
                    Text(server.name)
                    Text("\(server.username)@\(server.host)").foregroundStyle(.secondary)
                }
                .accessibilityLabel("\(server.name), \(server.username)@\(server.host)")
                .accessibilityIdentifier("settings-agent-server-\(server.name)")
            }
        } label: {
            // On the heading alone: on the group it would be every switch's too.
            LabeledContent("Servers agents may use", value: summary)
                .accessibilityIdentifier("settings-agent-servers")
        }
        .disclosureGroupStyle(GlassFormDisclosureStyle())
        Text("An agent in a tab you allow on this Mac can also open tabs on these servers, signed in as you are, and start commands and agents there. Off for every server until you turn it on. This choice stays on this Mac.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var summary: String {
        let names = servers.filter { allowed.contains($0.id) }.map(\.name).sorted()
        return names.isEmpty ? "None" : names.count <= 2 ? names.joined(separator: ", ") : "\(names.count) servers"
    }
}
#endif
