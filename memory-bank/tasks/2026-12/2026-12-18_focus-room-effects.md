# Focus Mode: the rest of the visualizer's list, grouped (2026-12-18)

## Task
- **Asked (the owner, 2026-12-18),** after his capture of Contours on the headset ("holy smokes"): "I don't mind the
  effect btw on the focus. It wasn't lit well, and it is a mess in here. Let's add the rest of the list from that
  feature. Separate them in the sector... room effects vs environments, etc." So the jagged rings on ragged parts of
  the mesh stay as they are, and the rest of the studied app's list is added as original effects, moved by time only
  (his "Time only" of 2026-12-17), grouped in the library and the moon's menu.
- **Authorized:** implementation, tests, builds, installs. Not a commit.
- **Owner:** this session. Files: `Sources/GlassTerminal/FocusRoomEffects.swift` (pure: the head place, texture
  mappings on the room, Paint, Stained Glass, Wireframe), `FocusRoomObjects.swift` (pure: Lava, Quicksilver, Anemone,
  Bubbles, `FocusWindowsAhead`), `FocusWorlds.swift` (pure: Tunnel, Dunes), `FocusEffectPreviews.swift` (pure: the
  library's pictures), `FocusEffectScenes.swift` (visionOS: RealityKit), `FocusLiveScenes.swift` (room sensing
  generalized), `FocusEnvironmentView.swift`, `FocusEnvironments.swift` (cases, `Place`, `Group`),
  `FocusEnvironmentArt.swift` (worlds' skies), `FocusEnvironmentLibraryView.swift`, `TerminalWindowView.swift` (the
  moon's menu), `App/Info.plist` (Surroundings), tests `FocusRoomEffectTests.swift` (new) and
  `FocusLiveEnvironmentTests.swift`. Documents: release notes 0.4.708, help, `PRIVACY.md`, D121.

## What each is (all original: the studied app's names for kinds of effect, not its pictures)
**In Your Room** (the room shown through, dimmed, `.mixed`):
- **Paint:** two coats of marbled colour, each a seamless repeat laid on the sensed room by the plane each triangle
  mostly faces (`FocusRoomMapping.planar`), drifting different ways. Softened after the first simulator picture: unlit,
  it kept full brightness over the dimmed room and was the loudest thing in view (palette short of full, coats 0.6 and
  0.34 opaque).
- **Stained Glass:** two pointed-arch leaded windows' light projected from behind and above the person onto the room
  ahead (`.projected`, clamped outside), swaying as the sun moves and breathing as clouds pass.
- **Wireframe:** the sensed mesh drawn as lines (`triangleFillMode = .lines`) and two layers of falling characters
  (hex digits and a terminal's signs, a 5 × 7 font) mapped round the person (`.around`).
- **Lava, Quicksilver, Anemone, Bubbles:** objects in the room: deforming PBR balls rising and sinking (Lava), a chrome
  ball with droplets (Quicksilver), a neon anemone of 54 tentacles on the floor (Anemone), billboarded soap films rising
  and fading (Bubbles). Placed by the head as Focus Mode opens; nothing sensed.
**Environments:** **Tunnel** (rings standing on the floor arching over the person into the distance, pulses running
toward them, turning beams, a glow at the end) and **Dunes** (a lightmapped desert, flat where the person stands, the
sun low ahead-right with shadows ray-marched, ripples drifting near them, dust round the horizon). Neither is walked.

## Clear of the windows (`FocusWindowsAhead`)
The first simulator pictures had Lava's blobs and the Quicksilver ball in front of the terminal, covering its text,
and a bubble drifting over it. Rule: nothing standing in the room enters ahead of where the person stood and faced,
40° either side, 24° below to 24° above the eyes, nearer than 3 m. Lava keeps to the sides (56°–118°), Quicksilver
floats at 66° right, bubbles everywhere but ±58°, and the anemone (1.4 m ahead on the floor) is sized to the person
so every point of it at rest stays 28° below the eyes: full-ish standing, smaller seated, whose full height reached
into the terminal. The library's pictures of the side objects look from a person turned 90° left; the anemone's looks
down, as one looking ahead saw none of it (a test caught that).

## Validation
- Mac package build of the pure files; the visionOS simulator build of everything (`<work>/live-focus/vsim-build-effects1.log`,
  then `-effects3.log` after the placement change).
- Simulator pictures (`<work>/live-focus/frames/`, `frames2.zsh`): Paint, Stained Glass, Wireframe on the stand-in
  room; Lava, Quicksilver, Anemone, Bubbles; Tunnel (rings arching overhead into the distance) and Dunes (the low sun
  ahead-right, ridged sand). After the placement change (`small2-*`), looking ahead shows none of Lava, Quicksilver or
  Bubbles and only the anemone's tips at the bottom: the windows are clear. `--demo-focus-turned` (DEBUG,
  `FocusEnvironmentView.headPlace`) places them as if the person faced left, so the ones at their right come into the
  simulator's fixed view (`small3-*`): Lava's blobs, the chrome ball with its droplets, the bubbles, each rendering.
  Paint after softening is still bright there: the simulator draws no dimming under a mixed space (D120), the headset does.
- Tests: `FocusRoomEffectTests` (17) and `FocusLiveEnvironmentTests` (13): 30 passed. Bites (`<work>/live-focus/bite2.py`):
  28 breaks across the five pure files (the groups, what shows the room, each mapping, Paint's seam, premultiplying
  and opacity, the projection's way up and arches, the seam's period, the rain's direction and head, the windows rule
  ignoring size, each object put ahead, the anemone at full size, Reduce Motion ignored, a bubble never fading,
  Tunnel's pulses and glow, the Dunes' flat ground, shadows, way up and crest, and two pictures' cameras): every one
  failed its test; the five files restored and checked by digest.
- Dock UI tests unaffected: separate snapshot (0.4.707).
- **The moon's menu had no headings.** `FocusEnvironmentUITests` gained the groups in Settings (headings, their order,
  every new card) and `testTheMoonsMenuGroupsThem`. The first run (`focus708`) failed both: the library test scrolled
  only on down after Night Sky, past Paint above it (its `reveal` now scrolls back for a card above); and visionOS drew
  the Sections nested in the menu's one inline Picker as bare dividers, no titles (the app's accessibility tree at the
  failure: Dimmed Room … Bubbles, a 4-point divider, Night Sky … Dunes, a divider, Test Room). The menu is now a titled
  Section per group of toggles (`TerminalWindowView.focusEnvironmentMenu`), which a menu marks with a check as a Picker
  did; the test also checks Dimmed Room is marked, and that choosing Tunnel there opens Focus Mode and marks it
  instead. `focus708b`: both pass. The two "not supported" UIKit warnings recorded while the menu is up are the
  system's context menu (`_UIGravityWellEffectAnchorView`, `_UIContextMenuReparentingContainerView`); the Fine
  Position tests, opening the same menu before the change, recorded the same.
- **The full package suite failed twice where these suites held the main actor.** First run (`full-suite-708.log`):
  `TerminalMachineReachTests`' two real-network tests took 24.7 s and 39 s against limits of 20 and 25 (alone: 15.2 s
  each), and dozens of unrelated tests all ended at 24.66 s, waiting on one thing. The package's default isolation is
  the main actor, and these suites' pictures and samples held it about 6.7 s alone; a test that starts its clock and
  then waits for the main actor to dial measures the wait (39 s = about 24 s waiting + the 15 s timeout). Shown with
  the three suites alone: 21.6 s each beside these on the main actor, 15.17 s with them `nonisolated`. Both Focus
  suites are now `nonisolated` (all they test is). Second run (`full-suite-708b.log`): **4,138 tests pass, none fail**;
  those two at 17.2 s and 26.3 s overall, against 18.8 s and 28.7 s on 12-17 and 16.7–26.2 s on 12-13.
  The same run's other failure was 0.4.707's: `GlassWindowShapeTests` records the dock's frame line, which moved into
  a background (`{ Color.clear }`); its record now says so.

- The moon's menu, pictured from outside the test (`<work>/live-focus/watch-shots.zsh`; XCUITest's own screenshot is
  blank grey on the visionOS simulator): "In Your Room" over Dimmed Room (checked) to Bubbles, a divider, "Environments"
  over Night Sky.
- Release builds 0.4.708 for visionOS, iOS and macOS (`<work>/build-708.sh`, snapshot `<work>/snap-708`). The Mac read back
  0.4.708 at 22:53 with the app running, no crash report, build copies out of Launch Services; the headset installed
  and read back 0.4.708 at 22:54; the Duo out of reach the whole hour its install tried (178 tries to 23:54); installed at his "try now" on 12-19 at 08:44 and read back 0.4.708. Its crash reports then showed the library-lock crash fixed in 0.4.709 (`2026-12-19_library-lock-suspension.md`).

## Status
Built and installed (Mac, headset, and the Duo on 12-19 at 08:44). Uncommitted, not released. Next: his look on the headset.
