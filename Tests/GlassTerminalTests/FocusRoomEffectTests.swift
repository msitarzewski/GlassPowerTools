import Foundation
import Testing
import simd
@testable import GlassTerminal

/// The rest of the visualizer's list for Focus Mode (the owner, 2026-12-18: "Let's add the rest of the list
/// from that feature. Separate them in the sector... room effects vs environments, etc."): Paint, Stained Glass
/// and Wireframe drawn on the room; Lava, Quicksilver, Anemone and Bubbles standing in it, clear of the
/// person's windows; the Tunnel and Dunes worlds; and how the library and the moon's menu group them.
///
/// Off the main actor, as all it tests is: its pictures and samples held the main actor about 6 s, and every
/// main-actor test in the process waited, the real-network timeout tests too, which then ran 10 s past their limit
/// in the full suite (2026-12-18).
@Suite("Focus Mode's room effects and worlds")
nonisolated struct FocusRoomEffectTests {

    // MARK: - Groups

    private func builtIn(_ environment: FocusEnvironment) -> FocusBuiltInEnvironment? {
        guard case .builtIn(let builtIn) = environment.kind else { return nil }
        return builtIn
    }

    @Test("The library and the moon's menu list In Your Room, then Environments, then Yours")
    func groups() {
        let builtIns = FocusBuiltInEnvironment.allCases.map(FocusEnvironment.init(builtIn:))
        let photo = FocusEnvironment(id: "file:Beach.jpg", name: "Beach", kind: .photo,
                                     file: URL(fileURLWithPath: "/Environments/Beach.jpg"))
        let grouped = FocusEnvironment.grouped(builtIns + [photo])
        #expect(grouped.map(\.group) == [.inYourRoom, .environments, .yours])
        #expect(grouped[0].environments.compactMap(builtIn)
                == [.dimmed, .contours, .paint, .stainedGlass, .wireframe, .lava, .anemone, .quicksilver, .bubbles])
        #expect(grouped[1].environments.compactMap(builtIn) == [.nightSky, .dusk, .grid, .studio, .aurora, .tunnel, .dunes])
        #expect(grouped[2].environments.map(\.id) == ["file:Beach.jpg"])
        // None of their own yet: no empty Yours.
        #expect(FocusEnvironment.grouped(builtIns).map(\.group) == [.inYourRoom, .environments])
    }

    @Test("What is in the room opens with the room shown through; the worlds as Night Sky does; Dimmed Room as always")
    func immersion() {
        for effect in [FocusBuiltInEnvironment.paint, .stainedGlass, .wireframe, .lava, .anemone, .quicksilver, .bubbles] {
            #expect(FocusImmersion.choice(environmentID: effect.id, opensImmersed: false, tryingOut: false) == .roomShownThrough)
            #expect(FocusImmersion.choice(environmentID: effect.id, opensImmersed: true, tryingOut: false) == .roomShownThrough)
        }
        for world in [FocusBuiltInEnvironment.tunnel, .dunes] {
            #expect(FocusImmersion.choice(environmentID: world.id, opensImmersed: false, tryingOut: false) == .partway)
            #expect(FocusImmersion.choice(environmentID: world.id, opensImmersed: true, tryingOut: false) == .allTheWay)
        }
        #expect(FocusImmersion.choice(environmentID: FocusBuiltInEnvironment.dimmed.id, opensImmersed: false, tryingOut: false) == .partway)
    }

    // MARK: - Paint

    @Test("Paint's coats repeat without a seam, premultiplied, and the room always shows through them")
    func paint() {
        for coat in FocusPaint.coats {
            var seams: [Double] = []
            for step in 0..<24 {
                let t = Double(step) / 24
                let (left, leftAlpha) = FocusPaint.paint(coat, u: 0, v: t), (right, rightAlpha) = FocusPaint.paint(coat, u: 1, v: t)
                let (top, topAlpha) = FocusPaint.paint(coat, u: t, v: 0), (bottom, bottomAlpha) = FocusPaint.paint(coat, u: t, v: 1)
                seams += [abs(left.r - right.r), abs(left.b - right.b), abs(leftAlpha - rightAlpha),
                          abs(top.g - bottom.g), abs(top.r - bottom.r), abs(topAlpha - bottomAlpha)]
            }
            #expect(seams.max()! < 1e-6, "a seam where one repeat meets the next: \(seams.max()!)")
            let pixels = FocusPaint.pixels(coat, size: 64)
            let pixel = stride(from: 0, to: pixels.count, by: 4).map { Array(pixels[$0..<($0 + 4)]) }
            #expect(pixel.allSatisfy { $0[0] <= $0[3] && $0[1] <= $0[3] && $0[2] <= $0[3] }, "not premultiplied")
            // Unlit, it keeps its brightness as Focus Mode dims the room under it: never more than 60% over it.
            #expect(pixel.map { $0[3] }.max()! <= 153)
        }
    }

    @Test("Paint lies on the floor by x and z and on a wall by its width and height, each whole to the edge they share")
    func planar() {
        let positions: [SIMD3<Float>] = [[0, 0, 0], [1, 0, 0], [0, 0, -1], [1, 0, -1], [0, 1, -1]]
        // A floor triangle, and a wall's along z = −1 sharing the corner (0, 0, −1).
        let mapped = FocusRoomProjection.map(positions: positions, indices: [0, 2, 1, 2, 3, 4],
                                             placement: matrix_identity_float4x4, mapping: .planar(size: 2))!
        func coordinate(_ slot: Int) -> SIMD2<Float> { mapped.coordinates[Int(mapped.indices[slot])] }
        #expect(coordinate(2) == [0.5, 0])
        #expect(coordinate(1) == [0, -0.5])
        #expect(coordinate(5) == [0, -0.5])
        #expect(coordinate(3) == [0, 0])
        // The shared corner copied, one for each plane.
        #expect(mapped.indices[1] != mapped.indices[3])
        #expect(mapped.positions.count == 6)
    }

    // MARK: - Stained Glass

    @Test("Stained Glass's light falls with its arches up, centred on where it is aimed")
    func stainedGlass() {
        let (light, aim) = FocusStainedGlass.light(for: .standing)
        let spread = FocusStainedGlass.spread
        let onAxis = light + simd_normalize(aim) * 3
        #expect(simd_distance(FocusRoomProjection.projected(onAxis, light: light, aim: aim, spread: spread), [0.5, 0.5]) < 1e-4)
        // Above the axis is toward 1, the picture's top: RealityKit's coordinates rise upward, the picture's rows
        // count down from its top.
        #expect(FocusRoomProjection.projected(onAxis + [0, 0.5, 0], light: light, aim: aim, spread: spread).y > 0.5)
        let behind = FocusRoomProjection.projected(light - simd_normalize(aim), light: light, aim: aim, spread: spread)
        #expect(behind.x < 0 && behind.y < 0)
        // At the picture's top the windows narrow to their arches' points.
        func glass(_ v: Double) -> Int {
            (0..<400).filter { FocusStainedGlass.light(u: (Double($0) + 0.5) / 400, v: v).1 > 0 }.count
        }
        #expect(glass(0.1) < glass(0.5) / 2)
        let pixels = FocusStainedGlass.pixels(size: 96)
        #expect(stride(from: 0, to: pixels.count, by: 4).allSatisfy {
            pixels[$0] <= pixels[$0 + 3] && pixels[$0 + 1] <= pixels[$0 + 3] && pixels[$0 + 2] <= pixels[$0 + 3]
        })
    }

    // MARK: - Wireframe

    @Test("The rain round the person runs on across the seam behind them, at every repeat round")
    func aroundSeam() {
        let head = FocusHeadPlace.standing
        // On the wall behind the person, across where the bearing turns from 180° to −180°.
        let positions: [SIMD3<Float>] = [[-0.05, 1, 2], [0.05, 1, 2], [0, 2, 2]]
        let mapped = FocusRoomProjection.map(positions: positions, indices: [0, 1, 2], placement: matrix_identity_float4x4,
                                             mapping: .around(head: head, repeatsAround: 6, repeatsDown: 1))!
        let widest = stride(from: 0, to: mapped.indices.count, by: 3).map { start -> Float in
            let us = (start..<(start + 3)).map { mapped.coordinates[Int(mapped.indices[$0])].x }
            return us.max()! - us.min()!
        }.max()!
        #expect(widest < 0.2, "a triangle behind drew across \(widest) of the texture")
    }

    @Test("Wireframe's rain falls, each drop brightest at its foot, and Reduce Motion holds it")
    func rainFalls() {
        let rows = FocusWireframe.rows
        for rain in FocusWireframe.rains {
            let brightness = (0..<rows).map { FocusWireframe.brightness(rain, column: 3, row: $0) }
            let head = brightness.firstIndex(of: brightness.max()!)!
            #expect(brightness[head] == 1)
            // Rows count down from the picture's top, which is up on the walls: its tail is above it.
            let above = brightness[(head - 1 + rows) % rows]
            #expect(above > 0 && above < 1)
            // A point on the wall draws coordinate − offset: what it shows comes from higher up the
            // picture as time goes on, so the characters move down.
            let now = FocusWireframe.fall(rain, at: 10), later = FocusWireframe.fall(rain, at: 11)
            let risen = (now.y - later.y + 1).truncatingRemainder(dividingBy: 1)
            #expect(abs(Double(risen) - rain.rowsPerSecond / Double(rows)) < 1e-4)
            #expect(FocusWireframe.fall(rain, at: 37, reduceMotion: true) == .zero)
        }
    }

    // MARK: - Clear of the windows

    /// Standing and seated, facing the space's ahead and turned away from it.
    static let heads: [FocusHeadPlace] = [
        .standing,
        FocusHeadPlace(position: [0.4, 1.2, -0.3], forward: [0, 0, -1]),
        FocusHeadPlace(position: [1, 1.6, 2], forward: [0.6, -0.2, -0.8]),
        FocusHeadPlace(position: [-2, 1.15, 0.5], forward: [-1, 0, 0.3]),
    ]
    static let moments = stride(from: 0.0, through: 240, by: 1.7).map { $0 }

    @Test("Ahead at the eyes is the windows'; beside, beyond 3 m, at the feet or behind is not")
    func windowsAhead() {
        let head = FocusHeadPlace.standing
        #expect(FocusWindowsAhead.blocks(head.point(forward: 1.4, height: 1.5), head: head))
        #expect(FocusWindowsAhead.blocks(head.point(forward: 1.4, side: 0.9, height: 1.6), head: head))
        #expect(!FocusWindowsAhead.blocks(head.point(forward: 1.0, side: 1.6, height: 1.6), head: head))
        #expect(!FocusWindowsAhead.blocks(head.point(forward: 3.4, height: 1.6), head: head))
        #expect(!FocusWindowsAhead.blocks(head.point(forward: 1.2, height: 0.3), head: head))
        #expect(!FocusWindowsAhead.blocks(head.point(forward: -1.5, height: 1.6), head: head))
        // A ball beside them reaching into them does.
        let beside = head.point(forward: 1.0, side: 0.95, height: 1.6)
        #expect(!FocusWindowsAhead.blocks(beside, head: head))
        #expect(FocusWindowsAhead.blocks(beside, radius: 0.3, head: head))
    }

    @Test("Lava's blobs never come between the person and their windows")
    func lavaClear() {
        var blocking: [String] = []
        for (h, head) in Self.heads.enumerated() {
            for (b, blob) in FocusLava.blobs.enumerated() {
                for t in Self.moments {
                    let (position, stretch) = FocusLava.place(blob, at: t, head: head)
                    if FocusWindowsAhead.blocks(position, radius: blob.radius * max(1, stretch), head: head) {
                        blocking.append("head \(h) blob \(b) at \(t)s")
                    }
                }
            }
        }
        #expect(blocking.isEmpty, "\(blocking.count): \(blocking.prefix(5))")
    }

    @Test("The Quicksilver ball and its droplets never come between the person and their windows")
    func quicksilverClear() {
        var blocking: [String] = []
        for (h, head) in Self.heads.enumerated() {
            for t in Self.moments {
                if FocusWindowsAhead.blocks(FocusQuicksilver.center(at: t, head: head), radius: FocusQuicksilver.radius * 1.05, head: head) {
                    blocking.append("head \(h) ball at \(t)s")
                }
                for (d, droplet) in FocusQuicksilver.droplets.enumerated()
                where FocusWindowsAhead.blocks(FocusQuicksilver.droplet(droplet, at: t, head: head), radius: droplet.radius * 1.1, head: head) {
                    blocking.append("head \(h) droplet \(d) at \(t)s")
                }
            }
        }
        #expect(blocking.isEmpty, "\(blocking.count): \(blocking.prefix(5))")
    }

    @Test("Bubbles rise round the person but never in front of their windows")
    func bubblesClear() {
        var blocking: [String] = []
        for (h, head) in Self.heads.enumerated() {
            for (b, bubble) in FocusBubbles.bubbles.enumerated() {
                for t in Self.moments {
                    let (position, opacity) = FocusBubbles.place(bubble, at: t, head: head)
                    if opacity > 0.01, FocusWindowsAhead.blocks(position, radius: bubble.radius, head: head) {
                        blocking.append("head \(h) bubble \(b) at \(t)s")
                    }
                }
            }
        }
        #expect(blocking.isEmpty, "\(blocking.count): \(blocking.prefix(5))")
    }

    @Test("The anemone stays under the windows, standing or seated, sized to the person")
    func anemoneClear() {
        var blocking: [String] = []
        for (h, head) in Self.heads.enumerated() {
            let size = FocusAnemone.size(for: head)
            let foot = head.point(forward: FocusAnemone.forward, height: 0)
            let turn = simd_quatf(angle: head.yaw, axis: [0, 1, 0])
            for t in Self.moments {
                for (n, tentacle) in FocusAnemone.tentacles.enumerated() {
                    for point in FocusAnemone.centerline(tentacle, at: t)
                    where FocusWindowsAhead.blocks(foot + simd_act(turn, point * size), radius: FocusAnemone.thickness * size, head: head) {
                        blocking.append("head \(h) tentacle \(n) at \(t)s")
                    }
                }
            }
        }
        #expect(blocking.isEmpty, "\(blocking.count): \(blocking.prefix(5))")
        let seated = FocusAnemone.size(for: Self.heads[1]), standing = FocusAnemone.size(for: .standing)
        #expect(seated < standing)
        #expect(seated >= 0.3 && standing <= 1)
    }

    // MARK: - Motion

    @Test("Reduce Motion holds every object still; without it each moves")
    func objectsHoldStill() {
        let head = FocusHeadPlace.standing
        let blob = FocusLava.blobs[0], bubble = FocusBubbles.bubbles[0], tentacle = FocusAnemone.tentacles[0]
        #expect(FocusLava.place(blob, at: 5, head: head, reduceMotion: true).position
                == FocusLava.place(blob, at: 500, head: head, reduceMotion: true).position)
        #expect(FocusLava.place(blob, at: 5, head: head).position != FocusLava.place(blob, at: 20, head: head).position)
        #expect(FocusQuicksilver.center(at: 3, head: head, reduceMotion: true) == FocusQuicksilver.center(at: 90, head: head, reduceMotion: true))
        #expect(FocusQuicksilver.center(at: 3, head: head) != FocusQuicksilver.center(at: 9, head: head))
        #expect(FocusBubbles.place(bubble, at: 3, head: head, reduceMotion: true).position
                == FocusBubbles.place(bubble, at: 90, head: head, reduceMotion: true).position)
        #expect(FocusBubbles.place(bubble, at: 3, head: head).position != FocusBubbles.place(bubble, at: 9, head: head).position)
        #expect(FocusAnemone.centerline(tentacle, at: 4, reduceMotion: true) == FocusAnemone.centerline(tentacle, at: 70, reduceMotion: true))
        #expect(FocusAnemone.centerline(tentacle, at: 4) != FocusAnemone.centerline(tentacle, at: 6))
    }

    @Test("A bubble fades in at the bottom and out before the top")
    func bubbleFades() {
        let head = FocusHeadPlace.standing, bubble = FocusBubbles.bubbles[0]
        let travel = Double(FocusBubbles.highest - FocusBubbles.lowest)
        // The moment its rise starts again, and halfway up.
        let restart = (1 - bubble.start) * travel / Double(bubble.speed)
        let start = FocusBubbles.place(bubble, at: restart + 0.001, head: head)
        #expect(start.opacity < 0.01)
        #expect(abs(start.position.y - FocusBubbles.lowest) < 0.01)
        let halfway = FocusBubbles.place(bubble, at: restart + 0.5 * travel / Double(bubble.speed), head: head)
        #expect(halfway.opacity > 0.99)
    }

    // MARK: - Tunnel

    @Test("Tunnel's pulses run toward the person; Reduce Motion leaves the resting glow, dimmer behind")
    func tunnelPulses() {
        let ahead = (0..<FocusTunnel.ringCount).map(FocusTunnel.ringPlace).filter { $0 < 0 && $0 > -40 }
        func brightest(at seconds: Double) -> Float {
            ahead.max { FocusTunnel.brightness(at: $0, seconds: seconds) < FocusTunnel.brightness(at: $1, seconds: seconds) }!
        }
        // Half a second later the pulse is 3.5 m nearer: the brightest ring is nearer the person.
        #expect(brightest(at: 3.5) > brightest(at: 3))
        #expect(FocusTunnel.brightness(at: -10, seconds: 3, reduceMotion: true) == FocusTunnel.brightness(at: -10, seconds: 50, reduceMotion: true))
        #expect(FocusTunnel.brightness(at: -10, seconds: 3, reduceMotion: true) > 0)
        #expect(FocusTunnel.brightness(at: 4, seconds: 0, reduceMotion: true) < FocusTunnel.brightness(at: -4, seconds: 0, reduceMotion: true))
        #expect(FocusTunnel.beamTurn(at: 40, reduceMotion: true) == 0)
        #expect(FocusTunnel.beamTurn(at: 40) > 0)
    }

    // MARK: - Dunes

    @Test("Dunes: flat where the person stands, crests with a steep side, shadows behind them, ahead at the picture's top")
    func dunes() {
        #expect(FocusDunes.height(x: 3, z: -4) == 0)
        #expect(FocusDunes.height(x: 0, z: -120) > 1)
        #expect(FocusDunes.profile(0) == 0)
        #expect(abs(FocusDunes.profile(0.74) - 1) < 1e-9)
        #expect(abs(FocusDunes.profile(0.999_999) - FocusDunes.profile(0)) < 1e-6)
        // Up the long side slowly, down the slip face steeply.
        #expect(FocusDunes.profile(0.3) - FocusDunes.profile(0.2) < FocusDunes.profile(0.85) - FocusDunes.profile(0.95))
        var lit = 0, shaded = 0
        for x in stride(from: -100.0, through: 100, by: 10) {
            for z in stride(from: -60.0, through: -200, by: -7) {
                let sun = FocusDunes.sunlight(x: x, z: z)
                if sun >= 0.999 { lit += 1 }
                if sun <= 0.001 { shaded += 1 }
            }
        }
        #expect(lit > 0 && shaded > 0, "lit \(lit), shaded \(shaded)")
        // The sand's picture has ahead (−Z) at its top, where RealityKit's coordinates are highest.
        let mesh = FocusDunes.mesh(squares: 4, reach: 100)
        let farAhead = mesh.positions.firstIndex { $0.z < -99 && abs($0.x) < 1 }!
        #expect(mesh.coordinates[farAhead].y > 0.5)
    }

    // MARK: - The library's pictures

    @Test("Each new one has its own picture in the library, and the objects show in theirs")
    func previews() {
        let width = 192
        let effects: [FocusBuiltInEnvironment] = [.paint, .stainedGlass, .wireframe, .lava, .quicksilver, .anemone, .bubbles, .tunnel, .dunes]
        var seen = Set<[UInt8]>()
        for effect in effects {
            let pixels = FocusEffectPreviews.pixels(effect, width: width)
            #expect(pixels?.count == width * (width / 2) * 4, "\(effect)")
            if let pixels { seen.insert(pixels) }
        }
        #expect(seen.count == effects.count)
        // Standing clear of the windows ahead, the objects are still in their pictures.
        for effect in [FocusBuiltInEnvironment.lava, .quicksilver, .anemone, .bubbles] {
            let empty = FocusEffectPreviews.objects(FocusEffectPreviews.camera(for: effect, width: width)) { _ in [] }
            let pixels = FocusEffectPreviews.pixels(effect, width: width)!
            let changed = stride(from: 0, to: pixels.count, by: 4).filter {
                pixels[$0] != empty[$0] || pixels[$0 + 1] != empty[$0 + 1] || pixels[$0 + 2] != empty[$0 + 2]
            }.count
            #expect(changed > 40, "\(effect): \(changed) pixels show it")
        }
    }
}
