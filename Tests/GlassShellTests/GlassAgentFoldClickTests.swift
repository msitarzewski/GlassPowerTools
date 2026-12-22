//
//  GlassAgentFoldClickTests.swift
//  Glass Power Tools — GlassShellTests
//
//  The Mac's click on an agent row's status bar, which collapses the tabs it opened (D126), through AppKit's real event
//  queue in a real list, in a window never put on screen.
//

#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import GlassShell

/// The owner, on 0.4.719's Mac sidebar: "doesn't seem to work?" (D126). A click where a row's status bar is went to
/// nothing: the bar is in the list's margin, outside the row's view. This puts rows like the terminal window's in a real
/// sidebar list, in a window never put on screen, and sends real mouse-downs through AppKit's event queue: where the bar
/// is, under the mark, and on the row's words. Only the first two fold, and AppKit never hands them on to the list.
@MainActor
@Suite("Mac: a click on an agent row's status bar folds, in a real list")
struct GlassAgentFoldClickTests {
    final class Folds { var count = 0 }

    struct Row: View {
        let index: Int
        let folds: Folds
        var body: some View {
            HStack(spacing: 6) {
                Image(systemName: "apple.terminal")
                    .frame(width: 16, height: 16)
                    .glassAgentTreeMark()
                Text("Tab \(index)")
            }
            .padding(.vertical, 4)
            .glassAgentTreeLines(index == 0 ? .trunk : .none, reach: 4)
            .glassAttentionBar(nil)
            .glassAgentFoldTarget(index == 0 ? false : nil, hidden: 0, name: "Tab \(index)") { folds.count += 1 }
        }
    }

    struct Sidebar: View {
        let folds: Folds
        @State private var selection: Set<Int> = []
        var body: some View {
            List(selection: $selection) {
                ForEach(0..<3) { index in Row(index: index, folds: folds).tag(index) }
            }
            .listStyle(.sidebar)
        }
    }

    /// Each view under `view` of `type`, depth first.
    private func views<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { views(type, in: $0) }
    }

    /// A mouse-down at `point` (window space) handed to `watcher` as its monitor hands it: the event if it goes on
    /// to the list, nil if the watcher kept it. (A test process's AppKit runs no local monitors for events it posts and
    /// pumps, as a probe here showed; that AppKit runs them before the window gets a click, the list included, is what
    /// `MacSidebarClickFocus` already relies on, proven in the macOS VM, 2026-12-03.)
    private func click(_ watcher: GlassAgentFoldClicks.Watcher, at point: NSPoint, clickCount: Int = 1,
                       modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent? {
        let window = try #require(watcher.window)
        let event = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: modifiers,
                                                    timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                                    clickCount: clickCount, pressure: 1))
        #expect(event.window === window, "the event is the window's")
        return watcher.handle(event)
    }

    @Test("Left of the mark and under it fold; the words and a ⌘-click go to the list")
    func clicks() throws {
        _ = NSApplication.shared
        let folds = Folds()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 260, height: 300), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Sidebar(folds: folds))
        for _ in 0..<20 {
            window.contentView?.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        let watchers = views(GlassAgentFoldClicks.Watcher.self, in: try #require(window.contentView))
        #expect(watchers.count == 1, "the agent's row, and only it, watches")
        let watcher = try #require(watchers.first)
        let row = watcher.convert(watcher.bounds, to: nil)
        #expect(row.width > 50 && row.height > 10, "laid out: \(row)")
        let area = try #require(watcher.areas.first)
        let under = try #require(watcher.areas.last)

        // Points in the window's own space (y up), from the row's frame there, not through the watcher's space, which
        // would agree with itself however it were turned.
        // The status bar, 6.5 points before the row (its middle), at the row's middle height: outside the row's view,
        // where 0.4.719's whole strip was, the mark being at the row's leading edge.
        let bar = NSPoint(x: row.minX - 6.5, y: row.midY)
        #expect(try click(watcher, at: bar) == nil, "kept from the list")
        #expect(folds.count == 1, "a click on the status bar folds: \(bar) in \(row), area \(area)")
        // Its second click, of a double click: kept, without folding back.
        #expect(try click(watcher, at: bar, clickCount: 2) == nil)
        #expect(folds.count == 1, "a double click folds once")

        // At the sidebar's edge, 22 points before the row, near its top.
        #expect(try click(watcher, at: NSPoint(x: row.minX - 22, y: row.maxY - 3)) == nil)
        #expect(folds.count == 2, "a click at the sidebar's edge folds")

        // Under the mark, at the row's foot, where the count stands.
        let count = NSPoint(x: row.minX + 8, y: row.minY + 1)
        #expect(try click(watcher, at: count) == nil)
        #expect(folds.count == 3, "a click under the mark folds: \(count) in \(row), under \(under)")

        // On the words: the list's, to select.
        #expect(try click(watcher, at: NSPoint(x: row.maxX - 4, y: row.midY)) != nil, "handed on to the list")
        // On the mark itself, 10 points below the row's top, and on the next row's bar, below this row.
        #expect(try click(watcher, at: NSPoint(x: row.minX + 8, y: row.maxY - 10)) != nil)
        #expect(try click(watcher, at: NSPoint(x: row.minX - 6.5, y: row.minY - 8)) != nil)
        // ⌘ on the bar: the list's, to add the row to the selection.
        #expect(try click(watcher, at: bar, modifiers: .command) != nil)
        #expect(folds.count == 3, "none of those fold")
        window.contentView = nil
        window.close()
    }
}
#endif
