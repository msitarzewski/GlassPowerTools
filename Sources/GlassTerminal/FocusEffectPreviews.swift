//
//  FocusEffectPreviews.swift
//  Glass Power Tools — GlassTerminal
//
//  The library's pictures of the effects from the visualizer's list (2026-12-18): what the person
//  sees as each opens, from a standing person's eyes, the camera `FocusEnvironmentArt.preview` uses.
//  Those in the person's room are drawn in the stand-in room Contours' picture uses, at a moment
//  when each shows itself well; the two worlds as they are. From the effects' own functions, so a
//  picture is what the effect draws, not a painting of it. Pure arithmetic, the same in tests.
//

import Foundation
import simd

nonisolated enum FocusEffectPreviews {
    typealias Color = FocusEnvironmentArt.Color

    /// The picture's pixels, `width` wide and half as tall, RGBA, rows from the top; nil for a
    /// built-in `FocusEnvironmentArt.preview` draws itself.
    static func pixels(_ environment: FocusBuiltInEnvironment, width: Int) -> [UInt8]? {
        let camera = camera(for: environment, width: width)
        switch environment {
        case .paint: return room(camera) { hit, color in paint(hit, over: color) }
        case .stainedGlass: return room(camera, stainedGlass())
        case .wireframe: return room(camera, wireframe())
        case .lava: return objects(camera, lava())
        case .quicksilver: return objects(camera, quicksilver())
        case .anemone: return objects(camera, anemone())
        case .bubbles: return objects(camera, bubbles())
        case .tunnel: return tunnel(camera)
        case .dunes: return dunes(camera)
        case .dimmed, .nightSky, .dusk, .grid, .studio, .aurora, .contours: return nil
        }
    }

    // MARK: - The camera

    /// Each picture's camera: the anemone's looks down at it, standing under the windows
    /// (`FocusAnemone.size`), where one looking ahead sees none of it.
    static func camera(for environment: FocusBuiltInEnvironment, width: Int) -> Camera {
        environment == .anemone ? Camera(width: width, pitch: -24) : Camera(width: width)
    }

    /// At a standing person's eyes, looking ahead (−Z) and a little up, 100° across.
    struct Camera {
        let width: Int, height: Int
        let eye = SIMD3<Double>(0, FocusEnvironmentArt.eyeHeight, 0)
        let focal: Double
        let right = SIMD3<Double>(1, 0, 0), up: SIMD3<Double>, forward: SIMD3<Double>

        /// `pitch` degrees up: the anemone's looks down at it, under the windows (`FocusAnemone.size`).
        init(width: Int, pitch degrees: Double = 8) {
            self.width = width
            height = width / 2
            let fieldOfView = 100.0 * .pi / 180, pitch = degrees * .pi / 180
            focal = Double(width) / 2 / tan(fieldOfView / 2)
            up = [0, cos(pitch), sin(pitch)]
            forward = [0, sin(pitch), -cos(pitch)]
        }

        /// The direction through pixel (`x`, `y`), unit length.
        func ray(_ x: Int, _ y: Int) -> SIMD3<Double> {
            let px = Double(x) + 0.5 - Double(width) / 2, py = Double(height) / 2 - Double(y) - 0.5
            return simd_normalize(right * px + up * py + forward * focal)
        }

        /// Where `point` falls in the picture, and how far ahead of the eye it is; nil behind.
        func project(_ point: SIMD3<Double>) -> (x: Double, y: Double, depth: Double)? {
            let toPoint = point - eye
            let depth = simd_dot(toPoint, forward)
            guard depth > 0.05 else { return nil }
            let px = simd_dot(toPoint, right) * focal / depth, py = simd_dot(toPoint, up) * focal / depth
            return (px + Double(width) / 2 - 0.5, Double(height) / 2 - py - 0.5, depth)
        }
    }

    // MARK: - The stand-in room

    /// Where a ray meets the stand-in room (`FocusContours.standInRoom()`'s walls, floor and ceiling).
    struct RoomHit {
        let point: SIMD3<Double>
        /// The axis the surface faces along: 0 a wall facing along x, 1 the floor or ceiling, 2 a wall facing along z.
        let axis: Int
        let distance: Double
    }

    static let roomLow = SIMD3<Double>(-2.4, 0, -3.2), roomHigh = SIMD3<Double>(2.6, 2.7, 2.2)

    static func roomHit(from eye: SIMD3<Double>, _ direction: SIMD3<Double>) -> RoomHit {
        var best = Double.infinity, axis = 1
        for index in 0..<3 where direction[index] != 0 {
            let wall = direction[index] > 0 ? roomHigh[index] : roomLow[index]
            let t = (wall - eye[index]) / direction[index]
            if t < best { best = t; axis = index }
        }
        return RoomHit(point: eye + direction * best, axis: axis, distance: best)
    }

    /// The room as Dimmed Room's picture has it: grey, lighter toward the floor.
    static func roomColor(y: Int, height: Int) -> Color {
        Color.mix(Color(0.10, 0.10, 0.11), Color(0.20, 0.20, 0.22), Double(y) / Double(height))
    }

    /// The stand-in room with `light` laid on its surfaces.
    static func room(_ camera: Camera, _ light: (RoomHit, Color) -> Color) -> [UInt8] {
        draw(camera) { x, y in
            light(roomHit(from: camera.eye, camera.ray(x, y)), roomColor(y: y, height: camera.height))
        }
    }

    // MARK: Paint

    static func paint(_ hit: RoomHit, over color: Color) -> Color {
        var color = color
        for coat in FocusPaint.coats {
            let (u, v) = planar(hit, size: Double(coat.size))
            let (paint, alpha) = FocusPaint.paint(coat, u: wrap(u), v: wrap(-v))
            color = Color.mix(color, paint, alpha)
        }
        return color
    }

    /// As `FocusRoomProjection.planar` maps a surface, in RealityKit's coordinates (up is toward 1).
    static func planar(_ hit: RoomHit, size: Double) -> (Double, Double) {
        let p = hit.point / size
        switch hit.axis {
        case 1: return (p.x, p.z)
        case 0: return (p.z, -p.y)
        default: return (p.x, -p.y)
        }
    }

    // MARK: Stained Glass

    static func stainedGlass() -> (RoomHit, Color) -> Color {
        let (light, aim) = FocusStainedGlass.light(for: .standing)
        return { hit, color in
            let coordinate = FocusRoomProjection.projected(SIMD3<Float>(hit.point), light: light, aim: aim,
                                                           spread: FocusStainedGlass.spread)
            let u = Double(coordinate.x), v = 1 - Double(coordinate.y)
            guard (0...1).contains(u), (0...1).contains(v) else { return color }
            let (glass, alpha) = FocusStainedGlass.light(u: u, v: v)
            // Light adds to the wall it falls on.
            return color + glass * (alpha * 0.9)
        }
    }

    // MARK: Wireframe

    static func wireframe() -> (RoomHit, Color) -> Color {
        let head = FocusHeadPlace.standing
        let rains = FocusWireframe.rains.map { rain in
            (rain, FocusWireframe.pixels(rain), FocusWireframe.columns * FocusWireframe.cellWidth,
             FocusWireframe.rows * FocusWireframe.cellHeight)
        }
        return { hit, base in
            // The room shown through, darker, as it is under the effect.
            var color = base * 0.45
            // The sensed mesh's lines: here a grid of half-metre squares with a diagonal each.
            let (a, b) = planar(hit, size: 0.5)
            let fa = a - a.rounded(.down), fb = b - b.rounded(.down)
            let edge = min(fa, 1 - fa, fb, 1 - fb, abs(fa - fb) / 1.41)
            let width = 0.012 * max(1, hit.distance / 2)
            let line = focusSmooth((width - edge) / width + 0.5)
            color = Color.mix(color, FocusWireframe.lineColor, line * Double(FocusWireframe.lineOpacity))
            // The rain, mapped around the head as `FocusRoomMapping.around` does.
            let bearing = head.bearing(of: SIMD3<Float>(hit.point) - head.position)
            for (rain, pixels, width, height) in rains {
                let u = Double(bearing.azimuth + 180) / 360 * Double(rain.repeatsAround)
                let v = Double(bearing.elevation + 90) / 180 * Double(rain.repeatsDown)
                let x = Int(wrap(u) * Double(width)), y = Int((1 - wrap(v)) * Double(height))
                let index = (min(height - 1, y) * width + min(width - 1, x)) * 4
                let alpha = Double(pixels[index + 3]) / 255
                guard alpha > 0 else { continue }
                let lit = Color(Double(pixels[index]) / 255, Double(pixels[index + 1]) / 255, Double(pixels[index + 2]) / 255)
                color = color * (1 - alpha) + lit
            }
            return color
        }
    }

    // MARK: - Objects in the room

    /// Something round in the room as the picture shows it: its middle and size in the picture,
    /// how far, and how a point on it is coloured, given where on its disc (−1…1 each way, up
    /// positive) and the room's colour behind it; nil where it is clear.
    struct Shape {
        let x: Double, y: Double, radiusX: Double, radiusY: Double, depth: Double
        let shade: (_ across: Double, _ up: Double, _ behind: Color) -> Color?
    }

    /// The stand-in room, dimmed as these are shown, with `shapes` in it, the farthest first.
    static func objects(_ camera: Camera, _ shapes: (Camera) -> [Shape]) -> [UInt8] {
        let drawn = shapes(camera).sorted { $0.depth > $1.depth }
        return draw(camera) { x, y in
            var color = roomColor(y: y, height: camera.height) * 0.6
            for shape in drawn {
                let across = (Double(x) - shape.x) / shape.radiusX, up = (shape.y - Double(y)) / shape.radiusY
                guard across * across + up * up <= 1, let shaded = shape.shade(across, up, color) else { continue }
                color = shaded
            }
            return color
        }
    }

    /// A round shape at `center` of `radius` metres (`stretch` taller and narrower), in the picture.
    static func disc(_ camera: Camera, center: SIMD3<Float>, radius: Float, stretch: Float = 1,
                     shade: @escaping (Double, Double, Color) -> Color?) -> Shape? {
        guard let place = camera.project(SIMD3<Double>(center)) else { return nil }
        let size = Double(radius) * camera.focal / place.depth
        return Shape(x: place.x, y: place.y, radiusX: size / Double(stretch).squareRoot(), radiusY: size * Double(stretch),
                     depth: place.depth, shade: shade)
    }

    /// A person standing where the camera is, facing 90° to its left: what is to their right, where Lava's
    /// blobs, the Quicksilver ball and the bubbles are clear of their windows (`FocusWindowsAhead`), is
    /// ahead of the camera.
    static let turned = FocusHeadPlace(position: FocusHeadPlace.standing.position, forward: [-1, 0, 0])

    /// Lit from above and in front: how much a point on a disc faces the light, 0…1.
    static func lit(_ across: Double, _ up: Double) -> (facing: Double, toward: Double) {
        let out = max(0, 1 - across * across - up * up).squareRoot()
        let light = simd_normalize(SIMD3<Double>(-0.35, 0.75, 0.55))
        let facing = max(0, simd_dot(SIMD3<Double>(across, up, out), light))
        return (facing, out)
    }

    static func lava() -> (Camera) -> [Shape] {
        { camera in
            FocusLava.blobs.compactMap { blob in
                let (position, stretch) = FocusLava.place(blob, at: 40, head: turned)
                return disc(camera, center: position, radius: blob.radius, stretch: stretch) { across, up, _ in
                    let (facing, toward) = lit(across, up)
                    // Glowing from within, brightest where it is thickest, its edge darker.
                    let glow = 0.55 + 0.45 * toward
                    return blob.color * (glow * (0.75 + 0.35 * facing)) + Color(1, 0.9, 0.7) * (0.25 * pow(facing, 24))
                }
            }
        }
    }

    static func quicksilver() -> (Camera) -> [Shape] {
        { camera in
            let center = FocusQuicksilver.center(at: 0, head: turned)
            var shapes = [disc(camera, center: center, radius: FocusQuicksilver.radius, shade: chrome)]
            for droplet in FocusQuicksilver.droplets {
                shapes.append(disc(camera, center: FocusQuicksilver.droplet(droplet, at: 5, head: turned),
                                   radius: droplet.radius, shade: chrome))
            }
            return shapes.compactMap { $0 }
        }
    }

    /// A mirror ball: the room reflected, the ceiling's light above its middle and the floor below,
    /// a sharp highlight, dark at its rim.
    static func chrome(_ across: Double, _ up: Double, _ behind: Color) -> Color? {
        let (facing, toward) = lit(across, up)
        // The reflected direction's height: up for the top half, bending away toward the rim.
        let reflected = up * (2 - toward)
        let room = reflected > 0.05 ? Color.mix(Color(0.55, 0.56, 0.60), Color(0.85, 0.86, 0.90), min(1, reflected))
                                    : Color.mix(Color(0.20, 0.20, 0.22), Color(0.10, 0.10, 0.11), min(1, -reflected))
        let fresnel = 0.75 + 0.25 * pow(1 - toward, 3)
        return room * fresnel + Color(1, 1, 1) * pow(facing, 60)
    }

    static func anemone() -> (Camera) -> [Shape] {
        { camera in
            let head = FocusHeadPlace.standing
            let foot = head.point(forward: FocusAnemone.forward, height: 0)
            let gradient = FocusAnemone.gradientPixels(rows: 64)
            func color(_ along: Double) -> Color {
                let row = min(63, max(0, Int((1 - along) * 64)))
                let index = row * 4 * 4
                return Color(Double(gradient[index]) / 255, Double(gradient[index + 1]) / 255, Double(gradient[index + 2]) / 255)
            }
            // The anemone faces the person: its own +Z toward them.
            let turn = head.yaw, size = FocusAnemone.size(for: head)
            func placed(_ unscaled: SIMD3<Float>) -> SIMD3<Float> {
                let point = unscaled * size
                let x = point.x * cos(turn) + point.z * sin(turn), z = -point.x * sin(turn) + point.z * cos(turn)
                return foot + SIMD3<Float>(x, point.y, z)
            }
            var shapes: [Shape] = []
            // The stalk: a column of discs from the foot to the crown.
            for step in 0...12 {
                let t = Float(step) / 12
                let radius = FocusAnemone.footRadius + (FocusAnemone.crownRadius - FocusAnemone.footRadius) * t
                let along = Double(t) * Double(FocusAnemone.crownCoordinate)
                if let shape = disc(camera, center: placed([0, FocusAnemone.stalkHeight * t, 0]), radius: radius * 0.9 * size,
                                    shade: { across, up, _ in color(along) * (0.45 + 0.55 * lit(across, up).facing) }) {
                    shapes.append(shape)
                }
            }
            // Each tentacle: discs along its centreline, thinning to its tip.
            for tentacle in FocusAnemone.tentacles {
                let line = FocusAnemone.centerline(tentacle, at: 30)
                for index in 0..<(line.count - 1) {
                    for part in 0..<3 {
                        let t = Float(part) / 3
                        let point = line[index] + (line[index + 1] - line[index]) * t
                        let progress = (Float(index) + t) / Float(line.count - 1)
                        let along = Double(FocusAnemone.crownCoordinate) + Double(progress) * (1 - Double(FocusAnemone.crownCoordinate))
                        let radius = FocusAnemone.thickness * (1 - 0.6 * progress) * size
                        if let shape = disc(camera, center: placed(point), radius: radius,
                                            shade: { across, up, _ in color(along) * (0.6 + 0.5 * lit(across, up).facing) }) {
                            shapes.append(shape)
                        }
                    }
                }
            }
            return shapes
        }
    }

    static func bubbles() -> (Camera) -> [Shape] {
        let size = 128
        let picture = FocusBubbles.pixels(size: size)
        return { camera in
            FocusBubbles.bubbles.compactMap { bubble in
                let (position, opacity) = FocusBubbles.place(bubble, at: 20, head: turned)
                guard opacity > 0.02 else { return nil }
                return disc(camera, center: position, radius: bubble.radius) { across, up, behind in
                    let x = min(size - 1, Int((across + 1) / 2 * Double(size))), y = min(size - 1, Int((1 - up) / 2 * Double(size)))
                    let index = (y * size + x) * 4
                    let alpha = Double(picture[index + 3]) / 255 * Double(opacity)
                    let lit = Color(Double(picture[index]) / 255, Double(picture[index + 1]) / 255,
                                    Double(picture[index + 2]) / 255) * Double(opacity)
                    return behind * (1 - alpha) + lit
                }
            }
        }
    }

    // MARK: - Tunnel

    static func tunnel(_ camera: Camera) -> [UInt8] {
        let sky = FocusEnvironmentArt.skyPixels(.tunnel, width: 2048)
        let radius = Double(FocusTunnel.radius), axis = Double(FocusTunnel.axisHeight)
        let seconds = 4.0
        let turn = Double(FocusTunnel.beamTurn(at: seconds))
        let far = SIMD3<Double>(0, axis, -Double(FocusTunnel.farthest))
        let toFar = simd_normalize(far - camera.eye)
        return draw(camera) { x, y in
            let direction = camera.ray(x, y)
            var color: Color
            if direction.y < 0 {
                let distance = camera.eye.y / -direction.y
                color = FocusEnvironmentArt.floorColor(.tunnel, distance: distance * hypot(direction.x, direction.z))
            } else {
                color = FocusEnvironmentArt.sample(sky, width: 2048, height: 1024,
                                                   longitude: atan2(direction.x, -direction.z) * 180 / .pi,
                                                   altitude: asin(direction.y) * 180 / .pi)
            }
            // The far end's light.
            let apart = acos(min(1, simd_dot(direction, toFar))) * 180 / .pi
            color = color + Color(0.75, 0.55, 1.00) * (0.55 * exp(-pow(apart / 1.2, 2)) + 0.12 * exp(-pow(apart / 6, 2)))
            // Where the ray meets the tube the rings stand round.
            let oy = camera.eye.y - axis
            let a = direction.x * direction.x + direction.y * direction.y
            let b = 2 * oy * direction.y, c = oy * oy - radius * radius
            guard a > 1e-9 else { return color }
            let t = (-b + (b * b - 4 * a * c).squareRoot()) / (2 * a)
            let z = direction.z * t
            // Down the middle the floor comes first.
            if direction.y < 0, camera.eye.y / -direction.y < t { return color }
            // The nearest ring, and how near in the picture: a ring is a line `thickness` wide.
            let index = ((Double(FocusTunnel.behind) - z) / Double(FocusTunnel.spacing)).rounded()
            if index >= 0, index < Double(FocusTunnel.ringCount) {
                let ringPlace = Double(FocusTunnel.ringPlace(Int(index)))
                let apart = abs(z - ringPlace)
                let pixel = t / camera.focal * 1.4
                let width = max(Double(FocusTunnel.thickness) * 2.2, pixel)
                let cover = exp(-pow(apart / width, 2)) * min(1, Double(FocusTunnel.thickness) * 2.2 / pixel)
                let light = Double(FocusTunnel.brightness(at: Float(ringPlace), seconds: seconds))
                let ring = FocusTunnel.colors[Int(index) % FocusTunnel.colors.count]
                color = color + ring * (cover * light * 1.6)
            }
            // The beams along the walls.
            let around = atan2(camera.eye.y - axis + direction.y * t, direction.x * t)
            for beam in 0..<FocusTunnel.beams {
                let at = Double(beam) / Double(FocusTunnel.beams) * 2 * .pi + turn
                var apart = abs(around - at).truncatingRemainder(dividingBy: 2 * .pi)
                apart = min(apart, 2 * .pi - apart) * radius
                let pixel = t / camera.focal
                color = color + FocusTunnel.beamColor * (0.10 * exp(-pow(apart / max(0.03, pixel), 2)) * exp(-t / 45))
            }
            return color
        }
    }

    // MARK: - Dunes

    static func dunes(_ camera: Camera) -> [UInt8] {
        let sky = FocusEnvironmentArt.skyPixels(.dunes, width: 2048)
        let reach = Double(FocusDunes.halfWidth)
        return draw(camera) { x, y in
            let direction = camera.ray(x, y)
            // Walk out along the ray until it is under the sand, then back to where it met it.
            var t = 0.5, last = 0.0
            while t < reach * 1.4 {
                let point = camera.eye + direction * t
                guard abs(point.x) < reach, abs(point.z) < reach else { break }
                if point.y < FocusDunes.height(x: point.x, z: point.z) {
                    var low = last, high = t
                    for _ in 0..<6 {
                        let middle = (low + high) / 2, p = camera.eye + direction * middle
                        if p.y < FocusDunes.height(x: p.x, z: p.z) { high = middle } else { low = middle }
                    }
                    let hit = camera.eye + direction * high
                    return FocusDunes.color(x: hit.x, z: hit.z, steps: 24)
                }
                last = t
                t += max(0.25, t * 0.03)
            }
            return FocusEnvironmentArt.sample(sky, width: 2048, height: 1024,
                                              longitude: atan2(direction.x, -direction.z) * 180 / .pi,
                                              altitude: asin(direction.y) * 180 / .pi)
        }
    }

    // MARK: - Shared

    /// The picture, each pixel's colour from `color`.
    static func draw(_ camera: Camera, _ color: (Int, Int) -> Color) -> [UInt8] {
        var pixels = [UInt8](repeating: 255, count: camera.width * camera.height * 4)
        for y in 0..<camera.height {
            for x in 0..<camera.width {
                let shade = color(x, y)
                let index = (y * camera.width + x) * 4
                pixels[index] = focusByte(shade.r)
                pixels[index + 1] = focusByte(shade.g)
                pixels[index + 2] = focusByte(shade.b)
            }
        }
        return pixels
    }

    static func wrap(_ value: Double) -> Double { value - value.rounded(.down) }
}
