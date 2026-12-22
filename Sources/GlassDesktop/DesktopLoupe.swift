//
//  DesktopLoupe.swift
//  Glass Power Tools — GlassDesktop
//
//  A magnifier under the remote pointer on iPhone and iPad (the owner, 2026-12-21: "I'd LOVE a Lupe
//  icon that I can tap that puts a magnifier under the mouse cursor as I move it. blur the edges like
//  glass"). The Magnifier button is with the desktop's keys, arrow pad and keyboard; while it is on, a
//  round lens stays on the pointer. The lens draws the remote computer's own pixels around the pointer,
//  more of them than the small picture has room for, and its rim fades into the system's glass.
//

import CoreGraphics
import Foundation

/// The lens's geometry; pure, so it is tested without a window.
enum DesktopLoupeGeometry {
    /// How much larger than the picture around it the lens shows the remote screen.
    static let magnification = 2.5
    /// How far the rim is blurred, as a part of the lens: all but its outer fifth is sharp. It was 0.07 from
    /// two thirds out (the owner: "a little less glass").
    static let rimBlur: Float = 0.045

    /// The lens across, for a picture this size: half its shorter side (it was 38%, and the owner asked for "a little
    /// larger", 2026-12-21), never so small
    /// that a word doesn't fit nor so large that it hides the screen.
    static func diameter(in picture: CGSize) -> CGFloat {
        let side = min(picture.width, picture.height)
        guard side.isFinite else { return 165 }
        return min(280, max(165, side * 0.48)).rounded()
    }

    /// The remote pixels across the lens, where the picture has `scale` points to a remote pixel.
    static func span(diameter: CGFloat, scale: Double, magnification: Double = magnification) -> Int {
        guard diameter.isFinite, scale.isFinite, scale > 0, magnification > 0 else { return 8 }
        let pixels = (Double(diameter) / (scale * magnification)).rounded()
        return max(8, Int(min(8192, pixels)) / 2 * 2)
    }

    /// The part of the picture under a lens `span` pixels across on the pointer, and where it goes in the
    /// lens (0…1, from the top left). By the picture's edge the lens has less than its fill, and the
    /// pointer keeps its middle. Nil when there is nothing under it.
    static func source(pointer: DesktopPoint, span: Int, in picture: DesktopRegion) -> (region: DesktopRegion, placement: CGRect)? {
        guard span > 0 else { return nil }
        let left = pointer.x - span / 2, top = pointer.y - span / 2
        let minX = max(left, picture.origin.x), minY = max(top, picture.origin.y)
        let maxX = min(left + span, picture.origin.x + picture.size.width)
        let maxY = min(top + span, picture.origin.y + picture.size.height)
        guard maxX > minX, maxY > minY else { return nil }
        let across = Double(span)
        return (DesktopRegion(origin: .init(x: minX, y: minY), size: DesktopSize(width: maxX - minX, height: maxY - minY)),
                CGRect(x: Double(minX - left) / across, y: Double(minY - top) / across,
                       width: Double(maxX - minX) / across, height: Double(maxY - minY) / across))
    }

    /// The lens's middle. On the pointer; for a finger pressing the screen itself (Direct Touch) clear of the
    /// fingertip, above it, or below where there is no room above.
    static func center(pointer: CGPoint, diameter: CGFloat, clearOfFinger: Bool) -> CGPoint {
        guard clearOfFinger else { return pointer }
        let away = diameter / 2 + 44
        let above = pointer.y - away
        return CGPoint(x: pointer.x, y: above - diameter / 2 < 0 ? pointer.y + away : above)
    }
}

#if os(iOS)
import MetalKit
import SwiftUI
import UIKit
import GlassConnectionUI
import GlassRDPTransport

/// The Magnifier button: in the status bar, the keyboard's bar and the strip below an iPhone Duo's fold.
struct DesktopLoupeButton: View {
    @Bindable var session: DesktopSessionModel

    var body: some View {
        Button { session.toggleLoupe() } label: {
            Label("Magnifier", systemImage: "magnifyingglass")
                .labelStyle(.iconOnly)
                .padding(.horizontal, 8)
                .frame(minHeight: 36)
                .background(.tint.opacity(session.loupeVisible ? 0.35 : 0), in: .capsule)
                .contentShape(.capsule)
        }
        .disabled(!session.isConnected)
        .accessibilityShowsLargeContentViewer()
        .accessibilityLabel("Magnifier")
        .accessibilityHint("Magnifies the remote screen under the pointer.")
        .accessibilityAddTraits(session.loupeVisible ? .isSelected : [])
        .accessibilityIdentifier("session.loupe")
    }
}

/// The lens, over a window's picture drawn at `size`.
struct DesktopLoupe: View {
    let session: DesktopSessionModel
    let viewport: DesktopViewport
    let size: CGSize

    var body: some View {
        let picture = session.pictureRegion(for: viewport)
        let scale = min(size.width / Double(max(1, picture.size.width)), size.height / Double(max(1, picture.size.height)))
        let zoom = max(1, viewport.presentation.zoom)
        // Before the pointer has been placed it is in the middle, where Trackpad starts it.
        let pointer = session.pointerInPicture(for: viewport)
            ?? DesktopPoint(x: picture.origin.x + picture.size.width / 2, y: picture.origin.y + picture.size.height / 2)
        let diameter = DesktopLoupeGeometry.diameter(in: size)
        let span = DesktopLoupeGeometry.span(diameter: diameter, scale: scale * zoom)
        if scale > 0, let frame = session.pictureFrame(for: viewport),
           let source = DesktopLoupeGeometry.source(pointer: pointer, span: span, in: picture) {
            // Points in the lens to a remote pixel.
            let magnified = Double(diameter) / Double(span)
            let place = CGPoint(x: (size.width - Double(picture.size.width) * scale) / 2 + Double(pointer.x - picture.origin.x) * scale,
                                y: (size.height - Double(picture.size.height) * scale) / 2 + Double(pointer.y - picture.origin.y) * scale)
            ZStack {
                DesktopLoupeSurface(frame: frame, region: source.region, placement: source.placement) { [weak session] in
                    session?.rendererError = $0
                }
                cursor(magnified: magnified)
            }
            .frame(width: diameter, height: diameter)
            // The rim is blurred by the renderer, and its last edge fades into the glass, which bends the screen
            // behind it. Clear glass: regular put a dark ring over a white window and a pale one over a dark one.
            .mask {
                RadialGradient(stops: [.init(color: .black, location: 0.93),
                                       .init(color: .clear, location: 1)],
                               center: .center, startRadius: 0, endRadius: diameter / 2)
            }
            .glassEffect(.clear, in: .circle)
            // The glass tints the whole square it is drawn in, faintly: seen round the lens on a white window.
            .clipShape(.circle)
            // One size whatever the picture's own zoom, which scales everything in here.
            .scaleEffect(1 / zoom)
            .position(DesktopLoupeGeometry.center(pointer: place, diameter: diameter / zoom,
                                                  clearOfFinger: session.loupeClearsFinger))
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel("Magnified")
            .accessibilityValue("Pointer at \(pointer.x), \(pointer.y)")
            .accessibilityIdentifier("session.loupe-lens")
        }
    }

    /// The pointer as large as what is around it, its tip in the lens's middle.
    @ViewBuilder private func cursor(magnified: Double) -> some View {
        if session.cursorVisible {
            if let bitmap = session.cursorBitmap, let image = session.cursorImage {
                let drawn = magnified * session.cursorPictureScale(for: viewport)
                Image(decorative: image, scale: 1).interpolation(.medium).resizable()
                    .frame(width: Double(bitmap.width) * drawn, height: Double(bitmap.height) * drawn)
                    .offset(x: (Double(bitmap.width) / 2 - Double(bitmap.hotSpotX)) * drawn,
                            y: (Double(bitmap.height) / 2 - Double(bitmap.hotSpotY)) * drawn)
            } else {
                Image(systemName: "cursorarrow")
                    .font(.system(size: 30))
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 1)
                    .shadow(color: .black.opacity(0.6), radius: 3)
                    .offset(x: 8, y: 11)
            }
        }
    }
}

/// The remote pixels under the lens, drawn by the desktop's own renderer: only that patch goes to the GPU.
private struct DesktopLoupeSurface: UIViewRepresentable {
    let frame: GlassRDPFrame
    let region: DesktopRegion
    let placement: CGRect
    let onError: @MainActor @Sendable (String) -> Void

    @MainActor final class Coordinator { var renderer: DesktopMetalRenderer? }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.framebufferOnly = true
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.isOpaque = false
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        if let device = view.device {
            context.coordinator.renderer = try? DesktopMetalRenderer(device: device, pixelFormat: view.colorPixelFormat,
                                                                     onError: onError)
            view.delegate = context.coordinator.renderer
        }
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        guard let renderer = context.coordinator.renderer else { return }
        renderer.frame = frame
        renderer.region = region
        renderer.placement = placement
        renderer.rim = DesktopLoupeGeometry.rimBlur
        view.setNeedsDisplay()
    }

    static func dismantleUIView(_ view: MTKView, coordinator: Coordinator) {
        view.delegate = nil
        coordinator.renderer = nil
    }
}
#endif
