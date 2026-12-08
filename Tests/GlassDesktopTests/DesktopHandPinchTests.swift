//
//  DesktopHandPinchTests.swift
//  Glass Power Tools — GlassDesktopTests
//
//  The rule for a pinch on Vision Pro over a Mac's desktop (D46, the owner 2026-12-06): a quick
//  pinch clicks, a pinch-drag scrolls, a pinch held then dragged drags, a palm toward the wearer
//  right-clicks, and a trackpad's press is the button at once.
//

import CoreGraphics
import Foundation
import Testing
@testable import GlassDesktop

@Suite("A pinch on Vision Pro over a Mac's desktop")
struct DesktopHandPinchTests {
    private let hand = DesktopHandPinch.Source.hand(palmTowardViewer: false)
    private let a = CGPoint(x: 100, y: 200)

    @Test("A quick pinch clicks where it began, even after jitter within the slop")
    func quickPinchClicks() {
        var pinch = DesktopHandPinch()
        #expect(pinch.began(at: a, time: 0, source: hand).isEmpty)
        #expect(pinch.moved(to: CGPoint(x: 103, y: 196), time: 0.1).isEmpty)
        #expect(pinch.ended(at: CGPoint(x: 104, y: 195), time: 0.2) == [.click(a)])
        #expect(pinch.mode == .idle)
    }

    @Test("A pinch that moves before it is held scrolls, the content following the hand, at where it began")
    func pinchDragScrolls() {
        var pinch = DesktopHandPinch()
        _ = pinch.began(at: a, time: 0, source: hand)
        // Past the slop: the whole travel from where it began.
        #expect(pinch.moved(to: CGPoint(x: 100, y: 190), time: 0.1) == [.scroll(dx: 0, dy: -10, at: a)])
        #expect(pinch.mode == .scrolling)
        #expect(pinch.moved(to: CGPoint(x: 102, y: 160), time: 0.2) == [.scroll(dx: 2, dy: -30, at: a)])
        // The hold passing mid-scroll changes nothing.
        #expect(pinch.tick(time: 0.6).isEmpty)
        #expect(pinch.moved(to: CGPoint(x: 102, y: 150), time: 0.7) == [.scroll(dx: 0, dy: -10, at: a)])
        #expect(pinch.ended(at: CGPoint(x: 102, y: 145), time: 0.8) == [.scroll(dx: 0, dy: -5, at: a)])
        #expect(pinch.mode == .idle)
    }

    @Test("A pinch held still for the hold, then moved, drags with the button down from where it began")
    func holdThenDragDrags() {
        var pinch = DesktopHandPinch()
        _ = pinch.began(at: a, time: 0, source: hand)
        #expect(pinch.tick(time: 0.3).isEmpty, "the hold has not passed")
        #expect(pinch.awaitsHold)
        #expect(pinch.tick(time: 0.5) == [.press(a)])
        #expect(pinch.mode == .dragging)
        let b = CGPoint(x: 160, y: 260)
        #expect(pinch.moved(to: b, time: 0.7) == [.move(b)])
        #expect(pinch.ended(at: b, time: 0.9) == [.release(b)])
    }

    @Test("Held past the hold with no check in time, the first move still makes it a drag")
    func lateMoveAfterHoldDrags() {
        var pinch = DesktopHandPinch()
        _ = pinch.began(at: a, time: 0, source: hand)
        let b = CGPoint(x: 140, y: 200)
        #expect(pinch.moved(to: b, time: 0.55) == [.press(a), .move(b)])
        #expect(pinch.mode == .dragging)
    }

    @Test("Held still and let go without moving: pressed at the hold, released at the end — a click")
    func heldAndReleasedClicks() {
        var pinch = DesktopHandPinch()
        _ = pinch.began(at: a, time: 0, source: hand)
        #expect(pinch.tick(time: 0.6) == [.press(a)])
        #expect(pinch.ended(at: a, time: 1.0) == [.release(a)])
    }

    @Test("A palm toward the wearer right-clicks at once, and moving or ending it sends nothing more")
    func palmTowardRightClicks() {
        var pinch = DesktopHandPinch()
        #expect(pinch.began(at: a, time: 0, source: .hand(palmTowardViewer: true)) == [.rightClick(a)])
        #expect(pinch.moved(to: CGPoint(x: 180, y: 300), time: 0.1).isEmpty)
        #expect(pinch.tick(time: 0.7).isEmpty)
        #expect(pinch.ended(at: CGPoint(x: 180, y: 300), time: 0.8).isEmpty)
    }

    @Test("A trackpad's press is the button at once, and its drag a drag, with no waiting")
    func pointerPressIsTheButton() {
        var pinch = DesktopHandPinch()
        #expect(pinch.began(at: a, time: 0, source: .pointer) == [.press(a)])
        let b = CGPoint(x: 101, y: 201)
        #expect(pinch.moved(to: b, time: 0.01) == [.move(b)])
        #expect(pinch.ended(at: b, time: 0.05) == [.release(b)])
    }

    @Test("A press that never ended is let go before the next one starts")
    func lostEndIsLetGo() {
        var pinch = DesktopHandPinch()
        _ = pinch.began(at: a, time: 0, source: .pointer)
        #expect(pinch.began(at: a, time: 1, source: hand) == [.cancel])
        #expect(pinch.mode == .undecided)
    }

    @Test("Cancelled: a held button is let go; a scroll or an undecided pinch sends nothing")
    func cancelReleasesOnlyAHeldButton() {
        var dragging = DesktopHandPinch()
        _ = dragging.began(at: a, time: 0, source: hand)
        _ = dragging.tick(time: 0.5)
        #expect(dragging.cancelled() == [.cancel])
        var scrolling = DesktopHandPinch()
        _ = scrolling.began(at: a, time: 0, source: hand)
        _ = scrolling.moved(to: CGPoint(x: 100, y: 100), time: 0.1)
        #expect(scrolling.cancelled().isEmpty)
        var undecided = DesktopHandPinch()
        _ = undecided.began(at: a, time: 0, source: hand)
        #expect(undecided.cancelled().isEmpty)
        #expect(undecided.mode == .idle)
    }
}
