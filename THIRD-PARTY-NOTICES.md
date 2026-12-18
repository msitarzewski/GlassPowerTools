# Third-party notices

Glass Power Tools is licensed under the GNU GPL, version 3 (see `LICENSE`). The components below
keep their own licences; this application's licence does not relicense them.

**Where the licence texts are.** Every component's full licence and NOTICE text is in
`Documentation/ThirdPartyLicenses/` (or beside the vendored code, under `Packages/`), and the app
shows all of them at **Settings ▸ About ▸ Acknowledgements**. Both are generated from one list,
`Tools/Licenses/components.json`, by `Tools/Licenses/generate-acknowledgements.py`;
`AcknowledgementsTests` fails when a resolved package, a vendored package or the bundled Mermaid is
not covered.

## Vendored in this repository

Code carried in-tree, each with its licence file intact.

| Component | Source and baseline | Licence and local changes |
|---|---|---|
| **Citadel** | `orlandos-nl/Citadel` @ `ae8562f895de06ccb86fdb1cbb65fd99c8976e12` (0.12.1: the tag's own commit) | MIT, © 2022 Orlandos. `Packages/Citadel/LICENSE`. Local changes in `Packages/Citadel/PATCHES.md`. Its `CCitadelBcrypt` target is OpenBSD code: `blf.c` (Niels Provos, BSD-4-Clause — *"This product includes software developed by Niels Provos."*), `bcrypt.c` (ISC) and `bcrypt-kdf.c` (derived from `bcrypt_pbkdf.c`, © 2013 Ted Unangst, ISC; its notice, missing from Citadel's copy, is restored). |
| **swift-nio-ssh** | Citadel's fork of `apple/swift-nio-ssh`: `Wellz26/swift-nio-ssh` 0.3.7, commit `d88989f3d3bb1dfb2a38ce4af598afbf7fc3095c` (`6acaa1ae…` is the tag object, not the commit) | Apache-2.0. `Packages/swift-nio-ssh/LICENSE.txt`; neither Apple's repository nor the fork ships a NOTICE file. Local changes in `Packages/swift-nio-ssh/PATCHES.md`, and each modified file says so. |
| **RDPKit** | `steelbrain/RDPKit` 0.3.1, `2032fdbc9a300e6b78065abbaf8ed1acca14f938` | MIT, © 2026 Steelbrain. `Packages/RDPKit/LICENSE`. Local changes in `Packages/RDPKit/GLASSDT-PATCHES.md`; what it implements, and its limits, in `Packages/RDPKit/CAPABILITY-LEDGER.md`. Upstream's `Examples/` were not carried (its README still describes them). |
| **SwiftTerm** | `migueldeicaza/SwiftTerm` 1.20.0, `5d14406844143538cd8f8851d2d8a67c1fe443e5`, with 1.21.0's security fixes (`039a33f`, `bc7dc13`, `222bb3b`) | MIT, © 2019–2026 Miguel de Icaza, with the xterm.js authors' notices. `Packages/SwiftTerm/LICENSE`. Local changes in `Packages/SwiftTerm/PATCHES.md` (D101). |
| **Mermaid** (`mermaid.min.js`) | npm `mermaid`, kept at the registry's latest by `Tools/Mermaid/update-mermaid.sh`, which the scheme runs before every build and which checks the tarball against the registry's sha512 (D35). The version is in `Sources/GlassEditor/Resources/Mermaid/VERSION` | MIT, © 2014–2026 Knut Sveidqvist; `LICENSE` and `THIRD_PARTY_NOTICES` beside it come from the same tarball. The file is compiled from Mermaid's own packages and carries code from other projects; both are listed in `Documentation/ThirdPartyLicenses/mermaid/bundled-packages.json` and in the app. From 13.0.0 Mermaid's 37 packages declare no dependencies and the release's `THIRD_PARTY_NOTICES` names what it carries instead: re-implementations of d3-sankey, d3-array, d3-shape and fmin (BSD-3-Clause), d3-hierarchy and d3-format (ISC), venn.js and ZenUML Core (MIT). 13.0.0 also dropped DOMPurify: its labels are SVG text only. Up to 12.4.1 it was about 115 npm packages, among them **EPL-2.0** (elkjs) and DOMPurify (*MPL-2.0 or Apache-2.0*, taken as Apache-2.0). The updater refuses a new Mermaid that brings a licence of a kind not yet reviewed, in its packages or its notices. Loaded only into the editor's Markdown preview, with no network access (D35). |
| **Tree-sitter grammars** | ten of the sixteen; see the next section | MIT. |

## Tree-sitter grammars

Every grammar is fixed to an exact upstream commit, so none can move under us. Six are package
dependencies. Ten are vendored in `Packages/`, each for the reason given. All are MIT, with each
`LICENSE` retained. Checked file by file against upstream on 2026-09-26, and Markdown, SQL, PHP and
Swift again on 2026-12-09, when the first three moved to newer releases: apart from the changes
named here, every vendored file is upstream's, byte for byte.

| Grammar | Upstream @ commit | How | Why, and any change |
|---|---|---|---|
| JSON | `tree-sitter/tree-sitter-json` @ `254c42a6476413b776221e03982ac8ae159eeb72` | dependency | Upstream's `master` (2026-08-17), two commits past `001c28d`: numbers may have plus-signed exponents (`1e+5`), as RFC 8259 allows. |
| Bash | `tree-sitter/tree-sitter-bash` @ `a06c2e4415e9bc0346c6b86d401879ffb44058f7` | dependency | |
| TOML | `tree-sitter-grammars/tree-sitter-toml` @ `64b56832c2cffe41758f28e05c756a3a98d16f41` | dependency | |
| HTML | `tree-sitter/tree-sitter-html` @ `73a3947324f6efddf9e17c0ea58d454843590cc0` | dependency | |
| Go | `tree-sitter/tree-sitter-go` @ `1547678a9da59885853f5f5cc8a99cc203fa2e2c` (v0.25.0) | dependency | |
| C | `tree-sitter/tree-sitter-c` @ `b780e47fc780ddc8da13afa35a3f4ed5c157823d` (v0.24.2) | dependency | |
| YAML | `tree-sitter-grammars/tree-sitter-yaml` @ `a1c4812a73ec5e089de8e441fdea3a921e8d5079` | vendored, **patched** | Upstream's manifest decides whether to compile `scanner.c` with a *relative* `FileManager.fileExists(atPath:)`, false when the package is a dependency, so the scanner is silently dropped and its symbols go undefined at link. `scanner.c` also carries a bounds fix: `serialize()` checked for room for one 2-byte write where the loop makes two, so a deeply nested document wrote two bytes past the 1024-byte buffer. |
| Markdown | `tree-sitter-grammars/tree-sitter-markdown` @ `41ff24a6c775492c543b09228aeb98d1cd2b3a0f` (v0.5.4) | vendored | Vendored to carry a bounds fix: the block `serialize()` copied every open block into a fixed 1024-byte buffer with no bound, so above 254 open blocks it overran — an assert in debug, heap corruption in release — reachable by opening a deeply nested Markdown file. Upstream fixed it in v0.5.4 (`2990e5a`, 2026-10-21), which also stops opening blocks at that depth, so the local patch is retired and every file is v0.5.4's. Upstream's own manifest compiles both scanners, so this could now be a pinned dependency. |
| Markdown (inline) | same repository and commit | vendored | Unmodified; kept beside the block grammar. |
| SQL | `DerekStride/tree-sitter-sql` @ `2d088525f3f986108d969dab526a0d7129281e24` (v0.3.13: upstream commits its generated parser only to its `gh-pages` branch, one build per commit, and this is the build of the release commit `4cd7224`) | vendored, **patched** | The scanner had three defects. Upstream fixed two in v0.3.12 (PR #361, merged 2026-09-19): `serialize()` freed and nilled `start_tag`, consuming the state it was asked to snapshot, and `deserialize()` overwrote the pointer without freeing it or checking the allocation. The third is still in v0.3.13 and is fixed in `scanner.c`: the `DOLLAR_QUOTED_STRING` branch returns without freeing the tag it has just read when it matches the open one — one block per parse (1,280 bytes as `leaks` counted it) of a function body that reads, say, `SELECT $tag$`. |
| Python | `tree-sitter/tree-sitter-python` @ `293fdc02038ee2bf0e2e206711b69c90ac0d413f` (v0.25.0) | vendored | Upstream's manifest compiles `parser.c` and not `scanner.c`; the scanner is the indentation stack, so the grammar does not link without it. |
| JavaScript | `tree-sitter/tree-sitter-javascript` @ `44c892e0be055ac465d5eeddae6d3e194424e7de` (v0.25.0) | vendored | Same manifest defect; its scanner does automatic semicolon insertion and template literals. |
| Rust | `tree-sitter/tree-sitter-rust` @ `1d600ad6fd8f99ef3e6049a1152f0cebba26f11b` | vendored | Same manifest defect; its scanner does raw strings and nested block comments. |
| PHP | `tree-sitter/tree-sitter-php` @ `c1e13490bd656b8869cd47e6f74997ed46750a08` (v0.25.2) | vendored | Vendored on 2026-09-16 with Python, JavaScript and Rust, for their manifest defect — but PHP's manifest compiles `php/src/scanner.c` (checked 2026-12-09 at v0.24.2 and v0.25.2), so that reason does not hold for it, and it could be a pinned dependency. Its scanner handles heredocs and the `<?php` boundary; v0.25.2 brings upstream's heredoc fixes (`8b7d062`, undefined behaviour deleting a heredoc; `dfa413f`, stale heredocs left after `deserialize()`; `3027631`, the closing marker). Keeps upstream's `php/src` + `common/` layout, because `scanner.c` includes `../../common/scanner.h`. The public header `include/TreeSitterPHP/TreeSitterPHP.h` is ours: only `php/` is vendored, so it declares `tree_sitter_php(void)` and not upstream's `tree_sitter_php_only()`. |
| Swift | `alex-pinkus/tree-sitter-swift` @ `00bbb0a2550f8bc0023a2a4992922d51ae045626` (0.7.3 and 21 commits) | vendored, **generated**, **patched** | Upstream commits generated parsers only for releases, to its `with-generated-files` branch, and at ABI 14; `src/parser.c` here is `tree-sitter generate` output (ABI 15) from that commit's unmodified `grammar.json` (20 MB). `scanner.c` is upstream's with three later upstream fixes applied (2026-12-09): `0c5444e`, a file ending in `#if`, `#else`, `#elseif` or `#endif` read past the end of the directive's name; `40735af`, a raw string's hash count came back wrong when restored if one of its three lower bytes was 0x80 or more (128 hashes, for one); and `35245fb` as its follow-ups `1d4ed54`, `4372aa1` and `9e7f67b` finished it, a failed allocation aborts rather than being dereferenced. Taking a newer commit instead means regenerating the parser, and brings scanner changes that need the newer grammar. |
| XML | `tree-sitter-grammars/tree-sitter-xml` @ `5000ae8f22d11fbe93939b05c1e37cf21117162d` | vendored, one line changed | Only the XML grammar is taken, not the DTD one beside it, so `scanner.c`'s `#include "../../common/scanner.h"` points to the sibling `../common/scanner.h`. The header is unmodified. |

Each patch names itself in the file it changes. `Tests/GlassEditorCoreTests/ScannerOverflowPenTests.swift`
fails without the YAML fix, and without upstream's Markdown fix: with `2990e5a` taken out of v0.5.4's
scanner the run aborts on the runtime's `length <= 1024` assertion (2026-12-09).
`SwiftScannerFixTests.swift` fails without `40735af`, and under AddressSanitizer
(`swift test --sanitize=address`) without `0c5444e`, which it reports as a global-buffer-overflow in
`find_possible_compiler_directive`. The Swift allocation check is not tested: nothing here makes an allocation fail. The
SQL leak has no unit test — a leak is invisible to one here — but `leaks --atExit` over a small
harness that parses three such documents 50 times counts 150 leaked blocks with upstream's v0.3.13
scanner and none with ours (2026-12-09). The SQL defects upstream fixed in PR #361 never had a test
that fails without them: `SQLDollarQuoteStateTests.swift` passes with them present, because the
runtime restores the scanner's state before every scan.

**Highlight queries.** `Sources/GlassEditorCore/Grammar/Queries/*.scm` are each grammar's own
`queries/highlights.scm` at the commit above, under that grammar's licence; `html-highlights.scm`
adds two captures and says so. The Markdown queries originate in **nvim-treesitter** (Apache-2.0),
as their first line says; its licence is included.

The `tree-sitter` runtime (MIT, with the Unicode licence for `lib/src/unicode`) and
`SwiftTreeSitter` (BSD-3-Clause) come with them. The grammars declare `tree-sitter/swift-tree-sitter`
where this project declares `ChimeHQ/SwiftTreeSitter`; SwiftPM resolves both to one package.

## Resolved package dependencies

Exact revisions are in `Package.resolved`. Each package's licence and NOTICE files are copied into
`Documentation/ThirdPartyLicenses/<package>/` with the revision they came from.

| Package | Licence | NOTICE reproduced |
|---|---|---|
| swift-nio, swift-nio-ssl, swift-crypto, swift-log, swift-metrics, swift-asn1, swift-service-lifecycle | Apache-2.0 | yes |
| swift-nio-transport-services | Apache-2.0 | none shipped |
| swift-algorithms, swift-argument-parser, swift-async-algorithms, swift-atomics, swift-collections, swift-numerics, swift-system, swift-markdown | Apache-2.0 with the Swift Runtime Library Exception | swift-markdown: yes; the others ship none |
| swift-cmark (cmark-gfm) | BSD-2-Clause, with MIT-licensed parts, in its `COPYING` | — |
| postgres-nio | MIT | yes |
| mysql-nio | MIT | — |
| Sparkle (macOS only, the Mac app's updater) | MIT, with the notices of the code it includes in its `LICENSE` | — |
| BigInt | MIT | — |
| SwiftTreeSitter | BSD-3-Clause | — |
| tree-sitter and the six grammar dependencies | MIT | — |

**`mysql-nio` is a fork pinned by revision**, `msitarzewski/mysql-nio`
`69489876bebca3b54c46680e519669789060d0ae`, MIT as upstream. The pin is required: upstream PR 126
(empty-password `caching_sha2_password`) was closed unmerged. The reason is beside the pin in
`Package.swift` so it is not tidied into a version range.

**Code inside those packages with its own licence:**

| Code | Inside | Licence |
|---|---|---|
| BoringSSL `817ab07` | swift-nio-ssl | OpenSSL and SSLeay licences (*"This product includes software developed by the OpenSSL Project for use in the OpenSSL Toolkit"*, *"…cryptographic software written by Eric Young"*), ISC for new code, MIT for `third_party/fiat` |
| BoringSSL `0226f30` | swift-crypto | Apache-2.0 (BoringSSL was relicensed between the two revisions) |
| llhttp | swift-nio | MIT |
| Unicode data | tree-sitter | Unicode licence |

The two BoringSSL texts, and where they came from, are in `Documentation/ThirdPartyLicenses/BoringSSL/`.

## Artwork

| Asset | Source | Licence |
|---|---|---|
| The database icon (`HeroiconCircleStack`) | Heroicons v2.2.0 `outline/circle-stack`, Tailwind Labs, redrawn as a SwiftUI path | MIT, `Documentation/ThirdPartyLicenses/heroicons/LICENSE` |
| AI agents' marks in Show All Windows (`TerminalAgent`) | Lobe Icons @ `05a9b8c41e4735a4a2b6d2f1e43574bd8ec6c8cb`, `packages/static-svg/icons`, LobeHub: eight monochrome SVGs, byte for byte but for the `<title>`, carried as text; fourteen more from the npm release `@lobehub/icons-static-svg` 1.95.1, and Antigravity's from `packages/static-svg/icons` @ `9752d967494e48d8f83f2808feb2b0207bf70997`, each without its `<title>` and its path data written out command by command. The marks are their owners' trademarks | MIT, © 2023 LobeHub, `Documentation/ThirdPartyLicenses/lobe-icons/LICENSE` |
| Pi's mark among them (`TerminalAgent.pi`) | Pi's press kit (pi.dev/press-kit), its badge `pi.dev/favicon.svg` (SHA-256 `d266b2c1d2c7bf169ca30d438963b176fba16fea6263b9ac30c8302f34ad7ce7` as fetched 2026-11-24): its three paths in one, scaled from its 560-unit box to 24, the dark-mode style dropped for `currentColor`. Pi's mark is its owner's trademark | MIT, the press kit's ("Earendil Inc. & Contributors") and the project's (earendil-works/pi @ `c11a73bfba1310dc4075ad836254ea87003f409b`, © 2025 Mario Zechner), `Documentation/ThirdPartyLicenses/pi/LICENSE` |
| The devices around the website's and README's pictures (`site/static/shots/*-bezel.webp`, `macbook-*.webp`, `duo-*.webp`) | Apple's product bezels (Apple Design Resources, Product Bezels: iPhone 18, iPad Pro (M5), MacBook Pro (M5), iPhone Duo), with this app's own screens inside, as Apple's App Store marketing guidelines ask | Apple Inc.'s, under Apple's License Agreement for Apple Design Resources: **not** covered by this repository's licences. They may be used only as that licence and Apple's marketing guidelines allow (depicting apps for Apple's platforms), and the bezels may not be extracted, copied or redistributed on their own. The bezel files themselves are not in this repository. |

## Authored for this application

The GNU GPL, version 3, under this repository's own copyright. The parts that came from the same
author's earlier packages and apps were published there under MIT; those published copies stay MIT.

| Component | Note |
|---|---|
| `Sources/VNCKit` | RFB/VNC client written from RFC 6143 and the public RFB protocol registry. **No third-party VNC source was copied or linked.** |
| `Sources/GlassRDPTransport`, `Sources/GlassVNCTransport` | Adapters: frame ownership, configuration and transport selection. |
| `Sources/GlasSecretStore` | Absorbed from the standalone GlasSecretStore package, 2026-09-13. |
| `Sources/GlassEditorCore`, `GlassEditorUI` | Text editing and syntax analysis. Absorbed from the standalone GlassEditorKit package, 2026-09-14. |
| `Sources/GlassConnectionKit`, `GlassConnectionUI`, `GlassHostCatalog` | Host identities, library projection and the catalog. Absorbed, 2026-09-14. |
| `Sources/GlassDBKit` | Database engines moved from glassdb, its tunnel manager left behind (D7). |
| `Sources/GlassSSHTransport`, `Sources/GlassTerminal`, `Sources/GlassDatabase`, `Sources/GlassShell`, `Sources/GlassLayers` | Moved from glas.sh and glassdb, the same author's apps (published under MIT). |

## Derived from third-party sources, with attribution

Small extractions rather than whole modules; each carries its attribution in the file.

| Where | Derived from |
|---|---|
| `MacKeyboardMapping.swift` | RDPKit 0.3.1 `Examples/RDPClient/RemoteInputCaptureView.swift` (MIT). The example app is not carried; this mapping is. |
| `DesktopAudioPlayer.swift` | RDPKit's AVAudioEngine example player (MIT), adapted with bounded scheduling and generation safety. |
| `Sources/VNCKit/RFBAppleRecordLayer.swift`, the 003.889 handshake in `VNCClient.swift` | remotex (MIT, Copyright (c) 2026 Andrew Chen, https://github.com/andrewtheguy/remotex): `src/vnc_record.rs`, `src/vnc_apple.rs`, `src/vnc.rs` and `docs/apple-vnc-889.md`, ported to Swift and CommonCrypto. |
| `Sources/VNCKit/RFBAppleMediaNegotiation.swift`, `RFBAppleSRTP.swift`, `RFBAppleHEVC.swift`, `RFBAppleVideoDecoder.swift` (High Performance) | remotex (MIT, as above): `src/vnc_apple_media.rs`, `src/vnc_apple.rs` and `docs/apple-vnc-889.md` ("The media stream", "The High Performance virtual display"), ported to Swift, CommonCrypto and VideoToolbox. The tests carry its captured offers, SRTP vectors and rate report, and `Tests/VNCKitTests/Fixtures/hevc-444-64x48.h265` is its `tests/fixtures` file, unchanged. |

## System libraries

`zlib` is the operating system's `libz` on Apple platforms (`Sources/VNCKit`,
`linkerSettings: [.linkedLibrary("z")]`). It is linked, not vendored; the operating system's copy
and its notice apply.

## Scope of these notices

No protocol certification, patent clearance or interoperability guarantee is implied by any licence
above. In particular, the RDP engine is a fork of an independent implementation and is not
Microsoft-certified; see `Packages/RDPKit/CAPABILITY-LEDGER.md` for what it actually implements.
