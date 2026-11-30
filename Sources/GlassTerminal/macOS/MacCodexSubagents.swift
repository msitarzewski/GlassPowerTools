//
//  MacCodexSubagents.swift
//  Glass Power Tools — GlassTerminal (macOS)
//
//  Codex's sub-agents at work, counted for each local tab running Codex (`CodexSubagents`) and told to its terminal's
//  status, which shows them on the tab's mark as Claude Code's background agents are (the owner, 2026-11-28: "do
//  Codex's background agents too"). Asked every few seconds while a local tab runs Codex; with none, nothing is read.
//  Codex's files are read off the main thread.
//

#if os(macOS)
import Foundation
import GlassTerminalEmulator

@MainActor
final class MacCodexSubagents {
    static let shared = MacCodexSubagents()

    /// How often the files are asked.
    var interval: Duration = .seconds(4)
    /// Every Codex pane's terminal on this Mac and the title Codex set in it. Tests give their own.
    var panes: () -> [(model: SwiftTermHostModel, title: String)] = {
        MacWorkspacePreviewRegistry.shared.allControllers.flatMap { window in window.tabs.flatMap(\.codexPanes) }
    }
    /// The count for a title. Tests give their own; the app reads Codex's files.
    var count: @Sendable (String) -> Int

    private var task: Task<Void, Never>?
    /// The terminals given a count, so one whose Codex left (or whose tab closed) goes back to none.
    private var counted: [ObjectIdentifier: WeakModel] = [:]

    private struct WeakModel {
        weak var model: SwiftTermHostModel?
    }

    init() {
        let memory = CodexSubagents.Memory()
        count = { title in CodexSubagents.working(title: title, memory: memory) }
    }

    static func start() { shared.start() }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                try? await Task.sleep(for: self.interval)
            }
        }
    }

    /// One look: each Codex pane's count, and none for a terminal no longer running Codex.
    func refresh() async {
        let found = panes()
        let titles = found.map(\.title)
        let count = self.count
        let counts: [Int] = titles.isEmpty ? [] : await Task.detached { titles.map(count) }.value
        var seen = Set<ObjectIdentifier>()
        for (pane, number) in zip(found, counts) {
            let key = ObjectIdentifier(pane.model)
            seen.insert(key)
            pane.model.programStatus.setHelpersWorking(number)
            if number > 0 { counted[key] = WeakModel(model: pane.model) } else { counted[key] = nil }
        }
        for (key, entry) in counted where !seen.contains(key) {
            entry.model?.programStatus.setHelpersWorking(0)
            counted[key] = nil
        }
    }
}

extension MacWorkspaceController {
    /// This tab's panes running Codex on this Mac, with the title Codex set: whose sub-agents `MacCodexSubagents`
    /// counts. A Codex over SSH keeps its files on its host, out of reach.
    var codexPanes: [(model: SwiftTermHostModel, title: String)] {
        (state.root?.paneIDs ?? []).compactMap { paneID in
            guard agent(for: paneID) == .codex, let model = localRuntime(for: paneID)?.model,
                  let title = paneContextByPaneID[paneID]?.title, !title.isEmpty else { return nil }
            return (model, title)
        }
    }
}
#endif
