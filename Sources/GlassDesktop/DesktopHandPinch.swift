//
//  DesktopHandPinch.swift
//  Glass Power Tools — GlassDesktop
//
//  What a pinch on Vision Pro does to a Mac's desktop (D46). A Mac takes no touch, so a pinch went
//  down as a mouse button and a pinch-drag dragged: it selected text or moved a window where the
//  owner meant to scroll (2026-10-11, and again 2026-12-06: "pinch to scroll doesn't work on the
//  mac"). His rule (2026-12-06: "maybe the 'right-click' is the facing palm and pinch, hold, drag
//  is normal"), with visionOS's own pinch-drag as the scroll:
//
//  - a quick pinch clicks where it began;
//  - a pinch that moves before it has been held scrolls what it began over, the content following
//    the hand;
//  - a pinch held still for half a second, then moved, is a mouse drag (select text, move a window);
//  - a pinch with the palm toward the wearer right-clicks where it began, at once, and does nothing
//    more until it ends;
//  - a trackpad's press, which carries no pose and must not wait, is the mouse button as before.
//
//  Points are the view's; the desktop view turns them into the remote computer's and sends them.
//  No platform code, so it is tested on the Mac.
//

import CoreGraphics
import Foundation

struct DesktopHandPinch {
    /// What began the press.
    enum Source: Equatable {
        /// A hand's pinch (or a finger on a window within reach), with the palm's direction.
        case hand(palmTowardViewer: Bool)
        /// A trackpad's or a pencil's press: the button at once, as before.
        case pointer
    }

    /// What to send, in the view's points.
    enum Action: Equatable {
        case click(CGPoint)
        case rightClick(CGPoint)
        /// The left button down, for a drag.
        case press(CGPoint)
        case move(CGPoint)
        /// The left button up, ending a drag.
        case release(CGPoint)
        /// The content follows the hand: `dx`, `dy` are the hand's travel since the last one, at
        /// the point the pinch began over.
        case scroll(dx: CGFloat, dy: CGFloat, at: CGPoint)
        /// Let go of whatever is held.
        case cancel
    }

    enum Mode: Equatable { case idle, undecided, scrolling, dragging, rightClicked, pointer }

    /// How far a pinch moves before it is a scroll: more than a held pinch's jitter.
    static let slop: CGFloat = 8
    /// How long a pinch is held still before moving it drags.
    static let hold: TimeInterval = 0.5

    private(set) var mode: Mode = .idle
    private var start: CGPoint = .zero
    private var startTime: TimeInterval = 0
    private var last: CGPoint = .zero

    /// Whether a hold check is due: the caller asks `tick` once `hold` has passed.
    var awaitsHold: Bool { mode == .undecided }

    mutating func began(at point: CGPoint, time: TimeInterval, source: Source) -> [Action] {
        // A press that never ended (a lost event) is let go first.
        var actions = mode == .idle ? [] : cancelled()
        start = point
        last = point
        startTime = time
        switch source {
        case .pointer:
            mode = .pointer
            actions.append(.press(point))
        case .hand(let palmTowardViewer):
            if palmTowardViewer {
                mode = .rightClicked
                actions.append(.rightClick(point))
            } else {
                mode = .undecided
            }
        }
        return actions
    }

    mutating func moved(to point: CGPoint, time: TimeInterval) -> [Action] {
        let previous = last
        last = point
        switch mode {
        case .undecided:
            // Held long enough before it moved (no check came in time): a drag.
            if time - startTime >= Self.hold {
                mode = .dragging
                return [.press(start), .move(point)]
            }
            guard hypot(point.x - start.x, point.y - start.y) > Self.slop else { return [] }
            mode = .scrolling
            // From where it began, so the slop is not lost.
            return [.scroll(dx: point.x - start.x, dy: point.y - start.y, at: start)]
        case .scrolling:
            guard point != previous else { return [] }
            return [.scroll(dx: point.x - previous.x, dy: point.y - previous.y, at: start)]
        case .dragging, .pointer:
            return point == previous ? [] : [.move(point)]
        case .idle, .rightClicked:
            return []
        }
    }

    /// The hold check: a pinch still undecided once `hold` has passed becomes a drag, pressed where
    /// it began.
    mutating func tick(time: TimeInterval) -> [Action] {
        guard mode == .undecided, time - startTime >= Self.hold else { return [] }
        mode = .dragging
        return last == start ? [.press(start)] : [.press(start), .move(last)]
    }

    mutating func ended(at point: CGPoint, time: TimeInterval) -> [Action] {
        defer { mode = .idle }
        switch mode {
        case .undecided:
            return [.click(start)]
        case .scrolling:
            return point == last ? [] : [.scroll(dx: point.x - last.x, dy: point.y - last.y, at: start)]
        case .dragging, .pointer:
            return (point == last ? [] : [.move(point)]) + [.release(point)]
        case .idle, .rightClicked:
            return []
        }
    }

    mutating func cancelled() -> [Action] {
        defer { mode = .idle }
        switch mode {
        case .dragging, .pointer: return [.cancel]
        case .idle, .undecided, .scrolling, .rightClicked: return []
        }
    }
}
