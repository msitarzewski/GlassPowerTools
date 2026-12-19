//
//  FocusRoomEffects.swift
//  Glass Power Tools — GlassTerminal
//
//  Focus Mode's effects drawn on the person's own room, as Contours is (the owner, 2026-12-18, after
//  Contours on his headset, "holy smokes", of the visualizer's list it came from: "Let's add the rest
//  of the list from that feature. Separate them in the sector... room effects vs environments"):
//
//  - Paint: the walls, floor and ceiling painted in swirls of colour that flow slowly across them.
//  - Stained Glass: coloured light from two tall leaded windows behind the person, thrown across the
//    wall ahead and the floor, brightening and fading as if clouds passed.
//  - Wireframe: the room as visionOS senses it, its triangles in green lines, and columns of
//    characters falling down every surface.
//
//  Each is a texture laid over the room's sensed mesh by coordinates worked out here, and moved by
//  time alone (a texture's offset, an opacity). Pure, the same on every device and in tests; the
//  RealityKit side is `FocusRoomEffectScenes.swift`.
//

import Foundation
import simd

// MARK: - Where an effect stands

/// Where the person's head was as Focus Mode opened, and which way it faced, level: what an effect
/// in the room is placed by. The space's origin is on the floor, so heights are from the floor.
nonisolated struct FocusHeadPlace: Equatable, Sendable {
    var position: SIMD3<Float>
    /// Ahead, level, of unit length.
    var ahead: SIMD3<Float>

    init(position: SIMD3<Float>, forward: SIMD3<Float>) {
        self.position = position
        let level = SIMD3<Float>(forward.x, 0, forward.z)
        let length = simd_length(level)
        ahead = length > 0.0001 ? level / length : [0, 0, -1]
    }

    /// Standing at the origin, facing −Z: where the space puts a person whose head isn't known yet.
    static let standing = FocusHeadPlace(position: [0, Float(FocusEnvironmentArt.eyeHeight), 0], forward: [0, 0, -1])

    /// To the right of ahead.
    var right: SIMD3<Float> { [-ahead.z, 0, ahead.x] }

    /// The turn about the vertical that faces −Z ahead.
    var yaw: Float { atan2(-ahead.x, -ahead.z) }

    /// A point `forward` metres ahead of the head and `side` to its right, `height` above the floor.
    func point(forward: Float, side: Float = 0, height: Float) -> SIMD3<Float> {
        SIMD3<Float>(position.x, 0, position.z) + ahead * forward + right * side + SIMD3<Float>(0, height, 0)
    }

    /// A direction's bearing from ahead, degrees, positive to the right, and its elevation, degrees.
    func bearing(of direction: SIMD3<Float>) -> (azimuth: Float, elevation: Float) {
        let length = simd_length(direction)
        guard length > 0.000001 else { return (0, 0) }
        let unit = direction / length
        let forward = simd_dot(unit, ahead), side = simd_dot(unit, right)
        let azimuth = atan2(side, forward) * 180 / .pi
        let elevation = asin(max(-1, min(1, unit.y))) * 180 / .pi
        return (azimuth, elevation)
    }
}

// MARK: - Laying a texture over the room

/// How a texture is laid over a piece of the room's mesh. Coordinates are worked out from where each
/// corner is in the space (the piece's `placement` applied); the corners themselves stay in the
/// piece's own space, where RealityKit draws it. RealityKit's texture coordinates start at a
/// picture's bottom left, and the pictures here are drawn from the top: up is toward 1.
nonisolated enum FocusRoomMapping: Equatable, Sendable {
    /// Contours: distance from the head, in turns of the texture (`FocusContours.coordinate`).
    case rings(center: SIMD3<Float>)
    /// Painted on: each triangle by the plane it mostly faces (a wall, the floor), `size` metres to
    /// one repeat of the texture.
    case planar(size: Float)
    /// Around the head: across by bearing, `repeatsAround` times round; up by elevation, from
    /// straight down (0) to straight up (`repeatsDown`).
    case around(head: FocusHeadPlace, repeatsAround: Int, repeatsDown: Float)
    /// Thrown from a light: the picture a projector at `light`, aimed along `aim`, would cast,
    /// `spread` the tangent of its half-angle. Outside its picture, beyond the texture.
    case projected(light: SIMD3<Float>, aim: SIMD3<Float>, spread: Float)
    /// As sensed, its triangles left as they are, for lines along them.
    case asSensed

    /// The longest edge a triangle keeps before it is mapped: where coordinates aren't straight
    /// across a triangle (distance, bearing, perspective), a long one would bend the picture.
    var longestEdge: Float? {
        switch self {
        case .rings, .around: FocusContours.longestEdge
        case .projected: 0.25
        case .planar, .asSensed: nil
        }
    }
}

nonisolated enum FocusRoomProjection {
    /// A piece of the room, mapped: its corners (in its own space), their texture coordinates, its
    /// triangles.
    struct Mapped: Equatable, Sendable {
        var positions: [SIMD3<Float>]
        var coordinates: [SIMD2<Float>]
        var indices: [UInt32]
    }

    /// Lays `mapping` over a piece of the room sensed at `placement`. Nil for a piece with no triangle.
    static func map(positions: [SIMD3<Float>], indices: [UInt32], placement: simd_float4x4,
                    mapping: FocusRoomMapping) -> Mapped? {
        guard !positions.isEmpty, indices.count >= 3 else { return nil }
        var positions = positions, indices = indices
        if let longest = mapping.longestEdge {
            (positions, indices) = FocusContours.subdivide(positions: positions, indices: indices, longest: longest)
        }
        let placed = positions.map { point -> SIMD3<Float> in
            let world = placement * SIMD4<Float>(point, 1)
            return [world.x, world.y, world.z]
        }
        switch mapping {
        case .rings(let center):
            return Mapped(positions: positions, coordinates: placed.map { FocusContours.coordinate(of: $0, center: center) },
                          indices: indices)
        case .planar(let size):
            return planar(positions: positions, placed: placed, indices: indices, size: size)
        case .around(let head, let repeatsAround, let repeatsDown):
            let coordinates = placed.map { point -> SIMD2<Float> in
                let (azimuth, elevation) = head.bearing(of: point - head.position)
                return [(azimuth + 180) / 360 * Float(repeatsAround), (elevation + 90) / 180 * repeatsDown]
            }
            // Behind the person the bearing runs on from 180° to −180°: the coordinate falls by every repeat round.
            return unwrapSeam(Mapped(positions: positions, coordinates: coordinates, indices: indices),
                              period: Float(repeatsAround), across: 0)
        case .projected(let light, let aim, let spread):
            return Mapped(positions: positions,
                          coordinates: placed.map { projected($0, light: light, aim: aim, spread: spread) },
                          indices: indices)
        case .asSensed:
            return Mapped(positions: positions, coordinates: Array(repeating: [0.5, 0.5], count: positions.count),
                          indices: indices)
        }
    }

    /// Each triangle by the plane it mostly faces: the floor and ceiling by x and z, a wall facing
    /// along x by z and height, one facing along z by x and height. A corner shared by triangles on
    /// different planes is copied, one for each, so each plane's picture stays whole up to the edge.
    static func planar(positions: [SIMD3<Float>], placed: [SIMD3<Float>], indices: [UInt32], size: Float) -> Mapped {
        var out = Mapped(positions: [], coordinates: [], indices: [])
        out.indices.reserveCapacity(indices.count)
        var copies: [UInt64: UInt32] = [:]
        let scale = 1 / max(size, 0.01)
        for start in stride(from: 0, to: indices.count - 2, by: 3) {
            let a = Int(indices[start]), b = Int(indices[start + 1]), c = Int(indices[start + 2])
            let normal = simd_cross(placed[b] - placed[a], placed[c] - placed[a])
            let n = simd_abs(normal)
            let axis: UInt64 = n.y >= n.x && n.y >= n.z ? 1 : n.x >= n.z ? 0 : 2
            for corner in [a, b, c] {
                let key = UInt64(corner) << 2 | axis
                if let found = copies[key] {
                    out.indices.append(found)
                    continue
                }
                let p = placed[corner]
                let coordinate: SIMD2<Float> = switch axis {
                case 1: [p.x * scale, p.z * scale]
                case 0: [p.z * scale, -p.y * scale]
                default: [p.x * scale, -p.y * scale]
                }
                out.positions.append(positions[corner])
                out.coordinates.append(coordinate)
                let made = UInt32(out.positions.count - 1)
                copies[key] = made
                out.indices.append(made)
            }
        }
        return out
    }

    /// Where a point falls in the picture a projector at `light` casts along `aim`: (0.5, 0.5) on
    /// its axis, its edges at 0 and 1. Behind the light, far outside the picture.
    static func projected(_ point: SIMD3<Float>, light: SIMD3<Float>, aim: SIMD3<Float>, spread: Float) -> SIMD2<Float> {
        let forward = simd_normalize(aim)
        let side = simd_normalize(simd_cross(forward, [0, 1, 0]))
        let up = simd_cross(side, forward)
        let toPoint = point - light
        let depth = simd_dot(toPoint, forward)
        guard depth > 0.05 else { return [-4, -4] }
        let x = simd_dot(toPoint, side) / depth, y = simd_dot(toPoint, up) / depth
        return [0.5 + x / (2 * spread), 0.5 + y / (2 * spread)]
    }

    /// A triangle across the seam behind the person, where a coordinate runs on from just under a
    /// whole number to just over, has its low corners copied one `period` on, so it draws the strip
    /// between them rather than the whole texture backwards. `across` is which coordinate wraps.
    static func unwrapSeam(_ mapped: Mapped, period: Float, across: Int) -> Mapped {
        var out = mapped
        var copies: [UInt32: UInt32] = [:]
        for start in stride(from: 0, to: out.indices.count - 2, by: 3) {
            let corners = [out.indices[start], out.indices[start + 1], out.indices[start + 2]]
            let values = corners.map { mapped.coordinates[Int($0)][across] }
            guard let low = values.min(), let high = values.max(), high - low > period / 2 else { continue }
            for (offset, corner) in corners.enumerated() where values[offset] < high - period / 2 {
                if let copy = copies[corner] {
                    out.indices[start + offset] = copy
                    continue
                }
                var coordinate = mapped.coordinates[Int(corner)]
                coordinate[across] += period
                out.positions.append(mapped.positions[Int(corner)])
                out.coordinates.append(coordinate)
                let made = UInt32(out.positions.count - 1)
                copies[corner] = made
                out.indices[start + offset] = made
            }
        }
        return out
    }
}

// MARK: - Motion by time

nonisolated enum FocusDrift {
    /// A repeating texture's offset after `seconds`, moving `perSecond` texture widths a second in
    /// each direction, kept within one repeat. Still under Reduce Motion.
    static func offset(_ perSecond: SIMD2<Double>, at seconds: Double, reduceMotion: Bool = false) -> SIMD2<Float> {
        guard !reduceMotion else { return .zero }
        let moved = perSecond * seconds
        return SIMD2<Float>(Float(moved.x - moved.x.rounded(.down)), Float(moved.y - moved.y.rounded(.down)))
    }

    /// A sway either side of nothing: `amount` texture widths, over `period` seconds, in each direction.
    static func sway(_ amount: SIMD2<Double>, period: SIMD2<Double>, at seconds: Double,
                     reduceMotion: Bool = false) -> SIMD2<Float> {
        guard !reduceMotion else { return .zero }
        return SIMD2<Float>(Float(amount.x * sin(2 * .pi * seconds / period.x)),
                            Float(amount.y * sin(2 * .pi * seconds / period.y)))
    }

    /// Strength breathing between `low` and `high` over `period` seconds; at `high` under Reduce Motion.
    static func breath(low: Float, high: Float, period: Double, at seconds: Double, reduceMotion: Bool = false) -> Float {
        guard !reduceMotion else { return high }
        let wave = Float(0.5 + 0.5 * sin(2 * .pi * seconds / period))
        return low + (high - low) * wave
    }
}

// MARK: - Paint

nonisolated enum FocusPaint {
    /// Two coats: the first, more solid, and a thinner one over it at another size, flowing another
    /// way, so the colours meet and part as they go.
    struct Coat: Sendable {
        let seed: UInt64
        /// Metres to one repeat on the walls.
        let size: Float
        /// Texture widths a second, across and down.
        let flow: SIMD2<Double>
        let opacity: Double
    }

    static let coats: [Coat] = [
        Coat(seed: 0x7061_696E_74_31, size: 1.8, flow: [0.0105, 0.0062], opacity: 0.6),
        Coat(seed: 0x7061_696E_74_32, size: 1.1, flow: [-0.0074, 0.0097], opacity: 0.34),
    ]

    static let textureSize = 512

    /// Colours round the wheel the swirls run through, short of full: unlit, the paint keeps its
    /// brightness while Focus Mode dims the room under it, and at full it was the loudest thing in view
    /// (the simulator, 2026-12-18).
    static let palette: [FocusEnvironmentArt.Color] = [
        .init(0.86, 0.30, 0.56), .init(0.90, 0.55, 0.25), .init(0.88, 0.80, 0.34),
        .init(0.30, 0.74, 0.56), .init(0.28, 0.54, 0.86), .init(0.56, 0.38, 0.84),
    ]

    /// The paint's colour and how much there is, at (`u`, `v`) in one repeat. Every wave a whole
    /// number of times across, so a repeat meets the next without a seam.
    static func paint(_ coat: Coat, u: Double, v: Double) -> (FocusEnvironmentArt.Color, Double) {
        var random = SplitMix64(seed: coat.seed)
        let p = (0..<6).map { _ in random.unit() * 2 * .pi }
        let x = 2 * .pi * u, y = 2 * .pi * v
        // Swirls: a field folded over itself.
        let warp = 1.6 * sin(2 * y + 1.3 * cos(x + p[0])) + 1.1 * cos(3 * x - y + p[1])
        let field = sin(2 * x + warp + p[2]) + 0.7 * sin(3 * y - x + 0.8 * warp + p[3]) + 0.4 * cos(5 * x + 2 * y + p[4])
        // Bands of colour along the field, a dark seam between each, as marbled paint has.
        let band = (field + 2.1) / 4.2 * Double(palette.count) + 0.35 * sin(x + 2 * y + p[5])
        let index = Int(band.rounded(.down))
        let phase = band - band.rounded(.down)
        let first = palette[((index % palette.count) + palette.count) % palette.count]
        let next = palette[(((index + 1) % palette.count) + palette.count) % palette.count]
        var color = FocusEnvironmentArt.Color.mix(first, next, focusSmooth((phase - 0.55) / 0.45))
        let seam = exp(-pow(min(phase, 1 - phase) / 0.06, 2))
        color = color * (1 - 0.7 * seam)
        return (color, coat.opacity * (1 - 0.35 * seam))
    }

    /// A coat's texture, `size` square, RGBA premultiplied, rows from the top.
    static func pixels(_ coat: Coat, size: Int = textureSize) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let (color, alpha) = paint(coat, u: (Double(x) + 0.5) / Double(size), v: (Double(y) + 0.5) / Double(size))
                let index = (y * size + x) * 4
                pixels[index] = focusByte(color.r * alpha)
                pixels[index + 1] = focusByte(color.g * alpha)
                pixels[index + 2] = focusByte(color.b * alpha)
                pixels[index + 3] = focusByte(alpha)
            }
        }
        return pixels
    }
}

// MARK: - Stained Glass

nonisolated enum FocusStainedGlass {
    /// Where the light comes from: behind the person and above, as from a high window, aimed ahead
    /// and down, so its picture falls on the wall ahead and the floor before it.
    static func light(for head: FocusHeadPlace) -> (light: SIMD3<Float>, aim: SIMD3<Float>) {
        let light = head.point(forward: -1.4, side: 0.2, height: head.position.y + 1.0)
        let aim = simd_normalize(head.ahead - SIMD3<Float>(0, 0.32, 0))
        return (light, aim)
    }

    /// The tangent of the light's half-angle: its picture reaches about 42° either side.
    static let spread: Float = 0.9
    /// How the light sways a little as the sun moves, texture widths and seconds; and how it
    /// brightens and fades as clouds pass, and over how long.
    static let sway: SIMD2<Double> = [0.012, 0.008], swayPeriod: SIMD2<Double> = [97, 71]
    static let dimmest: Float = 0.62, brightest: Float = 1, cloudPeriod = 37.0
    static let textureSize = 1024

    /// The jewel colours of the panes.
    static let colors: [FocusEnvironmentArt.Color] = [
        .init(0.86, 0.10, 0.16), .init(0.10, 0.26, 0.86), .init(0.08, 0.66, 0.34), .init(1.00, 0.66, 0.10),
        .init(0.56, 0.16, 0.80), .init(0.10, 0.62, 0.80), .init(0.95, 0.40, 0.12),
    ]

    /// The two windows, side by side, across the picture: their left and right edges, top and bottom.
    static let windows: [(left: Double, right: Double)] = [(0.10, 0.45), (0.55, 0.90)]
    static let top = 0.05, bottom = 0.95

    /// The light at (`u`, `v`) of the picture the windows cast: the pane's colour, and how much light
    /// comes through; none through the lead between panes, the stone between the windows, or outside them.
    static func light(u: Double, v: Double) -> (FocusEnvironmentArt.Color, Double) {
        guard let found = windows.enumerated().first(where: { u >= $0.element.left && u <= $0.element.right }),
              v <= bottom else { return (FocusEnvironmentArt.Color(0, 0, 0), 0) }
        let index = found.offset, window = found.element
        // A pointed arch: two arcs meeting at the top, each centred on the far side's springing line.
        let width = window.right - window.left
        let springing = top + width * 0.9
        let across = (u - window.left) / width
        // How far inside the window's edge the point is: its sides, its sill, and its arch.
        var margin = min(min(across, 1 - across) * width, bottom - v)
        if v < springing {
            let rise = springing - v
            let fromLeft = hypot(across * width, rise), fromRight = hypot((1 - across) * width, rise)
            let inside = width - max(fromLeft, fromRight)
            guard inside >= 0 else { return (FocusEnvironmentArt.Color(0, 0, 0), 0) }
            margin = min(margin, inside)
        }
        // Panes: each point belongs to the nearest of points scattered on a loose grid.
        let columns = 4, rows = 9
        let cellWidth = width / Double(columns), cellHeight = (bottom - top) / Double(rows)
        let column = Int(((u - window.left) / cellWidth).rounded(.down)), row = Int(((v - top) / cellHeight).rounded(.down))
        var nearest = Double.infinity, second = Double.infinity, pane = 0
        for dy in -1...1 {
            for dx in -1...1 {
                let cx = column + dx, cy = row + dy
                var random = SplitMix64(seed: UInt64(bitPattern: Int64(index * 7919 + cy * 131 + cx)) &+ 0x676C_6173_73)
                let px = window.left + (Double(cx) + 0.2 + 0.6 * random.unit()) * cellWidth
                let py = top + (Double(cy) + 0.2 + 0.6 * random.unit()) * cellHeight
                // Panes a little taller than wide, as leaded windows are.
                let distance = hypot((u - px) / cellWidth, (v - py) / cellHeight)
                if distance < nearest {
                    second = nearest
                    nearest = distance
                    pane = Int(random.unit() * Double(colors.count * 97))
                } else if distance < second {
                    second = distance
                }
            }
        }
        // The lead between panes, and round the window's edge.
        let lead = focusSmooth((second - nearest - 0.05) / 0.06)
        let frame = focusSmooth((margin - 0.006) / 0.008)
        let color = colors[pane % colors.count]
        // Glass is uneven: a little lighter and darker across each pane.
        let shimmer = 0.82 + 0.18 * sin(u * 173 + v * 97 + Double(pane))
        return (color * shimmer, 0.78 * lead * frame)
    }

    /// The picture, `size` square, RGBA premultiplied, rows from the top.
    static func pixels(size: Int = textureSize) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let (color, alpha) = light(u: (Double(x) + 0.5) / Double(size), v: (Double(y) + 0.5) / Double(size))
                guard alpha > 0 else { continue }
                let index = (y * size + x) * 4
                pixels[index] = focusByte(color.r * alpha)
                pixels[index + 1] = focusByte(color.g * alpha)
                pixels[index + 2] = focusByte(color.b * alpha)
                pixels[index + 3] = focusByte(alpha)
            }
        }
        return pixels
    }
}

// MARK: - Wireframe

nonisolated enum FocusWireframe {
    /// The lines' colour and how much of the room shows through them.
    static let lineColor = FocusEnvironmentArt.Color(0.22, 1.00, 0.48)
    static let lineOpacity: Float = 0.42

    /// A layer of falling characters: its columns around the person, how tall its rows are (the
    /// elevation from straight up to straight down is `repeatsDown` textures), how fast it falls,
    /// rows a second, and how bright it is.
    struct Rain: Sendable {
        let seed: UInt64
        let repeatsAround: Int
        let repeatsDown: Float
        let rowsPerSecond: Double
        let brightness: Double
    }

    /// A near, bright layer and a slower, dimmer one with larger characters behind it.
    static let rains: [Rain] = [
        Rain(seed: 0x636F_6465_31, repeatsAround: 6, repeatsDown: 1, rowsPerSecond: 6, brightness: 1),
        Rain(seed: 0x636F_6465_32, repeatsAround: 4, repeatsDown: 0.7, rowsPerSecond: 3.5, brightness: 0.55),
    ]

    /// One texture: this many columns of characters across and rows down, each character's cell
    /// this many pixels.
    static let columns = 32, rows = 64, cellWidth = 16, cellHeight = 24

    /// How far down a rain has fallen after `seconds`, as its texture's offset: down is toward 0
    /// (`FocusRoomMapping.around`), and RealityKit moves a texture by its offset.
    static func fall(_ rain: Rain, at seconds: Double, reduceMotion: Bool = false) -> SIMD2<Float> {
        FocusDrift.offset([0, -rain.rowsPerSecond / Double(rows)], at: seconds, reduceMotion: reduceMotion)
    }

    /// How bright the character at `column`, `row` is, 0…1: each column has two drops falling, a
    /// bright head and a tail fading above it.
    static func brightness(_ rain: Rain, column: Int, row: Int) -> Double {
        var random = SplitMix64(seed: rain.seed &+ UInt64(column) &* 0x9E37_79B9)
        var best = 0.0
        for _ in 0..<2 {
            let head = Int(random.unit() * Double(rows)), tail = 8 + Int(random.unit() * 22)
            // Rows above the head, downward in the texture is falling.
            let behind = ((head - row) % rows + rows) % rows
            if behind < tail { best = max(best, pow(1 - Double(behind) / Double(tail), 1.6)) }
        }
        return best
    }

    /// A tiny font of the characters that fall: hex digits and a few of a terminal's signs, each
    /// five pixels wide and seven tall, a row to a number, its leftmost pixel the highest bit.
    static let glyphs: [[UInt8]] = [
        [14, 17, 19, 21, 25, 17, 14], [4, 12, 4, 4, 4, 4, 14], [14, 17, 1, 2, 4, 8, 31], [31, 2, 4, 2, 1, 17, 14],
        [2, 6, 10, 18, 31, 2, 2], [31, 16, 30, 1, 1, 17, 14], [6, 8, 16, 30, 17, 17, 14], [31, 1, 2, 4, 8, 8, 8],
        [14, 17, 17, 14, 17, 17, 14], [14, 17, 17, 15, 1, 2, 12], [14, 17, 17, 31, 17, 17, 17], [30, 17, 17, 30, 17, 17, 30],
        [14, 17, 16, 16, 16, 17, 14], [28, 18, 17, 17, 17, 18, 28], [31, 16, 16, 30, 16, 16, 31], [31, 16, 16, 30, 16, 16, 16],
        [0, 4, 2, 31, 2, 4, 0], [10, 10, 31, 10, 31, 10, 10], [1, 2, 2, 4, 8, 8, 16], [0, 4, 4, 31, 4, 4, 0],
        [2, 4, 8, 16, 8, 4, 2], [0, 0, 31, 0, 31, 0, 0],
    ]

    /// The texture: `columns` × `rows` characters, each lit by its column's drops, green with the
    /// heads nearly white. RGBA premultiplied, rows from the top.
    static func pixels(_ rain: Rain) -> [UInt8] {
        let width = columns * cellWidth, height = rows * cellHeight
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let scale = 3, left = (cellWidth - 5 * scale) / 2, topInset = (cellHeight - 7 * scale) / 2
        for column in 0..<columns {
            for row in 0..<rows {
                let light = brightness(rain, column: column, row: row) * rain.brightness
                guard light > 0.01 else { continue }
                var random = SplitMix64(seed: rain.seed ^ UInt64(column * 977 + row * 31 + 1))
                let glyph = glyphs[Int(random.unit() * Double(glyphs.count)) % glyphs.count]
                let head = light > 0.93 * rain.brightness
                let color = head ? FocusEnvironmentArt.Color(0.80, 1.00, 0.86) : lineColor
                for (gy, bits) in glyph.enumerated() {
                    for gx in 0..<5 where bits & (16 >> UInt8(gx)) != 0 {
                        for sy in 0..<scale {
                            for sx in 0..<scale {
                                let x = column * cellWidth + left + gx * scale + sx
                                let y = row * cellHeight + topInset + gy * scale + sy
                                let index = (y * width + x) * 4
                                pixels[index] = focusByte(color.r * light)
                                pixels[index + 1] = focusByte(color.g * light)
                                pixels[index + 2] = focusByte(color.b * light)
                                pixels[index + 3] = focusByte(light)
                            }
                        }
                    }
                }
            }
        }
        return pixels
    }
}

// MARK: - Shared

nonisolated func focusSmooth(_ t: Double) -> Double {
    let c = min(1, max(0, t))
    return c * c * (3 - 2 * c)
}

nonisolated func focusByte(_ value: Double) -> UInt8 {
    UInt8(max(0, min(255, (value * 255).rounded())))
}
