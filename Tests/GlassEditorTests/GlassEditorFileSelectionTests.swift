import Foundation
import Testing
import GlassConnectionKit
import GlassEditorCore
@testable import GlassEditor

/// Several files chosen in a project's list, and deleted (the owner, 2026-12-23: "I want to delete (move to trash?) two
/// files in the project view.").
@MainActor
@Suite("Choosing and deleting files in a project's list")
struct GlassEditorFileSelectionTests {

    /// This Mac's files, with a Trash of its own in the test's folder: never the person's.
    private struct Disk: GlassEditorFileAccess {
        let trash: URL?
        /// A name the disk won't let go of.
        var refuses: String?
        /// What the window does while a file is on its way.
        var meanwhile: (@MainActor () -> Void)?
        private let local = GlassEditorLocalFileAccess()

        init(trash: URL?, refuses: String? = nil, meanwhile: (@MainActor () -> Void)? = nil) {
            self.trash = trash
            self.refuses = refuses
            self.meanwhile = meanwhile
        }

        var hasTrash: Bool { true }
        func moveToTrash(_ path: String) async throws -> URL? {
            let name = (path as NSString).lastPathComponent
            await meanwhile?()
            guard name != refuses else { throw CocoaError(.fileWriteNoPermission) }
            guard let trash else { throw CocoaError(.featureUnsupported) }
            let place = trash.appending(path: UUID().uuidString + "-" + name)
            try FileManager.default.moveItem(at: URL(filePath: path), to: place)
            return place
        }
        func delete(_ path: String) async throws { try await local.delete(path) }
        func contents(ofDirectory path: String) async throws -> [GlassEditorProjectNode] { try await local.contents(ofDirectory: path) }
        func read(_ path: String) async throws -> Data { try await local.read(path) }
        func write(_ data: Data, to path: String, expecting: RemoteStat?) async throws -> RemoteStat? {
            try await local.write(data, to: path, expecting: expecting)
        }
        func stat(_ path: String) async throws -> RemoteStat? { try await local.stat(path) }
    }

    @MainActor private final class Place {
        let base: URL
        let root: String
        let trash: URL
        let workspace: GlassEditorWorkspace
        let undo = UndoManager()

        /// a.txt, b.txt, c.txt, and Sources with one.swift, two.swift and Deep/three.swift; Sources and Deep open.
        init(access: ((URL) -> any GlassEditorFileAccess)? = nil, reach: GlassEditorProjectReach = .thisMachine) async throws {
            base = FileManager.default.temporaryDirectory.appending(path: "files-\(UUID().uuidString)")
            let folder = base.appending(path: "project")
            trash = base.appending(path: "trash")
            root = GlassEditorProject.normalized(folder.path(percentEncoded: false))
            try FileManager.default.createDirectory(at: folder.appending(path: "Sources/Deep"), withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            for name in ["a.txt", "b.txt", "c.txt", "Sources/one.swift", "Sources/two.swift", "Sources/Deep/three.swift"] {
                try Data(name.utf8).write(to: folder.appending(path: name))
            }
            workspace = GlassEditorWorkspace(defaults: UserDefaults.forTest(suiteName: "editor.files.\(UUID().uuidString)")!)
            workspace.openProject(GlassEditorProject(hostID: reach == .thisMachine ? nil : HostID(), path: root),
                                  access: access?(trash) ?? Disk(trash: trash), reach: reach)
            undo.groupsByEvent = false
            for path in ["", "Sources", "Sources/Deep"] {
                let node = try #require(workspace.folderNode(at: path.isEmpty ? root : root + "/" + path))
                await node.reload(using: workspace.access(for: node))
                if !path.isEmpty { workspace.setExpanded(true, for: node.id) }
            }
        }
        deinit { try? FileManager.default.removeItem(at: base) }

        func node(_ path: String) throws -> GlassEditorProjectNode {
            let full = root + "/" + path
            let folder = try #require(workspace.folderNode(at: (full as NSString).deletingLastPathComponent))
            return try #require(folder.children?.first { $0.path == full }, "\(path) is not in the list")
        }
        func select(_ paths: String...) throws {
            workspace.sidebarSelections = Set(try paths.map { .node(try node($0).id) })
        }
        var rows: [String] {
            workspace.listedNodes(filter: "", changedOnly: false, closed: []).map { String($0.path.dropFirst(root.count + 1)) }
        }
        var selected: [String] { workspace.selectedNodes.map { String($0.path.dropFirst(root.count + 1)) } }
        func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root + "/" + path) }
        func wait(_ what: () -> Bool) async { for _ in 0..<200 where !what() { try? await Task.sleep(for: .milliseconds(10)) } }
    }

    // MARK: Choosing

    @Test("The rows in view are listed top to bottom, open folders' among them")
    func rowsInOrder() async throws {
        let place = try await Place()
        #expect(place.rows == ["Sources", "Sources/Deep", "Sources/Deep/three.swift", "Sources/one.swift", "Sources/two.swift",
                               "a.txt", "b.txt", "c.txt"])
    }

    @Test("A row's menu acts on the selection it is in, and on itself alone when it isn't")
    func menusActAsTheFinders() async throws {
        let place = try await Place()
        try place.select("a.txt", "b.txt")
        #expect(place.workspace.targets(of: try place.node("a.txt")).map(\.name) == ["a.txt", "b.txt"])
        #expect(place.workspace.targets(of: try place.node("c.txt")).map(\.name) == ["c.txt"])
        #expect(place.workspace.deleteLabel(for: place.workspace.selectedNodes) == "Move 2 Items to Trash")
        #expect(place.workspace.deleteLabel(for: [try place.node("c.txt")]) == "Move to Trash")
    }

    @Test("What closing a folder or filtering hides leaves the selection, so nothing unseen is deleted")
    func hiddenRowsAreNotSelected() async throws {
        let place = try await Place(), workspace = place.workspace
        try place.select("a.txt", "Sources/Deep/three.swift")
        workspace.setExpanded(false, for: try place.node("Sources").id)
        #expect(place.selected == ["a.txt"])
        try place.select("a.txt", "b.txt")
        workspace.keepSelected(workspace.listedNodes(filter: "b.", changedOnly: false, closed: []))
        #expect(place.selected == ["b.txt"])
    }

    @Test("The list follows the file in front, but a folder or several rows stay as chosen")
    func theListFollowsTheFileInFront() async throws {
        let place = try await Place(), workspace = place.workspace
        try place.select("a.txt")
        await workspace.open(path: place.root + "/b.txt")
        workspace.selectFileInFront()
        #expect(place.selected == ["b.txt"])
        workspace.newDocument()
        workspace.selectFileInFront()
        #expect(place.selected.isEmpty, "a tab that is no file of the project")
        try place.select("Sources")
        workspace.selectFileInFront()
        #expect(place.selected == ["Sources"])
        try place.select("a.txt", "c.txt")
        workspace.selectFileInFront()
        #expect(place.selected == ["a.txt", "c.txt"])
    }

    // MARK: The Trash

    @Test("Two files go to the Trash at once, their tabs close, the rest of the list stays as it was, and undo brings them back")
    func twoFilesGoToTheTrashAndBack() async throws {
        let place = try await Place(), workspace = place.workspace
        workspace.filesUndoManager = place.undo
        await workspace.open(path: place.root + "/a.txt")
        await workspace.open(path: place.root + "/c.txt")
        try place.select("a.txt", "Sources/one.swift")
        place.undo.beginUndoGrouping()
        await workspace.requestDeletion(of: workspace.selectedNodes)
        place.undo.endUndoGrouping()
        #expect(workspace.pendingDeletion == nil, "the Trash needs no question")
        #expect(!place.exists("a.txt") && !place.exists("Sources/one.swift") && place.exists("b.txt"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: place.trash.path).count == 2)
        #expect(workspace.documents.map(\.displayName) == ["c.txt"])
        #expect(place.rows == ["Sources", "Sources/Deep", "Sources/Deep/three.swift", "Sources/two.swift", "b.txt", "c.txt"])
        #expect(place.selected.isEmpty)

        #expect(place.undo.undoActionName == "Move to Trash")
        place.undo.undo()
        await place.wait { place.selected.count == 2 }
        #expect(place.exists("a.txt") && place.exists("Sources/one.swift"))
        #expect(place.selected == ["Sources/one.swift", "a.txt"])
        #expect(place.rows.contains("Sources/Deep/three.swift"), "open folders stay open")
        #expect(place.undo.canRedo)
    }

    /// Seen in the macOS VM, 2026-12-23: the next file in front was selected, so a second ⌘⌫ would have taken it too.
    @Test("Deleting open files selects no other file")
    func nothingElseIsSelectedAfterwards() async throws {
        final class Window { weak var workspace: GlassEditorWorkspace? }
        let window = Window()
        let place = try await Place(access: { Disk(trash: $0, meanwhile: { window.workspace?.selectFileInFront() }) })
        let workspace = place.workspace
        window.workspace = workspace
        // Closing a.txt, in front, brings c.txt beside it there while b.txt is still selected.
        for name in ["b.txt", "c.txt", "a.txt"] { await workspace.open(path: place.root + "/" + name) }
        try place.select("a.txt", "b.txt")
        await workspace.requestDeletion(of: workspace.selectedNodes)
        #expect(workspace.selectedDocument?.displayName == "c.txt" && place.selected.isEmpty)
    }

    @Test("Undo never replaces a file made there since")
    func undoReplacesNothing() async throws {
        let place = try await Place(), workspace = place.workspace
        let path = place.root + "/a.txt", inTrash = place.trash.appending(path: "a.txt")
        try FileManager.default.moveItem(atPath: path, toPath: inTrash.path)
        try Data("newer".utf8).write(to: URL(filePath: path))
        await workspace.putBack([(from: path, to: inTrash)])
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "newer")
        #expect(FileManager.default.fileExists(atPath: inTrash.path))
        #expect(workspace.message?.contains("still in the Trash") == true)
    }

    @Test("Unsaved edits are asked about before the Trash, and nothing goes until the answer")
    func unsavedEditsAreAskedAbout() async throws {
        let place = try await Place(), workspace = place.workspace
        let document = try #require(await workspace.open(path: place.root + "/a.txt"))
        try document.model.replaceAllContent(with: "more\n")
        try #require(document.isDirty)
        try place.select("a.txt", "b.txt")
        await workspace.requestDeletion(of: workspace.selectedNodes)
        let asked = try #require(workspace.pendingDeletion)
        #expect(asked.title == "Move 2 Items to the Trash?" && asked.button == "Move to Trash")
        #expect(asked.message == "a.txt has unsaved changes, which will be lost.")
        #expect(place.exists("a.txt") && place.exists("b.txt"))
        await workspace.delete(asked)
        #expect(!place.exists("a.txt") && !place.exists("b.txt") && workspace.documents.isEmpty)
    }

    @Test("A folder takes what is in it once, and its open files' tabs")
    func aFolderTakesWhatIsInIt() async throws {
        let place = try await Place(), workspace = place.workspace
        await workspace.open(path: place.root + "/Sources/Deep/three.swift")
        try place.select("Sources", "Sources/one.swift")
        #expect(place.selected == ["Sources"], "not its file again beside it")
        await workspace.requestDeletion(of: workspace.selectedNodes)
        #expect(!place.exists("Sources") && workspace.documents.isEmpty && workspace.message == nil)
        #expect(place.rows == ["a.txt", "b.txt", "c.txt"])
    }

    @Test("One that can't be moved is named and stays; the others go")
    func aFailureIsSaidAndTheRestGo() async throws {
        let place = try await Place(access: { Disk(trash: $0, refuses: "a.txt") }), workspace = place.workspace
        try place.select("a.txt", "b.txt")
        await workspace.requestDeletion(of: workspace.selectedNodes)
        #expect(place.exists("a.txt") && !place.exists("b.txt"))
        #expect(workspace.message?.hasPrefix("a.txt wasn't moved to the Trash.") == true)
        #expect(place.rows.contains("a.txt") && !place.rows.contains("b.txt"))
    }

    @Test("A disk with no Trash asks before deleting for good")
    func aDiskWithoutTrashAsks() async throws {
        let place = try await Place(access: { _ in Disk(trash: nil) }), workspace = place.workspace
        try place.select("a.txt")
        await workspace.requestDeletion(of: workspace.selectedNodes)
        let asked = try #require(workspace.pendingDeletion)
        #expect(asked.reason == .diskWithoutTrash && asked.title == "Delete a.txt?" && place.exists("a.txt"))
        await workspace.delete(asked)
        #expect(!place.exists("a.txt"))
    }

    // MARK: Where there is no Trash

    @Test("On a server it asks first, says it can't be undone, and deletes there")
    func aServerAsksFirst() async throws {
        let place = try await Place(access: { _ in
            let local = GlassEditorLocalFileAccess()
            return GlassEditorRemoteFileAccess(
                listing: { folder in
                    try await local.contents(ofDirectory: folder).map { GlassEditorDirectoryEntry(name: $0.name, isDirectory: $0.isDirectory) }
                },
                read: { try await local.read($0) }, write: { try await local.write($0, to: $1, expecting: $2) },
                stat: { try await local.stat($0) }, delete: { try await local.delete($0) })
        }, reach: .overSSH(host: "alpha")), workspace = place.workspace
        try place.select("Sources", "b.txt")
        #expect(workspace.deleteLabel(for: workspace.selectedNodes) == "Delete 2 Items…")
        await workspace.requestDeletion(of: workspace.selectedNodes)
        let asked = try #require(workspace.pendingDeletion)
        #expect(asked.title == "Delete 2 Items?")
        #expect(asked.message == "Everything in the folder is deleted too. Files on alpha don't go to a Trash. This can't be undone.")
        #expect(place.exists("Sources") && place.exists("b.txt"))
        await workspace.delete(asked)
        #expect(!place.exists("Sources") && !place.exists("b.txt") && place.exists("a.txt"))
        #expect(place.rows == ["a.txt", "c.txt"])
    }

    @Test("A project's own folder is never deleted")
    func neverTheProjectItself() async throws {
        let place = try await Place()
        await place.workspace.requestDeletion(of: [try #require(place.workspace.folderNode(at: place.root))])
        #expect(place.exists("a.txt") && place.workspace.pendingDeletion == nil)
    }
}
