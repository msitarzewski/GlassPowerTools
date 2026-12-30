//
//  TerminalWindowView.swift
//  glas.sh
//
//  Main terminal window with visionOS glass design and ornaments
//

import SwiftUI
import GlassLayers
import GlassConnectionUI
import GlassShell
import GlassEditorCore
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
import Combine
#endif
import GlassTerminalEmulator

struct TerminalFontActions {
    let increase: () -> Void
    let decrease: () -> Void
    let reset: () -> Void
}

private struct TerminalFontActionsKey: FocusedValueKey {
    typealias Value = TerminalFontActions
}

extension FocusedValues {
    var terminalFontActions: TerminalFontActions? {
        get { self[TerminalFontActionsKey.self] }
        set { self[TerminalFontActionsKey.self] = newValue }
    }
}

enum TerminalNewTerminalRoute: Equatable {
    case connections
    case macTab

    static var platformDefault: Self {
        #if os(macOS)
        .macTab
        #else
        .connections
        #endif
    }

    var accessibilityLabel: String {
        switch self {
        case .connections: "New Terminal"
        case .macTab: "New Terminal Tab"
        }
    }

    func perform(openConnections: () -> Void, openMacTab: () -> Void) {
        switch self {
        case .connections: openConnections()
        case .macTab: openMacTab()
        }
    }
}

struct TerminalWindowView: View {
    #if os(visionOS)
    @Environment(\.visionTerminalPresentation) private var visionPresentation
    /// Whether the window shows its sidebar, with two or more terminals in it; nil with one.
    @Environment(\.visionTerminalSidebar) private var visionSidebar
    #endif
    @Bindable var session: TerminalSession
    /// Standalone terminal windows own their session. An app-level workspace or
    /// workgroup retains ownership so view identity and tab moves cannot disconnect SSH.
    var ownsSessionLifecycle = true
    /// Native workgroup tabs provide connection identity. Standalone visionOS
    /// terminal windows keep the per-connection ornament.
    var showsConnectionOrnament = true
    /// A workgroup can retain several terminal views so their emulator state is
    /// preserved. Only the selected view may own keyboard focus.
    var isTerminalActive = true
    /// Split workspaces retain pane separation; a single terminal uses the
    /// square edge-to-edge canvas provided by the native window. This value is
    /// harmless on other platforms and keeps the shared initializer portable.
    var showsMacPaneChrome = false
    /// Find, Find Next and Find Previous from the menu bar, for this pane; each new nonce is one
    /// command. The bar's state stays in this view.
    var externalFindRequest: TerminalFindRequest = .none
    /// Embedded workspaces provide their own tab launcher. Standalone windows
    /// use their platform's default terminal-launch route.
    var onNewTerminalTab: (() -> Void)? = nil
    /// The + held: a terminal on a saved server opened in this window, new or attached to a running
    /// tmux session (`TerminalNewTabMenu`). Nil leaves the + a button.
    var onOpenTerminal: (@MainActor (ServerConfiguration, TerminalTmuxAttachment?) -> Void)? = nil
    /// Embedded workspaces retain their own window and pane topology when an
    /// SSH session ends. The owner removes the live session and presents retry
    /// state instead of allowing this view to dismiss the workspace window.
    var onSessionRequestedClose: (() -> Void)? = nil
    /// A successful remote shell exit completes the pane instead of presenting
    /// the retry state reserved for disconnect actions and connection failures.
    var onSessionEndedCleanly: (() -> Void)? = nil
    /// The remote shell's title and directory, as they change — a Mac tab is named by them.
    var onTerminalContextChange: ((_ title: String?, _ directory: String?) -> Void)? = nil
    @Environment(SessionManager.self) private var sessionManager
    @Environment(SettingsManager.self) private var settingsManager
    /// For Open in Editor: the composition root's way to the editor. Optional, as in a window
    /// without one the item is simply not offered.
    @Environment(GlassTerminalRuntime.self) private var terminalRuntime: GlassTerminalRuntime?
    #if os(iOS)
    @Environment(IOSAppRouter.self) private var iOSRouter
    #endif
    #if !os(macOS)
    /// W15: a tab dragged onto this terminal moves into its window.
    @Environment(\.terminalTabDrop) private var terminalTabDrop
    /// W20, W22: the workgroup this terminal is drawn in, whose settings This Window edits.
    @Environment(\.terminalWorkgroupID) private var workgroupID
    /// W26: that workgroup's moves, for the tools menu and, on Vision Pro, the title.
    @Environment(\.terminalTabMoving) private var tabMoving
    #else
    /// W20, W22: the Mac terminal window this pane is in, whose settings This Window edits.
    @Environment(MacWorkspaceWindowController.self) private var macWindow: MacWorkspaceWindowController?
    /// Split Right and Split Down, for the tools menu.
    @Environment(\.macPaneSplit) private var paneSplit
    #endif
    /// W22: the settings of the window this terminal is in, which it draws and behaves with.
    @Environment(\.glassWindowOverrides) private var windowSettings
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var find = TerminalFindController()
    /// A link to a 3D model, opened in 3D here (D78).
    @State private var modelLinks = TerminalModelLinkOpener()
    @State private var showingTerminalSettings = false
    #if os(iOS)
    @State private var softwareKeyboardVisible = false
    /// Where an iPhone Duo's fold crosses the terminal, while it is partly folded (2026-10-21).
    @State private var deviceFold: GlassDeviceFold?
    /// The window's tabs, for the deck below the fold (D93).
    @Environment(\.terminalFoldTabs) private var foldTabs
    /// The terminal's stack on the screen, to lay it out against the fold.
    @State private var stackFrame = CGRect.zero
    #endif
    @State private var showingCloseConfirmation = false
    @State private var showVisualBell = false
    @State private var showingSnippetPicker = false
    @State private var showingAIAssistant = false
    /// The directory given to the assistant, asked for when it opens (tmux keeps it to itself).
    @State private var aiAssistantDirectory: String?
    @State private var showingErrorCard = false
    @State private var aiAssistant = AIAssistant()
    @ObservedObject private var terminalHostModel: SwiftTermHostModel
    @State private var errorCheckTask: Task<Void, Never>?
    @State private var terminalAudioManager = TerminalAudioManager()
    @State private var notificationManager = NotificationManager()
    @State private var isImmersiveFocusActive = false
    @State private var showingRecordings = false
    @State private var recordings: [SessionRecording] = []
    @State private var recordingPendingDeletion: SessionRecording?
    @State private var recordingDeletionError: String?
    @State private var showingRecordingConsent = false
    #if os(macOS)
    @State private var macTerminalWindow: NSWindow?
    @State private var isMacFullScreen = false
    @State private var macInitialGeometryFitAttempts = 0
    #endif
    /// The terminal's own area, which under Scale keeps the grid's shape (D75).
    @State private var terminalCanvasSize = CGSize.zero
    @Environment(\.openWindow) private var openWindow
    #if os(visionOS)
    @Environment(\.openImmersiveSpace) private var openImmersiveSpace
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace
    #endif
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    /// The window shrunk into its orb, or on its way to the dock.
    @Environment(\.glassWindowOutOfSight) private var windowOutOfSight
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.colorScheme) private var systemColorScheme
    /// Whether the screen's bars float over the terminal and hide on their own (`glassAutoHidingBars`).
    @Environment(\.glassBars) private var bars
    #endif

    init(
        session: TerminalSession,
        ownsSessionLifecycle: Bool = true,
        showsConnectionOrnament: Bool = true,
        isTerminalActive: Bool = true,
        showsMacPaneChrome: Bool = false,
        externalFindRequest: TerminalFindRequest = .none,
        onNewTerminalTab: (() -> Void)? = nil,
        onOpenTerminal: (@MainActor (ServerConfiguration, TerminalTmuxAttachment?) -> Void)? = nil,
        onSessionRequestedClose: (() -> Void)? = nil,
        onSessionEndedCleanly: (() -> Void)? = nil,
        onTerminalContextChange: ((_ title: String?, _ directory: String?) -> Void)? = nil
    ) {
        self.session = session
        self.ownsSessionLifecycle = ownsSessionLifecycle
        self.showsConnectionOrnament = showsConnectionOrnament
        self.isTerminalActive = isTerminalActive
        self.showsMacPaneChrome = showsMacPaneChrome
        self.externalFindRequest = externalFindRequest
        self.onNewTerminalTab = onNewTerminalTab
        self.onOpenTerminal = onOpenTerminal
        self.onSessionRequestedClose = onSessionRequestedClose
        self.onSessionEndedCleanly = onSessionEndedCleanly
        self.onTerminalContextChange = onTerminalContextChange
        _terminalHostModel = ObservedObject(wrappedValue: session.terminalHostModel)
    }
    
    var body: some View {
        #if os(visionOS)
        let _ = TerminalRefreshCounts.shared.note(.panes)
        #endif
        terminalWindowIdentity
            // The terminal in front, offered on your other devices (D72): Continue opens the same
            // machine's terminal there. Only the focused pane of a window offers itself.
            .glassHandoff(endpoint: isTerminalActive ? session.server.id : nil, title: session.server.name,
                          tmuxSession: session.tmuxSessionName)
            // The title arrives by callback rather than a published change, so a program
            // animating it does not re-render this window (2026-10-07).
            .onChange(of: terminalHostModel.currentDirectory, initial: true) { _, directory in
                onTerminalContextChange?(terminalHostModel.terminalTitle, directory)
            }
            .onAppear {
                terminalHostModel.pasteRewrite = TerminalWrappedPaste.rewrite(settings: settingsManager)
                #if !os(macOS)
                // A picture or file pasted goes up to the host, as a dropped one does (W14).
                terminalHostModel.pasteFiles = { [weak session] in
                    guard let session else { return false }
                    return TerminalRemoteDrops.shared.receive(pasted: UIPasteboard.general.itemProviders, on: session,
                                                              insert: TerminalRemoteDrops.typeIntoTerminal(of: session))
                }
                #else
                // And on a Mac's SSH pane, a picture alone on the clipboard (2026-11-06).
                terminalHostModel.pasteFiles = { [weak session] in
                    guard let session else { return false }
                    return MacTerminalPastedPicture.paste(on: session)
                }
                #endif
                guard let onTerminalContextChange else { return }
                terminalHostModel.onTerminalTitleChange = { [weak terminalHostModel] title in
                    onTerminalContextChange(title, terminalHostModel?.currentDirectory)
                }
            }
            #if os(macOS)
            // The Mac menu consumes these closure-valued focused commands; nothing else does.
            // Publishing them through the iOS TabView causes a layout update
            // loop on iOS 27. iPhone, iPad and Vision Pro use fontSizeMenu and its shortcuts.
            .focusedValue(\.terminalFontActions, isTerminalActive ? fontActions : nil)
            #endif
            .sheet(isPresented: $showingRecordings) {
                recordingsListSheet
            }
            .confirmationDialog(
                "Start Session Recording",
                isPresented: $showingRecordingConsent,
                titleVisibility: .visible
            ) {
                Button("Record Output Only") {
                    startRecording(capturesInput: false)
                }
                Button("Record Output and Keyboard Input", role: .destructive) {
                    startRecording(capturesInput: true)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Output-only is the safest default. Keyboard input may include passwords, tokens, and other secrets because remote password prompts cannot be detected reliably. This choice applies only to this recording.")
            }
    }

    @ViewBuilder
    private var terminalWindowIdentity: some View {
        #if os(macOS)
        terminalFocusTracking
            .toolbar {
                macTerminalToolbar
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) {
                updateMacFullScreenState(from: $0, isFullScreen: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) {
                updateMacFullScreenState(from: $0, isFullScreen: false)
            }
        #else
        terminalFocusTracking
        #endif
    }

    private var terminalLifecycle: some View {
        terminalPresentation
            .onAppear {
                handleTerminalAppear()
            }
            .onChange(of: settingsManager.hostKeyVerificationMode) { _, _ in
                rejectPendingHostKeyChallengeInStrictMode()
            }
            .onChange(of: session.pendingHostKeyChallenge?.fingerprintSHA256) { _, _ in
                rejectPendingHostKeyChallengeInStrictMode()
                updateTerminalFocusOwnership(
                    competingControlPresented: session.pendingHostKeyChallenge != nil
                )
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active && terminalCanOwnFocus {
                    terminalHostModel.focus()
                }
            }
            #if !os(macOS)
            // A bell rung out of sight stays on its tab, orb and card until the terminal is seen (2026-11-03).
            // In sight: the tab in front, in a window on screen, not shrunk into its orb. A Mac's tab says so for
            // all its panes (`MacWorkspaceView`), where this view's "active" is only the focused one of a split.
            .onChange(of: bellInSight, initial: true) { _, inSight in
                terminalHostModel.bellNotice.isInSight = inSight
            }
            .onDisappear { terminalHostModel.bellNotice.isInSight = false }
            #endif
            // In a tab, the terminal's manager closes it, seen or not (`SessionManager.closeEnded`).
            .onChange(of: session.closeWindowNonce) { _, _ in
                if ownsSessionLifecycle { closeTerminalAfterCleanExit() }
            }
            .modifier(TerminalScaling(model: terminalHostModel, scales: wantsScaling,
                                      holdsWindow: isTerminalActive, aspect: windowShapeAspect,
                                      canvas: terminalCanvasSize))
            .onDisappear {
                handleTerminalDisappear()
            }
            #if os(iOS)
            // As on Vision Pro: no system keyboard while a hardware keyboard types, and once one has gone, none until a
            // tap or Show Keyboard asks (the owner, 2026-12-01: "no on screen keyboard unless I ask for it").
            .onChange(of: GlassSystemKeyboard.shared.hidesSystemKeyboard, initial: true) { _, hides in
                terminalHostModel.hidesSystemKeyboard = hides
            }
            .onAppear {
                terminalHostModel.onTapWhileHoldingKeys = { GlassSystemKeyboard.shared.tappedTerminal() }
                terminalHostModel.onShowSystemKeyboard = { GlassSystemKeyboard.shared.showAnyway() }
            }
            #endif
            #if os(visionOS)
            // A hardware keyboard connected: no system keyboard floats by the terminal as it takes
            // the keys, unless asked for in the Keys menu (`GlassSystemKeyboard`, 2026-11-05).
            .onChange(of: GlassSystemKeyboard.shared.hidesSystemKeyboard, initial: true) { _, hides in
                terminalHostModel.hidesSystemKeyboard = hides
            }
            // Once a hardware keyboard has gone, a pinch on the terminal asks for the system's, in Automatic, as on
            // iPhone and iPad (2026-12-01).
            .onAppear {
                terminalHostModel.onTapWhileHoldingKeys = { GlassSystemKeyboard.shared.tappedTerminal() }
            }
            // This Window or Settings changing the environment while this window's Focus Mode is open.
            .onChange(of: focusEnvironmentID) { _, id in
                if focusModeOpen { FocusEnvironmentStage.shared.environmentID = id }
            }
            // What Focus Mode is fetching or making, or why it can't show one, on the window that opened it.
            .overlay(alignment: .top) {
                if isImmersiveFocusActive, let note = FocusEnvironmentStage.shared.note {
                    Text(note)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .glassBackgroundEffect(in: .capsule)
                        .padding(.top, 16)
                        .accessibilityIdentifier("focus-environment-note")
                }
            }
            #endif
            .onChange(of: find.isPresented) { oldValue, showing in
                handleSearchPresentationChange(oldValue, showing)
            }
    }

    private var terminalFocusTracking: some View {
        terminalLifecycle
            .onChange(of: externalFindRequest) { _, request in
                guard request.nonce > 0 else { return }
                configureFind()
                withAnimation(.easeInOut(duration: 0.2)) { find.perform(request.command) }
            }
            .onChange(of: showingTerminalSettings) { _, showing in
                noteTools("settings sheet \(showing ? "asked for" : "closed")")
                updateTerminalFocusOwnership(competingControlPresented: showing)
            }
            .onChange(of: showingSnippetPicker) { _, showing in
                updateTerminalFocusOwnership(competingControlPresented: showing)
            }
            .onChange(of: showingAIAssistant) { _, showing in
                updateTerminalFocusOwnership(competingControlPresented: showing)
            }
            .onChange(of: showingRecordings) { _, showing in
                updateTerminalFocusOwnership(competingControlPresented: showing)
            }
            .onChange(of: showingRecordingConsent) { _, showing in
                updateTerminalFocusOwnership(competingControlPresented: showing)
            }
            .onChange(of: terminalHostModel.pendingPasteReview?.id) { _, requestID in
                updateTerminalFocusOwnership(competingControlPresented: requestID != nil)
            }
            .onChange(of: terminalHostModel.pendingExternalLink?.id) { _, requestID in
                updateTerminalFocusOwnership(competingControlPresented: requestID != nil)
            }
            .onChange(of: showingCloseConfirmation) { _, showing in
                updateTerminalFocusOwnership(competingControlPresented: showing)
            }
            .onChange(of: showingErrorCard) { _, showing in
                updateTerminalFocusOwnership(competingControlPresented: showing)
            }
            .onChange(of: isTerminalActive) { _, _ in
                updateTerminalFocusOwnership(competingControlPresented: !isTerminalActive)
            }
            // An iPhone Duo's waiting page, or an orb: the keys go with the window (2026-12-21).
            .onChange(of: windowOutOfSight) { _, outOfSight in
                updateTerminalFocusOwnership(competingControlPresented: outOfSight)
            }
            .onChange(of: session.state) { oldState, newState in
                handleSessionStateNotification(from: oldState, to: newState)
            }
    }

    @ViewBuilder
    private var terminalSurface: some View {
        #if os(visionOS)
        // Stage 2 layering proof: the window chrome comes from the one layering state. The canvas
        // keeps its own theme painting; the window's glass behind it is the workgroup's, drawn
        // once for the whole window (`GlassSpatialWindowGlass`).
        GlassLayeredWindow(
            showTitle: visionShowsTitle,
            showControls: isTerminalActive,
            paintsTheme: false
        ) {
            terminalContent
                .padding(Self.visionCanvasPadding(showsTitle: visionShowsTitle, showsControls: isTerminalActive))
        } title: {
            movableConnectionLabel
        } controls: {
            bottomStatusBar
        }
        // Three shapes nest from Apple's corner in (owner, 2026-10-10): the window's glass, in the
        // window's own corner; the canvas an even `visionCanvasEdgeInset` inside it; the rows an
        // even `visionRowsInset` inside that.
        #elseif os(macOS)
        terminalContent
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        #else
        // Erased, as are the canvas and both bars inside: one type nesting all of them overflowed
        // the iPhone's main-thread stack while Swift built it (2026-10-21, 0.4.495, a terminal
        // opened from Active: a segmentation fault in `terminalSurface`, deep in the runtime's
        // type decoder). Each piece's type is now built on its own. The simulator's larger stack
        // never showed it.
        ZStack(alignment: .bottom) {
            AnyView(phoneFoldLayout)
            // Under the keyboard's accessory, and the home indicator, the terminal's colour too. With a
            // hardware keyboard the accessory stands alone at the bottom of the screen, and the strip
            // the terminal gives up to it showed the page behind: white under a black terminal
            // (2026-10-12, the iPhone Duo). Every edge, not only the bottom: folded, the Duo keeps its
            // system controls on one side, and the corner where that side's inset meets the bottom's
            // stayed white (the owner's screenshot, 2026-10-13).
            .background {
                windowTheme.canvasBackgroundColor.color.ignoresSafeArea()
            }
            .glassSessionBottomBar {
                // While a hardware keyboard hides the bars on their own, the keyboard's accessory is withheld and
                // its tools float over the terminal's foot with the bars (the owner, 2026-12-01): Tools with the
                // cursor pad, and Keys, as below a Duo's fold.
                if bars.overlay && laptopFold == nil {
                    AnyView(laptopBar)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 6)
                        .environment(\.colorScheme, themeColorScheme ?? systemColorScheme)
                }
                // An iPhone on its side has no height to spare: Tools moves to the top bar instead.
                // A Duo stood like a laptop has its own bar below the fold.
                // Kept in its place, unseen, while the keyboard's own bar has the tools and the terminal lies under the
                // keyboard: its room never changes with the keyboard, so neither do its rows (2026-12-02).
                else if (slidesUnderKeyboard || !keyboardToolsShown) && !hasNoHeightToSpare && laptopFold == nil {
                AnyView(bottomStatusBar)
                    .opacity(keyboardToolsShown ? 0 : 1)
                    .allowsHitTesting(!keyboardToolsShown)
                    .accessibilityHidden(keyboardToolsShown)
                    .controlSize(.small)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    // Held like a book, beside the fold rather than on it: in the trailing half.
                    .padding(.leading, bookFold.map { max(0, $0.globalFrame.maxX - stackFrame.minX) } ?? 0)
                    // The terminal's own colour, not the system bar's: a light grey band under a
                    // dark terminal read as a separate panel (2026-10-04).
                    .background(windowTheme.canvasBackgroundColor.color)
                    .environment(\.colorScheme, themeColorScheme ?? systemColorScheme)
                }
            }
            // **Under iOS's keyboard, not shortened by it** (the owner, 2026-12-02: "On a mobile device, you can't
            // not see what you're typing", after the scaled terminal of 0.4.678 "made the text way too small"): the
            // terminal keeps its whole room's rows and columns, so neither the program nor tmux hears the keyboard,
            // and its drawing slides up just far enough to show the cursor's row
            // (`TerminalHardwareKeyContainerView`, `SwiftTermKeyboardSlide`). The bar at its foot stays put too,
            // under the keyboard. Not for a Duo stood like a laptop, nor with a hardware keyboard
            // (`slidesUnderKeyboard`): the bars floating with one have to stay above any keyboard that comes.
            .ignoresSafeArea(.keyboard, edges: slidesUnderKeyboard ? .all : [])
            // Type-ahead's chips, just above the keyboard's bar, floating over the terminal's foot: the terminal's
            // drawing slides clear of them too (`typeAheadRowHeight`) rather than being shortened, which re-gridded
            // it each time the keyboard came. Measured around the row, which is there even while the row is empty,
            // so zero is heard too.
            AnyView(VStack(spacing: 0) { TerminalTypeAheadChipRow(model: terminalHostModel) }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    terminalHostModel.typeAheadRowHeight = height
                })
        }
        .toolbar {
            if hasNoHeightToSpare && isTerminalActive && !keyboardToolsShown {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        bottomStatusBarContents(compact: true, inMenu: true)
                    } label: {
                        Label("Tools", systemImage: "wrench.and.screwdriver")
                    }
                    .accessibilityIdentifier("terminal-landscape-tools")
                }
            }
        }
        .onAppear { updateKeyboardTools() }
        .onDisappear { terminalHostModel.clearKeyboardTools() }
        .onChange(of: session.state) { _, _ in updateKeyboardTools() }
        .onChange(of: session.recorder?.isRecording) { _, _ in updateKeyboardTools() }
        .onChange(of: settingsManager.snippets.isEmpty) { _, _ in updateKeyboardTools() }
        .onChange(of: aiAssistant.isAvailable) { _, _ in updateKeyboardTools() }
        .onChange(of: isTerminalActive) { _, active in
            if active { updateKeyboardTools() }
            else { softwareKeyboardVisible = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            softwareKeyboardVisible = terminalHostModel.keyboardOverlapsHost(frame)
            // Sizes only, beside the terminal's grids in the diagnostics file (2026-12-01).
            TerminalSelectionDiagnostics.record?("""
                keyboard frame \(Int(frame.minY)) +\(Int(frame.height)) overlaps \(softwareKeyboardVisible) \
                bars \(bars.overlay ? (bars.hidden ? "floating, hidden" : "floating") : "inset")
                """)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            softwareKeyboardVisible = false
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }

    #if os(iOS)
    /// The connection label and the canvas, and on an iPhone Duo stood like a laptop, the bar below
    /// the fold. Their types are erased for the reason `terminalSurface` gives.
    private var phoneFoldLayout: some View {
        // Stood like a laptop, the terminal above the fold and the shared deck below it (D93):
        // the keyboard, which a fresh fold brings up, and the bar the keyboard's accessory holds
        // elsewhere — Tools with the cursor pad, and Keys — just under the fold.
        GlassFoldDeck(fold: $deviceFold, keyboard: GlassFoldDeckKeyboard(
            show: { if isTerminalActive { terminalHostModel.focus() } },
            hide: { if isTerminalActive { terminalHostModel.dismissInputFocus() } }),
            // With the keyboard put away, the window's tabs (`TerminalFoldTabsPanel`).
            panel: foldTabs.map { tabs in
                GlassFoldDeckPanel(title: "Tabs", systemImage: "square.on.square") { TerminalFoldTabsPanel(tabs: tabs) }
            },
            controlsColorScheme: themeColorScheme ?? systemColorScheme) {
            VStack(spacing: 0) {
            if !ownsSessionLifecycle && showsConnectionOrnament {
                connectionLabel
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial)
                Divider()
            }

            AnyView(terminalContent)
                // iOS has an opaque page behind the terminal, not spatial
                // passthrough. Match that backing to the selected terminal
                // theme so transparent dark themes never blend into white.
                .background(windowTheme.canvasBackgroundColor.color)
                .modifier(GlassWindowBackground(
                    interactive: false,
                    material: resolvedMaterial,
                    blurAmount: effectiveBlurBackground,
                    appearance: windowTheme.resolvedAppearance
                ))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } strip: {
            AnyView(laptopBar)
        }
        .glassGlobalFrame($stackFrame)
        // Withheld stood like a laptop, and while a hardware keyboard hides the bars on their own: alone at the foot of
        // the screen it took rows from the terminal and stayed when the bars hid (2026-12-01); its tools float with
        // the bars instead.
        .onChange(of: laptopFold != nil || bars.overlay, initial: true) { _, withheld in
            terminalHostModel.setKeyboardAccessoryWithheld(withheld)
        }
        // The keyboard spans the window, whichever page the terminal is on (D93).
        .onChange(of: deviceFold.map { !$0.isAcross } ?? false, initial: true) { _, book in
            terminalHostModel.setKeyboardAccessoryKeepsOffMiddle(book)
        }
    }
    #endif

    private var terminalPresentation: some View {
        terminalSurface
        .sheet(isPresented: $showingTerminalSettings) {
            terminalSettingsModal
                .onAppear { noteTools("settings sheet on screen") }
        }
        .sheet(isPresented: $showingSnippetPicker) {
            snippetPicker
        }
        .sheet(isPresented: $showingAIAssistant) {
            AIAssistantView(
                aiAssistant: aiAssistant,
                host: session.server.host,
                username: session.server.username,
                currentDirectory: aiAssistantDirectory,
                onRunCommand: { command in
                    session.sendCommand(command)
                }
            )
        }
        .sheet(item: pendingPasteReviewBinding) { request in
            TerminalPasteReviewSheet(
                request: request,
                onCancel: { terminalHostModel.resolvePendingPaste(approvedText: nil) },
                onPaste: { text in terminalHostModel.resolvePendingPaste(approvedText: text) }
            )
        }
        // D44: the first connection that finds tmux on a server asks once, for every device.
        .alert("Keep Terminals Running with tmux?", isPresented: $session.tmuxOffer) {
            Button("Turn On") { Task { await sessionManager.answerTmuxOffer(for: session, turnOn: true) } }
            Button("Not Now", role: .cancel) { Task { await sessionManager.answerTmuxOffer(for: session, turnOn: false) } }
        } message: {
            Text("\(session.server.name) has tmux. With it on, each terminal you open there runs in its own tmux session, keeps going when you disconnect, and can be picked up from Active on any device. Starts with the next terminal you open. You can change this in the server's Advanced settings.")
        }
        .alert("Close Connection?", isPresented: $showingCloseConfirmation) {
            Button("Disconnect", role: .destructive) {
                closeTerminalSession()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You have an active SSH connection to \(session.server.name).")
        }
        .alert(
            session.pendingHostKeyChallenge?.reason == .changed ? "SSH Host Key Changed" : "Trust SSH Host Key?",
            isPresented: hostTrustBinding,
            presenting: session.pendingHostKeyChallenge
        ) { challenge in
            Button(
                challenge.reason == .changed ? "Trust Changed Key & Reconnect" : "Trust & Reconnect",
                role: challenge.reason == .changed ? .destructive : nil
            ) {
                guard interactiveHostKeyTrustIsAllowed else {
                    rejectPendingHostKeyChallengeInStrictMode()
                    return
                }
                trustAndReconnect(challenge)
            }
            Button("Cancel", role: .cancel) {
                session.pendingHostKeyChallenge = nil
            }
        } message: { challenge in
            Text("\(challenge.summary)\n\nAlgorithm: \(challenge.algorithm)\nFingerprint: \(challenge.fingerprintSHA256)")
        }
        .alert(
            "Open External Link?",
            isPresented: externalLinkConfirmationBinding,
            presenting: terminalHostModel.pendingExternalLink
        ) { request in
            Button(GlassModelFile.isModelLink(request.url) ? "Open in 3D" : "Open") {
                guard let url = terminalHostModel.resolvePendingExternalLink(approved: true) else { return }
                if GlassModelFile.isModelLink(url) {
                    modelLinks.open(url)
                    return
                }
                #if canImport(UIKit)
                UIApplication.shared.open(url)
                #elseif canImport(AppKit)
                NSWorkspace.shared.open(url)
                #endif
            }
            Button("Cancel", role: .cancel) {
                _ = terminalHostModel.resolvePendingExternalLink(approved: false)
            }
        } message: { request in
            let authority = request.port.map { "\(request.normalizedHost):\($0)" }
                ?? request.normalizedHost
            Text("A remote terminal link wants to open this address.\n\nHost: \(authority)\n\nExact URL:\n\(request.exactURL)")
        }
        .modifier(TerminalModelLinkPresentation(opener: modelLinks))
    }

    private func handleTerminalAppear() {
        #if DEBUG
        // Screenshots (App/GlassDemoMode.swift): This Window, over the window it changes.
        // Once the window is on screen and its tab chosen: a sheet asked for as it first appears
        // is not presented.
        if session.demoOpensSettings {
            session.demoOpensSettings = false
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                showingTerminalSettings = true
            }
        }
        #if os(visionOS)
        // `--demo-focus <environment>`: Focus Mode open around the window, for looking at an
        // environment in the simulator ("night-sky" for `builtin.nightSky`, or an identifier).
        if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "--demo-focus"),
           ProcessInfo.processInfo.arguments.indices.contains(index + 1), !isImmersiveFocusActive {
            let asked = ProcessInfo.processInfo.arguments[index + 1]
            let id = FocusBuiltInEnvironment.allCases.first {
                $0.rawValue.lowercased() == asked.replacingOccurrences(of: "-", with: "").lowercased()
            }?.id ?? asked
            // `--demo-focus-immersed`: as Open Immersed opens it, set for this run only (not saved).
            if ProcessInfo.processInfo.arguments.contains("--demo-focus-immersed") {
                settingsManager.focusOpensImmersed = true
            }
            // `--demo-focus-then <environment>`: eight seconds after it opens, the environment changed with
            // Focus Mode open, as the moon's menu changes it: to see a change between kinds of immersion.
            let then = ProcessInfo.processInfo.arguments.firstIndex(of: "--demo-focus-then").flatMap { index in
                ProcessInfo.processInfo.arguments.indices.contains(index + 1)
                    ? ProcessInfo.processInfo.arguments[index + 1] : nil
            }.map { asked in
                FocusBuiltInEnvironment.allCases.first {
                    $0.rawValue.lowercased() == asked.replacingOccurrences(of: "-", with: "").lowercased()
                }?.id ?? asked
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                FocusEnvironmentLibrary.shared.start()
                isImmersiveFocusActive = await FocusEnvironmentStage.shared.open(id, with: openImmersiveSpace)
                if let then, isImmersiveFocusActive {
                    try? await Task.sleep(for: .seconds(8))
                    FocusEnvironmentStage.shared.environmentID = then
                }
            }
        }
        // `--demo-try-out <identifier>`: Try Out's window for one of the person's 3D environments.
        let arguments = ProcessInfo.processInfo.arguments
        // `--demo-fine-position`: Fine Position's window, once Focus Mode has opened.
        if arguments.contains("--demo-fine-position") {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                openWindow(id: FocusEnvironmentNudgeView.windowID)
            }
        }
        if let index = arguments.firstIndex(of: "--demo-try-out"), arguments.indices.contains(index + 1) {
            let id = arguments[index + 1]
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                FocusEnvironmentLibrary.shared.start()
                openWindow(id: FocusEnvironmentFitView.windowID, value: id)
            }
        }
        // `--demo-teleport x,y,z,heading°` and `--demo-walk-target x,y,z,heading°`, once a room has
        // loaded and been made somewhere to stand: what a pinch there would do, as nothing can pinch.
        for (flag, teleports) in [("--demo-teleport", true), ("--demo-walk-target", false)] {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { continue }
            let numbers = arguments[index + 1].split(separator: ",").compactMap { Float($0) }
            guard numbers.count == 4 else { continue }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(14))
                let point = SIMD3<Float>(numbers[0], numbers[1], numbers[2]), yaw = Double(numbers[3]) * .pi / 180
                if teleports {
                    FocusEnvironmentStage.shared.walking?.demoTeleport(toward: point, yaw: yaw)
                } else {
                    FocusEnvironmentStage.shared.walking?.demoShowTarget(at: point, yaw: yaw)
                }
            }
        }
        // `--demo-nudge ahead,right,turn°`: Fine Position's step and turn (a positive turn is to the
        // left), which asks nothing of what is in the way: a viewpoint past a desk no pinch can reach
        // over, as the loft's for the site's picture (2026-10-30).
        if let index = arguments.firstIndex(of: "--demo-nudge"), arguments.indices.contains(index + 1) {
            let numbers = arguments[index + 1].split(separator: ",").compactMap { Double($0) }
            if numbers.count == 3 {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(14))
                    FocusEnvironmentStage.shared.walking?.nudge(forward: numbers[0], right: numbers[1],
                                                                turn: numbers[2] * .pi / 180)
                }
            }
        }
        #endif
        #endif
        #if os(visionOS)
        // The moon's menu lists the person's own environments too.
        FocusEnvironmentLibrary.shared.start()
        #endif
        // A scheme from the Terminal Themes folder may be what this window draws with.
        TerminalSchemeLibrary.shared.start()
        rejectPendingHostKeyChallengeInStrictMode()
        updateTerminalFocusOwnership(
            competingControlPresented: session.pendingHostKeyChallenge != nil || showingErrorCard
        )
    }

    #if os(visionOS)
    /// The environment Focus Mode shows: the app's, Settings ▸ Terminal ▸ Focus Mode's, which the moon's menu chooses
    /// too (the owner, 2026-11-05: "It seems that they're attached to the window. It needs to be an app level switch").
    /// A window could keep its own until then, so bringing one back from the dock changed what surrounded him.
    private var focusEnvironmentID: String { settingsManager.focusEnvironment }

    /// Whether Focus Mode is open, whichever window or tab opened it: the app has one space. Each
    /// tab's view keeps its own `isImmersiveFocusActive`, so the moon of a tab that didn't open it
    /// read Focus Mode as closed, offered no Fine Position, and couldn't close it (the owner,
    /// 2026-11-05: "The fine tune option is not in my moon?").
    private var focusModeOpen: Bool {
        isImmersiveFocusActive || FocusEnvironmentStage.shared.isOpen
    }

    private func toggleImmersiveFocus() async {
        if focusModeOpen {
            await dismissImmersiveSpace()
            isImmersiveFocusActive = false
        } else {
            await enterImmersiveFocus()
        }
    }

    private func enterImmersiveFocus() async {
        isImmersiveFocusActive = await FocusEnvironmentStage.shared.open(focusEnvironmentID, with: openImmersiveSpace)
    }

    /// The moon's pinch-and-hold menu: the library, the app's environment checked. Choosing one makes it the app's and
    /// shows it. While Focus Mode is open, Fine Position too.
    @ViewBuilder
    private var focusEnvironmentMenu: some View {
        // As Settings lists them, under the same headings: in the room, the worlds in its place, the person's own. One
        // inline Picker drew its Sections as bare dividers on visionOS (2026-12-18), so each is a titled Section of
        // toggles, which a menu marks as a Picker marks its choice.
        ForEach(FocusEnvironment.grouped(FocusEnvironmentLibrary.shared.environments), id: \.group) { group in
            Section(group.group.title) {
                ForEach(group.environments) { environment in
                    Toggle(environment.name, isOn: Binding(get: { focusEnvironmentID == environment.id }, set: { on in
                        if on { chooseFocusEnvironment(environment.id) }
                    }))
                }
            }
        }
        if focusModeOpen {
            Divider()
            Button("Fine Position…", systemImage: "dpad") {
                openWindow(id: FocusEnvironmentNudgeView.windowID)
            }
        }
    }

    private func chooseFocusEnvironment(_ id: String) {
        settingsManager.focusEnvironment = id
        settingsManager.saveSettings()
        FocusEnvironmentStage.shared.environmentID = id
        if !focusModeOpen { Task { await enterImmersiveFocus() } }
    }
    #endif

    private func handleTerminalDisappear() {
        terminalHostModel.stopFocusMaintenance()
        // SwiftUI may temporarily remove adaptive tab content during sidebar,
        // selection, size-class, and scene transitions. Session teardown is an
        // explicit close operation owned by closeTerminalSession or the parent
        // workspace; view disappearance is never lifecycle authority.
        //
        // Focus Mode too: it is the app's, not this view's, and stays open as windows go into the dock and come back
        // (the owner, 2026-11-05: "I want that environment to persist between moving windows to and from the dock").
        // It closed here until then. It closes from any moon, or on its own once no terminal is left
        // (`FocusEnvironmentView`).
    }

    /// The bar holds the keyboard while it is open; closing it gives the terminal back. The bar
    /// itself clears the highlight, or leaves tmux's copy mode.
    private func handleSearchPresentationChange(_ oldValue: Bool, _ showing: Bool) {
        updateTerminalFocusOwnership(competingControlPresented: showing)
    }

    /// Where this terminal's finds search: tmux on the host while it is kept in tmux and
    /// connected, otherwise its own buffer. Asked again at every step.
    private func configureFind() {
        let session = session
        find.configure(model: terminalHostModel) { [weak session] in session?.tmuxFindTarget }
        configureTypeAhead()
    }

    /// Type-ahead (D102): this terminal's suggestions, from its machine's history, the snippets and the rest.
    private func configureTypeAhead() {
        let session = session
        let model = terminalHostModel
        let settingsManager = settingsManager
        let serverManager = sessionManager.serverManager
        #if DEBUG
        let history = session.demoTypeAheadHistory ?? .shared
        #else
        let history = TerminalCommandHistory.shared
        #endif
        let controller = TerminalTypeAheadController.attach(
            to: model,
            machine: session.server.id.uuidString,
            folder: { [weak session, weak model] in
                session?.tmuxPane?.directory ?? TerminalTypeAheadController.folderPath(model?.currentDirectory)
            },
            snippets: { settingsManager.snippets },
            history: history)
        // The server's folder and programs over this terminal's own connection.
        let holder = TerminalSFTPClientHolder { [weak session] in
            guard let session else { throw SSHError.notConnected }
            return try await TerminalRemoteDrops.openClient(for: session)
        }
        controller.addServerSources(servers: { serverManager.servers }, reader: TerminalRemoteFolderReader(holder: holder))
        controller.offerForCurrentLine()
    }

    #if os(visionOS)
    /// Type-ahead's chips stand under the window's toolbar ornament: this far below the window's bottom edge.
    private static let typeAheadOrnamentClearance: CGFloat = 64

    /// The terminal in front, with type-ahead on and something to offer.
    private var typeAheadChipsShown: Bool {
        isTerminalActive && terminalHostModel.offersTypeAheadChips && !terminalHostModel.typeAheadChoices.isEmpty
    }
    #endif

    /// The folder this shell reported over OSC 7 (`file://host/path`), as a path.
    private var reportedFolder: String? {
        TerminalRepository.path(fromReported: terminalHostModel.currentDirectory)
    }

    /// Opens the folder this shell is in, in Files (`TerminalSession.workingDirectory`: asked of
    /// tmux in tmux; else reported over OSC 7 or named by the prompt's title). Files starts at
    /// home when the shell doesn't say.
    private func openWorkingFolderInFiles() {
        let reported = terminalHostModel.currentDirectory
        Task { openFolderHere(await session.workingDirectory(reported: reported)) }
    }

    /// The same folder in the editor, and home when the shell doesn't say, as Files does.
    private func openWorkingFolder(in open: @escaping @MainActor (String) -> Void) {
        let reported = terminalHostModel.currentDirectory
        Task {
            var folder = await session.workingDirectory(reported: reported)
            if folder == nil { folder = await session.homeFolder() }
            if let folder { open(folder) }
        }
    }

    /// Opens the shell's folder in the editor: the machine's project that is or holds it, else the
    /// folder as a project, as Files' Open in Editor does (2026-10-20). Nil where no editor is
    /// wired in, and then not offered.
    private var openFolderInEditor: (@MainActor (String) -> Void)? {
        let serverID = session.server.id
        // The window it was opened from, for its orb (D88); a Mac's terminal window has no workgroup.
        #if os(macOS)
        let origin: String? = nil
        #else
        let origin = workgroupID.map { GlassTerminalCapability.sessionID(workgroupID: $0) }
        #endif
        if let open = terminalRuntime?.openWorkingFolderInEditor { return { open(serverID, $0, origin) } }
        guard let open = terminalRuntime?.openFolderAsProject else { return nil }
        return { open(serverID, $0) }
    }

    /// What a pinch and hold on the folder button offers (owner, 2026-10-09: "an Open in Editor
    /// option on pinch and hold on the folder icon").
    @ViewBuilder
    private var workingFolderActions: some View {
        Button("Open in Files", systemImage: "folder") { openWorkingFolderInFiles() }
        if let openFolderInEditor {
            Button("Open in Editor", systemImage: "chevron.left.forwardslash.chevron.right") {
                openWorkingFolder(in: openFolderInEditor)
            }
        }
    }

    /// Opens `directory` in the file browser; nil opens it at home.
    private func openFolderHere(_ directory: String?) {
        #if os(macOS) || os(visionOS)
        openWindow(id: "sftp", value: SFTPBrowserContext(sessionID: session.id, initialPath: directory))
        #else
        iOSRouter.sftpContext = SFTPBrowserContext(sessionID: session.id, initialPath: directory)
        #endif
    }

    #if os(macOS)
    private func toggleMacFocusMode() {
        guard let window = macTerminalWindow ?? NSApp.keyWindow else { return }
        macTerminalWindow = window
        isMacFullScreen = window.styleMask.contains(.fullScreen)
        window.toggleFullScreen(nil)
    }

    private func updateMacFullScreenState(
        from notification: Notification,
        isFullScreen: Bool
    ) {
        guard let window = notification.object as? NSWindow,
              let macTerminalWindow,
              window === macTerminalWindow else { return }
        self.isMacFullScreen = isFullScreen
    }
    #endif
    
    // MARK: - Connection Label (top ornament)

    /// The terminal by the rule the Mac's tabs and Active share, as its tab says it (W11).
    private var terminalName: String { TerminalWorkgroupOpening.label(session, on: .connectionOrnament) }

    /// The machine, after the repository and branch when it is in one (W11).
    private var connectionLine: String {
        let machine = "\(session.server.username)@\(session.server.host):\(session.server.port)"
        return session.repositoryLine.map { "\($0) · \(machine)" } ?? machine
    }

    private var connectionLabel: some View {
        HStack(spacing: 8) {
            #if os(visionOS)
            Text(terminalName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(VisionTerminalStatus.color(for: session.state))
                .accessibilityValue(session.state.displayName)
            #endif
            if session.state == .reconnecting {
                ProgressView()
                    .controlSize(.small)
                Text("Reconnecting... (\(session.reconnectAttemptCount)/5)")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.yellow)
                Button {
                    session.cancelReconnect()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel reconnect")
            } else {
                recordingIndicator

                #if !os(visionOS)
                Text(terminalName)
                    .font(.caption)
                    .fontWeight(.semibold)
                #endif

                Text(connectionLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        #if os(visionOS)
        .accessibilityValue(session.state.displayName)
        #endif
        .accessibilityLabel(session.state == .reconnecting
            ? "Reconnecting, attempt \(session.reconnectAttemptCount) of 5"
            : "\(terminalName), \(session.repositoryLine.map { "\($0), " } ?? "")\(session.server.username) at \(session.server.host) port \(session.server.port)")
    }

    #if os(visionOS)
    /// **The title drags** (W26): onto another terminal window, this terminal moves there, still
    /// running — the owner's "combine two independent terminal windows" from a window with no tab
    /// to drag. It is the tab here: the same `TerminalTabTransfer` a grid card carries, taken by the
    /// same drops. Let go over its own window, nothing changes (`TerminalTabMoves.arriving`). The
    /// tools menu's **Move Tab To** is the same move without a drag. The ornament looks as before:
    /// the content shape only lets the whole capsule be picked up, and the lifted copy wears the
    /// capsule's glass.
    @ViewBuilder
    private var movableConnectionLabel: some View {
        if let workgroupID, tabMoving != nil {
            connectionLabel
                .contentShape(.capsule)
                // Onto another terminal window, or into empty space for a window of its own
                // (`TerminalTabDrag`, 2026-10-21), as a sidebar row drags.
                .onDrag {
                    TerminalTabDrag.itemProvider(TerminalTabTransfer(workgroupID: workgroupID, sessionID: session.id))
                } preview: {
                    connectionLabel.glassBackgroundEffect(in: .capsule)
                }
                .accessibilityHint("Drag onto another terminal window to move this terminal there, or into empty space for a window of its own.")
        } else {
            connectionLabel
        }
    }
    #endif

    // MARK: - Terminal Content

    private var terminalContent: some View {
        ZStack {
            #if os(macOS)
            macTerminalCanvasBackground
            #elseif os(visionOS)
            terminalDisplayBackground
            if let tintColor = tintColor {
                Rectangle()
                    .fill(tintColor.opacity(TerminalCanvasTint.strength(canvasOpacity: effectiveWindowOpacity)))
                    .allowsHitTesting(false)
            }
            #else
            // UIKit owns the terminal text surface. Keep its canvas clear and
            // paint opacity/tint underneath so ANSI glyph colors are not composited.
            terminalDisplayBackground
            if let tintColor = tintColor {
                Rectangle()
                    .fill(tintColor.opacity(TerminalCanvasTint.strength(canvasOpacity: effectiveWindowOpacity)))
                    .allowsHitTesting(false)
            }
            #endif
            // What the window shows behind its text (D84), over the canvas and under the text.
            TerminalBackdropView(style: profile.lookStyle, theme: windowTheme,
                                 activity: terminalHostModel.outputActivity, agent: lookAgent,
                                 findAgent: { [session] in GlassTerminalCapability.agent(of: session) })
                .opacity(connectionDimming)
            SwiftTermHostView(
                model: terminalHostModel,
                theme: swiftTermTheme,
                // The window's cursor and scrollback over the settings' (W22).
                runtimeSettings: profile.runtimeSettings,
                allowsFocusOwnership: terminalCanOwnFocus,
                onSendData: { data in
                    session.sendTerminalData(data)
                },
                onResize: { cols, rows in
                    #if os(macOS)
                    let geometry = TerminalGeometry(measuredRows: rows, columns: cols)
                    let configuredGeometry = session.currentTerminalGeometry
                    if !session.hasMeasuredTerminalGeometry,
                       geometry != configuredGeometry,
                       macInitialGeometryFitAttempts < 3 {
                        macInitialGeometryFitAttempts += 1
                        if terminalHostModel.fitMacWindowToTerminalGrid(
                            columns: configuredGeometry.columns,
                            rows: configuredGeometry.rows
                        ) {
                            // Wait for SwiftTerm to measure the resized canvas.
                            // The PTY remains on its configured fallback until
                            // renderer and window agree on the opening grid.
                            return
                        }
                    }
                    #endif
                    // SwiftTerm reports a new grid from inside UIKit's layout pass. The session keeps
                    // it; no view state is written there (W10).
                    session.updateTerminalGeometry(rows: rows, columns: cols)
                },
                onBell: { [profile = profile] in
                    guard profile.bellEnabled else { return }
                    terminalAudioManager.playBell()
                    if profile.visualBell {
                        withAnimation(.easeInOut(duration: 0.1)) { showVisualBell = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            withAnimation(.easeInOut(duration: 0.1)) { showVisualBell = false }
                        }
                    }
                }
            )
            #if os(iOS)
            // Light or dark as the terminal is drawn, not as the phone is set. While the keyboard has slid it up, the
            // terminal lies under the window's top bar, and iOS dresses that bar in the light or dark of the scroll
            // view under it: the phone's light, over a black terminal, turned the bar's buttons light grey or drew
            // dark glyphs on dark glass, one launch in three or four (the simulator, 2026-12-02; covering the rows
            // that went under it changed nothing, this did). Its keyboard keeps the phone's light or dark
            // (`keepKeyboardAppearance`).
            .environment(\.colorScheme, themeColorScheme ?? systemColorScheme)
            #endif
            .onGeometryChange(for: CGSize.self) { $0.size } action: { terminalCanvasSize = $0 }
            .background(Color.clear)
            .terminalTextLook(profile.lookStyle, theme: windowTheme, agent: lookAgent)
            // A mark beside each Mermaid diagram it shows as text, in its cells (2026-10-21).
            .overlay(alignment: .topLeading) {
                TerminalDiagramMarks(model: terminalHostModel, draw: terminalRuntime?.diagramView)
            }
            .overlay(Color.white.opacity(showVisualBell ? 0.3 : 0).allowsHitTesting(false))
            // Without its connection, its text dims under the panel that says so, still there to read,
            // scroll and copy (the owner, 2026-11-10). Only the text and what is drawn behind it: the
            // window's glass and colour stay as they are.
            .opacity(connectionDimming)
            // Type-ahead's commands (D102), never over the terminal's text (the owner's choice, 2026-11-06); the Mac
            // draws its grey text in the terminal. iPhone and iPad: a row above the keyboard's bar while it's up,
            // floating there (`terminalSurface`) so the terminal's room, and its rows, stay as they are.
            #if os(visionOS)
            // Vision Pro: an ornament under the window's toolbar, for the terminal in front.
            .ornament(visibility: typeAheadChipsShown ? .visible : .hidden,
                      attachmentAnchor: .scene(.bottom), contentAlignment: .top) {
                TerminalTypeAheadChips(model: terminalHostModel)
                    .frame(maxWidth: 720)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Self.typeAheadOrnamentClearance)
                    // The clearance is the chips' to a pointer, which moves over it from the window's
                    // edge and the toolbar to the chips and back (`GlassSpatialPointerSurface`).
                    .contentShape(.rect)
            }
            #endif
            .padding(.horizontal, terminalCanvasHorizontalPadding)
            .padding(.vertical, terminalCanvasPadding)
        }
        .clipShape(RoundedRectangle(cornerRadius: terminalCanvasCornerRadius, style: .continuous))
        .contentShape(.rect)
        #if !os(macOS)
        // Files and photos dropped from another app go up to the host, and their paths there are
        // typed (W14). SwiftUI's own drop target, so nothing UIKit is built here (rule 64). A Mac
        // pane takes its drop in the workspace, which knows a local shell from an SSH one.
        .onDrop(of: TerminalRemoteDrops.acceptedTypes + [TerminalTabTransfer.typeIdentifier],
                isTargeted: nil) { providers in
            // A terminal tab dragged here (W15) moves into this window; it is never a file to
            // upload, and where nothing takes tabs the drop is refused.
            if TerminalTabTransfer.isCarried(by: providers) {
                guard let terminalTabDrop else { return false }
                TerminalTabTransfer.load(from: providers, terminalTabDrop)
                return true
            }
            return TerminalRemoteDrops.shared.receive(providers, on: session)
        }
        #endif
        .onTapGesture {
            if terminalCanOwnFocus {
                terminalHostModel.focus()
            }
        }
        .onAppear {
            if terminalCanOwnFocus {
                terminalHostModel.focus()
            } else {
                terminalHostModel.stopFocusMaintenance()
            }
        }
        // Lost, failed or reconnecting: said in the middle of the terminal, not only in red under its
        // tab's name (`TerminalConnectionNotice`). Outside the tap that focuses the terminal.
        .overlay {
            if let notice = session.connectionNotice {
                TerminalConnectionNoticePanel(notice: notice,
                                              terminalColorScheme: windowTheme.resolvedAppearance.colorScheme,
                                              reconnect: reconnectSession,
                                              cancelReconnect: { session.cancelReconnect() },
                                              close: closeTerminalWithoutConnection)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: session.connectionNotice)
        // Error detection for the AI explainer, once output has come to rest. Not per chunk of
        // output: this whole view was rebuilt for each one (W10).
        .onChange(of: session.outputSettledNonce) { _, _ in
            // Not while turned off in Settings, nor in a terminal paused from the card.
            if aiAssistant.isAvailable, settingsManager.errorSuggestions, !session.errorSuggestionsPaused {
                errorCheckTask?.cancel()
                errorCheckTask = Task { @MainActor in
                    let lines = terminalHostModel.getVisibleText(lastNLines: 10)
                    if detectErrorInTerminalOutput(lines) {
                        await aiAssistant.explainError(
                            terminalContext: lines,
                            host: session.server.host,
                            username: session.server.username
                        )
                        if aiAssistant.lastError != nil {
                            withAnimation { showingErrorCard = true }
                        }
                    }
                }
            }
        }
        .overlay(alignment: .top) {
            if find.isPresented {
                TerminalFindBar(controller: find)
                    .padding(.top, 14)
                    .padding(.horizontal, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear { configureFind() }
        .onChange(of: ObjectIdentifier(session)) { _, _ in configureFind() }
        // A bar that goes with its view would leave tmux in copy mode, with nothing to close it.
        .onDisappear { if find.isPresented { find.close() } }
        #if !os(macOS)
        .background { findKeyboardShortcut }
        #endif
        .overlay(alignment: .bottom) {
            if showingErrorCard, let errorInfo = aiAssistant.lastError {
                AIErrorCard(
                    error: errorInfo,
                    onRunFix: { fix in
                        session.sendCommand(fix)
                    },
                    onDismiss: {
                        withAnimation { showingErrorCard = false }
                    },
                    onPause: {
                        session.errorSuggestionsPaused = true
                        errorCheckTask?.cancel()
                        withAnimation { showingErrorCard = false }
                    },
                    onTurnOff: {
                        settingsManager.errorSuggestions = false
                        settingsManager.saveSettings()
                        errorCheckTask?.cancel()
                        withAnimation { showingErrorCard = false }
                    }
                )
                // Clear of tmux's status line, the bottom row of a terminal in tmux.
                .padding(.bottom, session.survivesClose ? 34 : 14)
                .padding(.horizontal, 14)
            }
        }
        // A drop's upload and what went wrong with it, in the corner, clear of tmux's status line.
        .overlay(alignment: .bottomTrailing) {
            TerminalRemoteDropStatusView(sessionID: session.id)
                .padding(.bottom, session.survivesClose ? 34 : 14)
                .padding(.horizontal, 14)
        }
        .overlay(alignment: .topTrailing) {
            VStack(spacing: 6) {
                ForEach(notificationManager.active) { notification in
                    NotificationBanner(notification: notification) {
                        notificationManager.dismiss(notification.id)
                    }
                }
            }
            .padding(14)
            .animation(.spring(), value: notificationManager.active.count)
        }
        .onAppear {
            aiAssistant.checkAvailability()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var swiftTermTheme: SwiftTermTheme {
        var theme = windowTheme.swiftTermTheme
        theme.fontSize = terminalHostModel.resolvedFontSize(defaultSize: defaultFontSize)
        return theme
    }

    /// The theme's size, or this window's, at the system's text size unless Settings says not to
    /// (`GlassSystemTextSize`). ⌘+ and ⌘− step from it, and Reset returns to it.
    private var defaultFontSize: CGFloat {
        let size = windowTheme.swiftTermTheme.fontSize
        guard settingsManager.fontFollowsSystemTextSize else { return size }
        return GlassSystemTextSize.scaled(size, for: dynamicTypeSize, within: SwiftTermHostModel.zoomRange)
    }

    private var fontActions: TerminalFontActions {
        let defaultSize = defaultFontSize
        let model = terminalHostModel
        // Under Scale (D75) the text's size is the window's: these size the window, a step at a
        // time, or back to where the text is at its font's own size. Where a window can't be sized
        // so (full screen; an iPad window made smaller) they do nothing, as a font change would show
        // nothing.
        return TerminalFontActions(
            increase: {
                if model.scaledGrid != nil {
                    model.zoomScaledWindow(by: TerminalScaling.zoomStep)
                } else {
                    model.adjustFontSize(by: 1, defaultSize: defaultSize)
                }
            },
            decrease: {
                if model.scaledGrid != nil {
                    model.zoomScaledWindow(by: 1 / TerminalScaling.zoomStep)
                } else {
                    model.adjustFontSize(by: -1, defaultSize: defaultSize)
                }
            },
            reset: {
                if model.scaledGrid != nil {
                    model.zoomScaledWindow(by: nil)
                } else {
                    model.resetFontSize()
                }
            }
        )
    }

    #if !os(macOS)
    private var fontSizeMenu: some View {
        Menu {
            Button("Increase Font Size", systemImage: "textformat.size.larger", action: fontActions.increase)
                .keyboardShortcut("+", modifiers: .command)
            Button("Decrease Font Size", systemImage: "textformat.size.smaller", action: fontActions.decrease)
                .keyboardShortcut("-", modifiers: .command)
            Button("Reset Font Size", systemImage: "arrow.counterclockwise", action: fontActions.reset)
                .keyboardShortcut("0", modifiers: .command)
        } label: {
            Image(systemName: "textformat.size")
        }
        // A toolbar item on Vision Pro, styled by the toolbar (W31).
        #if os(iOS)
        .buttonStyle(.borderless)
        #endif
        .disabled(!isTerminalActive)
        .accessibilityLabel("Terminal Font Size")
        .accessibilityValue("\(Int(swiftTermTheme.fontSize)) points")
        .accessibilityIdentifier("terminal-font-size")
        .help("Terminal Font Size")
    }
    #endif

    private var terminalCanOwnFocus: Bool {
        isTerminalActive
            && !windowOutOfSight
            && !find.isPresented
            && !showingTerminalSettings
            && !showingCloseConfirmation
            && !showingSnippetPicker
            && !showingAIAssistant
            && !showingRecordings
            && !showingRecordingConsent
            && session.pendingHostKeyChallenge == nil
            && !showingErrorCard
            && terminalHostModel.pendingPasteReview == nil
            && terminalHostModel.pendingExternalLink == nil
    }

    private var pendingPasteReviewBinding: Binding<SwiftTermPasteReview?> {
        Binding(
            get: { terminalHostModel.pendingPasteReview },
            set: { value in
                if value == nil {
                    terminalHostModel.resolvePendingPaste(approvedText: nil)
                }
            }
        )
    }

    private var externalLinkConfirmationBinding: Binding<Bool> {
        Binding(
            get: { terminalHostModel.pendingExternalLink != nil },
            set: { isPresented in
                if !isPresented {
                    _ = terminalHostModel.resolvePendingExternalLink(approved: false)
                }
            }
        )
    }

    private func updateTerminalFocusOwnership(competingControlPresented: Bool) {
        terminalHostModel.setFocusOwnershipAllowed(
            !competingControlPresented && terminalCanOwnFocus
        )
    }

    @ViewBuilder
    private var recordingIndicator: some View {
        if let recorder = session.recorder, recorder.isRecording {
            if recorder.capturesInput {
                Label("INPUT REC", systemImage: "keyboard.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.red, in: Capsule())
                    .accessibilityLabel("Recording terminal output and keyboard input")
            } else {
                Circle()
                    .fill(.red)
                    .frame(width: 9, height: 9)
                    .accessibilityLabel("Recording terminal output only")
            }
        }
    }

    private var terminalCanvasPadding: CGFloat {
        #if os(macOS)
        4
        #elseif os(visionOS)
        Self.visionRowsInset
        #else
        10
        #endif
    }

    /// The rows' inset at the sides: on Vision Pro the same as at top and bottom, so square rows
    /// nest evenly in the canvas corner; elsewhere twice it, as before.
    private var terminalCanvasHorizontalPadding: CGFloat {
        #if os(visionOS)
        Self.visionRowsInset
        #elseif os(iOS)
        // An iPhone's terminal goes to the glass, a hair in so letters don't touch it (the owner, 2026-12-01: "We're
        // also still not 100% wide on iPhone"; 20 points a side was 40 of 440 upright).
        UIDevice.current.userInterfaceIdiom == .phone ? 4 : terminalCanvasPadding * 2
        #else
        terminalCanvasPadding * 2
        #endif
    }

    /// **A Vision Pro terminal's three shapes, nested from Apple's corner in** (owner, 2026-10-10,
    /// with an annotated capture: "the radius of the window itself, our output area, and the
    /// terminal itself"; "Larger outside, smaller inside"). The window's corner is Apple's
    /// (`GlassWindowShape.spatialWindowCornerRadius`); the canvas sits `visionCanvasEdgeInset`
    /// inside the window's edge on every side, whether or not the ornaments show, so it never
    /// moves as the window gains or loses focus; its corner is concentric with the window's; and
    /// the rows sit `visionRowsInset` inside it on every side, square, concentric with that.
    static let visionCanvasEdgeInset: CGFloat = GlassWindowShape.spatialNestedCanvasInset

    /// How far the rows sit inside the canvas, on every side. The rows are square: the terminal
    /// view itself has no corner on Vision Pro (owner, 2026-10-10: "remove that radius all
    /// together").
    static let visionRowsInset: CGFloat = 12

    /// The canvas corner: continuous, like Apple's window corner, and begun where Apple's begins
    /// along each edge so the gap round it reads even (46 − 34 / 1.528 ≈ 24). The circular rule
    /// gave 12, which the owner found "too small and still uneven".
    static var visionCanvasCornerRadius: CGFloat {
        GlassWindowShape.spatialNestedCanvasCornerRadius
    }

    /// The padding inside `GlassNativeWindowFrame` that puts the canvas `visionCanvasEdgeInset`
    /// from the window's edge: the frame insets for the ornaments it shows, this makes up the rest.
    /// Shared with every plain window's canvas (`GlassWindowShape.spatialNestedCanvasPadding`).
    static func visionCanvasPadding(showsTitle: Bool, showsControls: Bool) -> EdgeInsets {
        GlassWindowShape.spatialNestedCanvasPadding(showsTitle: showsTitle, showsControls: showsControls)
    }

    /// Whether a Vision Pro terminal shows its connection title ornament.
    private var visionShowsTitle: Bool { isTerminalActive && showsConnectionOrnament }

    private var terminalCanvasCornerRadius: CGFloat {
        #if os(macOS)
        // Square. The window already has Apple's rounded glass edge and clips to it, so a second
        // rounded rectangle inset inside it reads as an extra border rather than as the canvas.
        0
        #elseif os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone ? 0 : 18
        #else
        // Concentric with the window's corner around it, and with the square rows inside it.
        Self.visionCanvasCornerRadius
        #endif
    }

    #if os(macOS)
    private var macTerminalCanvasBackground: some View {
        TerminalCanvasBackground(
            color: windowTheme.background,
            tint: tintColor,
            opacity: effectiveWindowOpacity,
            blur: effectiveBlurBackground,
            appearance: windowTheme.resolvedAppearance
        )
    }
    #endif

    private func startRecording(capturesInput: Bool) {
        if session.recorder == nil {
            session.recorder = SessionRecorder()
        }
        session.recorder?.start(
            sessionID: session.id,
            serverName: session.server.name,
            host: session.server.host,
            width: session.currentTerminalGeometry.columns,
            height: session.currentTerminalGeometry.rows,
            capturesInput: capturesInput
        )

        guard session.recorder?.isRecording == true else {
            notificationManager.post(
                icon: "exclamationmark.triangle.fill",
                title: "Recording failed",
                message: session.recorder?.lastError,
                style: .error
            )
            return
        }
        notificationManager.post(
            icon: capturesInput ? "keyboard.fill" : "record.circle",
            title: capturesInput ? "Recording input and output" : "Recording output only",
            message: capturesInput ? "Keyboard input may contain secrets." : nil,
            style: capturesInput ? .warning : .info
        )
    }

    @ViewBuilder
    private var terminalDisplayBackground: some View {
        // Opacity is deliberately separate from the window's blur layer.
        // Zero leaves the terminal canvas completely unpainted.
        let bg = windowTheme.canvasBackgroundColor

        Rectangle()
            .fill(bg.color)
            .opacity(effectiveWindowOpacity)
    }

    // MARK: - The window's settings (W20, W22)

    /// Settings ▸ This Window edits the window's settings, read live from whatever holds them; nil
    /// when this terminal is in no window that keeps any, and This Window is then not offered.
    private var windowSettingsBinding: Binding<GlassWindowOverrides>? {
        #if os(macOS)
        guard let macWindow else { return nil }
        return Binding(get: { macWindow.windowSettings }, set: { macWindow.setWindowSettings($0) })
        #else
        guard let workgroupID else { return nil }
        let manager = sessionManager
        return Binding(get: { manager.workgroup(for: workgroupID)?.windowSettings ?? GlassWindowOverrides() },
                       set: { manager.setWindowSettings($0, forWorkgroup: workgroupID) })
        #endif
    }

    /// Whether this terminal keeps its rows and columns and scales its text to the window (D75).
    /// On a Mac, only once the window has been fitted to Settings' initial size, so that is the
    /// grid a terminal opened under Scale keeps.
    private var wantsScaling: Bool {
        guard TerminalResizeBehavior.isOffered, profile.whenResized == .scale else { return false }
        #if os(macOS)
        return session.hasMeasuredTerminalGeometry
        #else
        return true
        #endif
    }

    /// The shape the window keeps under Scale: the kept grid's at the terminal's font. Not while a
    /// Mac window is split, where each pane scales into its own part.
    private var windowShapeAspect: Double? {
        #if os(macOS)
        guard !showsMacPaneChrome else { return nil }
        #endif
        return terminalHostModel.scaledGrid?.aspect
    }

    /// The window's bar's Scale Text, which sets This Window's When Resized; nil where this
    /// terminal is in no window that keeps settings.
    private var scalesBinding: Binding<Bool>? {
        guard TerminalResizeBehavior.isOffered, let windowSettingsBinding else { return nil }
        return Binding(
            get: { profile.whenResized == .scale },
            set: { scales in
                windowSettingsBinding.wrappedValue[TerminalWindowSettings.whenResized] =
                    (scales ? TerminalResizeBehavior.scale : .changeGrid).rawValue
            })
    }

    #if !os(macOS)
    /// The terminal is in front of someone: its tab in front, its window on screen and not its orb.
    private var bellInSight: Bool {
        isTerminalActive && scenePhase == .active && !windowOutOfSight
    }
    #endif

    /// What this terminal draws and behaves with: its window's settings over the terminal
    /// settings (`\.glassWindowOverrides`, set at the window's root).
    private var profile: TerminalWindowProfile {
        TerminalWindowProfile.resolved(windowSettings, settings: settingsManager)
    }

    /// The window's theme, with its font, else the settings'.
    private var windowTheme: TerminalTheme { profile.theme }

    /// The coding agent this terminal runs, for a look that shows it (D84); asked only when one does.
    private var lookAgent: TerminalAgent? {
        profile.lookStyle.usesAgent ? GlassTerminalCapability.agent(of: session) : nil
    }

    private var look: TerminalLook { profile.look }

    private var tintColor: Color? { look.tintColor }

    private var effectiveWindowOpacity: Double { look.opacity }

    private var effectiveBlurBackground: Double { look.blur }

    private var resolvedMaterial: Material { look.material }

    private func duplicateSession() {
        Task {
            do {
                let launch = try await sessionManager.duplicateAuthorizedSession(
                    from: session,
                    settingsManager: settingsManager,
                    initialTerminalPresentation: { pendingSession in
                        presentDuplicatedTerminal(pendingSession)
                    }
                )
                if launch.session.state == .connected {
                    if !launch.session.didRequestInitialTerminalPresentation {
                        presentDuplicatedTerminal(launch.session)
                    }
                } else if let challenge = launch.session.pendingHostKeyChallenge {
                    if interactiveHostKeyTrustIsAllowed {
                        // The new window owns the exact trust prompt and reconnect
                        // lifecycle for its per-connection challenge.
                        presentDuplicatedTerminal(launch.session)
                    } else {
                        notificationManager.post(
                            icon: "lock.shield",
                            title: "Duplicate Blocked",
                            message: strictHostKeyFailureMessage(for: challenge),
                            style: .error
                        )
                        launch.session.pendingHostKeyChallenge = nil
                        sessionManager.closeSession(launch.session)
                    }
                } else if case .error(let message) = launch.session.state {
                    guard !launch.session.didRequestInitialTerminalPresentation else { return }
                    notificationManager.post(
                        icon: "exclamationmark.triangle",
                        title: "Duplicate Failed",
                        message: message,
                        style: .error
                    )
                    sessionManager.closeSession(launch.session)
                }
            } catch {
                notificationManager.post(
                    icon: "exclamationmark.triangle",
                    title: "Duplicate Failed",
                    message: error.localizedDescription,
                    style: .error
                )
            }
        }
    }

    private func presentDuplicatedTerminal(_ duplicatedSession: TerminalSession) {
        #if os(visionOS)
        // A new window with this one's look (W20), as Move Tab to New Window keeps it.
        let workgroupID = sessionManager.createWorkgroup(
            name: duplicatedSession.server.name,
            colorTag: duplicatedSession.server.colorTag,
            windowSettings: windowSettings
        )
        guard sessionManager.appendSession(duplicatedSession, toWorkgroup: workgroupID) else {
            sessionManager.discardWorkgroupIfEmpty(workgroupID)
            sessionManager.closeSession(duplicatedSession)
            notificationManager.post(
                icon: "exclamationmark.triangle",
                title: "Duplicate Failed",
                message: "The duplicate terminal could not be added to a workgroup.",
                style: .error
            )
            return
        }
        openWindow(id: "terminal", value: workgroupID)
        #elseif os(iOS)
        let existingWorkgroupID = iOSRouter.terminalWorkgroupID
        let workgroupID = existingWorkgroupID ?? sessionManager.createWorkgroup(
            name: duplicatedSession.server.name,
            colorTag: duplicatedSession.server.colorTag,
            windowSettings: windowSettings
        )
        guard sessionManager.appendSession(duplicatedSession, toWorkgroup: workgroupID) else {
            if existingWorkgroupID == nil {
                sessionManager.discardWorkgroupIfEmpty(workgroupID)
            }
            sessionManager.closeSession(duplicatedSession)
            notificationManager.post(
                icon: "exclamationmark.triangle",
                title: "Duplicate Failed",
                message: "The duplicate terminal could not be added to a workgroup.",
                style: .error
            )
            return
        }
        iOSRouter.showTerminal(workgroupID: workgroupID)
        #else
        var request = MacLiveSessionWorkspaceRouter.launchRequest(
            for: duplicatedSession,
            sessionManager: sessionManager
        )
        // A new window with this one's look (W20), as Move Tab to New Window keeps it.
        request.windowSettings = windowSettings
        openWindow(id: "workspace", value: request)
        #endif
    }

    private var hostTrustBinding: Binding<Bool> {
        Binding(
            get: { interactiveHostKeyTrustIsAllowed && session.pendingHostKeyChallenge != nil },
            set: { isPresented in
                if !isPresented {
                    if interactiveHostKeyTrustIsAllowed {
                        session.pendingHostKeyChallenge = nil
                    } else {
                        rejectPendingHostKeyChallengeInStrictMode()
                    }
                }
            }
        )
    }

    private var interactiveHostKeyTrustIsAllowed: Bool {
        settingsManager.hostKeyVerificationMode == HostKeyVerificationMode.ask.rawValue
    }

    private func strictHostKeyFailureMessage(for challenge: HostKeyTrustChallenge) -> String {
        let reason = challenge.reason == .changed
            ? "the presented key does not match the saved key"
            : "the presented key has not been saved"
        return "Strict host-key verification blocked the connection to \(challenge.host):\(challenge.port) because \(reason). No trust decision was recorded."
    }

    private func rejectPendingHostKeyChallengeInStrictMode() {
        guard !interactiveHostKeyTrustIsAllowed,
              let challenge = session.pendingHostKeyChallenge else { return }
        session.pendingHostKeyChallenge = nil
        notificationManager.post(
            icon: "lock.shield",
            title: "Host Key Rejected",
            message: strictHostKeyFailureMessage(for: challenge),
            style: .error
        )
    }

    private func trustAndReconnect(_ challenge: HostKeyTrustChallenge) {
        guard interactiveHostKeyTrustIsAllowed else {
            rejectPendingHostKeyChallengeInStrictMode()
            return
        }
        // The trust decision now includes a catalog write. The error handling below is unchanged:
        // it still posts the same notification, one turn of the run loop later.
        Task { @MainActor in
        do {
            try await sessionManager.trustHostKey(challenge, for: session)
            session.pendingHostKeyChallenge = nil
            reconnectSession()
        } catch {
            notificationManager.post(
                icon: "exclamationmark.triangle",
                title: "Trust Failed",
                message: error.localizedDescription,
                style: .error
            )
        }
        }
    }

    /// Disconnected, or stopped by an error: no connection to leave, so the terminal only closes.
    private var hasNoConnection: Bool {
        switch session.state {
        case .disconnected, .error: true
        case .connecting, .connected, .reconnecting: false
        }
    }

    private func closeTerminalSession() {
        if ownsSessionLifecycle {
            sessionManager.closeSession(session)
            dismiss()
        } else if let onSessionRequestedClose {
            onSessionRequestedClose()
        } else {
            sessionManager.closeSession(session)
        }
    }

    private func closeTerminalAfterCleanExit() {
        if ownsSessionLifecycle {
            closeTerminalSession()
        } else if let onSessionEndedCleanly {
            onSessionEndedCleanly()
        } else {
            closeTerminalSession()
        }
    }

    /// Close Terminal on one with no connection to leave (the panel over it, and the Tools menu): it
    /// goes, as a terminal whose shell ended goes. On the Mac that removes its pane, and the tab
    /// with its last; `closeTerminalSession` is Disconnect's, which there leaves the pane in place
    /// saying the session ended (2026-11-10).
    private func closeTerminalWithoutConnection() {
        closeTerminalAfterCleanExit()
    }

    /// The terminal's text at full strength, or dimmed under the panel that says it has no connection.
    private var connectionDimming: Double {
        session.connectionNotice == nil ? 1 : TerminalConnectionNotice.dimmedTextOpacity
    }

    private func reconnectSession() {
        session.cancelReconnect()
        #if DEBUG
        if session.demoReconnects {
            session.demoReconnect()
            return
        }
        #endif
        Task {
            do {
                try await sessionManager.reconnect(session, settingsManager: settingsManager)
            } catch {
                notificationManager.post(
                    icon: "exclamationmark.triangle",
                    title: "Reconnect Failed",
                    message: error.localizedDescription,
                    style: .error
                )
            }
        }
    }

    private func openTerminalSettings() {
        showingTerminalSettings = true
    }

    private func footerNewTerminalButton(inMenu: Bool) -> some View {
        Button {
            openNewTerminalFromFooter()
        } label: {
            toolLabel(newTerminalAccessibilityLabel, image: "plus", inMenu: inMenu)
        }
        #if os(iOS)
        .buttonStyle(.borderless)
        #endif
        .accessibilityIdentifier("terminal-footer-new-tab")
        .accessibilityLabel(newTerminalAccessibilityLabel)
        .help(newTerminalAccessibilityLabel)
    }

    private func openNewTerminalFromFooter() {
        if let onNewTerminalTab {
            onNewTerminalTab()
            return
        }
        TerminalNewTerminalRoute.platformDefault.perform(
            openConnections: { showConnections() },
            openMacTab: {
                #if os(macOS)
                openWindow(
                    id: "workspace",
                    value: MacWorkspaceLaunchRequest(startsEmpty: true)
                )
                #endif
            }
        )
    }

    private func showConnections() {
        #if os(iOS)
        iOSRouter.showConnections()
        #else
        openWindow.openConnections()
        #endif
    }


    private var newTerminalAccessibilityLabel: String {
        onNewTerminalTab == nil
            ? TerminalNewTerminalRoute.platformDefault.accessibilityLabel
            : "New Terminal Tab"
    }

    private var showsFooterWorkspaceNavigationActions: Bool {
        #if os(iOS)
        // The native workgroup toolbar owns Connections and New Tab on iPhone
        // and iPad. Standalone terminal windows retain their footer routes.
        ownsSessionLifecycle
        #else
        true
        #endif
    }

    private var showsFooterNewTerminalAction: Bool {
        #if os(macOS)
        // macOS tab creation belongs to the native workspace shell so the
        // title bar exposes exactly one New Terminal Tab action.
        false
        #else
        showsFooterWorkspaceNavigationActions
        #endif
    }

    // MARK: - Bottom Status

    #if os(macOS)
    @ToolbarContentBuilder
    private var macTerminalToolbar: some ToolbarContent {
        if isTerminalActive {
            ToolbarItemGroup(placement: .primaryAction) {
                bottomStatusBarContents(compact: true)
            }
            .glassKeepVisibleWhenCompact()
        }
    }
    #endif

    private var bottomStatusBar: some View {
        #if os(iOS)
        iOSKeyboardToolsMenu
            .padding(.horizontal, 12)
        #elseif os(macOS)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                bottomStatusBarContents(compact: false)
            }
            HStack(spacing: 6) {
                bottomStatusBarContents(compact: true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        #else
        // Vision Pro: the items themselves, with no stack, spacing or padding of their own. They
        // are Apple's toolbar ornament (`GlassNativeWindowFrame`), which sizes and spaces them and
        // draws the capsule, so the bar is the size of every other window's (W31).
        bottomStatusBarContents(compact: false)
        #endif
    }

    #if os(iOS)
    /// The terminal theme's own light or dark, so controls drawn on its colour read; nil for an
    /// automatic theme, which follows the system.
    private var themeColorScheme: ColorScheme? {
        windowTheme.resolvedAppearance.colorScheme
    }

    /// The keyboard's accessory is up, with its own Tools: the terminal's would be a second.
    /// The accessory says so itself; the keyboard's frame is the fallback.
    private var keyboardToolsShown: Bool {
        softwareKeyboardVisible || terminalHostModel.keyboardAccessoryShown
    }

    /// The Duo's fold across the terminal: the phone stood like a laptop.
    private var laptopFold: GlassDeviceFold? {
        deviceFold.flatMap { $0.isAcross ? $0 : nil }
    }

    /// The terminal lies under iOS's on-screen keyboard, its drawing sliding up over it rather than the terminal being
    /// shortened (`SwiftTermKeyboardSlide`). Not on a Duo stood like a laptop, whose keyboard has the half below the
    /// fold, and never with a hardware keyboard (the owner, 2026-12-02): the keyboard's accessory then stands alone at
    /// the screen's foot, or is withheld while the bars float, and the terminal stays above it as it always did.
    private var slidesUnderKeyboard: Bool {
        laptopFold == nil && !bars.overlay && !GlassSystemKeyboard.shared.hardwareKeyboardConnected
    }

    /// The Duo's fold down the terminal's middle: the phone held like a book. None for a terminal
    /// on one of its two pages (D93), beside the fold: its bar, moved past the fold, made the
    /// terminal wider than its page, clipped at both edges (2026-10-31, the Duo simulator).
    private var bookFold: GlassDeviceFold? {
        deviceFold.flatMap { !$0.isAcross && $0.crosses(stackFrame) ? $0 : nil }
    }

    /// The deck's strip below the fold of a Duo stood like a laptop: what the keyboard's accessory
    /// holds — Tools and the cursor pad, Keys — where the accessory can't go. The deck draws the
    /// keyboard's switch before it.
    private var laptopBar: some View {
        HStack(spacing: 12) {
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                iOSKeyboardToolsMenu
                    .padding(.leading, 12)
                TerminalArrowPad { terminalHostModel.press($0) }
            }
            .glassEffect(.regular, in: .capsule)
            Spacer(minLength: 0)
            TerminalKeysMenu { terminalHostModel.press($0) }
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .disabled(!isTerminalActive)
    }

    /// No height to spare: compact height, as an iPhone on its side is (decided by the space, not
    /// the device, as Apple's resizing guidance asks).
    private var hasNoHeightToSpare: Bool {
        verticalSizeClass == .compact
    }

    private var iOSKeyboardToolsMenu: some View {
        Menu {
                bottomStatusBarContents(compact: true, inMenu: true)
            } label: {
                Label("Tools", systemImage: "wrench.and.screwdriver")
                    .font(.body)
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("terminal-keyboard-tools")
    }

    private func updateKeyboardTools() {
        terminalHostModel.setKeyboardTools(
            iOSKeyboardToolsMenu
            .frame(width: 100, height: 44)
            .environment(settingsManager)
            .environment(sessionManager)
        )
    }
    #endif

    @ViewBuilder
    private func bottomStatusBarContents(compact: Bool, inMenu: Bool = false) -> some View {
        #if os(visionOS)
        let _ = noteBarDrawn()
        // The sidebar first, where a Mac window's toggle is (the owner, 2026-10-21: "We need a
        // sidebar/tabs toggle in the bottom ornaments"); in the tabs layout, where it is shown.
        if let visionSidebar, (visionPresentation?.wrappedValue ?? .tabs) == .tabs {
            Button(visionSidebar.wrappedValue ? "Hide Sidebar" : "Show Sidebar", systemImage: "sidebar.left") {
                withAnimation { visionSidebar.wrappedValue.toggle() }
            }
            .accessibilityIdentifier("vision-terminal-sidebar-toggle")
            .help(visionSidebar.wrappedValue ? "Hide Sidebar" : "Show Sidebar")
        }
        if let visionPresentation {
            VisionTerminalPresentationPicker(selection: visionPresentation)
        }
        #endif

            if showsFooterWorkspaceNavigationActions {
                #if !os(macOS)
                // The ⚡, as every other window has it (the owner, 2026-10-22: "switch it to the
                // lightning bolt and send it to active"; 2026-10-29: "the universal Active icon is
                // the bolt"): Connections, on Active; held, every window. On Vision Pro the button
                // opens Connections itself. An iPhone or iPad draws it only for a terminal on its
                // own, which none is today: a workgroup's terminals have the workgroup's ⚡.
                GlassActiveConnectionsButton(action: {
                    #if os(iOS)
                    showConnections()
                    #endif
                    terminalRuntime?.showActiveConnections?()
                })
                    .accessibilityIdentifier("terminal-active-connections")
                #endif
                // The Mac's is the window's ⚡ (`MacWorkspaceView`), not each pane's.
            }

            // In Tools on Vision Pro, whose bar had grown to eleven (the owner, 2026-10-21).
            if aiAssistant.isAvailable, !Self.toolsHoldViewControls {
                Button {
                    openAIAssistant()
                } label: {
                    toolLabel("AI Assistant", image: "sparkles", inMenu: inMenu)
                }
#if os(iOS)
                .buttonStyle(.borderless)
#endif
                .accessibilityLabel("AI Assistant")
                .help("AI Assistant")
            }

            // Files left this toolbar when it became a peer row on the host detail: it is a
            // separate tool, reached from the machine, not a control of one terminal session.
            // The command palette still opens it per saved connection (`connection.sftp.*`).
            //
            // "Open Folder Here" is not that tool returning. Files browses *a machine*; this opens
            // the directory **this shell is standing in**, which is a property of the session and
            // of nothing else, found when the button is pressed (`TerminalSession.workingDirectory`):
            // asked of tmux in tmux, where what the shell reported is stale; else what the shell
            // reported over OSC 7 — the value the AI assistant uses too — or the folder its
            // prompt's title names, which is all bash on most Linux servers gives.
            //
            // **It is always there** (the owner, 2026-11-09, on an SSH tab to an Ubuntu server:
            // "Where is my folder icon for this connection!?"). It used to appear only once a
            // folder had been reported, and read only a bare path, which no shell sends: outside
            // tmux it never appeared at all. A shell that says nothing opens Files at home.
            Button {
                openWorkingFolderInFiles()
            } label: {
                // Words in iPhone's and iPad's Tools menu: an icon's spoken label isn't drawn
                // there (the owner, 2026-10-21).
                toolLabel("Open Folder Here", image: "folder", inMenu: inMenu)
            }
            #if !os(macOS)
            // Pinch and hold: the same folder in the editor instead. Not on a Mac, whose
            // toolbar never shows a `.contextMenu` (2026-10-20): there it is the Session
            // menu's Open Folder in Editor.
            .contextMenu { workingFolderActions }
            #endif
            .accessibilityLabel("Open Folder Here")
            .accessibilityIdentifier("terminal-open-folder-here")
            .help(session.survivesClose ? "Open this shell's folder over SFTP"
                  : reportedFolder.map { "Open \($0) over SFTP" } ?? "Open this shell's folder over SFTP, or home if it doesn't say")


            #if os(visionOS)
            Button {
                Task { await toggleImmersiveFocus() }
            } label: {
                Image(systemName: focusModeOpen ? "moon.fill" : "moon")
            }
            // Pinch and hold: this window's environment, chosen and shown (2026-10-26).
            .contextMenu { focusEnvironmentMenu }
            .accessibilityLabel(focusModeOpen ? "Exit Focus Mode" : "Focus Mode")
            .accessibilityIdentifier("terminal-focus-mode")
            .help(focusModeOpen ? "Exit Focus Mode" : "Focus Mode")
            #elseif os(macOS)
            Button {
                toggleMacFocusMode()
            } label: {
                Image(systemName: isMacFullScreen ? "moon.fill" : "moon")
            }
            .accessibilityLabel(isMacFullScreen ? "Exit Focus Mode" : "Focus Mode")
            .help(isMacFullScreen ? "Exit Focus Mode" : "Focus Mode")
            #endif

            recordingIndicator

            #if !os(macOS)
            if Self.toolsHoldViewControls {
                // In the tools menu below.
            } else if inMenu {
                Menu("Font Size", systemImage: "textformat.size") {
                    Button("Increase", action: fontActions.increase)
                        .keyboardShortcut("+", modifiers: .command)
                    Button("Decrease", action: fontActions.decrease)
                        .keyboardShortcut("-", modifiers: .command)
                    Button("Reset", action: fontActions.reset)
                        .keyboardShortcut("0", modifiers: .command)
                }
                .disabled(!isTerminalActive)
            } else {
            fontSizeMenu
            }
            #endif

            if let scalesBinding {
                TerminalScaleToggle(scales: scalesBinding, inMenu: inMenu)
                    .disabled(!isTerminalActive)
            }

            #if os(visionOS)
            // The keys the headset's keyboard lacks: its apps get no keyboard accessory, where the
            // phone's and iPad's Terminal Keys menu sits (2026-10-21).
            TerminalKeysMenu(keyboardOwner: terminalHostModel) { terminalHostModel.press($0) }
                .disabled(!isTerminalActive)
            #endif

            if showsFooterNewTerminalAction {
                #if !os(macOS)
                if let onOpenTerminal {
                    // Held: servers ▸ their terminals, opened in this window (2026-10-15).
                    TerminalNewTabMenu(pickServer: { openNewTerminalFromFooter() }, open: onOpenTerminal) {
                        toolLabel(newTerminalAccessibilityLabel, image: "plus", inMenu: inMenu)
                    }
                    .accessibilityIdentifier("terminal-footer-new-tab")
                    .accessibilityLabel(newTerminalAccessibilityLabel)
                    .help("New Terminal Tab. Hold for a server's running terminals.")
                } else {
                    footerNewTerminalButton(inMenu: inMenu)
                }
                #else
                footerNewTerminalButton(inMenu: inMenu)
                #endif
            }

            // Drawn again only when what it shows changes (`TerminalSteadyMenu`).
            TerminalSteadyMenu(key: toolsMenuKey(inMenu: inMenu)) {
                let _ = noteTools("built")
                if Self.toolsHoldViewControls {
                    if aiAssistant.isAvailable {
                        Button("AI Assistant", systemImage: "sparkles") { openAIAssistant() }
                    }
                    Menu("Font Size", systemImage: "textformat.size") {
                        Button("Increase", systemImage: "textformat.size.larger", action: fontActions.increase)
                            .keyboardShortcut("+", modifiers: .command)
                        Button("Decrease", systemImage: "textformat.size.smaller", action: fontActions.decrease)
                            .keyboardShortcut("-", modifiers: .command)
                        Button("Reset", systemImage: "arrow.counterclockwise", action: fontActions.reset)
                            .keyboardShortcut("0", modifiers: .command)
                    }
                    .disabled(!isTerminalActive)
                    .accessibilityIdentifier("terminal-font-size")
                    Divider()
                }
                Button {
                    noteTools("chose search")
                    configureFind()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if find.isPresented { find.close() } else { find.present() }
                    }
                } label: {
                    Label("Search", systemImage: "magnifyingglass")
                }

                Button {
                    noteTools("chose clear")
                    session.clearScreen()
                } label: {
                    Label("Clear", systemImage: "trash")
                }

                if let openFolderInEditor {
                    Button {
                        openWorkingFolder(in: openFolderInEditor)
                    } label: {
                        Label("Open Folder in Editor", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }

                #if DEBUG
                #if !os(iOS)
                Button {
                    let context = HTMLPreviewContext(
                        sessionID: session.id,
                        url: "http://localhost:8080"
                    )
                    openWindow(id: "html-preview", value: context)
                } label: {
                    Label("HTML Preview", systemImage: "safari")
                }
                #endif
                #endif

                Button {
                    showingSnippetPicker = true
                } label: {
                    Label("Snippets", systemImage: "text.page")
                }
                .disabled(session.state != .connected || settingsManager.snippets.isEmpty)

                Divider()

                if session.recorder?.isRecording == true {
                    Button {
                        let recording = session.recorder?.stop()
                        if recording?.isComplete == true {
                            notificationManager.post(icon: "stop.circle", title: "Recording saved", style: .info)
                        } else {
                            notificationManager.post(
                                icon: "exclamationmark.triangle.fill",
                                title: "Recording was not saved",
                                message: session.recorder?.lastError,
                                style: .error
                            )
                        }
                    } label: {
                        Label("Stop Recording", systemImage: "stop.circle.fill")
                    }
                } else {
                    Button {
                        showingRecordingConsent = true
                    } label: {
                        Label("Start Recording…", systemImage: "record.circle")
                    }
                    .disabled(session.state != .connected)
                }

                Button {
                    showingRecordings = true
                } label: {
                    Label("Recordings", systemImage: "list.bullet.rectangle")
                }

                Divider()

                #if os(macOS)
                MacPaneSplitMenuItems(actions: paneSplit)
                #endif
                Button {
                    duplicateSession()
                } label: {
                    Label("Duplicate Session", systemImage: "doc.on.doc")
                }

                #if os(visionOS) || os(iOS)
                // W26: a window with one terminal has no tab, and so no tab menu to move it from.
                // The tab's own moves, for this terminal, as one row (**New Window** is inside it):
                // a second row would push Settings below this menu's fold.
                if let tabMoving, let workgroupID {
                    TerminalTabMoveActions(workgroupID: workgroupID, canMoveToNewWindow: tabMoving.canMoveToNewWindow,
                                           asOneRow: true,
                                           moveToNewWindow: { tabMoving.moveToNewWindow(session) },
                                           move: { tabMoving.move(session, $0) })
                }
                #endif

                Button {
                    reconnectSession()
                } label: {
                    Label("Reconnect", systemImage: "arrow.clockwise")
                }
                .disabled(session.state == .connecting || session.state == .reconnecting)

                if session.state == .reconnecting {
                    Button(role: .destructive) {
                        session.cancelReconnect()
                    } label: {
                        Label("Cancel Reconnect", systemImage: "stop.circle")
                    }
                } else if hasNoConnection {
                    // Nothing to detach from or disconnect: it closes (2026-10-31, the owner had two
                    // disconnected terminals on Vision Pro, and Detach was greyed out).
                    Button(role: .destructive) {
                        closeTerminalWithoutConnection()
                    } label: {
                        Label("Close Terminal", systemImage: "xmark.circle")
                    }
                } else {
                    Button(role: .destructive) {
                        if settingsManager.confirmBeforeClosing && session.closeStopsWork {
                            showingCloseConfirmation = true
                        } else {
                            closeTerminalSession()
                        }
                    } label: {
                        // In tmux the session goes on running: this leaves it, it does not end it.
                        Label(session.survivesClose ? "Detach" : "Disconnect",
                              systemImage: session.survivesClose ? "eject" : "xmark.circle")
                    }
                }

                if !inMenu {
                    Divider()

                    Button {
                        noteTools("chose settings")
                        openTerminalSettings()
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            } label: {
                toolLabel("Session", image: inMenu ? "ellipsis.circle" : "gearshape", inMenu: inMenu)
            }
            .equatable()
            .menuOrder(.fixed)
#if os(iOS)
            .menuStyle(.button)
            .buttonStyle(.borderless)
#endif
            .help("Tools")
            // In the Tools menu it is a row, Session, as it reads; in a bar, the tools menu itself.
            .accessibilityLabel(inMenu ? "Session" : "Tools menu")

            // iPhone and iPad: Settings is a row of its own, with the gear. Inside Session it was a
            // menu within the Tools menu, its last row, and not found there (the owner, 2026-10-21:
            // "the whole gear is missing").
            if inMenu {
                Button {
                    openTerminalSettings()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
    }

    /// Vision Pro keeps Font Size and the AI assistant in the tools menu, not the bar (the owner,
    /// 2026-10-21: "it's getting crowded down there"); iPhone and iPad have all of Tools in one menu.
    private static var toolsHoldViewControls: Bool {
        #if os(visionOS)
        true
        #else
        false
        #endif
    }

    private func openAIAssistant() {
        Task {
            aiAssistantDirectory = await session.workingDirectory(reported: terminalHostModel.currentDirectory)
            showingAIAssistant = true
        }
    }

    /// The tools menu's openings and choices, and how often its bar is drawn, into the headset's
    /// diagnostics file (`TerminalSelectionDiagnostics`): it showed and would not take a pinch while
    /// the terminal worked, on the headset only (the owner, 2026-10-26).
    private func noteTools(_ event: String) {
        #if os(visionOS)
        TerminalSelectionDiagnostics.record?("tools \(event) terminal=\(session.id.uuidString.prefix(4)) active=\(isTerminalActive)")
        #endif
    }

    #if os(visionOS)
    /// The bar's drawings, counted and written at most every two seconds.
    @MainActor private static var barDrawings = (count: 0, since: ContinuousClock.now)

    private func noteBarDrawn() {
        TerminalRefreshCounts.shared.note(.bars)
        Self.barDrawings.count += 1
        let elapsed = ContinuousClock.now - Self.barDrawings.since
        guard elapsed >= .seconds(2) else { return }
        TerminalSelectionDiagnostics.record?("tools bar drawn \(Self.barDrawings.count) times in \(elapsed.components.seconds)s")
        Self.barDrawings = (0, .now)
    }
    #endif

    /// What the tools menu shows that it does not watch for itself as it is drawn.
    private func toolsMenuKey(inMenu: Bool) -> TerminalToolsMenuKey {
        #if os(macOS)
        let (workgroupID, movesTabs): (UUID?, Bool) = (nil, false)
        let canSplit = paneSplit?.canSplit
        #else
        let movesTabs = tabMoving != nil
        let canSplit: Bool? = nil
        #endif
        return TerminalToolsMenuKey(inMenu: inMenu, isTerminalActive: isTerminalActive,
                                    opensEditor: openFolderInEditor != nil,
                                    workgroupID: workgroupID, movesTabs: movesTabs, canSplit: canSplit,
                                    hasAssistant: aiAssistant.isAvailable, hasSnippets: !settingsManager.snippets.isEmpty,
                                    state: session.state, isRecording: session.recorder?.isRecording == true,
                                    survivesClose: session.survivesClose)
    }

    @ViewBuilder
    private func toolLabel(_ title: String, image: String, inMenu: Bool) -> some View {
        if inMenu { Label(title, systemImage: image) }
        else { Image(systemName: image) }
    }
    
    #if !os(macOS)
    /// ⌘F on an iPad's or Vision Pro's hardware keyboard, beside the tools menu's Search: the Mac's
    /// is in its menu bar. Only the terminal in front answers it. Not drawn, not reachable by touch.
    @ViewBuilder
    private var findKeyboardShortcut: some View {
        if isTerminalActive {
            Button("Find") {
                configureFind()
                withAnimation(.easeInOut(duration: 0.2)) { find.present() }
            }
            .keyboardShortcut("f", modifiers: .command)
            .frame(width: 0, height: 0)
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
    #endif

    private var snippetPicker: some View {
        NavigationStack {
            List(settingsManager.snippets) { snippet in
                Button {
                    session.sendCommand(snippet.command)
                    settingsManager.useSnippet(snippet.id)
                    showingSnippetPicker = false
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(snippet.name).font(.headline)
                        Text(snippet.command)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        if !snippet.description.isEmpty {
                            Text(snippet.description)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .navigationTitle("Snippets")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingSnippetPicker = false }
                }
            }
        }
    }

    private var terminalSettingsModal: some View {
        TerminalSettingsSheet(session: session, windowSettings: windowSettingsBinding) {
            showingTerminalSettings = false
        }
    }
}

/// A menu drawn again only when `key` changes, never because the view it is in was (the owner,
/// 2026-10-25: the gear menu "shows, but using doesn't work" while the terminal is busy). A terminal
/// window is drawn again with every read of its program's title, several times a second with a
/// coding agent at work, and its open tools menu was rebuilt each time, under the pinch choosing
/// from it. What the menu reads as it is drawn (an observed session) still draws it again.
struct TerminalSteadyMenu<Key: Equatable, Content: View, MenuLabel: View>: View, Equatable {
    let key: Key
    @ViewBuilder let content: () -> Content
    @ViewBuilder let label: () -> MenuLabel

    var body: some View {
        Menu(content: content, label: label)
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.key == rhs.key }
}

/// What a terminal's tools menu shows (`TerminalSteadyMenu`).
struct TerminalToolsMenuKey: Equatable {
    var inMenu: Bool
    var isTerminalActive: Bool
    var opensEditor: Bool
    var workgroupID: UUID?
    var movesTabs: Bool
    /// The Mac's Split Right and Split Down: nil where there are none.
    var canSplit: Bool?
    var hasAssistant: Bool
    var hasSnippets: Bool
    var state: SessionState
    var isRecording: Bool
    var survivesClose: Bool
}

/// **Terminal Settings**, from a terminal's tools menu ▸ Settings: the window's own settings
/// (**This Window**, W20, W22), the settings every terminal shares (**All Terminals**) and, for an
/// SSH session, its port forwards. A Mac's local pane opens the same sheet without Port Forwarding
/// (W20); the app's Settings stay on ⌘,.
struct TerminalSettingsSheet: View {
    /// The SSH session it was opened from; nil for a Mac's local shell, which has no forwards.
    let session: TerminalSession?
    /// The window's own settings, when the terminal is in a window that keeps them.
    let windowSettings: Binding<GlassWindowOverrides>?
    let done: () -> Void

    @Environment(SettingsManager.self) private var settingsManager
    /// Each opening starts on This Window when the terminal's window keeps settings, else on All
    /// Terminals.
    @State private var tab: TerminalSettingsModalTab

    init(session: TerminalSession?, windowSettings: Binding<GlassWindowOverrides>?, done: @escaping () -> Void) {
        self.session = session
        self.windowSettings = windowSettings
        self.done = done
        _tab = State(initialValue: Self.firstTab(hasWindowSettings: windowSettings != nil))
    }

    static func firstTab(hasWindowSettings: Bool) -> TerminalSettingsModalTab {
        #if DEBUG
        // `--demo-settings-tab terminal`: another tab first, for screenshots and tests.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--demo-settings-tab"), arguments.indices.contains(index + 1),
           let tab = TerminalSettingsModalTab(rawValue: arguments[index + 1]) {
            return tab
        }
        #endif
        return hasWindowSettings ? .overrides : .terminal
    }

    var body: some View {
        // Laid out as every window's Settings sheet is (W27): title, Done, one size.
        GlassSettingsSheet("Terminal Settings", doneIdentifier: "terminal-settings-done", done: done) {
            Group {
            #if os(iOS)
            List {
                if UIDevice.current.userInterfaceIdiom == .pad, let windowSettings {
                    NavigationLink("This Window") {
                        TerminalOverridesSettingsView(settings: windowSettings)
                            .environment(settingsManager)
                            .glassSettingsPage("This Window")
                    }
                }
                NavigationLink("All Terminals") {
                    TerminalSettingsView()
                        .environment(settingsManager)
                        .glassSettingsPage("All Terminals")
                }
                if let session {
                    NavigationLink("Port Forwarding") {
                        TerminalPortForwardingSettingsView(session: session)
                            .glassSettingsPage("Port Forwarding")
                    }
                }
            }
            #else
            GlassSettingsSections(
                selection: $tab,
                options: TerminalSettingsModalTab.offered(hasSession: session != nil,
                                                          hasWindowSettings: windowSettings != nil),
                title: { $0.title },
                pickerIdentifier: "terminal-settings-section-picker"
            ) { tab in
                Group {
                    switch tab {
                    case .terminal:
                        TerminalSettingsView()
                            .environment(settingsManager)
                    case .overrides:
                        if let windowSettings {
                            TerminalOverridesSettingsView(settings: windowSettings)
                                .environment(settingsManager)
                        }
                    case .portForwarding:
                        if let session {
                            TerminalPortForwardingSettingsView(session: session)
                        }
                    }
                }
            }
            #endif
            }
        }
    }
}

/// The sections of a terminal's Settings, the window's own first. Named for what they change: the
/// owner, on the Vision Pro, changed transparency and tint on the first section, then called
/// "Terminal", saw every window change, and found no window-level control (2026-10-10).
enum TerminalSettingsModalTab: String, CaseIterable, Hashable {
    case overrides
    case terminal
    case portForwarding

    var title: String {
        switch self {
        case .overrides: "This Window"
        case .terminal: "All Terminals"
        case .portForwarding: "Port Forwarding"
        }
    }

    /// The sections a terminal's Settings shows (W20): This Window when its window keeps settings,
    /// Port Forwarding for an SSH session — never for a Mac's local shell.
    static func offered(hasSession: Bool, hasWindowSettings: Bool) -> [Self] {
        allCases.filter { tab in
            switch tab {
            case .terminal: true
            case .overrides: hasWindowSettings
            case .portForwarding: hasSession
            }
        }
    }
}

struct TerminalPortForwardingSettingsView: View {
    @Environment(SessionManager.self) private var sessionManager
    @Bindable var session: TerminalSession
    @State private var showingAddForward = false

    private var portForwards: [PortForward] {
        sessionManager.portForwardManager.forwards(for: session.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Port Forwards")
                    .font(.headline)
                Spacer()
                Button {
                    showingAddForward = true
                } label: {
                    Label("Add", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 8)

            if portForwards.isEmpty {
                ContentUnavailableView {
                    Label("No Port Forwards", systemImage: "arrow.forward.square")
                } description: {
                    Text("Add a local, remote, or dynamic forward for this session.")
                }
            } else {
                List {
                    ForEach(portForwards) { forward in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(forward.type.displayName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(forward.displayString)
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                if let errorMessage = forward.errorMessage {
                                    Text(errorMessage)
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                }
                            }

                            Spacer()

                            Toggle(
                                "",
                                isOn: Binding(
                                    get: { forward.isActive },
                                    set: { newValue in
                                        setForwardActive(forward.id, isActive: newValue)
                                    }
                                )
                            )
                            .labelsHidden()
                            .disabled(forward.status == .starting || forward.status == .stopping)

                            Button(role: .destructive) {
                                removeForward(forward.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .sheet(isPresented: $showingAddForward) {
            AddSessionPortForwardView { forward, socks5Username, socks5Password in
                if forward.type == .dynamic,
                   let socks5Username,
                   let socks5Password {
                    sessionManager.portForwardManager.addForward(
                        forward,
                        to: session.id,
                        socks5Username: socks5Username,
                        socks5Password: socks5Password
                    )
                } else {
                    sessionManager.portForwardManager.addForward(forward, to: session.id)
                }
            }
        }
    }

    private func setForwardActive(_ id: UUID, isActive: Bool) {
        guard let forward = portForwards.first(where: { $0.id == id }),
              forward.isActive != isActive else {
            return
        }
        sessionManager.portForwardManager.toggleForward(
            forward,
            in: session.id,
            session: session
        )
    }

    private func removeForward(_ id: UUID) {
        guard let forward = portForwards.first(where: { $0.id == id }) else { return }
        sessionManager.portForwardManager.removeForward(forward, from: session.id)
    }
}

struct AddSessionPortForwardView: View {
    let onAdd: (PortForward, String?, String?) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var forwardType: PortForward.ForwardType = .local
    @State private var localPort = ""
    @State private var remoteHost = "localhost"
    @State private var remotePort = ""
    @State private var socks5Username = ""
    @State private var socks5Password = ""
    @FocusState private var isLocalPortFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Forward Type") {
                    Picker("Type", selection: $forwardType) {
                        Text("Local").tag(PortForward.ForwardType.local)
                        Text("Remote").tag(PortForward.ForwardType.remote)
                        Text("Dynamic (SOCKS)").tag(PortForward.ForwardType.dynamic)
                    }
                }

                Section("Configuration") {
                    TextField("Local Port", text: $localPort)
                        .terminalNumericInput()
                        .focused($isLocalPortFocused)

                    if forwardType != .dynamic {
                        TextField("Remote Host", text: $remoteHost)
                            .terminalTextInputDefaults()

                        TextField("Remote Port", text: $remotePort)
                            .terminalNumericInput()
                    }
                }

                if forwardType == .dynamic {
                    Section("SOCKS5 Authentication") {
                        TextField("Username", text: $socks5Username)
                            .terminalTextInputDefaults()
                        SecureField("Password", text: $socks5Password)

                        Text("Required for every local SOCKS5 client. These credentials remain only in app memory for this session and are never saved with the forward.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if forwardType == .remote {
                    Section("Remote Bind Safety") {
                        Text("Remote listeners are limited to localhost, 127.0.0.1, or ::1 so the tunnel cannot expose a local service to the server's network.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Add Port Forward")
            .onAppear { isLocalPortFocused = true }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard let local = Int(localPort) else { return }
                        let remote = Int(remotePort) ?? 0
                        let forward = PortForward(
                            type: forwardType,
                            localPort: local,
                            remoteHost: forwardType == .dynamic ? "localhost" : remoteHost,
                            remotePort: forwardType == .dynamic ? 0 : remote
                        )
                        onAdd(
                            forward,
                            forwardType == .dynamic ? socks5Username : nil,
                            forwardType == .dynamic ? socks5Password : nil
                        )
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    private var isValid: Bool {
        guard let local = Int(localPort), local > 0 && local <= 65535 else { return false }
        if forwardType == .dynamic {
            return PortForwardManager.socks5Credentials(
                username: socks5Username,
                password: socks5Password
            ) != nil
        }
        guard !remoteHost.isEmpty else { return false }
        guard let remote = Int(remotePort), remote > 0 && remote <= 65535 else { return false }
        if forwardType == .remote {
            let normalizedHost = remoteHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard ["localhost", "127.0.0.1", "::1"].contains(normalizedHost) else { return false }
        }
        return true
    }
}

// MARK: - Session State Notifications

extension TerminalWindowView {
    func handleSessionStateNotification(from oldState: SessionState, to newState: SessionState) {
        switch newState {
        case .connected where oldState == .reconnecting:
            notificationManager.post(icon: "checkmark.circle.fill", title: "Reconnected", style: .success)
        // A failure or a drop is said by the panel in the middle of the terminal (`TerminalConnectionNotice`), for as
        // long as it lasts. The banners said it again, once per try: seven for one auto-reconnect run, on a machine
        // asleep (2026-11-10).
        default:
            break
        }
    }

    var recordingsListSheet: some View {
        NavigationStack {
            List {
                if recordings.isEmpty {
                    ContentUnavailableView("No Recordings", systemImage: "waveform", description: Text("Session recordings will appear here."))
                } else {
                    ForEach(recordings) { recording in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(recording.serverName)
                                    .font(.headline)
                                if !recording.isComplete {
                                    Label("Interrupted", systemImage: "exclamationmark.triangle.fill")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Color.orange.opacity(0.15), in: Capsule())
                                        .accessibilityLabel("Interrupted recording")
                                }
                                Spacer()
                                Text("\(recording.eventCount) events")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            HStack {
                                Text(recording.host)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(recording.startTime, format: .dateTime.month().day().hour().minute())
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }

                            if let endTime = recording.endTime {
                                let duration = endTime.timeIntervalSince(recording.startTime)
                                Text("Duration: \(Int(duration / 60))m \(Int(duration.truncatingRemainder(dividingBy: 60)))s")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                recordingPendingDeletion = recording
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .onAppear {
                recordings = SessionRecorder.loadRecordings()
            }
            .navigationTitle("Recordings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingRecordings = false }
                }
            }
        }
        .alert(
            "Delete Recording?",
            isPresented: recordingDeletionBinding,
            presenting: recordingPendingDeletion
        ) { recording in
            Button("Delete", role: .destructive) {
                do {
                    try SessionRecorder.deleteRecording(recording)
                    recordings = SessionRecorder.loadRecordings()
                } catch {
                    recordingDeletionError = error.localizedDescription
                }
                recordingPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                recordingPendingDeletion = nil
            }
        } message: { recording in
            Text("Permanently delete the recording of \(recording.serverName)? This cannot be undone.")
        }
        .alert(
            "Recording Deletion Failed",
            isPresented: Binding(
                get: { recordingDeletionError != nil },
                set: { if !$0 { recordingDeletionError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { recordingDeletionError = nil }
        } message: {
            Text(recordingDeletionError ?? "The recording could not be deleted.")
        }
        .frame(width: 520, height: 440)
    }

    private var recordingDeletionBinding: Binding<Bool> {
        Binding(
            get: { recordingPendingDeletion != nil },
            set: { if !$0 { recordingPendingDeletion = nil } }
        )
    }
}

// MARK: - Glass Window Background

/// Composites blur independently behind the terminal canvas's theme-color
/// opacity. Window chrome uses its own standard platform material, so a zero
/// blur amount makes only the typing surface completely transparent.
struct GlassWindowBackground: ViewModifier {
    let interactive: Bool
    let material: Material
    let blurAmount: Double
    let appearance: TerminalThemeAppearance

    func body(content: Content) -> some View {
        content.background {
            if blurAmount > 0 {
                #if os(macOS)
                MacTerminalVisualEffect(amount: blurAmount, appearance: appearance)
                #else
                appearanceMatchedMaterial
                #endif
            }
        }
    }

    #if !os(macOS)
    private var appearanceMatchedMaterial: some View {
        GlassCanvasBackdrop(
            material: material,
            blurAmount: blurAmount,
            interactive: interactive,
            colorScheme: canvasColorScheme
        )
    }

    private var canvasColorScheme: ColorScheme? {
        switch appearance {
        case .automatic: nil
        case .light: .light
        case .dark: .dark
        }
    }
    #endif
}

extension TerminalThemeAppearance {
    /// The theme's own light or dark, so controls drawn on its colour read; nil for an automatic
    /// theme, which follows the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark: .dark
        case .automatic: nil
        }
    }
}

#if os(macOS)
/// Reports the hosting window without reapplying window policy or installing a
/// second close observer; the scene-level reader continues to own those jobs.
struct MacTerminalWindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            if let window = view.window { onWindow(window) }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window { onWindow(window) }
        }
    }
}

/// Shared local/SSH terminal canvas composition. Chrome deliberately lives
/// outside this view and therefore never inherits these adjustable alpha values.
struct TerminalCanvasBackground: View {
    let color: CodableColor
    let tint: Color?
    let opacity: Double
    let blur: Double
    let appearance: TerminalThemeAppearance

    var body: some View {
        let clampedOpacity = min(1, max(0, opacity.isFinite ? opacity : 0))
        ZStack {
            if blur > 0 {
                MacTerminalVisualEffect(amount: blur, appearance: appearance)
            }
            Color(red: color.red, green: color.green, blue: color.blue)
                .opacity(clampedOpacity)
            if let tint {
                tint.opacity(TerminalCanvasTint.strength(canvasOpacity: clampedOpacity))
            }
        }
    }
}

/// Uses AppKit's behind-window compositor without changing the opacity of
/// terminal glyphs, the cursor, or any foreground chrome.
struct MacTerminalVisualEffect: NSViewRepresentable {
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let amount: Double
    var material: NSVisualEffectView.Material = .underWindowBackground
    var state: NSVisualEffectView.State = .followsWindowActiveState
    var appearance: TerminalThemeAppearance = .automatic

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView(frame: .zero)
        view.blendingMode = .behindWindow
        view.material = material
        view.state = state
        view.alphaValue = clampedAmount
        view.appearance = resolvedNSAppearance
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.state = state
        nsView.alphaValue = clampedAmount
        nsView.appearance = resolvedNSAppearance
    }

    private var clampedAmount: Double {
        Self.clampedAmount(amount)
    }

    static func clampedAmount(_ amount: Double) -> Double {
        min(1, max(0, amount.isFinite ? amount : 0))
    }

    private var resolvedNSAppearance: NSAppearance? {
        guard let name = Self.resolvedAppearanceName(
            for: appearance,
            increaseContrast: colorSchemeContrast == .increased
        ) else { return nil }
        return NSAppearance(named: name)
    }

    static func resolvedAppearanceName(
        for appearance: TerminalThemeAppearance,
        increaseContrast: Bool
    ) -> NSAppearance.Name? {
        switch (appearance, increaseContrast) {
        case (.automatic, _):
            nil
        case (.light, false):
            .aqua
        case (.light, true):
            .accessibilityHighContrastAqua
        case (.dark, false):
            .darkAqua
        case (.dark, true):
            .accessibilityHighContrastDarkAqua
        }
    }
}
#endif

enum TerminalGlassTint {
    static func color(for value: String) -> Color? {
        if value == "None" || value.isEmpty { return nil }
        switch value {
        case "Blue": return .blue
        case "Purple": return .purple
        case "Green": return .green
        default: return Color(hex: value)
        }
    }
}

// MARK: - Glass Tint Picker

struct GlassTintPicker: View {
    @Binding var value: String

    private static let presets: [(String, Color)] = [
        ("None", .clear),
        ("#007AFF", .blue),
        ("#AF52DE", .purple),
        ("#34C759", .green),
        ("#FF9500", .orange),
        ("#FF2D55", .pink),
        ("#5AC8FA", .cyan),
        ("#FFD60A", .yellow),
    ]

    private var colorBinding: Binding<Color> {
        Binding(
            get: {
                if value == "None" || value.isEmpty { return .blue }
                return Color(hex: value) ?? .blue
            },
            set: { newColor in
                value = newColor.hexString
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                // Its name, and on This Window the ↺ back to All Terminals' tint.
                GlassSettingTitle("Glass Tint")
                Spacer()
                if value != "None" && !value.isEmpty {
                    Button("Clear") { value = "None" }
                        .font(.caption)
                }
            }

            HStack(spacing: 8) {
                ForEach(Self.presets, id: \.0) { hex, color in
                    Button {
                        value = hex
                    } label: {
                        if hex == "None" {
                            Circle()
                                .strokeBorder(.secondary, lineWidth: 1.5)
                                .frame(width: 28, height: 28)
                                .overlay {
                                    Image(systemName: "xmark")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                        } else {
                            Circle()
                                .fill(color)
                                .frame(width: 28, height: 28)
                                .overlay {
                                    if value == hex {
                                        Image(systemName: "checkmark")
                                            .font(.caption2.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(hex == "None" ? "No tint" : hex)
                }

                Divider().frame(height: 24)

                ColorPicker("", selection: colorBinding, supportsOpacity: false)
                    .labelsHidden()
                    .frame(width: 28, height: 28)
                    .accessibilityLabel("Custom tint color")
            }
        }
    }
}

// MARK: - Color Hex Helpers

extension Color {
    init?(hex: String) {
        var h = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let int = UInt64(h, radix: 16) else { return nil }
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }

    var hexString: String {
        #if canImport(UIKit)
        let uiColor = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        let ri = Int(round(r * 255))
        let gi = Int(round(g * 255))
        let bi = Int(round(b * 255))
        return String(format: "#%02X%02X%02X", ri, gi, bi)
        #elseif canImport(AppKit)
        let nsColor = NSColor(self).usingColorSpace(.deviceRGB) ?? NSColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        nsColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        let ri = Int(round(r * 255))
        let gi = Int(round(g * 255))
        let bi = Int(round(b * 255))
        return String(format: "#%02X%02X%02X", ri, gi, bi)
        #else
        return "#007AFF"
        #endif
    }
}

#Preview {
    let session = TerminalSession(server: ServerConfiguration(
        name: "Development Server",
        host: "dev.example.com",
        username: "developer"
    ))

    return TerminalWindowView(session: session)
        .environment(SessionManager())
        .environment(SettingsManager())
}

/// Shared canvas geometry for the Mac terminal surfaces (session canvas and local pane).
enum TerminalCanvasMetrics {
    /// The rounded canvas's corner radius when it shows its Mac pane chrome.
    static let macCornerRadius: CGFloat = 18
    /// Retired 2026-09-12. The canvas used to float inside a 3 pt margin of window glass with its
    /// own 18 pt corners; against Apple's own rounded glass edge that read as a second, redundant
    /// border. The canvas now fills the content area and the window's edge is the only edge.
}
