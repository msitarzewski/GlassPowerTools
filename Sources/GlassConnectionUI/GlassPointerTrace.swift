//
//  GlassPointerTrace.swift
//  Glass Power Tools — GlassConnectionUI
//
//  Where a trackpad's or a mouse's pointer goes on Vision Pro, into the app's diagnostics file (the owner,
//  2026-12-02: "The mouse cursor gets stuck in the window title and lower ornaments", and after 0.4.682 gave a
//  plain window's edges a surface to cross, "it still gets stuck … It seems like maybe it's being excluded from the
//  main terminal"). Apple's guide says only that "the area people are looking at determines the pointer's context";
//  nothing here can move a pointer (the visionOS runner has no hover, and the simulator's pointer needs its window
//  on the owner's screen), so the headset says where it went: each window of the app, as it enters and leaves it,
//  which band of it, and what view it is over. Places and view types only, never text or names.
//

#if os(visionOS)
import SwiftUI
import UIKit

/// The pointer's crossings, written where the app sets `record` (its diagnostics file, which `devicectl` can copy off
/// a headset). Places only.
public enum GlassSpatialPointerDiagnostics {
    @MainActor public static var record: ((String) -> Void)?

    public enum Edge: String, Equatable, Sendable {
        case top, bottom, leading, trailing, inside
    }

    /// The band of a window of `size` a point is in: within the title's inset of the top, the controls' of the
    /// bottom, the canvas's of a side; else inside.
    public static func edge(of point: CGPoint, in size: CGSize) -> Edge {
        if point.y < GlassWindowShape.spatialTitleInset { return .top }
        if point.y > size.height - GlassWindowShape.spatialControlsInset { return .bottom }
        if point.x < GlassWindowShape.spatialCanvasInset { return .leading }
        if point.x > size.width - GlassWindowShape.spatialCanvasInset { return .trailing }
        return .inside
    }
}

/// Follows the pointer through every window of the app: a hover recognizer on each, beside every other (it takes
/// nothing from them), and a look for new windows every two seconds.
@MainActor
public final class GlassPointerTrace: NSObject, UIGestureRecognizerDelegate {
    public static let shared = GlassPointerTrace()

    private let traced = NSHashTable<UIWindow>.weakObjects()
    private var numbers: [ObjectIdentifier: Int] = [:]
    private var lastLine: [ObjectIdentifier: String] = [:]
    private var nextNumber = 1
    private var scanner: Task<Void, Never>?

    public func start() {
        guard scanner == nil else { return }
        scanner = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.scan()
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
    }

    private func record(_ line: String) {
        GlassSpatialPointerDiagnostics.record?(line)
    }

    private func scan() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows where !traced.contains(window) {
                traced.add(window)
                let number = nextNumber
                nextNumber += 1
                numbers[ObjectIdentifier(window)] = number
                let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
                hover.delegate = self
                hover.cancelsTouchesInView = false
                window.addGestureRecognizer(hover)
                // The scene by the start of its session's identifier, to tell which windows share one; its title
                // can name a host, so it stays out.
                let root = window.rootViewController.map { Self.typeName($0) } ?? "none"
                record("""
                    window \(number) traced: \(Self.typeName(window)) \(Int(window.bounds.width))x\
                    \(Int(window.bounds.height)), scene \(scene.session.persistentIdentifier.prefix(4)) \
                    \(scene.session.role.rawValue), level \(window.windowLevel.rawValue), root \(root)
                    """)
            }
        }
    }

    @objc private func hovered(_ hover: UIHoverGestureRecognizer) {
        guard let window = hover.view as? UIWindow else { return }
        let key = ObjectIdentifier(window)
        let number = numbers[key] ?? 0
        switch hover.state {
        case .began, .changed:
            let point = hover.location(in: window)
            let band = GlassSpatialPointerDiagnostics.edge(of: point, in: window.bounds.size)
            let over = window.hitTest(point, with: nil).map(Self.describe) ?? "nothing"
            let line = "pointer in window \(number): \(band.rawValue), over \(over)"
            guard lastLine[key] != line else { return }
            lastLine[key] = line
            record(line + " (at \(Int(point.x)),\(Int(point.y)) of \(Int(window.bounds.width))x\(Int(window.bounds.height)))")
        default:
            guard lastLine[key] != nil else { return }
            lastLine[key] = nil
            record("pointer left window \(number)")
        }
    }

    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                                  shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    /// The view hit and three of its containers, innermost first: enough to tell a terminal from a window's edge
    /// or an ornament's button.
    private static func describe(_ view: UIView) -> String {
        var names = [typeName(view)]
        var container = view.superview
        while let current = container, names.count < 4 {
            names.append(typeName(current))
            container = current.superview
        }
        return names.joined(separator: " < ")
    }

    private static func typeName(_ object: AnyObject) -> String {
        String(describing: type(of: object)).components(separatedBy: "<").first ?? "?"
    }
}

public extension View {
    /// Notes the pointer entering and leaving this ornament (`GlassPointerTrace`), by `name`.
    func glassPointerTraced(_ name: String) -> some View {
        onHover { inside in
            GlassSpatialPointerDiagnostics.record?(inside ? "pointer in the \(name)" : "pointer left the \(name)")
        }
    }
}
#endif
