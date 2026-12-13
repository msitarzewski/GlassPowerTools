# The package tests clean up after themselves

**Asked:** his "yes fix the tests to clean up", 2026-12-13. Earlier that day his disk had 21 GB free, and test
folders had piled up in his temporary folder. **Authorized:** the local change. Committing waits for his word.
**State:** DOCS. Checked for secrets (git-secrets with the private patterns, credential formats, private
infrastructure: all clean), then committed and pushed at his word ("verify no secrets... then yes commit and push",
2026-12-13).

## What was left behind

**Temporary folders.**
- **The before run:** one run of the package suite (4,057 tests) left 83 folders in the user's temporary folder,
  under 13 names.
- **Where they came from:** suites whose fixture helpers made a folder with a UUID name and never removed it. In
  `GlassEditorTests`, the lifetime, preview-tab, project, viewer, long-line, routing, quick-preview and
  window-settings suites. In the terminal tests, agent tools and focus environments. In the catalog tests, the
  tombstone merge.
- **The longer history:** 567 such folders had gathered.

**A race behind three of them.** `GlassRemoteChangeTests` and `TerminalTmuxOfferTests` did remove their folders.
But `HostCatalogStore.transaction` creates the catalog's folder and its `hosts.json.lock` on every call, even a
read, and a model can still call it after its test has ended. So the folder came back, holding only the lock.

**Defaults suites in `~/Library/Preferences`.** `TestDefaults` (one copy per target) removes the suites a run opens
at exit. Because the preferences daemon writes an emptied domain back, one run's worth of 42-byte files remains,
and the next run sweeps them, by name, only for names that carry a full UUID. Two kinds escaped that:
- **Opened directly.** Eleven files called `UserDefaults(suiteName:)` instead of `UserDefaults.forTest(suiteName:)`,
  so their suites were never registered. They had gathered 76 to 320 files each: SFTP window size, orb-dock order,
  geometry and orientation, system keyboard, agent tools, tmux host check, desktop fold keyboard.
- **A short suffix.** `MigrationManagerTests` named its suite with eight characters of a UUID, so the sweep never
  matched them: 785 files.

**Not ours, and not touched.** Other projects' test suites have about 17,000 files in the same folder (`edward-tests`,
`AudioPaper…`, `GEVVR.…`, `ai.mirrormesh.tests`). clang's `preamble-*.pch` files in the temporary folder come from
editor tooling.

## The change

- **`TestScratch`**, a new file, one identical copy in each of the editor, terminal, shell and host-catalog test
  targets, as `TestDefaults.swift` is.
  - **Its folder:** a suite keeps one in a stored property. Swift Testing makes a new suite value for each test and
    drops it when the test ends, passed or failed, and `deinit` removes `glass-test-<label>-<UUID>`.
  - **Its sweep:** the first one made in a process also deletes earlier runs' `glass-test-…-<UUID>` folders that
    are at least ten minutes old. That covers the catalog's late lock and stopped runs. At most one run's worth can
    remain, as with `TestDefaults`.
- **The suites using it:** 15 suites in 14 files, among them the race's three (remote change, tmux offer, local
  host) and the device-bound sync suite.
  - `MacGlassAgentToolsTests.Agents` holds one too, for the stand-in home.
  - The tests' own `defer` removals stay; they are harmless.
- **Defaults:**
  - The eleven direct suites go through `UserDefaults.forTest`.
  - `MigrationManagerTests` uses a whole UUID.
- **Kept on purpose:** `editor-window-picture*.png`, `workgroup-editor-controls.png` and `gpt-tmux-stand-in`.
  These are fixed names, overwritten each run: pictures for a person to look at, and the tmux stand-in
  (rule 63).

## Validation

**The suite.** The package suite ran twice, on this Mac and inside his tmux, so `LiveTestGuard` refused the live
shell and tmux suites (his rule of 2026-11-16). The script is `<work>/temp-leaks/run-suite.zsh`.
- **Before:** 19 runs, 4,057 tests, all passed.
- **After:** 19 runs, 4,057 tests, all passed.
- **The redirect did not work:** setting `TMPDIR` for `swift test` did not move the tests' folders, because the
  test processes used the user's own temporary folder. Leftovers were therefore counted there, as items created
  during each run.

**Temporary folders.**
- **Before the change:** 83 left.
- **After:** none, except three single folders holding only the catalog's late `hosts.json.lock` (local host,
  remote change, tmux offer). The next run sweeps those.

**The sweep bites.** Two fixtures were planted before the run:
- a `glass-test-sweepcheck-<UUID>` dated an hour back: removed;
- one dated an hour ahead: kept.

**Defaults, after the run.** Counted with `<work>/temp-leaks/prefs-by-prefix.py`:
- the eight suites that used to gather went from 76–320 files each to 1–4, the last two runs' worth;
- runs less than ten minutes apart each keep their own until the run after.

**Old leftovers.** Removed by exact name pattern; every path is logged in
`<work>/temp-leaks/old-leftovers-removed.txt`:
- 785 old migration suites;
- the 567 folders under the old names.
The focus folders were checked first: they held that test's `Pano.png`, `Scene.reality` and `Fake.usdz`.

**Not run.** The live suites that `LiveTestGuard` refuses here. Their direct defaults suites
(`LiveTypeAheadTests`, five) changed only to `forTest`, and they run in the VM.

## Next

- Optional: make the catalog's late transaction wait for the model, so that the race's three folders are not made
  at all. The sweep already bounds them.
