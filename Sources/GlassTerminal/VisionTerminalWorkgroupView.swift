//
//  VisionTerminalWorkgroupView.swift
//  glas.sh
//
//  Platform terminal tabs backed by SessionManager workgroups.
//

import SwiftUI
import GlassShell
import GlassConnectionKit
import GlassLayers
// Every platform this view is built for: Watch Log File reads a terminal's folder (2026-10-15).
import GlassTerminalEmulator
#if os(visionOS)
import GlassConnectionUI
import UIKit

typealias VisionTerminalPresentation = LayoutPreset.OpeningView
#endif

#if os(visionOS) || os(iOS)
/// Matches the Mac overview's status precedence without changing shared
/// connection-state colors used by the iPhone/iPad connection UI.
enum VisionTerminalStatus {
    static func color(for state: SessionState) -> Color {
        switch state {
        case .connected: .green
        case .connecting, .reconnecting: .orange
        case .error: .red
        case .disconnected: .secondary
        }
    }
}
#endif

#if os(visionOS)
/// Whether a terminal in a window printed something in the last moment, for its orb's pulse
/// (2026-10-15), as a Mac tab tells it (`MacWorkspaceController.isProducingOutput`).
@MainActor @Observable
final class TerminalWindowActivity {
    private(set) var isBusy = false
    /// The terminal that printed last, for Auto-focus on activity in the grid.
    private(set) var lastSessionID: UUID?
    /// When each terminal here last printed, for whether the one in front is still at work.
    @ObservationIgnored private(set) var focus = TerminalActivityFocus()
    @ObservationIgnored private var quiet: Task<Void, Never>?

    func note(_ sessionID: UUID) {
        focus.note(sessionID)
        if !isBusy { isBusy = true }
        if lastSessionID != sessionID { lastSessionID = sessionID }
        quiet?.cancel()
        quiet = Task { [weak self] in
            try? await Task.sleep(for: TerminalActivityFocus.quiet)
            guard !Task.isCancelled else { return }
            self?.isBusy = false
        }
    }
}

/// Brings forward the terminal that printed last, for Auto-focus on activity, apart from its
/// window's body: only this is drawn again as it changes (`VisionTerminalWorkgroupView`). The one in
/// front keeps its place while it still prints (`TerminalActivityFocus`); the last to print comes
/// forward once it is quiet.
private struct TerminalActivityFollower: View {
    let activity: TerminalWindowActivity
    let front: () -> UUID?
    let bring: (UUID) -> Void

    var body: some View {
        Color.clear
            .task(id: activity.lastSessionID) {
                guard let printing = activity.lastSessionID else { return }
                while !activity.focus.brings(printing, over: front()) {
                    guard front() != printing else { return }
                    do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                }
                bring(printing)
            }
            .accessibilityHidden(true)
    }
}

@Observable
final class VisionTerminalPresentationState {
    var mode: VisionTerminalPresentation = .tabs
}

private struct VisionTerminalPresentationKey: EnvironmentKey {
    static let defaultValue: Binding<TerminalViewChoice>? = nil
}

extension EnvironmentValues {
    /// The window's Terminal View — tabs, grid or carousel (D99) — for the picker in a terminal's bar.
    var visionTerminalPresentation: Binding<TerminalViewChoice>? {
        get { self[VisionTerminalPresentationKey.self] }
        set { self[VisionTerminalPresentationKey.self] = newValue }
    }

    /// Whether a terminal window shows its sidebar (2026-10-21), for the toggle in its bar; nil in a
    /// window of one terminal, which has none.
    @Entry var visionTerminalSidebar: Binding<Bool>? = nil
}

/// The window's layout — tabs, grid or carousel (the carousel went with D96 and came back, in depth, with D99) — as
/// one control, as the editor's preview is (the owner, 2026-10-15: "I'd like the tabs/grid/carousel selector to be a
/// toggle like we have for the markdown preview in the text editor"). Its glyph is the layout the window is in — an
/// eye says show or hide, and nothing here is hidden — a pinch moves to the next, and a pinch held lists them. It was
/// a 290-point segmented picker in the bar.
struct VisionTerminalPresentationPicker: View {
    @Binding var selection: TerminalViewChoice
    /// The window's orb, the fourth way to see it (the owner, 2026-10-15: "is the orb view just one
    /// more option for the view menu in terminal mode?").
    @Environment(\.glassSessionOrb) private var orb
    var body: some View {
        Menu {
            ForEach(TerminalViewChoice.allCases, id: \.self) { choice in
                Toggle(isOn: Binding(get: { selection == choice }, set: { if $0 { selection = choice } })) {
                    Label(choice.title, systemImage: choice.symbolName)
                }
            }
            if let orb, !orb.isOrb {
                Button("Orb", systemImage: GlassSessionOrbButton.symbolName) { orb.shrink() }
                    .accessibilityIdentifier("vision-terminal-presentation-orb")
            }
        } label: {
            Label("Terminal View", systemImage: orb.map { $0.isOrb ? selection.symbolName : GlassSessionOrbButton.symbolName } ?? selection.symbolName)
        } primaryAction: {
            // The orb, first (the owner, 2026-10-21: "make Orb the default option in the Tabs menu so
            // a click gets orb view"); with none to become, the next layout, as before.
            if let orb, !orb.isOrb { orb.shrink() } else { selection = selection.next }
        }
        .help(orb.map { _ in "\(selection.title). Pinch to shrink to an orb; hold to choose a view." }
              ?? "\(selection.title). Pinch for \(selection.next.title); hold to choose.")
        .accessibilityValue(selection.title)
        .accessibilityIdentifier("vision-terminal-presentation")
    }
}

/// Calls `shown` as the window is shown again without appearing anew: grown back from its orb, or
/// the app back in front (`connectShownTerminals`). Inside the window, where its orb is known.
private struct VisionTerminalShownAgain: View {
    let shown: () -> Void
    @Environment(\.glassSessionOrb) private var orb
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .onChange(of: orb?.isWindow) { _, isWindow in if isWindow == true { shown() } }
            .onChange(of: scenePhase) { _, phase in if phase == .active { shown() } }
    }
}

/// A terminal window's sidebar, from the second terminal on (the owner, 2026-10-21), **beside the
/// window, not in it**: an ornament on its leading edge, in Apple's glass, as tall as the window, on
/// the window's own plane a few points from its edge. The window never changes for it, so the terminal neither moves nor redraws as it is shown or hidden
/// (the owner: "The terminal content should not move or redraw"). In the window it took the
/// terminal's room or, with the window widened for it, moved the terminal by half its width: visionOS
/// keeps a resized window centred, and no app can move one.
///
/// Apple's own tab bar stands there too; this is the same place with the rows a Mac window's sidebar
/// has. Hidden in the grid and the orb, and by its toggle in the window's bar.
private struct VisionTerminalSidebarLayout<Sidebar: View, Detail: View>: View {
    /// Two or more terminals.
    let hasTabs: Bool
    /// The window's toggle leaves it shown.
    let wanted: Bool
    /// The tabs layout, not the grid.
    let showsTabs: Bool
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let detail: Detail

    @Environment(\.glassSessionOrb) private var orb
    /// The window's height, which the sidebar stands as tall as.
    @State private var height: CGFloat = 600

    static var width: CGFloat { GlassSpatialColumns.sidebarMinimumWidth }
    /// Between the sidebar and the window's edge: a few points, as the owner asked (2026-10-22: "put
    /// only a few pixels between them").
    static var gap: CGFloat { 4 }
    /// How far visionOS stands an ornament in front of its window, in the ornament's points: the
    /// sidebar is pushed back by this onto the window's plane (the owner, 2026-10-22: "put the tab
    /// bar on the same plane as the terminal window"). Measured in the visionOS 27 simulator, in the
    /// shared space's coordinates while an immersive space was open (1.874 units a point): the
    /// window's glass at the front of its depth, z −2544.2; the ornament's at −2515.6. 109.5 first,
    /// to the back of the window's depth, stood it "pretty far behind" on the headset; at this, the
    /// sidebar and the window show the same height in a capture, as two things on one plane do. An
    /// anchor's own depth (`.scene(UnitPoint3D)`, front or back) didn't move it.
    static var ornamentDepth: CGFloat { 15.3 }

    var body: some View {
        let shown = hasTabs && wanted && showsTabs && orb?.isOrb != true
        detail
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .ornament(visibility: shown ? .visible : .hidden, attachmentAnchor: .scene(.leading),
                      contentAlignment: .trailing) {
                sidebar
                    .frame(width: Self.width, height: max(320, height))
                    .glassBackgroundEffect(in: RoundedRectangle(cornerRadius: GlassWindowShape.spatialWindowCornerRadius,
                                                                style: .continuous))
                    .padding(.trailing, Self.gap)
                    // The gap is the sidebar's to a pointer, so one moves on to the window's edge
                    // and back (`GlassSpatialPointerSurface`, 2026-12-02): empty, it held the pointer.
                    .contentShape(.rect)
                    .glassPointerTraced("tab sidebar")
                    // Back onto the window's own plane: an ornament stands in front of its window.
                    .offset(z: -Self.ornamentDepth)
            }
    }
}
#endif

#if os(visionOS) || os(iOS)
/// One terminal in the window's sidebar, as a Mac tab's row (`MacWorkspaceView.tabRow`): its name,
/// and under it where it is — its repository and branch, its machine, in tmux — in its state's
/// colour while not connected; its agent's mark in the agent's colour, pulsing while it prints; a bar at
/// its leading edge while it wants something — its agent waits or finished, its bell rang (`GlassAttention`).
/// The iPhone's tab list draws the same rows (2026-12-05, the owner on its menu: "this needs the hierarchical
/// view like the sidebar").
private struct VisionTerminalSidebarRow: View {
    let session: TerminalSession
    /// The mark's colour with no agent's own: the window's tint, else its workgroup's.
    let color: Color
    /// Its place in the window's tree of agents, and whether it is a worker, set in under its driver.
    var branch: GlassAgentTreeBranch = .none
    var isWorker = false
    /// A worker's driver, by name: said with the row, since VoiceOver can't see the indent.
    var driverName: String?
    /// In the iPhone's list, its place in the window: named as the switcher names it ("Terminal N · server" with no
    /// name of its own), so a row reads as the title above it does.
    var switcherPosition: Int?
    /// The terminals its agent opened, collapsed under it (D126): counted under its mark, and what matters most among
    /// them on its bar.
    var collapsed: GlassAgentCollapsed?

    var body: some View {
        let name = switcherPosition.map { TerminalWorkgroupOpening.slotTitle(session, position: $0) }
            ?? TerminalWorkgroupOpening.label(session, on: .tabBar)
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .lineLimit(1)
                Text(whereItIs)
                    .font(.caption)
                    .foregroundStyle(session.state == .connected ? Color.secondary : VisionTerminalStatus.color(for: session.state))
                    .lineLimit(1)
            }
        } icon: {
            TerminalSessionMark(session: session, color: color)
                .glassAgentTreeMark()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, isWorker ? GlassAgentTreeBranch.indent : 0)
        // Past each row by its padding and half the rows' spacing, so the parts meet.
        .glassAgentTreeLines(branch, reach: 10, collapsed: collapsed)
        .glassAttentionBar(GlassAttention.first([wants, collapsed?.attention]))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(name)
        .accessibilityValue([driverName.map { "worker of \($0)" }, GlassAttention.first([wants, collapsed?.attention])?.word,
                             TerminalTabMark.helpersWords(session.terminalHostModel.programStatus.helpersWorking),
                             collapsed.map { GlassAgentFoldWords.hiddenWords($0.hidden) },
                             whereItIs].compactMap { $0 }.joined(separator: ", "))
    }

    private var wants: GlassAttention? { session.terminalHostModel.attention }

    private var whereItIs: String {
        let machine = "\(session.server.username)@\(session.server.host)"
        var line = session.repositoryLine.map { "\($0) · \(machine)" } ?? machine
        if session.survivesClose { line += " · in tmux" }
        if session.state != .connected { line += " — \(session.state.displayName)" }
        return line
    }
}
#endif
#if os(iOS)
import UIKit
#endif

#if os(visionOS) || os(iOS)
struct VisionTerminalWorkgroupView: View {
    let workgroupID: UUID

    @Environment(SessionManager.self) private var sessionManager
    @Environment(SettingsManager.self) private var settingsManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    #if os(iOS)
    @Environment(IOSAppRouter.self) private var iOSRouter
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// iPad: **Move Tab to New Window** opens another window; an iPhone has one.
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    #endif
    /// The ⚡: the way to every live connection. Optional because a view rendered outside the
    /// composed app has no runtime.
    @Environment(GlassTerminalRuntime.self) private var runtime: GlassTerminalRuntime?

    @State private var selectedSessionID: UUID?
    @State private var showingSavedHostPicker = false
    @State private var openingServerID: UUID?
    @State private var connectionFailureMessage: String?
    @State private var didCloseWorkgroup = false
    /// The terminal being renamed, and the name typed (W11): as a Mac tab's Rename Tab….
    @State private var renamingSession: TerminalSession?
    /// The terminal whose Get Info is open (2026-11-19).
    @State private var infoSession: TerminalSession?
    /// Why Allow Coordination didn't take on the Mac (D124): the alert's title and message.
    @State private var coordinationProblem: (title: String, message: String)?
    /// A tab whose Close Tab asked first: closing it stops work outside tmux.
    @State private var closingSession: TerminalSession?
    @State private var renameText = ""
    /// Set once this view has left a workgroup that emptied, so it leaves once.
    @State private var didLeaveEmptiedWorkgroup = false
    /// Grid or carousel: this device's choice for every window's overview (D99), the Mac's key.
    @AppStorage(TerminalOverviewStyle.key, store: GlassUITestRun.settingsDefaults) private var overviewStyle = TerminalOverviewStyle.grid
    #if os(iOS)
    /// iPhone and iPad (D99): the window's tabs, or its overview over them.
    @State private var phonePresentation: LayoutPreset.OpeningView = .tabs
    /// The overview's own selection: the tab in front only changes when one is opened, as a phone connects a
    /// tab when it is shown (W4b) and the carousel passes each it flows through.
    @State private var overviewSelection: UUID?
    /// The width of the iPhone's bar, for the room its name has.
    @State private var barWidth: CGFloat = 390
    /// The iPhone's tab list, open from the name in its bar, and its rows' height, which the list is as tall as up to a
    /// limit.
    @State private var showingTabList = false
    @State private var tabListRowsHeight: CGFloat?
    #endif
    #if os(visionOS)
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State var spatialPresentation = VisionTerminalPresentationState()
    /// Output in this window's terminals, for its orb's pulse.
    @State private var activity = TerminalWindowActivity()
    /// Whether the window shows its sidebar, as its bar's toggle leaves it.
    @State private var showsSidebar = true
    /// The sidebar's height and its rows', so the space below the rows reaches its foot.
    @State private var sidebarHeight: CGFloat = 0
    @State private var sidebarRowsHeight: CGFloat = 0
    /// What is drawn each second, over the window (Settings ▸ Terminal ▸ Show Refresh Counts).
    @AppStorage(TerminalRefreshCountsView.shownKey) private var showsRefreshCounts = false
    /// A sidebar row's corners, where it is tinted and highlighted.
    private static var sidebarRowCornerRadius: CGFloat { 16 }

    private var presentation: VisionTerminalPresentation {
        get { spatialPresentation.mode }
        nonmutating set { spatialPresentation.mode = newValue }
    }

    #endif

    #if DEBUG
    /// Screenshots only (`GlassTerminalRuntime.requestDemoTabs`): workgroups whose window opens in
    /// the overview.
    static var demoOpensGrid: Set<UUID> = []
    #endif

    /// What the window shows, as its Terminal View lists it (D99): its tabs, or its overview as a grid or a
    /// carousel. Grid or carousel is kept for the device.
    private var viewChoice: Binding<TerminalViewChoice> {
        Binding(get: { TerminalViewChoice(currentPresentation, style: overviewStyle) },
                set: { choice in
                    if let style = choice.style { overviewStyle = style }
                    #if os(iOS)
                    if choice != .tabs, currentPresentation == .tabs { overviewSelection = selectedSessionID }
                    #endif
                    withAnimation(.easeInOut(duration: 0.25)) { currentPresentation = choice.presentation }
                })
    }

    private var currentPresentation: LayoutPreset.OpeningView {
        get {
            #if os(visionOS)
            return spatialPresentation.mode
            #else
            return phonePresentation
            #endif
        }
        nonmutating set {
            #if os(visionOS)
            spatialPresentation.mode = newValue
            #else
            phonePresentation = newValue
            #endif
        }
    }

    var body: some View {
        #if os(visionOS)
        let _ = TerminalRefreshCounts.shared.note(.windows)
        #endif
        Group {
            if let workgroup = sessionManager.workgroup(for: workgroupID) {
                let sessions = liveSessions(in: workgroup)
                if sessions.isEmpty {
                    missingWorkgroupContent
                } else {
                    terminalTabs(workgroup: workgroup, sessions: sessions)
                }
            } else {
                missingWorkgroupContent
            }
        }
        .sheet(isPresented: $showingSavedHostPicker) {
            savedHostPicker
        }
        .alert("Unable to Open Terminal", isPresented: connectionFailureBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(connectionFailureMessage ?? "The saved host could not be opened.")
        }
        .alert("Close Connection?", isPresented: Binding(get: { closingSession != nil },
                                                          set: { if !$0 { closingSession = nil } })) {
            Button("Close Tab", role: .destructive) {
                if let session = closingSession { closeSessionTab(session) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You have an active SSH connection to \(closingSession?.server.name ?? "this machine").")
        }
        .sheet(item: $infoSession) { session in
            TerminalSessionInfoView(title: TerminalWorkgroupOpening.label(session, on: .tabBar),
                                    infos: [session.sessionInfo()],
                                    refresh: { [await session.sessionInfoAskingTheMachine()] },
                                    done: { infoSession = nil },
                                    coordination: coordinationBinding(for: session))
                #if os(iOS)
                .presentationDetents([.medium, .large])
                #endif
        }
        .alert(coordinationProblem?.title ?? "", isPresented: Binding(get: { coordinationProblem != nil },
                                                                      set: { if !$0 { coordinationProblem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(coordinationProblem?.message ?? "")
        }
        .alert("Rename Tab", isPresented: renamingBinding) {
            TextField("Tab Name", text: $renameText)
            Button("Rename") { renamingSession?.rename(to: renameText) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Leave it blank to use the automatic name. In tmux, every device shows the name.")
        }
        #if os(visionOS)
        .ornament(visibility: showsRefreshCounts ? .visible : .hidden, attachmentAnchor: .scene(.top),
                  contentAlignment: .bottom) {
            // Read only, and wholly above the window: no place for a pointer, which would stay in it
            // (`GlassSpatialPointerSurface`, 2026-12-02).
            if showsRefreshCounts { TerminalRefreshCountsView().allowsHitTesting(false) }
        }
        #endif
        .onAppear {
            sessionManager.serverManager.loadServersIfNeeded()
            synchronizeSelection()
            connectShownTerminals()
            #if DEBUG
            if Self.demoOpensGrid.remove(workgroupID) != nil { demoOpenOverview() }
            #endif
            #if DEBUG && os(visionOS)
            // Screenshots only: `--demo-sidebar-toggle` in a `--ui-testing` run hides the sidebar a
            // few seconds in and shows it again, for the window following it (2026-10-21).
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--ui-testing"), arguments.contains("--demo-sidebar-toggle") {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(12))
                    showsSidebar = false
                    try? await Task.sleep(for: .seconds(10))
                    showsSidebar = true
                }
            }
            #endif
        }
        // A link held on a path (2026-10-15): Open in Editor, Show in Files and Watch Log File for
        // each terminal here, again as terminals come and go.
        .task(id: sessionManager.workgroup(for: workgroupID)?.sessionIDs ?? []) {
            for session in sessionManager.sessions(inWorkgroup: workgroupID) {
                TerminalPathActions.install(on: session) { [weak session] path in
                    if let session { watchFile(path, printedBy: session) }
                }
                #if os(visionOS)
                // Its output, for the orb's pulse.
                let id = session.id
                session.terminalHostModel.onOutputActivity = { [weak activity] in activity?.note(id) }
                #endif
            }
        }
        #if os(visionOS)
        // Auto-focus on activity: in the grid, the terminal printing comes forward.
        // Watched by a view of its own: the terminal that printed last changes with every chunk
        // from another, and this whole window, its bar and tools menu with it, was drawn again for
        // each — forty times a second with five agents at work, and the gear took no pinch (the
        // owner, 2026-10-27: "the hyper refresh is back and the gear no longer works").
        .background {
            if followsActivity, presentation != .tabs {
                TerminalActivityFollower(activity: activity, front: { selectedSessionID }) { printing in
                    if selectedSessionID != printing { selectedSessionID = printing }
                }
            }
        }
        // Shown again without appearing anew: grown back from its orb, or the app back in front.
        .background { VisionTerminalShownAgain(shown: connectShownTerminals) }
        #endif
        .onChange(of: liveSelectedSessionID) { _, newSelection in
            if selectedSessionID != newSelection {
                selectedSessionID = newSelection
            }
        }
        .onChange(of: selectedSessionID) { _, newSelection in
            guard let newSelection else { return }
            sessionManager.selectSession(newSelection, inWorkgroup: workgroupID)
            connectShownTerminals()
        }
        // W15: a workgroup whose last tab moved to another window, or that Active closed, is
        // gone: its window closes, as a Mac window does when its last tab leaves; an iPhone or
        // iPad goes back to the library.
        .onChange(of: sessionManager.workgroup(for: workgroupID) == nil) { wasGone, isGone in
            if !wasGone, isGone { leaveEmptiedWorkgroup() }
        }
        .focusedSceneValue(
            \.platformNewTerminalAction,
            PlatformNewTerminalAction(title: "New Terminal Tab") {
                showingSavedHostPicker = true
            }
        )
        // W20, W22: this window's own settings, for every terminal, card and sheet in it — and for
        // its glass (`GlassLayeredWindow`). A terminal moved in takes them, since it is drawn here
        // now. The workgroup's id is where This Window writes them.
        .glassWindowOverrides(sessionManager.workgroup(for: workgroupID)?.windowSettings ?? GlassWindowOverrides())
        .environment(\.terminalWorkgroupID, workgroupID)
        #if os(visionOS)
        // The window's glass, once, behind every terminal, card and message in it: the window is
        // plain, and this is as much of Apple's glass as its Blur asks for (2026-10-10). The same
        // glass every plain Glass window draws (`GlassSpatialWindowGlass`, W28).
        .glassSpatialWindowGlass(strength: windowLook.windowGlass(reduceTransparency: reduceTransparency))
        // Shrinks into an orb with the terminal in front live on its face (2026-10-15).
        .glassSessionOrb(orbFace)
        #endif
    }

    #if os(visionOS)
    /// Auto-focus on activity (the owner, 2026-10-15): the window's own, in This Window, else the
    /// saved Workgroup's it was opened from, else on (2026-10-26).
    private var followsActivity: Bool {
        sessionManager.workgroup(for: workgroupID)?.windowSettings[TerminalWindowSettings.autoFocusOnActivity]
            ?? settingsManager.layoutPresets.first { $0.id == workgroupID }?.autoFocusOnActivity
            ?? LayoutPreset.followsActivityByDefault
    }

    /// This window as its orb: the terminal in front, live; pulsing while a terminal here prints, when
    /// the window has Auto-focus on activity (the owner's choice of switch).
    private var orbFace: GlassSessionOrbFace {
        let workgroup = sessionManager.workgroup(for: workgroupID)
        let title = workgroup.map { GlassTerminalCapability.title(of: $0, live: liveSessions(in: $0)) } ?? "Terminal"
        let sessionManager = sessionManager, workgroupID = workgroupID
        let activity = activity, follows = followsActivity, selected = selectedSessionID
        let tabs = workgroup.map { liveSessions(in: $0) } ?? []
        let markColor = windowLook.tintColor ?? workgroup?.colorTag.color ?? .secondary
        return GlassSessionOrbFace(
            title: title, symbolName: "terminal", pulses: followsActivity && activity.isBusy,
            // With two or more terminals the view menu offers the orb; alone, the bar's button does.
            tabs: tabs.map { session in
                GlassSessionOrbTab(
                    id: session.id.uuidString,
                    title: TerminalWorkgroupOpening.label(session, on: .tabOrnament),
                    symbolName: "terminal",
                    tint: VisionTerminalStatus.color(for: session.state),
                    // Its agent, in its colour and pulsing while it works, as its sidebar row shows it; what it
                    // wants glowing behind it (`GlassAttention`).
                    icon: AnyView(TerminalSessionMark(session: session, color: markColor, size: GlassSessionOrbTab.iconSize,
                                                      showsAttention: true)),
                    picture: { [weak session] in
                        session?.terminalHostModel.previewImage(maxPixelWidth: 400).map(Image.init(uiImage:))
                    },
                    select: { _ = sessionManager.selectSession(session.id, inWorkgroup: workgroupID) })
            },
            showsButton: tabs.count < 2,
            // Waits in the dock as the row Active lists it by, and brings its machine's other
            // services onto the ring (D88).
            dockID: GlassTerminalCapability.sessionID(workgroupID: workgroupID),
            endpointIDs: tabs.map { EndpointID(rawValue: $0.server.id) },
            kind: .ssh,
            attention: { GlassAttention.first(tabs.map(\.terminalHostModel.attention)) }
        ) {
            // The terminal in front, or the one printing where the window follows activity (the
            // owner: "front tab, or whichever is active"). Read as the orb draws, not as the window
            // does (`TerminalActivityFollower`).
            let shown = (follows ? activity.lastSessionID : nil) ?? selected
            let front = shown.flatMap { sessionManager.session(for: $0) } ?? sessionManager.selectedSession(inWorkgroup: workgroupID)
            return front?.terminalHostModel.previewImage(maxPixelWidth: 400).map(Image.init(uiImage:))
        }
    }
    #endif

    #if os(visionOS)
    /// The canvas look of this window: its own settings over the terminal settings.
    private var windowLook: TerminalLook {
        TerminalLook.resolved(sessionManager.workgroup(for: workgroupID)?.windowSettings ?? GlassWindowOverrides(),
                              settings: settingsManager)
    }
    #endif

    private var liveSelectedSessionID: UUID? {
        sessionManager.workgroup(for: workgroupID)?.selectedSessionID
    }

    // MARK: Names (W11, 2026-10-09)
    //
    // Every label here — the tab ornament, the tab bar, the grid's cards, the iPhone's
    // switcher — is `TerminalWorkgroupOpening.label`, so a name kept on a session shows on all of
    // them: the headset's ornament and grid each read the server's name for itself.

    /// Under the name: in a repository its name and branch, then the machine.
    private func machineLine(of session: TerminalSession) -> String {
        let machine = "\(session.server.username)@\(session.server.host)"
        return session.repositoryLine.map { "\($0) · \(machine)" } ?? machine
    }

    private var renamingBinding: Binding<Bool> {
        Binding(get: { renamingSession != nil }, set: { if !$0 { renamingSession = nil } })
    }

    private func beginRename(_ session: TerminalSession) {
        renameText = session.givenName ?? ""
        renamingSession = session
    }

    /// The Mac's tab menu, for one terminal: Rename Tab…, and Use Automatic Name once named.
    @ViewBuilder
    private func renameActions(for session: TerminalSession,
                               run: @escaping (@escaping () -> Void) -> Void = { $0() }) -> some View {
        // Its tmux session and the rest (2026-11-19, the owner: "a right click > Get Info...").
        Button("Get Info…", systemImage: "info.circle") { run { infoSession = session } }
        if session.survivesClose, let name = session.tmuxSessionName {
            Button("Copy tmux Session Name", systemImage: "doc.on.doc") { run { TerminalSessionInfo.copy(name) } }
        }
        // As the Mac's tab menu has it, for a terminal on a Mac whose own Glass Power Tools runs (D124).
        if let coordination = coordinationBinding(for: session, run: run) {
            Toggle(isOn: coordination) { Label("Allow Coordination", systemImage: "person.2.wave.2") }
                .disabled(session.tmuxSessionName.map {
                    TerminalWorkerFollower.shared.isAsking(TerminalFollowedSession(machine: session.server.id, name: $0))
                } ?? false)
            Divider()
        }
        Button("Rename Tab…", systemImage: "pencil") { run { beginRename(session) } }
        if session.givenName != nil {
            Button("Use Automatic Name", systemImage: "arrow.uturn.backward") { run { session.rename(to: nil) } }
        }
    }

    // MARK: Allow Coordination (D124, 2026-12-19)
    //
    // The owner, on the headset: "I can't create a new terminal on [his Mac] and set it to allow agents. In fact I can't
    // see that feature at all", then "build the coordination from the headset and ios". A terminal here in tmux on a Mac
    // whose own Glass Power Tools runs has the Mac's switch, in its menu and Get Info. Turned on, the Mac's app opens the
    // terminal's window there if it hasn't, and allows its tab; the tabs its agent opens follow here as they open.

    /// The switch for `session`, when its Mac can be asked: in tmux there with its session known (when tmux made it),
    /// that Mac's app running (as the last look at it found), and not a tab an agent opened (one level only). While a
    /// request is on its way the switch shows it and takes no other, so two can't cross.
    private func coordinationBinding(for session: TerminalSession,
                                     run: @escaping (@escaping () -> Void) -> Void = { $0() }) -> Binding<Bool>? {
        let follower = TerminalWorkerFollower.shared
        guard session.survivesClose, let name = session.tmuxSessionName, session.tmuxSessionCreated != nil,
              session.tmuxDriver == nil, let app = follower.glassApps[session.server.id] else { return nil }
        let followed = TerminalFollowedSession(machine: session.server.id, name: name)
        return Binding(get: { follower.allowsCoordination(followed) },
                       set: { allow in
                           guard !follower.isAsking(followed) else { return }
                           run { askCoordination(allow, for: session, followed, app: app) }
                       })
    }

    private func askCoordination(_ allow: Bool, for session: TerminalSession, _ followed: TerminalFollowedSession,
                                 app: String) {
        let follower = TerminalWorkerFollower.shared
        follower.beginAsking(allow, for: followed)
        Task {
            let problem = await TerminalCoordinationAsk.ask(allow, for: session, app: app)
            follower.finishAsking(for: followed, done: problem == nil)
            if let problem {
                coordinationProblem = (allow ? "Couldn't Allow Coordination" : "Couldn't Stop Coordination", problem)
            }
        }
    }

    /// A tab's menu, as the Mac's names it. `run` carries out the chosen action; from the iPhone's tab list it also
    /// closes the list.
    @ViewBuilder
    private func tabActions(for session: TerminalSession,
                            run: @escaping (@escaping () -> Void) -> Void = { $0() }) -> some View {
        renameActions(for: session, run: run)
        TerminalTabMoveActions(workgroupID: workgroupID, canMoveToNewWindow: canMoveToNewWindow,
                               moveToNewWindow: { run { moveToNewWindow(session) } },
                               move: { destination in run { move(session, to: destination) } })
        Divider()
        // As a Mac's sidebar row and the family's tab bar have it (2026-10-31: the owner had two
        // disconnected tabs on Vision Pro, and nothing closed them). A tab in tmux leaves its
        // session running.
        Button("Close Tab", systemImage: "xmark", role: .destructive) { run { requestCloseTab(session) } }
    }

    /// Close Tab from a tab's menu: asking first only when closing stops work, as the terminal's
    /// own Disconnect does.
    private func requestCloseTab(_ session: TerminalSession) {
        if settingsManager.confirmBeforeClosing && session.closeStopsWork {
            closingSession = session
        } else {
            closeSessionTab(session)
        }
    }

    // MARK: An agent's terminals collapsed under it (D126)

    /// Which of the window's terminals its sidebar or tab list shows, with each agent's collapsed under it where asked;
    /// and the terminal whose agent opened each, by id.
    private func agentFold(_ sessions: [TerminalSession]) -> (GlassAgentFold<UUID>, [UUID: UUID]) {
        let drivers = Dictionary(sessions.compactMap { session in session.driver(in: sessions).map { (session.id, $0.id) } },
                                 uniquingKeysWith: { first, _ in first })
        let fold = GlassAgentFold(sessions.map { session in
            GlassAgentFold.Row(id: session.id, driver: drivers[session.id], inFront: session.id == selectedSessionID,
                               attention: { session.terminalHostModel.attention },
                               working: { TerminalSessionMark.working(session) })
        }, collapsing: Set(sessions.lazy.filter(\.collapsesAgentsTabs).map(\.id)))
        return (fold, drivers)
    }

    /// The rows shown, each with its place among all the window's terminals, which a drop on it goes by.
    private static func shownRows(_ sessions: [TerminalSession],
                                  _ fold: GlassAgentFold<UUID>) -> [(offset: Int, element: TerminalSession)] {
        let shown = Set(fold.shown)
        return sessions.enumerated().filter { shown.contains($0.element.id) }
    }

    /// Collapses the terminals `session`'s agent opened under it, or shows them again (D126; the owner, 2026-12-20: "We
    /// should be able to 'turn up' a tab with kids to simplify the tab display"). Kept with the window's record.
    private func toggleFold(_ session: TerminalSession) {
        withAnimation(.snappy) { session.collapsesAgentsTabs.toggle() }
    }

    /// Collapse or Expand in a row's menu, for a terminal whose agent opened others here.
    @ViewBuilder
    private func foldAction(for session: TerminalSession, in fold: GlassAgentFold<UUID>) -> some View {
        if let folded = fold.folded(session.id) {
            Button(folded ? GlassAgentFoldWords.expand(0) : GlassAgentFoldWords.collapse,
                   systemImage: folded ? GlassAgentFoldWords.expandSymbol : GlassAgentFoldWords.collapseSymbol) {
                toggleFold(session)
            }
        }
    }

    // MARK: Moving tabs (W15, 2026-10-09)
    //
    // The owner, on the Vision Pro: "We also have no way to move tabs from one window to another."
    // A tab's menu moves it — its terminal still running, the same session — to a new window or
    // into another open one, whose name the menu shows as Active does. On Vision Pro a grid card
    // also drags onto another terminal window. A window whose last tab leaves closes.
    //
    // W26 (2026-10-10): "we still don't have a way to combine two independent terminal windows
    // there's no tab to drag between". A window with one terminal shows no tab bar, so the same
    // moves are in the terminal's tools menu, and on Vision Pro its title drags as a card does.

    /// A new window for a tab that leaves others behind; on iPhone there is only the one window.
    private var canMoveToNewWindow: Bool {
        guard TerminalTabMoves.canMoveToNewWindow(from: workgroupID, in: sessionManager) else { return false }
        #if os(visionOS)
        return true
        #else
        return supportsMultipleWindows && runtime != nil
        #endif
    }

    /// The same moves, for a terminal's tools menu and its title (W26): a window with one terminal
    /// has no tab bar to hold them. Handed down rather than rebuilt in the terminal, since opening,
    /// bringing forward and closing windows is this view's.
    private var tabMoving: TerminalTabMoving {
        TerminalTabMoving(canMoveToNewWindow: canMoveToNewWindow,
                          moveToNewWindow: { moveToNewWindow($0) },
                          move: { move($0, to: $1) })
    }

    private func moveToNewWindow(_ session: TerminalSession) {
        guard let created = TerminalTabMoves.moveToNewWorkgroup(session.id, in: sessionManager) else { return }
        #if os(visionOS)
        openWindow(id: "terminal", value: created)
        #else
        // A new library window, which shows the workgroup as it appears.
        runtime?.requestWindow(showing: created)
        openWindow(id: "main")
        #endif
        afterMovingOut()
    }

    private func move(_ session: TerminalSession, to destination: UUID) {
        guard case .moved(let sourceClosed) = TerminalTabMoves.move(session.id, to: destination, at: nil,
                                                                    in: sessionManager) else { return }
        #if os(visionOS)
        // Brings the window it went to forward.
        openWindow(id: "terminal", value: destination)
        #else
        // The last tab gone, the screen follows it rather than going back to the library.
        if sourceClosed { iOSRouter.showTerminal(workgroupID: destination) }
        #endif
        afterMovingOut()
    }

    private func afterMovingOut() {
        if sessionManager.workgroup(for: workgroupID) == nil {
            leaveEmptiedWorkgroup()
        } else {
            synchronizeSelection()
        }
    }

    /// This workgroup is gone: on Vision Pro its window closes; on iPhone and iPad, a window still
    /// showing it goes back to the library.
    private func leaveEmptiedWorkgroup() {
        guard !didLeaveEmptiedWorkgroup else { return }
        didLeaveEmptiedWorkgroup = true
        #if os(visionOS)
        dismiss()
        #else
        if iOSRouter.terminalWorkgroupID == workgroupID { iOSRouter.showConnections() }
        #endif
    }

    #if os(visionOS)
    /// Tabs dragged here: from another window they move in at `index` (nil: after the last) and
    /// are selected; from this one, one takes the place it is dropped on.
    @discardableResult
    private func acceptDroppedTabs(_ tabs: [TerminalTabTransfer], at index: Int?) -> Bool {
        var moved = false
        var position = index
        // An agent's tabs come with it (`TerminalTabMoves.agentsTabs`): one of them dropped too is here already.
        var carried = Set<UUID>()
        for tab in tabs where !carried.contains(tab.sessionID) {
            let before = Set(sessionManager.workgroup(for: workgroupID)?.sessionIDs ?? [])
            switch TerminalTabMoves.move(tab.sessionID, to: workgroupID, at: position, in: sessionManager) {
            case .refused:
                continue
            case .reordered:
                moved = true
            case .moved:
                moved = true
                let arrived = Set(sessionManager.workgroup(for: workgroupID)?.sessionIDs ?? []).subtracting(before)
                carried.formUnion(arrived)
                position = position.map { $0 + arrived.count }
            }
        }
        if moved { synchronizeSelection() }
        return moved
    }
    #endif

    private var connectionFailureBinding: Binding<Bool> {
        Binding(
            get: { connectionFailureMessage != nil },
            set: { isPresented in
                if !isPresented {
                    connectionFailureMessage = nil
                }
            }
        )
    }

    private var savedHostPicker: some View {
        NavigationStack {
            Group {
                if sessionManager.serverManager.servers.isEmpty {
                    ContentUnavailableView {
                        Label("No Saved Hosts", systemImage: "server.rack")
                    } description: {
                        Text("Add a server in Connections before opening another terminal tab.")
                    } actions: {
                        Button("Open Connections", systemImage: "sidebar.left") {
                            showingSavedHostPicker = false
                            showConnections()
                        }
                    }
                } else {
                    List(sessionManager.serverManager.servers) { server in
                        Button {
                            openSavedHost(server)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "circle.fill")
                                    .foregroundStyle(server.colorTag.color)
                                    .accessibilityHidden(true)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(server.name)
                                        .fontWeight(.semibold)
                                    Text("\(server.username)@\(server.host):\(server.port)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if openingServerID == server.id {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                            }
                            .contentShape(Rectangle())
                            .frame(minHeight: 60)
                        }
                        .buttonStyle(.plain)
                        .disabled(openingServerID != nil)
                        .accessibilityLabel("Open \(server.name) in this workgroup")
                    }
                }
            }
            .navigationTitle("New Terminal Tab")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showingSavedHostPicker = false
                    }
                }
            }
        }
        .alert("Unable to Open Terminal", isPresented: connectionFailureBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(connectionFailureMessage ?? "The saved host could not be opened.")
        }
    }

    private var missingWorkgroupContent: some View {
        ContentUnavailableView {
            Label("Terminal Workgroup Closed", systemImage: "rectangle.stack.badge.minus")
        } description: {
            Text("This terminal window no longer has any live sessions.")
        } actions: {
            Button("Open Connections", systemImage: "sidebar.left") {
                showConnections()
            }
        }
    }

    @ViewBuilder
    private func terminalTabs(
        workgroup: TerminalWorkgroup,
        sessions: [TerminalSession]
    ) -> some View {
        #if os(visionOS)
        spatialTerminalTabs(workgroup: workgroup, sessions: sessions)
            // A container of its own, or its name is every view's inside it: the sidebar's rows lost
            // theirs (2026-10-21), as the iPhone's controls had.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("terminal-workgroup-tabs")
        #else
        if Self.usesCompactPhoneNavigation {
            NavigationStack {
                compactTerminalTabs(workgroup: workgroup, sessions: sessions)
                    .overlay { phoneOverview(workgroup: workgroup, sessions: sessions) }
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
                    .toolbar(.hidden, for: .tabBar)
                    .toolbar {
                        terminalNavigationToolbar(
                            sessions: sessions,
                            includesSessionSwitcher: true
                        )
                    }
                    // The way out of this session and into any other. On a phone the terminal
                    // swaps the library root, so leaving it is `showConnections()`.
                    .glassActiveConnectionsToolbar(show: runtime?.showActiveConnections,
                                                   dismissCurrent: { iOSRouter.showConnections() })
                    // With a hardware keyboard, the terminal fills the screen and the bars float over it, hiding
                    // after two seconds (the owner, 2026-12-01).
                    .glassAutoHidingBars()
                    // A container of its own, or the name is every control's inside it, and a
                    // test finds none of them by theirs (2026-10-21, the Duo's laptop bar).
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("terminal-workgroup-tabs")
            }
        } else {
            NavigationStack {
                adaptiveTerminalTabs(workgroup: workgroup, sessions: sessions)
                    .overlay { phoneOverview(workgroup: workgroup, sessions: sessions) }
                    .navigationBarTitleDisplayMode(.inline)
                    .defaultAdaptableTabBarPlacement(.tabBar)
                    .toolbar {
                        terminalNavigationToolbar(
                            sessions: sessions,
                            includesSessionSwitcher: false
                        )
                    }
                    .toolbarBackground(.automatic, for: .tabBar)
                    .glassActiveConnectionsToolbar(show: runtime?.showActiveConnections,
                                                   dismissCurrent: { iOSRouter.showConnections() })
                    .glassAutoHidingBars()
                    // A container of its own, or the name is every control's inside it, and a
                    // test finds none of them by theirs (2026-10-21, the Duo's laptop bar).
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("terminal-workgroup-tabs")
            }
        }
        #endif
    }

    #if os(visionOS)
    private func spatialTerminalTabs(
        workgroup: TerminalWorkgroup,
        sessions: [TerminalSession]
    ) -> some View {
        // The window's tabs are its sidebar, as a Mac window's are, once it holds two terminals (the
        // owner, 2026-10-21). They were Apple's tab bar, which Apple keeps for an app's sections:
        // a column of identical terminal symbols at the window's side until looked at, one short
        // line each, covering the terminal while open. A sidebar row says where each is, shows its
        // agent at work, and drags.
        VisionTerminalSidebarLayout(hasTabs: sessions.count > 1, wanted: showsSidebar, showsTabs: presentation == .tabs) {
            terminalSidebar(workgroup: workgroup, sessions: sessions)
        } detail: {
            spatialTerminals(sessions: sessions)
        }
        .onChange(of: sessions.count, initial: true) { _, count in
            if count < 2 { presentation = .tabs }
        }
        .onChange(of: presentation) { _, mode in
            if sessions.count < 2, mode != .tabs { presentation = .tabs }
        }
    }

    /// The sidebar: each terminal as a Mac tab's row. A pinch shows it; a pinch held offers its
    /// menu, and moving the hand drags it — onto another terminal window to move it there, onto
    /// another row here to take that place, or into empty space for a window of its own.
    private func terminalSidebar(workgroup: TerminalWorkgroup, sessions: [TerminalSession]) -> some View {
        // **Rows of our own, not a `List`** (the owner, 2026-10-22: "drag tabs to reorder should
        // work, too. doens't."). A `List` takes no drop of a row dragged from inside it, whether on
        // a row, through `onMove` or through the list's own drop (seen in the visionOS simulator, in
        // the ornament and in the window alike: the row lifted, followed the hand, and nothing
        // moved), as others have found on iOS (Apple's forums, "dropDestination does not work
        // inside List"). Each row is a button, highlighted when looked at and tinted when shown, as
        // the family's own tab rows are (`GlassWorkspaceTabBar`).
        // Each agent's terminals collapsed under it where asked (D126), as on a Mac's sidebar.
        let (fold, drivers) = agentFold(sessions)
        let branches = fold.branches(drivers: drivers)
        let rows = Self.shownRows(sessions, fold)
        return ScrollView {
            VStack(spacing: 2) {
                VStack(spacing: 2) {
                ForEach(rows, id: \.element.id) { index, session in
                    let shown = selectedSessionID == session.id
                    let shape = RoundedRectangle(cornerRadius: Self.sidebarRowCornerRadius, style: .continuous)
                    Button {
                        selectedSessionID = session.id
                    } label: {
                        // A worker under its driver, joined by the tree's line, as on a Mac's sidebar (agent tabs,
                        // 2026-11-28: the owner's Vision Pro "main tab didn't spawn its kids").
                        VisionTerminalSidebarRow(session: session, color: windowLook.tintColor ?? workgroup.colorTag.color,
                                                 branch: branches[session.id] ?? .none,
                                                 isWorker: drivers[session.id] != nil,
                                                 driverName: drivers[session.id]
                                                    .flatMap { id in sessions.first { $0.id == id } }
                                                    .map { TerminalWorkgroupOpening.label($0, on: .tabBar) },
                                                 collapsed: fold.collapsed[session.id])
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(shown ? AnyShapeStyle(Color.primary.opacity(0.12)) : AnyShapeStyle(Color.clear), in: shape)
                            .contentShape(.hoverEffect, shape)
                            .contentShape(shape)
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    // The row's own, before the fold target: after it, they named and marked its button too, a fifth
                    // "row" selected with the row (2026-12-20, the first UI run).
                    .accessibilityAddTraits(shown ? .isSelected : [])
                    .accessibilityIdentifier("vision-terminal-sidebar-row-\(session.id.uuidString)")
                    // A pinch at its leading edge, where its bar is, or on the count under its mark collapses the
                    // terminals its agent opened, or expands them (D126). Over the row's padding, which its bar is in.
                    .glassAgentFoldTarget(fold.folded(session.id), hidden: fold.collapsed[session.id]?.hidden ?? 0,
                                          name: TerminalWorkgroupOpening.label(session, on: .tabBar), outset: 0,
                                          identifier: "vision-terminal-sidebar-fold-\(session.id.uuidString)") {
                        toggleFold(session)
                    }
                    .contextMenu {
                        foldAction(for: session, in: fold)
                        tabActions(for: session)
                    }
                    .onDrag {
                        TerminalTabDrag.itemProvider(TerminalTabTransfer(workgroupID: workgroupID, sessionID: session.id))
                    }
                    // Let go on a row, it takes that row's place, as on a Mac's sidebar: a row of
                    // this window to reorder, or a tab from another.
                    .dropDestination(for: TerminalTabTransfer.self) { tabs, _ in
                        acceptDroppedTabs(tabs, at: index)
                    }
                }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sidebarRowsHeight = $0 }
                // The space below the rows, down to the sidebar's foot (a scroll view stretches
                // nothing, so it is sized): held, what the bar's + lists, as a Mac window's sidebar
                // offers in its empty space (the owner, 2026-10-27: "there's no context menu in the
                // empty space in a tab sidebar in visionOS"). A pinch does nothing, as a click there
                // on a Mac does; nothing lights where nothing is. VoiceOver hears it as New Terminal
                // Tab, which opens the picker as the bar's + does, the menu's choices its actions.
                Button {} label: {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: max(44, sidebarHeight - sidebarRowsHeight - 10))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .hoverEffectDisabled()
                .contextMenu {
                    Button("New Terminal Tab…", systemImage: "plus") { showingSavedHostPicker = true }
                    TerminalNewTabMenuItems(open: { openSavedHost($0, tmux: $1) })
                }
                .accessibilityLabel("New Terminal Tab")
                .accessibilityAction { showingSavedHostPicker = true }
                .accessibilityIdentifier("vision-terminal-sidebar-empty")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sidebarHeight = $0 }
        // A tab from another window let go below the rows joins after the last.
        .dropDestination(for: TerminalTabTransfer.self) { tabs, _ in
            acceptDroppedTabs(tabs, at: nil)
        }
        .accessibilityIdentifier("vision-terminal-sidebar")
        // The window's name, its Workgroup's, its lead's or its machine's, in the header every Glass window's
        // sidebar has.
        .glassSpatialColumn(GlassTerminalCapability.windowName(of: workgroup, live: sessions))
    }

    /// Every terminal in the window, the one shown in front, and the grid over them.
    private func spatialTerminals(sessions: [TerminalSession]) -> some View {
        ZStack {
            ForEach(sessions) { session in
                let active = presentation == .tabs && selectedSessionID == session.id
                TerminalWindowView(
                    session: session,
                    ownsSessionLifecycle: false,
                    showsConnectionOrnament: true,
                    isTerminalActive: active,
                    onNewTerminalTab: { showingSavedHostPicker = true },
                    onOpenTerminal: { openSavedHost($0, tmux: $1) },
                    onSessionRequestedClose: { closeSessionTab(session) }
                )
                .environment(\.visionTerminalPresentation, sessions.count > 1 ? viewChoice : nil)
                .environment(\.visionTerminalSidebar, sessions.count > 1 ? $showsSidebar : nil)
                // A grid card or a terminal's title from another window, dropped on the terminal: it
                // joins this window. This window's own title let go over it changes nothing (W26).
                .environment(\.terminalTabDrop, { tabs in
                    _ = acceptDroppedTabs(TerminalTabMoves.arriving(tabs, at: workgroupID, in: sessionManager), at: nil)
                })
                // W26: its tools menu and its title move it, with one terminal in the window or many.
                .environment(\.terminalTabMoving, tabMoving)
                .opacity(active ? 1 : 0)
                .allowsHitTesting(active)
                .accessibilityHidden(!active)
            }
            if presentation != .tabs {
                // Each tile draws its terminal's own picture on the window's glass (D99): a second, shared
                // panel would obscure passthrough between them.
                TerminalWindowOverview(
                    title: sessionManager.workgroup(for: workgroupID).map { GlassTerminalCapability.title(of: $0, live: sessions) } ?? "Terminal",
                    sessions: sessions, selection: $selectedSessionID, style: overviewStyle,
                    open: { id in
                        selectedSessionID = id
                        presentation = .tabs
                    },
                    close: { presentation = .tabs },
                    moving: TerminalOverviewMoving(workgroupID: workgroupID) { tabs, index in
                        acceptDroppedTabs(tabs, at: index)
                    }
                ) { session in
                    tabActions(for: session)
                }
                // A tab from another window dropped anywhere but on a tile joins after the last.
                .dropDestination(for: TerminalTabTransfer.self) { tabs, _ in
                    acceptDroppedTabs(tabs, at: nil)
                }
                .transition(.opacity)
            }
        }
        // The overview's controls: Apple's toolbar ornament, as a terminal's are (W31), and in the same place.
        // Never both: in the overview no terminal is in front, so none contributes its own.
        .toolbar {
                    if presentation != .tabs && sessions.count > 1 {
                        ToolbarItemGroup(placement: .bottomOrnament) {
                            VisionTerminalPresentationPicker(selection: viewChoice)
                            // Icons only, as the toolbar draws a label by default.
                            Button("Previous", systemImage: "chevron.left") {
                                moveOverviewSelection(-1, sessions: sessions)
                            }
                            Button("Next", systemImage: "chevron.right") {
                                moveOverviewSelection(1, sessions: sessions)
                            }
                            Button("Open Terminal", systemImage: "arrow.up.forward") {
                                presentation = .tabs
                            }
                            .labelStyle(.titleAndIcon)
                        }
                    }
        }
    }

    private func moveOverviewSelection(_ delta: Int, sessions: [TerminalSession]) {
        guard !sessions.isEmpty else { return }
        let index = sessions.firstIndex { $0.id == selectedSessionID } ?? 0
        selectedSessionID = sessions[min(sessions.count - 1, max(0, index + delta))].id
    }
    #endif

    private func adaptiveTerminalTabs(
        workgroup: TerminalWorkgroup,
        sessions: [TerminalSession]
    ) -> some View {
        TabView(selection: $selectedSessionID) {
            TabSection(GlassTerminalCapability.windowName(of: workgroup, live: sessions)) {
                ForEach(sessions) { session in
                    terminalTab(session: session, workgroup: workgroup)
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }

    #if os(iOS)
    private func compactTerminalTabs(
        workgroup: TerminalWorkgroup,
        sessions: [TerminalSession]
    ) -> some View {
        ZStack {
            // A slot that has never connected has nothing to keep on screen: its terminal is
            // made when it is shown (W4b). Connected ones stay, hidden, as before.
            ForEach(sessions.filter { $0.id == (selectedSessionID ?? workgroup.selectedSessionID) || $0.state != .disconnected }) { session in
                let active = (selectedSessionID ?? workgroup.selectedSessionID) == session.id
                TerminalWindowView(
                    session: session,
                    ownsSessionLifecycle: false,
                    showsConnectionOrnament: false,
                    isTerminalActive: active,
                    onNewTerminalTab: { showingSavedHostPicker = true },
                    onOpenTerminal: { openSavedHost($0, tmux: $1) },
                    onSessionRequestedClose: { closeSessionTab(session) }
                )
                .opacity(active ? 1 : 0)
                .allowsHitTesting(active)
                .accessibilityHidden(!active)
                // A tab out of sight keeps its size while the keyboard comes and goes: it shrank too, and told its
                // tmux window, which another device shared, a few rows (108×4 under the keyboard of a phone on its
                // side, 2026-12-01, from the phone's diagnostics file). Shown, it takes the keyboard's room like the
                // tab it replaces.
                .ignoresSafeArea(.keyboard, edges: active ? [] : .all)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("terminal-workgroup-session-\(session.id.uuidString)")
            }
        }
        // An iPhone Duo stood like a laptop shows the window's tabs below the fold (D93).
        .environment(\.terminalFoldTabs, TerminalFoldTabs(
            sessions: sessions, selected: selectedSessionID ?? workgroup.selectedSessionID,
            select: { selectedSessionID = $0 }, newTab: { showingSavedHostPicker = true }))
    }
    #endif

    private func terminalTab(
        session: TerminalSession,
        workgroup: TerminalWorkgroup
    ) -> some TabContent<UUID?> {
        Tab(value: Optional(session.id)) {
            TerminalWindowView(
                session: session,
                ownsSessionLifecycle: false,
                showsConnectionOrnament: false,
                isTerminalActive: selectedSessionID == session.id,
                onNewTerminalTab: {
                    showingSavedHostPicker = true
                },
                onOpenTerminal: { openSavedHost($0, tmux: $1) },
                onSessionRequestedClose: {
                    closeSessionTab(session)
                }
            )
            // iPad (W26): a tab's own menu is drawn only in the sidebar, so Tools moves it too.
            .environment(\.terminalTabMoving, tabMoving)
            // With a hardware keyboard, under the tab bar too, which hides with the others (2026-12-01).
            .glassAutoHidingBarsInside()
            // A container of its own, so the controls inside keep their names (2026-10-21).
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("terminal-workgroup-session-\(session.id.uuidString)")
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TerminalWorkgroupOpening.label(session, on: .tabBar))
                        .lineLimit(1)
                    Text(machineLine(of: session))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } icon: {
                // The system draws these tabs, so no bar at the edge of one: what it wants as a symbol in its colour
                // (`GlassAttention.symbolName`), else the window's dot.
                let wants = session.terminalHostModel.attention
                Image(systemName: wants?.symbolName ?? "circle.fill")
                    .foregroundStyle(wants?.color ?? workgroup.colorTag.color)
                    .accessibilityLabel(wants?.word ?? "")
            }
        }
        .contextMenu { tabActions(for: session) }
    }

    #if os(iOS)
    /// Every iPhone, in every orientation. A Pro Max on its side reports a regular width, and
    /// the iPad layout's tab bar then put a session pill under the terminal and rebuilt the
    /// screen on every rotation (2026-10-04, landscape on a Pro Max). One terminal at a time, so
    /// its others connect when shown (`TerminalConnectFlow.opensWorkgroupSlotsLazily`).
    static var usesCompactPhoneNavigation: Bool {
        UIDevice.current.userInterfaceIdiom == .phone
    }

    @ToolbarContentBuilder
    private func terminalNavigationToolbar(
        sessions: [TerminalSession],
        includesSessionSwitcher: Bool
    ) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                showConnections()
            } label: {
                // **A back arrow, not a sidebar toggle.** There is no sidebar here: the terminal
                // takes the whole screen and this control goes *back* to the library, which is
                // what a chevron says and what `sidebar.left` promised it would not do
                // (reported 2026-09-19). The session keeps running either way.
                Label("Connections", systemImage: "chevron.backward")
            }
            .accessibilityIdentifier("terminal-workgroup-connections")
        }

        // The window's Terminal View (D99; the owner's choice, as Vision Pro has it): Tabs, Grid, Carousel. Beside
        // Connections rather than with + and ⚡, so the two sides weigh the same and the name between them keeps its
        // room (three buttons on the right left a centred name about 70 points on an iPhone).
        if sessions.count > 1 {
            ToolbarItem(placement: .topBarLeading) {
                TerminalViewMenu(choice: viewChoice)
            }
        }

        if includesSessionSwitcher {
            ToolbarItem(placement: .principal) {
                compactSessionSwitcher(sessions: sessions)
            }
        }

        ToolbarItem(placement: .topBarTrailing) {
            // A tap is the picker; held, servers ▸ their terminals, opened here (2026-10-15).
            TerminalNewTabMenu(pickServer: { showingSavedHostPicker = true },
                               open: { openSavedHost($0, tmux: $1) }) {
                Label("New Terminal Tab", systemImage: "plus")
            }
            .accessibilityIdentifier("terminal-workgroup-new-tab")
        }
    }

    /// The name of the tab on screen. A tap opens the window's tabs as the sidebar shows them (`phoneTabList`); held, it
    /// offers that tab's menu, as a Mac tab's names it (W11), and where it can move (W15). Until 2026-12-05 a tap was a
    /// menu of the tabs, one flat list, which can't set an agent's workers in under it.
    private func compactSessionSwitcher(sessions: [TerminalSession]) -> some View {
        Menu {
            if let shown = sessions.first(where: { $0.id == selectedSessionID }) ?? sessions.first {
                tabActions(for: shown)
            }
        } label: {
            HStack(spacing: 5) {
                Text(selectedSessionName(in: sessions))
                    .font(.headline)
                    .truncationMode(.tail)
                Image(systemName: "chevron.down")
                    .font(.caption)
            }
            .lineLimit(1)
            // Centred between the bar's sides, and no wider than the room they leave: a coding agent's long name ran
            // under both (2026-11-03, the simulator), as the bar proposes the middle no width of its own.
            .frame(maxWidth: Self.switcherRoom(barWidth: barWidth))
            // The iPhone's tabs are this menu: the bar at its leading edge while another tab wants something, in the
            // colour of the most urgent (`GlassAttention`).
            .glassAttentionBar(GlassAttention.first(sessions.filter { $0.id != selectedSessionID }
                .map(\.terminalHostModel.attention)))
        } primaryAction: {
            showingTabList = true
        }
        .popover(isPresented: $showingTabList) {
            phoneTabList(sessions: sessions)
        }
        // **In the terminal's own light or dark** (the owner, 2026-10-15: "theres no way to switch
        // tabs on iphone"). The title sits over the terminal, not over a bar, and in light mode its
        // text was drawn black on a dark theme's black: the switcher was there and could not be
        // seen. A theme that follows the system leaves it to the system. The tab list too.
        .environment(\.colorScheme, themeColorScheme ?? systemColorScheme)
        .accessibilityLabel("Terminal Sessions")
        .accessibilityValue(selectedSessionName(in: sessions))
        .accessibilityIdentifier("terminal-workgroup-session-switcher")
    }

    /// The iPhone's tabs as the sidebar shows them (2026-12-05, the owner on the flat menu this replaced: "this needs
    /// the hierarchical view like the sidebar/tabs"): the sidebar's own rows, each agent's workers set in under it and
    /// joined by the tree's lines, where each is under its name, the bar of what it wants; the one on screen tinted. A
    /// tap shows that tab; a hold offers its menu. Either closes the list.
    private func phoneTabList(sessions: [TerminalSession]) -> some View {
        // Each agent's terminals collapsed under it where asked (D126), as in the sidebar.
        let (fold, drivers) = agentFold(sessions)
        let branches = fold.branches(drivers: drivers)
        let rows = Self.shownRows(sessions, fold)
        let workgroup = sessionManager.workgroup(for: workgroupID)
        // The mark's colour with no agent's own, as the sidebar's: the window's tint, else its workgroup's.
        let color = TerminalLook.resolved(workgroup?.windowSettings ?? GlassWindowOverrides(), settings: settingsManager)
            .tintColor ?? workgroup?.colorTag.color ?? .accentColor
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(rows, id: \.element.id) { index, session in
                        let shown = selectedSessionID == session.id
                        Button {
                            selectedSessionID = session.id
                            showingTabList = false
                        } label: {
                            VisionTerminalSidebarRow(session: session, color: color,
                                                     branch: branches[session.id] ?? .none,
                                                     isWorker: drivers[session.id] != nil,
                                                     driverName: phoneDriverName(of: session, drivers: drivers, in: sessions),
                                                     switcherPosition: index,
                                                     collapsed: fold.collapsed[session.id])
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(shown ? AnyShapeStyle(Color.primary.opacity(0.12)) : AnyShapeStyle(Color.clear),
                                            in: shape)
                                .contentShape(shape)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(shown ? .isSelected : [])
                        .accessibilityIdentifier("terminal-tab-list-row-\(index)")
                        // A tap at its leading edge, where its bar is, or on the count under its mark collapses the
                        // terminals its agent opened, or expands them (D126), the list staying open.
                        .glassAgentFoldTarget(fold.folded(session.id), hidden: fold.collapsed[session.id]?.hidden ?? 0,
                                              name: TerminalWorkgroupOpening.slotTitle(session, position: index), outset: 0,
                                              identifier: "terminal-tab-list-fold-\(index)") {
                            toggleFold(session)
                        }
                        .contextMenu {
                            foldAction(for: session, in: fold)
                            tabActions(for: session) { action in
                                action()
                                showingTabList = false
                            }
                        }
                        .id(session.id)
                    }
                }
                .padding(8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabListRowsHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .onAppear { reader.scrollTo(selectedSessionID, anchor: .center) }
        }
        // As wide as the bar leaves room for, and as tall as its rows up to a limit, past which it scrolls; until its rows
        // are measured, about as tall as they will be, so the popover opens near its size. That height is the most it asks
        // for, not a size it keeps: with the keyboard up iOS fits the popover into less, and the list takes what it gets
        // and scrolls in it. Kept at its height, it ran past the popover's edges, the first and last rows cut off where
        // no scrolling reached them (the owner's Duo, open, 2026-12-07: "the tab switcher needs to scroll properly").
        .frame(width: min(max(barWidth - 24, 280), 380))
        .frame(idealHeight: tabListHeight(sessions: sessions), maxHeight: tabListHeight(sessions: sessions))
        .presentationCompactAdaptation(.popover)
        // The popover in the terminal's light or dark, as the name it opens from: its surroundings drew in the system's,
        // a light list over a dark terminal (the simulator, 2026-12-05). A theme that follows the system leaves it be.
        .preferredColorScheme(themeColorScheme)
        .accessibilityIdentifier("terminal-tab-list")
    }

    /// The tab list's height: its rows', measured, or about that before they are, up to 560 points.
    private func tabListHeight(sessions: [TerminalSession]) -> CGFloat {
        min(tabListRowsHeight ?? CGFloat(sessions.count) * 54 + 16, 560)
    }

    /// The name of the driver a worker in the iPhone's tab list is set in under, for VoiceOver, which can't see the
    /// indent.
    private func phoneDriverName(of session: TerminalSession, drivers: [UUID: UUID], in sessions: [TerminalSession]) -> String? {
        guard let driver = drivers[session.id], let position = sessions.firstIndex(where: { $0.id == driver }) else { return nil }
        return TerminalWorkgroupOpening.slotTitle(sessions[position], position: position)
    }

    /// The window's overview over its tabs (D99), from its Terminal View: a tab chosen opens; a tap beside the
    /// tiles goes back. Only with two or more tabs; with fewer the window is its tab.
    @ViewBuilder
    private func phoneOverview(workgroup: TerminalWorkgroup, sessions: [TerminalSession]) -> some View {
        if phonePresentation != .tabs, sessions.count > 1 {
            TerminalWindowOverview(
                title: GlassTerminalCapability.title(of: workgroup, live: sessions),
                sessions: sessions, selection: $overviewSelection, style: overviewStyle,
                backdrop: themeCanvas,
                open: { id in
                    selectedSessionID = id
                    withAnimation(.easeInOut(duration: 0.25)) { phonePresentation = .tabs }
                },
                close: { withAnimation(.easeInOut(duration: 0.25)) { phonePresentation = .tabs } }
            ) { session in
                tabActions(for: session)
            }
            .transition(.opacity)
        }
    }

    /// What this window paints behind its terminal: its theme's canvas, so an overview tile looks as the tab does.
    private var themeCanvas: Color {
        TerminalWindowProfile.resolved(sessionManager.workgroup(for: workgroupID)?.windowSettings ?? GlassWindowOverrides(),
                                       settings: settingsManager).theme.canvasBackgroundColor.color
    }

    /// The width the name in the middle of the bar may take: the bar's, less each side's buttons (a group of two,
    /// about 116 points, and the margins), at least enough for a few letters.
    static func switcherRoom(barWidth: CGFloat) -> CGFloat {
        max(80, barWidth - 2 * 128)
    }

    /// This window's terminal theme's light or dark; nil for a theme that follows the system.
    private var themeColorScheme: ColorScheme? {
        TerminalWindowProfile.resolved(sessionManager.workgroup(for: workgroupID)?.windowSettings ?? GlassWindowOverrides(),
                                       settings: settingsManager).theme.resolvedAppearance.colorScheme
    }

    private func selectedSessionName(in sessions: [TerminalSession]) -> String {
        let position = sessions.firstIndex(where: { $0.id == selectedSessionID }) ?? 0
        guard sessions.indices.contains(position) else { return "Session" }
        return TerminalWorkgroupOpening.slotTitle(sessions[position], position: position)
    }
    #endif

    /// iPhone and iPad: the slot on screen connects if it needs to, and the hidden ones wait to be
    /// shown (W4b). An iPad makes slots only for a workgroup it reopens at launch (W15); one it
    /// opens otherwise has no slots, and this does nothing.
    ///
    /// Vision Pro shows every terminal of a window — its previews, the grid — so as
    /// the window is shown (opened, out of the dock, grown from its orb, the app back in front)
    /// every terminal here that dropped connects again. One whose shell ended is gone already
    /// (`SessionManager.closeEnded`), or, ended before it was in the window, closes now, on every device. Nothing did
    /// either, and tabs stayed "Disconnected" (the owner, 2026-11-01: "both connections show 'disconnected' and didn't
    /// reconnect when I opened it").
    private func connectShownTerminals() {
        for session in sessionManager.sessions(inWorkgroup: workgroupID) where session.shellEnded && session.isDown {
            closeSessionTab(session)
        }
        #if os(visionOS)
        Task { @MainActor in
            _ = await TerminalWorkgroupOpening.connectDropped(inWorkgroup: workgroupID, sessionManager: sessionManager,
                                                              settingsManager: settingsManager)
        }
        #else
        Task { @MainActor in
            do {
                try await TerminalWorkgroupOpening.connectShownSlot(in: workgroupID, sessionManager: sessionManager,
                                                                    settingsManager: settingsManager)
            } catch {
                connectionFailureMessage = error.localizedDescription
            }
        }
        #endif
    }

    #if DEBUG
    /// Screenshots only: the window opens in its overview. With `--demo-visit-tabs` (the site's carousel,
    /// 2026-11-03), each tab is shown in turn first, as a person going through them would, since off the Mac a tab
    /// has a picture once it has been on screen; then the middle one is chosen and the overview opens around it.
    private func demoOpenOverview() {
        let overview = TerminalViewChoice(.grid, style: overviewStyle)
        guard ProcessInfo.processInfo.arguments.contains("--demo-visit-tabs"),
              let workgroup = sessionManager.workgroup(for: workgroupID) else {
            viewChoice.wrappedValue = overview
            return
        }
        let ids = liveSessions(in: workgroup).map(\.id)
        // Auto-focus on activity off for the picture: the monitor redrew as the overview opened and came forward over
        // the middle tab (2026-12-06's re-shoot), as the setting does for a person.
        var settings = workgroup.windowSettings
        settings[TerminalWindowSettings.autoFocusOnActivity] = false
        sessionManager.setWindowSettings(settings, forWorkgroup: workgroup.id)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            for id in ids {
                selectedSessionID = id
                try? await Task.sleep(for: .seconds(1.5))
            }
            if !ids.isEmpty { selectedSessionID = ids[ids.count / 2] }
            try? await Task.sleep(for: .seconds(1.5))
            viewChoice.wrappedValue = overview
        }
    }
    #endif

    private func liveSessions(in workgroup: TerminalWorkgroup) -> [TerminalSession] {
        sessionManager.sessions(inWorkgroup: workgroup.id)
    }

    private func synchronizeSelection() {
        guard sessionManager.workgroup(for: workgroupID) != nil else {
            selectedSessionID = nil
            return
        }
        selectedSessionID = sessionManager.selectedSession(inWorkgroup: workgroupID)?.id
    }

    /// `tmux`: attached to a session already running there, from the + menu (2026-10-15).
    /// `startupCommand` and `configure`: a terminal made for something, as Watch Log File's is.
    private func openSavedHost(_ server: ServerConfiguration, tmux: TerminalTmuxAttachment? = nil,
                               startupCommand: String? = nil,
                               configure: (@MainActor (TerminalSession) -> Void)? = nil) {
        guard openingServerID == nil else { return }
        openingServerID = server.id

        Task { @MainActor in
            defer { openingServerID = nil }
            do {
                let launch = try await sessionManager.createAuthorizedSessionByServerID(
                    server.id,
                    settingsManager: settingsManager,
                    startupCommand: startupCommand,
                    tmux: tmux,
                    configure: configure,
                    initialTerminalPresentation: { pendingSession in
                        guard sessionManager.appendSession(
                            pendingSession,
                            toWorkgroup: workgroupID
                        ) else { return }
                        selectedSessionID = pendingSession.id
                        showingSavedHostPicker = false
                    }
                )
                let session = launch.session
                guard session.state == .connected || session.pendingHostKeyChallenge != nil else {
                    if case .error(let message) = session.state {
                        connectionFailureMessage = message
                    } else {
                        connectionFailureMessage = "\(server.name) did not establish a terminal session."
                    }
                    sessionManager.closeSession(session)
                    return
                }
                if session.didRequestInitialTerminalPresentation {
                    return
                }
                guard sessionManager.appendSession(session, toWorkgroup: workgroupID) else {
                    sessionManager.closeSession(session)
                    connectionFailureMessage = "\(server.name) could not be added to this workgroup."
                    return
                }
                selectedSessionID = session.id
                showingSavedHostPicker = false
            } catch {
                connectionFailureMessage = error.localizedDescription
            }
        }
    }

    /// Watch Log File, held on a path a terminal here printed (2026-10-15, as the Mac's of
    /// 2026-10-14): a tab of this window on the same host, following the file (`tail -F`) in a
    /// plain shell, named after it.
    private func watchFile(_ path: String, printedBy session: TerminalSession) {
        Task { @MainActor in
            var directory: String?
            if TerminalWatchFile.isRelative(path) {
                directory = await session.workingDirectory(reported: session.terminalHostModel.currentDirectory)
            }
            guard let command = TerminalWatchFile.command(for: path, in: directory) else { return }
            let label = TerminalWatchFile.tabLabel(for: path)
            openSavedHost(session.server, startupCommand: command) { watching in
                watching.withoutTmux = true
                watching.workgroupLabel = label
            }
        }
    }

    private func closeSessionTab(_ session: TerminalSession) {
        let closesLastSession = sessionManager.workgroup(for: workgroupID)?.sessionIDs == [session.id]
        guard sessionManager.closeSession(session.id, inWorkgroup: workgroupID) else {
            return
        }
        if closesLastSession {
            closeWorkgroupOnce()
            #if os(visionOS)
            leaveEmptiedWorkgroup()
            #else
            iOSRouter.showConnections()
            #endif
        } else {
            synchronizeSelection()
        }
    }

    private func showConnections() {
        #if os(visionOS)
        openWindow.openConnections()
        dismiss()
        #else
        iOSRouter.showConnections()
        #endif
    }

    private func closeWorkgroupOnce() {
        guard !didCloseWorkgroup else { return }
        didCloseWorkgroup = true
        sessionManager.closeWorkgroup(workgroupID)
    }
}

/// A tab's **Move Tab to New Window** and **Move Tab To** (W15), in its menu and, for the terminal
/// on screen, in the terminal's tools menu (W26). A view of its own, so the other windows' names it
/// shows are read here: read by the terminal window itself, a name changing in any window would
/// redraw every terminal window.
struct TerminalTabMoveActions: View {
    let workgroupID: UUID
    let canMoveToNewWindow: Bool
    /// The tools menu's form (W26): one **Move Tab To** row holding **New Window** as well, with no
    /// divider of its own. That menu shows 640 points in a terminal window of the default size and
    /// already filled about 595 of them in a Release build (651 in Debug, with HTML Preview); two
    /// rows and a divider put its last item, Settings, out of sight below the fold (measured in the
    /// visionOS simulator, 2026-10-10).
    var asOneRow = false
    let moveToNewWindow: () -> Void
    let move: (UUID) -> Void
    @Environment(SessionManager.self) private var sessionManager

    /// The other workgroups a tab can go to: on Vision Pro those with a window open, elsewhere
    /// every one with live terminals (iPhone and iPad show one at a time; Active lists the rest).
    private var destinations: [TerminalTabMoves.Destination] {
        #if os(visionOS)
        // A window in the orb dock is closed and still there to move to (the owner, 2026-10-25: Move
        // Tab To "only shows maximized windows").
        let docked = GlassOrbDockModel.shared.docked.compactMap(GlassTerminalCapability.workgroupID(ofSessionID:))
        return TerminalTabMoves.destinations(from: workgroupID,
                                             among: TerminalWorkgroupsToReopen.shared.openWindowIDs.union(docked),
                                             in: sessionManager)
        #else
        TerminalTabMoves.destinations(from: workgroupID, among: nil, in: sessionManager)
        #endif
    }

    var body: some View {
        // Drawn again only when the rows change: the other windows' names are read here, and one
        // read again with nothing new in it rebuilt the open menu around them all the same.
        TerminalTabMoveRows(destinations: destinations, canMoveToNewWindow: canMoveToNewWindow, asOneRow: asOneRow,
                            moveToNewWindow: moveToNewWindow, move: move)
            .equatable()
    }
}

/// `TerminalTabMoveActions`' rows, from the other windows as they were read.
private struct TerminalTabMoveRows: View, Equatable {
    let destinations: [TerminalTabMoves.Destination]
    let canMoveToNewWindow: Bool
    let asOneRow: Bool
    let moveToNewWindow: () -> Void
    let move: (UUID) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.destinations == rhs.destinations && lhs.canMoveToNewWindow == rhs.canMoveToNewWindow
            && lhs.asOneRow == rhs.asOneRow
    }

    var body: some View {
        if asOneRow {
            if canMoveToNewWindow || !destinations.isEmpty {
                Menu("Move Tab To", systemImage: "rectangle.portrait.and.arrow.right") {
                    if canMoveToNewWindow {
                        Button("New Window", systemImage: "macwindow.badge.plus", action: moveToNewWindow)
                    }
                    if canMoveToNewWindow && !destinations.isEmpty {
                        Divider()
                    }
                    ForEach(destinations) { destination in
                        Button(destination.title) { move(destination.id) }
                    }
                }
            }
        } else {
            separateRows
        }
    }

    @ViewBuilder
    private var separateRows: some View {
        if canMoveToNewWindow || !destinations.isEmpty {
            Divider()
        }
        if canMoveToNewWindow {
            Button("Move Tab to New Window", systemImage: "macwindow.badge.plus", action: moveToNewWindow)
        }
        if !destinations.isEmpty {
            Menu("Move Tab To", systemImage: "rectangle.portrait.and.arrow.right") {
                ForEach(destinations) { destination in
                    Button(destination.title) { move(destination.id) }
                }
            }
        }
    }
}
#endif

