import Foundation
import GlassSSHTransport
import Testing
@testable import GlassTerminal

/// Files deleted from a project on another machine (2026-12-23): `GlassTerminalDirectoryLister.remove`.
@Suite("Deleting a project's files over SFTP")
struct GlassTerminalRemoteDeleteTests {
    @Test("A folder goes with everything in it, accents written either way included; a link goes, not what it points to")
    func aFolderGoesWithItsContents() async throws {
        let server = TreeServer([
            "/srv/app": .folder, "/srv/app/old": .folder, "/srv/app/old/deep": .folder,
            "/srv/app/old/a.txt": .file, "/srv/app/old/deep/b.txt": .file, "/srv/app/old/cafe\u{301}.txt": .file,
            "/srv/app/old/trailing ": .file, "/srv/app/old/link": .link(to: "/srv/keep"),
            "/srv/app/new.txt": .file, "/srv/keep": .folder, "/srv/keep/precious.txt": .file,
        ])
        try await GlassTerminalDirectoryLister.remove("/srv/app/old", from: server)
        #expect(await server.paths == ["/srv/app", "/srv/app/new.txt", "/srv/keep", "/srv/keep/precious.txt"])
    }

    @Test("One file goes alone, and a file already gone is no error")
    func oneFile() async throws {
        let server = TreeServer(["/srv": .folder, "/srv/a": .file, "/srv/b": .file])
        try await GlassTerminalDirectoryLister.remove("/srv/a", from: server)
        try await GlassTerminalDirectoryLister.remove("/srv/a", from: server)
        #expect(await server.paths == ["/srv", "/srv/b"])
    }

    @Test("A name a server lists that reaches outside the folder stops it")
    func unsafeNamesStopIt() async throws {
        let server = TreeServer(["/srv": .folder, "/srv/old": .folder, "/srv/keep": .file], extra: ["/srv/old": "../keep"])
        await #expect(throws: SFTPSessionError.self) {
            try await GlassTerminalDirectoryLister.remove("/srv/old", from: server)
        }
        #expect(await server.paths.contains("/srv/keep"))
    }

    @Test("A refusal is thrown, not swallowed")
    func refusalsAreThrown() async throws {
        let server = TreeServer(["/srv": .folder, "/srv/a": .file], refuses: "/srv/a")
        await #expect(throws: SFTPSessionError.refused(.permissionDenied, serverMessage: "Permission denied")) {
            try await GlassTerminalDirectoryLister.remove("/srv/a", from: server)
        }
    }
}

/// A server's folders, files and links, answering as OpenSSH does: a folder that isn't empty won't go.
private actor TreeServer: SFTPSession {
    enum Kind: Equatable { case folder, file, link(to: String) }
    private var tree: [String: Kind]
    private let extra: [String: String]
    private let refuses: String?

    init(_ tree: [String: Kind], extra: [String: String] = [:], refuses: String? = nil) {
        self.tree = tree
        self.extra = extra
        self.refuses = refuses
    }

    var paths: [String] { tree.keys.sorted() }

    private func resolved(_ path: String) -> String {
        if case .link(let target)? = tree[path] { target } else { path }
    }
    private func children(of path: String) -> [String] {
        tree.keys.filter { $0 != path && ($0 as NSString).deletingLastPathComponent == path }.sorted()
    }
    private static func attributes(_ kind: Kind) -> SFTPAttributes {
        switch kind {
        case .folder: SFTPAttributes(permissions: 0o040755)
        case .file: SFTPAttributes(size: 1, permissions: 0o100644)
        case .link: SFTPAttributes(permissions: 0o120777)
        }
    }

    func list(_ path: String) async throws -> [SFTPEntry] {
        let folder = resolved(path)
        var found = children(of: folder).map {
            SFTPEntry(name: String($0.dropFirst(folder.count + 1)), path: $0, attributes: Self.attributes(tree[$0]!))
        }
        if let name = extra[folder] { found.append(SFTPEntry(name: name, path: folder + "/" + name, attributes: Self.attributes(.file))) }
        return found
    }
    func attributes(at path: String, followSymlinks: Bool) async throws -> SFTPAttributes {
        let path = (path as NSString).standardizingPath
        guard let kind = tree[followSymlinks ? resolved(path) : path] else { throw SFTPSessionError.refused(.noSuchFile, serverMessage: "No such file") }
        return Self.attributes(kind)
    }
    func removeFile(_ path: String) async throws {
        let path = (path as NSString).standardizingPath
        guard path != refuses else { throw SFTPSessionError.refused(.permissionDenied, serverMessage: "Permission denied") }
        guard let kind = tree[path] else { throw SFTPSessionError.refused(.noSuchFile, serverMessage: "No such file") }
        guard kind != .folder else { throw SFTPSessionError.refused(.failure, serverMessage: "Failure") }
        tree[path] = nil
    }
    func removeDirectory(_ path: String) async throws {
        guard tree[path] == .folder, children(of: path).isEmpty else { throw SFTPSessionError.refused(.failure, serverMessage: "Failure") }
        tree[path] = nil
    }

    private func unused() -> SFTPSessionError { .refused(.unsupported, serverMessage: "not used here") }
    func realPath(_ path: String) async throws -> String { path }
    func open(_ path: String, mode: SFTPOpenMode, permissions: UInt32?) async throws -> any GlassSSHTransport.SFTPFileHandle { throw unused() }
    func createDirectory(_ path: String) async throws { throw unused() }
    func rename(_ path: String, to newPath: String) async throws { throw unused() }
    func posixRename(_ path: String, to newPath: String) async throws { throw unused() }
    func hardLink(_ path: String, to newPath: String) async throws { throw unused() }
    func setAttributes(_ changes: SFTPAttributeChanges, at path: String) async throws { throw unused() }
    var serverExtensions: SFTPServerExtensions { SFTPServerExtensions([:]) }
    var isActive: Bool { true }
    func close() async throws {}
}
