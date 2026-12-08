//
//  GlassAutoHidingBars.swift
//  Glass Power Tools — GlassShell
//
//  A session screen's bars hide on their own on iPhone and iPad while a hardware keyboard is connected (the owner,
//  2026-12-01: "when a keyboard is attatched to auto-hide the interface elements for all of the modes after a couple
//  of seconds. A tap or a mouse move brings them back, overlay style." and "We also need to make the terminal et al
//  take full screen with our interface overlayed on it.").
//
//  - **Full screen, the bars over it.** While it applies, the screen's content takes the whole window, kept clear only
//    of the device's own insets (the camera housing, the home indicator), and the navigation bar, the tab bar, the
//    bottom toolbar and the screen's own bottom bar (`glassSessionBottomBar`) float over it. So showing or hiding them
//    never changes the content's size: a terminal keeps its rows and columns, and a remote desktop that matches its
//    window is not asked to resize each time.
//  - **Hidden after two seconds** with nothing touched; typing never brings them back. A tap anywhere, or a pointer
//    moved (on a remote desktop, where the pointer is the desktop's, only one moved to the top or bottom edge),
//    brings them back over the content; the tap or click still goes where it was aimed.
//  - **Held on screen** while a finger is down, while the pointer rests on a bar, and while a sheet or another
//    screen is in front, then two seconds more.
//  - **Never with VoiceOver or Switch Control,** which reach the bars by moving through them. Without a hardware
//    keyboard nothing changes.
//  - **An iPhone Duo stood like a laptop counts as a keyboard** (the owner, 2026-12-03, half folded: "the terminal top
//    nav doesn't hide when idle for a few seconds. Nor does it on Desktop"): its keys are in the lower half. Only a
//    touch or a pointer above the fold brings the bars back or holds them; below it are the keys, a remote desktop's
//    trackpad and the deck's controls, all input.
//
//  `GlassIdlePolicy` (when idle chrome hides) moved here from the Mac terminal overview's `MacOverviewIdlePolicy`.
//

import SwiftUI
import GlassConnectionUI

/// When chrome that hides by itself should: once nothing has touched it for `delay`. A screen restarts the clock on
/// every interaction, and while something holds the chrome (`canHide` false) it stays.
public struct GlassIdlePolicy: Sendable {
    public let delay: Duration
    public private(set) var lastInteraction: ContinuousClock.Instant

    public init(delay: Duration = .seconds(3), now: ContinuousClock.Instant = .now) {
        self.delay = delay
        lastInteraction = now
    }

    public mutating func interact(at now: ContinuousClock.Instant = .now) { lastInteraction = now }

    public func shouldHide(at now: ContinuousClock.Instant = .now, canHide: Bool) -> Bool {
        canHide && lastInteraction.duration(to: now) >= delay
    }
}

/// The rules for a session screen's bars that hide on their own (iPhone and iPad).
public enum GlassAutoHidingBars {
    /// How long the bars stay with nothing touched: "a couple of seconds".
    public static let delay: Duration = .seconds(2)

    /// How near the top or bottom edge a pointer must come to bring back a remote desktop's bars, in points.
    public static let edgeReach: CGFloat = 24

    /// What brings the bars back besides a tap.
    public enum Reveal: Sendable, Equatable {
        /// Any pointer movement: a terminal, a database, an editor.
        case anyPointerMove
        /// A pointer moved to the window's top or bottom edge: a remote desktop, where every other movement is the
        /// desktop's own pointer moving.
        case pointerAtEdge
    }

    /// Whether a screen's bars hide on their own: while a hardware keyboard is connected, or while an iPhone Duo stands
    /// like a laptop, its keyboard in the lower half (the owner, 2026-12-03, half folded: "the terminal top nav doesn't
    /// hide when idle for a few seconds"); never for VoiceOver or Switch Control, which reach the bars by moving through
    /// them.
    public static func applies(hardwareKeyboard: Bool, standsLikeALaptop: Bool = false, voiceOver: Bool,
                               switchControl: Bool) -> Bool {
        (hardwareKeyboard || standsLikeALaptop) && !voiceOver && !switchControl
    }

    /// Whether a pointer moved to `point` brings the bars back.
    public static func reveals(pointer point: CGPoint, in bounds: CGRect, by reveal: Reveal) -> Bool {
        switch reveal {
        case .anyPointerMove:
            return true
        case .pointerAtEdge:
            return point.y <= bounds.minY + edgeReach || point.y >= bounds.maxY - edgeReach
        }
    }

    /// Whether a touch or a pointer at `point` (window coordinates) has a say over the bars. Stood like a laptop
    /// (`foldTop`, where the fold begins), only one above the fold: below it are the keys, a remote desktop's trackpad
    /// and the deck's controls, all input, as typing is.
    public static func counts(_ point: CGPoint, foldTop: CGFloat?) -> Bool {
        foldTop.map { point.y < $0 } ?? true
    }
}

/// How the screen around a view shows its bars, for the bars a screen draws itself (`glassSessionBottomBar`).
public struct GlassBarsState: Equatable {
    /// The content takes the whole window and the bars float over it.
    public var overlay = false
    /// The bars are hidden now.
    public var hidden = false
    #if os(iOS)
    /// Where a screen's own bar says where it is, so a pointer resting on it holds the bars.
    var model: GlassAutoHidingBarsModel?
    #endif

    public init() {}

    public static func == (lhs: Self, rhs: Self) -> Bool {
        #if os(iOS)
        lhs.overlay == rhs.overlay && lhs.hidden == rhs.hidden && lhs.model === rhs.model
        #else
        lhs.overlay == rhs.overlay && lhs.hidden == rhs.hidden
        #endif
    }
}

/// A screen's content hides the status bar and the navigation bar of its own accord (a remote desktop on a Duo stood
/// like a laptop). `glassAutoHidingBars` sits outside the screen, where its own say about them overrode the screen's
/// (measured on the iPad simulator, 2026-12-01: its status bar rule beat the desktop's), so the screen says it here too.
public struct GlassScreenHidesBarsKey: PreferenceKey {
    public static let defaultValue = false
    public static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// Whether a session screen hides the status bar (`glassAutoHidingBars`, the one say about it on iPhone and iPad), told
/// to an iPhone Duo's pages so the page waiting out of sight agrees with the one shown (`GlassLibraryPages`).
public struct GlassStatusBarHiddenKey: PreferenceKey {
    public static let defaultValue = false
    public static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

public extension View {
    /// The screen's content hides the status bar and the navigation bar of its own accord, whatever
    /// `glassAutoHidingBars` outside it would show.
    func glassScreenHidesBars(_ hides: Bool) -> some View {
        preference(key: GlassScreenHidesBarsKey.self, value: hides)
    }
}

public extension EnvironmentValues {
    /// How the session screen around this view shows its bars.
    @Entry var glassBars = GlassBarsState()
    /// A screen further out already hides the bars, so one inside it leaves them to it.
    @Entry var glassBarsManaged = false
}

public extension View {
    /// The bars of a session screen on iPhone and iPad: while a hardware keyboard is connected, or an iPhone Duo stands
    /// like a laptop, the content takes the whole window and the bars float over it, hiding after two seconds with
    /// nothing touched (`GlassAutoHidingBars`).
    /// Elsewhere, and on other platforms, nothing changes.
    func glassAutoHidingBars(reveal: GlassAutoHidingBars.Reveal = .anyPointerMove) -> some View {
        #if os(iOS)
        modifier(GlassAutoHidingBarsModifier(reveal: reveal))
        #else
        self
        #endif
    }

    /// A tab's or a split view column's content inside a screen whose bars hide on their own (`glassAutoHidingBars`):
    /// it takes the whole window too, and its container's bars hide with the others. A tab view or a split view keeps
    /// its content clear of its own bars and takes their visibility from that content, not from outside it (an iPad
    /// terminal's floating tab bar stayed, and the terminal stayed below it, 2026-12-01).
    func glassAutoHidingBarsInside() -> some View {
        modifier(GlassAutoHidingBarsInside())
    }

    /// A bar along the bottom of a session screen: under the content, as it has always been, or, while the screen's
    /// bars float over the content (`glassAutoHidingBars`), floating over its bottom edge and hiding with the others.
    func glassSessionBottomBar<Bar: View>(@ViewBuilder _ bar: @escaping () -> Bar) -> some View {
        modifier(GlassSessionBottomBar(bar: bar, edge: .bottom, insetOtherwise: true))
    }

    /// A bar drawn only while the screen's bars float over the content, over its bottom edge, hiding with the others:
    /// for a screen that lays out its own bar some other way the rest of the time.
    func glassFloatingBottomBar<Bar: View>(@ViewBuilder _ bar: @escaping () -> Bar) -> some View {
        modifier(GlassSessionBottomBar(bar: bar, edge: .bottom, insetOtherwise: false))
    }

    /// A bar along the top of a session screen's content: above it, or, while the screen's bars float over the content,
    /// over its top edge, hiding with the others (a remote desktop's band on a Duo stood like a laptop, 2026-12-03).
    func glassSessionTopBar<Bar: View>(@ViewBuilder _ bar: @escaping () -> Bar) -> some View {
        modifier(GlassSessionBottomBar(bar: bar, edge: .top, insetOtherwise: true))
    }
}

private struct GlassAutoHidingBarsInside: ViewModifier {
    @Environment(\.glassBars) private var bars

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .modifier(GlassDeviceInsetsOnly.forScreen(overlay: bars.overlay, insets: bars.model?.deviceInsets))
            .toolbarVisibility(bars.hidden ? .hidden : .automatic, for: .navigationBar, .tabBar, .bottomBar)
        #else
        content
        #endif
    }
}

/// A screen's own bar at its bottom or top edge (`glassSessionBottomBar`, `glassSessionTopBar`).
private struct GlassSessionBottomBar<Bar: View>: ViewModifier {
    let bar: () -> Bar
    let edge: VerticalEdge
    let insetOtherwise: Bool
    @Environment(\.glassBars) private var bars
    @State private var id = UUID()

    // One structure whichever way the bar is drawn: branching on the mode made the content a different view each time
    // it changed, so a terminal or a remote screen was made again whenever a keyboard came or went, or a Duo folded.
    func body(content: Content) -> some View {
        content
            .overlay(alignment: edge == .top ? .top : .bottom) {
                ZStack {
                    // Taken away while hidden, not kept with accessibility switched off. Kept and shown again, a bar
                    // lost accessibility's hit test to what was behind it: at Back's centre it found the remote screen
                    // under the band (2026-12-04), and once the remote screen was below the band, the library kept
                    // under the session (2026-12-07). A finger reached Back; the test runner, and anything else that
                    // asks accessibility what is there, aimed at its corner and missed. A bar newly shown never did.
                    if bars.overlay && !bars.hidden {
                        bar()
                            #if os(iOS)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                                bars.model?.barFrames[id] = frame
                            }
                            .onDisappear { bars.model?.barFrames[id] = nil }
                            #endif
                            .accessibilityElement(children: .contain)
                            // Out towards its own edge as it goes, and back from it.
                            .transition(.opacity.combined(with: .offset(y: edge == .top ? -12 : 12)))
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: bars.hidden)
            }
            .safeAreaInset(edge: edge, spacing: 0) {
                if !bars.overlay && insetOtherwise { bar() }
            }
    }
}

#if os(iOS)
import UIKit
import UIKit.UIGestureRecognizerSubclass
import os

public extension GlassAutoHidingBars {
    /// Where the bars' events are also written: the app points it at its diagnostics file, which `devicectl` can copy
    /// off a phone, whose system log keeps none of these (2026-12-01).
    @MainActor static var record: ((String) -> Void)?
}

/// One screen's bars: whether they are hidden now, the device's own insets the content keeps clear of, and where the
/// screen's own bars are.
@MainActor @Observable
final class GlassAutoHidingBarsModel {
    var hidden = false
    /// The window's safe area with the status bar hidden: the camera housing and the home indicator, not the bars.
    var deviceInsets = UIEdgeInsets.zero
    /// The screen's own bars, in window coordinates (`glassSessionBottomBar`).
    @ObservationIgnored var barFrames: [UUID: CGRect] = [:]
    @ObservationIgnored var policy = GlassIdlePolicy(delay: GlassAutoHidingBars.delay)

    private static let logger = Logger(subsystem: "sh.glas", category: "bars")

    /// Into the system log and, where the app keeps one, the diagnostics file.
    static func note(_ line: String) {
        logger.info("\(line, privacy: .public)")
        GlassAutoHidingBars.record?(line)
    }
}

private struct GlassAutoHidingBarsModifier: ViewModifier {
    let reveal: GlassAutoHidingBars.Reveal
    @State private var model = GlassAutoHidingBarsModel()
    /// The screen hides its bars itself (`glassScreenHidesBars`).
    @State private var screenHidesBars = false
    /// An iPhone Duo's fold, read from the window: across it, the phone stands like a laptop.
    @State private var fold: GlassDeviceFold?
    @Environment(\.glassBarsManaged) private var managedFurtherOut
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl

    func body(content: Content) -> some View {
        if managedFurtherOut {
            content
        } else {
            managed(content)
        }
    }

    private func managed(_ content: Content) -> some View {
        let laptopFold = fold.flatMap { $0.isAcross ? $0 : nil }
        let active = GlassAutoHidingBars.applies(hardwareKeyboard: GlassSystemKeyboard.shared.hardwareKeyboardConnected,
                                                 standsLikeALaptop: laptopFold != nil,
                                                 voiceOver: voiceOver, switchControl: switchControl)
        let hidden = active && model.hidden
        var state = GlassBarsState()
        state.overlay = active
        state.hidden = hidden
        state.model = model
        return content
            .environment(\.glassBars, state)
            .environment(\.glassBarsManaged, true)
            // The whole window, kept clear only of the device's own insets: the bars' come and go over it.
            .modifier(GlassDeviceInsetsOnly.forScreen(overlay: active, insets: model.deviceInsets))
            .toolbarVisibility(hidden ? .hidden : .automatic, for: .tabBar, .bottomBar)
            .toolbarVisibility(hidden || screenHidesBars ? .hidden : .automatic, for: .navigationBar)
            // Hidden all the while, not only with the bars: shown, it would move the window's safe area, and the
            // content with it, on iPad.
            .statusBarHidden(active || screenHidesBars)
            .preference(key: GlassStatusBarHiddenKey.self, value: active || screenHidesBars)
            .onPreferenceChange(GlassScreenHidesBarsKey.self) { screenHidesBars = $0 }
            .persistentSystemOverlays(hidden ? .hidden : .automatic)
            .background {
                GlassAutoHidingBarsWatcher(model: model, active: active, reveal: reveal,
                                           foldTop: laptopFold?.globalFrame.minY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .glassDeviceFold($fold)
            .onChange(of: active, initial: true) { _, active in
                GlassAutoHidingBarsModel.note("""
                    bars \(active ? "hide on their own" : "stay") (hardware keyboard \
                    \(GlassSystemKeyboard.shared.hardwareKeyboardConnected), laptop \(laptopFold != nil), VoiceOver \
                    \(voiceOver), Switch Control \(switchControl))
                    """)
            }
    }
}

/// The window's `edges` taken over, kept clear only of the device's own insets there (`deviceInsets`); the other edges,
/// or all of them given no insets, keep the safe area as it was. On an iPhone on its side the camera housing's edge
/// keeps its inset and the other goes to the glass.
private struct GlassDeviceInsetsOnly: ViewModifier {
    let insets: UIEdgeInsets?
    var edges: Edge.Set = .all
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        let leftToRight = direction == .leftToRight
        func inset(_ edge: Edge.Set, _ value: CGFloat?) -> CGFloat { edges.contains(edge) ? value ?? 0 : 0 }
        return content
            .safeAreaPadding(.top, inset(.top, insets?.top))
            .safeAreaPadding(.bottom, inset(.bottom, insets?.bottom))
            .safeAreaPadding(.leading, inset(.leading, leftToRight ? insets?.left : insets?.right))
            .safeAreaPadding(.trailing, inset(.trailing, leftToRight ? insets?.right : insets?.left))
            .ignoresSafeArea(.container, edges: insets == nil ? [] : edges)
    }

    /// What a session screen takes over: every edge while its bars float (`overlay`); otherwise, on an iPhone, its
    /// sides, so a terminal on its side keeps clear of the camera only on the camera's side (the owner, 2026-12-01:
    /// "We're also still not 100% wide on iPhone", with no hardware keyboard); elsewhere none.
    static func forScreen(overlay: Bool, insets: UIEdgeInsets?) -> GlassDeviceInsetsOnly {
        if overlay { return GlassDeviceInsetsOnly(insets: insets ?? .zero) }
        guard UIDevice.current.userInterfaceIdiom == .phone else { return GlassDeviceInsetsOnly(insets: nil) }
        return GlassDeviceInsetsOnly(insets: insets ?? .zero, edges: .horizontal)
    }
}

/// Watches the screen's window for a tap or a pointer moved, without taking either from where it was going, and hides
/// the bars once nothing has touched them for `GlassAutoHidingBars.delay`.
private struct GlassAutoHidingBarsWatcher: UIViewRepresentable {
    let model: GlassAutoHidingBarsModel
    let active: Bool
    let reveal: GlassAutoHidingBars.Reveal
    /// Where an iPhone Duo's fold begins, stood like a laptop (window coordinates).
    let foldTop: CGFloat?

    func makeUIView(context: Context) -> WatcherView { WatcherView(model: model) }

    func updateUIView(_ view: WatcherView, context: Context) {
        view.reveal = reveal
        view.foldTop = foldTop
        view.active = active
    }

    static func dismantleUIView(_ view: WatcherView, coordinator: ()) { view.stop() }

    final class WatcherView: UIView, UIGestureRecognizerDelegate {
        private let model: GlassAutoHidingBarsModel
        var reveal: GlassAutoHidingBars.Reveal = .anyPointerMove
        var foldTop: CGFloat?
        /// The touch down now began above the fold, or there is none.
        private var touchCounts = true
        var active = false {
            didSet {
                guard active != oldValue else { return }
                // Shown when it starts to apply, then hidden after the delay, as after a tap.
                model.policy.interact()
                setHidden(false)
                readDeviceInsets()
            }
        }

        private weak var observedWindow: UIWindow?
        private var touches: GlassTouchObserver?
        private var hover: UIHoverGestureRecognizer?
        private var ticker: Task<Void, Never>?
        private var pointer: CGPoint?

        init(model: GlassAutoHidingBarsModel) {
            self.model = model
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            stop()
            guard let window else { return }
            observedWindow = window
            let touches = GlassTouchObserver { [weak self] down, location in self?.touched(down: down, at: location) }
            touches.delegate = self
            window.addGestureRecognizer(touches)
            self.touches = touches
            let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
            hover.delegate = self
            window.addGestureRecognizer(hover)
            self.hover = hover
            readDeviceInsets()
            model.policy.interact()
            ticker = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                    self?.tick()
                }
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            readDeviceInsets()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            readDeviceInsets()
        }

        func stop() {
            ticker?.cancel()
            ticker = nil
            if let touches { touches.view?.removeGestureRecognizer(touches) }
            if let hover { hover.view?.removeGestureRecognizer(hover) }
            touches = nil
            hover = nil
            observedWindow = nil
        }

        /// The window's own safe area: with the status bar hidden, as it is while the bars hide on their own, only the
        /// device's insets. In the first frames the window still counts the status bar, and a terminal sized to that
        /// was two rows shorter for a moment (115×76, then 115×78, on the iPad Air simulator: the window said 32 while
        /// the status bar already said hidden, and the scene said it wasn't full screen). So it is left out where it
        /// alone makes the top inset: an iPad window the screen's size has no camera housing in it, and on a phone a
        /// status bar as deep as the inset. A Face ID iPhone's housing is deeper, and its inset stays as it is.
        private func readDeviceInsets() {
            guard let window = observedWindow else { return }
            var insets = window.safeAreaInsets
            if active {
                let statusBar = window.windowScene?.statusBarManager
                if window.traitCollection.userInterfaceIdiom == .pad,
                   let screen = window.windowScene?.screen, window.bounds.size == screen.bounds.size {
                    insets.top = 0
                } else if let statusBar, !statusBar.isStatusBarHidden, statusBar.statusBarFrame.height > 0,
                          insets.top <= statusBar.statusBarFrame.height + 0.5 {
                    insets.top = 0
                }
            }
            // An iPhone on its side keeps clear of its camera housing on that side only; the other side goes to the
            // edge (the owner, 2026-12-01: "the terminal on iPhone is not left to right edge to edge. Should be dynamic
            // based on screen orientation."), with a keyboard connected or not. The safe area is the same on both.
            // The Home button's side, as UIKit names landscape, is the housing's opposite.
            // Not where an iPhone Duo keeps its vertical bar: that inset is the column for the status bar and the bar's
            // buttons, and the content went under Back with the Duo turned one way on its side (2026-12-04).
            let verticalBar = Self.verticalBarSide(of: window)
            if window.traitCollection.userInterfaceIdiom == .phone {
                switch window.windowScene?.effectiveGeometry.interfaceOrientation {
                case .landscapeLeft where verticalBar != .left: insets.left = 0
                case .landscapeRight where verticalBar != .right: insets.right = 0
                default: break
                }
            }
            if active, let side = verticalBar {
                // An iPhone Duo's vertical bar: the column iOS keeps along one side for the status bar and the
                // navigation bar's items. It comes and goes with the bars (on the owner's Duo, right 84 shown, 0
                // hidden: the terminal re-gridded 99 ↔ 108 columns at every show and hide, 2026-12-03), so while
                // the bars float it is theirs and floats with them, over the content.
                switch side {
                case .left: insets.left = 0
                case .right: insets.right = 0
                }
            }
            if active {
                // What the window keeps clear of with the bars hidden, for its size and the way it is held: what the
                // bars add to that while they show is theirs, and floats with them. An iPhone Duo stood like a laptop
                // keeps 82 points along its top while a navigation bar shows (the status bar then says it shows, two
                // points high) and none once the bars hide; the terminal re-gridded 20 ↔ 25 rows at every show and
                // hide (2026-12-03). No trait names it ahead, as the vertical bar's edge is named, so it is learnt the
                // first time the bars hide, from the latest reading while they are hidden (read again every tick, so
                // one taken mid-rotation is soon replaced).
                let geometry = Geometry(width: window.bounds.width, height: window.bounds.height,
                                        orientation: window.windowScene?.effectiveGeometry.interfaceOrientation.rawValue ?? 0)
                if model.hidden {
                    Self.insetsWithBarsHidden[geometry] = insets
                } else if let hidden = Self.insetsWithBarsHidden[geometry] {
                    insets = UIEdgeInsets(top: min(insets.top, hidden.top), left: min(insets.left, hidden.left),
                                          bottom: min(insets.bottom, hidden.bottom), right: min(insets.right, hidden.right))
                }
            }
            guard model.deviceInsets != insets else { return }
            let statusBar = window.windowScene?.statusBarManager
            GlassAutoHidingBarsModel.note("""
                device insets top \(insets.top) left \(insets.left) bottom \(insets.bottom) right \(insets.right) \
                (window \(Int(window.bounds.width))x\(Int(window.bounds.height)), orientation \
                \(window.windowScene?.effectiveGeometry.interfaceOrientation.rawValue ?? 0), vertical bar \
                \(verticalBar.map { "\($0)" } ?? "none"), safe area \(window.safeAreaInsets.top) \
                \(window.safeAreaInsets.left) \(window.safeAreaInsets.bottom) \(window.safeAreaInsets.right), status bar \
                \(statusBar?.isStatusBarHidden == true ? "hidden" : "shown") \
                \(statusBar.map { "\(Int($0.statusBarFrame.height))" } ?? "-"), hidden \(model.hidden), active \(active))
                """)
            model.deviceInsets = insets
        }

        enum Side { case left, right }

        /// A window's size and the way it is held.
        struct Geometry: Hashable {
            let width: CGFloat
            let height: CGFloat
            let orientation: Int
        }

        /// The window's insets as last read with the bars hidden, by its geometry: every screen's, for the app's life.
        private static var insetsWithBarsHidden: [Geometry: UIEdgeInsets] = [:]

        /// The side iOS keeps its vertical bar on in this window, whether or not it shows now (iOS 27.1, an iPhone
        /// Duo); nil where it never places one.
        static func verticalBarSide(of window: UIWindow) -> Side? {
            guard #available(iOS 27.1, *) else { return nil }
            let leftToRight = window.effectiveUserInterfaceLayoutDirection == .leftToRight
            switch window.traitCollection.verticalBarEdge {
            case .leading: return leftToRight ? .left : .right
            case .trailing: return leftToRight ? .right : .left
            default: return nil
            }
        }

        private func touched(down: Bool, at location: CGPoint?) {
            // Stood like a laptop, the lower half is keys and a trackpad: typing there never brings the bars back.
            if down { touchCounts = location.map { GlassAutoHidingBars.counts($0, foldTop: foldTop) } ?? true }
            guard touchCounts else { return }
            // A click on a remote desktop is the desktop's, as its pointer's movement is: only the edges bring the
            // bars back there. A finger's tap always does.
            if reveal == .pointerAtEdge, touches?.byPointer == true {
                guard let window = observedWindow, let pointer,
                      GlassAutoHidingBars.reveals(pointer: pointer, in: window.bounds, by: reveal) else { return }
            }
            model.policy.interact()
            if active { setHidden(false) }
        }

        @objc private func hovered(_ gesture: UIHoverGestureRecognizer) {
            guard let window = observedWindow else { return }
            switch gesture.state {
            case .began, .changed:
                let point = gesture.location(in: window)
                defer { pointer = point }
                // A pointer that has not moved (the window's content moved under it) is not a reason.
                guard let previous = pointer, hypot(point.x - previous.x, point.y - previous.y) >= 1 else { return }
                guard GlassAutoHidingBars.counts(point, foldTop: foldTop),
                      GlassAutoHidingBars.reveals(pointer: point, in: window.bounds, by: reveal) else { return }
                model.policy.interact()
                if active { setHidden(false) }
            default:
                pointer = nil
            }
        }

        private func tick() {
            readDeviceInsets()
            guard active else {
                setHidden(false)
                return
            }
            // A hold keeps bars on screen; it never brings hidden ones back (a drag on a remote desktop is the
            // desktop's).
            let held = !model.hidden && ((touches?.isTouching == true && touchCounts) || pointerRestsOnBar || somethingInFront)
            if held { model.policy.interact() }
            setHidden(model.policy.shouldHide(canHide: !held))
        }

        private func setHidden(_ hidden: Bool) {
            guard model.hidden != hidden else { return }
            GlassAutoHidingBarsModel.note("bars \(hidden ? "hidden" : "shown")")
            withAnimation(.easeInOut(duration: 0.25)) { model.hidden = hidden }
        }

        /// The pointer is on a bar: the window's navigation, tab or tool bars, or one the screen draws itself.
        private var pointerRestsOnBar: Bool {
            guard let pointer, let window = observedWindow, !model.hidden else { return false }
            if model.barFrames.values.contains(where: { $0.insetBy(dx: -8, dy: -8).contains(pointer) }) { return true }
            return Self.bars(in: window).contains { $0.insetBy(dx: -8, dy: -8).contains(pointer) }
        }

        /// A sheet, an alert or another screen in front of this one: the topmost presented controller's view doesn't
        /// hold this screen.
        private var somethingInFront: Bool {
            guard let window = observedWindow, var top = window.rootViewController else { return false }
            while let presented = top.presentedViewController, !presented.isBeingDismissed { top = presented }
            return !isDescendant(of: top.view)
        }

        /// The window's bars, in its coordinates. Not inside scrolling content.
        static func bars(in window: UIWindow) -> [CGRect] {
            var bars: [CGRect] = []
            func visit(_ view: UIView) {
                guard !view.isHidden, view.alpha > 0.01 else { return }
                if view is UINavigationBar || view is UITabBar || view is UIToolbar {
                    bars.append(view.convert(view.bounds, to: window))
                    return
                }
                if view is UIScrollView { return }
                view.subviews.forEach(visit)
            }
            visit(window)
            return bars
        }

        // Alongside every other gesture: watching takes nothing from them.
        func gestureRecognizer(_ gesture: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

/// Sees every touch on its window and never takes one: it never recognizes, cancels or delays anything, and says only
/// that a touch began (and where, in the window) or that the last one ended.
private final class GlassTouchObserver: UIGestureRecognizer {
    private let changed: (Bool, CGPoint?) -> Void
    private(set) var isTouching = false

    init(changed: @escaping (Bool, CGPoint?) -> Void) {
        self.changed = changed
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        name = "glass-bars-touches"
    }

    /// The last touch to begin was a pointer's click, not a finger.
    private(set) var byPointer = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        isTouching = true
        byPointer = touches.allSatisfy { $0.type == .indirectPointer }
        changed(true, touches.first.map { $0.location(in: view) })
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { ended(event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { ended(event) }

    private func ended(_ event: UIEvent) {
        let remaining = event.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled } ?? []
        guard remaining.isEmpty else { return }
        isTouching = false
        changed(false, nil)
        state = .failed
    }

    override func reset() {
        super.reset()
        if isTouching {
            isTouching = false
            changed(false, nil)
        }
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
}
#endif
