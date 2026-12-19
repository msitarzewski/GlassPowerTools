//
//  FocusLiveEnvironments.swift
//  Glass Power Tools — GlassTerminal
//
//  Focus Mode's live environments (the owner, 2026-12-17, after a visualizer's room effects on
//  Vision Pro: "let's experiment with this type of system for GTP focus modes, to!"; his choices,
//  "One of each" and "Time only"):
//
//  - Contours: rings of light at equal distances from where the person's head was as Focus Mode
//    opened, drawn on their own room's walls, floor and furniture as visionOS senses them, and
//    moving slowly outward. The room shows through, dimmed.
//  - Aurora: Night Sky with northern lights, two curtains that drift slowly round and breathe.
//
//  Only time moves them, and Reduce Motion holds them still. The arithmetic is here, pure, the same
//  on every device and in tests; the RealityKit side is `FocusLiveScenes.swift`.
//

import Foundation
import simd

/// How Focus Mode's space opens: partway, the Digital Crown dialling it in, as it always did; all
/// the way round (Open Immersed, or Try Out); or with the room shown through, for what is drawn on
/// it or stands in it (Contours, Lava and the rest of `FocusBuiltInEnvironment.Place.room`).
nonisolated enum FocusImmersion: Equatable, Sendable {
    case partway, allTheWay, roomShownThrough

    static func choice(environmentID: String, opensImmersed: Bool, tryingOut: Bool) -> FocusImmersion {
        if !tryingOut, FocusBuiltInEnvironment(id: environmentID)?.showsTheRoom == true { return .roomShownThrough }
        return opensImmersed || tryingOut ? .allTheWay : .partway
    }
}

// MARK: - Contours

nonisolated enum FocusContours {
    /// Metres between rings.
    static let spacing: Float = 0.32
    /// How fast the rings move outward, metres a second: one passes a point every eight seconds.
    static let speed: Float = 0.04
    /// Rings in one turn of the texture, each its own colour, so the colours travel with them.
    static let ringsPerTurn = 6
    /// Texture rows for one ring: a row is about a millimetre and a quarter.
    static let rowsPerRing = 256
    /// The longest edge a triangle of the room keeps: a ring's distance is worked out at the
    /// corners and spread straight across, so a long triangle would draw an arc as a straight line.
    static let longestEdge: Float = 0.12

    /// The rings' colours, outward, one for each ring of a turn.
    static let colors: [FocusEnvironmentArt.Color] = [
        .init(0.30, 0.92, 1.00), .init(0.36, 0.70, 1.00), .init(0.55, 0.52, 1.00),
        .init(0.82, 0.46, 1.00), .init(0.50, 0.62, 1.00), .init(0.30, 1.00, 0.82),
    ]

    /// The texture coordinate a point of the room has: across, the middle (the texture is the same
    /// all the way across); down, its distance from the centre, in turns of the texture.
    static func coordinate(of point: SIMD3<Float>, center: SIMD3<Float>) -> SIMD2<Float> {
        [0.5, simd_distance(point, center) / (spacing * Float(ringsPerTurn))]
    }

    /// How far down the texture is moved at `seconds`: by what the rings have travelled, so a ring
    /// drawn at distance d as it starts is at d + speed × seconds. RealityKit's texture transform
    /// moves the texture by its offset, so a point samples its coordinate less the offset (seen in
    /// the visionOS 27.2 simulator, 2026-12-17: the opposite sign drew the rings moving inward,
    /// each shrinking to a point on the wall ahead). Within one turn, as the texture repeats.
    static func scroll(at seconds: Double, reduceMotion: Bool = false) -> Float {
        guard !reduceMotion else { return 0 }
        let turns = Double(speed) * seconds / Double(spacing * Float(ringsPerTurn))
        return Float(turns - turns.rounded(.down))
    }

    /// How much light is at `phase` through a ring's band, 0…1: a bright line in its middle and a
    /// soft glow either side, nothing at its ends, so a colour changes where nothing shows.
    static func glow(_ phase: Double) -> Double {
        let metres = abs(phase - 0.5) * Double(spacing)
        return min(1, exp(-pow(metres / 0.005, 2)) + 0.38 * exp(-pow(metres / 0.03, 2)))
    }

    /// The texture: `ringsPerTurn` rings down, each its colour times its glow, `width` pixels
    /// across. RGBA, premultiplied by alpha, rows from the top.
    static func texturePixels(width: Int = 4) -> [UInt8] {
        let height = rowsPerRing * ringsPerTurn
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            let ring = y / rowsPerRing
            let phase = (Double(y % rowsPerRing) + 0.5) / Double(rowsPerRing)
            let alpha = glow(phase), color = colors[ring % colors.count]
            for x in 0..<width {
                let index = (y * width + x) * 4
                pixels[index] = byte(color.r * alpha)
                pixels[index + 1] = byte(color.g * alpha)
                pixels[index + 2] = byte(color.b * alpha)
                pixels[index + 3] = byte(alpha)
            }
        }
        return pixels
    }

    /// The room's triangles with every edge longer than `longest` halved, again until none is. An
    /// edge is halved at one new corner for both triangles that share it, so no crack opens.
    /// Gives up after `passes` rounds, as a sensed mesh never needs that many.
    static func subdivide(positions: [SIMD3<Float>], indices: [UInt32], longest: Float = longestEdge,
                          passes: Int = 8) -> (positions: [SIMD3<Float>], indices: [UInt32]) {
        var positions = positions, indices = indices
        let limit = longest * longest
        for _ in 0..<passes {
            var middles: [UInt64: UInt32] = [:]
            func long(_ a: UInt32, _ b: UInt32) -> Bool {
                simd_distance_squared(positions[Int(a)], positions[Int(b)]) > limit
            }
            func middle(_ a: UInt32, _ b: UInt32) -> UInt32 {
                let key = UInt64(min(a, b)) << 32 | UInt64(max(a, b))
                if let found = middles[key] { return found }
                positions.append((positions[Int(a)] + positions[Int(b)]) / 2)
                let made = UInt32(positions.count - 1)
                middles[key] = made
                return made
            }
            var next: [UInt32] = []
            next.reserveCapacity(indices.count)
            var split = false
            for start in stride(from: 0, to: indices.count - 2, by: 3) {
                let a = indices[start], b = indices[start + 1], c = indices[start + 2]
                let ab = long(a, b), bc = long(b, c), ca = long(c, a)
                switch (ab, bc, ca) {
                case (false, false, false):
                    next += [a, b, c]
                case (true, false, false):
                    let m = middle(a, b); next += [a, m, c, m, b, c]
                case (false, true, false):
                    let m = middle(b, c); next += [a, b, m, a, m, c]
                case (false, false, true):
                    let m = middle(c, a); next += [a, b, m, m, b, c]
                case (true, true, false):
                    let m1 = middle(a, b), m2 = middle(b, c); next += [a, m1, c, m1, b, m2, m1, m2, c]
                case (false, true, true):
                    let m1 = middle(b, c), m2 = middle(c, a); next += [a, b, m1, a, m1, m2, m2, m1, c]
                case (true, false, true):
                    let m1 = middle(a, b), m2 = middle(c, a); next += [a, m1, m2, m1, b, c, m2, m1, c]
                case (true, true, true):
                    let m1 = middle(a, b), m2 = middle(b, c), m3 = middle(c, a)
                    next += [a, m1, m3, m1, b, m2, m3, m2, c, m1, m2, m3]
                }
                if ab || bc || ca { split = true }
            }
            indices = next
            if !split { break }
        }
        return (positions, indices)
    }

    /// A room to draw on in the simulator, which senses none: a floor, four walls and a ceiling,
    /// a table ahead and a seat to the left, each face a few large triangles as a sensed wall may
    /// be. The person stands at the origin, facing −Z. Never used on a Vision Pro.
    static func standInRoom() -> (positions: [SIMD3<Float>], indices: [UInt32]) {
        var positions: [SIMD3<Float>] = [], indices: [UInt32] = []
        /// A box's faces, inward or outward.
        func box(_ low: SIMD3<Float>, _ high: SIMD3<Float>, skipBottom: Bool) {
            let corners: [SIMD3<Float>] = [
                [low.x, low.y, low.z], [high.x, low.y, low.z], [high.x, low.y, high.z], [low.x, low.y, high.z],
                [low.x, high.y, low.z], [high.x, high.y, low.z], [high.x, high.y, high.z], [low.x, high.y, high.z],
            ]
            let base = UInt32(positions.count)
            positions += corners
            var faces: [[UInt32]] = [[4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
            if !skipBottom { faces.append([0, 3, 2, 1]) }
            for face in faces {
                indices += [face[0], face[1], face[2], face[0], face[2], face[3]].map { $0 + base }
            }
        }
        box([-2.4, 0, -3.2], [2.6, 2.7, 2.2], skipBottom: false)
        box([-0.7, 0, -1.9], [0.7, 0.74, -1.1], skipBottom: true)
        box([-2.3, 0, -1.2], [-1.5, 0.45, 0.6], skipBottom: true)
        return (positions, indices)
    }

    private static func byte(_ value: Double) -> UInt8 {
        UInt8(max(0, min(255, (value * 255).rounded())))
    }
}

// MARK: - Aurora

nonisolated enum FocusAurora {
    /// One curtain of light, drawn on its own sphere inside the sky.
    struct Curtain: Sendable {
        /// Its seed, for the shape of its lower edge and its rays.
        let seed: UInt64
        /// Where it is brightest as it opens, degrees from straight ahead, positive to the right.
        let center: Double
        /// How fast it drifts round, degrees a minute (positive to the left, as RealityKit turns).
        let drift: Double
        /// How far and how slowly it sways either side of its drift: degrees, seconds.
        let sway: Double, swayPeriod: Double
        /// How slowly it brightens and fades, seconds, and where in that it starts.
        let breathPeriod: Double, breathPhase: Double
        /// How far the sphere it is drawn on stands, metres: inside the sky's 900.
        let radius: Float
    }

    static let curtains: [Curtain] = [
        Curtain(seed: 0x6175_726F_7261_31, center: -30, drift: 1.2, sway: 4, swayPeriod: 47,
                breathPeriod: 23, breathPhase: 0, radius: 800),
        Curtain(seed: 0x6175_726F_7261_32, center: 45, drift: -0.8, sway: 3, swayPeriod: 61,
                breathPeriod: 31, breathPhase: 0.4, radius: 700),
    ]

    /// The lowest a curtain's strength goes as it breathes, and the highest.
    static let faintest: Float = 0.55, brightest: Float = 1

    /// A curtain's turn about the vertical, radians, and its strength, at `seconds`; with Reduce
    /// Motion, still at its start, at full strength.
    static func motion(_ curtain: Curtain, at seconds: Double, reduceMotion: Bool = false) -> (yaw: Float, strength: Float) {
        guard !reduceMotion else { return (0, brightest) }
        let degrees = curtain.drift * seconds / 60 + curtain.sway * sin(2 * .pi * seconds / curtain.swayPeriod)
        let breath = 0.5 + 0.5 * sin(2 * .pi * (seconds / curtain.breathPeriod + curtain.breathPhase))
        return (Float(degrees * .pi / 180), faintest + (brightest - faintest) * Float(breath))
    }

    /// The curtain's light toward a direction: `longitude` degrees from straight ahead, positive to
    /// the right; `altitude` degrees above the horizon. Its colour, and how much of it there is, 0…1.
    static func light(_ curtain: Curtain, longitude: Double, altitude: Double) -> (FocusEnvironmentArt.Color, Double) {
        let shape = Shape(curtain)
        return shape.light(column: shape.column(longitude), altitude: altitude)
    }

    /// The curtain as a picture around the person, `width` wide and half as tall, laid out as the
    /// sky is (`FocusEnvironmentArt`): longitude across, ahead in the middle. RGBA, premultiplied
    /// by alpha, rows from the top.
    static func pixels(_ curtain: Curtain, width: Int) -> [UInt8] {
        let height = width / 2
        let shape = Shape(curtain)
        let columns = (0..<width).map { shape.column((Double($0) + 0.5) / Double(width) * 360 - 180) }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBufferPointer { buffer in
            // Nothing below the horizon: the rows stop there.
            for y in 0..<(height / 2) {
                let altitude = 90 - (Double(y) + 0.5) / Double(height) * 180
                for x in 0..<width {
                    let (color, alpha) = shape.light(column: columns[x], altitude: altitude)
                    guard alpha > 0.002 else { continue }
                    let index = (y * width + x) * 4
                    buffer[index] = byte(color.r * alpha)
                    buffer[index + 1] = byte(color.g * alpha)
                    buffer[index + 2] = byte(color.b * alpha)
                    buffer[index + 3] = byte(alpha)
                }
            }
        }
        return pixels
    }

    /// What doesn't change up a column: where the curtain's lower edge is, how tall it reaches,
    /// how strong it is there.
    struct Column {
        let edge: Double, height: Double, strength: Double
    }

    /// A curtain's shape from its seed. Every wave is a whole number of times round, so the picture
    /// meets itself behind the person without a seam.
    private struct Shape {
        let curtain: Curtain
        let phases: [Double]

        init(_ curtain: Curtain) {
            self.curtain = curtain
            var random = SplitMix64(seed: curtain.seed)
            phases = (0..<8).map { _ in random.unit() * 2 * .pi }
        }

        func column(_ longitude: Double) -> Column {
            let a = longitude * .pi / 180
            let edge = 15 + 5 * sin(2 * a + phases[0]) + 2.5 * sin(5 * a + phases[1]) + 1.2 * sin(11 * a + phases[2])
            let height = 22 + 8 * sin(3 * a + phases[3])
            // Brightest about its centre, never quite gone elsewhere.
            var apart = (longitude - curtain.center).truncatingRemainder(dividingBy: 360)
            if apart > 180 { apart -= 360 } else if apart < -180 { apart += 360 }
            let reach = 0.18 + 0.82 * exp(-pow(apart / 75, 2))
            // Rays: thin bright folds up the curtain.
            let rays = 0.5 + 0.5 * sin(37 * a + phases[4] + 1.6 * sin(9 * a + phases[5]))
            let folds = 0.65 + 0.35 * sin(17 * a + phases[6])
            return Column(edge: edge, height: height, strength: reach * (0.35 + 0.65 * pow(rays, 2.2)) * folds)
        }

        func light(column: Column, altitude: Double) -> (FocusEnvironmentArt.Color, Double) {
            let above = altitude - column.edge
            let rise = above < 0 ? exp(-pow(above / 1.6, 2)) : exp(-above / column.height)
            // Fades out toward the horizon, so it never reaches the ground.
            let horizon = smooth((altitude - 3) / 6)
            let alpha = min(1, 0.95 * column.strength * rise * horizon)
            // Green low down, through teal, to violet at the top.
            let t = max(0, above) / (column.height * 1.4)
            let green = FocusEnvironmentArt.Color(0.30, 1.00, 0.56), teal = FocusEnvironmentArt.Color(0.22, 0.80, 0.86)
            let violet = FocusEnvironmentArt.Color(0.62, 0.34, 0.92)
            let color = t < 0.5 ? FocusEnvironmentArt.Color.mix(green, teal, smooth(t * 2))
                : FocusEnvironmentArt.Color.mix(teal, violet, smooth((t - 0.5) * 2))
            return (color, alpha)
        }

        private func smooth(_ t: Double) -> Double {
            let c = min(1, max(0, t))
            return c * c * (3 - 2 * c)
        }
    }

    private static func byte(_ value: Double) -> UInt8 {
        UInt8(max(0, min(255, (value * 255).rounded())))
    }
}
