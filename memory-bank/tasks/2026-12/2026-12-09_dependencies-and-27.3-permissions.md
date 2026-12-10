# Dependencies brought current, and macOS 27.3's new privacy settings

**Date:** 2026-12-09 · **Owner:** Claude (coordinator) · **State:** DOCS (committed `901b71e1` and `18350407`, pushed and live on the site 2026-12-10; not released)

## Ask

The owner, 2026-12-09, after the tmux check fix was committed and pushed: "Let's update all dependencies and make sure
that we're current on Apple's new permissions systems with 27.3b3 (see dev release notes)."

Authorized: the local work (updates, code, tests, help, records). Committing, pushing and releasing this work need his
word again; site publishing too.

## What Apple changed in 27.3 (primary sources)

- **macOS 27.3 RC release notes, Privacy & Security** (Xcode 27.3 SDK; the change arrived in beta 2 and is unchanged
  through beta 3 and the RC): "Device Control and Data Access" (macOS 27's name for the Accessibility service) is split
  into **System & App Protection Override** and **Accessibility**; one method of granting, by choosing the requesting app
  from a list; guidance to grant only specific apps (Override) or folders (Full Disk Access); a review of what full
  access reaches; users can make an app **ask every time**; a transparency indicator (a Live Activity, with a per-app
  switch since the RC) while an app controls another. "Prepare to adjust how you onboard users and make sure apps can
  gracefully handle having access to only a limited set of folders or apps." Earlier grants stay in effect. Backup apps
  (Full Disk Access) and assistive technologies (Accessibility) can request entitlements; others go through the new flow.
  Also Apple Developer News, 2026-11-16, "Updates to Device Control and Data Access, and Full Disk Access in macOS".
- **Apple Support 149699**, "If an app asks for Full Disk Access or System & App Protection Override on your Mac":
  users are told to "check the app's setup instructions for information about which protected folders or apps it
  needs", choose only those, and set each controlled app to Ask First or At Any Time; Bypass System Protections is the
  path to full access, after a review; narrowing a full grant means removing the app and adding it again.
- **iOS, iPadOS and visionOS 27.3 RC notes and Xcode 27.3 RC notes:** no permission changes.
- **The settings themselves, read from this Mac (macOS 27.3, 26C60)** in
  `SecurityPrivacyExtension.appex/Contents/Resources/Localizable.loctable`: `ACCESSIBILITY` = "System & App
  Protection Override", destinations "Always" / "Ask First" or "Control Your Entire Mac and All Apps"; `ACCESSIBILITY_APPS`
  = "Accessibility", "Only apps with an Accessibility designation, such as screen readers and voice control tools, appear
  here"; Full Disk Access "is designed only for apps that need to copy or scan all of your data, such as backup and
  security software", with "Choose Folders" offered first; Files & Folders now takes folders the person adds by hand
  ("This protected folder contains too many other folders" for one too broad); "Only apps with a bundle identifier can be
  chosen"; "To finish turning on Full Disk Access, quit and reopen the app."
- **Others' experience:** Eclectic Light (2026-11-18): Terminal without Full Disk Access cannot reach some folders such as
  `~/Library/Safari` at all, but can be given `~/Library/Photos` by consent; "the simplest solution remains to give it Full
  Disk Access". Michael Tsai's roundup (updated to 2026-12-09): an app can no longer prompt its way into the Override
  list, it is added by hand; deep links to the old Accessibility settings stopped working in the betas.

## What it means for Glass Power Tools

The app asks for none of these for itself: no Accessibility or Override calls, no Full Disk Access, no settings deep
links (searched: `AXIsProcessTrusted`, `CGEventPost`, `x-apple.systempreferences`, "Full Disk" in Sources, App,
Platforms, site; only `Tools/Screenshots/macvm/vmtool.swift`, a VM test tool, uses Accessibility). Its own
documents come through open panels (access by intent).

But a terminal is the responsible app for every program in its tabs: a shell reading `~/Library/Mail`, or an agent
scripting another app through Accessibility, is charged to Glass Power Tools, and since D115 to its terminal host, a
small app with the app's bundle ID and signature that outlives quits (`MacTmuxHostCopy`). Apple now tells people to
read an app's setup instructions for which folders and apps to grant; the app has none.

### Verified on macOS 27.3 (26C60, SIP on), 2026-12-09

A guest made with tart 2.42 from Apple's 27.3 restore image (`<work>/perm-27.3/vm27.zsh`), Glass Power Tools 0.4.698
(notarized; its host is the same design as 0.4.699's), tmux copied from Homebrew, a local tab kept in tmux. The
programs were small probes (`probe-read`: list a folder, print OK or the error) typed into the tab.

1. **Answered: a folder prompt from a program in a tab names Glass Power Tools, and its grant reaches the program.**
   `probe-read ~/Documents` in the tab: the prompt read *"Glass Power Tools" would like to access files in your
   Documents folder.*; Allow, and the waiting probe listed it. tccd logged `AUTHREQ_PROMPTING
   service=kTCCServiceSystemPolicyDocumentsFolder subject=Sub:{com.glasspowertools}` with the terminal host copy as the
   responsible process (`Terminal Host.noindex/host-…/Glass Power Tools.app/…/Glass Power Tools Terminal Host`). The
   Desktop did the same. Files & Folders then listed Glass Power Tools, "1 protected folder", and its sheet "Access to
   Protected Folders" with a switch per folder and +/−.
2. **Answered: a folder added by hand reaches programs in a running tab at once.** `~/Library/Mail`, `Messages`,
   `Safari`, `Photos` and `Containers/com.apple.Notes` were refused ("Operation not permitted") with no prompt.
   Files & Folders ▸ Glass Power Tools ▸ + ▸ the chooser ("Choose a folder. 'Glass Power Tools' will bypass system
   protections to access this folder.") ▸ `~/Library/Mail` ▸ Continue ▸ "Allow 'Glass Power Tools' to bypass system
   protections for this folder?" ▸ Allow ▸ the admin password (coreautha). The same tab, host never restarted, then
   listed Mail; Messages, not added, stayed refused. The "too broad" refusal was not tried.
3. **Not verified: Full Disk Access turned on while the host runs.** The help follows Apple's "quit and reopen", with
   the host ended first (Settings ▸ Terminal ▸ tmux ▸ End All Local Terminals…).
4. **Not verified: System & App Protection Override** from a program in a tab. The help follows Apple's documents.

Why 3 and 4 stopped: tart's VNC frames come back garbled more often than not once System Settings has a sheet or
dialog up (the top half of the screen at twice the size, wrapped sideways; not the cursor encoding), and a click
placed from a garbled frame opened Finder's Trash instead of Full Disk Access's +. A window list from
`CGWindowListCopyWindowInfo` (owner, bounds; no Screen Recording needed) told when choosers and dialogs opened;
`screencapture` over SSH fails without Screen Recording, and the guest's own Screen Sharing sent black frames.

### What changed for it

- **New help page** `site/help/terminal-privacy.md`, "Let terminals reach protected folders and apps" (registered in
  `site/help/registry.json` after the AppleScript page; linked from the tmux page's background section): what macOS
  asks about, giving one folder of another app's data on 27.3 instead of Full Disk Access, Full Disk Access with the
  host ended first, System & App Protection Override with Ask First, basic terminals. `Tools/Site/build_site.py`
  builds it (44 help pages, links and anchors resolve). Built for the site at his word on 2026-12-10 (see State).
- **Fact-checked twice by a second model** (Antigravity, Agent Room task 78df346b): against Apple Support 149699, the
  27.3 release notes, Developer News 2026-11-16 and 27.3's own System Settings strings
  (`/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex/…/Localizable.loctable`, read on this
  Mac). Fixed from it, each finding checked against those strings first: "only apps with a bundle identifier" is the
  rule for choosing apps to control in Override, not for every list (sentence removed); a tmux started outside the
  app keeps its starter's permissions; Full Disk Access needs **+**, then Bypass System Protections or Choose Folders,
  confirm, Turn On Full Disk Access, Modify Settings, then Quit Now (Quit & Reopen before 27.3), and ending the tmux
  terminals goes first; narrowing it is − then + with Choose Folders; Override has steps (Choose App… or Recently
  Requested, Choose Apps or Override System Protections, Ask First or Always, Done) and no longer says macOS doesn't
  ask (Apple's article: apps ask); its earlier names are Accessibility (26) and Device Control and Data Access (27.0
  to 27.2; Microsoft's Endpoint DLP notes and a Jamf thread, as Apple's 27.0/27.2 notes don't name it). Apple's
  article says Choose Folder and At Any Time where 27.3's screens say Choose Folders and Always; the page follows the
  screens. **Still untested on 27.3**: Full Disk Access and Override from a tab (items 3, 4), hand-adding Messages,
  Safari or Notes, adding an unlisted app with + in Files & Folders, revoking, the too-broad refusal, Downloads,
  iCloud Drive, volumes, Don't Allow, and basic terminals outside tmux.
- No code change was needed: the app asks for none of these itself, and attribution already works.

## Dependencies

The inventory (a read-only agent; `<work>/deps-2026-12-09/`) compared every remote pin, vendored package and grammar
with upstream, with advisories. Applied:

- **Remote pins** (Package.resolved and Xcode's copy, synced by `Tools/Packages/sync-xcode-pins.py`): postgres-nio
  1.33.1→1.33.3, Sparkle 2.10.0→**2.10.1** (exact in Package.swift), swift-asn1 1.7.3→1.7.6, swift-async-algorithms
  1.1.6→1.1.7, swift-collections 1.7.1→1.7.7, swift-log 1.16.1→1.18.0, swift-metrics 2.11.0→2.13.1, swift-nio
  2.104.0→2.106.0, swift-nio-ssl 2.37.5→2.38.1, swift-service-lifecycle 2.12.0→2.13.0, swift-system 1.8.1→1.9.0.
- **SwiftTreeSitter 0.25.0 tag → 0.10.0, exact** (`f97df585`). The repository's `0.25.0` tag (tree-sitter's version,
  2025) sorts above its real releases, so `from: "0.9.0"` never reached 0.10.0 (2026-03-18; 14 commits ahead, none
  behind). API checked against GlassEditorCore: `parse(_:)`, `parse(tree:string:)`, `Query`, `Language`, `MutableTree`
  unchanged; `Node.text` is new; LanguageLayer and LanguageConfiguration changes are unused here. The runtime stays
  tree-sitter 0.25.10 (both versions allow only 0.25.x).
- **SwiftTerm S7**: 1.21.0's fixes for four advisories (GHSA-45h2-xwcc-qjvw, GHSA-5f3c-w4m7-9mfw, GHSA-ggcc-64xw-85x4,
  GHSA-4fp8-c22g-v2h2), three upstream commits applied over our 1.20.0 (`Packages/SwiftTerm/PATCHES.md`).
- **SwiftTerm S8** (ours, found through a failing test): a shell started without tmux (`forkpty`, `execve`) kept every
  descriptor the app had open without close-on-exec, its connections and earlier basic tabs' primary pty sides among
  them, and the app's signal state. The child now resets signals (upstream main's code), closes everything above
  standard error and unblocks signals before `execve`. **Reviewed twice by a second model** (Codex, Agent Room task
  5a3d61d0), which changed it: the first version closed every number up to `getdtablesize()`, the soft limit, which
  misses a descriptor opened before the limit was lowered and cost 34 ms per shell at a 245,760 limit. Now, on macOS,
  the child lists its descriptors with `proc_pidinfo(PROC_PIDLISTFDS)` (tmux's and OpenSSH's closefrom do the same)
  into room allocated before fork, lists again while the list is full, and falls back to the larger of the soft limit
  and `kern.maxfilesperproc` only if listing fails (0.3 ms). Signals are blocked across the fork so no app handler runs
  in the child before the reset. The child's calls were read from the arm64 output at -O and -Onone (both reviewers'
  check and ours: sigaction, getpid, proc_pidinfo, close, chdir, sigprocmask, execve, _exit). Apple's forkpty can call
  syslog if login_tty fails; left, recorded (replacing it needs a C target). `PtyChildDescriptorTests` (6), each with
  a monotonic deadline and exit status checked; six mutations each fail their test (`<work>/deps-2026-12-09/scripts/
  s8-mutations.py`). SwiftTerm's whole suite after the last revision: 91 XCTest and 783 Swift Testing pass. Codex's
  third round: "Approved" (Agent Room evidence e2551042).
- Acknowledgements and `Documentation/ThirdPartyLicenses/*/REVISION` regenerated (165 components).
- **Grammars** (an agent; its baseline, bare clones, leak harness and logs are in `<work>/deps-2026-12-09/grammar-*`).
  Checked by a second model against the upstream repositories file by file (Antigravity, Agent Room evidence
  cf2ed96f): versions, byte-for-byte claims, the local diffs, the credited fixes and the notices all confirmed.
  - **Markdown and Markdown inline** `a0a00f8` → **v0.5.4** (`41ff24a`), unmodified: upstream fixed H-1 in `2990e5a`
    (stops opening blocks at 254, clamps `serialize()`), so our patch is retired. Taking `2990e5a` out again makes
    `ScannerOverflowPenTests` abort on the runtime's `length <= 1024` assertion.
  - **SQL** gh-pages `851e9cb` → **`2d08852`**, the build of v0.3.13. Upstream fixed two of M-5's three defects in
    v0.3.12 (PR #361, merged 2026-09-19): `serialize()` consuming `start_tag`, `deserialize()` overwriting it unchecked.
    The third, the `DOLLAR_QUOTED_STRING` leak, is still upstream; our one `free` is re-applied (`leaks --atExit` on a
    harness: 150 blocks upstream, none ours). `SQLDollarQuoteStateTests` cannot see PR #361's defects (the runtime
    deserializes before every scan, which repairs them); its header says so. Upstream's new `highlights.scm` taken.
  - **PHP** v0.24.2 → **v0.25.2** (`c1e1349`), upstream's files unmodified (the public header is ours): heredoc fixes
    `8b7d062`, `dfa413f`, `3027631`. The recorded reason for vendoring it was wrong: its manifest compiles the scanner.
    The scanner and its `tree_sitter/` headers must move together (old scanner, new `array.h`: SIGSEGV).
    `PHPHeredocTests` is a smoke test and says so.
  - **Swift** stays at `00bbb0a` (moving needs a tree-sitter CLI that writes ABI 15; none installed); `scanner.c`
    carries upstream's `0c5444e` (overread at a file ending in a directive; ASan shows it without the fix),
    `40735af` (hash count sign extension; the 128-hash test fails without it) and `35245fb` as finished upstream
    (allocation failure aborts). `SwiftScannerFixTests`.
  - **JSON** `001c28d` → **`254c42a`** (master): plus-signed exponents (`1e+5`, RFC 8259). New test
    `GrammarVendorTests.jsonPlusSignedExponent`, which fails on the old pin. Go's two newer commits are CI only; Bash,
    C, HTML and TOML are at their default branches' heads. `Tests/LiveDesktop/Package.resolved` (it builds the app package
    by path) now holds the main package's pins; SwiftPM resolved it unchanged.
- **Codex reviewed the scanner backports, the SQL `free` and the new tests** (his suggestion of other models): the
  backports are faithful and complete, the `free` releases only the temporary tag. Two test gaps fixed: the Swift
  directive test now requires real highlights and incremental reparses, and the PHP incremental test checks roles,
  not only that incremental and full agree. Proven by forcing plain-text highlighting (`IncrementalParser`'s guard):
  the old checks still passed (incremental and full agreed at every step), the new ones failed (48 issues). Wording
  taken: the sign extension is the three lower bytes', the allocation check is untested rather than untestable, and
  nio-ssh 0.3.7 was the newest in Citadel's `0.3.4 ..< 0.4.0` (the fork's 0.4.0 is from 2025).
- **Records corrected:** swift-nio-ssh's baseline is commit `d88989f` (`6acaa1ae`, recorded before, is the 0.3.7 tag
  object). The fork's 0.3.8 adds only the ECDSA fix we already carry as N8 (CVE-2026-43798). Citadel's `ae8562f` is
  the 0.12.1 tag itself, still upstream's newest.

**The failing test.** The full suite at stage 1 ran 4,049 tests (the count before the updates) with one failure:
`MacTmuxServiceTests` "a socket takes a connection while something listens…; not once it's closed" saw a closed
listener still take a connection. A probe showed why: a child started with `forkpty` + `execve` (as SwiftTerm starts
a basic terminal, which other tests do in parallel) holds an inherited listener open for its whole life, while one
started with `Process` does not. Fixed in the test (the listener is close-on-exec) and at the root (S8); the server
check's own socket is close-on-exec too (`MacTmuxService.acceptsConnection`; not atomic, macOS has no SOCK_CLOEXEC).
From Codex's review: the test's listener closes on any setup failure; the refusal after `close` is asked up to five
times over a second, not polled, because a never-accepting listener's queue (16) fills and then refuses too; a new
control test holds a copy of the listener and requires no refusal (it fails when `refuses()` asks 100 times 10 ms
apart).

**Full suite after the review fixes** (before the JSON pin): `swift test` exit 0, 19 runs, 4,055 tests.

**Not taken, for separate plans:** swift-crypto 5 (capped below 5 by vendored Citadel, vendored nio-ssh and the
mysql-nio fork; the fork rebase is an external push and needs his word); vendored swift-nio-ssh's hardening backports
(Apple #244, #245, #247, #265, #268); RDPKit 0.3.1 fork vs 0.10.0; SwiftTerm 2.0 (API break); the tree-sitter 0.26+
runtime (SwiftTreeSitter allows only 0.25.x; UTF-16 over-read #5456 is unfixed in 0.25.10); Sparkle 2.11 betas
(their two advisories don't apply: not sandboxed, zip updates; adopt `SURequireSignedFeed` later).

**Toolchain note:** `swift test` failed to find `metal` again on Xcode 27.3 even unsandboxed with a fresh scratch path;
naming the toolchain fixed it: `TOOLCHAINS="com.apple.dt.toolchain.Metal.32023.925.10 com.apple.dt.toolchain.XcodeDefault"`
(the identifier is `xcodebuild -showComponent MetalToolchain`'s).

## State

APPROVAL, everything local done (2026-12-09). **Full suite with every change in:** `swift test` exit 0, 19 runs, 4,056
tests, none failed (`<work>/deps-2026-12-09/full-final.log`). **Release builds 0.4.700** for macOS, iOS and visionOS
succeeded (`<work>/build-700.sh`; versions read back from each Info.plist); no new warnings against 0.4.699. The
uncommitted diff scanned clean for private details and by git-secrets. Not run: `GlassEditorUIKitTests` (iOS
simulator); the 27.3 checks listed above as untested. **Installed on his Mac** 2026-12-09 19:19 (`<work>/
install-mac-700.zsh`): read back 0.4.700 (700), the installed executable the built one, no crash reports; the app
reattached to the tmux sessions, and the sessions in them, this one and the Codex and Antigravity tabs among them,
kept running. (Held back at first on the belief that the install would end this session; he pointed out the tabs are
tmux.) **The Duo and the headset** got 0.4.700 at 19:21 (`<work>/install-700-devices.zsh`), each read back 0.4.700
(700) from the device.

**2026-12-10, at his word** ("yes commit and push, publish the site"): the device lines on the five product pages now
say the Mac, the iPhone Duo and the Vision Pro had 0.4.700 on 2026-12-09, "a build after the Mac's release" (they said
0.4.698, and 0.4.695 for the Vision Pro). The site built (9 pages, 44 help pages; the new page is in the help index,
search, sitemap and `llms.txt`, and its links to the tmux and AppleScript pages' anchors resolve). Committed and pushed
to main (`901b71e1`, the work; `18350407`, the device lines). The site was built at `18350407` and staged, 115 of 115
files matching the build (`<work>/site-2026-12-10/`), and he provisioned it.

**Live, checked twice** (2026-12-10, his "verify"): `check-live-site.py` found 115 of 115 live files matching the
build, and the server's folder holds exactly those 115 files, with no leftovers. An independent agent exported GitHub's
main (`18350407`) and built it in a clean copy. All 116 of its requests (`/` and `/index.html` both included) matched
by SHA-256, each HTTP 200. It confirmed:
- The new page serves under its heading. It is linked from the help index and the tmux page, and listed in the
  sitemap, `llms.txt` and search. Its two cross-page anchors exist.
- The five pages carry the new device line, and "0.4.695" appears nowhere.
- The feed's newest item is 0.4.698. Its zip and the page's disk image answer 200 with the release's lengths.
- `www` gives a 301 to the apex.

Not released: a release needs his word.
