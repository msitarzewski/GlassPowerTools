#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import GlassTerminal

/// A tab clicked in a terminal window's sidebar gives the keyboard to its terminal (the owner, 2026-12-03: the list kept
/// it, and the down arrow meant for Claude moved to the next tab). `MacSidebarClickFocus`: which clicks, when the
/// terminal is asked, when the asking stops, and who has the keyboard. The windows here are never shown.
@MainActor
@Suite("A tab clicked in the sidebar gives the keyboard to its terminal")
struct MacSidebarClickFocusTests {
    @Test("A plain click asks, whatever keys that pick nothing are held")
    func aPlainClickAsks() {
        #expect(MacSidebarClickFocus.starts(clickCount: 1, modifiers: []))
        #expect(MacSidebarClickFocus.starts(clickCount: 1, modifiers: [.capsLock, .function]))
    }

    @Test("A double-click renames the tab, and leaves the keyboard to its name")
    func aDoubleClickDoesNotAsk() {
        #expect(!MacSidebarClickFocus.starts(clickCount: 2, modifiers: []))
    }

    @Test("⌘- and ⇧-clicks pick several tabs and ⌃-click opens the menu: the keyboard stays with the list")
    func aSelectingClickDoesNotAsk() {
        #expect(!MacSidebarClickFocus.starts(clickCount: 1, modifiers: .command))
        #expect(!MacSidebarClickFocus.starts(clickCount: 1, modifiers: .shift))
        #expect(!MacSidebarClickFocus.starts(clickCount: 1, modifiers: .control))
    }

    @Test("While the button is down nothing is asked: the click hasn't picked its tab yet")
    func waitsForTheButton() {
        #expect(MacSidebarClickFocus.step(holder: .sidebar, heldFor: 0.2, releasedFor: nil) == .wait)
        #expect(MacSidebarClickFocus.step(holder: .nobody, heldFor: 3, releasedFor: nil) == .wait)
        #expect(MacSidebarClickFocus.step(holder: .elsewhere, heldFor: 0.2, releasedFor: nil) == .wait)
    }

    @Test("Once it's up, the terminal is asked while the list or nobody has the keyboard")
    func asksOnceUp() {
        #expect(MacSidebarClickFocus.step(holder: .sidebar, heldFor: 0.1, releasedFor: 0) == .take)
        #expect(MacSidebarClickFocus.step(holder: .nobody, heldFor: 0.1, releasedFor: 0) == .take)
    }

    @Test("It keeps asking past the terminal's own three tries, for a terminal put in its window late")
    func keepsAskingForALateTerminal() {
        #expect(MacSidebarClickFocus.step(holder: .sidebar, heldFor: 0.5, releasedFor: 0.4) == .take)
        #expect(MacSidebarClickFocus.step(holder: .sidebar, heldFor: 1.5, releasedFor: 1.4) == .take)
    }

    @Test("Then it stops, so nothing typed later moves")
    func stopsAfterAMoment() {
        #expect(MacSidebarClickFocus.step(holder: .sidebar, heldFor: 1.7, releasedFor: 1.6) == .stop)
        #expect(MacSidebarClickFocus.step(holder: .elsewhere, heldFor: 1.7, releasedFor: 1.6) == .stop)
    }

    @Test("A tab's name field being typed in keeps the keyboard")
    func leavesTheNameField() {
        #expect(MacSidebarClickFocus.step(holder: .textInSidebar, heldFor: 0.3, releasedFor: 0.1) == .stop)
        #expect(MacSidebarClickFocus.step(holder: .textInSidebar, heldFor: 0.1, releasedFor: nil) == .stop)
    }

    @Test("Nothing is taken from whatever else has the keyboard: the terminal itself, a sheet, a field")
    func takesNothingFromElsewhere() {
        #expect(MacSidebarClickFocus.step(holder: .elsewhere, heldFor: 0.3, releasedFor: 0.1) == .wait)
        #expect(MacSidebarClickFocus.step(holder: .elsewhere, heldFor: 0.1, releasedFor: nil) == .wait)
    }

    /// The tab already shown, in the macOS VM (2026-12-03): its terminal had the keyboard as the asking began, and the
    /// list took it after, when it got the click; the row turned blue and the down arrow picked the next tab.
    @Test("The list taking the keyboard after the terminal had it is still asked back")
    func theListTakingItLateIsAskedBack() {
        #expect(MacSidebarClickFocus.step(holder: .elsewhere, heldFor: 0.05, releasedFor: 0) != .stop)
        #expect(MacSidebarClickFocus.step(holder: .sidebar, heldFor: 0.1, releasedFor: 0.05) == .take)
    }

    @Test("A press held long, as a tab is dragged, stops the asking")
    func aLongHoldStops() {
        #expect(MacSidebarClickFocus.step(holder: .sidebar, heldFor: 11, releasedFor: nil) == .stop)
    }

    // MARK: Who has the keyboard

    /// A window 600 × 400 whose left 200 points are the sidebar: a list of 200 rows in a scroll view, scrolled to the
    /// top, a text view in the sidebar as a tab's name field, and a view on the right as the terminal.
    final class Fixture {
        let window: NSWindow
        let list: List
        let name: NSTextField
        let terminal: Terminal
        let sidebar = NSRect(x: 0, y: 0, width: 200, height: 400)

        final class Terminal: NSView {
            override var acceptsFirstResponder: Bool { true }
        }

        /// A list's document view: flipped, taking the keyboard, as tall as 200 rows.
        final class List: NSView {
            override var acceptsFirstResponder: Bool { true }
            override var isFlipped: Bool { true }
        }

        @MainActor
        init() {
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled],
                              backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let content = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
            window.contentView = content

            let scroll = NSScrollView(frame: NSRect(x: 0, y: 40, width: 200, height: 360))
            list = List(frame: NSRect(x: 0, y: 0, width: 200, height: 4000))
            scroll.documentView = list
            content.addSubview(scroll)
            scroll.contentView.scroll(to: .zero)

            // A field, as SwiftUI's TextField is: typed in, the window's field editor has the keyboard, laid over it.
            name = NSTextField(frame: NSRect(x: 10, y: 5, width: 180, height: 24))
            content.addSubview(name)

            terminal = Terminal(frame: NSRect(x: 200, y: 0, width: 400, height: 400))
            content.addSubview(terminal)
        }
    }

    @Test("Nobody, when the window itself has it")
    func nobody() {
        let fixture = Fixture()
        fixture.window.makeFirstResponder(nil)
        #expect(MacSidebarClickFocus.holder(in: fixture.window, sidebar: fixture.sidebar) == .nobody)
    }

    @Test("The list, by the part of it shown, though the whole of a long one reaches past the sidebar")
    func theList() {
        let fixture = Fixture()
        #expect(fixture.window.makeFirstResponder(fixture.list))
        #expect(!fixture.sidebar.contains(NSPoint(x: fixture.list.convert(fixture.list.bounds, to: nil).midX,
                                                  y: fixture.list.convert(fixture.list.bounds, to: nil).midY)))
        #expect(MacSidebarClickFocus.holder(in: fixture.window, sidebar: fixture.sidebar) == .sidebar)
    }

    @Test("A tab's name field, as text in the sidebar")
    func theNameField() {
        let fixture = Fixture()
        #expect(fixture.window.makeFirstResponder(fixture.name))
        #expect(fixture.window.firstResponder is NSText)
        #expect(MacSidebarClickFocus.holder(in: fixture.window, sidebar: fixture.sidebar) == .textInSidebar)
    }

    @Test("The terminal, outside the sidebar")
    func theTerminal() {
        let fixture = Fixture()
        #expect(fixture.window.makeFirstResponder(fixture.terminal))
        #expect(MacSidebarClickFocus.holder(in: fixture.window, sidebar: fixture.sidebar) == .elsewhere)
    }
}
#endif
