import Foundation
import Testing
import GlassLayers
import GlassConnectionUI
import GlasSecretStore
@testable import GlassTerminal

/// Network ▸ Tailscale (2026-11-29, the owner on its old window with nothing set up: "This whole system needs
/// attention"): a panel that sets up as well as lists, and says each failure as what to do about it.
@MainActor
@Suite("Tailscale in the library")
struct TailscalePanelTests {
    private func device(_ name: String, online: Bool = true) throws -> TailscaleDevice {
        try #require(TailscaleDevice(id: "id-\(name)", hostname: name, displayName: "\(name).example.ts.net",
                                     addresses: ["100.64.0.9"], os: "linux", lastSeen: nil, user: "ann@example.com",
                                     rawTags: [], isOnline: online))
    }

    private func model(_ presence: TailscaleCredentialPresence?) -> TerminalTailscaleModel {
        let model = TerminalTailscaleModel(readPresence: { .configured })
        model.presence = presence
        return model
    }

    @Test("each failure is said as what to do; a dropped network is not \"no API key\"")
    func failures() {
        #expect(TailscaleFailure(URLError(.notConnectedToInternet)) == .unreachable)
        #expect(TailscaleFailure(URLError(.timedOut)) == .unreachable)
        #expect(TailscaleFailure(URLError(.cancelled)) == nil)
        #expect(TailscaleFailure(CancellationError()) == nil)
        #expect(TailscaleFailure(TailscaleError.notAuthenticated) == .notSetUp)
        #expect(TailscaleFailure(TailscaleError.credentialsUnreadable) == .unreadable)
        #expect(TailscaleFailure(TailscaleError.authenticationFailed) == .rejected)
        #expect(TailscaleFailure(TailscaleError.fetchFailed(statusCode: 403)) == .rejected)
        #expect(TailscaleFailure(TailscaleError.fetchFailed(statusCode: 500)) == .unexpected)
        #expect(TailscaleFailure(TailscaleError.invalidResponse) == .unexpected)
        // Set up again, or asked again: never both, never neither.
        let all: [TailscaleFailure] = [.notSetUp, .unreadable, .rejected, .unreachable, .unexpected]
        let settingUp = all.filter(\.needsSetUp)
        #expect(settingUp == [.notSetUp, .rejected])
        for failure in [TailscaleFailure.notSetUp, .unreadable, .rejected, .unreachable, .unexpected] {
            #expect(!failure.detail.contains("HTTP") && !failure.detail.contains("Settings"),
                    "plain words, and the fix is in the panel")
        }
    }

    @Test("none saved is not set up; one the keychain won't give up is said as such")
    func credentialReads() {
        #expect(TailscaleClient.credentialReadError(SecretStoreError.notFound) == .notAuthenticated)
        #expect(TailscaleClient.credentialReadError(SecretStoreError.queryFailed(status: -25308)) == .credentialsUnreadable)
    }

    @Test("what the list's column shows, from what is saved and what the last load said")
    func screens() throws {
        #expect(model(nil).screen == .checking)
        #expect(model(.absent).screen == .setUp)
        #expect(model(.unavailable).screen == .failed(.unreadable))

        let set = model(.configured)
        #expect(set.screen == .loading, "set up and not yet listed")
        set.client.hasLoaded = true
        #expect(set.screen == .empty)
        set.client.devices = [try device("alpha")]
        #expect(set.screen == .devices(stale: nil))
        #expect(set.deviceCount == 1)

        set.client.failure = .unreachable
        #expect(set.screen == .devices(stale: .unreachable), "the last list stays, said to be the last")
        set.client.failure = .rejected
        #expect(set.screen == .failed(.rejected), "nothing listed under credentials Tailscale refused")
        #expect(set.deviceCount == nil)
        set.client.failure = .notSetUp
        #expect(set.screen == .setUp, "deleted elsewhere: set up again")

        set.client.devices = []
        set.client.failure = .unreachable
        #expect(set.screen == .failed(.unreachable))
    }

    @Test("setting up again shows the setup page and keeps the list beside it; never a selection a phone would push")
    func setupPage() throws {
        let set = model(.configured)
        set.client.devices = [try device("alpha")]
        set.client.hasLoaded = true
        set.selection = "id-alpha"
        #expect(set.selectedDevice?.hostname == "alpha")
        #expect(!set.isSettingUp)
        set.isChangingCredentials = true
        #expect(set.isSettingUp, "Change Credentials, over a list that worked")
        #expect(set.screen == .devices(stale: nil), "the list stays, for where the page is beside it")
        #expect(set.selectedDevice?.hostname == "alpha", "and the machine chosen")
        set.isChangingCredentials = false
        #expect(!set.isSettingUp, "cancelled: the list again")

        set.client.failure = .rejected
        #expect(set.screen == .failed(.rejected) && !set.isSettingUp)
        set.isChangingCredentials = true
        #expect(set.isSettingUp, "Set Up Again")
        #expect(model(.absent).isSettingUp, "nothing set up: the page at once")
    }

    @Test("what was typed, trimmed; nothing until all of it is there")
    func entered() {
        #expect(TailscaleSetupCredential.entered(method: .oauthClient, clientID: " k1 ", clientSecret: "s\n",
                                                 apiKey: "") == .oauthClient(id: "k1", secret: "s"))
        #expect(TailscaleSetupCredential.entered(method: .oauthClient, clientID: "k1", clientSecret: "  ", apiKey: "x") == nil)
        #expect(TailscaleSetupCredential.entered(method: .apiKey, clientID: "k1", clientSecret: "s", apiKey: " t ") == .apiKey("t"))
        #expect(TailscaleSetupCredential.entered(method: .apiKey, clientID: "", clientSecret: "", apiKey: "") == nil)
    }

    @Test("the device list: online from connectedToControl, else when last seen; by name; phones left out")
    func inventory() throws {
        let body = """
        {"devices": [
          {"id": "2", "name": "nas.example.ts.net", "hostname": "nas", "addresses": ["100.64.0.12"], "os": "linux",
           "user": "ann@example.com", "connectedToControl": false, "lastSeen": "2026-11-26T08:00:00Z"},
          {"id": "1", "name": "alpha.example.ts.net", "hostname": "alpha", "addresses": ["100.64.0.10", "fd7a:115c:a1e0::1"],
           "os": "macOS", "user": "ann@example.com", "connectedToControl": true},
          {"id": "3", "name": "phone.example.ts.net", "hostname": "phone", "addresses": ["100.64.0.13"], "os": "iOS",
           "user": "ann@example.com", "connectedToControl": true}
        ]}
        """
        let (devices, total) = try TailscaleClient.inventory(from: Data(body.utf8))
        #expect(total == 3)
        #expect(devices.map(\.hostname) == ["alpha", "nas"])
        #expect(devices.map(\.isOnline) == [true, false])
        #expect(devices[1].lastSeen == ISO8601DateFormatter().date(from: "2026-11-26T08:00:00Z"))
        #expect(TerminalTailscaleView.subtitle(devices[0]) == "100.64.0.10 · macOS")
        #expect(TerminalTailscaleView.subtitle(devices[1]).hasPrefix("100.64.0.12 · linux · Last seen "))
    }

    @Test("the panel is in the library set up or not: not set up, it is where setting up is")
    func panel() throws {
        let runtime = GlassTerminalRuntime(layers: GlassLayerStore.forTest())
        let panels = GlassTerminalCapability(runtime: runtime).libraryPanels()
        let tailscale = try #require(panels.first { $0.id == GlassTerminalRuntime.tailscalePanelID })
        #expect(tailscale.sectionTitle == "Network" && tailscale.title == "Tailscale")
        #expect(tailscale.selectedItem == nil)
        runtime.tailscaleModel.isChangingCredentials = true
        #expect(tailscale.selectedItem == nil, "setting up is no push on a phone: it is the list's own page")
        runtime.tailscaleModel.selection = "id-alpha"
        #expect(tailscale.selectedItem == AnyHashable("id-alpha"), "a phone pushes the machine chosen")
        tailscale.clearSelection()
        #expect(runtime.tailscaleModel.selection == nil)
    }
}
