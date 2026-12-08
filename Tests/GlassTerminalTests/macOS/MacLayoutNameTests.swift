#if os(macOS)
import Foundation
import Testing
@testable import GlassTerminal

/// The name a Mac window has on the other devices (2026-12-02). It was the Mac's own title, the selected tab's, and the
/// iPhone's Active renamed "Local Projects" to "brew-browser" when a tab closed on the Mac. The owner: "It should be the
/// name of the window I gave it or the first tab, not the last."
extension LocalTmuxServerSuites {
@MainActor
@Suite("A Mac window's name on the other devices")
struct MacLayoutNameTests {
    private let home = "/home/alpha"

    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "MacLayoutNameTests.\(UUID())"
        let defaults = try #require(UserDefaults.forTest(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    /// A local tab named `label`, opened as part of the Workgroup `group` when there is one. Nothing starts.
    private func tab(_ label: String, group: String? = nil) -> MacWorkspaceTabRequest {
        MacWorkspaceTabRequest(startsEmpty: false, initialPaneIntent: .local, workgroupID: group.map { _ in UUID() },
                               workgroupName: group, tabLabel: label)
    }

    @Test("the name it was given, else its first tab's: never the selected tab's")
    func givenElseFirst() throws {
        try withDefaults { defaults in
            let plain = MacWorkspaceWindowController(
                request: MacWorkspaceLaunchRequest(tabs: [tab("Glass Power Tools"), tab("brew-browser")]), defaults: defaults)
            plain.select(plain.tabs[1].workspaceID)
            #expect(MacTerminalExposeModel.groups(windows: [plain], servers: [], home: home).first?.title == "brew-browser",
                    "the Mac's own title follows the selected tab")
            #expect(plain.layoutName(servers: [], home: home) == "Glass Power Tools", "the other devices see the first tab's")

            // Opened as a Workgroup, then a tab added outside it and selected: the Workgroup's name stays.
            let grouped = MacWorkspaceWindowController(
                request: MacWorkspaceLaunchRequest(tabs: [tab("Glass Power Tools"), tab("π - misc", group: "Local Projects"),
                                                          tab("brew-browser")]), defaults: defaults)
            grouped.select(grouped.tabs[2].workspaceID)
            #expect(MacTerminalExposeModel.groups(windows: [grouped], servers: [], home: home).first?.title == "brew-browser")
            #expect(grouped.layoutName(servers: [], home: home) == "Local Projects", "the name given it, wherever its tab is")
            grouped.select(grouped.tabs[0].workspaceID)
            #expect(grouped.layoutName(servers: [], home: home) == "Local Projects", "whichever tab is selected")
        }
    }
}
}
#endif
