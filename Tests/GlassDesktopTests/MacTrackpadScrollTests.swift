//
//  MacTrackpadScrollTests.swift
//  Glass Power Tools — GlassDesktopTests
//
//  The owner, 2026-12-06, of a Screen Sharing session with a Mac: "pinch to scroll doesn't work on
//  the mac". That session, opened in the Mac app, recorded no scroll at all, though the transport
//  notes the first five of every session. A trackpad scroll goes to the window's view under the
//  pointer, so this puts the real desktop window's view on screen around a connected session, sends
//  the window a trackpad scroll over the remote picture, and checks it becomes a scroll for the
//  remote computer. macOS only.
//

#if os(macOS)
import AppKit
import SwiftUI
import Testing
import GlassRDPTransport
@testable import GlassDesktop

@Suite("A trackpad scroll in the Mac's desktop window") @MainActor
struct MacTrackpadScrollTests {
    @Test("Two fingers on the trackpad over the remote picture scroll the remote computer")
    func trackpadScrollReachesTheRemoteComputer() async throws {
        _ = NSApplication.shared
        let fixture = ScrollFixture()
        defer { fixture.clean() }
        try await fixture.connect()

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: DesktopSessionView(session: fixture.session, viewport: fixture.session.primaryViewport))
        window.contentView = hosting
        defer { window.close() }
        let surface = try await settledSurface(in: hosting)

        let recorder = ScrollRecorder()
        let input = DesktopInput(dispatch: { await recorder.receive($0) }, onError: { Issue.record("\($0)") })
        surface.input = input

        // AppKit hands a scroll on only in a window that is on screen (an off-screen plain AppKit window
        // dropped it too, 2026-12-06), so the window is shown, briefly.
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(200))
        let middle = surface.convert(NSPoint(x: surface.bounds.midX, y: surface.bounds.midY), to: nil)
        // Where AppKit sends it: the deepest view under the pointer.
        let hit = window.contentView?.superview?.hitTest(middle) ?? window.contentView?.hitTest(middle)
        #expect(hit === surface, "the view under the pointer is \(hit.map { String(describing: type(of: $0)) } ?? "nothing"), not the desktop")

        let event = try trackpadScroll(down: 12, at: middle, in: window)
        #expect(abs(event.locationInWindow.x - middle.x) < 1 && abs(event.locationInWindow.y - middle.y) < 1,
                "the made-up event is not where it was put: \(event.locationInWindow) for \(middle)")
        #expect(event.hasPreciseScrollingDeltas)
        window.sendEvent(event)
        await input.flush()
        let scrolls = await recorder.scrolls
        #expect(scrolls.count == 1, "the scroll never reached the remote computer: \(scrolls)")
        #expect(scrolls.first?.vertical == -120)
        await fixture.session.close().value
    }

    /// The desktop's view, once SwiftUI has put it in the window and given it a size.
    private func settledSurface(in hosting: NSView) async throws -> DesktopMTKView {
        for _ in 0..<100 {
            hosting.layoutSubtreeIfNeeded()
            if let surface = find(DesktopMTKView.self, in: hosting), surface.bounds.width > 100 { return surface }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("the desktop view never appeared")
        throw CancellationError()
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
        if let match = view as? T { return match }
        for child in view.subviews { if let match = find(type, in: child) { return match } }
        return nil
    }

    /// A two-finger trackpad scroll, as a trackpad sends one: in pixels, precise, at a point in the
    /// window. `down` moves the content up, as a scroll toward the end of a document does.
    private func trackpadScroll(down points: Int32, at point: NSPoint, in window: NSWindow) throws -> NSEvent {
        let screenPoint = window.convertPoint(toScreen: point)
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var location = CGPoint(x: screenPoint.x, y: primaryHeight - screenPoint.y)
        // A window never put on screen may sit elsewhere in the window server than its frame says, so
        // the event's own idea of where it is in the window corrects the first guess.
        var event: NSEvent?
        for _ in 0..<3 {
            let cg = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                                          wheel1: -points, wheel2: 0, wheel3: 0))
            cg.location = location
            cg.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(window.windowNumber))
            cg.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(window.windowNumber))
            let made = try #require(NSEvent(cgEvent: cg))
            event = made
            let off = CGPoint(x: made.locationInWindow.x - point.x, y: made.locationInWindow.y - point.y)
            if abs(off.x) < 1 && abs(off.y) < 1 { break }
            location = CGPoint(x: location.x - off.x, y: location.y + off.y)
        }
        return try #require(event)
    }
}

@MainActor
private final class ScrollFixture {
    let directory: URL
    let connection: DesktopConnection
    let session: DesktopSessionModel

    init() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("gpt-desktop-trackpad-scroll-\(UUID())")
        let connection = DesktopConnection(name: "A Mac", host: "mac.invalid", port: 5900, username: "fixture", protocol: .vnc)
        self.directory = directory
        self.connection = connection
        let app = DesktopAppModel(storageDirectory: directory, credentialAccess: .inMemory())
        var operations = DesktopSessionOperations()
        // Never the network: connecting records nothing and opens nothing.
        operations.connect = { _, _ in }
        operations.disconnect = { _ in }
        operations.probeScreenSharing = { _ in nil }
        session = DesktopSessionModel(connection: connection, app: app, operations: operations,
                                      wallpaperRoot: directory.appendingPathComponent("wallpapers"))
    }

    /// Connected, with a picture: the remote computer's 1600 x 1000 screen, gray.
    func connect() async throws {
        try await session.connect(username: "fixture", domain: nil, password: "fixture secret")
        await session.receive(.state(.connected), attempt: session.attemptID, connection: connection)
        let width = 1600, height = 1000
        let frame = try GlassRDPFrame(width: width, height: height, bytesPerRow: width * 4,
                                      pixels: Data(repeating: 0x80, count: width * 4 * height), sequence: 1)
        session.receive(frame, attempt: session.attemptID)
        #expect(session.isConnected && session.frame != nil)
    }

    func clean() { try? FileManager.default.removeItem(at: directory) }
}

private actor ScrollRecorder {
    private(set) var scrolls: [(vertical: Int, horizontal: Int)] = []
    func receive(_ event: DesktopInput.Event) {
        if case let .scroll(vertical, horizontal, _) = event { scrolls.append((vertical, horizontal)) }
    }
}
#endif
