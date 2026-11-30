//
//  MacGlassCommandInstall.swift
//  Glass Power Tools — GlassTerminal (macOS)
//
//  `glass` in /usr/local/bin (agent tabs, phase 2: `tasks/2026-11/2026-11-27_agent-tabs.md`). A new tab has the
//  command's folder first on its PATH; a tab that began before agent tabs were on hasn't, and a running program's PATH
//  can't change. What its folders hold can: /usr/local/bin is on every terminal's PATH (macOS's /etc/paths, which a
//  login shell reads), so a link there is found by name in every tab, old or new (the owner's pick, 2026-11-28, after
//  an agent in a tab older than the setting found no glass). As VS Code puts `code` there: a link to the command in
//  this app, made with the person's password when the folder is the system's, as it is on a new Mac. Something else
//  named glass is left alone.
//

#if os(macOS)
import Foundation
import os
import SwiftUI
import GlassTerminalHost

enum MacGlassCommandInstall {
    static let folder = URL(fileURLWithPath: "/usr/local/bin", isDirectory: true)
    static var link: URL { folder.appendingPathComponent(AgentTabs.commandName) }
    private static let logger = Logger(subsystem: "com.glasspowertools", category: "AgentTabs")

    enum State: Equatable {
        case absent
        /// A link to this app's command.
        case installed
        /// A link to the command in another copy of the app, there or gone.
        case elsewhere
        /// Something else named glass.
        case taken
    }

    /// What is at `link`, never following it.
    static func state(link: URL = link, command: URL? = MacAgentTabsServer.helperExecutable) -> State {
        let manager = FileManager.default
        guard let attributes = try? manager.attributesOfItem(atPath: link.path) else { return .absent }
        guard attributes[.type] as? FileAttributeType == .typeSymbolicLink,
              let destination = try? manager.destinationOfSymbolicLink(atPath: link.path) else { return .taken }
        let resolved = URL(fileURLWithPath: destination, relativeTo: link.deletingLastPathComponent()).standardizedFileURL.path
        if let command, resolved == command.standardizedFileURL.path { return .installed }
        return resolved.contains("/Contents/Helpers/\(MacTmuxHostCopy.helperName)/") ? .elsewhere : .taken
    }

    enum Outcome: Equatable {
        case done
        /// The person closed the password dialog.
        case canceled
        /// What went wrong, in words.
        case failed(String)
    }

    /// Runs a shell command as the administrator, asking with `prompt`; answers "done", "canceled" or "failed …".
    typealias Privileged = @Sendable (_ command: String, _ prompt: String) async -> String?

    /// Puts the link in place, replacing one to another copy of the app; never over something else named glass. In a
    /// folder the person can't write (or that isn't there), with their password.
    static func install(command: URL, link: URL = link, privileged: Privileged = runPrivileged) async -> Outcome {
        switch state(link: link, command: command) {
        case .installed: return .done
        case .taken: return .failed(takenWords(link))
        case .absent, .elsewhere: break
        }
        let manager = FileManager.default
        let folder = link.deletingLastPathComponent()
        if manager.isWritableFile(atPath: folder.path) {
            do {
                if state(link: link, command: command) == .elsewhere { try manager.removeItem(at: link) }
                try manager.createSymbolicLink(at: link, withDestinationURL: command)
                return .done
            } catch {
                logger.error("glass: couldn't link \(link.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return .failed(failedWords(installing: true, link))
            }
        }
        let quoted = (folder: MacAgentTabs.shellQuoted(folder.path), link: MacAgentTabs.shellQuoted(link.path),
                      command: MacAgentTabs.shellQuoted(command.path))
        let shell = "/bin/mkdir -p \(quoted.folder) && if [ -e \(quoted.link) ] && [ ! -L \(quoted.link) ]; then exit 3; fi"
            + " && /bin/ln -sfh \(quoted.command) \(quoted.link)"
        return outcome(of: await privileged(shell, "Glass Power Tools wants to put the glass command in \(folder.path), so every terminal tab finds it."),
                       installing: true, link: link)
    }

    /// Takes the link away, when it is the app's (this copy's or another's).
    static func remove(command: URL?, link: URL = link, privileged: Privileged = runPrivileged) async -> Outcome {
        guard [.installed, .elsewhere].contains(state(link: link, command: command)) else { return .done }
        let manager = FileManager.default
        let folder = link.deletingLastPathComponent()
        if manager.isWritableFile(atPath: folder.path) {
            do {
                try manager.removeItem(at: link)
                return .done
            } catch {
                logger.error("glass: couldn't remove \(link.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return .failed(failedWords(installing: false, link))
            }
        }
        let quoted = MacAgentTabs.shellQuoted(link.path)
        return outcome(of: await privileged("if [ -L \(quoted) ]; then /bin/rm \(quoted); fi",
                                            "Glass Power Tools wants to remove the glass command from \(folder.path)."),
                       installing: false, link: link)
    }

    /// Whether changing `link` asks for the person's password.
    static func needsPassword(link: URL = link) -> Bool {
        !FileManager.default.isWritableFile(atPath: link.deletingLastPathComponent().path)
    }

    static func outcome(of answer: String?, installing: Bool, link: URL) -> Outcome {
        let answer = answer?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch answer {
        case "done": return .done
        case "canceled": return .canceled
        default:
            logger.error("glass: \(installing ? "install" : "remove", privacy: .public) as administrator: \(answer.isEmpty ? "osascript didn't run" : answer, privacy: .public)")
            // The shell's own refusal: something not a link appeared there since it was looked at.
            if answer.hasPrefix("failed number 3:") { return .failed(takenWords(link)) }
            return .failed(failedWords(installing: installing, link))
        }
    }

    private static func takenWords(_ link: URL) -> String {
        "Something else named glass is already in \(link.deletingLastPathComponent().path), so it was left alone. Agents can still run glass by its full path."
    }

    private static func failedWords(installing: Bool, _ link: URL) -> String {
        let folder = link.deletingLastPathComponent().path
        return installing
            ? "glass couldn't be put in \(folder). Agents can still run it by its full path."
            : "glass couldn't be removed from \(folder). Delete \(link.path) in Finder or a terminal."
    }

    /// The administrator's shell through `do shell script`, as `osascript` runs it, off the main thread: the password
    /// dialog is the system's, and the app goes on drawing meanwhile. The command and prompt go in as arguments, never
    /// into the script's text. Errors are answered, not raised, so a cancel is told from a failure.
    static let runPrivileged: Privileged = { command, prompt in
        let script = [
            "on run argv",
            "try",
            "do shell script (item 1 of argv) with prompt (item 2 of argv) with administrator privileges",
            "return \"done\"",
            "on error message number code",
            "if code is -128 then return \"canceled\"",
            "return \"failed number \" & code & \": \" & message",
            "end try",
            "end run",
        ]
        let arguments = script.flatMap { ["-e", $0] } + [command, prompt]
        let environment = ProcessInfo.processInfo.environment.map { "\($0.key)=\($0.value)" }
        return await Task.detached {
            GlassSpawn.output(of: "/usr/bin/osascript", arguments, environment: environment)
        }.value
    }
}

/// Settings, under Agents: where `glass` is for a tab that began before agent tabs were on, and the switch that puts it
/// in /usr/local/bin for every tab.
struct MacGlassCommandSettings: View {
    @State private var state = MacGlassCommandInstall.state()
    @State private var needsPassword = MacGlassCommandInstall.needsPassword()
    @State private var working = false
    @State private var problem: String?
    @State private var copied = false

    var body: some View {
        LabeledContent("glass in /usr/local/bin") {
            HStack(spacing: 8) {
                Text(status).foregroundStyle(.secondary)
                switch state {
                case .absent, .elsewhere:
                    Button(state == .absent ? "Install" + ellipsis : "Install Again" + ellipsis) { change(install: true) }
                        .accessibilityIdentifier("settings-glass-command-install")
                case .installed:
                    Button("Remove" + ellipsis) { change(install: false) }
                        .accessibilityIdentifier("settings-glass-command-remove")
                case .taken:
                    EmptyView()
                }
            }
            .disabled(working)
        }
        .onAppear(perform: refresh)
        Text("Tabs opened before agent tabs were turned on don't have glass on their PATH. Installed here, it's on every tab's PATH, old or new\(needsPassword ? " (it asks for your password)" : ""). Or give an agent in such a tab its full path:")
            .font(.caption)
            .foregroundStyle(.secondary)
        HStack(spacing: 6) {
            Text(MacGlassCommandPath.shown).monospaced().font(.caption).textSelection(.enabled)
            Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                MacGlassCommandPath.copy()
                copied = true
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Copy the command's full path")
            .accessibilityLabel(copied ? "Copied" : "Copy the glass Command's Path")
            .accessibilityIdentifier("settings-glass-command-copy")
        }
        if let problem {
            Text(problem).font(.caption).foregroundStyle(.red)
        }
    }

    private var ellipsis: String { needsPassword ? "…" : "" }

    private var status: String {
        switch state {
        case .absent: "Not installed"
        case .installed: "Installed"
        case .elsewhere: "Links to another copy of the app"
        case .taken: "Another program named glass is there"
        }
    }

    private func refresh() {
        state = MacGlassCommandInstall.state()
        needsPassword = MacGlassCommandInstall.needsPassword()
    }

    private func change(install: Bool) {
        working = true
        problem = nil
        Task {
            let outcome: MacGlassCommandInstall.Outcome
            if install {
                if let command = MacAgentTabsServer.helperExecutable {
                    outcome = await MacGlassCommandInstall.install(command: command)
                } else {
                    outcome = .failed("This copy of Glass Power Tools is missing its Terminal Host helper. Install the app again.")
                }
            } else {
                outcome = await MacGlassCommandInstall.remove(command: MacAgentTabsServer.helperExecutable)
            }
            if case .failed(let words) = outcome { problem = words }
            refresh()
            working = false
        }
    }
}

/// The command's full path where it is shown (`~` for the home folder) and copied (whole, quoted for a shell).
enum MacGlassCommandPath {
    static var shown: String { (MacAgentTabsServer.commandPath as NSString).abbreviatingWithTildeInPath }
    static var copied: String { MacAgentTabs.shellQuoted(MacAgentTabsServer.commandPath) }
    static func copy() { TerminalSessionInfo.copy(copied) }
}
#endif
