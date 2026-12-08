//
//  DesktopHandGesture.swift
//  Glass Power Tools — GlassDesktop
//
//  Vision Pro's pinches over a Mac's desktop, read as SwiftUI's spatial events (D46): only they carry
//  the hand's pose, which says whether the palm faces the wearer. The rule is `DesktopHandPinch`; the
//  desktop view sends what it decides, in order with everything else it sends.
//
//  Attached, the gesture takes every press, a trackpad's too, and a spatial event says nothing of a
//  trackpad's buttons (2026-10-06, `DesktopPinchProbe`): its secondary click would be lost. So while
//  a trackpad's pointer is over the desktop (the view's hover), the gesture stands aside and UIKit
//  takes the presses with their buttons, as before; two seconds after the pointer leaves, the hands
//  have it again. Remote Desktop keeps UIKit throughout: Windows takes a pinch as a touch and pans
//  and right-clicks with it itself.
//

#if os(visionOS)
import SwiftUI
import Spatial

@MainActor @Observable
final class DesktopHandRouter {
    @ObservationIgnored weak var surface: DesktopMTKView?
    /// A trackpad's pointer is over the desktop: its presses go to UIKit.
    private(set) var pointerOver = false
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var active: SpatialEventCollection.Event.ID?

    func pointerSeen() {
        leaving?.cancel()
        leaving = nil
        if !pointerOver { pointerOver = true }
    }

    func pointerLeft() {
        leaving?.cancel()
        leaving = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.pointerOver = false
        }
    }

    /// One pinch at a time: the first active event, followed until it ends.
    func receive(_ events: SpatialEventCollection) {
        if let id = active {
            guard let event = events.first(where: { $0.id == id }) else { return }
            switch event.phase {
            case .active:
                surface?.handMoved(to: event.location, time: event.timestamp)
            case .ended:
                active = nil
                surface?.handEnded(at: event.location, time: event.timestamp)
            default:
                active = nil
                surface?.handCancelled()
            }
        } else if let event = events.first(where: { $0.phase == .active }) {
            active = event.id
            surface?.handBegan(at: event.location, time: event.timestamp, source: Self.source(of: event))
        }
    }

    /// The gesture ended without the followed pinch saying so.
    func finish() {
        guard active != nil else { return }
        active = nil
        surface?.handCancelled()
    }

    static func source(of event: SpatialEventCollection.Event) -> DesktopHandPinch.Source {
        switch event.kind {
        case .pointer, .pencil: .pointer
        default: .hand(palmTowardViewer: palmTowardViewer(event))
        }
    }

    /// The palm's normal toward the wearer (z toward the viewer). Measured on the headset
    /// (2026-10-06): the right hand's `up` axis is its palm normal (away −0.82, toward +0.68), the
    /// left hand's is mirrored (away +0.77, toward −0.40); toward is past +0.2. No pose, no hand:
    /// not toward.
    static func palmTowardViewer(_ event: SpatialEventCollection.Event) -> Bool {
        guard let pose = event.inputDevicePose?.pose3D, let hand = event.chirality else { return false }
        let up = pose.rotation.quaternion.act(SIMD3<Double>(0, 1, 0))
        let normal = hand == .left ? -up : up
        return normal.z > 0.2
    }
}

/// The spatial gesture on the remote picture, for a desktop that takes no touch.
struct DesktopHandGesture: ViewModifier {
    let router: DesktopHandRouter
    let enabled: Bool

    func body(content: Content) -> some View {
        content.gesture(
            SpatialEventGesture()
                .onChanged { router.receive($0) }
                .onEnded { events in
                    router.receive(events)
                    router.finish()
                },
            isEnabled: enabled && !router.pointerOver)
    }
}
#endif
