//
//  GlassSpatialWindowGlass.swift
//  Glass Power Tools — GlassLayers
//
//  **Apple's window glass, drawn by the window itself** (D59, then W28 for every kind of window).
//  The owner, on the headset (2026-10-10): "We've lost complete transparency ... 100% transparent
//  glass (the whole point of the app)", and of the windows besides the terminal: "I'd also like to
//  rebuild all window appearances to match the new terminal."
//
//  The system's own window keeps its glass whenever it has focus, so a window in it can never be
//  clearer than that glass. A Glass window is `.windowStyle(.plain)` instead and draws the glass
//  itself, once, behind everything in it: `glassBackgroundEffect` in Apple's own 46-point
//  continuous corner, faded to the window's Glass, and never below 2% where the window takes the
//  pointer (`GlassWindowGlass.pointerGlass`, 2026-12-19: below that the pointer can't get in), so
//  Glass 0 is that faintest glass; at 1 it looks as Apple's window does. Opacity is separate: it paints a
//  window's content area (its canvas), never the window.
//
//  **What a plain window cannot clear.** A `NavigationSplitView` or `NavigationStack` draws system
//  glass of its own behind every column, in a plain window too, and nothing public turns it off on
//  visionOS 27 (W28, traced in the simulator: `glassBackgroundEffect(displayMode: .never)` on the
//  container or its columns, toolbar backgrounds, toolbar visibility, every split view style and a
//  `TabView` around it all leave it; `containerBackground(_:for: .navigation)` is unavailable on
//  visionOS). So no Glass window uses one on the headset: since W33 (2026-10-10; the owner, of
//  Connections, the database, the editor and Files: "Yes, all four") they lay out their own columns
//  (`GlassSpatialSplitView`, `GlassSpatialColumn` in GlassConnectionUI) and draw this glass, and a
//  `TabView` alone draws none. Opacity paints the theme colour over it, edge to edge in the
//  window's own shape (`GlassNavigationWindowOpacity`, W32: "Opacity is essential transparency is
//  essential"), so Glass 0 and Opacity 0 leave the text and controls over 2% of the glass.
//

import SwiftUI
import GlassConnectionUI

/// How strong a window's glass is: its Glass setting (Appearance's frost, the window's own where it
/// sets one), with Reduce Transparency keeping it at full strength.
public enum GlassWindowGlass {
    /// Whether a window whose content has a canvas also paints the theme behind the whole window
    /// (`GlassLayeredWindow(paintsTheme:)`). Everywhere but the headset: there Opacity paints the
    /// canvas alone, as a terminal's does (W28). A window of columns names its own instead
    /// (`GlassNavigationWindowOpacity`, W32).
    public static var paintsWholeWindow: Bool {
        #if os(visionOS)
        false
        #else
        true
        #endif
    }

    /// The glass for a window whose setting resolves to `frost`, 0…1. Reduce Transparency always
    /// draws the whole glass: an opaque-looking window is an accessibility promise. A value that
    /// isn't a number draws none.
    public static func strength(frost: Double, reduceTransparency: Bool) -> Double {
        if reduceTransparency { return 1 }
        guard frost.isFinite else { return 0 }
        return min(1, max(0, frost))
    }

    /// The glass for a window that follows Appearance: the app's frost, with the window's own
    /// (`GlassLayerSettings.frost`) over it.
    public static func strength(_ state: GlassLayerState, window: GlassWindowOverrides,
                                reduceTransparency: Bool) -> Double {
        strength(frost: state.overlaid(by: window).frost, reduceTransparency: reduceTransparency)
    }

    /// **The least glass a Vision Pro window draws** where it takes the pointer: 2%, at Glass 0 too (the owner,
    /// 2026-12-19, on the headset with 0.4.709: at Glass 0 "the cursor never enters the terminal window. I set it to
    /// 13% and it works perfectly"; then "2%. Users will have to deal", and "Verified. 2% works."). visionOS moves a
    /// trackpad's or mouse's pointer only onto what it knows takes input, and a window's own clear surface is not
    /// that; its glass is, however faint. The setting still reads 0.
    public static let pointerGlass = 0.02

    /// The glass a Vision Pro window draws for `strength`: at least `pointerGlass` where it takes the pointer, as
    /// given where it doesn't (the orb dock, whose clear room is the room's).
    public static func drawn(_ strength: Double, takesPointer: Bool) -> Double {
        let setting = strength.isFinite ? min(1, max(0, strength)) : 0
        return takesPointer ? max(setting, pointerGlass) : setting
    }

    /// How strongly Opacity paints a window's canvas: Appearance's opacity, the window's own over
    /// it, and whole under Reduce Transparency — the paint `GlassLayeredWindow` draws, given to
    /// the canvas rather than to the window.
    public static func canvasOpacity(_ state: GlassLayerState, window: GlassWindowOverrides,
                                     reduceTransparency: Bool) -> Double {
        GlassLayerResolution.resolve(state, window: window, reduceTransparency: reduceTransparency).effectiveOpacity
    }
}

/// **How a window of columns shows Opacity on Vision Pro** (W32, 2026-10-10): Connections, the
/// editor, Files, the database. Each kind of window names its own value in one place, so one kind
/// can change without the others. Off the headset every window paints edge to edge as it always
/// has, whatever this says. Since W33 these windows draw their own glass at Glass
/// (`glassSpatialWindowGlass()`) and their own columns, where they had a navigation container's
/// system glass that nothing could clear.
public enum GlassNavigationWindowOpacity: Sendable, Equatable {
    /// The theme colour at Opacity, edge to edge in the window's own shape, over the window's own
    /// glass and behind its columns; and a window's text (the editor's, the SQL editor's) on a
    /// ground at the same Opacity. Nothing is painted at 0, so the window is its Glass exactly. No
    /// inset card: W28's canvas, set 34 points in from the window's edges, read as a dark panel
    /// (the owner: "remove the black background").
    case behindColumns
    /// Nothing at any Opacity: the window's glass alone.
    case none
}

public extension GlassWindowGlass {
    /// `GlassLayeredWindow(paintsTheme:)` for a window of columns.
    static func paintsTheme(_ opacity: GlassNavigationWindowOpacity) -> Bool {
        #if os(visionOS)
        opacity == .behindColumns
        #else
        true
        #endif
    }

    /// The Opacity a window of columns' own surfaces paint at (the editor's text ground, the
    /// database's surfaces), given the window's resolved Opacity (`canvasOpacity`): the same, or
    /// none in a window that paints none.
    static func surfaceOpacity(_ resolved: Double, _ opacity: GlassNavigationWindowOpacity) -> Double {
        #if os(visionOS)
        opacity == .behindColumns ? resolved : 0
        #else
        resolved
        #endif
    }
}

#if os(visionOS)
/// Apple's window glass, in Apple's corner, faded to `strength`, and never fainter than 2% where it takes the
/// pointer (`GlassWindowGlass.drawn`). Drawn once, behind the whole of a plain window
/// (`glassSpatialWindowGlass(strength:)`).
///
/// **The pointer moves over it** (`takesPointer`), as over a system window's glass. It took no input from the start
/// (2026-10-10), and a trackpad's or a mouse's pointer that went from a window into its title, its toolbar or its tab
/// sidebar never came back: the headset's trace (0.4.683, 2026-12-02) had it go from the title to the sidebar, to
/// another window, and only from there back into the terminal, while every place it did reach — an ornament's glass,
/// a list's rows — was one the system knows takes input. The window's own surface in front of this
/// (`GlassSpatialPointerSurface`) is the app's alone, and the system never moved the pointer onto it. Behind
/// everything, the glass takes only what nothing in front takes: a tap or a hold on it does nothing, as on a system
/// window's glass. Not the orb dock's, whose clear room is the room's.
public struct GlassSpatialWindowGlass: View {
    private let strength: Double
    private let takesPointer: Bool

    public init(strength: Double, takesPointer: Bool = true) {
        self.strength = strength
        self.takesPointer = takesPointer
    }

    public var body: some View {
        // **At Glass 0 too** (the owner, 2026-12-19, on the headset: "the cursor is still trapped in the bottom
        // ornaments", and at Glass 0 it "never enters the terminal window"). With no glass drawn, the pointer had
        // nothing it would move onto between a window's content and its bars. A 0.2% white paint (0.4.710) took the
        // simulator's taps but never reached the headset; 2% of the glass is what he saw work there
        // (`GlassWindowGlass.pointerGlass`).
        let drawn = GlassWindowGlass.drawn(strength, takesPointer: takesPointer)
        ZStack {
            if drawn > 0 {
                Color.clear
                    .glassBackgroundEffect(in: RoundedRectangle(cornerRadius: GlassWindowShape.spatialWindowCornerRadius,
                                                                style: .continuous))
                    .opacity(drawn)
                    .allowsHitTesting(takesPointer)
            }
        }
        .accessibilityHidden(true)
    }
}

/// **The window's whole shape, to the app** (the owner, 2026-12-02, on the headset: "The mouse cursor gets stuck in
/// the window title and lower ornaments"). Added in 0.4.682 as the surface a pointer would cross between the canvas
/// and the ornaments; the headset's trace showed the system never moved the pointer onto it, as it is the app's alone
/// (the window's glass, which the system knows, is what does: `GlassSpatialWindowGlass`). It still makes a tap or a
/// hold between the canvas and the window's edge land on the window, at any Glass, and do nothing, as on a system
/// window's glass, and it notes the pointer at the window's edges for the diagnostics file. Off while the window is
/// its orb: the orb's modifier turns off what it wraps.
struct GlassSpatialPointerSurface: View {
    @State private var size: CGSize = .zero
    /// The edge the pointer last rested on, for the diagnostics file.
    @State private var edge: GlassSpatialPointerDiagnostics.Edge?

    var body: some View {
        Color.clear
            .contentShape(RoundedRectangle(cornerRadius: GlassWindowShape.spatialWindowCornerRadius,
                                           style: .continuous))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            // Where the pointer crosses the window's edges, so a headset says whether it did.
            .onContinuousHover(coordinateSpace: .local) { phase in
                let now: GlassSpatialPointerDiagnostics.Edge? = switch phase {
                case .active(let point): GlassSpatialPointerDiagnostics.edge(of: point, in: size)
                case .ended: nil
                }
                guard now != edge else { return }
                GlassSpatialPointerDiagnostics.record?(now.map { "pointer on the window's \($0.rawValue) edge" }
                                                         ?? "pointer off the window's edges")
                edge = now
            }
    }
}

#if DEBUG
/// The runner's taps that landed on a window's background — its glass, or its own surface where there is no glass —
/// while a UI test drives the app (`--ui-testing`): what a test reads to know the window's edges take input
/// (`GlassPointerSurfaceUITests`). Nothing in any other run.
@MainActor @Observable
final class GlassPointerSurfaceTestTaps {
    static let shared = GlassPointerSurfaceTestTaps()
    /// Taps on the background.
    var count = 0
    /// Taps on patches in the leading band painted at each of `probeAlphas`: how faint a paint the system still sends
    /// a tap to (an opaque one any tap there must reach).
    var probes: [Int: Int] = [:]
    static let probeAlphas: [Double] = [1, 0.01, 0.005, 0.002]

    fileprivate static var testing: Bool { GlassUITestRun.identifier != nil }
    /// The patches themselves, only for the test that reads them (`--ui-testing-pointer-probes`): the opaque one is a
    /// white square at every window's leading edge, and the site's pictures, taken in UI-test runs, showed it
    /// (2026-12-06).
    fileprivate static var probing: Bool {
        testing && ProcessInfo.processInfo.arguments.contains("--ui-testing-pointer-probes")
    }

    struct Counting: ViewModifier {
        func body(content: Content) -> some View {
            if GlassPointerSurfaceTestTaps.testing {
                content.onTapGesture { GlassPointerSurfaceTestTaps.shared.count += 1 }
            } else {
                content
            }
        }
    }

    /// The counts, for the runner to read, and a mark in the middle of each band the pointer crosses for it to tap:
    /// on visionOS it taps an element's middle whatever point it is given, so a point in a band is reached through
    /// an element there. A mark is never hit (a tap on it lands on what is under it) and never seen.
    struct Marker: View {
        var body: some View {
            if GlassPointerSurfaceTestTaps.testing {
                let band = GlassWindowShape.spatialNestedCanvasInset
                let taps = GlassPointerSurfaceTestTaps.shared
                ZStack {
                    mark("\(taps.count)", "window-pointer-surface-taps").accessibilityValue("\(taps.count)")
                    if GlassPointerSurfaceTestTaps.probing {
                        ForEach(GlassPointerSurfaceTestTaps.probeAlphas.indices, id: \.self) { index in
                            mark("\(taps.probes[index] ?? 0)", "window-pointer-probe-\(index)-taps")
                                .accessibilityValue("\(taps.probes[index] ?? 0)")
                        }
                    }
                    mark("top", "window-pointer-band-top")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.leading, 2 * band)
                        .padding(.top, band / 2 - 4)
                    mark("leading", "window-pointer-band-leading")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .padding(.leading, band / 2 - 4)
                    // Six bands in, not two: near a bottom corner the system's resize handle takes the tap (the run's
                    // recording, 2026-12-06: the handle slid in at a tap 72 points from the corner), and the
                    // terminal's toolbar ornament, centred below, starts about 280 points in.
                    mark("bottom", "window-pointer-band-bottom")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.leading, 6 * band)
                        .padding(.bottom, band / 2 - 4)
                    if GlassPointerSurfaceTestTaps.probing {
                        VStack(spacing: 40) {
                            ForEach(GlassPointerSurfaceTestTaps.probeAlphas.indices, id: \.self) { index in
                                Color.white.opacity(GlassPointerSurfaceTestTaps.probeAlphas[index])
                                    .frame(width: 16, height: 16)
                                    .onTapGesture { taps.probes[index, default: 0] += 1 }
                                    .overlay { mark("o", "window-pointer-band-probe-\(index)") }
                            }
                        }
                        .padding(.top, 120)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.leading, band / 2 - 8)
                    }
                }
            }
        }

        private func mark(_ text: String, _ identifier: String) -> some View {
            Text(verbatim: text)
                .font(.system(size: 6))
                .frame(width: 8, height: 8)
                .opacity(0.02)
                .allowsHitTesting(false)
                .accessibilityIdentifier(identifier)
        }
    }
}
#endif

public extension View {
    /// This plain window's glass, at `strength`, behind everything in it and out to the window's
    /// edges, and the surface a pointer moves over there (`GlassSpatialPointerSurface`) — unless
    /// `pointerSurface` is false, for a window whose clear parts should let the room through to
    /// what is behind them (the orb dock). Apply once, at the window's root.
    func glassSpatialWindowGlass(strength: Double, pointerSurface: Bool = true) -> some View {
        background {
            ZStack {
                if pointerSurface { GlassSpatialPointerSurface() }
                GlassSpatialWindowGlass(strength: strength, takesPointer: pointerSurface)
            }
            #if DEBUG
            // A UI test can't move a pointer on visionOS; it taps where the pointer would cross, and reads what
            // landed on the window's background (`GlassPointerSurfaceUITests`).
            .modifier(GlassPointerSurfaceTestTaps.Counting())
            #endif
            .ignoresSafeArea()
            // Nothing to VoiceOver. `accessibilityHidden` inside it did not reach the system's
            // glass view, which every window then offered as a nameless element the size of the
            // window (2026-10-18: gone with Glass at 0, back with it on; this removes it).
            .accessibilityRepresentation { EmptyView() }
        }
        #if DEBUG
        .overlay(alignment: .center) { GlassPointerSurfaceTestTaps.Marker() }
        #endif
    }

    /// This plain window's glass at its Appearance: the app's frost, the window's own over it
    /// (`\.glassWindowOverrides`, so apply it inside `glassWindowOverrides(_:)`), and Reduce
    /// Transparency.
    func glassSpatialWindowGlass(pointerSurface: Bool = true) -> some View {
        modifier(GlassSpatialAppearanceGlass(pointerSurface: pointerSurface))
    }
}

/// The window's glass from the layer state the window draws with.
private struct GlassSpatialAppearanceGlass: ViewModifier {
    let pointerSurface: Bool
    @Environment(\.glassLayers) private var layers
    @Environment(\.glassWindowOverrides) private var windowOverrides
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content.glassSpatialWindowGlass(strength: GlassWindowGlass.strength(layers.state, window: windowOverrides,
                                                                             reduceTransparency: reduceTransparency),
                                        pointerSurface: pointerSurface)
    }
}

// The inset canvas Opacity once painted in a window of columns (`glassSpatialCanvas`, W28) went
// with the database's prototype (W33): those windows paint Opacity edge to edge (W32), and the
// terminal and the remote desktop draw their canvases themselves.
#endif
