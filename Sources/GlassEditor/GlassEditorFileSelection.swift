//
//  GlassEditorFileSelection.swift
//  Glass Power Tools — GlassEditor
//
//  Choosing several files in a project's list, and deleting them (the owner, 2026-12-23: "The Editor needs the full
//  Apple UX patterns for file selection (command-click, shift-click to multiselect, etc.). Use case... I want to delete
//  (move to trash?) two files in the project view.").
//
//  The system's list picks: ⌘-click, ⇧-click, ⇧ with the arrows and ⌘A on a Mac, ⌘ and ⇧ with an iPad's keyboard. By
//  touch, Select shows a circle on each row.
//
//  A Mac's files go to the Trash, at once and undoably, as in the Finder. A server, an iPhone, an iPad and a Vision Pro
//  have no Trash the app can use, so there it asks first and says it can't be undone.
//

import Foundation
import GlassEditorCore
import os

/// A question before files are deleted: they can't be brought back, or one open has edits that aren't saved.
public struct GlassEditorFileDeletion: Identifiable, Equatable, Sendable {
    public struct Item: Equatable, Sendable {
        public let path: String
        public let isDirectory: Bool
        public var name: String { (path as NSString).lastPathComponent }
    }

    /// Why there is no bringing them back.
    public enum Reason: Equatable, Sendable {
        /// They go to the Trash.
        case trash
        /// On another machine, by its name.
        case server(String)
        /// On an iPhone, an iPad or a Vision Pro.
        case device
        /// On a Mac's disk that keeps no Trash: some network and memory-card volumes.
        case diskWithoutTrash
    }

    public let id = UUID()
    public let items: [Item]
    public let reason: Reason
    /// Open files among them with edits that aren't saved, by name.
    public let unsaved: [String]

    public var isPermanent: Bool { reason != .trash }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.items == rhs.items && lhs.reason == rhs.reason && lhs.unsaved == rhs.unsaved
    }

    /// "README.md", or "3 Items".
    private var what: String { items.count == 1 ? items[0].name : "\(items.count) Items" }

    public var title: String { isPermanent ? "Delete \(what)?" : "Move \(what) to the Trash?" }
    public var button: String { isPermanent ? "Delete" : "Move to Trash" }

    public var message: String {
        var said: [String] = []
        if !unsaved.isEmpty {
            said.append("\(ListFormatter.localizedString(byJoining: unsaved)) \(unsaved.count == 1 ? "has" : "have") unsaved changes, which will be lost.")
        }
        let folders = items.filter(\.isDirectory).count
        if folders > 0, isPermanent {
            said.append(items.count == 1 ? "Everything in the folder is deleted too."
                        : "Everything in the folder\(folders == 1 ? " is" : "s is") deleted too.")
        }
        switch reason {
        case .trash: break
        case .server(let machine): said.append("Files on \(machine) don't go to a Trash. This can't be undone.")
        case .device: said.append("This can't be undone.")
        case .diskWithoutTrash: said.append("The disk \(items.count == 1 ? "it's" : "they're") on has no Trash. This can't be undone.")
        }
        return said.joined(separator: " ")
    }
}

public extension GlassEditorWorkspace {
    private static let filesLog = Logger(subsystem: "sh.glas", category: "editor-files")

    // MARK: What the list shows

    /// Whether the list shows `node` in its folder: its name matches the Filter field, and git says it changed while only
    /// changed files show.
    func listShows(_ node: GlassEditorProjectNode, filter: String, changedOnly: Bool) -> Bool {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.isEmpty || node.name.localizedCaseInsensitiveContains(query) else { return false }
        guard changedOnly else { return true }
        return node.isDirectory ? folderHasGitChanges(node.path) : gitChange(at: node.path) != nil
    }

    /// The rows in view, top to bottom. While only changed files show, every folder is open but those in `closed`.
    func listedNodes(filter: String, changedOnly: Bool, closed: Set<String>) -> [GlassEditorProjectNode] {
        var rows: [GlassEditorProjectNode] = []
        func walk(_ nodes: [GlassEditorProjectNode]) {
            for node in nodes where listShows(node, filter: filter, changedOnly: changedOnly) {
                rows.append(node)
                guard node.isDirectory, changedOnly ? !closed.contains(node.path) : isExpanded(node.id) else { continue }
                walk(node.children ?? [])
            }
        }
        for project in projects { walk(projectRoots[project.id]?.children ?? []) }
        return rows
    }

    // MARK: Selecting

    /// The files and folders selected, in the list's order; a folder's own contents aren't listed again beside it.
    var selectedNodes: [GlassEditorProjectNode] { nodes(sidebarSelections) }

    private func nodes(_ chosen: Set<GlassEditorSidebarSelection>) -> [GlassEditorProjectNode] {
        var found: [GlassEditorProjectNode] = []
        func walk(_ nodes: [GlassEditorProjectNode]) {
            for node in nodes {
                if chosen.contains(.node(node.id)) { found.append(node) } else { walk(node.children ?? []) }
            }
        }
        for project in projects { walk(projectRoots[project.id]?.children ?? []) }
        return found
    }

    /// What a row's menu acts on, as in the Finder: the whole selection when the row is in it, else the row alone.
    func targets(of node: GlassEditorProjectNode) -> [GlassEditorProjectNode] {
        guard sidebarSelections.contains(.node(node.id)) else { return [node] }
        let selected = selectedNodes
        // Inside a selected folder, the row goes with it.
        return selected.isEmpty ? [node] : selected
    }

    /// Takes rows no longer in view out of the selection, so nothing unseen is ever deleted.
    func keepSelected(_ rows: [GlassEditorProjectNode]) {
        let shown = Set(rows.map(\.id))
        let kept = sidebarSelections.filter { if case .node(let id) = $0 { shown.contains(id) } else { true } }
        if kept != sidebarSelections { sidebarSelections = kept }
    }

    /// The list follows the file in front when one other file is selected, as Xcode's does. Otherwise choosing that file
    /// again, to come back to it from another tab, would change nothing and so do nothing. A folder, or several rows,
    /// stay as chosen.
    ///
    /// Not while files are being deleted: closing their tabs brings another file to the front, and with that one selected
    /// a second ⌘⌫ would delete a file nobody chose.
    func selectFileInFront() {
        guard deleting.isEmpty, case .node(let id) = sidebarSelection, let chosen = node(id), !chosen.isDirectory,
              chosen.path != selectedDocument?.path else { return }
        guard let path = selectedDocument?.path, selectedDocument?.machine == machineName(owning: chosen.path),
              let node = loadedNode(at: path) else {
            sidebarSelections = []
            return
        }
        sidebarSelections = [.node(node.id)]
    }

    /// The node at `path`, if its folder is open in the list.
    private func loadedNode(at path: String) -> GlassEditorProjectNode? {
        func search(_ node: GlassEditorProjectNode) -> GlassEditorProjectNode? {
            for child in node.children ?? [] {
                if child.path == path { return child }
                if child.isDirectory, isExpanded(child.id), path.hasPrefix(child.path + "/") { return search(child) }
            }
            return nil
        }
        return projects.lazy.compactMap { self.projectRoots[$0.id] }.compactMap(search).first
    }

    // MARK: Deleting

    /// What the menu's item says for `nodes`: "Move to Trash", "Move 2 Items to Trash", or, where there is no Trash,
    /// "Delete…", "Delete 2 Items…".
    func deleteLabel(for nodes: [GlassEditorProjectNode]) -> String {
        let trash = nodes.allSatisfy { access(for: $0).hasTrash }
        if nodes.count < 2 { return trash ? "Move to Trash" : "Delete…" }
        return trash ? "Move \(nodes.count) Items to Trash" : "Delete \(nodes.count) Items…"
    }

    /// Deletes `nodes`: to the Trash at once where there is one, unless an open file among them has unsaved edits; asks
    /// first otherwise (`pendingDeletion`). Never a project's own folder.
    func requestDeletion(of nodes: [GlassEditorProjectNode]) async {
        let roots = Set(projects.map(\.path))
        let items = nodes.filter { !roots.contains($0.path) }.map { GlassEditorFileDeletion.Item(path: $0.path, isDirectory: $0.isDirectory) }
        guard !items.isEmpty else { return }
        let reason: GlassEditorFileDeletion.Reason
        if let kept = items.first(where: { !access(forPath: $0.path).hasTrash }) {
            reason = machineName(owning: kept.path).map { .server($0) } ?? .device
        } else {
            reason = .trash
        }
        await request(items, reason: reason)
    }

    private func request(_ items: [GlassEditorFileDeletion.Item], reason: GlassEditorFileDeletion.Reason) async {
        let unsaved = items.flatMap { openDocuments(in: $0.path) }.filter(\.isDirty).map(\.displayName)
        let deletion = GlassEditorFileDeletion(items: items, reason: reason, unsaved: unsaved)
        if deletion.isPermanent || !unsaved.isEmpty {
            pendingDeletion = deletion
        } else {
            await delete(deletion)
        }
    }

    /// The question answered yes, or not needing one.
    func delete(_ deletion: GlassEditorFileDeletion) async {
        pendingDeletion = nil
        var trashed: [(from: String, to: URL)] = []
        var withoutTrash: [GlassEditorFileDeletion.Item] = []
        var failures: [String] = []
        for item in deletion.items where !deleting.contains(item.path) {
            deleting.insert(item.path)
            defer { deleting.remove(item.path) }
            do {
                let access = access(forPath: item.path)
                if deletion.isPermanent {
                    try await access.delete(item.path)
                } else if let place = try await access.moveToTrash(item.path) {
                    trashed.append((item.path, place))
                }
                gone(item.path)
            } catch let error as CocoaError where error.code == .featureUnsupported && !deletion.isPermanent {
                withoutTrash.append(item)
            } catch {
                Self.filesLog.error("A file wasn't deleted: \(String(describing: error), privacy: .private)")
                failures.append("\(item.name) wasn't \(deletion.isPermanent ? "deleted" : "moved to the Trash"). \(error.localizedDescription)")
            }
        }
        for path in Set(deletion.items.map(\.path)) { refreshRepository(owning: path) }
        filesDeleted += 1
        if !trashed.isEmpty { offerUndo(of: trashed) }
        if !failures.isEmpty { message = failures.joined(separator: "\n") }
        if !withoutTrash.isEmpty { await request(withoutTrash, reason: .diskWithoutTrash) }
    }

    /// Open files at `path`, or in it when it is a folder, on the machine it is on.
    private func openDocuments(in path: String) -> [GlassEditorDocument] {
        let machine = machineName(owning: path)
        return documents.filter { document in
            guard let open = document.path, document.machine == machine else { return false }
            return open == path || open.hasPrefix(path + "/")
        }
    }

    /// A deleted file leaves the window: its tab, its row and the selection.
    private func gone(_ path: String) {
        for document in openDocuments(in: path) { close(document.id, force: true) }
        guard let parent = folderNode(at: (path as NSString).deletingLastPathComponent),
              let node = parent.children?.first(where: { $0.path == path }) else { return }
        forget(node)
        parent.removeChild(node.id)
    }

    // MARK: Undo

    private func offerUndo(of trashed: [(from: String, to: URL)]) {
        guard let undo = filesUndoManager else { return }
        undo.registerUndo(withTarget: self) { workspace in
            MainActor.assumeIsolated {
                // Redo, registered while undoing, as the undo manager asks.
                workspace.filesUndoManager?.registerUndo(withTarget: workspace) { workspace in
                    MainActor.assumeIsolated {
                        let items = trashed.map { item in
                            var isFolder: ObjCBool = false
                            _ = FileManager.default.fileExists(atPath: item.from, isDirectory: &isFolder)
                            return GlassEditorFileDeletion.Item(path: item.from, isDirectory: isFolder.boolValue)
                        }
                        Task { await workspace.request(items, reason: .trash) }
                    }
                }
                workspace.filesUndoManager?.setActionName("Move to Trash")
                Task { await workspace.putBack(trashed) }
            }
        }
        undo.setActionName("Move to Trash")
    }

    /// Out of the Trash and back where they were, never over something made there since.
    func putBack(_ trashed: [(from: String, to: URL)]) async {
        var failures: [String] = []
        for item in trashed {
            let name = (item.from as NSString).lastPathComponent
            // `moveItem` refuses to replace what is there.
            do {
                try await Task.detached { try FileManager.default.moveItem(at: item.to, to: URL(filePath: item.from)) }.value
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                failures.append("\(name) is still in the Trash: there's something else with its name where it was.")
            } catch {
                Self.filesLog.error("A file wasn't put back: \(String(describing: error), privacy: .private)")
                failures.append("\(name) wasn't put back. Look for it in the Trash.")
            }
        }
        for folder in Set(trashed.map { ($0.from as NSString).deletingLastPathComponent }) {
            if let node = folderNode(at: folder) { await node.reload(using: access(for: node)) }
        }
        let back = Set(trashed.map(\.from))
        sidebarSelections = Set(back.compactMap { loadedNode(at: $0) }.map { .node($0.id) })
        for path in back { refreshRepository(owning: path) }
        if !failures.isEmpty { message = failures.joined(separator: "\n") }
    }
}
