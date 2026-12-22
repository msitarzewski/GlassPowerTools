import SwiftUI
import MetalKit
import GlassConnectionUI
import GlassRDPTransport
import VNCKit

#if os(macOS)
import AppKit
struct DesktopMetalSurface: NSViewRepresentable {
    let session: DesktopSessionModel
    /// The window this surface is in (W30); nil is the desktop's own.
    var viewport: DesktopViewport?
    var inputEnabled = true
    /// A Mac has its own keyboard: no bar above one.
    var keyboardTools: AnyView?
    /// Vision Pro's: a Mac never shows a system keyboard.
    var hidesSystemKeyboard = false
    func makeNSView(context: Context) -> DesktopMTKView { DesktopMTKView(session: session, inputEnabled: inputEnabled) }
    func updateNSView(_ view: DesktopMTKView, context: Context) { view.update(session, viewport: viewport, inputEnabled: inputEnabled) }
    static func dismantleNSView(_ view: DesktopMTKView, coordinator: ()) { view.shutdown() }
}
#else
import UIKit
struct DesktopMetalSurface: UIViewRepresentable {
    let session: DesktopSessionModel
    /// The window this surface is in (W30); nil is the desktop's own.
    var viewport: DesktopViewport?
    var inputEnabled = true
    /// The window's tools, for the bar above the software keyboard (`DesktopKeyboardAccessory`).
    var keyboardTools: AnyView?
    /// Vision Pro, a hardware keyboard connected: no system keyboard as the desktop takes the keys
    /// (`GlassSystemKeyboard`). iPhone and iPad have theirs only when asked for (`wantsKeyboard`).
    var hidesSystemKeyboard = false
    #if os(visionOS)
    /// The pinches read as spatial events, for a desktop that takes no touch (D46).
    var handRouter: DesktopHandRouter?
    #endif
    func makeUIView(context: Context) -> DesktopMTKView { DesktopMTKView(session: session, inputEnabled: inputEnabled) }
    func updateUIView(_ view: DesktopMTKView, context: Context) {
        view.keyboardTools = keyboardTools
        #if os(visionOS)
        view.hidesSystemKeyboard = hidesSystemKeyboard
        view.handRouter = handRouter
        handRouter?.surface = view
        #endif
        view.update(session, viewport: viewport, inputEnabled: inputEnabled)
    }
    static func dismantleUIView(_ view: DesktopMTKView, coordinator: ()) { view.shutdown() }
}
#endif

@MainActor
final class DesktopMTKView: MTKView {
    var input: DesktopInput?
    private var renderer: DesktopMetalRenderer?
    private(set) var inputEnabled = true
    private weak var session: DesktopSessionModel?
    /// The window: its display, zoom, pan and pointer (W30). Nil is the desktop's own window.
    private weak var viewport: DesktopViewport?
    private var shown: DesktopViewport? { viewport ?? session?.primaryViewport }
    private weak var inputTransport: (any GlassDesktopTransport)?
    private var pressedKeys = Set<UInt16>()
    private var lastCapsLock: Bool?
    private var wasConnected = false
    #if os(macOS)
    private var tracking: NSTrackingArea?
    private var marked = NSAttributedString(string: "")
    private var markedSelection = NSRange(location: 0, length: 0)
    private var compositionLabel: NSTextField?
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { inputEnabled }
    override var isFlipped: Bool { true }
    #else
    private var hasInputGestures = false
    private var activeButton = GlassRDPPointerButton.left
    private var modifierState = DesktopModifierState()
    private var scrollTranslation = CGPoint.zero
    private var pinchStartZoom: Double = 1
    #if os(iOS)
    private var trackpad: TrackpadPointerController?
    /// Only the first finger down steers the pointer. UIKit reports just the touches that changed in
    /// each event, so counting them would mistake an arriving second finger for the pointing one and
    /// jump the cursor to wherever that finger landed.
    private weak var primaryTouch: UITouch?
    private var pointerMode = DesktopPointerMode.trackpad
    /// A zero-height input view keeps this the first responder for hardware keys while leaving the
    /// software keyboard hidden until it is explicitly asked for.
    private let suppressedKeyboard = UIView(frame: .zero)
    var wantsSoftwareKeyboard = false {
        didSet {
            guard wantsSoftwareKeyboard != oldValue else { return }
            reloadInputViews()
            reportKeyboardBar()
        }
    }

    /// The request for the keyboard (`DesktopSessionModel.keyboardRequests`) this view has taken the keys for; nil
    /// while none stands.
    private var keyboardRequestAnswered: Int?

    /// Takes the keys after SwiftUI's update, never inside it (rule 64), and once for each request. It took them
    /// inside every update that found it without them: each taking changed SwiftUI's focus and brought the next
    /// update, and with a terminal on an iPhone Duo's other page after the same keys the app stopped answering
    /// until iOS ended it (the owner, 2026-12-21).
    private func takeKeysNextTurn() {
        DispatchQueue.main.async { [weak self] in
            guard let self, wantsSoftwareKeyboard, inputEnabled, window != nil, !isFirstResponder else { return }
            _ = becomeFirstResponder()
        }
    }

    private func giveUpKeysNextTurn() {
        DispatchQueue.main.async { [weak self] in
            guard let self, !keepsKeysWithoutKeyboard, !wantsSoftwareKeyboard, isFirstResponder else { return }
            _ = resignFirstResponder()
        }
    }

    /// Something else has taken the keys while the keyboard was asked for here: the request is over, so the status
    /// row and its Keyboard button come back, and nothing here takes them again until it is pressed.
    private func keysTakenAway() {
        DispatchQueue.main.async { [weak self] in
            guard let self, wantsSoftwareKeyboard, inputEnabled, window != nil, !isFirstResponder,
                  let session, session.wantsKeyboard, keyboardRequestAnswered == session.keyboardRequests else { return }
            session.wantsKeyboard = false
        }
    }

    /// The keyboard's bar (`DesktopKeyboardAccessory`) is up exactly while the software keyboard is
    /// asked for and this view has the keys; the session is told so, a turn later rather than inside
    /// SwiftUI's update, and the window's status bar steps aside meanwhile (the owner, 2026-10-15,
    /// two rows of the same controls on the iPhone: "this is kind of a mess").
    private func reportKeyboardBar() {
        let shown = wantsSoftwareKeyboard && isFirstResponder && !accessoryWithheld
        DispatchQueue.main.async { [weak self] in
            guard let session = self?.session, session.keyboardAccessoryShown != shown else { return }
            session.keyboardAccessoryShown = shown
        }
    }
    #endif
    /// The window's tools, for the bar above the software keyboard (iPhone and iPad).
    var keyboardTools: AnyView? {
        didSet { updateKeyboardTools() }
    }
    private func updateKeyboardTools() {
        #if os(iOS)
        keyboardAccessory?.update(tools: keyboardTools)
        #endif
    }
    #if os(iOS)
    private var keyboardAccessory: DesktopKeyboardAccessory?
    /// Stood like a laptop, the deck below the fold has the keys (D93): no bar above the keyboard.
    private var accessoryWithheld = false
    /// Whether the surface holds the keys (for a hardware keyboard) while the software keyboard is
    /// put away. Not stood like a laptop: there the empty stand-in keyboard is laid over the lower
    /// half, where the trackpad is (D93).
    private var keepsKeysWithoutKeyboard: Bool { !accessoryWithheld }
    #endif
    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    // No suggestions row either, as a terminal has none: keys go straight to the remote machine,
    // and on an iPhone Duo stood like a laptop the row would take the strip below the fold, and its
    // taps (D93; the deck's switch could not put the keyboard away).
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartInsertDeleteType: UITextSmartInsertDeleteType = .no
    var inlinePredictionType: UITextInlinePredictionType = .no
    override var canBecomeFirstResponder: Bool { inputEnabled }
    #endif

    init(session: DesktopSessionModel, inputEnabled: Bool = true) {
        super.init(frame: .zero, device: MTLCreateSystemDefaultDevice())
        configure(session)
        setInputEnabled(inputEnabled)
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
        // Decoding a view configures its presentation; the owning representable supplies a session through update.
        setupPresentation()
    }

    private func setupPresentation() {
        if device == nil { device = MTLCreateSystemDefaultDevice() }
        colorPixelFormat = .bgra8Unorm
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        framebufferOnly = true
        isPaused = true
        enableSetNeedsDisplay = true
        #if os(macOS)
        wantsLayer = true
        layer?.isOpaque = false
        setAccessibilityLabel("Remote desktop")
        #else
        isOpaque = false
        backgroundColor = .clear
        accessibilityLabel = "Remote desktop"
        isAccessibilityElement = true
        isMultipleTouchEnabled = true
        #endif
    }

    private func configure(_ session: DesktopSessionModel) {
        self.session = session
        inputTransport = session.transport
        setupPresentation()
        input = DesktopInput(session: session.transport) { [weak session] in session?.errorMessage = $0 }
        input?.onActivity = { [weak session] in session?.noteActivity() }
        guard let device else { session.rendererError = RendererError.unavailable.localizedDescription; return }
        do {
            renderer = try DesktopMetalRenderer(device: device, pixelFormat: colorPixelFormat) { [weak session] in session?.rendererError = $0 }
            delegate = renderer
        } catch { session.rendererError = error.localizedDescription }
        #if !os(macOS)
        if !hasInputGestures {
            addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hover(_:))))
            // Two fingers on the glass.
            let scroll = UIPanGestureRecognizer(target: self, action: #selector(scrollGesture(_:)))
            scroll.minimumNumberOfTouches = 2
            scroll.maximumNumberOfTouches = 2
            addGestureRecognizer(scroll)
            // Scroll events with no touch at all: a trackpad or mouse wheel on an iPad, and a Mac's
            // trackpad driving Vision Pro. They carry zero touches, so the two-touch recognizer
            // above never saw them — a two-finger swipe on a MacBook's trackpad did not scroll the
            // remote desktop on the headset (2026-10-05). Scroll events only, no touches.
            let wheel = UIPanGestureRecognizer(target: self, action: #selector(scrollGesture(_:)))
            wheel.allowedScrollTypesMask = .all
            wheel.allowedTouchTypes = []
            addGestureRecognizer(wheel)
            // Pinch zooms this window's own image. It never touches the remote desktop, so it works
            // even on a host that cannot resize, and it runs alongside the two-finger scroll.
            // visionOS is excluded on purpose: there a pinch is the system's select gesture, so
            // claiming it here would fight every tap. That platform resizes the window instead.
            #if !os(visionOS)
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinchGesture(_:)))
            pinch.delegate = self
            addGestureRecognizer(pinch)
            #endif
            #if os(iOS)
            let secondary = UITapGestureRecognizer(target: self, action: #selector(secondaryTapGesture(_:)))
            secondary.numberOfTouchesRequired = 2
            secondary.delegate = self
            addGestureRecognizer(secondary)
            #endif
            hasInputGestures = true
        }
        #endif
    }

    func update(_ session: DesktopSessionModel, viewport: DesktopViewport? = nil, inputEnabled: Bool = true) {
        if self.session !== session { shutdown(); configure(session) }
        self.viewport = viewport
        let shown = viewport ?? session.primaryViewport
        // A display window with a connection of its own sends its input there (W38).
        let target = session.inputTransport(for: shown)
        if inputTransport !== target || session.isConnected != wasConnected {
            input?.stop()
            input = DesktopInput(session: target) { [weak session] in session?.errorMessage = $0 }
            input?.onActivity = { [weak session] in session?.noteActivity() }
            inputTransport = target
            releaseFocusState()
            wasConnected = session.isConnected
        }
        setInputEnabled(inputEnabled)
        #if os(iOS)
        if pointerMode != shown.pointerMode {
            pointerMode = shown.pointerMode
            trackpad = nil
            input?.send(.release)
        }
        wantsSoftwareKeyboard = session.wantsKeyboard && inputEnabled
        if !wantsSoftwareKeyboard { keyboardRequestAnswered = nil }
        else if keyboardRequestAnswered != session.keyboardRequests, window != nil {
            keyboardRequestAnswered = session.keyboardRequests
            takeKeysNextTurn()
        }
        if accessoryWithheld != session.keyboardAccessoryWithheld {
            accessoryWithheld = session.keyboardAccessoryWithheld
            if isFirstResponder { reloadInputViews() }
            reportKeyboardBar()
        }
        // Stood like a laptop with the keyboard put away, the keys' empty stand-in would still hold
        // the whole lower half, over the trackpad (D93): the surface lets go of the keys instead.
        if !keepsKeysWithoutKeyboard, !wantsSoftwareKeyboard, isFirstResponder { giveUpKeysNextTurn() }
        // The deck's trackpad steers the desktop's own window (D93).
        if shown.isPrimary { session.padTarget = self }
        #endif
        renderer?.frame = session.pictureFrame(for: shown)
        renderer?.region = session.pictureRegion(for: shown)
        renderer?.settings = shown.presentation
        renderer?.setWallpaper(session.wallpaperURL)
        #if os(macOS)
        if let window { Self.installChrome(in: window) }
        needsDisplay = true
        #else
        setNeedsDisplay()
        #endif
    }

    func shutdown() {
        #if os(visionOS)
        holdCheck?.cancel()
        holdCheck = nil
        hands = DesktopHandPinch()
        #endif
        setInputEnabled(false)
        input?.stop()
        input = nil
        renderer?.frame = nil
        renderer?.setWallpaper(nil)
        delegate = nil
        renderer = nil
        session = nil
        inputTransport = nil
        releaseFocusState()
    }

    private func setInputEnabled(_ enabled: Bool) {
        guard inputEnabled != enabled else { return }
        inputEnabled = enabled
        #if !os(macOS)
        isUserInteractionEnabled = enabled
        #endif
        guard !enabled else { return }
        // The queue discards unsent events and releases after any event already in flight.
        releaseFocusState()
        #if os(macOS)
        if window?.firstResponder === self { window?.makeFirstResponder(nil) }
        #else
        // After SwiftUI's update, never inside it (rule 64): it runs in one (`update`).
        guard isFirstResponder else { return }
        DispatchQueue.main.async {
            if !self.inputEnabled, self.isFirstResponder { _ = self.resignFirstResponder() }
        }
        #endif
    }

    private func releaseFocusState() {
        input?.send(.release)
        pressedKeys.removeAll()
        lastCapsLock = nil
        #if os(macOS)
        unmarkText()
        #else
        modifierState.reset()
        scrollTranslation = .zero
        activeButton = .left
        #endif
    }

    private func synchronizeCapsLock(_ enabled: Bool) {
        guard inputEnabled, session?.isConnected == true, lastCapsLock != enabled else { return }
        input?.send(.synchronize(enabled))
        lastCapsLock = enabled
    }

    private func point(_ location: CGPoint, clamp: Bool = false) -> DesktopPoint? {
        guard inputEnabled, let session, let shown, session.isConnected else { return nil }
        // Input follows this window's region, so clicks land on the display it shows: a point in a
        // display window lands inside that display's rectangle of the framebuffer (W30), or, on a
        // connection of its own, in that connection's picture of it (W38).
        let region = session.pictureRegion(for: shown)
        let mapped = DesktopCoordinates.map(x: location.x, y: location.y, viewWidth: bounds.width,
                                      viewHeight: bounds.height, desktop: region.size,
                                      origin: region.origin, clamp: clamp)
        if let mapped { session.movePointer(to: mapped, in: shown) }
        return mapped
    }

    #if os(macOS)
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { inputEnabled }
    override func hitTest(_ point: NSPoint) -> NSView? { inputEnabled ? super.hitTest(point) : nil }
    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .inVisibleRect, .mouseMoved], owner: self)
        addTrackingArea(area); tracking = area
        super.updateTrackingAreas()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        if let window { NotificationCenter.default.addObserver(self, selector: #selector(windowLostFocus(_:)), name: NSWindow.didResignKeyNotification, object: window) }
        window?.acceptsMouseMovedEvents = true
        window?.isOpaque = false
        window?.backgroundColor = .clear
        window?.titlebarAppearsTransparent = true
        if let window { Self.installChrome(in: window) }
        if window == nil { releaseFocusState() }
    }
    /// The titlebar's material, with no line down the window's leading edge: a desktop window has
    /// no sidebar, so the chrome's hairline stood at its very edge (the owner, 2026-10-17: "remove
    /// the gray line in database and desktop windows too").
    static func installChrome(in window: NSWindow) {
        GlassWindowChrome.installTitlebarMaterial(in: window)?.showsSidebarEdge = false
    }
    @objc private func windowLostFocus(_ notification: Notification) { releaseFocusState() }
    override func becomeFirstResponder() -> Bool {
        guard inputEnabled else { return false }
        let accepted = super.becomeFirstResponder()
        if accepted { synchronizeCapsLock(NSEvent.modifierFlags.contains(.capsLock)) }
        return accepted
    }
    override func resignFirstResponder() -> Bool {
        releaseFocusState()
        return super.resignFirstResponder()
    }
    override func mouseMoved(with event: NSEvent) {
        if let point = point(convert(event.locationInWindow, from: nil)) { input?.send(.move(point)) }
    }
    override func mouseDragged(with event: NSEvent) { drag(event) }
    override func rightMouseDragged(with event: NSEvent) { drag(event) }
    override func otherMouseDragged(with event: NSEvent) { drag(event) }
    private func drag(_ event: NSEvent) {
        if let point = point(convert(event.locationInWindow, from: nil), clamp: true) { input?.send(.move(point)) }
    }
    override func mouseDown(with event: NSEvent) { guard inputEnabled else { return }; window?.makeFirstResponder(self); button(.left, true, event) }
    override func mouseUp(with event: NSEvent) { button(.left, false, event) }
    override func rightMouseDown(with event: NSEvent) { guard inputEnabled else { return }; window?.makeFirstResponder(self); button(.right, true, event) }
    override func rightMouseUp(with event: NSEvent) { button(.right, false, event) }
    override func otherMouseDown(with event: NSEvent) { guard inputEnabled else { return }; window?.makeFirstResponder(self); button(otherButton(event), true, event) }
    override func otherMouseUp(with event: NSEvent) { button(otherButton(event), false, event) }
    private func otherButton(_ event: NSEvent) -> GlassRDPPointerButton { event.buttonNumber == 3 ? .back : (event.buttonNumber == 4 ? .forward : .middle) }
    private func button(_ button: GlassRDPPointerButton, _ down: Bool, _ event: NSEvent) {
        if let point = point(convert(event.locationInWindow, from: nil), clamp: !down) { input?.send(.button(button, down, point)) }
    }
    override func scrollWheel(with event: NSEvent) {
        guard let point = point(convert(event.locationInWindow, from: nil)) else { return }
        let multiplier = event.hasPreciseScrollingDeltas ? 10.0 : 120.0
        input?.send(.scroll(Int((event.scrollingDeltaY * multiplier).rounded()), Int((event.scrollingDeltaX * multiplier).rounded()), point))
    }
    override func keyDown(with event: NSEvent) {
        guard inputEnabled else { return }
        guard session?.isConnected == true else { super.keyDown(with: event); return }
        if event.keyCode == 53, event.modifierFlags.intersection([.command, .shift, .control, .option]) == [.command, .shift] {
            window?.makeFirstResponder(nil); return
        }
        synchronizeCapsLock(event.modifierFlags.contains(.capsLock))
        synchronizeMacModifiers(event.modifierFlags)
        if hasMarkedText() { interpretKeyEvents([event]); return }
        if let key = MacRDPKeyboardMapping.scancode(forKeyCode: event.keyCode), MacRDPKeyboardMapping.shouldSendScancode(for: event) {
            pressedKeys.insert(event.keyCode)
            input?.send(.key(key.code, key.isExtended, true, event.isARepeat))
        } else { interpretKeyEvents([event]) }
    }
    override func keyUp(with event: NSEvent) {
        guard inputEnabled, pressedKeys.remove(event.keyCode) != nil, let key = MacRDPKeyboardMapping.scancode(forKeyCode: event.keyCode) else { return }
        input?.send(.key(key.code, key.isExtended, false, false))
    }
    override func flagsChanged(with event: NSEvent) {
        guard inputEnabled, session?.isConnected == true else { return }
        synchronizeCapsLock(event.modifierFlags.contains(.capsLock))
        guard let key = MacRDPKeyboardMapping.modifierScancode(forKeyCode: event.keyCode) else { return }
        let down = MacRDPKeyboardMapping.modifierFlag(forKeyCode: event.keyCode).map { event.modifierFlags.contains($0) } == true
            && !pressedKeys.contains(event.keyCode)
        if down { pressedKeys.insert(event.keyCode) } else { pressedKeys.remove(event.keyCode) }
        input?.send(.key(key.code, key.isExtended, down, false))
    }
    private func synchronizeMacModifiers(_ flags: NSEvent.ModifierFlags) {
        let groups: [(NSEvent.ModifierFlags, [UInt16])] = [(.shift, [56, 60]), (.control, [59, 62]),
            (.option, [58, 61]), (.command, [55, 54])]
        for (flag, codes) in groups {
            let held = codes.filter { pressedKeys.contains($0) }
            if flags.contains(flag), held.isEmpty, let first = codes.first,
               let key = MacRDPKeyboardMapping.modifierScancode(forKeyCode: first) {
                pressedKeys.insert(first)
                input?.send(.key(key.code, key.isExtended, true, false))
            } else if !flags.contains(flag) {
                for code in held {
                    pressedKeys.remove(code)
                    if let key = MacRDPKeyboardMapping.modifierScancode(forKeyCode: code) { input?.send(.key(key.code, key.isExtended, false, false)) }
                }
            }
        }
    }
    override func doCommand(by selector: Selector) {
        guard inputEnabled, session?.isConnected == true else { return }
        if hasMarkedText() {
            if selector == #selector(NSResponder.cancelOperation(_:)) { unmarkText(); return }
            if selector == #selector(NSResponder.insertNewline(_:)) { insertText(marked, replacementRange: markedRange()); return }
        }
        let key: UInt16?
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): key = 0x1c
        case #selector(NSResponder.insertTab(_:)): key = 0x0f
        case #selector(NSResponder.deleteBackward(_:)): key = 0x0e
        case #selector(NSResponder.cancelOperation(_:)): key = 0x01
        default: key = nil
        }
        if let key { input?.send(.key(key, false, true, false)); input?.send(.key(key, false, false, false)) }
        else { super.doCommand(by: selector) }
    }
    #else
    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        #if os(iOS)
        reportKeyboardBar()
        #endif
        return accepted
    }
    override func resignFirstResponder() -> Bool {
        releaseFocusState()
        let resigned = super.resignFirstResponder()
        #if os(iOS)
        reportKeyboardBar()
        if resigned { keysTakenAway() }
        #endif
        return resigned
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: UIApplication.willResignActiveNotification, object: nil)
        if window != nil { NotificationCenter.default.addObserver(self, selector: #selector(applicationLostFocus(_:)), name: UIApplication.willResignActiveNotification, object: nil) }
        if window == nil { releaseFocusState() }
        #if os(iOS)
        // The keyboard asked for before the view was on screen.
        if window != nil, wantsSoftwareKeyboard, keyboardRequestAnswered == nil {
            keyboardRequestAnswered = session?.keyboardRequests
            takeKeysNextTurn()
        }
        #endif
    }
    @objc private func applicationLostFocus(_ notification: Notification) { releaseFocusState() }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        DesktopInputNotes.note("touch", "type=\(touch.type.rawValue) touches=\(touches.count) protocol=\(session?.connection.protocol.rawValue ?? "-")")
        #if os(iOS)
        if keepsKeysWithoutKeyboard || wantsSoftwareKeyboard { becomeFirstResponder() }
        #else
        becomeFirstResponder()
        #endif
        #if os(iOS)
        if pointerMode == .trackpad {
            let active = event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? touches.count
            guard active <= 1, primaryTouch == nil else {
                // More than one finger means a pinch or a two-finger tap, not pointing.
                endTrackpadInteraction()
                return
            }
            primaryTouch = touch
            withTrackpad { $0.began(at: touch.location(in: self), time: touch.timestamp) }
            return
        }
        #endif
        guard let point = point(touch.location(in: self)) else { return }
        #if os(iOS)
        loupeClears(finger: touch.type == .direct)
        #endif
        activeButton = event?.buttonMask.contains(.secondary) == true ? .right : .left
        input?.send(.button(activeButton, true, point))
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        #if os(iOS)
        if pointerMode == .trackpad {
            guard let primary = primaryTouch, touches.contains(primary) else { return }
            withTrackpad { $0.moved(to: primary.location(in: self), time: primary.timestamp) }
            return
        }
        #endif
        if let point = point(touch.location(in: self), clamp: true) {
            #if os(iOS)
            loupeClears(finger: touch.type == .direct)
            #endif
            input?.send(.move(point))
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard inputEnabled else { return }
        #if os(iOS)
        if pointerMode == .trackpad {
            guard let primary = primaryTouch, touches.contains(primary) else { return }
            primaryTouch = nil
            withTrackpad { $0.ended(time: primary.timestamp) }
            return
        }
        #endif
        if let touch = touches.first, let point = point(touch.location(in: self), clamp: true) { input?.send(.button(activeButton, false, point)) }
        else { input?.send(.release) }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        #if os(iOS)
        if pointerMode == .trackpad {
            if let primary = primaryTouch, touches.contains(primary) { endTrackpadInteraction() }
            return
        }
        #endif
        input?.send(.release)
    }

    #if os(iOS)
    /// The bar above the software keyboard: its keys, the arrow pad and the window's tools, only with
    /// the software keyboard, so it never covers the picture otherwise. visionOS has no accessory
    /// view; its toolbar carries the keys and the pad.
    override var inputAccessoryView: UIView? {
        guard wantsSoftwareKeyboard, !accessoryWithheld, let session else { return nil }
        if keyboardAccessory == nil {
            keyboardAccessory = DesktopKeyboardAccessory(session: session, tools: keyboardTools) { [weak session] in
                session?.wantsKeyboard = false
            }
        }
        return keyboardAccessory
    }
    #endif

    /// The modifiers armed in the Keys menu go down before a key typed on the software keyboard and
    /// up after it.
    fileprivate func typed(_ send: (DesktopInput) -> Void) {
        guard let input else { return }
        let held = session?.takeArmedModifiers() ?? []
        for modifier in held { input.send(.key(modifier.scancode, modifier.extended, true, false)) }
        send(input)
        for modifier in held.reversed() { input.send(.key(modifier.scancode, modifier.extended, false, false)) }
    }

    fileprivate var hasArmedModifiers: Bool { session?.armedModifiers.isEmpty == false }

    #if os(visionOS)
    // MARK: Pinches on a desktop that takes no touch (D46)

    weak var handRouter: DesktopHandRouter?
    private var hands = DesktopHandPinch()
    private var holdCheck: Task<Void, Never>?
    /// The spatial events' clock less the system's, so the hold check can be timed on theirs.
    private var handClockOffset: TimeInterval = 0
    private var handSource = "hand"

    func handBegan(at location: CGPoint, time: TimeInterval, source: DesktopHandPinch.Source) {
        guard inputEnabled, session?.isConnected == true else { return }
        becomeFirstResponder()
        handClockOffset = time - ProcessInfo.processInfo.systemUptime
        switch source {
        case .pointer: handSource = "pointer"
        case .hand(let toward): handSource = toward ? "hand palm=toward" : "hand palm=away"
        }
        perform(hands.began(at: location, time: time, source: source))
        holdCheck?.cancel()
        guard hands.awaitsHold else { return }
        holdCheck = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(DesktopHandPinch.hold))
            guard !Task.isCancelled, let self else { return }
            self.perform(self.hands.tick(time: ProcessInfo.processInfo.systemUptime + self.handClockOffset))
        }
    }

    func handMoved(to location: CGPoint, time: TimeInterval) {
        perform(hands.moved(to: location, time: time))
    }

    func handEnded(at location: CGPoint, time: TimeInterval) {
        holdCheck?.cancel()
        let mode = hands.mode
        perform(hands.ended(at: location, time: time))
        let name: String = switch mode {
        case .undecided: "click"
        case .scrolling: "scroll"
        case .dragging: "drag"
        case .rightClicked: "right-click"
        case .pointer: "press"
        case .idle: "none"
        }
        DesktopInputNotes.note("pinch-\(name)", "source=\(handSource) protocol=\(session?.connection.protocol.rawValue ?? "-")")
    }

    func handCancelled() {
        holdCheck?.cancel()
        perform(hands.cancelled())
    }

    private func perform(_ actions: [DesktopHandPinch.Action]) {
        for action in actions {
            switch action {
            case .click(let location), .rightClick(let location):
                guard let point = point(location, clamp: true) else { continue }
                let button: GlassRDPPointerButton = if case .rightClick = action { .right } else { .left }
                input?.send(.button(button, true, point))
                input?.send(.button(button, false, point))
            case .press(let location):
                guard let point = point(location, clamp: true) else { continue }
                input?.send(.button(.left, true, point))
            case .move(let location):
                if let point = point(location, clamp: true) { input?.send(.move(point)) }
            case .release(let location):
                if let point = point(location, clamp: true) { input?.send(.button(.left, false, point)) }
                else { input?.send(.release) }
            case .scroll(let dx, let dy, let location):
                // The content follows the hand: as a two-finger scroll on the glass, ten units a point.
                guard let point = point(location, clamp: true) else { continue }
                input?.send(.scroll(Int((dy * 10).rounded()), Int((dx * 10).rounded()), point))
            case .cancel:
                input?.send(.release)
            }
        }
    }

    /// An empty keyboard in place of the system's, while a hardware keyboard is connected: a touch on the
    /// desktop takes the keys and brought visionOS's small keyboard up by the window each time (the owner,
    /// 2026-11-05: "hide the mini keyboard"). Dictation and emoji are in the Keys menu's Type Text….
    private let noSystemKeyboard = UIView(frame: .zero)
    var hidesSystemKeyboard = false {
        didSet {
            guard hidesSystemKeyboard != oldValue else { return }
            if isFirstResponder { reloadInputViews() }
        }
    }
    override var inputView: UIView? { hidesSystemKeyboard ? noSystemKeyboard : nil }
    #endif

    #if os(iOS)
    override var inputView: UIView? { wantsSoftwareKeyboard ? nil : suppressedKeyboard }

    /// Whether a finger is on the pointer, so the lens keeps clear of it (Direct Touch), or not (a connected mouse).
    private func loupeClears(finger: Bool) {
        if let session, session.loupeClearsFinger != finger { session.loupeClearsFinger = finger }
    }

    /// Drops the pointing finger and releases anything it was dragging.
    private func endTrackpadInteraction() {
        guard primaryTouch != nil || trackpad?.isDragging == true else { return }
        primaryTouch = nil
        withTrackpad { $0.cancelled() }
    }

    @objc private func secondaryTapGesture(_ gesture: UITapGestureRecognizer) {
        guard inputEnabled, pointerMode == .trackpad, gesture.state == .ended else { return }
        withTrackpad { $0.secondaryTap() }
    }

    /// The controller is a value type, so it is mutated in place here and stored back. Reading a copy
    /// and mutating that would silently discard the cursor position.
    @discardableResult
    private func withTrackpad(_ body: (inout TrackpadPointerController) -> [TrackpadAction]) -> [TrackpadAction] {
        let region = session.flatMap { session in shown.map { session.pictureRegion(for: $0) } } ?? .whole(width: 1, height: 1)
        if trackpad == nil {
            trackpad = TrackpadPointerController(region: region, viewSize: bounds.size,
                                                 position: session.flatMap { session in shown.flatMap { session.pointerInPicture(for: $0) } })
        }
        guard var controller = trackpad else { return [] }
        if let session, session.loupeClearsFinger { session.loupeClearsFinger = false }
        controller.update(region: region, viewSize: bounds.size)
        let actions = body(&controller)
        trackpad = controller
        apply(actions, at: controller.position)
        return actions
    }

    // MARK: The trackpad below an iPhone Duo's fold (D93)
    //
    // A finger on the deck's trackpad steers this window's pointer exactly as a finger on the
    // picture does in Trackpad mode: the same controller, so the cursor carries on from where it is,
    // and the same taps, drags and acceleration. Each returns whether it clicked, for the haptic.

    @discardableResult
    func padBegan(at point: CGPoint, time: TimeInterval) -> Bool {
        guard inputEnabled else { return false }
        return Self.clicks(withTrackpad { $0.began(at: point, time: time) })
    }

    @discardableResult
    func padMoved(to point: CGPoint, time: TimeInterval) -> Bool {
        guard inputEnabled else { return false }
        return Self.clicks(withTrackpad { $0.moved(to: point, time: time) })
    }

    @discardableResult
    func padEnded(time: TimeInterval) -> Bool {
        guard inputEnabled else { return false }
        return Self.clicks(withTrackpad { $0.ended(time: time) })
    }

    func padCancelled() {
        guard inputEnabled else { return }
        withTrackpad { $0.cancelled() }
    }

    @discardableResult
    func padSecondaryTap() -> Bool {
        guard inputEnabled else { return false }
        return Self.clicks(withTrackpad { $0.secondaryTap() })
    }

    /// Two fingers on the pad scroll where the pointer is, as two fingers on the picture do.
    func padScroll(by delta: CGPoint) {
        guard inputEnabled, let input else { return }
        withTrackpad { _ in [] }
        guard let position = trackpad?.position else { return }
        input.send(.scroll(Int((delta.y * 10).rounded()), Int((delta.x * 10).rounded()), position))
    }

    private static func clicks(_ actions: [TrackpadAction]) -> Bool {
        actions.contains { if case .press = $0 { true } else { false } }
    }

    private func apply(_ actions: [TrackpadAction], at position: DesktopPoint) {
        for action in actions {
            switch action {
            case .move(let point):
                if let shown { session?.movePointer(to: point, in: shown) }
                input?.send(.move(point))
            case .press(let button):
                input?.send(.button(button == .right ? .right : .left, true, position))
            case .release(let button):
                input?.send(.button(button == .right ? .right : .left, false, position))
            }
        }
    }
    #endif
    @objc private func hover(_ gesture: UIHoverGestureRecognizer) {
        #if os(visionOS)
        // A trackpad's pointer: its presses come to UIKit with their buttons while it is here.
        switch gesture.state {
        case .began, .changed: handRouter?.pointerSeen()
        case .ended, .cancelled, .failed: handRouter?.pointerLeft()
        default: break
        }
        #endif
        if let point = point(gesture.location(in: self)) {
            #if os(iOS)
            loupeClears(finger: false)
            #endif
            input?.send(.move(point))
        }
    }
    @objc private func scrollGesture(_ gesture: UIPanGestureRecognizer) {
        guard inputEnabled else { return }
        if gesture.state == .began {
            input?.send(.release); scrollTranslation = .zero
            DesktopInputNotes.note("scroll", "touches=\(gesture.numberOfTouches) protocol=\(session?.connection.protocol.rawValue ?? "-")")
        }
        let current = gesture.translation(in: self)
        let delta = CGPoint(x: current.x - scrollTranslation.x, y: current.y - scrollTranslation.y)
        scrollTranslation = current
        guard gesture.state == .began || gesture.state == .changed else { return }
        // While the image is zoomed in, two fingers move the view instead of scrolling the desktop,
        // because otherwise the parts outside the window would be unreachable.
        if let shown, shown.presentation.zoom > 1 {
            let panned = PresentationSettings.clampedPan(x: shown.presentation.panX + delta.x,
                                                         y: shown.presentation.panY + delta.y,
                                                         zoom: shown.presentation.zoom, viewport: bounds.size)
            shown.presentation.panX = panned.x
            shown.presentation.panY = panned.y
            return
        }
        guard let point = point(gesture.location(in: self), clamp: true) else { return }
        input?.send(.scroll(Int((delta.y * 10).rounded()), Int((delta.x * 10).rounded()), point))
    }

    #if !os(visionOS)
    @objc private func pinchGesture(_ gesture: UIPinchGestureRecognizer) {
        guard inputEnabled, let shown else { return }
        switch gesture.state {
        case .began:
            #if os(iOS)
            endTrackpadInteraction()
            #endif
            input?.send(.release)
            pinchStartZoom = shown.presentation.zoom
        case .changed:
            let candidate = pinchStartZoom * Double(gesture.scale)
            let bounded = min(DesktopZoomLimits.maximum, max(DesktopZoomLimits.minimum, candidate))
            // Settle on 100% so an exact one-to-one image is reachable with fingers.
            shown.presentation.zoom = abs(bounded - 1) < 0.02 ? 1 : bounded
            let panned = PresentationSettings.clampedPan(x: shown.presentation.panX, y: shown.presentation.panY,
                                                         zoom: shown.presentation.zoom, viewport: bounds.size)
            shown.presentation.panX = panned.x
            shown.presentation.panY = panned.y
        default:
            break
        }
    }
    #endif

    private func synchronizeUIKitModifiers(_ flags: UIKeyModifierFlags, changedUsage: Int, isDown: Bool) {
        synchronizeCapsLock(flags.contains(.alphaShift))
        for (key, down) in modifierState.update(shift: flags.contains(.shift), control: flags.contains(.control),
            alternate: flags.contains(.alternate), command: flags.contains(.command), changedUsage: changedUsage, isDown: isDown) {
            input?.send(.key(key.scancode, key.extended, down, false))
        }
    }
    // MARK: Arrow keys

    /// **The arrow keys as key commands that come before the system's own use of them** (the owner on
    /// a Vision Pro running visionOS 27.2, 2026-10-11: "couldn't use arrow keys" in a terminal or a
    /// desktop, while Mac Virtual Display took them). A press reaches `pressesBegan` only after the
    /// system has passed on it, and visionOS uses arrows for its own navigation; a key command with
    /// priority over system behaviour is offered the press first, as the terminal's F10 and F12 are.
    /// Every combination of Shift, Control, Option and Command, since a key command matches its
    /// modifiers exactly; those keys themselves still arrive through `pressesBegan`. The arrow goes
    /// as a press and a release, again each time the key repeats.
    override var keyCommands: [UIKeyCommand]? {
        var commands = super.keyCommands ?? []
        commands += Self.arrowCommands
        return commands
    }

    private static let arrowCommands: [UIKeyCommand] = {
        let modifiers: [UIKeyModifierFlags] = [.shift, .control, .alternate, .command]
        let combinations = (0..<16).map { bits in
            modifiers.enumerated().reduce(into: UIKeyModifierFlags()) { flags, entry in
                if bits & (1 << entry.offset) != 0 { flags.insert(entry.element) }
            }
        }
        return DesktopArrowKeys.inputs.flatMap { input in
            combinations.map { flags in
                let command = UIKeyCommand(input: input, modifierFlags: flags, action: #selector(DesktopMTKView.sendArrow(_:)))
                command.wantsPriorityOverSystemBehavior = true
                return command
            }
        }
    }()

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(sendArrow(_:)) { return inputEnabled && session?.isConnected == true }
        return super.canPerformAction(action, withSender: sender)
    }

    @objc private func sendArrow(_ command: UIKeyCommand) {
        guard inputEnabled, session?.isConnected == true, let input = command.input,
              let usage = DesktopArrowKeys.usage(for: input), let code = DesktopKeyboard.key(hidUsage: usage) else { return }
        DesktopArrowKeys.note(path: "command")
        synchronizeUIKitModifiers(command.modifierFlags, changedUsage: usage, isDown: true)
        self.input?.send(.key(code.scancode, code.extended, true, false))
        self.input?.send(.key(code.scancode, code.extended, false, false))
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard inputEnabled else { super.pressesBegan(presses, with: event); return }
        guard session?.isConnected == true else { super.pressesBegan(presses, with: event); return }
        var unhandled = Set<UIPress>()
        for press in presses {
            guard let key = press.key else { unhandled.insert(press); continue }
            let usage = key.keyCode.rawValue
            if DesktopArrowKeys.usages.contains(usage) { DesktopArrowKeys.note(path: "presses") }
            synchronizeUIKitModifiers(key.modifierFlags, changedUsage: usage, isDown: true)
            if (224...231).contains(usage) || usage == 57 { continue }
            let special = usage >= 58 || [40,41,42,43].contains(usage)
            let shortcut = !key.modifierFlags.intersection([.command, .control, .alternate]).isEmpty
            if usage == 41, key.modifierFlags.intersection([.command, .shift, .control, .alternate]) == [.command, .shift] { _ = resignFirstResponder(); continue }
            if (special || shortcut), let code = DesktopKeyboard.key(hidUsage: usage) {
                let repeated = !pressedKeys.insert(UInt16(usage)).inserted
                input?.send(.key(code.scancode, code.extended, true, repeated))
            } else { unhandled.insert(press) }
        }
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard inputEnabled else { super.pressesEnded(presses, with: event); return }
        var unhandled = Set<UIPress>()
        for press in presses {
            if let key = press.key {
                synchronizeUIKitModifiers(key.modifierFlags, changedUsage: key.keyCode.rawValue, isDown: false)
                if (224...231).contains(key.keyCode.rawValue) || key.keyCode.rawValue == 57 { continue }
            }
            if let key = press.key, pressedKeys.remove(UInt16(key.keyCode.rawValue)) != nil,
               let code = DesktopKeyboard.key(hidUsage: key.keyCode.rawValue) {
                input?.send(.key(code.scancode, code.extended, false, false))
            } else { unhandled.insert(press) }
        }
        if !unhandled.isEmpty { super.pressesEnded(unhandled, with: event) }
    }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        releaseFocusState()
        super.pressesCancelled(presses, with: event)
    }
    #endif
}

#if os(macOS)
extension DesktopMTKView: @MainActor NSTextInputClient {
    func insertText(_ string: Any, replacementRange: NSRange) {
        guard inputEnabled, session?.isConnected == true else { return }
        let text = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
        unmarkText()
        if !text.isEmpty { input?.send(.text(text)) }
    }
    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        guard inputEnabled, session?.isConnected == true else { return }
        marked = (string as? NSAttributedString) ?? NSAttributedString(string: string as? String ?? "")
        let location = min(marked.length, selectedRange.location == NSNotFound ? marked.length : selectedRange.location)
        markedSelection = NSRange(location: location, length: min(selectedRange.length, marked.length - location))
        let label = compositionLabel ?? NSTextField(labelWithString: "")
        if compositionLabel == nil { addSubview(label); compositionLabel = label }
        label.drawsBackground = true
        label.backgroundColor = .textBackgroundColor
        label.attributedStringValue = marked
        label.sizeToFit()
        label.frame.origin = CGPoint(x: max(0, min(bounds.width - label.frame.width, bounds.midX)), y: bounds.midY)
        label.isHidden = marked.length == 0
    }
    func unmarkText() { marked = NSAttributedString(string: ""); markedSelection = NSRange(location: 0, length: 0); compositionLabel?.isHidden = true }
    func selectedRange() -> NSRange { markedSelection }
    func markedRange() -> NSRange { marked.length == 0 ? NSRange(location: NSNotFound, length: 0) : NSRange(location: 0, length: marked.length) }
    func hasMarkedText() -> Bool { marked.length > 0 }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [.underlineStyle, .markedClauseSegment] }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? {
        guard hasMarkedText(), range.location < marked.length else { return nil }
        let result = NSIntersectionRange(range, NSRange(location: 0, length: marked.length))
        actualRange?.pointee = result
        return marked.attributedSubstring(from: result)
    }
    func characterIndex(for point: NSPoint) -> Int { NSNotFound } // The remote bitmap has no local document indices.
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        actualRange?.pointee = markedRange()
        let local = NSRect(x: bounds.midX, y: bounds.midY, width: 1, height: 20)
        return window?.convertToScreen(convert(local, to: nil)) ?? local
    }
}
#else
extension DesktopMTKView: UIKeyInput {
    var hasText: Bool { true } // Backspace remains available even though the remote document is not locally inspectable.
    func insertText(_ text: String) {
        guard inputEnabled, session?.isConnected == true else { return }
        #if os(iOS)
        if wantsSoftwareKeyboard { session?.loupeTyped() }
        #endif
        let named: DesktopKey? = text == "\n" ? DesktopKey(0x1c) : text == "\t" ? DesktopKey(0x0f) : nil
        // With a modifier armed, a letter or digit goes as its key, so Command-C is a shortcut and not
        // a C typed with Command held, which a Windows server would not take as one.
        let key = named ?? (hasArmedModifiers ? DesktopKeyboard.key(character: text) : nil)
        typed { input in
            if let key {
                input.send(.key(key.scancode, key.extended, true, false)); input.send(.key(key.scancode, key.extended, false, false))
            } else {
                input.send(.text(text))
            }
        }
    }
    func deleteBackward() {
        guard inputEnabled, session?.isConnected == true else { return }
        #if os(iOS)
        if wantsSoftwareKeyboard { session?.loupeTyped() }
        #endif
        typed { input in input.send(.key(0x0e, false, true, false)); input.send(.key(0x0e, false, false, false)) }
    }
}
#endif

#if !os(macOS)
extension DesktopMTKView: UIGestureRecognizerDelegate {
    /// Pinch and the two-finger drag share the same touches, so both must be allowed to run.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
#endif

#if !os(macOS)
/// The arrow keys' inputs and HID usages, and a note in the screen-sharing log of which way the first
/// few reached a desktop: as key commands, or as presses the system passed on.
enum DesktopArrowKeys {
    static let inputs = [UIKeyCommand.inputUpArrow, UIKeyCommand.inputDownArrow, UIKeyCommand.inputLeftArrow, UIKeyCommand.inputRightArrow]
    /// Right, left, down, up (HID usages 79–82).
    static let usages = 79...82

    static func usage(for input: String) -> Int? {
        switch input {
        case UIKeyCommand.inputRightArrow: 79
        case UIKeyCommand.inputLeftArrow: 80
        case UIKeyCommand.inputDownArrow: 81
        case UIKeyCommand.inputUpArrow: 82
        default: nil
        }
    }

    @MainActor private static var noted: [String: Int] = [:]

    @MainActor static func note(path: String) {
        let count = noted[path, default: 0] + 1
        noted[path] = count
        if count <= 3 { VNCDiagnostics.record(category: "keys", "event=arrow-key path=\(path) count=\(count)") }
    }
}
#endif

/// What a pinch, a drag or a scroll arrived as, the first few of each kind a run, in the
/// screen-sharing log (the owner, 2026-10-11: a pinch-drag scrolls an RDP desktop and not a Mac's).
enum DesktopInputNotes {
    @MainActor private static var counts: [String: Int] = [:]

    @MainActor static func note(_ kind: String, _ detail: String) {
        let count = counts[kind, default: 0] + 1
        counts[kind] = count
        if count <= 5 { VNCDiagnostics.record(category: "input", "event=input kind=\(kind) \(detail)") }
    }
}
