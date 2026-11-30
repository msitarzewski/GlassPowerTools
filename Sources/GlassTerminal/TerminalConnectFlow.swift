//
//  TerminalConnectFlow.swift
//  Glass Power Tools — GlassTerminal
//
//  The connect flow moved verbatim out of glas.sh's ConnectionManagerView (which owned the
//  library that GlassShell now provides): legacy-algorithm confirmation, host-key trust prompt
//  gated on the verification setting, password-prompt fallback, terminal-or-SFTP purpose, and the
//  platform-specific presentation of the resulting session. The workgroup-preset password
//  path (`pendingPasswordWorkgroup`) stayed with the preset launcher and is not part of this flow.
//

import SwiftUI
import GlassLayers
import GlassShell
import GlassSSHTransport

/// Attached once by `GlassTerminalBootstrap`; runs connect requests posted to the runtime.
struct TerminalConnectFlow: ViewModifier {
    /// On an iPhone Duo's two pages, only the page in use carries out requests (D93).
    @Environment(\.glassPageIsFocused) private var pageIsFocused
    @Environment(SessionManager.self) private var sessionManager
    @Environment(SettingsManager.self) private var settingsManager
    @Environment(GlassTerminalRuntime.self) private var runtime
    @Environment(\.openWindow) private var openWindow
    #if DEBUG || GLASS_STRESS_HARNESS
    @Environment(\.dismissWindow) private var dismissWindow
    #endif
    #if os(iOS)
    @Environment(IOSAppRouter.self) private var iOSRouter
    #endif
    private var serverManager: ServerManager { sessionManager.serverManager }

    @State private var pendingTrustSession: TerminalSession?
    @State private var pendingTrustChallenge: HostKeyTrustChallenge?
    /// D14: the same prompt, driven by a caller that has no session — a borrowed port forward,
    /// or a setup-time trust resolution. Non-nil means the currently shown challenge came from
    /// the broker and the answer goes back to it rather than to a session.
    @State private var pendingTrustBrokerRequest: TerminalHostTrustBroker.Request?
    @State private var connectionFailureMessage: String?
    @State private var connectingServerIDs: Set<UUID> = []
    /// The shell's outcome callbacks for attempts still in flight (trust prompt, password
    /// prompt, legacy-algorithm confirmation), keyed by server id. Each is called once.
    @State private var outcomeReports: [UUID: GlassCapabilityReport] = [:]
    @State private var pendingLegacyAlgorithmServer: ServerConfiguration?
    @State private var passwordPromptServer: ServerConfiguration?
    @State private var pendingConnectionPurpose: TerminalSession.Purpose = .terminal
    /// The tmux session a pending connect was attaching to (D44), kept across the password and
    /// legacy-algorithm prompts so the retry attaches to it rather than opening a new one.
    @State private var pendingTmuxAttachment: TerminalTmuxAttachment?
    /// And whether it was to open without tmux, kept the same way.
    @State private var pendingWithoutTmux = false
    @State private var addServerDraft: AddServerRequest?
    @State private var editingServer: EditServerRequest?
    @State private var viewingServer: ServerConfiguration?
    @State private var serverPendingDeletion: ServerConfiguration?
    #if os(visionOS) || os(iOS)
    @State private var pendingPasswordWorkgroup: LayoutPreset?
    /// The device's stand-ins for the waiting workgroup's Mac terminals, already reviewed.
    @State private var pendingPasswordSubstitutions: [Int: LayoutPreset.SessionIntent]?
    /// What Active could not open with the waiting workgroup's terminals (W13), said once it opens.
    @State private var pendingPasswordNotOpened: [String] = []
    @State private var workgroupPasswordWasSaved = false
    @State private var isOpeningWorkgroup = false
    @State private var substitutionReviewPreset: LayoutPreset?
    @State private var reviewedSubstitution: ReviewedSubstitution?
    #endif

    /// `Identifiable` wrapper so an empty draft (plain "Add Server") can drive a `.sheet(item:)`.
    struct AddServerRequest: Identifiable { let id = UUID(); let draft: ServerConfiguration? }
    /// A workgroup with its Mac terminals' SSH stand-ins chosen: the saved workgroup itself, so
    /// its other terminals keep their places and tmux sessions (W4b).
    struct ReviewedSubstitution {
        let preset: LayoutPreset
        let replacements: [Int: LayoutPreset.SessionIntent]
    }
    struct EditServerRequest: Identifiable {
        let server: ServerConfiguration
        let hostContext: ServerFormHostContext?
        var id: UUID { server.id }
    }

    func body(content: Content) -> some View {
        content
        #if os(macOS)
        // D47, W7b: the windows the last run left, back on their sessions, then the sessions no
        // tab shows. Once per process, by whichever window appears first, this one or a terminal
        // window (W12).
        .modifier(MacLaunchReopen(asker: "the Connections window"))
        #endif
        .alert(
            trustPromptTitle,
            isPresented: trustPromptBinding,
            presenting: pendingTrustChallenge
        ) { challenge in
            Button(trustPromptConfirmTitle, role: challenge.reason == .changed ? .destructive : nil) {
                if pendingTrustBrokerRequest != nil {
                    // The transport pins the key and retries; trust is keyed `host:port` in the
                    // store, so accepting here settles this machine for every capability.
                    answerTrustBroker(.trust(remember: true))
                    return
                }
                guard let pending = pendingTrustSession else {
                    clearPendingTrustPrompt()
                    return
                }
                guard interactiveHostKeyTrustIsAllowed else {
                    rejectStrictHostKeyChallenge(challenge, for: pending)
                    return
                }
                // **Taken now, not inside the task.** SwiftUI runs this action, then sets the
                // alert's `isPresented` to false, whose setter closes and unregisters whatever
                // session is still pending — before the task below gets to run. The 2026-09 fix
                // took the session before the *reconnect*, but `trustHostKey` runs first and
                // looks the session up too, so every first connect to a new machine ended in
                // "This terminal session is no longer active" and the key was never saved
                // (2026-09-22, the first connect to a newly added server). With nothing pending, the dismissal has
                // nothing to close.
                guard let session = Self.takePendingTrustSession(&pendingTrustSession,
                                                                 challenge: &pendingTrustChallenge) else { return }
                Task { @MainActor in
                    do {
                        try await sessionManager.trustHostKey(challenge, for: session)
                        reconnectTrustedSession(session)
                    } catch {
                        connectionFailureMessage = error.localizedDescription
                        report(.failed(error.localizedDescription), for: session.server.id)
                        sessionManager.closePendingHostTrustSession(session)
                    }
                }
            }
            Button("Cancel", role: .cancel) {
                if pendingTrustBrokerRequest != nil {
                    answerTrustBroker(.reject)
                    return
                }
                closePendingTrustSessionAndClearPrompt()
            }
        } message: { challenge in
            Text(trustPromptMessage(for: challenge))
        }
        // A session-less challenge arriving from the broker drives the very same alert above.
        // A session's own challenge, if one is already showing, keeps the screen: the broker
        // queues, and its request is promoted when this one is answered.
        .onChange(of: runtime.trustBroker.pending?.id) { _, _ in
            adoptBrokeredTrustRequestIfIdle()
        }
        .onChange(of: pendingTrustChallenge == nil) { _, isClear in
            if isClear { adoptBrokeredTrustRequestIfIdle() }
        }
        .alert("Connection Failed", isPresented: connectionFailureAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(connectionFailureMessage ?? "Unable to connect.")
        }
        .alert(
            "Use Legacy SSH Algorithms?",
            isPresented: legacyAlgorithmPromptBinding,
            presenting: pendingLegacyAlgorithmServer
        ) { server in
            Button("Connect with Legacy Algorithms", role: .destructive) {
                pendingLegacyAlgorithmServer = nil
                connectToServer(server, purpose: pendingConnectionPurpose, tmux: pendingTmuxAttachment,
                                withoutTmux: pendingWithoutTmux, legacyAlgorithmsConfirmed: true)
            }
            Button("Cancel", role: .cancel) {
                report(.dismissed, for: server.id)
                pendingLegacyAlgorithmServer = nil
            }
        } message: { server in
            Text("\(server.name) permits obsolete SSH algorithms. They provide weaker protection and should only be used for a server you control when upgrading it is not currently possible.")
        }
        .onChange(of: passwordPromptServer?.id) { previous, current in
            // The prompt closed without a submitted password: the attempt is over. A submitted
            // password has already started `connectToServer`, which reports on its own.
            if let previous, current == nil, !connectingServerIDs.contains(previous) {
                report(.dismissed, for: previous)
            }
        }
        .sheet(item: $passwordPromptServer, onDismiss: {
            #if os(visionOS) || os(iOS)
            resumeWorkgroupAfterPasswordPrompt()
            #endif
        }) { server in
            GlassLayeredPanel(cornerRadius: 0) {
                ConnectionPasswordPromptSheet(
                    server: server,
                    savesPassword: serverManager.server(for: server.id) != nil
                ) { password in
                    #if os(visionOS) || os(iOS)
                    if pendingPasswordWorkgroup != nil {
                        guard let current = serverManager.server(for: server.id) else {
                            return "This saved connection is no longer available."
                        }
                        do {
                            try await serverManager.tryPassword(password, for: current)
                            workgroupPasswordWasSaved = true
                            return nil
                        } catch {
                            return "The password could not be saved. \(error.localizedDescription)"
                        }
                    }
                    #endif
                    return await submitPassword(password, for: server)
                }
            }
        }
        .sheet(item: $addServerDraft) { request in
            GlassLayeredPanel(cornerRadius: 0) {
                AddServerView(serverManager: serverManager, draft: request.draft)
            }
        }
        .sheet(item: $editingServer) { request in
            GlassLayeredPanel(cornerRadius: 0) {
                EditServerView(server: request.server, serverManager: serverManager, hostContext: request.hostContext)
            }
        }
        .sheet(item: $viewingServer) { server in
            ServerInfoView(server: server, session: sessionManager.sessions.first { $0.server.id == server.id })
        }
        .confirmationDialog(
            "Delete Server?",
            isPresented: Binding(
                get: { serverPendingDeletion != nil },
                set: { if !$0 { serverPendingDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: serverPendingDeletion
        ) { server in
            Button("Delete \(server.name)", role: .destructive) {
                Task { @MainActor in
                    do {
                        try await serverManager.deleteServer(server)
                        serverPendingDeletion = nil
                    } catch {
                        connectionFailureMessage = "The server was not deleted because its saved credential could not be removed: \(error.localizedDescription)"
                        serverPendingDeletion = nil
                    }
                }
            }
            .accessibilityIdentifier("connection-library-confirm-delete-server")
            Button("Cancel", role: .cancel) {
                serverPendingDeletion = nil
            }
        } message: { server in
            Text("This removes '\(server.name)' and its terminal-specific saved password. SSH keys shared by other servers are kept.")
        }
        #if os(visionOS) || os(iOS)
        .sheet(item: $substitutionReviewPreset, onDismiss: {
            guard let reviewed = reviewedSubstitution else { return }
            reviewedSubstitution = nil
            openVisionWorkgroup(reviewed.preset, substitutions: reviewed.replacements)
        }) { preset in
            WorkgroupSSHSubstitutionReview(preset: preset, servers: serverManager.servers,
                                          saved: settingsManager.sshSubstitutions(for: preset)) { replacements, remember in
                settingsManager.saveSSHSubstitutions(remember ? replacements : [:], for: preset)
                reviewedSubstitution = ReviewedSubstitution(preset: preset,
                                                            replacements: replacements.mapValues(\.intent))
                substitutionReviewPreset = nil
            }
        }
        #endif
        // `initial`: a connection asked for while no Connections window was open — from the
        // Command Palette over a terminal window, or Siri — is carried out by the one that opens.
        .onChange(of: runtime.requestSerial, initial: true) { _, _ in
            guard pageIsFocused else { return }
            for request in runtime.takeRequests() { handle(request) }
        }
        .onChange(of: pageIsFocused) { _, focused in
            if focused { for request in runtime.takeRequests() { handle(request) } }
        }
        #if os(visionOS) || os(iOS)
        // W15: the last run's terminal windows and tabs, once the library has loaded (until then
        // the terminal knows no saved servers) — once per launch, whichever window asks first.
        .onChange(of: runtime.catalogLoads, initial: true) { _, _ in
            reopenWorkgroupsFromLastRun()
        }
        #endif
        #if DEBUG || GLASS_STRESS_HARNESS
        // W10: `--stress-terminal` (TerminalStressHarness.swift); never in a shipped build.
        .task {
            guard let configuration = TerminalStressHarness.Configuration.fromLaunchArguments else { return }
            TerminalStressHarness.start(configuration, sessionManager: sessionManager,
                                        settingsManager: settingsManager, openWindow: openWindow,
                                        dismissWindow: dismissWindow)
        }
        #endif
    }

    private func handle(_ request: GlassTerminalRuntime.Request) {
        switch request {
        case .connect(let serverID, let purpose, let report, let tmux, let withoutTmux):
            guard let server = serverManager.server(for: serverID) else {
                report?(.failed(SessionOpenError.savedServerNotFound.localizedDescription))
                return
            }
            if let report {
                // A second Connect while one is pending replaces the callback; the shell only
                // cares about the latest attempt.
                if let superseded = outcomeReports[serverID] { superseded(.dismissed) }
                outcomeReports[serverID] = report
            }
            connectToServer(server, purpose: purpose, tmux: tmux, withoutTmux: withoutTmux)
        case .quickConnect(let config, let password):
            Task { @MainActor in
                if let failure = await connectTransient(config, password: password) {
                    connectionFailureMessage = failure
                }
            }
        case .openWorkgroup(let preset):
            openWorkgroup(preset)
        #if DEBUG
        case .demoReplay(let name, let output, let windowSettings, let opensSettings, let ticks, let titles, let every):
            // No SSHConnection is ever started: the sinks swallow typing and resizes, and the
            // transcript goes straight to the emulator, queued until the window's view attaches.
            let server = ServerConfiguration(name: name, host: "192.0.2.10", username: "ann")
            // A redrawing demo (tmux's stand-in) answers the mouse wheel as a program would, on
            // its status line, so a test can see a scroll reach it (2026-10-15).
            let answering = DemoWheelAnswer()
            let session = TerminalSession(server: server,
                                          terminalWriteSink: { data in
                                              guard !ticks.isEmpty, let reply = DemoWheelAnswer.reply(to: data) else { return }
                                              answering.session?.feedTerminalData(reply)
                                          },
                                          terminalResizeSink: { _, _ in })
            answering.session = session
            sessionManager.registerSession(session)
            session.state = .connected
            session.demoOpensSettings = opensSettings
            session.demoTypeAheadHistory = TerminalCommandHistory(folder: nil)
            session.feedTerminalData(output)
            presentTerminalWindow(for: session, windowSettings: windowSettings)
            demoLoseConnectionIfAsked(session)
            #if DEBUG
            if let rows = Self.demoForeignGridRows {
                // Once the window has its size: tmux's window at another device's, shorter.
                Task { @MainActor [weak session] in
                    try? await Task.sleep(for: .seconds(3))
                    session?.demoForeignGrid(rows: rows)
                }
            }
            #endif
            if !ticks.isEmpty {
                // Held weakly, and never across the wait: the redraws stop when the terminal goes.
                Task { @MainActor [weak session] in
                    var next = 0
                    while session != nil {
                        session?.feedTerminalData(ticks[next % ticks.count])
                        if !titles.isEmpty { session?.demoPaneTitle(titles[next % titles.count]) }
                        next &+= 1
                        try? await Task.sleep(for: every)
                    }
                }
            }
        case .demoScreen(let name, let draw, let windowSettings):
            // The same connectionless session, its "program" told the size as a PTY's would be.
            let server = ServerConfiguration(name: name, host: "192.0.2.10", username: "ann")
            let program = DemoWheelAnswer()
            let session = TerminalSession(server: server,
                                          terminalWriteSink: { _ in },
                                          terminalResizeSink: { rows, columns in
                                              program.session?.feedTerminalData(draw(rows, columns))
                                          })
            program.session = session
            sessionManager.registerSession(session)
            session.state = .connected
            presentTerminalWindow(for: session, windowSettings: windowSettings)
        case .demoTabs(let names, let output, let grid, let windowSettings, let ticks, let titles, let every, let firstDraw):
            // The same connectionless sessions, as the tabs of one window; the first drawing
            // `firstDraw`'s screen for its size when there is one.
            let sessions = names.enumerated().map { index, name in
                let draw = index == 0 ? firstDraw : nil
                let program = DemoWheelAnswer()
                let session = TerminalSession(server: ServerConfiguration(name: name, host: "192.0.2.10", username: "ann"),
                                              terminalWriteSink: { _ in },
                                              terminalResizeSink: { rows, columns in
                                                  if let draw { program.session?.feedTerminalData(draw(rows, columns)) }
                                              })
                program.session = session
                sessionManager.registerSession(session)
                session.state = .connected
                if draw == nil { session.feedTerminalData(output) }
                return session
            }
            // Each writing as `demoReplay`'s does, a little apart, as agents at work in one window.
            for (index, session) in sessions.enumerated() where !ticks.isEmpty {
                Task { @MainActor [weak session] in
                    try? await Task.sleep(for: every * Double(index) / Double(sessions.count))
                    var next = 0
                    while session != nil {
                        session?.feedTerminalData(ticks[next % ticks.count])
                        if !titles.isEmpty, let name = session?.server.name {
                            session?.demoPaneTitle("\(titles[next % titles.count]) \(name)")
                        }
                        next &+= 1
                        try? await Task.sleep(for: every)
                    }
                }
            }
            #if DEBUG
            if let ringing = Self.demoBellTabs {
                // A bell from tabs behind the one in front, once each has been shown and so draws (2026-11-03).
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(ringing.after))
                    for index in ringing.tabs where sessions.indices.contains(index) {
                        sessions[index].feedTerminalData(Data([0x07]))
                    }
                }
            }
            #endif
            guard let first = sessions.first else { return }
            demoLoseConnectionIfAsked(first)
            #if os(visionOS)
            let workgroupID = sessionManager.createWorkgroup(name: first.server.name, colorTag: first.server.colorTag,
                                                             windowSettings: windowSettings)
            for session in sessions { _ = sessionManager.appendSession(session, toWorkgroup: workgroupID) }
            sessionManager.selectSession(first.id, inWorkgroup: workgroupID)
            if grid { VisionTerminalWorkgroupView.demoOpensGrid.insert(workgroupID) }
            openWindow(id: "terminal", value: workgroupID)
            #elseif os(iOS)
            // 2026-10-15: one window of tabs, as the iPhone opens a saved Workgroup or Open as Tab In:
            // the tab in front connected, the rest slots that connect when shown — which All Windows
            // left out (the owner: "in the expose it show one card for all tabs").
            let workgroupID = sessionManager.createWorkgroup(name: first.server.name, colorTag: first.server.colorTag,
                                                             windowSettings: windowSettings)
            for session in sessions { _ = sessionManager.appendSession(session, toWorkgroup: workgroupID) }
            // In the window's overview (D99), as on Vision Pro.
            if grid { VisionTerminalWorkgroupView.demoOpensGrid.insert(workgroupID) }
            if ProcessInfo.processInfo.arguments.contains("--demo-slots") {
                for session in sessions.dropFirst() {
                    session.isWorkgroupSlot = true
                    session.connectsWhenShown = true
                    session.state = .disconnected
                }
            }
            sessionManager.selectSession(first.id, inWorkgroup: workgroupID)
            iOSRouter.showTerminal(workgroupID: workgroupID)
            #else
            // One window with a tab per session, each claiming its own (2026-10-31: only the first
            // had a window, and Show All Windows listed the others as Files browsers).
            _ = grid
            var request = MacWorkspaceLaunchRequest(tabs: sessions.map {
                MacLiveSessionWorkspaceRouter.launchRequest(for: $0, sessionManager: sessionManager).tabs[0]
            })
            request.windowSettings = windowSettings
            openWindow(id: "workspace", value: request)
            #endif
        case .demoFiles(let name, let path):
            // The same connectionless session: the browser cannot open SFTP over it and says so,
            // which leaves its window, title and toolbar to look at.
            let server = ServerConfiguration(name: name, host: "192.0.2.10", username: "ann")
            let session = TerminalSession(server: server,
                                          terminalWriteSink: { _ in },
                                          terminalResizeSink: { _, _ in })
            sessionManager.registerSession(session)
            #if os(iOS)
            _ = path // The phone's sheet takes no starting folder.
            iOSRouter.showSFTP(sessionID: session.id)
            #else
            openWindow(id: "sftp", value: SFTPBrowserContext(sessionID: session.id, initialPath: path))
            #endif
        #endif
        case .addServer(let draft):
            addServerDraft = AddServerRequest(draft: draft)
        case .editServer(let server, let hostContext):
            editingServer = EditServerRequest(server: server, hostContext: hostContext)
        case .showFailure(let message):
            connectionFailureMessage = message
        case .serverInfo(let server):
            viewingServer = server
        case .deleteServer(let server):
            serverPendingDeletion = server
        case .localTerminal(let tmux, let withoutTmux):
            #if os(macOS)
            if withoutTmux {
                openWindow(id: "workspace",
                           value: MacWorkspaceLaunchRequest(initialPaneIntent: MacWorkspacePaneIntent.local.startingWithoutTmux()))
            } else if let tmux {
                var intent = MacWorkspacePaneIntent.local
                intent.localTmuxSession = tmux
                openWindow(id: "workspace", value: MacWorkspaceLaunchRequest(initialPaneIntent: intent))
            } else {
                openWindow(id: "workspace", value: MacWorkspaceLaunchRequest())
            }
            #endif
        case .openTmuxSessions(let targets, let select):
            openTmuxSessionsTogether(targets, select: select)
        case .addTmuxSessions(let targets, let windowID):
            addTmuxSessions(targets, toWindow: windowID)
        case .showWorkgroups:
            // The library's Workgroups panel — there is no Workgroups window (2026-10-08).
            #if os(iOS)
            // A phone may be showing a terminal in the library's place.
            iOSRouter.showConnections()
            runtime.showWorkgroupsPanel()
            #else
            runtime.showWorkgroups(openWindow: openWindow)
            #endif
        case .showTailscale:
            // The library's Network ▸ Tailscale panel: there is no Tailscale window or sheet (2026-11-29).
            #if os(iOS)
            iOSRouter.showConnections()
            runtime.showLibraryPanel?(GlassTerminalRuntime.tailscalePanelID)
            #else
            runtime.showTailscale(openWindow: openWindow)
            #endif
        case .showWorkgroup(let workgroupID):
            #if os(iOS)
            iOSRouter.showTerminal(workgroupID: workgroupID)
            #else
            openWindow(id: "terminal", value: workgroupID)
            #endif
        case .reconnect(let sessionID):
            guard let session = sessionManager.session(for: sessionID), session.connectsOnShow else { return }
            Task {
                do {
                    try await sessionManager.reconnect(session, settingsManager: settingsManager)
                } catch {
                    connectionFailureMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Workgroups (moved verbatim from ConnectionManagerView.openWorkgroup and friends)

    private func openWorkgroup(_ preset: LayoutPreset) {
        settingsManager.updateLayoutPresetLastUsed(preset.id)
        // Its databases and desktops first (B-F40), each connected as the library's Connect does;
        // then its terminals, which on a phone take the screen.
        let gone = runtime.openServices(of: preset)
        let notOpened = gone == 0 ? [] : [Self.servicesGoneMessage(gone, in: preset)]
        guard !preset.sessionIntents.isEmpty else {
            connectionFailureMessage = notOpened.first
            return
        }
        #if os(visionOS) || os(iOS)
        openVisionWorkgroup(preset, notOpened: notOpened)
        #else
        if let message = notOpened.first { connectionFailureMessage = message }
        openMacWorkgroup(preset)
        #endif
    }

    /// What a workgroup says of databases and desktops that have left the library.
    static func servicesGoneMessage(_ count: Int, in preset: LayoutPreset) -> String {
        let what = count == 1 ? "A database or desktop" : "\(count) databases and desktops"
        return "\(what) in “\(preset.name)” \(count == 1 ? "is" : "are") no longer in your library. Edit the workgroup to remove \(count == 1 ? "it" : "them")."
    }

    /// Whether a Workgroup includes a connection that allows legacy SSH algorithms, which only a
    /// direct, confirmed connection may use.
    static func workgroupNeedsLegacyConsent(_ preset: LayoutPreset, servers: [ServerConfiguration]) -> Bool {
        preset.sessionIntents.contains { intent in
            servers.contains { $0.id == intent.serverID && $0.legacyAlgorithmsEnabled }
        }
    }

    static let legacyWorkgroupMessage = "A connection in this Workgroup uses legacy algorithms. Open that connection directly to review its security settings."

    #if os(visionOS) || os(iOS)
    private func resumeWorkgroupAfterPasswordPrompt() {
        guard let preset = pendingPasswordWorkgroup else { return }
        let shouldContinue = workgroupPasswordWasSaved
        let substitutions = pendingPasswordSubstitutions
        let notOpened = pendingPasswordNotOpened
        pendingPasswordWorkgroup = nil
        pendingPasswordSubstitutions = nil
        pendingPasswordNotOpened = []
        workgroupPasswordWasSaved = false
        guard shouldContinue else { return }
        openVisionWorkgroup(preset, substitutions: substitutions, notOpened: notOpened)
    }

    /// Shows a workgroup whose terminals are open here already.
    private func showOpenWorkgroup(_ workgroupID: UUID) {
        #if os(visionOS)
        openWindow(id: "terminal", value: workgroupID)
        #else
        iOSRouter.showTerminal(workgroupID: workgroupID)
        #endif
    }

    /// The phone's navigation, one terminal at a time: one slot per terminal, connected when shown
    /// (W4b). iPad and Vision Pro open every terminal, since their grid previews need
    /// live sessions.
    private var opensWorkgroupSlotsLazily: Bool {
        #if os(iOS)
        VisionTerminalWorkgroupView.usesCompactPhoneNavigation
        #else
        false
        #endif
    }

    /// - Parameter substitutions: the reviewed SSH stand-ins for its Mac terminals; nil until
    ///   they have been reviewed.
    /// - Parameter notOpened: what was left out before it opened — Active's sessions that could
    ///   not open together (W13) — said with its own failures, in one alert.
    private func openVisionWorkgroup(_ preset: LayoutPreset, substitutions: [Int: LayoutPreset.SessionIntent]? = nil,
                                     notOpened: [String] = []) {
        guard !isOpeningWorkgroup, passwordPromptServer == nil else { return }
        // Open here already: shown, never opened a second time (W4b). Its live terminals carry
        // the workgroup's id.
        if TerminalWorkgroupOpening.isOpen(preset.id, in: sessionManager) {
            showOpenWorkgroup(preset.id)
            return
        }
        // Stand-ins only for Mac terminals whose Mac this device can't reach: the others open on
        // their Mac, on their own sessions (2026-10-29).
        if substitutions == nil && preset.sessionIntents.contains(where: {
            $0.kind == .local && LayoutRestorationPlan.mac(of: $0, in: serverManager.servers) == nil
        }) {
            substitutionReviewPreset = preset
            return
        }
        let plan = LayoutRestorationPlan(preset: preset, availableServers: serverManager.servers,
                                         substitutions: substitutions)
        // The Mac's policy, on every platform: a Workgroup opens its connections without the
        // per-connection confirmation that legacy algorithms require, so it does not open one of
        // those at all. Before this, a headset, iPad or iPhone connected it without asking.
        if Self.workgroupNeedsLegacyConsent(preset, servers: serverManager.servers) {
            connectionFailureMessage = Self.legacyWorkgroupMessage
            return
        }
        // Resolve credentials for the entire recipe before opening any sessions.
        // This also finds missing jump-host passwords through the shared policy.
        for target in plan.targets {
            guard let server = target.server else { continue }
            do {
                _ = try sessionManager.prepareConnection(for: server)
            } catch SessionOpenError.missingPassword(let missingServer, _) {
                pendingPasswordWorkgroup = preset
                pendingPasswordSubstitutions = substitutions
                pendingPasswordNotOpened = notOpened
                workgroupPasswordWasSaved = false
                passwordPromptServer = missingServer
                return
            } catch {
                // The launch path below reports non-password failures per pane.
                continue
            }
        }
        isOpeningWorkgroup = true
        Task { @MainActor in
            defer { isOpeningWorkgroup = false }
            // The workgroup's own id, so opening it again finds these terminals (W4b), and its
            // settings for the window (W20, W22).
            let workgroupID = sessionManager.createWorkgroup(
                id: preset.id,
                name: preset.name,
                colorTag: preset.colorTag,
                windowSettings: preset.windowSettings
            )
            var failures = notOpened + plan.failures

            if opensWorkgroupSlotsLazily {
                failures += TerminalWorkgroupOpening.makeSlots(for: plan, workgroupID: workgroupID,
                                                              sessionManager: sessionManager, settingsManager: settingsManager)
                if TerminalWorkgroupOpening.isOpen(workgroupID, in: sessionManager) {
                    showOpenWorkgroup(workgroupID)
                    do {
                        try await TerminalWorkgroupOpening.connectShownSlot(in: workgroupID, sessionManager: sessionManager,
                                                                            settingsManager: settingsManager)
                    } catch {
                        failures.append(error.localizedDescription)
                    }
                } else {
                    sessionManager.discardWorkgroupIfEmpty(workgroupID)
                }
                if !failures.isEmpty {
                    connectionFailureMessage = failures.joined(separator: "\n")
                }
                return
            }

            let launched = await launchTerminals(of: plan, into: workgroupID)
            let appendedSessionIDs = launched.appended
            failures += launched.failures

            if let firstSessionID = appendedSessionIDs.first {
                sessionManager.selectSession(firstSessionID, inWorkgroup: workgroupID)
                #if os(visionOS)
                openWindow(id: "terminal", value: workgroupID)
                #else
                iOSRouter.showTerminal(workgroupID: workgroupID)
                #endif
            } else {
                sessionManager.discardWorkgroupIfEmpty(workgroupID)
            }
            if !failures.isEmpty {
                connectionFailureMessage = failures.joined(separator: "\n")
            }
        }
    }

    /// iPad and Vision Pro: each of the plan's terminals connected and added to `workgroupID`, in
    /// order. Returns those added and what could not be, in words. Moved out of
    /// `openVisionWorkgroup` (2026-10-15) so Open as Tab In adds to a window already open the same way.
    private func launchTerminals(of plan: LayoutRestorationPlan,
                                 into workgroupID: UUID) async -> (appended: [UUID], failures: [String]) {
        var appendedSessionIDs: [UUID] = []
        var failures: [String] = []
        // Machines a terminal found not answering, or behind Tailscale that is off here: their other terminals aren't
        // dialled, and the alert says so once (2026-11-10, `TerminalMachineReach`).
        var outOfReach: [UUID: (name: String, notOpened: Int)] = [:]
        for target in plan.targets {
            guard target.intent.kind == .ssh,
                  let server = target.server,
                  let serverID = target.intent.serverID else {
                failures.append("\(target.displayName): local terminals are available on macOS.")
                continue
            }
            if outOfReach[serverID] != nil {
                outOfReach[serverID]!.notOpened += 1
                continue
            }
            do {
                let launch = try await sessionManager.createAuthorizedSessionByServerID(
                    serverID,
                    settingsManager: settingsManager,
                    startupCommand: target.intent.startupCommand,
                    configure: { session in
                        TerminalWorkgroupOpening.prepare(session, for: target, workgroupID: workgroupID,
                                                         settingsManager: settingsManager)
                    }
                )
                let session = launch.session
                if session.state == .connected
                    || (interactiveHostKeyTrustIsAllowed && session.pendingHostKeyChallenge != nil) {
                    if sessionManager.appendSession(session, toWorkgroup: workgroupID) {
                        appendedSessionIDs.append(session.id)
                    } else {
                        failures.append("\(target.displayName): the terminal could not be added to the workgroup.")
                        sessionManager.closeSession(session)
                    }
                } else if let challenge = session.pendingHostKeyChallenge {
                    let reason = challenge.reason == .changed
                        ? "presented a changed host key"
                        : "presented an unknown host key"
                    failures.append("\(server.name): Strict host-key verification blocked the connection because it \(reason).")
                    session.pendingHostKeyChallenge = nil
                    sessionManager.closeSession(session)
                } else if case .error(let message) = session.state {
                    failures.append("\(server.name): \(message)")
                    if session.lastConnectFailure?.isTheMachines == true { outOfReach[serverID] = (server.name, 0) }
                    sessionManager.closeSession(session)
                }
            } catch {
                failures.append("\(server.name): \(error.localizedDescription)")
            }
        }
        for machine in outOfReach.values where machine.notOpened > 0 {
            failures.append("\(machine.name): \(machine.notOpened) more of its terminals weren't opened.")
        }
        return (appendedSessionIDs, failures)
    }
    #else
    private func openMacWorkgroup(_ preset: LayoutPreset) {
        // Open already — a window opened from it, or one showing its saved sessions: brought
        // forward, never opened a second time beside it (W4b).
        if MacWorkspacePreviewRegistry.shared.reveal(workgroup: preset) { return }
        // Keep every pane's position even when a saved endpoint is missing;
        // its native pane offers recovery without rearranging the workspace.
        // Legacy algorithm consent still requires the direct connection flow.
        if Self.workgroupNeedsLegacyConsent(preset, servers: serverManager.servers) {
            connectionFailureMessage = Self.legacyWorkgroupMessage
            return
        }
        do {
            try MacWorkgroupLauncher.launch(preset: preset) { request in
                openWindow(id: "workspace", value: request)
            }
        } catch {
            connectionFailureMessage = error.localizedDescription
        }
    }
    #endif

    #if os(visionOS) || os(iOS)
    // MARK: - Reopening after a relaunch (W15)

    /// The workgroups the last run left, back as they were (`TerminalWorkgroupsToReopen`): on
    /// Vision Pro a window each, every terminal connecting; on iPhone and iPad the tabs, with the
    /// workgroup that was on screen shown again and only its selected terminal connecting — the
    /// others connect when shown (W4b). Each terminal in tmux attaches to its own session. Taken
    /// once per launch and only from a catalog that loaded: one that failed leaves the list for
    /// the next launch. From then on the list follows this run's workgroups. On Vision Pro a window
    /// that was an orb comes back as one: in the orb dock, or standing as its orb (`asOrb`).
    private func reopenWorkgroupsFromLastRun() {
        #if DEBUG
        // UI tests: `--demo-reopen` saves its machine first, then asks again.
        if TerminalWorkgroupsToReopen.demoReopen != nil, !TerminalWorkgroupsToReopen.shared.hasTaken,
           serverManager.familyCatalogLoaded,
           serverManager.servers.contains(where: { $0.id == TerminalWorkgroupsToReopen.demoServerID }) == false {
            guard !TerminalWorkgroupsToReopen.savingDemoServer else { return }
            TerminalWorkgroupsToReopen.savingDemoServer = true
            Task { @MainActor in
                await serverManager.addServer(TerminalWorkgroupsToReopen.demoServer())
                reopenWorkgroupsFromLastRun()
            }
            return
        }
        #endif
        // The catalog loads again with every change another device makes; only the first counts.
        guard !TerminalWorkgroupsToReopen.shared.hasTaken,
              let taken = TerminalWorkgroupsToReopen.shared.takeOnce(
                askedBy: "the Connections window", catalogLoaded: serverManager.familyCatalogLoaded) else { return }
        #if DEBUG
        let records = taken.isEmpty ? TerminalWorkgroupsToReopen.demoLastRun(servers: serverManager.servers) : taken
        #else
        let records = taken
        #endif
        #if os(visionOS)
        let connectsWhenShown = false
        #else
        let connectsWhenShown = true
        #endif
        var failures: [String] = []
        var reopened: [UUID] = []
        for record in records {
            let result = TerminalWorkgroupOpening.reopen(record, connectsWhenShown: connectsWhenShown,
                                                         sessionManager: sessionManager, settingsManager: settingsManager)
            failures += result.failures
            if result.opened { reopened.append(record.id) }
        }
        #if os(visionOS)
        // Each window as it was: told to the dock before the list is kept current, so the list
        // written next says the same.
        let orbs = GlassOrbDockModel.shared
        var intoDock = false
        for record in records where reopened.contains(record.id) {
            guard let orb = record.asOrb else { continue }
            let id = GlassTerminalCapability.sessionID(workgroupID: record.id)
            if orb.inDock {
                orbs.dock(id, size: orb.size)
                intoDock = true
            } else {
                orbs.opensAsOrb(id, growingBackTo: orb.size)
            }
        }
        #endif
        TerminalWorkgroupsToReopen.shared.keepCurrent(sessionManager)
        #if os(visionOS)
        for workgroupID in reopened where !orbs.isDocked(GlassTerminalCapability.sessionID(workgroupID: workgroupID)) {
            openWindow(id: "terminal", value: workgroupID)
        }
        if intoDock { orbs.open(with: openWindow) }
        // Connections, left in the dock, goes back once this is said: what failed is said on it.
        guard !reopened.isEmpty else {
            if !failures.isEmpty { connectionFailureMessage = failures.joined(separator: "\n") }
            orbs.lastRunCameBack()
            return
        }
        let notReopened = failures
        Task { @MainActor in
            let all = notReopened + (await TerminalWorkgroupOpening.connectReopened(
                reopened, sessionManager: sessionManager, settingsManager: settingsManager))
            if !all.isEmpty { connectionFailureMessage = all.joined(separator: "\n") }
            orbs.lastRunCameBack()
        }
        #else
        if let shown = records.first(where: \.isShown)?.id, reopened.contains(shown) {
            iOSRouter.showTerminal(workgroupID: shown)
        }
        if !failures.isEmpty { connectionFailureMessage = failures.joined(separator: "\n") }
        #endif
    }
    #endif

    // MARK: - Several running sessions at once (W13)

    /// Active's "Open N in New Window": one new window holding the sessions, a terminal each on
    /// its own tmux session, in Active's order (`TerminalOpenTogether`). On iPhone, iPad and
    /// Vision Pro it is a workgroup opened as any other is, so a phone connects only the terminal
    /// it shows; what could not open is said with whatever else failed, once it has opened.
    /// `select`: the one shown first, when not the first (a worker's row chosen in Active, agent tabs 2026-11-28).
    private func openTmuxSessionsTogether(_ targets: [TerminalTmuxTarget], select: TerminalTmuxTarget? = nil) {
        let plan = TerminalOpenTogether.plan(targets, servers: serverManager.servers)
        #if os(macOS)
        for request in TerminalOpenTogether.macLaunchRequests(for: plan.opening, select: select) {
            openWindow(id: "workspace", value: request)
        }
        if !plan.notOpened.isEmpty {
            connectionFailureMessage = plan.notOpened.joined(separator: "\n")
        }
        #else
        guard let preset = TerminalOpenTogether.workgroup(for: plan.opening, servers: serverManager.servers) else {
            if !plan.notOpened.isEmpty { connectionFailureMessage = plan.notOpened.joined(separator: "\n") }
            return
        }
        openVisionWorkgroup(preset, notOpened: plan.notOpened)
        if let select, select != plan.opening.first, let serverID = select.serverID {
            // Its terminal is made as the workgroup opens: shown once it is there.
            let manager = sessionManager
            Task { @MainActor in
                for _ in 0..<50 {
                    let members = manager.workgroup(for: preset.id)?.sessionIDs ?? []
                    if let terminal = members.lazy.compactMap({ manager.session(for: $0) }).first(where: {
                        $0.server.id == serverID && $0.tmuxSessionName == select.name
                    }) {
                        _ = manager.selectSession(terminal.id, inWorkgroup: preset.id)
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
        }
        #endif
    }



    /// Active's Open as Tab In: running sessions as more tabs of a window already open, which
    /// comes forward on the first of them (the owner, 2026-10-15). A window that has closed since
    /// the menu showed it gets a new window instead, as Open N in New Window makes.
    private func addTmuxSessions(_ targets: [TerminalTmuxTarget], toWindow windowID: UUID) {
        #if os(macOS)
        guard let window = MacWorkspacePreviewRegistry.shared.tabAdder(windowID: windowID) else {
            openTmuxSessionsTogether(targets)
            return
        }
        let plan = TerminalOpenTogether.plan(targets, servers: serverManager.servers, room: window.room)
        var failures = plan.notOpened
        for (target, tab) in zip(plan.opening, TerminalOpenTogether.macLaunchRequests(for: plan.opening).flatMap(\.tabs))
            where !window.add(tab) {
            failures.append("\(target.name) didn't open: the window has no room for another tab.")
        }
        NSApp.activate()
        window.window.makeKeyAndOrderFront(nil)
        if !failures.isEmpty { connectionFailureMessage = failures.joined(separator: "\n") }
        #else
        guard let workgroup = sessionManager.workgroup(for: windowID),
              TerminalWorkgroupOpening.isOpen(windowID, in: sessionManager) else {
            openTmuxSessionsTogether(targets)
            return
        }
        let servers = serverManager.servers
        let plan = TerminalOpenTogether.plan(targets, servers: servers,
                                             room: LayoutPreset.maximumSessionCount - workgroup.sessionIDs.count)
        guard let preset = TerminalOpenTogether.workgroup(for: plan.opening, servers: servers) else {
            if !plan.notOpened.isEmpty { connectionFailureMessage = plan.notOpened.joined(separator: "\n") }
            return
        }
        let restoration = LayoutRestorationPlan(preset: preset, availableServers: servers, substitutions: nil)
        let before = Set(workgroup.sessionIDs)
        Task { @MainActor in
            var failures = plan.notOpened + restoration.failures
            if opensWorkgroupSlotsLazily {
                // The phone: slots, connected as they are shown (W4b).
                failures += TerminalWorkgroupOpening.makeSlots(for: restoration, workgroupID: windowID,
                                                              sessionManager: sessionManager, settingsManager: settingsManager)
            } else {
                failures += await launchTerminals(of: restoration, into: windowID).failures
            }
            // Shown on the first that joined; `makeSlots` selects the workgroup's first.
            if let first = sessionManager.workgroup(for: windowID)?.sessionIDs.first(where: { !before.contains($0) }) {
                sessionManager.selectSession(first, inWorkgroup: windowID)
                showOpenWorkgroup(windowID)
                if opensWorkgroupSlotsLazily {
                    do {
                        try await TerminalWorkgroupOpening.connectShownSlot(in: windowID, sessionManager: sessionManager,
                                                                            settingsManager: settingsManager)
                    } catch {
                        failures.append(error.localizedDescription)
                    }
                }
            }
            if !failures.isEmpty { connectionFailureMessage = failures.joined(separator: "\n") }
        }
        #endif
    }

    /// A new window for `session`, keeping `windowSettings` as its own (a demo's; Connect gives none).
    private func presentTerminalWindow(for session: TerminalSession,
                                       windowSettings: GlassWindowOverrides = GlassWindowOverrides()) {
        #if os(visionOS)
        // A window dropped in the room for this server (D72) shows it; otherwise a new window.
        let reserved = runtime.takeReservedWindow(forServer: session.server.id)
        let workgroupID = sessionManager.createWorkgroup(
            id: reserved ?? UUID(),
            name: session.server.name,
            colorTag: session.server.colorTag,
            windowSettings: windowSettings
        )
        guard sessionManager.appendSession(session, toWorkgroup: workgroupID) else {
            sessionManager.closeSession(session)
            sessionManager.discardWorkgroupIfEmpty(workgroupID)
            connectionFailureMessage = "The terminal could not be added to its workgroup."
            return
        }
        if reserved == nil { openWindow(id: "terminal", value: workgroupID) }
        #elseif os(iOS)
        let workgroupID = sessionManager.createWorkgroup(
            name: session.server.name,
            colorTag: session.server.colorTag,
            windowSettings: windowSettings
        )
        guard sessionManager.appendSession(session, toWorkgroup: workgroupID) else {
            sessionManager.closeSession(session)
            sessionManager.discardWorkgroupIfEmpty(workgroupID)
            connectionFailureMessage = "The terminal could not be added to its workgroup."
            return
        }
        iOSRouter.showTerminal(workgroupID: workgroupID)
        #else
        var request = MacLiveSessionWorkspaceRouter.launchRequest(for: session, sessionManager: sessionManager)
        request.windowSettings = windowSettings
        openWindow(id: "workspace", value: request)
        #endif
    }
    
    private func connectToServer(
        _ server: ServerConfiguration,
        purpose: TerminalSession.Purpose = .terminal,
        tmux: TerminalTmuxAttachment? = nil,
        withoutTmux: Bool = false,
        legacyAlgorithmsConfirmed: Bool = false
    ) {
        if server.legacyAlgorithmsEnabled && !legacyAlgorithmsConfirmed {
            pendingConnectionPurpose = purpose
            pendingTmuxAttachment = tmux
            pendingWithoutTmux = withoutTmux
            pendingLegacyAlgorithmServer = server
            return
        }

        guard !connectingServerIDs.contains(server.id) else { return }
        connectingServerIDs.insert(server.id)

        Task { @MainActor in
            defer { connectingServerIDs.remove(server.id) }

            let launch: AuthorizedSessionLaunch
            do {
                launch = try await sessionManager.createAuthorizedSession(
                    for: server,
                    settingsManager: settingsManager,
                    purpose: purpose,
                    tmux: tmux,
                    withoutTmux: withoutTmux,
                    initialTerminalPresentation: { pendingSession in
                        presentConnectionSurface(for: pendingSession)
                    }
                )
            } catch {
                if let promptServer = Self.targetPasswordPromptServer(
                    for: error,
                    requestedServerID: server.id
                ) {
                    pendingConnectionPurpose = purpose
                    pendingTmuxAttachment = tmux
                    pendingWithoutTmux = withoutTmux
                    passwordPromptServer = promptServer
                } else {
                    let message = Self.connectionFailureMessage(
                        base: error.localizedDescription,
                        diagnostics: nil,
                        host: server.host,
                        mayBeLocalNetworkDenial: GlassLocalNetworkAccess.mayBeDenial(error)
                    )
                    connectionFailureMessage = message
                    report(.failed(message), for: server.id)
                }
                return
            }

            let session = launch.session
            if let challenge = session.pendingHostKeyChallenge,
               settingsManager.hostKeyVerificationMode == HostKeyVerificationMode.ask.rawValue {
                pendingTrustSession = session
                pendingTrustChallenge = challenge
                return
            }

            if session.state == .connected {
                if !session.didRequestInitialTerminalPresentation {
                    presentConnectionSurface(for: session)
                }
                report(.connected, for: server.id)
                return
            }

            if case .error(let message) = session.state {
                if session.didRequestInitialTerminalPresentation {
                    report(.failed(message), for: server.id)
                    return
                }
                let failure = Self.connectionFailureMessage(
                    base: message,
                    diagnostics: session.lastConnectionDiagnostics,
                    host: server.host,
                    mayBeLocalNetworkDenial: session.lastConnectionMayBeLocalNetworkDenial
                )
                connectionFailureMessage = failure
                report(.failed(failure), for: server.id)
                sessionManager.closeSession(session)
                return
            }
            // A strict-mode host-key rejection leaves the session neither connected nor errored;
            // the flow has already told the user. The attempt is over either way.
            report(.dismissed, for: server.id)
        }
    }

    private func presentConnectionSurface(for session: TerminalSession) {
        guard session.purpose == .sftp else {
            presentTerminalWindow(for: session)
            return
        }
        let folder = runtime.takeFilesFolder(for: session.server.id)
        #if os(iOS)
        iOSRouter.showSFTP(sessionID: session.id, initialPath: folder)
        #else
        openWindow(id: "sftp", value: SFTPBrowserContext(sessionID: session.id, initialPath: folder))
        #endif
    }

    private var trustPromptBinding: Binding<Bool> {
        Binding(
            get: { interactiveHostKeyTrustIsAllowed && pendingTrustChallenge != nil },
            set: { isPresented in
                if !isPresented {
                    if pendingTrustBrokerRequest != nil {
                        // Dismissed without an explicit answer: the caller is still suspended,
                        // so it gets a refusal rather than waiting forever.
                        answerTrustBroker(.reject)
                    } else if !interactiveHostKeyTrustIsAllowed,
                              let challenge = pendingTrustChallenge,
                              let session = pendingTrustSession {
                        rejectStrictHostKeyChallenge(challenge, for: session)
                    } else {
                        closePendingTrustSessionAndClearPrompt()
                    }
                }
            }
        )
    }

    /// Shows the broker's next request, but never over a session's own challenge.
    private func adoptBrokeredTrustRequestIfIdle() {
        guard pendingTrustChallenge == nil, pendingTrustBrokerRequest == nil,
              let request = runtime.trustBroker.pending else { return }
        pendingTrustBrokerRequest = request
        pendingTrustChallenge = request.challenge
    }

    private func answerTrustBroker(_ decision: SSHHostTrustDecision) {
        pendingTrustBrokerRequest = nil
        pendingTrustChallenge = nil
        runtime.trustBroker.answer(decision)
    }

    private var interactiveHostKeyTrustIsAllowed: Bool {
        settingsManager.hostKeyVerificationMode == HostKeyVerificationMode.ask.rawValue
    }

    private var trustPromptTitle: String {
        pendingTrustChallenge?.reason == .changed ? "SSH Host Key Changed" : "Trust SSH Host Key?"
    }

    private var trustPromptConfirmTitle: String {
        pendingTrustChallenge?.reason == .changed ? "Trust Changed Key" : "Trust and Connect"
    }

    private func trustPromptMessage(for challenge: HostKeyTrustChallenge) -> String {
        switch challenge.reason {
        case .unknown:
            return "\(challenge.summary)\n\nAlgorithm: \(challenge.algorithm)\nFingerprint: \(challenge.fingerprintSHA256)"
        case .changed:
            return "The saved host key for \(challenge.host):\(challenge.port) no longer matches the server. This can happen after a legitimate server rebuild, but it can also indicate a security risk.\n\nNew algorithm: \(challenge.algorithm)\nNew fingerprint: \(challenge.fingerprintSHA256)"
        }
    }

    private func stageHostKeyChallenge(
        _ challenge: HostKeyTrustChallenge,
        for session: TerminalSession
    ) {
        guard interactiveHostKeyTrustIsAllowed else {
            rejectStrictHostKeyChallenge(challenge, for: session)
            return
        }
        pendingTrustSession = session
        pendingTrustChallenge = challenge
    }

    private func rejectStrictHostKeyChallenge(
        _ challenge: HostKeyTrustChallenge,
        for session: TerminalSession
    ) {
        let reason = challenge.reason == .changed
            ? "the presented key does not match the saved key"
            : "the presented key has not been saved"
        let message =
            "Strict host-key verification blocked the connection to \(challenge.host):\(challenge.port) because \(reason). No trust decision was recorded."
        connectionFailureMessage = message
        report(.failed(message), for: session.server.id)
        session.pendingHostKeyChallenge = nil
        sessionManager.closeSession(session)
        clearPendingTrustPrompt()
    }

    private var connectionFailureAlertBinding: Binding<Bool> {
        Binding(
            get: { connectionFailureMessage != nil },
            set: { isPresented in
                if !isPresented {
                    connectionFailureMessage = nil
                }
            }
        )
    }

    private var legacyAlgorithmPromptBinding: Binding<Bool> {
        Binding(
            get: { pendingLegacyAlgorithmServer != nil },
            set: { isPresented in
                if !isPresented, let server = pendingLegacyAlgorithmServer {
                    report(.dismissed, for: server.id)
                    pendingLegacyAlgorithmServer = nil
                }
            }
        )
    }

    // MARK: - Outcome reports (the shell's `GlassCapability.open` callback)

    /// Delivers the shell's outcome for a server's attempt, once; later calls for the same
    /// attempt are no-ops. Attempts the terminal started itself have no report.
    private func report(_ outcome: GlassCapabilityOutcome, for serverID: UUID) {
        guard let pending = outcomeReports.removeValue(forKey: serverID) else { return }
        pending(outcome)
    }

    static func targetPasswordPromptServer(
        for error: Error,
        requestedServerID: UUID
    ) -> ServerConfiguration? {
        guard let sessionError = error as? SessionOpenError,
              case .missingPassword(let server, .target) = sessionError,
              server.id == requestedServerID else {
            return nil
        }
        return server
    }

    /// The failure, its diagnostics, and — only where the failure could be the system keeping
    /// Glass off the local network, and the host is on it — how to allow that. It was offered
    /// for any failure on a local-looking host: a refused port, a timeout, a wrong password
    /// (B-X13, 2026-10-13).
    static func connectionFailureMessage(
        base: String,
        diagnostics: String?,
        host: String,
        mayBeLocalNetworkDenial: Bool
    ) -> String {
        var sections = [base]
        if let diagnostics,
           !diagnostics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sections.append(diagnostics)
        }
        if mayBeLocalNetworkDenial, GlassLocalNetworkAccess.isLikelyLocalHost(host) {
            sections.append(GlassLocalNetworkAccess.advice)
        }
        return sections.joined(separator: "\n\n")
    }

    private func submitPassword(
        _ password: String,
        for server: ServerConfiguration
    ) async -> String? {
        if let savedServer = serverManager.server(for: server.id) {
            do {
                // On trial: kept only if this sign-in succeeds.
                try await serverManager.tryPassword(password, for: savedServer)
                connectToServer(savedServer, purpose: pendingConnectionPurpose, tmux: pendingTmuxAttachment,
                                withoutTmux: pendingWithoutTmux)
                return nil
            } catch {
                return "The password could not be saved in Keychain. \(error.localizedDescription)"
            }
        }
        return await connectTransient(server, password: password)
    }

    /// One-off connection that is never saved (quick connect from a Tailscale device). Returns a
    /// failure message, or nil when a session was presented or a prompt was staged.
    private func connectTransient(
        _ server: ServerConfiguration,
        password: String
    ) async -> String? {
        do {
            let launch = try await sessionManager.createTransientAuthorizedSession(
                for: server,
                settingsManager: settingsManager,
                password: password,
                initialTerminalPresentation: { pendingSession in
                    presentTerminalWindow(for: pendingSession)
                }
            )
            if launch.session.state == .connected {
                if !launch.session.didRequestInitialTerminalPresentation {
                    presentTerminalWindow(for: launch.session)
                }
                return nil
            }
            if let challenge = launch.session.pendingHostKeyChallenge {
                stageHostKeyChallenge(challenge, for: launch.session)
                return nil
            }
            if case .error(let message) = launch.session.state {
                if launch.session.didRequestInitialTerminalPresentation {
                    return nil
                }
                sessionManager.closeSession(launch.session)
                return message
            }
            if launch.session.didRequestInitialTerminalPresentation {
                return nil
            }
            sessionManager.closeSession(launch.session)
            return "The server did not establish a terminal session."
        } catch {
            return error.localizedDescription
        }
    }

    /// Reconnects the session whose host key the user just trusted. The caller takes it out of
    /// the prompt state first (`takePendingTrustSession`), before any await.
    ///
    /// The session is taken out of the prompt state *before* the reconnect task starts. The
    /// alert's Confirm action runs first, then SwiftUI sets the alert's `isPresented` binding to
    /// false, whose setter performs the Cancel cleanup (close and unregister the pending
    /// session). With the session still pending at that point, the cleanup closed it before the
    /// task ran `reconnect`, which then threw `sessionNotRegistered` — the post-trust failure
    /// seen against the real host. Clearing synchronously leaves the dismissal nothing to close.

    /// Clears the prompt state and hands back the session it held, so the prompt's dismissal
    /// cannot close the session a retry is about to reconnect. Nonisolated for unit testing.
    nonisolated static func takePendingTrustSession(
        _ session: inout TerminalSession?,
        challenge: inout HostKeyTrustChallenge?
    ) -> TerminalSession? {
        defer { session = nil; challenge = nil }
        return session
    }

    private func reconnectTrustedSession(_ session: TerminalSession) {
        let serverID = session.server.id
        Task { @MainActor in
            if let updatedServer = serverManager.server(for: serverID) {
                session.server = updatedServer
            }
            session.pendingHostKeyChallenge = nil
            do {
                try await sessionManager.reconnect(session, settingsManager: settingsManager)
            } catch {
                connectionFailureMessage = error.localizedDescription
                report(.failed(error.localizedDescription), for: serverID)
                sessionManager.closePendingHostTrustSession(session)
                return
            }
            if session.state == .connected {
                if !session.didRequestInitialTerminalPresentation {
                    presentConnectionSurface(for: session)
                }
                report(.connected, for: serverID)
            } else {
                if case .error(let message) = session.state {
                    connectionFailureMessage = message
                    report(.failed(message), for: serverID)
                } else {
                    report(.dismissed, for: serverID)
                }
                sessionManager.closePendingHostTrustSession(session)
            }
        }
    }

    private func closePendingTrustSessionAndClearPrompt() {
        if let session = pendingTrustSession {
            report(.dismissed, for: session.server.id)
            sessionManager.closePendingHostTrustSession(session)
        }
        clearPendingTrustPrompt()
    }

    private func clearPendingTrustPrompt() {
        pendingTrustSession = nil
        pendingTrustChallenge = nil
    }

}

#if DEBUG
extension TerminalConnectFlow {
    /// `--demo-bell <tabs>[@<seconds>]` in a `--ui-testing` run: the demo window's tabs at these places (0 the first),
    /// comma-separated, ring their bell that long after it opens (12 s if not said): the bell's notice on their tabs,
    /// their orbs and their cards (2026-11-03).
    static var demoBellTabs: (tabs: [Int], after: Double)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--ui-testing"), let flag = arguments.firstIndex(of: "--demo-bell"),
              arguments.indices.contains(flag + 1) else { return nil }
        let parts = arguments[flag + 1].split(separator: "@", maxSplits: 1)
        let tabs = parts[0].split(separator: ",").compactMap { Int($0) }
        guard !tabs.isEmpty else { return nil }
        return (tabs, parts.count > 1 ? Double(parts[1]) ?? 12 : 12)
    }

    /// `--demo-foreign-grid <rows>` in a `--ui-testing` run: the demo terminal shows tmux's window
    /// at another device's size, this many rows high (2026-11-03: typing unseen on the headset).
    static var demoForeignGridRows: Int? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--ui-testing"), let flag = arguments.firstIndex(of: "--demo-foreign-grid"),
              arguments.indices.contains(flag + 1), let rows = Int(arguments[flag + 1]), rows > 0 else { return nil }
        return rows
    }

    /// `--demo-connection-lost <seconds>` in a `--ui-testing` run: the demo window's first terminal loses its
    /// connection that long after it opens, and its Reconnect comes back connected (2026-11-10: the panel over a
    /// terminal without its connection). With `--demo-needs-tailscale`, it is lost as a machine on a tailnet is
    /// with Tailscale off on this device.
    static var demoConnectionLostAfter: Double? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--ui-testing"), let flag = arguments.firstIndex(of: "--demo-connection-lost"),
              arguments.indices.contains(flag + 1), let seconds = Double(arguments[flag + 1]), seconds >= 0
        else { return nil }
        return seconds
    }

    /// Drops `session`'s demo connection after `--demo-connection-lost`'s wait, when it was given.
    func demoLoseConnectionIfAsked(_ session: TerminalSession) {
        guard let seconds = Self.demoConnectionLostAfter else { return }
        session.demoReconnects = true
        let needsTailscale = ProcessInfo.processInfo.arguments.contains("--demo-needs-tailscale")
        Task { @MainActor [weak session] in
            try? await Task.sleep(for: .seconds(seconds))
            session?.demoLoseConnection(needsTailscale: needsTailscale)
        }
    }
}

/// The demo terminal's answer to the mouse wheel (screenshots and UI tests only): the SGR wheel
/// reports a program with the mouse is sent, shown on the status line as tmux shows its scroll.
@MainActor
final class DemoWheelAnswer {
    /// The demo terminal it answers for; `demoScreen` holds its session here too, to draw into.
    weak var session: TerminalSession?

    nonisolated static func reply(to data: Data) -> Data? {
        let text = String(decoding: data, as: UTF8.self)
        let up = text.components(separatedBy: "\u{1B}[<64;").count - 1
        let down = text.components(separatedBy: "\u{1B}[<65;").count - 1
        guard up + down > 0 else { return nil }
        return Data("\u{1B}7\u{1B}[999;30H\u{1B}[7m[wheel \(up > 0 ? "up" : "down")]\u{1B}[0m\u{1B}8".utf8)
    }
}
#endif
