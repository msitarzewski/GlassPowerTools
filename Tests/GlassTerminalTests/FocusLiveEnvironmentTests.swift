import Foundation
import CoreGraphics
import Testing
import simd
@testable import GlassTerminal

/// Focus Mode's live environments (the owner, 2026-12-17: "let's experiment with this type of
/// system for GTP focus modes"; "One of each", "Time only"): Contours' rings on the room and
/// Aurora's curtains, how they move with time, what Reduce Motion holds, and how the space opens.
///
/// Off the main actor, as all it tests is (see `FocusRoomEffectTests`).
@Suite("Focus Mode's live environments")
nonisolated struct FocusLiveEnvironmentTests {

    // MARK: - How the space opens

    @Test("Contours opens with the room shown through; the rest as before")
    func immersion() {
        let contours = FocusBuiltInEnvironment.contours.id
        #expect(FocusImmersion.choice(environmentID: contours, opensImmersed: false, tryingOut: false) == .roomShownThrough)
        #expect(FocusImmersion.choice(environmentID: contours, opensImmersed: true, tryingOut: false) == .roomShownThrough)
        // Try Out is for a 3D room, which opens all the way round whatever was chosen before.
        #expect(FocusImmersion.choice(environmentID: contours, opensImmersed: false, tryingOut: true) == .allTheWay)
        let aurora = FocusBuiltInEnvironment.aurora.id
        #expect(FocusImmersion.choice(environmentID: aurora, opensImmersed: false, tryingOut: false) == .partway)
        #expect(FocusImmersion.choice(environmentID: aurora, opensImmersed: true, tryingOut: false) == .allTheWay)
        #expect(FocusImmersion.choice(environmentID: "file:Loft.usdz", opensImmersed: false, tryingOut: false) == .partway)
    }

    @Test("Contours, Paint, Stained Glass and Wireframe are drawn on the room; Aurora is Night Sky's sky, Contours has none")
    func builtIns() {
        #expect(FocusBuiltInEnvironment.allCases.filter(\.drawsOnTheRoom) == [.contours, .paint, .stainedGlass, .wireframe])
        #expect(FocusBuiltInEnvironment.aurora.skyArt == .nightSky)
        #expect(FocusBuiltInEnvironment.contours.skyArt == .dimmed)
        #expect(FocusEnvironmentArt.sky(.contours, width: 64) == nil)
        #expect(FocusEnvironmentArt.skyPixels(.aurora, width: 256) == FocusEnvironmentArt.skyPixels(.nightSky, width: 256))
        #expect(FocusBuiltInEnvironment(id: "builtin.contours") == .contours)
        #expect(FocusBuiltInEnvironment(id: "builtin.aurora") == .aurora)
    }

    // MARK: - Contours

    @Test("A point's place in the rings is its distance from the centre")
    func ringCoordinates() {
        let center = SIMD3<Float>(0.3, 1.4, -0.2)
        let turn = FocusContours.spacing * Float(FocusContours.ringsPerTurn)
        let ahead = FocusContours.coordinate(of: center + [0, 0, -turn], center: center)
        #expect(abs(ahead.y - 1) < 1e-5)
        #expect(ahead.x == 0.5)
        let oneRing = FocusContours.coordinate(of: center + [FocusContours.spacing, 0, 0], center: center)
        #expect(abs(oneRing.y - 1 / Float(FocusContours.ringsPerTurn)) < 1e-5)
        // Up, down or sideways: the same distance, the same ring.
        let up = FocusContours.coordinate(of: center + [0, 0.9, 0], center: center)
        let left = FocusContours.coordinate(of: center + [-0.9, 0, 0], center: center)
        #expect(abs(up.y - left.y) < 1e-6)
    }

    @Test("The rings move outward at their speed, and Reduce Motion holds them")
    func ringsMoveOutward() {
        let center = SIMD3<Float>(0, 1.5, 0)
        func sampled(distance: Float, at seconds: Double) -> Float {
            // Where in the texture a point this far out is drawn from: RealityKit moves the texture by
            // the offset, so its coordinate less the offset (the simulator, 2026-12-17).
            let v = FocusContours.coordinate(of: center + [distance, 0, 0], center: center).y - FocusContours.scroll(at: seconds)
            return v - v.rounded(.down)
        }
        for seconds in [0.0, 1.5, 7, 48, 600] {
            let scroll = FocusContours.scroll(at: seconds)
            #expect(scroll >= 0 && scroll < 1)
            // What was drawn 1 m out at the start is drawn further out now, by speed × time.
            let then = sampled(distance: 1, at: 0)
            let now = sampled(distance: 1 + FocusContours.speed * Float(seconds), at: seconds)
            let apart = abs(then - now)
            #expect(min(apart, 1 - apart) < 1e-3, "after \(seconds) s the ring is \(apart) of a turn off")
            #expect(FocusContours.scroll(at: seconds, reduceMotion: true) == 0)
        }
        // And not the other way: inward would put it at 1 − speed × time.
        let inward = sampled(distance: 1 - FocusContours.speed * 3, at: 3), then = sampled(distance: 1, at: 0)
        #expect(abs(inward - then) > 0.01)
    }

    @Test("A ring is a bright line with a glow, dark at its band's ends")
    func ringGlow() {
        #expect(FocusContours.glow(0.5) > 0.99)
        #expect(FocusContours.glow(0) < 0.01)
        #expect(FocusContours.glow(1) < 0.01)
        var last = FocusContours.glow(0.5)
        for phase in stride(from: 0.5, through: 1, by: 0.01) {
            let glow = FocusContours.glow(phase)
            #expect(glow <= last + 1e-12)
            last = glow
        }
        // The glow: 2 cm from the line, past its sharp core, still a soft halo.
        let twoCentimetres = FocusContours.glow(0.5 + 0.02 / Double(FocusContours.spacing))
        #expect(twoCentimetres > 0.1 && twoCentimetres < 0.5, "\(twoCentimetres)")
    }

    @Test("The rings' texture: a line in each ring's middle, its own colour, clear between, premultiplied")
    func ringTexture() {
        let width = 4, rows = FocusContours.rowsPerRing
        let pixels = FocusContours.texturePixels(width: width)
        #expect(pixels.count == width * rows * FocusContours.ringsPerTurn * 4)
        func pixel(_ row: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
            let index = row * width * 4
            return (pixels[index], pixels[index + 1], pixels[index + 2], pixels[index + 3])
        }
        var middles: [(UInt8, UInt8, UInt8)] = []
        for ring in 0..<FocusContours.ringsPerTurn {
            let middle = pixel(ring * rows + rows / 2), edge = pixel(ring * rows)
            #expect(middle.a > 240)
            #expect(edge.a < 3)
            middles.append((middle.r, middle.g, middle.b))
        }
        // Premultiplied: no colour brighter than its alpha, which shows in the faint glow and the
        // clear between, where a plain colour would stand far above it.
        let brighter = (0..<(rows * FocusContours.ringsPerTurn)).filter { row in
            let p = pixel(row)
            return p.r > p.a || p.g > p.a || p.b > p.a
        }
        #expect(brighter.isEmpty, "\(brighter.count) rows have colour brighter than their alpha")
        for ring in 0..<middles.count {
            let next = middles[(ring + 1) % middles.count]
            #expect(middles[ring] != next, "ring \(ring) and the next are the same colour")
        }
    }

    @Test("A long triangle is cut until no edge is longer than the limit, with no crack and the same facing")
    func subdivision() {
        // A metre square on the floor, facing up.
        let square: [SIMD3<Float>] = [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]]
        let result = FocusContours.subdivide(positions: square, indices: [0, 2, 1, 0, 3, 2], longest: 0.12)
        #expect(result.indices.count % 3 == 0)
        var area: Float = 0
        var uses: [UInt64: Int] = [:]
        for start in stride(from: 0, to: result.indices.count, by: 3) {
            let corners = (0..<3).map { result.indices[start + $0] }
            let a = result.positions[Int(corners[0])], b = result.positions[Int(corners[1])], c = result.positions[Int(corners[2])]
            let normal = simd_cross(b - a, c - a)
            area += simd_length(normal) / 2
            #expect(normal.y > 0, "a triangle turned over")
            for (p, q) in [(corners[0], corners[1]), (corners[1], corners[2]), (corners[2], corners[0])] {
                #expect(simd_distance(result.positions[Int(p)], result.positions[Int(q)]) <= 0.12 + 1e-5)
                uses[UInt64(min(p, q)) << 32 | UInt64(max(p, q)), default: 0] += 1
            }
        }
        #expect(abs(area - 1) < 1e-4)
        // An edge inside the square is shared by two triangles; only the square's own edge by one.
        for (key, count) in uses {
            let p = result.positions[Int(key >> 32)], q = result.positions[Int(key & 0xFFFF_FFFF)]
            let onEdge = [p.x, q.x].allSatisfy { $0 == 0 } || [p.x, q.x].allSatisfy { $0 == 1 }
                || [p.z, q.z].allSatisfy { $0 == 0 } || [p.z, q.z].allSatisfy { $0 == 1 }
            #expect(count == (onEdge ? 1 : 2), "an edge used \(count) times: a crack")
        }
        // Small enough already: left as it is.
        let small: [SIMD3<Float>] = [[0, 0, 0], [0.05, 0, 0], [0, 0, 0.05]]
        let kept = FocusContours.subdivide(positions: small, indices: [0, 2, 1], longest: 0.12)
        #expect(kept.positions == small && kept.indices == [0, 2, 1])
    }

    @Test("A triangle with one or two long edges is cut along those only, keeping its facing and area")
    func subdivisionOfLongEdges() {
        // Facing up, each: one long edge (0.2 m, the others 0.11), and two (0.2 and 0.196, the third 0.05). Each is
        // tried from each of its corners, so every way of being long is cut.
        let shapes: [[SIMD3<Float>]] = [
            [[0, 0, 0], [0.2, 0, 0], [0.1, 0, -0.05]],
            [[0, 0, 0], [0.2, 0, 0], [0.19, 0, -0.05]],
        ]
        for (shape, corners) in shapes.enumerated() {
            let original = simd_cross(corners[1] - corners[0], corners[2] - corners[0])
            #expect(original.y > 0)
            for rotation in [[0, 1, 2], [1, 2, 0], [2, 0, 1]] as [[UInt32]] {
                let cut = FocusContours.subdivide(positions: corners, indices: rotation, longest: 0.12, passes: 1)
                #expect(cut.indices.count == (shape == 0 ? 6 : 9), "shape \(shape) from \(rotation[0])")
                var area: Float = 0
                for start in stride(from: 0, to: cut.indices.count, by: 3) {
                    let a = cut.positions[Int(cut.indices[start])], b = cut.positions[Int(cut.indices[start + 1])]
                    let c = cut.positions[Int(cut.indices[start + 2])]
                    let normal = simd_cross(b - a, c - a)
                    #expect(normal.y > 0, "shape \(shape) from \(rotation[0]): a triangle turned over")
                    area += simd_length(normal) / 2
                }
                #expect(abs(area - simd_length(original) / 2) < 1e-6, "shape \(shape) from \(rotation[0])")
            }
        }
    }

    @Test("The simulator's stand-in room is around the person and cut small")
    func standInRoom() {
        let room = FocusContours.standInRoom()
        let low = room.positions.reduce(SIMD3<Float>(repeating: .infinity)) { simd_min($0, $1) }
        let high = room.positions.reduce(SIMD3<Float>(repeating: -.infinity)) { simd_max($0, $1) }
        #expect(low.x < -1 && high.x > 1 && low.z < -1 && high.z > 1 && low.y == 0 && high.y > 2)
        let small = FocusContours.subdivide(positions: room.positions, indices: room.indices)
        for start in stride(from: 0, to: small.indices.count, by: 3) {
            let a = small.positions[Int(small.indices[start])], b = small.positions[Int(small.indices[start + 1])]
            #expect(simd_distance(a, b) <= FocusContours.longestEdge + 1e-5)
        }
    }

    // MARK: - Aurora

    @Test("Each curtain drifts and breathes with time, within its strengths; Reduce Motion holds it")
    func curtainMotion() {
        for curtain in FocusAurora.curtains {
            #expect(FocusAurora.motion(curtain, at: 0).yaw == 0)
            // A whole sway later, only the drift is left.
            let swayed = FocusAurora.motion(curtain, at: curtain.swayPeriod)
            let drifted = curtain.drift * curtain.swayPeriod / 60 * .pi / 180
            #expect(abs(Double(swayed.yaw) - drifted) < 1e-4)
            var lowest = Float.infinity, highest = -Float.infinity
            for step in 0..<400 {
                let strength = FocusAurora.motion(curtain, at: Double(step) * 0.25).strength
                lowest = min(lowest, strength); highest = max(highest, strength)
                let held = FocusAurora.motion(curtain, at: Double(step) * 0.25, reduceMotion: true)
                #expect(held.yaw == 0 && held.strength == FocusAurora.brightest)
            }
            #expect(lowest >= FocusAurora.faintest - 1e-6 && highest <= FocusAurora.brightest + 1e-6)
            #expect(highest - lowest > 0.3, "it doesn't breathe")
        }
        #expect(Set(FocusAurora.curtains.map { $0.drift > 0 }).count == 2, "the curtains drift the same way")
    }

    @Test("The curtains light the sky, not the ground, brightest about their centres")
    func curtainLight() {
        for curtain in FocusAurora.curtains {
            for longitude in stride(from: -180.0, through: 180, by: 7.5) {
                #expect(FocusAurora.light(curtain, longitude: longitude, altitude: 0).1 == 0)
                #expect(FocusAurora.light(curtain, longitude: longitude, altitude: -20).1 == 0)
            }
            func light(around longitude: Double) -> Double {
                var total = 0.0
                for degrees in stride(from: longitude - 30, through: longitude + 30, by: 1) {
                    for altitude in stride(from: 8.0, through: 50, by: 2) {
                        total += FocusAurora.light(curtain, longitude: degrees, altitude: altitude).1
                    }
                }
                return total
            }
            let centre = light(around: curtain.center), opposite = light(around: curtain.center + 180)
            #expect(centre > opposite * 2, "centre \(centre), opposite \(opposite)")
            // Straight behind is one direction, 180° or −180°: the same light, so no seam where the picture
            // meets itself.
            for altitude in stride(from: 4.0, through: 70, by: 1) {
                let left = FocusAurora.light(curtain, longitude: -180, altitude: altitude).1
                let right = FocusAurora.light(curtain, longitude: 180, altitude: altitude).1
                #expect(abs(left - right) < 1e-9, "at \(altitude)°: \(left) and \(right)")
            }
        }
    }

    @Test("A curtain's picture meets itself behind the person and is clear below the horizon")
    func curtainPicture() {
        let width = 512, height = 256
        for curtain in FocusAurora.curtains {
            let pixels = FocusAurora.pixels(curtain, width: width)
            #expect(pixels.count == width * height * 4)
            var seam = 0, across = 0, lit = 0
            for y in 0..<height {
                let left = (y * width) * 4 + 3, right = (y * width + width - 1) * 4 + 3
                let middle = (y * width + width / 2) * 4 + 3
                seam += abs(Int(pixels[left]) - Int(pixels[right]))
                across += abs(Int(pixels[middle]) - Int(pixels[middle + 4]))
                if y >= height / 2 {
                    #expect((0..<width).allSatisfy { pixels[(y * width + $0) * 4 + 3] == 0 })
                } else {
                    lit += (0..<width).filter { pixels[(y * width + $0) * 4 + 3] > 40 }.count
                }
            }
            #expect(seam <= across * 3 + height, "seam \(seam), across \(across)")
            #expect(lit > width * 4)
        }
    }

    @Test("Aurora's and Contours' previews show their lights")
    func previews() throws {
        let width = 120
        func pixels(_ environment: FocusBuiltInEnvironment) throws -> [UInt8] {
            let image = try #require(FocusEnvironmentArt.preview(environment, width: width))
            let data = try #require(image.dataProvider?.data as Data?)
            return [UInt8](data)
        }
        let aurora = try pixels(.aurora), night = try pixels(.nightSky)
        // Greener than Night Sky somewhere above the horizon.
        let greener = stride(from: 0, to: aurora.count, by: 4).filter { Int(aurora[$0 + 1]) - Int(night[$0 + 1]) > 40 }.count
        #expect(greener > 50)
        let contours = try pixels(.contours), dimmed = try pixels(.dimmed)
        let rings = stride(from: 0, to: contours.count, by: 4).filter { Int(contours[$0 + 2]) - Int(dimmed[$0 + 2]) > 60 }.count
        #expect(rings > 50)
    }
}
