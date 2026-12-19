//
//  FocusWorlds.swift
//  Glass Power Tools — GlassTerminal
//
//  Focus Mode's two worlds from the visualizer's list (the owner, 2026-12-18: "Let's add the rest of
//  the list from that feature"), each replacing the room as Night Sky does:
//
//  - Tunnel: a tunnel of rings of light running ahead into the dark, pulses of light travelling
//    along it toward the person, beams turning slowly round its walls. The rings stand still: rings
//    moving toward a person who isn't moving is the motion that makes people feel sick.
//  - Dunes: a desert of dunes under a low sun, their slip faces in long shadow, ripples of sand
//    drifting in the wind and a haze of dust going slowly round the horizon.
//
//  Moved by time alone; Reduce Motion holds them still. Pure, the same on every device and in
//  tests; the RealityKit side is `FocusWorldScenes.swift`, their skies `FocusEnvironmentArt`.
//

import Foundation
import simd

// MARK: - Tunnel

nonisolated enum FocusTunnel {
    /// The rings' radius about the line through their middles; how far apart they are; the nearest,
    /// behind the person, and the farthest, metres along.
    static let radius: Float = 2.6, spacing: Float = 1.8, behind: Float = 5, farthest: Float = 80
    /// How high the line through the rings' middles runs: each ring stands on the floor, an arch
    /// over the person, and their eyes are a little below its middle.
    static var axisHeight: Float { radius + thickness }
    /// A ring's tube, metres thick.
    static let thickness: Float = 0.028
    static var ringCount: Int { Int((behind + farthest) / spacing) + 1 }

    /// How far along a ring stands: positive is behind the person, negative ahead.
    static func ringPlace(_ index: Int) -> Float { behind - Float(index) * spacing }

    static let colors: [FocusEnvironmentArt.Color] = [
        .init(1.00, 0.16, 0.64), .init(0.20, 0.86, 1.00), .init(0.62, 0.30, 1.00), .init(1.00, 0.64, 0.14),
    ]

    /// How fast the pulses travel toward the person, metres a second, and how far apart they are.
    static let pulseSpeed: Double = 7, pulseSpacing: Double = 42

    /// How bright the ring at `place` (metres along, as `ringPlace`) is at `seconds`: a resting glow
    /// that fades into the distance and behind the person, and the pulses passing through.
    static func brightness(at place: Float, seconds: Double, reduceMotion: Bool = false) -> Float {
        let ahead = Double(-place)
        let rest = 0.32 * exp(-max(0, ahead) / 55) * (place > 0 ? exp(-Double(place) / 1.5) : 1)
        guard !reduceMotion else { return Float(rest) }
        // Where the nearest pulse is, metres ahead, running down toward the person and on.
        let travelled = (seconds * pulseSpeed).truncatingRemainder(dividingBy: pulseSpacing)
        let along = (ahead + travelled).truncatingRemainder(dividingBy: pulseSpacing)
        let apart = min(along, pulseSpacing - along)
        let pulse = exp(-pow(apart / 3, 2)) * exp(-max(0, ahead) / 70) * (place > 0 ? exp(-Double(place) / 1.5) : 1)
        return Float(min(1, rest + 0.85 * pulse))
    }

    /// The beams along the walls, and how long they take to turn once round.
    static let beams = 8, beamTurnPeriod = 150.0
    static let beamColor = FocusEnvironmentArt.Color(0.55, 0.85, 1.00)

    /// How far round the beams have turned at `seconds`, radians.
    static func beamTurn(at seconds: Double, reduceMotion: Bool = false) -> Float {
        reduceMotion ? 0 : Float((seconds / beamTurnPeriod).truncatingRemainder(dividingBy: 1) * 2 * .pi)
    }

    /// One ring as a mesh about the line ahead, in its own space: the ring round the z axis, at
    /// z = 0. Texture coordinates are the same everywhere: it takes its material's colour.
    static func ringMesh(segments: Int = 96, sides: Int = 6) -> (positions: [SIMD3<Float>], coordinates: [SIMD2<Float>],
                                                                indices: [UInt32]) {
        var positions: [SIMD3<Float>] = [], coordinates: [SIMD2<Float>] = [], indices: [UInt32] = []
        for segment in 0...segments {
            let around = Float(segment) / Float(segments) * 2 * .pi
            let out = SIMD3<Float>(cos(around), sin(around), 0)
            for side in 0...sides {
                let turn = Float(side) / Float(sides) * 2 * .pi
                positions.append(out * (radius + thickness * cos(turn)) + SIMD3<Float>(0, 0, thickness * sin(turn)))
                coordinates.append([0.5, 0.5])
            }
        }
        for segment in 0..<segments {
            for side in 0..<sides {
                let a = UInt32(segment * (sides + 1) + side), b = a + UInt32(sides + 1)
                indices += [a, b, a + 1, a + 1, b, b + 1]
            }
        }
        return (positions, coordinates, indices)
    }

    /// The light at the tunnel's far end, a soft round glow, `size` square, RGBA premultiplied.
    static func glowPixels(size: Int = 128) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let u = (Double(x) + 0.5) / Double(size) * 2 - 1, v = (Double(y) + 0.5) / Double(size) * 2 - 1
                let r = (u * u + v * v).squareRoot()
                let alpha = min(1, exp(-pow(r / 0.18, 2)) + 0.35 * exp(-pow(r / 0.55, 2))) * focusSmooth((1 - r) / 0.2)
                let color = FocusEnvironmentArt.Color.mix(FocusEnvironmentArt.Color(0.75, 0.55, 1.00),
                                                          FocusEnvironmentArt.Color(1, 1, 1), exp(-pow(r / 0.12, 2)))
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

// MARK: - Dunes

nonisolated enum FocusDunes {
    /// Where the sun is: degrees right of ahead, and above the horizon.
    static let sunBearing = 34.0, sunAltitude = 8.0
    /// How far the sand reaches from the person, metres, and its grid's squares across.
    static let halfWidth: Float = 320, gridSquares = 200
    /// The flat sand the person stands on, metres across from them, before the dunes rise.
    static let flat = 7.0

    /// Toward the sun, unit length; ahead is −Z.
    static var toSun: SIMD3<Double> {
        let bearing = sunBearing * .pi / 180, altitude = sunAltitude * .pi / 180
        return [sin(bearing) * cos(altitude), sin(altitude), -cos(bearing) * cos(altitude)]
    }

    /// Colours: the sand lit, the sand in shade (lit by the sky alone), and the haze that the
    /// distance turns everything toward, which is also the sky's below the horizon.
    static let sand = FocusEnvironmentArt.Color(0.86, 0.62, 0.38)
    static let shade = FocusEnvironmentArt.Color(0.30, 0.26, 0.34)
    static let haze = FocusEnvironmentArt.Color(0.80, 0.62, 0.50)

    /// A dune's profile across one wavelength, 0 to 1: up the long windward side, over a rounded
    /// crest, down the short steep slip face.
    static func profile(_ s: Double) -> Double {
        let crest = 0.74
        let t = s - s.rounded(.down)
        return t < crest ? 0.5 - 0.5 * cos(.pi * t / crest) : 0.5 + 0.5 * cos(.pi * (t - crest) / (1 - crest))
    }

    /// The sand's height at (`x`, `z`), metres: flat where the person stands, the dunes rising and
    /// growing with distance, their crests running across the view, winding.
    static func height(x: Double, z: Double) -> Double {
        let distance = (x * x + z * z).squareRoot()
        let rise = focusSmooth((distance - flat) / 45)
        guard rise > 0 else { return 0 }
        let big = 7 * profile(-z / 52 + 0.18 * sin(x / 41) + 0.07 * sin(x / 17 + 1.3))
        let small = 2.4 * profile((-z * 0.8 + x * 0.6) / 19 + 0.25 * sin(x / 29 + 0.4))
        let swell = 1.2 * sin(x / 63 + 0.7) * sin(z / 47 + 1.9)
        return rise * (1 + distance / 260) * (big + small + swell)
    }

    /// The sand's normal at (`x`, `z`), from its slopes.
    static func normal(x: Double, z: Double) -> SIMD3<Double> {
        let step = 0.5
        let dx = (height(x: x + step, z: z) - height(x: x - step, z: z)) / (2 * step)
        let dz = (height(x: x, z: z + step) - height(x: x, z: z - step)) / (2 * step)
        return simd_normalize(SIMD3<Double>(-dx, 1, -dz))
    }

    /// How much of the sun reaches (`x`, `z`): 0 in a dune's shadow, 1 in the open, soft between.
    /// The way toward the sun is walked in steps; the closest a dune comes over it decides.
    static func sunlight(x: Double, z: Double, steps: Int = 40, step: Double = 3) -> Double {
        let sun = toSun, start = height(x: x, z: z) + 0.05
        var lit = 1.0
        for index in 1...steps {
            let travelled = Double(index) * step
            let px = x + sun.x / hypot(sun.x, sun.z) * travelled, pz = z + sun.z / hypot(sun.x, sun.z) * travelled
            let ray = start + travelled * tan(sunAltitude * .pi / 180)
            let over = height(x: px, z: pz) - ray
            // Clear by a margin that grows with distance: a soft edge to the shadow.
            lit = min(lit, focusSmooth(0.5 - over / (0.04 * travelled + 0.3)))
            if lit <= 0 { return 0 }
        }
        return lit
    }

    /// The sand's colour at (`x`, `z`) as the person sees it: lit by the sun and the sky, then the
    /// haze of the distance.
    static func color(x: Double, z: Double, steps: Int = 40) -> FocusEnvironmentArt.Color {
        let normal = normal(x: x, z: z)
        let facing = max(0, simd_dot(normal, toSun))
        let sun = facing * sunlight(x: x, z: z, steps: steps)
        let sky = 0.55 + 0.45 * normal.y
        var color = shade * sky + sand * (1.25 * sun)
        let distance = (x * x + z * z).squareRoot()
        color = FocusEnvironmentArt.Color.mix(color, haze, 1 - exp(-pow(distance / 230, 2) * 1.4))
        return color
    }

    /// The sand's picture seen from above, `size` square, the person in its middle, ahead at the
    /// top: what the grid of sand is drawn with. RGBA, opaque, rows from the top.
    static func lightmapPixels(size: Int = 768, steps: Int = 40) -> [UInt8] {
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        let half = Double(halfWidth)
        for row in 0..<size {
            let z = ((Double(row) + 0.5) / Double(size) * 2 - 1) * half
            for column in 0..<size {
                let x = ((Double(column) + 0.5) / Double(size) * 2 - 1) * half
                let color = color(x: x, z: z, steps: steps)
                let index = (row * size + column) * 4
                pixels[index] = focusByte(color.r)
                pixels[index + 1] = focusByte(color.g)
                pixels[index + 2] = focusByte(color.b)
            }
        }
        return pixels
    }

    /// The sand as a grid of `gridSquares` squares each way, the person in its middle; texture
    /// coordinates for the lightmap, ahead (−Z) at the top.
    static func mesh(squares: Int = gridSquares, reach: Float = halfWidth)
        -> (positions: [SIMD3<Float>], coordinates: [SIMD2<Float>], indices: [UInt32]) {
        var positions: [SIMD3<Float>] = [], coordinates: [SIMD2<Float>] = [], indices: [UInt32] = []
        for row in 0...squares {
            let v = Float(row) / Float(squares)
            for column in 0...squares {
                let u = Float(column) / Float(squares)
                let x = (u * 2 - 1) * reach, z = (v * 2 - 1) * reach
                positions.append([x, Float(height(x: Double(x), z: Double(z))), z])
                // The lightmap covers `halfWidth` each way; a smaller grid takes its middle.
                coordinates.append([0.5 + x / (2 * halfWidth), 0.5 - z / (2 * halfWidth)])
            }
        }
        for row in 0..<squares {
            for column in 0..<squares {
                let a = UInt32(row * (squares + 1) + column), b = a + UInt32(squares + 1)
                indices += [a, b, a + 1, a + 1, b, b + 1]
            }
        }
        return (positions, coordinates, indices)
    }

    /// Wind ripples, laid over the near sand: how far across, metres, one repeat of their picture
    /// is, how far around the person they reach, and how they drift, repeats a second.
    static let rippleSize: Float = 1.2, rippleReach: Float = 36
    static let rippleDrift: SIMD2<Double> = [0.0, -0.011]

    /// The ripples' picture, `size` square: faint shadow in each trough, the lee side of each
    /// ripple darker, every wave whole across it. RGBA premultiplied, black at the alpha shown.
    static func ripplePixels(size: Int = 256) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let u = (Double(x) + 0.5) / Double(size), v = (Double(y) + 0.5) / Double(size)
                // Ripples run across, winding a little, nine to a repeat.
                let s = 9 * v + 0.35 * sin(2 * .pi * u * 2 + 0.6) + 0.12 * sin(2 * .pi * (3 * u + v))
                let lee = profile(s)
                let alpha = 0.22 * (1 - lee)
                pixels[(y * size + x) * 4 + 3] = focusByte(alpha)
            }
        }
        return pixels
    }

    /// The haze of dust going round the horizon: how fast, degrees a minute, and how it thickens
    /// and thins, and over how long.
    static let dustDrift = 1.5, dustPeriod = 53.0, dustThinnest: Float = 0.55

    /// The dust's picture round the horizon, `width` wide and half as tall, laid out as a sky is:
    /// a band low over the horizon, thicker in places. RGBA premultiplied, rows from the top.
    static func dustPixels(width: Int = 1024) -> [UInt8] {
        let height = width / 2
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<(height / 2 + height / 30) {
            let altitude = 90 - (Double(y) + 0.5) / Double(height) * 180
            let band = exp(-pow((altitude - 1.5) / 4, 2))
            guard band > 0.002 else { continue }
            for x in 0..<width {
                let a = (Double(x) + 0.5) / Double(width) * 2 * .pi
                let patches = 0.5 + 0.5 * sin(3 * a + 1.1 * sin(7 * a + 0.4)) * (0.7 + 0.3 * sin(11 * a + 2))
                let alpha = 0.32 * band * patches
                let index = (y * width + x) * 4
                pixels[index] = focusByte(haze.r * alpha)
                pixels[index + 1] = focusByte(haze.g * alpha)
                pixels[index + 2] = focusByte(haze.b * alpha)
                pixels[index + 3] = focusByte(alpha)
            }
        }
        return pixels
    }
}
