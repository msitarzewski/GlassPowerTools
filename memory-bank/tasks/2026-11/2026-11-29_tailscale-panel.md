# Tailscale in the library (2026-11-29)

**Ask.** His picture of the Tailscale window with nothing set up ("No Tailscale creden…", Retry, "Select a Tailscale
Device"): "This whole system needs attention." Asked whether Tailscale offers a sign-in for apps; answered no (below);
he chose step 1: "Just step 1 is fine". B-F14 (Tailscale as a library panel, his pass-2 list of 2026-09-13).

**Owner:** this session. **Authorization:** the local change, build and install; nothing committed or pushed.

## What Tailscale offers apps (checked 2026-11-29, Tailscale's docs)
- No public "Sign in with Tailscale". OAuth apps are single-tailnet ("This flow does not support users from other
  tailnets"), made through the API by an admin, documented only for `auth_keys:create:once`
  (https://tailscale.com/docs/features/oauth-apps, …/device-provisioning).
- OAuth clients (client credentials) are made per tailnet on the admin console's Trust credentials page
  (https://console.tailscale.com/admin/settings/trust-credentials): Credential ▸ OAuth ▸ operations, Read or Write ▸
  Generate credential; `devices:core:read` lists devices; trust credentials don't expire; their tokens last 1 hour
  (https://tailscale.com/docs/features/oauth-clients, https://tailscale.com/docs/reference/trust-credentials).
- API access tokens: Keys page (https://console.tailscale.com/admin/settings/keys), 1 to 90 days
  (https://tailscale.com/docs/reference/tailscale-api).
- Device list fields by default include `connectedToControl` ("recently maintained a TCP connection to the Tailscale
  control server") and `lastSeen` (omitted when connected), not `tags` (Tailscale's OpenAPI document,
  `https://api.tailscale.com/api/v2?outputOpenapi=true`).
- Embedding Tailscale (libtailscale's TailscaleKit) is the only sign-in for an outside app: step 2, not chosen.

## What was there
- `TerminalTailscaleView`: glas.sh's network mode in a window of its own (`Window("Tailscale")` on Mac and Vision Pro,
  a sheet on iPhone), reachable only with credentials, but restored by macOS without them. A narrow column cut its
  error off; Retry could not help with nothing set up; the detail asked to choose a device with none listed.
- `TailscaleClient.loadDevices`: any failure that wasn't the client's own error (no network, a timeout) said "No API
  key found. Add one in Settings". Every device's dot was green whatever its state.
- Settings ▸ Tailscale: tailnet, API key or OAuth client, Save & Test.

## Plan
- A library panel, Network ▸ Tailscale (glas.sh's names), on every platform, over one `TerminalTailscaleModel` on the
  runtime (Workgroups' pattern): results (devices, or what stands in their place) and detail (a device, or setup).
- Not set up: the setup page, in the detail (pushed on the iPhone): what it's for, the Trust credentials link, read
  access to devices only, the client ID and secret; an API key as the alternative, saying it expires.
- Each failure in plain words with the action that fixes it (Change Credentials, Try Again); the raw error to the log.
- Online from `connectedToControl`; else when last seen.
- The window, the iPhone sheet and the toolbar button go; Library ▸ Tailscale and the palette open the panel. Settings
  ▸ Tailscale keeps the tailnet and says where Tailscale is set up, as SSH Keys does.

## Built (uncommitted)
- `TerminalTailscaleView.swift` rewritten: `TerminalTailscaleModel` (on the runtime as `tailscaleModel`; `screen`:
  checking, set up, loading, failed, empty, devices with a stale failure over them; `isSettingUp`; the selection is
  a machine's id only, so setting up is never a push), the two presentations, the setup page
  (`TerminalTailscaleSetupPage`: OAuth client first, API key second, the admin console's pages linked), the
  quick-connect sign-in, a DEBUG `demoTailscale(_:)` (`--demo-open tailscale`, `-list`, `-setup`, `-change`,
  `-unreachable`, `-rejected`, `-stale`).
- **Where the setup page goes** (`setupBeside`), found in pictures: in the detail column it cut its labels off on the
  Mac, whose library keeps that column narrow (the earlier Workgroups capture is the same); in the list column it was
  cramped on the Vision Pro, whose list column is the narrow one. So: the list's column on the Mac and in a phone's
  stack (no push), the detail's on an iPad and the Vision Pro, with the list (or "isn't set up") beside it.
- `TailscaleClient`: `failure: TailscaleFailure?` and `hasLoaded` for `errorMessage`; `TailscaleFailure` (not set
  up, unreadable, rejected, unreachable, unexpected; title, detail, `needsSetUp`); a keychain that refuses is
  `credentialsUnreadable`, not "not set up"; `inventory(from:)` decodes and sorts by name; `isOnline` from
  `connectedToControl`; `testConnection` gone with Settings' Save & Test.
- Panel registered after Workgroups (`libraryPanels`); `showTailscale(openWindow:)` beside `showWorkgroups`; the
  Library menu's "Tailscale" and the palette's always there; the toolbar button, the `Window("Tailscale")` scene
  and the iPhone sheet gone; `TerminalLibraryCommands` moved onto the Mac workspace and visionOS terminal scenes.
- Settings ▸ Tailscale: status, the tailnet, and where setting up went.
- Tests: `TailscalePanelTests` (7) and the palette's; seven mutations each fail one (a dropped network as not set
  up, a failure replacing the list, online ignored, the panel unregistered, the palette entry gated, setting up again
  not shown, twice). 1,484 terminal, 448 shell and 67 library-UI tests pass; two source-reading scene tests
  re-anchored (`.commands {` now spans lines).

## QA
- Pictures (made-up machines, `--demo-open tailscale…`): the macOS screenshot VM (setup, change, list with a machine,
  rejected, Settings ▸ Connections ▸ Tailscale), the iPhone 17 Pro, iPad Pro 13-inch and Vision Pro simulators
  (setup, change, list, machine, unreachable, stale). In `<work>/agent-tabs/ts-shots*`.
- VM, the real app: the sidebar's Tailscale row opened the setup page; Library ▸ Tailscale opened it (the menu now
  rides the workspace scene; Window ▸ Workgroups and Show All Windows still there); made-up credentials typed and
  Connect pressed: the VM's ad-hoc build couldn't write the keychain (`unableToSave`: no entitlements there), and the
  page said so in its own words. Saving and listing against a real tailnet is not tested: it needs a signed build and
  a tailnet's OAuth client, which only the owner has.
- VM stopped and reset; simulators shut down.
- The owner's Mac, 0.4.663 (signed), his own tailnet, his picture and the app's log: the OAuth client saved before
  was refused (token exchange 401, twice, then 401 after a refresh); a new OAuth client went in through the panel
  (Settings no longer saves one); the token exchange succeeded, the device list answered 200 and the panel listed his
  machines, online dots from `connectedToControl`, "Last seen …" on the rest, phones and tablets left out. The real
  save, read and list are proven on the Mac; not yet watched on the iPhone or Vision Pro (the credential syncs
  through iCloud Keychain).

## State
DOCS. 0.4.663 installed on Mac, iPhone and Vision Pro (all three BUILD SUCCEEDED, installs exit 0, the Mac app
restarted on it, no crash reports). Proven against his tailnet on the Mac. Not committed.
