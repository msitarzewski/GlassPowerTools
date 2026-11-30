//
//  TerminalTailscaleView.swift
//  Glass Power Tools — GlassTerminal
//
//  Tailscale in the library: Network ▸ Tailscale, glas.sh's own names for it (B-F14, the owner's pass-2 list of
//  2026-09-13), in place of the window of its own it had since the merge (the owner, 2026-11-29, on that window with
//  nothing set up: "This whole system needs attention"). Two columns over one model, as Workgroups is: the machines on
//  the tailnet, or what stands in their place, the setup page among them; and a machine.
//
//  The setup page goes in the wider column (`setupBeside`): the list's on the Mac, whose library keeps its detail
//  column narrow (a form there cut its own labels off, seen in the screenshot VM), and on a phone, where it then needs
//  no push; the detail's on an iPad and the Vision Pro, whose list column is the narrow one (seen in the simulator).
//
//  Set up with a read-only OAuth client made on the admin console's Trust credentials page, or an API key. Tailscale
//  offers outside apps no sign-in of their own (`tasks/2026-11/2026-11-29_tailscale-panel.md`).
//

import SwiftUI
import os
import GlassConnectionUI
import GlassShell
import GlassLayers
import GlasSecretStore

/// What the Tailscale panel's two columns share: the client, what is chosen, and whether anything is set up.
@MainActor @Observable
final class TerminalTailscaleModel {
    /// The admin console's pages the setup page links to (Tailscale's docs, 2026-11-29: "Open the Trust credentials
    /// page of the admin console"; API access tokens "can be generated from the Keys page of the admin console").
    static let trustCredentialsURL = URL(string: "https://console.tailscale.com/admin/settings/trust-credentials")!
    static let keysURL = URL(string: "https://console.tailscale.com/admin/settings/keys")!

    let client = TailscaleClient()
    /// The machine chosen, by its Tailscale id: the panel's selection, which a phone pushes.
    var selection: String?
    /// Setting up again over saved credentials (Change Credentials, or ones Tailscale refused): the setup page in the
    /// list's place until saved or cancelled. Not the selection, which a phone would push.
    var isChangingCredentials = false
    /// Whether credentials are saved, as the keychain last said; nil until it has been asked.
    var presence: TailscaleCredentialPresence?
    /// A setup that couldn't be saved, in words.
    var setupFailure: String?
    var isSaving = false
    /// Asking to remove the saved credentials.
    var confirmsRemoval = false
    /// The machine whose SSH sign-in is being asked for, to connect to it without saving it.
    var quickConnectDevice: TailscaleDevice?
    var quickConnectFailure: String?
    /// Screenshots only: a list made up, kept as it is.
    @ObservationIgnored var isDemo = false

    @ObservationIgnored private let readPresence: @Sendable () async -> TailscaleCredentialPresence
    /// Settings ▸ Tailscale's tailnet, empty for the credential's own; set by the runtime.
    @ObservationIgnored var tailnet: @MainActor () -> String = { "" }

    init(readPresence: @escaping @Sendable () async -> TailscaleCredentialPresence = { await TailscaleClient.storedCredentialPresence() }) {
        self.readPresence = readPresence
    }

    /// What the list's column shows.
    enum Screen: Equatable {
        case checking
        case setUp
        case loading
        case failed(TailscaleFailure)
        case empty
        /// The list; with the last load's failure over it when one is still listed from before.
        case devices(stale: TailscaleFailure?)
    }

    /// What the list's column shows, setting up again aside: `.setUp` only when nothing is set up.
    var screen: Screen {
        guard let presence else { return .checking }
        switch presence {
        case .absent: return .setUp
        case .unavailable: return .failed(.unreadable)
        case .configured: break
        }
        if let failure = client.failure {
            if failure == .notSetUp { return .setUp }
            // Nothing to list, or nothing the list can be trusted for: the failure in its place.
            if client.devices.isEmpty || failure.needsSetUp || failure == .unreadable { return .failed(failure) }
            return .devices(stale: failure)
        }
        if client.devices.isEmpty { return client.hasLoaded ? .empty : .loading }
        return .devices(stale: nil)
    }

    /// Whether the setup page shows: nothing set up, or setting up again.
    var isSettingUp: Bool { isChangingCredentials || screen == .setUp }

    var selectedDevice: TailscaleDevice? {
        guard let selection else { return nil }
        return client.devices.first { $0.id == selection }
    }

    /// The sidebar row's count: the machines listed, once they are.
    var deviceCount: Int? {
        if case .devices = screen { return client.devices.count }
        return nil
    }

    /// Asks the keychain what is saved: at launch, without asking Tailscale anything.
    func refreshPresence() async {
        guard !isDemo else { return }
        presence = await readPresence()
    }

    /// Asks the keychain what is saved, and lists the machines when something is.
    func refresh() async {
        guard !isDemo else { return }
        await refreshPresence()
        guard presence == .configured else { return }
        await client.loadDevices(tailnet: Self.effectiveTailnet(tailnet()))
        if client.failure == .notSetUp { presence = .absent }
    }

    /// The credentials changed (here, or in Settings ▸ Tailscale's tailnet): what was listed for the old ones goes.
    func credentialsChanged() async {
        guard !isDemo else { return }
        client.invalidateCredentialState()
        selection = nil
        await refresh()
    }

    static func effectiveTailnet(_ tailnet: String) -> String {
        let trimmed = tailnet.trimmingCharacters(in: .whitespacesAndNewlines)
        // "-": the tailnet the credential belongs to.
        return trimmed.isEmpty ? "-" : trimmed
    }

    /// Saves a credential and lists with it. The method in use changes only once its credential is written.
    func save(_ credential: TailscaleSetupCredential) async {
        isSaving = true
        defer { isSaving = false }
        setupFailure = nil
        do {
            switch credential {
            case .oauthClient(let id, let secret):
                try KeychainManager.saveTailscaleOAuthCredentials(clientID: id, clientSecret: secret)
            case .apiKey(let key):
                try KeychainManager.saveTailscaleAPIKey(key)
            }
        } catch {
            Logger.tailscale.error("Tailscale credentials weren't saved: \(String(describing: error), privacy: .public)")
            setupFailure = "They couldn't be saved on this device. If it's locked, unlock it and try again."
            return
        }
        GlassUITestRun.settingsDefaults.set(credential.method.rawValue, forKey: UserDefaultsKeys.tailscaleAuthMethod)
        isChangingCredentials = false
        NotificationCenter.default.post(name: .tailscaleCredentialsDidChange, object: nil)
        await credentialsChanged()
    }

    /// Removes both kinds of credential this device holds for Tailscale.
    func removeCredentials() async {
        var failed = false
        for remove in [KeychainManager.deleteTailscaleAPIKey, KeychainManager.deleteTailscaleOAuthCredentials] {
            do { try remove() } catch SecretStoreError.notFound {
            } catch {
                failed = true
                Logger.tailscale.error("A Tailscale credential wasn't removed: \(String(describing: error), privacy: .public)")
            }
        }
        if failed { setupFailure = "Some of it couldn't be removed from this device. If it's locked, unlock it and try again." }
        isChangingCredentials = false
        NotificationCenter.default.post(name: .tailscaleCredentialsDidChange, object: nil)
        await credentialsChanged()
    }

    /// The saved credential's kind, for the setup page to start on.
    var savedMethod: TailscaleAuthMethod {
        TailscaleAuthMethod(rawValue: GlassUITestRun.settingsDefaults.string(forKey: UserDefaultsKeys.tailscaleAuthMethod) ?? "")
            ?? .oauthClient
    }
}

/// What the setup page saves.
enum TailscaleSetupCredential: Equatable {
    case oauthClient(id: String, secret: String)
    case apiKey(String)

    var method: TailscaleAuthMethod {
        switch self {
        case .oauthClient: .oauthClient
        case .apiKey: .apiKey
        }
    }

    /// From what was typed, trimmed; nil until everything it needs is there.
    static func entered(method: TailscaleAuthMethod, clientID: String, clientSecret: String, apiKey: String) -> Self? {
        func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        switch method {
        case .oauthClient:
            let id = trimmed(clientID), secret = trimmed(clientSecret)
            return id.isEmpty || secret.isEmpty ? nil : .oauthClient(id: id, secret: secret)
        case .apiKey:
            let key = trimmed(apiKey)
            return key.isEmpty ? nil : .apiKey(key)
        }
    }
}

struct TerminalTailscaleView: View {
    @Environment(SessionManager.self) private var sessionManager
    @Environment(SettingsManager.self) private var settingsManager
    @Environment(GlassTerminalRuntime.self) private var runtime

    /// Which column this instance draws. The library renders both over one model.
    enum Presentation { case results, detail }
    let presentation: Presentation
    @Bindable var model: TerminalTailscaleModel
    @Environment(\.glassLibraryIsStacked) private var isStacked

    private var serverManager: ServerManager { sessionManager.serverManager }

    /// The setup page in the detail column, beside the list: where the detail is the wider column, an iPad's and the
    /// Vision Pro's. In the list's on the Mac, whose detail column is narrow, and on a phone, whose stack has one.
    private var setupBeside: Bool {
        #if os(macOS)
        false
        #else
        !isStacked
        #endif
    }

    var body: some View {
        switch presentation {
        case .results:
            results
                .task { serverManager.loadServersIfNeeded() }
                .task(id: settingsManager.tailscaleTailnet) { await model.refresh() }
                .onChange(of: model.client.devices.map(\.id)) { _, ids in
                    if let id = model.selection, !ids.contains(id) { model.selection = nil }
                }
                .confirmationDialog("Remove Tailscale From This Device?", isPresented: $model.confirmsRemoval,
                                    titleVisibility: .visible) {
                    Button("Remove", role: .destructive) { Task { await model.removeCredentials() } }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Its credentials are deleted from this device. Machines saved in the library stay, and so does the credential in Tailscale's admin console.")
                }
        case .detail:
            detail
        }
    }

    // MARK: The list's column

    @ViewBuilder
    private var results: some View {
        Group {
            if model.isSettingUp && !setupBeside {
                TerminalTailscaleSetupPage(model: model)
            } else {
                resultsScreen
            }
        }
        .accessibilityIdentifier("connection-library-results-network")
        #if os(visionOS)
        .glassSpatialColumn("Tailscale") { actions }
        #else
        .navigationTitle("Tailscale")
        .toolbar { ToolbarItem { actions } }
        #endif
    }

    @ViewBuilder
    private var resultsScreen: some View {
        switch model.screen {
        case .checking, .loading:
            ProgressView("Listing machines…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .setUp:
            // The setup page is beside this, in the wider column.
            ContentUnavailableView {
                Label(TailscaleFailure.notSetUp.title, systemImage: "network")
            } description: {
                Text(TailscaleFailure.notSetUp.detail)
            }
        case .failed(let failure):
            failureView(failure)
        case .empty:
            ContentUnavailableView {
                Label("No Machines", systemImage: "network")
            } description: {
                Text("Your tailnet has no computers or servers. Phones and tablets aren't listed: they don't take SSH.")
            } actions: {
                Button("Refresh") { Task { await model.refresh() } }
            }
        case .devices(let stale):
            deviceList(stale: stale)
        }
    }

    private func failureView(_ failure: TailscaleFailure) -> some View {
        ContentUnavailableView {
            Label(failure.title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(failure.detail)
        } actions: {
            if failure.needsSetUp {
                Button("Set Up Again") { model.isChangingCredentials = true }
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Try Again") { Task { await model.refresh() } }
                    .buttonStyle(.borderedProminent)
            }
        }
        .accessibilityIdentifier("tailscale-failure")
    }

    private func deviceList(stale: TailscaleFailure?) -> some View {
        List(selection: Binding(get: { model.selection }, set: { model.selection = $0 })) {
            if let stale {
                // The list stays, said to be the last one, with the way to a fresh one.
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(stale.title, systemImage: "exclamationmark.triangle")
                            .font(.subheadline.weight(.semibold))
                        Text("This is the list from before. \(stale.detail)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Try Again") { Task { await model.refresh() } }
                    }
                    .padding(.vertical, 4)
                }
            }
            Section {
                ForEach(model.client.devices) { device in
                    row(device)
                        .tag(device.id)
                        #if os(iOS)
                        .contentShape(Rectangle())
                        .onTapGesture { model.selection = device.id }
                        #endif
                        .glassSpatialListRow()
                        .accessibilityIdentifier("connection-library-tailscale-\(device.id)")
                        .contextMenu {
                            if savedServer(for: device) == nil {
                                Button("Save to Library", systemImage: "square.and.arrow.down") { save(device) }
                            }
                        }
                }
            }
        }
        .glassSpatialList()
        .scrollContentBackground(.hidden)
        #if os(iOS)
        .refreshable { await model.refresh() }
        #endif
    }

    private func row(_ device: TailscaleDevice) -> some View {
        GlassLibraryConnectionRow(name: device.hostname, subtitle: Self.subtitle(device)) {
            Circle()
                .fill(device.isOnline ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 8, height: 8)
                .accessibilityLabel(device.isOnline ? "Online" : "Offline")
        }
    }

    /// Its address and system, and when it was last online when it isn't now.
    static func subtitle(_ device: TailscaleDevice, now: Date = .now) -> String {
        [device.sshAddress, device.os, device.isOnline ? nil : lastSeen(device, now: now)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    static func lastSeen(_ device: TailscaleDevice, now: Date = .now) -> String {
        guard let seen = device.lastSeen else { return "Offline" }
        return "Last seen \(seen.formatted(.relative(presentation: .named, unitsStyle: .wide)))"
    }

    /// Refresh, and changing or removing the credentials, once they're set.
    @ViewBuilder private var actions: some View {
        if (model.presence == .configured || model.presence == .unavailable) && !model.isChangingCredentials {
            Menu {
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
                Divider()
                Button("Change Credentials…", systemImage: "key") { model.isChangingCredentials = true }
                Button("Remove From This Device…", systemImage: "trash", role: .destructive) {
                    model.confirmsRemoval = true
                }
            } label: {
                Label("Tailscale", systemImage: "ellipsis.circle")
            }
            .accessibilityIdentifier("tailscale-actions")
        }
    }

    // MARK: The detail column

    @ViewBuilder
    private var detail: some View {
        if model.isSettingUp && setupBeside {
            TerminalTailscaleSetupPage(model: model)
            #if os(visionOS)
                // A header with nothing to name, for the window's sidebar toggle (W33): the page names itself.
                .glassSpatialColumn("")
            #endif
        } else if let device = model.selectedDevice {
            deviceDetail(device)
        } else if case .devices = model.screen, !model.isSettingUp {
            // Not while the setup page stands in the list's place: there is no list to choose from.
            ContentUnavailableView {
                Label("Select a Machine", systemImage: "network")
            } description: {
                Text("Choose one to connect to it or save it in the library.")
            }
            .accessibilityIdentifier("connection-library-detail-empty-tailscale")
            #if os(visionOS)
            .glassSpatialColumn("")
            #endif
        } else {
            // What the list's column already says, not said again here.
            Color.clear
            #if os(visionOS)
                .glassSpatialColumn("")
            #endif
        }
    }

    private func savedServer(for device: TailscaleDevice) -> ServerConfiguration? {
        serverManager.servers.first { $0.provenance?.provider == .tailscale && $0.provenance?.externalID == device.id }
    }

    private func save(_ device: TailscaleDevice) {
        guard savedServer(for: device) == nil else { return }
        guard let draft = TerminalTailscaleImport.draft(for: device) else {
            model.quickConnectFailure = "This machine's details from Tailscale couldn't be used, so it wasn't saved."
            return
        }
        runtime.enqueue(.addServer(draft: draft))
    }

    private func deviceDetail(_ device: TailscaleDevice) -> some View {
        let saved = savedServer(for: device)
        return GlassLibraryDetail(title: device.hostname, content: {
            Section("Machine") {
                LabeledContent("Name", value: device.hostname)
                LabeledContent("Address", value: device.sshAddress)
                LabeledContent("System", value: device.os)
                LabeledContent("Status", value: device.isOnline ? "Online" : Self.lastSeen(device))
                if !device.user.isEmpty {
                    LabeledContent("Owner", value: device.user)
                }
            }
            Section("Library") {
                LabeledContent("Saved As", value: saved?.name ?? "Not saved")
            }
        }, actions: {
            HStack {
                if let saved {
                    Button("Edit", systemImage: "pencil") { runtime.enqueue(.editServer(saved, hostContext: nil)) }
                    Button("Connect", systemImage: "terminal") { runtime.requestConnect(serverID: saved.id) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("connection-library-connect-tailscale-\(device.id)")
                } else {
                    Button("Save to Library", systemImage: "square.and.arrow.down") { save(device) }
                        .accessibilityIdentifier("connection-library-import-tailscale-\(device.id)")
                    Button("Connect", systemImage: "terminal") { model.quickConnectDevice = device }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("connection-library-connect-tailscale-\(device.id)")
                }
            }
            .buttonStyle(.bordered)
            .labelStyle(.titleAndIcon)
        })
        .accessibilityIdentifier("connection-library-detail-tailscale-\(device.id)")
        .modifier(TerminalTailscaleQuickConnect(model: model))
    }
}

/// Connecting to a listed machine without saving it: its SSH sign-in, asked for here.
private struct TerminalTailscaleQuickConnect: ViewModifier {
    @Environment(GlassTerminalRuntime.self) private var runtime
    @Bindable var model: TerminalTailscaleModel
    @State private var username = ""
    @State private var password = ""
    @State private var port = "22"

    func body(content: Content) -> some View {
        content
            .alert("Sign In to \(model.quickConnectDevice?.hostname ?? "the Machine")", isPresented: Binding(
                get: { model.quickConnectDevice != nil },
                set: { if !$0 { finish() } }
            )) {
                TextField("Username", text: $username)
                    .terminalTextInputDefaults()
                SecureField("Password", text: $password)
                TextField("Port", text: $port)
                    .terminalNumericInput()
                Button("Connect") { connect() }
                Button("Cancel", role: .cancel) { finish() }
            } message: {
                if let device = model.quickConnectDevice {
                    Text("Its SSH username and password, for \(device.sshAddress).")
                }
            }
            .alert("Tailscale", isPresented: Binding(
                get: { model.quickConnectFailure != nil },
                set: { if !$0 { model.quickConnectFailure = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.quickConnectFailure ?? "")
            }
    }

    private func connect() {
        guard let device = model.quickConnectDevice else { return }
        guard let number = Int(port), (1...65_535).contains(number) else {
            finish()
            model.quickConnectFailure = "Enter an SSH port from 1 through 65535."
            return
        }
        let config = ServerConfiguration(name: device.hostname, host: device.sshAddress, port: number, username: username)
        let secret = password
        finish()
        runtime.enqueue(.quickConnect(config, password: secret))
    }

    private func finish() {
        username = ""
        password = ""
        port = "22"
        model.quickConnectDevice = nil
    }
}

/// Setting Tailscale up: what it's for, where in Tailscale's admin console to make the credential, and the fields for
/// it. A read-only OAuth client first: it can be held to reading devices and doesn't expire; an API key can do anything
/// its maker can and lasts 90 days at most (Tailscale's docs, 2026-11-29).
struct TerminalTailscaleSetupPage: View {
    @Bindable var model: TerminalTailscaleModel
    @State private var method: TailscaleAuthMethod = .oauthClient
    @State private var clientID = ""
    @State private var clientSecret = ""
    @State private var apiKey = ""

    private var entered: TailscaleSetupCredential? {
        .entered(method: method, clientID: clientID, clientSecret: clientSecret, apiKey: apiKey)
    }

    private var isChange: Bool { model.presence == .configured || model.presence == .unavailable }

    var body: some View {
        Form {
            Section {
                Text("Glass Power Tools lists the machines on your tailnet so you can connect to them or save them in the library. It only reads that list, using a credential you make in Tailscale's admin console.")
                    .foregroundStyle(.secondary)
            } header: {
                Text(isChange ? "Change Credentials" : "Set Up Tailscale")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .textCase(nil)
            }
            Section {
                Picker("Credential", selection: $method) {
                    Text("OAuth Client").tag(TailscaleAuthMethod.oauthClient)
                    Text("API Key").tag(TailscaleAuthMethod.apiKey)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("tailscale-setup-method")
            }
            switch method {
            case .oauthClient:
                Section {
                    Link(destination: TerminalTailscaleModel.trustCredentialsURL) {
                        Label("Open Trust Credentials in Tailscale", systemImage: "arrow.up.forward.app")
                    }
                    Text("Choose Credential, then OAuth. Allow Read on devices:core, which lists devices, and nothing else. Then choose Generate credential.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Make a Read-Only OAuth Client")
                }
                Section {
                    TextField("Client ID", text: $clientID)
                        .terminalTextInputDefaults()
                        .accessibilityIdentifier("tailscale-setup-client-id")
                    SecureField("Client Secret", text: $clientSecret)
                        .textContentType(.init(rawValue: ""))
                        .accessibilityIdentifier("tailscale-setup-client-secret")
                } header: {
                    Text("Paste It Here")
                } footer: {
                    Text("Tailscale shows the secret once. It stays on this device, in the keychain.")
                }
            case .apiKey:
                Section {
                    Link(destination: TerminalTailscaleModel.keysURL) {
                        Label("Open Keys in Tailscale", systemImage: "arrow.up.forward.app")
                    }
                    Text("Generate an API access token. It can do everything you can in the admin console, and expires after 90 days at most; an OAuth client can be held to reading devices and doesn't expire.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Make an API Key")
                }
                Section {
                    SecureField("API Key", text: $apiKey)
                        .textContentType(.init(rawValue: ""))
                        .accessibilityIdentifier("tailscale-setup-api-key")
                } header: {
                    Text("Paste It Here")
                } footer: {
                    Text("It stays on this device, in the keychain.")
                }
            }
            if let failure = model.setupFailure {
                Section {
                    Label(failure, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            Section {
                HStack {
                    Spacer()
                    if isChange {
                        Button("Cancel") { model.isChangingCredentials = false }
                            .buttonStyle(.bordered)
                    }
                    Button {
                        guard let entered else { return }
                        Task {
                            await model.save(entered)
                            guard model.setupFailure == nil else { return }
                            clientID = ""
                            clientSecret = ""
                            apiKey = ""
                        }
                    } label: {
                        if model.isSaving { ProgressView().controlSize(.small) } else { Text("Connect to Tailscale") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(entered == nil || model.isSaving)
                    .accessibilityIdentifier("tailscale-setup-save")
                }
            }
            .listRowBackground(Color.clear)
        }
        .formStyle(.grouped)
        // The window's glass is the surface, as under every library list.
        .scrollContentBackground(.hidden)
        .onAppear { method = isChange ? model.savedMethod : .oauthClient }
        .accessibilityIdentifier("tailscale-setup")
    }
}

#if DEBUG
extension GlassTerminalRuntime {
    /// Screenshots only (`--demo-open tailscale…`): Network ▸ Tailscale as `state` has it, with made-up machines and
    /// nothing asked of Tailscale or the keychain. `devices`: three machines, the first chosen; `list`: the three, none
    /// chosen; `setup`: nothing set up; `change`: Change Credentials over the three; `unreachable`, `rejected`: that
    /// failure with nothing listed; `stale`: three listed and the network gone since.
    public func demoTailscale(_ state: String) {
        let model = tailscaleModel
        model.isDemo = true
        let now = Date()
        let machines = [
            TailscaleDevice(id: "demo-alpha", hostname: "alpha", displayName: "alpha.example.ts.net",
                            addresses: ["100.64.0.10"], os: "macOS", lastSeen: nil, user: "ann@example.com",
                            rawTags: [], isOnline: true),
            TailscaleDevice(id: "demo-build", hostname: "build", displayName: "build.example.ts.net",
                            addresses: ["100.64.0.11"], os: "linux", lastSeen: nil, user: "ann@example.com",
                            rawTags: [], isOnline: true),
            TailscaleDevice(id: "demo-nas", hostname: "nas", displayName: "nas.example.ts.net",
                            addresses: ["100.64.0.12"], os: "linux", lastSeen: now.addingTimeInterval(-3 * 86_400),
                            user: "ann@example.com", rawTags: [], isOnline: false),
        ].compactMap { $0 }
        model.client.invalidateCredentialState()
        let notSetUp = state == "setup"
        model.presence = notSetUp ? .absent : .configured
        var chosen: String?
        switch state {
        case "unreachable": model.client.failure = .unreachable
        case "rejected": model.client.failure = .rejected
        case "stale":
            model.client.devices = machines
            model.client.failure = .unreachable
        case "setup": break
        case "change":
            model.client.devices = machines
            model.isChangingCredentials = true
        case "list": model.client.devices = machines
        default:
            model.client.devices = machines
            chosen = "demo-alpha"
        }
        model.client.hasLoaded = !notSetUp
        showLibraryPanel?(Self.tailscalePanelID)
        // Chosen once the panel is showing, as a tap would, so a phone pushes it.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            model.selection = chosen
        }
    }
}
#endif

/// Builds the saved-server draft for a Tailscale device (moved from ConnectionManagerView).
enum TerminalTailscaleImport {
    static func draft(for device: TailscaleDevice) -> ServerConfiguration? {
        guard let provenance = ServerConnectionProvenance(
            provider: .tailscale,
            externalID: device.id
        ) else { return nil }
        let importedTags = ["tailscale"] + device.tags.filter { $0 != "tailscale" }
        return ServerConfiguration(
            name: device.hostname,
            host: device.sshAddress,
            port: 22,
            username: "",
            tags: importedTags,
            provenance: provenance
        )
    }
}
