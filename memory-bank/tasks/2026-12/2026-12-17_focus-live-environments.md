# Focus Mode environments that move: Aurora and Contours (2026-12-17)

## Task
- **Asked (the owner, 2026-12-17):** "let's experiment with this type of system for GTP focus modes, to!", after a
  study of a visualizer app on Vision Pro (effects painted on the room's mesh; fully immersive scenes), and "Not the
  video, but the live environment featured the video". His choices when asked: "One of each" (one effect on the room,
  one world replacing it), "Time only" (nothing but time moves them).
- **Authorized:** the experiment: implementation, tests, builds, installs. Not a commit.
- **Owner:** this session. Files: `Sources/GlassTerminal/FocusLiveEnvironments.swift` (new, pure),
  `FocusLiveScenes.swift` (new, visionOS), `FocusEnvironments.swift`, `FocusEnvironmentArt.swift`,
  `FocusEnvironmentView.swift`, `FocusEnvironmentLibraryView.swift`, `FocusEnvironmentFitView.swift`,
  `TerminalWindowView.swift`, `GlassTerminalScenes.swift`, `App/Info.plist`,
  `Tests/GlassTerminalTests/FocusLiveEnvironmentTests.swift` (new). Documents: help (`site/help/terminal-sessions.md`),
  `PRIVACY.md` (Surroundings), `README.md`, `site/pages/index.html` and `terminal.html`, release notes 0.4.706, D120,
  `productContext.md`, `systemPatterns.md`, `toc.md`.

## What visionOS offers (checked in the visionOS 27.3 SDK)
- `CustomMaterial` is `@available(visionOS, unavailable)`: no Metal surface shaders in RealityKit there.
- `UnlitMaterial.textureCoordinateTransform` (visionOS 2.0), `blending = .transparent`, `OpacityComponent`, entity
  orientation: enough for motion driven by time, set every frame by a RealityKit `System`.
- `MaterialParameterTypes.TriangleFillMode.lines` (visionOS 1.0): a wireframe, for a later effect.
- `_RealityKit_ComputeGraph` (visionOS 27.0): `ComputeGraphComponent` running a `ComputeGraphResource` loaded from a
  file (node graphs, spawned elements). Made for Reality Composer Pro; not used.
- ARKit `SceneReconstructionProvider`: `MeshAnchor`s (vertices `float3`, triangle faces, 2- or 4-byte indices),
  `requiredAuthorizations` (world sensing), `isSupported`. Needs `NSWorldSensingUsageDescription` and a Full Space.
- Where a person turns the permission back on: Settings ▸ Privacy & Security ▸ Surroundings (Apple Support, "Control
  access to hardware features, your surroundings, and more on Apple Vision Pro").

## Built
- **Aurora:** Night Sky's sky and floor (`skyArt`), and two curtains (`FocusAurora.curtains`), each an equirectangular
  picture with alpha (2048 × 1024) on its own sphere (800 m, 700 m) turned as the sky is. Every frame
  (`FocusLiveMotionSystem`): turned by drift (+1.2°/min and −0.8°/min) and sway (±4°, ±3°), strength 0.55–1 breathing
  over 23 s and 31 s. Light only above 3–9° of altitude, brightest about each curtain's centre, green to teal to violet
  upward, rays at whole-number frequencies so it meets itself behind the person.
- **Contours:** the space opens `.mixed` (`FocusImmersion.roomShownThrough`), surroundings dimmed as before. The head's
  position (Focus Mode's head tracker, 1.5 s at most, else eye height at the origin) is the centre. `FocusRoomSensing`:
  a session and provider per run; authorization asked; each `MeshAnchor` read, its triangles cut until no edge is over
  12 cm (`FocusContours.subdivide`, shared midpoints so no crack), each corner given its distance from the centre in
  turns of the texture, made ready off the main thread (a newer reading or a stop wins), drawn unlit, transparent, at
  the anchor's transform, under the space's root (not the walking world). Every frame the texture moves outward
  (`FocusContours.scroll`): 4 cm/s, rings 32 cm apart, six colours. Refused, unsupported or failed: the stage's note
  says what to do. The simulator's `--demo-stand-in-room` gives it a made-up room (walls, floor, ceiling, table, seat).
- Library rows: "Drawn on your room, moving", "Built in, moving". Previews: Aurora's curtains over Night Sky; Contours'
  rings on the stand-in room.
- Reduce Motion holds both still (D89's living rooms do the same).

## Found in the visionOS 27.2 simulator (2026-12-17)
Scripts and pictures in `<work>/live-focus/` (`frames.zsh`, `shots.zsh`, `frames/`, `switch/`, `reduce/`).
- **The rings moved inward.** RealityKit's `textureCoordinateTransform.offset` moves the texture, so a point samples
  its coordinate less the offset; the first sign drew each ring shrinking to a point on the wall ahead. Sign turned
  (`FocusContours.scroll`), the test's model of the offset with it; frames 1.5 s apart now show a ring widening.
- **Aurora moves:** the sky above the window differs between frames 8 s apart (mean 7–11 of 255, up to 73); Night
  Sky's, the control, differs by exactly 0.
- **Reduce Motion** (the simulator's `com.apple.Accessibility ReduceMotionEnabled`, put back after): Aurora's and
  Contours' frames differ by exactly 0.
- **Opening straight into Contours opened partway**, a black portal over the walls with the room lit below, which
  passed at first for the dimmed room. The window set the environment and opened the space in the same moment, and the
  scene chose its immersion before it saw the change. `FocusEnvironmentStage.open` sets it, waits 100 ms and opens;
  the terminal window's Focus Mode, its demo and Try Out (which opens all the way the same way; not tried here, no room
  file at hand) use it. After: the room shows through with the rings on it. Changed while open (Aurora to Contours,
  partway or all the way, and back), the space takes the new immersion.
- **The simulator doesn't draw `.systemDark` on the room** under a mixed space: Contours' room shows at full
  brightness, as Show All Windows' arc did in its 2026-10-21 pictures (`<work>/around-1021/`). Whether the room
  dims behind the rings is for the headset. A close-and-reopen tried for it was taken out again.
- Aurora's curtains are drawn once per device and kept in Caches, as the skies are
  (`FocusEnvironmentScenes.cachedPicture`): drawn every time, Aurora was still "Making Aurora…" 8 s in on a first run.
- `--demo-focus-then <environment>` changes the environment 8 s after Focus Mode opens, to see a change of immersion.

## Validation
- Unit: `FocusLiveEnvironmentTests` (12) and `FocusEnvironmentTests` pass, 30 tests (`swift test` with the Metal
  toolchain named, see the swiftpm-metal note).
- Bites (`<work>/live-focus/bite.py`, each break alone, sources restored and compared after): 19 breaks across the
  rings, subdivision, texture, curtains, previews and immersion choice. 15 bit first; four didn't, and their tests were
  too narrow: a flipped one-edge cut (the square only ever cut all three edges; a new test cuts one and two long edges
  from each corner), the rings' halo removed (now checked 2 cm out), the texture not premultiplied (only the bright
  middle was checked; now every row), a half-turn wave seaming Aurora behind the person (now 180° and −180° must
  light alike). All 19 bite now.
- visionOS simulator: built; the pictures above.
- Full package suite: 4,121 pass, none fail.
- 0.4.706 (Release, development signed, the uncommitted tree; `<work>/build-706.sh`): built for all three platforms,
  each read back as 0.4.706, the headset build carrying `NSWorldSensingUsageDescription`. Installed on his Mac
  (21:02, read back 0.4.706, running, no crash report) and the Duo (21:02, read back 0.4.706). The headset was out of
  reach all that hour; installed 2026-12-18 at 17:16 once it was back, read back 0.4.706, no crash report (eight
  jetsam reports from that day, all before the install: the app not among the largest). Build copies unregistered
  from Launch Services (55; none left).

## On the headset (2026-12-18, 0.4.706)
His capture of Contours in his room, and his word: "holy smokes." Seen in it: the room dimmed behind the rings (so
`.systemDark` does dim under a mixed space on the device, which the simulator never draws); the rings lie across his
real walls, ceiling and furniture from the sensed mesh. Where the mesh is ragged (thin or cluttered things), the rings
break into jagged, lightning-like lines: a possible refinement (smoothing or leaving out small ragged pieces), not
asked for yet.

## Status
Built and installed (Mac and Duo 12-17, headset 12-18 17:16), uncommitted, not released. **Next:** his judgement on the headset:
whether Contours' room dims behind the rings, how the rings lie on his real room, Aurora's look and pace, and whether
either stays (D120's "Not decided"). Not tried: Try Out's opening after `FocusEnvironmentStage.open` (no room file
in the simulator). A commit needs his word.
