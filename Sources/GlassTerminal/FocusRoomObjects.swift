//
//  FocusRoomObjects.swift
//  Glass Power Tools — GlassTerminal
//
//  Focus Mode's things that stand in the person's room, which shows through, dimmed (the owner,
//  2026-12-18, of the visualizer's list Contours came from: "Let's add the rest of the list"):
//
//  - Lava: glowing blobs rising and sinking slowly either side, stretching as they go, as in a lava lamp.
//  - Quicksilver: a ball of liquid metal floating to the right, its surface always moving, mirroring
//    the room, with droplets circling it.
//  - Anemone: a neon sea anemone standing on the floor ahead, its tentacles swaying in a current.
//  - Bubbles: soap bubbles rising round the person, catching colours, gone at the top.
//
//  Each is placed by where the person's head was and faced as Focus Mode opened
//  (`FocusHeadPlace`), clear of their windows (`FocusWindowsAhead`), and moved by time alone; Reduce
//  Motion holds it still. Pure, the same on every device and in tests; the RealityKit side is
//  `FocusEffectScenes.swift`.
//

import Foundation
import simd

// MARK: - Clear of the windows

/// Where the person's windows are, which nothing standing in the room comes in front of: ahead of where
/// they stood and faced as Focus Mode opened, 40° either side, from 24° below their eyes to 24° above,
/// nearer than 3 m. Placed ahead, Lava's blobs and the Quicksilver ball came between the person and
/// their terminal and hid its text (the simulator, 2026-12-18).
nonisolated enum FocusWindowsAhead {
    static let across: Float = 40, below: Float = 24, above: Float = 24, reach: Float = 3

    /// Whether a ball `radius` across at `point` comes in front of the windows.
    static func blocks(_ point: SIMD3<Float>, radius: Float = 0, head: FocusHeadPlace) -> Bool {
        let offset = point - head.position
        let ahead = simd_dot(offset, head.ahead), side = simd_dot(offset, head.right)
        let distance = (ahead * ahead + side * side).squareRoot()
        guard ahead > -radius, distance - radius < reach else { return false }
        let widen = distance > radius ? asin(radius / distance) * 180 / .pi : 90
        let bearing = atan2(abs(side), ahead) * 180 / .pi
        let elevation = atan2(offset.y, distance) * 180 / .pi
        return bearing - widen < across && elevation + widen > -below && elevation - widen < above
    }
}

// MARK: - A wobbling ball

/// A wave over a ball's surface: how far it pushes out, along which axis, how many times across,
/// and how fast it moves.
nonisolated struct FocusWobble: Sendable {
    let axis: SIMD3<Float>
    let waves: Float
    let speed: Float
    let amount: Float
    let phase: Float

    /// `count` waves from `seed`, the largest `amount` of the radius, the rest smaller and faster.
    static func waves(seed: UInt64, count: Int, amount: Float, speed: Float) -> [FocusWobble] {
        var random = SplitMix64(seed: seed)
        return (0..<count).map { index in
            let z = Float(random.unit() * 2 - 1), angle = Float(random.unit() * 2 * .pi)
            let ring = (1 - z * z).squareRoot()
            let scale = 1 / Float(index + 1)
            return FocusWobble(axis: [ring * cos(angle), z, ring * sin(angle)], waves: 2 + Float(index) * 1.3,
                               speed: speed * (0.7 + 0.6 * Float(random.unit())) * (1 + 0.4 * Float(index)),
                               amount: amount * scale, phase: Float(random.unit() * 2 * .pi))
        }
    }
}

nonisolated enum FocusBall {
    /// A ball's mesh before it wobbles: unit directions from its middle, texture coordinates, and
    /// its triangles; and for each corner, the one it is the same point as (the seam's two edges,
    /// each pole's ring), so its normals are worked out once for both.
    struct Shape: Sendable {
        let directions: [SIMD3<Float>]
        let coordinates: [SIMD2<Float>]
        let indices: [UInt32]
        let same: [Int]
    }

    /// `rings` from pole to pole and `segments` round.
    static func shape(rings: Int, segments: Int) -> Shape {
        var directions: [SIMD3<Float>] = [], coordinates: [SIMD2<Float>] = [], same: [Int] = []
        for ring in 0...rings {
            let polar = Float(ring) / Float(rings) * .pi
            for segment in 0...segments {
                let around = Float(segment) / Float(segments) * 2 * .pi
                directions.append([sin(polar) * cos(around), cos(polar), sin(polar) * sin(around)])
                coordinates.append([Float(segment) / Float(segments), Float(ring) / Float(rings)])
                let first = ring * (segments + 1)
                same.append(ring == 0 ? 0 : ring == rings ? first : segment == segments ? first : first + segment)
            }
        }
        var indices: [UInt32] = []
        for ring in 0..<rings {
            for segment in 0..<segments {
                let a = UInt32(ring * (segments + 1) + segment), b = a + UInt32(segments + 1)
                indices += [a, a + 1, b, a + 1, b + 1, b]
            }
        }
        return Shape(directions: directions, coordinates: coordinates, indices: indices, same: same)
    }

    /// How far out a direction of the ball is at `seconds`, as a part of its radius.
    static func reach(_ direction: SIMD3<Float>, waves: [FocusWobble], at seconds: Float) -> Float {
        var reach: Float = 1
        for wave in waves {
            reach += wave.amount * sin(wave.waves * simd_dot(direction, wave.axis) + wave.speed * seconds + wave.phase)
        }
        return reach
    }

    /// The ball's corners at `seconds`, `radius` metres, stretched `stretch` up and narrowed to keep
    /// its volume, and their normals.
    static func corners(_ shape: Shape, radius: Float, stretch: Float = 1, waves: [FocusWobble],
                        at seconds: Float) -> (positions: [SIMD3<Float>], normals: [SIMD3<Float>]) {
        let narrow = 1 / stretch.squareRoot()
        let scale = SIMD3<Float>(narrow, stretch, narrow) * radius
        let positions = shape.directions.map { $0 * reach($0, waves: waves, at: seconds) * scale }
        return (positions, normals(positions: positions, indices: shape.indices, same: shape.same))
    }

    /// Each corner's normal: the normals of the triangles round it added, a corner that is the same
    /// point as another sharing their sum, made unit length.
    static func normals(positions: [SIMD3<Float>], indices: [UInt32], same: [Int]) -> [SIMD3<Float>] {
        var sums = [SIMD3<Float>](repeating: .zero, count: positions.count)
        for start in stride(from: 0, to: indices.count - 2, by: 3) {
            let a = Int(indices[start]), b = Int(indices[start + 1]), c = Int(indices[start + 2])
            let face = simd_cross(positions[b] - positions[a], positions[c] - positions[a])
            sums[same[a]] += face
            sums[same[b]] += face
            sums[same[c]] += face
        }
        return (0..<positions.count).map { index in
            let sum = sums[same[index]]
            let length = simd_length(sum)
            return length > 0 ? sum / length : simd_normalize(positions[index] + SIMD3<Float>(0, 0.0001, 0))
        }
    }
}

// MARK: - Lava

nonisolated enum FocusLava {
    struct Blob: Sendable {
        /// Where it rises and sinks: metres ahead of the head and to its right; the lowest and highest
        /// its middle goes, above the floor.
        let forward: Float, side: Float, low: Float, high: Float
        /// Seconds for one rise and sink, and where in it it starts.
        let period: Double, phase: Double
        let radius: Float
        let color: FocusEnvironmentArt.Color
        let waves: [FocusWobble]
    }

    static let colors: [FocusEnvironmentArt.Color] = [
        .init(1.00, 0.32, 0.08), .init(1.00, 0.18, 0.32), .init(1.00, 0.52, 0.10), .init(0.92, 0.14, 0.56),
        .init(1.00, 0.40, 0.20),
    ]

    static let blobs: [Blob] = {
        var random = SplitMix64(seed: 0x6C61_7661)
        return (0..<9).map { index in
            let low = Float(0.25 + 0.45 * random.unit())
            // Beside the person, either side in turn, clear of their windows (`FocusWindowsAhead`).
            let bearing = Float(56 + 62 * random.unit()) * (index % 2 == 0 ? 1 : -1) * .pi / 180
            let distance = Float(1.3 + 1.0 * random.unit())
            return Blob(forward: cos(bearing) * distance, side: sin(bearing) * distance,
                        low: low, high: low + Float(1.0 + 0.8 * random.unit()),
                        period: 30 + 34 * random.unit(), phase: random.unit(),
                        radius: Float(0.07 + 0.10 * random.unit()), color: colors[index % colors.count],
                        waves: FocusWobble.waves(seed: 0x626C_6F62 &+ UInt64(index), count: 3, amount: 0.09, speed: 0.9))
        }
    }()

    /// Where a blob is at `seconds`, and how far it is stretched up: most while it moves fastest,
    /// squat as it turns at the top and bottom. Still where it starts under Reduce Motion.
    static func place(_ blob: Blob, at seconds: Double, head: FocusHeadPlace,
                      reduceMotion: Bool = false) -> (position: SIMD3<Float>, stretch: Float) {
        let t = reduceMotion ? 0 : seconds
        let angle = 2 * .pi * (t / blob.period + blob.phase)
        let rise = Float(0.5 - 0.5 * cos(angle))
        let height = blob.low + (blob.high - blob.low) * rise
        let sway = Float(sin(2 * .pi * t / (blob.period * 0.73) + blob.phase * 5))
        let position = head.point(forward: blob.forward + 0.05 * sway, side: blob.side + 0.08 * sway, height: height)
        return (position, 0.88 + 0.42 * Float(abs(sin(angle))))
    }
}

// MARK: - Quicksilver

nonisolated enum FocusQuicksilver {
    static let radius: Float = 0.24
    /// Its bearing from ahead, degrees, to the right, clear of the windows with its droplets
    /// (`FocusWindowsAhead`); metres from the head, and below its height.
    static let bearing: Float = 66, distance: Float = 1.6, below: Float = 0.18
    static let waves = FocusWobble.waves(seed: 0x7175_6963_6B, count: 4, amount: 0.045, speed: 1.1)

    struct Droplet: Sendable {
        let radius: Float
        /// How far from the ball's middle it circles, seconds a turn, and the tilt of its circle.
        let orbit: Float, period: Double, tilt: Float, phase: Double
        let waves: [FocusWobble]
    }

    static let droplets: [Droplet] = (0..<3).map { index in
        Droplet(radius: [0.045, 0.032, 0.026][index], orbit: [0.42, 0.34, 0.48][index], period: [19, 13, 27][index],
                tilt: [0.35, -0.5, 0.15][index], phase: [0, 0.4, 0.75][index],
                waves: FocusWobble.waves(seed: 0x6472_6F70 &+ UInt64(index), count: 2, amount: 0.08, speed: 1.6))
    }

    /// The ball's middle at `seconds`: bobbing and drifting a little about its place.
    static func center(at seconds: Double, head: FocusHeadPlace, reduceMotion: Bool = false) -> SIMD3<Float> {
        let t = reduceMotion ? 0 : seconds
        let bob = Float(0.05 * sin(2 * .pi * t / 7.3)), drift = Float(0.08 * sin(2 * .pi * t / 23))
        let turn = bearing * .pi / 180
        return head.point(forward: cos(turn) * distance + 0.4 * drift, side: sin(turn) * distance + drift,
                          height: head.position.y - below + bob)
    }

    /// A droplet's middle at `seconds`, circling the ball.
    static func droplet(_ droplet: Droplet, at seconds: Double, head: FocusHeadPlace,
                        reduceMotion: Bool = false) -> SIMD3<Float> {
        let t = reduceMotion ? 0 : seconds
        let angle = Float(2 * .pi * (t / droplet.period + droplet.phase))
        let flat = SIMD3<Float>(cos(angle), 0, sin(angle)) * droplet.orbit
        let tilted = SIMD3<Float>(flat.x, flat.x * sin(droplet.tilt), flat.z * cos(droplet.tilt))
        return center(at: seconds, head: head, reduceMotion: reduceMotion) + head.right * tilted.x
            + SIMD3<Float>(0, tilted.y, 0) - head.ahead * tilted.z
    }
}

// MARK: - Anemone

nonisolated enum FocusAnemone {
    struct Tentacle: Sendable {
        /// Where round the crown it leaves, radians; how far it leans out from straight up, radians;
        /// its length, metres; how far it curls over along its length, radians; its own sway's phase.
        let around: Float, lean: Float, length: Float, curl: Float, phase: Float
    }

    /// Metres ahead of the head its foot stands; the stalk's height and the crown's radius.
    static let forward: Float = 1.4, stalkHeight: Float = 0.42, crownRadius: Float = 0.15

    /// How much of its full size it stands, for the person's eyes: every point of it at rest at least 28°
    /// below them, under their windows (`FocusWindowsAhead`) with room to sway; the tips leaning away
    /// from the person are the ones that come up highest in their view. A person seated sees one
    /// smaller: its full height reached up into their terminal.
    static func size(for head: FocusHeadPlace) -> Float {
        let slope = tan(28 * Float.pi / 180)
        // A point `p` (the person toward +Z) at size `s` is low enough when
        // eye − s·p.y ≥ slope·(forward − s·p.z).
        let room = head.position.y - slope * forward
        let need = atRest.map { $0.y - slope * $0.z }.max() ?? 1
        return min(1, max(0.3, room / need))
    }

    /// Every tentacle's centre line at rest, at full size.
    static let atRest: [SIMD3<Float>] = tentacles.flatMap { centerline($0, at: 0, reduceMotion: true) }
    static let footRadius: Float = 0.12
    /// A tentacle's segments along it and sides round it; its thickness at the crown.
    static let segments = 14, sides = 7, thickness: Float = 0.013
    /// Where the stalk ends and the tentacles start along the texture.
    static let crownCoordinate: Float = 0.3

    static let tentacles: [Tentacle] = {
        var random = SplitMix64(seed: 0x616E_656D_6F6E_65)
        return (0..<54).map { index in
            // Two rows: an inner, standing taller, and an outer, leaning further out.
            let inner = index % 3 == 0
            return Tentacle(around: (Float(index) + Float(random.unit()) * 0.6) / 54 * 2 * .pi,
                            lean: inner ? Float(0.15 + 0.25 * random.unit()) : Float(0.55 + 0.35 * random.unit()),
                            length: inner ? Float(0.40 + 0.15 * random.unit()) : Float(0.48 + 0.24 * random.unit()),
                            curl: Float(0.5 + 0.9 * random.unit()), phase: Float(random.unit() * 2 * .pi))
        }
    }()

    /// The current's sway at `seconds`: which way it pushes, and how hard, over a slow swing.
    static func current(at seconds: Double) -> (direction: Float, strength: Float) {
        (Float(0.6 * sin(2 * .pi * seconds / 41)), Float(0.22 + 0.12 * sin(2 * .pi * seconds / 9.7)))
    }

    /// A tentacle's centre line at `seconds`, `segments + 1` points from the crown to its tip, in the
    /// anemone's own space: its foot at the origin, up +Y, the person toward +Z.
    static func centerline(_ tentacle: Tentacle, at seconds: Double, reduceMotion: Bool = false) -> [SIMD3<Float>] {
        let t = Float(reduceMotion ? 0 : seconds)
        let (pushToward, push) = reduceMotion ? (0, 0) : current(at: seconds)
        let outward = SIMD3<Float>(cos(tentacle.around), 0, sin(tentacle.around))
        let sideways = SIMD3<Float>(-sin(tentacle.around), 0, cos(tentacle.around))
        let pushDirection = SIMD3<Float>(sin(pushToward), 0, -cos(pushToward))
        var point = SIMD3<Float>(0, stalkHeight, 0) + outward * crownRadius
        var direction = simd_normalize(outward * sin(tentacle.lean) + SIMD3<Float>(0, 1, 0) * cos(tentacle.lean))
        let step = tentacle.length / Float(segments)
        var points = [point]
        for index in 0..<segments {
            let along = Float(index + 1) / Float(segments)
            // Curling out and over, more toward the tip; a wave travelling up it; the current.
            let bend = tentacle.curl / Float(segments) * (0.4 + 1.2 * along)
            let wave = 0.16 * along * sin(2.1 * t - 5 * along + tentacle.phase)
            direction = simd_normalize(simd_act(simd_quatf(angle: bend + wave, axis: sideways), direction))
            direction = simd_normalize(direction + pushDirection * (push * along * 0.18)
                                       + sideways * (0.05 * along * sin(1.3 * t + tentacle.phase * 2)))
            point += direction * step
            points.append(point)
        }
        return points
    }

    /// The anemone at `seconds` as one mesh: its stalk, then every tentacle as a tapering tube.
    /// Texture coordinates run up it, 0 at the foot, `crownCoordinate` at the crown, 1 at the tips.
    /// The same corners and triangles every time, so its buffers are filled again each frame.
    static func mesh(at seconds: Double, reduceMotion: Bool = false)
        -> (positions: [SIMD3<Float>], normals: [SIMD3<Float>], coordinates: [SIMD2<Float>], indices: [UInt32]) {
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], coordinates: [SIMD2<Float>] = []
        var indices: [UInt32] = []
        // The stalk: widening from its foot to the crown, a little waisted.
        let stalkSides = 24, stalkRings = 6
        for ring in 0...stalkRings {
            let up = Float(ring) / Float(stalkRings)
            let radius = footRadius + (crownRadius + 0.02 - footRadius) * up - 0.025 * sin(up * .pi)
            for side in 0...stalkSides {
                let angle = Float(side) / Float(stalkSides) * 2 * .pi
                let out = SIMD3<Float>(cos(angle), 0, sin(angle))
                positions.append(out * radius + SIMD3<Float>(0, up * stalkHeight, 0))
                normals.append(out)
                coordinates.append([Float(side) / Float(stalkSides), up * crownCoordinate])
            }
        }
        tube(rings: stalkRings, sides: stalkSides, first: 0, into: &indices)
        for tentacle in tentacles {
            let line = centerline(tentacle, at: seconds, reduceMotion: reduceMotion)
            let sideways = SIMD3<Float>(-sin(tentacle.around), 0, cos(tentacle.around))
            let first = UInt32(positions.count)
            for (index, point) in line.enumerated() {
                let along = Float(index) / Float(segments)
                let next = index < segments ? line[index + 1] : point + (point - line[index - 1])
                let tangent = simd_normalize(next - point)
                let normal = simd_normalize(simd_cross(sideways, tangent))
                let binormal = simd_cross(tangent, normal)
                let radius = thickness * (1 - 0.72 * along)
                for side in 0...sides {
                    let angle = Float(side) / Float(sides) * 2 * .pi
                    let out = normal * cos(angle) + binormal * sin(angle)
                    positions.append(point + out * radius)
                    normals.append(out)
                    coordinates.append([Float(side) / Float(sides), crownCoordinate + (1 - crownCoordinate) * along])
                }
            }
            tube(rings: segments, sides: sides, first: first, into: &indices)
        }
        return (positions, normals, coordinates, indices)
    }

    /// A tube's triangles: `rings + 1` rings of `sides + 1` corners from `first`, facing out.
    private static func tube(rings: Int, sides: Int, first: UInt32, into indices: inout [UInt32]) {
        for ring in 0..<rings {
            for side in 0..<sides {
                let a = first + UInt32(ring * (sides + 1) + side), b = a + UInt32(sides + 1)
                indices += [a, b, a + 1, a + 1, b, b + 1]
            }
        }
    }

    /// Its colour up its length: deep violet at the foot, magenta at the crown, through pink to
    /// glowing cyan tips. `rows` tall, 4 wide, RGBA, opaque.
    static func gradientPixels(rows: Int = 256) -> [UInt8] {
        let stops: [(Double, FocusEnvironmentArt.Color)] = [
            (0, .init(0.16, 0.02, 0.22)), (Double(crownCoordinate), .init(0.62, 0.06, 0.58)),
            (0.55, .init(1.00, 0.20, 0.62)), (0.82, .init(0.95, 0.45, 0.85)), (1, .init(0.45, 1.00, 0.95)),
        ]
        var pixels = [UInt8](repeating: 255, count: rows * 4 * 4)
        for row in 0..<rows {
            let v = 1 - (Double(row) + 0.5) / Double(rows)
            var color = stops[0].1
            for index in 1..<stops.count where v <= stops[index].0 {
                let low = stops[index - 1], high = stops[index]
                color = FocusEnvironmentArt.Color.mix(low.1, high.1, focusSmooth((v - low.0) / (high.0 - low.0)))
                break
            }
            for x in 0..<4 {
                let index = (row * 4 + x) * 4
                pixels[index] = focusByte(color.r)
                pixels[index + 1] = focusByte(color.g)
                pixels[index + 2] = focusByte(color.b)
            }
        }
        return pixels
    }
}

// MARK: - Bubbles

nonisolated enum FocusBubbles {
    struct Bubble: Sendable {
        /// Its bearing from ahead, degrees, and distance from the head, metres; its radius; how fast
        /// it rises, metres a second; how far it wanders either side and over how long; where in its
        /// rise it starts.
        let bearing: Float, distance: Float, radius: Float, speed: Float
        let wander: Float, wanderPeriod: Double, start: Double
    }

    /// The lowest and highest a bubble's middle goes, metres above the floor.
    static let lowest: Float = 0.15, highest: Float = 2.7

    static let bubbles: [Bubble] = {
        var random = SplitMix64(seed: 0x6275_6262_6C65)
        return (0..<48).map { _ in
            // All round but ahead, where the windows are (`FocusWindowsAhead`), with room to wander.
            let drawn = random.unit() * 360 - 180
            return Bubble(bearing: Float((drawn < 0 ? -1 : 1) * (58 + abs(drawn) / 180 * 122)), distance: Float(0.9 + 2.2 * random.unit()),
                   radius: Float(0.03 + 0.08 * pow(random.unit(), 1.6)), speed: Float(0.05 + 0.09 * random.unit()),
                   wander: Float(0.04 + 0.10 * random.unit()), wanderPeriod: 3 + 5 * random.unit(), start: random.unit())
        }
    }()

    /// Where a bubble is at `seconds` and how much of it shows: it fades in as it starts at the
    /// bottom and out before the top, then starts again. Still under Reduce Motion.
    static func place(_ bubble: Bubble, at seconds: Double, head: FocusHeadPlace,
                      reduceMotion: Bool = false) -> (position: SIMD3<Float>, opacity: Float) {
        let t = reduceMotion ? 0 : seconds
        let travel = Double(highest - lowest)
        let risen = bubble.start + t * Double(bubble.speed) / travel
        let phase = Float(risen - risen.rounded(.down))
        let height = lowest + phase * Float(travel)
        let bearing = bubble.bearing * .pi / 180
        let wobble = Float(2 * .pi * t / bubble.wanderPeriod)
        let base = head.point(forward: cos(bearing) * bubble.distance + bubble.wander * cos(wobble * 1.3),
                              side: sin(bearing) * bubble.distance + bubble.wander * sin(wobble), height: height)
        let opacity = Float(focusSmooth(Double(phase) / 0.08) * focusSmooth(Double(1 - phase) / 0.12))
        return (base, opacity)
    }

    /// A bubble's picture, `size` square: a thin film, clear in its middle, its rim catching colours
    /// that shift round it, and two highlights. RGBA premultiplied, rows from the top.
    static func pixels(size: Int = 256) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let u = (Double(x) + 0.5) / Double(size) * 2 - 1, v = (Double(y) + 0.5) / Double(size) * 2 - 1
                let r = (u * u + v * v).squareRoot()
                guard r <= 1 else { continue }
                let angle = atan2(v, u)
                // The film thicker toward the rim, where more of it is seen edge on.
                let rim = pow(r, 6) * focusSmooth((1 - r) / 0.02)
                let film = 1.4 * r + 0.25 * sin(3 * angle) + 0.15 * sin(7 * angle + 1)
                let color = FocusEnvironmentArt.Color(0.5 + 0.5 * cos(2 * .pi * film), 0.5 + 0.5 * cos(2 * .pi * (film - 0.33)),
                                                      0.5 + 0.5 * cos(2 * .pi * (film - 0.67)))
                var alpha = 0.06 + 0.7 * rim
                var lit = color * alpha
                // Highlights: a window's reflection up on the left, a small one down on the right.
                let highlight = exp(-pow(hypot(u + 0.38, v + 0.42) / 0.16, 2)) + 0.5 * exp(-pow(hypot(u - 0.34, v - 0.40) / 0.07, 2))
                lit = lit + FocusEnvironmentArt.Color(1, 1, 1) * (0.9 * highlight)
                alpha = min(1, alpha + 0.9 * highlight)
                let index = (y * size + x) * 4
                pixels[index] = focusByte(min(lit.r, alpha))
                pixels[index + 1] = focusByte(min(lit.g, alpha))
                pixels[index + 2] = focusByte(min(lit.b, alpha))
                pixels[index + 3] = focusByte(alpha)
            }
        }
        return pixels
    }
}
