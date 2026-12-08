import Testing
import SwiftUI
@testable import GlassShell

/// What the library's + offers besides Add Host (2026-12-04): New Document, from the editor, which is not a capability
/// and so registers through the standalone hook, as its settings page, Projects and open windows do.
@Suite("The library's + offers what is registered, once each")
@MainActor
struct GlassLibraryNewItemTests {
    private func item(_ id: String, _ title: String) -> GlassLibraryNewItem {
        GlassLibraryNewItem(id: id, title: title, systemImage: "doc.badge.plus") { _ in }
    }

    @Test func nothingRegisteredIsNothingOffered() {
        // The + is then Add Host itself, not a menu of one (`GlassShellLibraryView.addMenu`).
        #expect(GlassCapabilityRegistry().newItems.isEmpty)
    }

    @Test func itemsComeInTheOrderRegistered() {
        let registry = GlassCapabilityRegistry()
        registry.registerNewItem(item("editor-new-document", "New Document"))
        registry.registerNewItem(item("other", "Other"))
        #expect(registry.newItems.map(\.id) == ["editor-new-document", "other"])
    }

    @Test func registeringAnIdAgainReplacesIt() {
        // The app's composition can run more than once; the menu must not then offer New Document twice.
        let registry = GlassCapabilityRegistry()
        registry.registerNewItem(item("editor-new-document", "New Document"))
        registry.registerNewItem(item("other", "Other"))
        registry.registerNewItem(item("editor-new-document", "New Document Again"))
        #expect(registry.newItems.map(\.id) == ["other", "editor-new-document"])
        #expect(registry.newItems.last?.title == "New Document Again")
    }
}
