//
//  FocusEffectScenes.swift
//  Glass Power Tools — GlassTerminal
//
//  The visualizer's list of effects in RealityKit (2026-12-18; their arithmetic is in
//  `FocusRoomEffects.swift`, `FocusRoomObjects.swift` and `FocusWorlds.swift`):
//
//  - On the room as visionOS senses it (`FocusRoomSensing`): each effect a stack of layers, each a
//    texture laid over the room's mesh by a mapping and moved by its offset.
//  - Objects in the room, placed from where the person's head is as it opens: meshes that change
//    shape every frame (`LowLevelMesh`), lit by the room as visionOS sees it.
//  - Two worlds, Tunnel and Dunes, on their skies as the still built-ins are.
//
//  Moved every frame by `FocusLiveMotionSystem`, by time alone; Reduce Motion holds them still.
//

import SwiftUI
import OSLog

#if os(visionOS)
import RealityKit
import QuartzCore
import UIKit
import Metal

// MARK: - Motion

/// How a layer's texture moves (`FocusLiveMotionSystem`).
enum FocusTextureMotion: Sendable {
    case still
    /// Contours' rings, outward.
    case rings
    /// Drifting, texture widths a second.
    case drift(SIMD2<Double>)
    /// Stained Glass: its light swaying a little, brightening and dimming as clouds pass.
    case swayAndBreathe
    /// One of Wireframe's rains (`FocusWireframe.rains`), falling.
    case fall(Int)
}

/// A layer whose texture moves, and when it started.
struct FocusTextureMotionComponent: Component {
    var motion: FocusTextureMotion
    var started: TimeInterval
}

/// What moves in an object effect or a world, and when it started.
struct FocusEffectComponent: Component {
    enum Part {
        case lava(Int, FocusDeformingMesh)
        case quicksilver(FocusDeformingMesh)
        case droplet(Int)
        case anemone(FocusDeformingMesh)
        case bubble(Int)
        case tunnelRing(Int)
        case tunnelBeams
        case dust
    }

    var part: Part
    var head: FocusHeadPlace
    var started: TimeInterval
}

/// A mesh whose corners are written again each frame: a wobbling ball, the anemone.
final class FocusDeformingMesh {
    struct Vertex {
        var position: SIMD3<Float>
        var normal: SIMD3<Float>
        var coordinate: SIMD2<Float>
    }

    let mesh: LowLevelMesh
    let resource: MeshResource
    let vertexCount: Int

    init(vertexCount: Int, indices: [UInt32], bounds: BoundingBox) throws {
        self.vertexCount = vertexCount
        let attributes: [LowLevelMesh.Attribute] = [
            .init(semantic: .position, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.position) ?? 0),
            .init(semantic: .normal, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.normal) ?? 16),
            .init(semantic: .uv0, format: .float2, offset: MemoryLayout<Vertex>.offset(of: \.coordinate) ?? 32),
        ]
        let descriptor = LowLevelMesh.Descriptor(vertexCapacity: vertexCount, vertexAttributes: attributes,
                                                 vertexLayouts: [.init(bufferIndex: 0, bufferStride: MemoryLayout<Vertex>.stride)],
                                                 indexCapacity: indices.count, indexType: .uint32)
        mesh = try LowLevelMesh(descriptor: descriptor)
        mesh.withUnsafeMutableIndices { raw in
            let target = raw.bindMemory(to: UInt32.self)
            for (index, value) in indices.enumerated() where index < target.count { target[index] = value }
        }
        mesh.parts.replaceAll([LowLevelMesh.Part(indexCount: indices.count, topology: .triangle, bounds: bounds)])
        resource = try MeshResource(from: mesh)
    }

    func update(positions: [SIMD3<Float>], normals: [SIMD3<Float>], coordinates: [SIMD2<Float>]) {
        let count = min(vertexCount, positions.count, normals.count, coordinates.count)
        mesh.replaceUnsafeMutableBytes(bufferIndex: 0) { raw in
            let vertices = raw.bindMemory(to: Vertex.self)
            for index in 0..<min(count, vertices.count) {
                vertices[index] = Vertex(position: positions[index], normal: normals[index], coordinate: coordinates[index])
            }
        }
    }
}

// MARK: - Textures

enum FocusEffectTextures {
    /// A picture drawn once per device and kept (`FocusEnvironmentScenes.cachedPicture`), as a texture.
    static func texture(named name: String, width: Int, height: Int,
                        pixels: @escaping @Sendable () -> [UInt8]) async throws -> TextureResource {
        let image = await Task.detached(priority: .userInitiated) {
            FocusEnvironmentScenes.cachedPicture(named: name) {
                FocusLiveScenes.picture(pixels(), width: width, height: height)
            }
        }.value
        guard let image else { throw FocusEnvironmentScenes.Problem.unreadablePicture }
        return try await TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
    }

    /// Unlit, see-through where the picture is, drawn from both sides.
    static func unlit(_ texture: TextureResource, edges: MTLSamplerAddressMode = .repeat) -> UnlitMaterial {
        let sampler = MTLSamplerDescriptor()
        sampler.sAddressMode = edges
        sampler.tAddressMode = edges
        sampler.minFilter = .linear
        sampler.magFilter = .linear
        sampler.mipFilter = .linear
        sampler.maxAnisotropy = 16
        var material = UnlitMaterial()
        material.color = .init(texture: .init(texture, sampler: .init(sampler)))
        material.blending = .transparent(opacity: .init(floatLiteral: 1))
        material.faceCulling = .none
        return material
    }

    static func color(_ color: FocusEnvironmentArt.Color, alpha: Double = 1) -> UIColor {
        UIColor(red: color.r, green: color.g, blue: color.b, alpha: alpha)
    }
}

// MARK: - On the room

/// One layer drawn on the sensed room.
struct FocusRoomLayer {
    let mapping: FocusRoomMapping
    let material: UnlitMaterial
    let motion: FocusTextureMotion
    /// Drawn this much nearer the head (1 is where the room is), so layers in the same place don't
    /// flicker over each other.
    let inset: Float
}

enum FocusRoomLooks {
    /// What `effect` draws on the room, from where the head is as it opens.
    static func layers(for effect: FocusBuiltInEnvironment, head: FocusHeadPlace) async throws -> [FocusRoomLayer] {
        switch effect {
        case .contours:
            return [FocusRoomLayer(mapping: .rings(center: head.position), material: try await FocusLiveScenes.ringsMaterial(),
                                   motion: .rings, inset: 1)]
        case .paint:
            var layers: [FocusRoomLayer] = []
            for (index, coat) in FocusPaint.coats.enumerated() {
                let size = FocusPaint.textureSize
                let texture = try await FocusEffectTextures.texture(named: "paint-coat-\(index)-1-\(size)", width: size, height: size) {
                    FocusPaint.pixels(coat, size: size)
                }
                layers.append(FocusRoomLayer(mapping: .planar(size: coat.size), material: FocusEffectTextures.unlit(texture),
                                             motion: .drift(coat.flow), inset: 1 - 0.004 * Float(index)))
            }
            return layers
        case .stainedGlass:
            let size = FocusStainedGlass.textureSize
            let texture = try await FocusEffectTextures.texture(named: "stained-glass-1-\(size)", width: size, height: size) {
                FocusStainedGlass.pixels(size: size)
            }
            let (light, aim) = FocusStainedGlass.light(for: head)
            // Outside its picture, nothing: the light falls only where the windows throw it.
            return [FocusRoomLayer(mapping: .projected(light: light, aim: aim, spread: FocusStainedGlass.spread),
                                   material: FocusEffectTextures.unlit(texture, edges: .clampToZero),
                                   motion: .swayAndBreathe, inset: 1)]
        case .wireframe:
            var lines = UnlitMaterial(color: FocusEffectTextures.color(FocusWireframe.lineColor))
            lines.blending = .transparent(opacity: .init(floatLiteral: FocusWireframe.lineOpacity))
            lines.triangleFillMode = .lines
            lines.faceCulling = .none
            var layers = [FocusRoomLayer(mapping: .asSensed, material: lines, motion: .still, inset: 1)]
            for (index, rain) in FocusWireframe.rains.enumerated() {
                let width = FocusWireframe.columns * FocusWireframe.cellWidth, height = FocusWireframe.rows * FocusWireframe.cellHeight
                let texture = try await FocusEffectTextures.texture(named: "rain-\(index)-1", width: width, height: height) {
                    FocusWireframe.pixels(rain)
                }
                layers.append(FocusRoomLayer(mapping: .around(head: head, repeatsAround: rain.repeatsAround, repeatsDown: rain.repeatsDown),
                                             material: FocusEffectTextures.unlit(texture), motion: .fall(index),
                                             inset: 0.995 - 0.004 * Float(index)))
            }
            return layers
        default:
            return []
        }
    }
}

// MARK: - Objects in the room

enum FocusRoomObjectScenes {
    /// `effect`'s objects around the head as it is now (`head`), moved by `FocusLiveMotionSystem`.
    static func make(_ effect: FocusBuiltInEnvironment, head: FocusHeadPlace) async throws -> Entity {
        let holder = Entity()
        let started = CACurrentMediaTime()
        switch effect {
        case .lava:
            let shape = FocusBall.shape(rings: 24, segments: 32)
            for (index, blob) in FocusLava.blobs.enumerated() {
                let reach = blob.radius * 1.7
                let mesh = try FocusDeformingMesh(vertexCount: shape.directions.count, indices: shape.indices,
                                                  bounds: BoundingBox(min: [-reach, -reach, -reach], max: [reach, reach, reach]))
                var material = PhysicallyBasedMaterial()
                material.baseColor = .init(tint: FocusEffectTextures.color(blob.color * 0.7))
                material.emissiveColor = .init(color: FocusEffectTextures.color(blob.color))
                material.emissiveIntensity = 0.9
                material.roughness = .init(floatLiteral: 0.35)
                material.metallic = .init(floatLiteral: 0)
                let entity = ModelEntity(mesh: mesh.resource, materials: [material])
                entity.components.set(FocusEffectComponent(part: .lava(index, mesh), head: head, started: started))
                holder.addChild(entity)
            }
        case .quicksilver:
            let shape = FocusBall.shape(rings: 40, segments: 56)
            let reach = FocusQuicksilver.radius * 1.4
            let mesh = try FocusDeformingMesh(vertexCount: shape.directions.count, indices: shape.indices,
                                              bounds: BoundingBox(min: [-reach, -reach, -reach], max: [reach, reach, reach]))
            var chrome = PhysicallyBasedMaterial()
            chrome.baseColor = .init(tint: UIColor(white: 0.94, alpha: 1))
            chrome.metallic = .init(floatLiteral: 1)
            chrome.roughness = .init(floatLiteral: 0.04)
            let ball = ModelEntity(mesh: mesh.resource, materials: [chrome])
            ball.components.set(FocusEffectComponent(part: .quicksilver(mesh), head: head, started: started))
            holder.addChild(ball)
            for (index, droplet) in FocusQuicksilver.droplets.enumerated() {
                let drop = ModelEntity(mesh: .generateSphere(radius: droplet.radius), materials: [chrome])
                drop.components.set(FocusEffectComponent(part: .droplet(index), head: head, started: started))
                holder.addChild(drop)
            }
        case .anemone:
            let first = FocusAnemone.mesh(at: 0)
            let mesh = try FocusDeformingMesh(vertexCount: first.positions.count, indices: first.indices,
                                              bounds: BoundingBox(min: [-0.8, -0.05, -0.8], max: [0.8, 1.4, 0.8]))
            mesh.update(positions: first.positions, normals: first.normals, coordinates: first.coordinates)
            let rows = 256
            let gradient = try await FocusEffectTextures.texture(named: "anemone-1-\(rows)", width: 4, height: rows) {
                FocusAnemone.gradientPixels(rows: rows)
            }
            var material = PhysicallyBasedMaterial()
            material.baseColor = .init(texture: .init(gradient))
            material.emissiveColor = .init(texture: .init(gradient))
            material.emissiveIntensity = 0.7
            material.roughness = .init(floatLiteral: 0.45)
            material.faceCulling = .none
            let anemone = ModelEntity(mesh: mesh.resource, materials: [material])
            // On the floor ahead, facing the person: its own +Z toward them.
            anemone.position = head.point(forward: FocusAnemone.forward, height: 0)
            anemone.orientation = simd_quatf(angle: head.yaw, axis: [0, 1, 0])
            anemone.scale = SIMD3<Float>(repeating: FocusAnemone.size(for: head))
            anemone.components.set(FocusEffectComponent(part: .anemone(mesh), head: head, started: started))
            holder.addChild(anemone)
        case .bubbles:
            let size = 256
            let texture = try await FocusEffectTextures.texture(named: "bubble-1-\(size)", width: size, height: size) {
                FocusBubbles.pixels(size: size)
            }
            let material = FocusEffectTextures.unlit(texture, edges: .clampToEdge)
            let plane = MeshResource.generatePlane(width: 2, height: 2)
            for (index, bubble) in FocusBubbles.bubbles.enumerated() {
                let entity = ModelEntity(mesh: plane, materials: [material])
                entity.scale = SIMD3<Float>(repeating: bubble.radius)
                entity.components.set(BillboardComponent())
                entity.components.set(OpacityComponent(opacity: 0))
                entity.components.set(FocusEffectComponent(part: .bubble(index), head: head, started: started))
                holder.addChild(entity)
            }
        default:
            break
        }
        return holder
    }
}

/// An object effect while it is shown: made from where the head is, taken away when another is chosen.
@MainActor
final class FocusRoomObjects {
    let holder = Entity()
    private var run = 0

    func start(in root: Entity, effect: FocusBuiltInEnvironment, head: FocusHeadPlace) async throws {
        stop()
        let run = self.run
        let made = try await FocusRoomObjectScenes.make(effect, head: head)
        guard self.run == run else { return }
        holder.addChild(made)
        root.addChild(holder)
    }

    func stop() {
        run &+= 1
        holder.children.removeAll()
        holder.removeFromParent()
    }
}

// MARK: - Worlds

enum FocusWorldScenes {
    /// What moves in a world, on its sky and floor (`FocusEnvironmentScenes.builtInScene`).
    static func make(_ world: FocusBuiltInEnvironment) async throws -> Entity? {
        switch world {
        case .tunnel: return try await tunnel()
        case .dunes: return try await dunes()
        default: return nil
        }
    }

    private static func tunnel() async throws -> Entity {
        let holder = Entity()
        let started = CACurrentMediaTime()
        let head = FocusHeadPlace.standing
        let ring = FocusTunnel.ringMesh()
        var descriptor = MeshDescriptor(name: "ring")
        descriptor.positions = MeshBuffers.Positions(ring.positions)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(ring.coordinates)
        descriptor.primitives = .triangles(ring.indices)
        let mesh = try MeshResource.generate(from: [descriptor])
        let materials = FocusTunnel.colors.map { color -> UnlitMaterial in
            var material = UnlitMaterial(color: FocusEffectTextures.color(color))
            material.blending = .transparent(opacity: .init(floatLiteral: 1))
            material.faceCulling = .none
            return material
        }
        for index in 0..<FocusTunnel.ringCount {
            let entity = ModelEntity(mesh: mesh, materials: [materials[index % materials.count]])
            entity.position = [0, FocusTunnel.axisHeight, FocusTunnel.ringPlace(index)]
            entity.components.set(OpacityComponent(opacity: FocusTunnel.brightness(at: FocusTunnel.ringPlace(index), seconds: 0)))
            entity.components.set(FocusEffectComponent(part: .tunnelRing(index), head: head, started: started))
            holder.addChild(entity)
        }
        // The beams along its walls, turning together about its middle.
        let beams = Entity()
        beams.position = [0, FocusTunnel.axisHeight, 0]
        let length = FocusTunnel.behind + FocusTunnel.farthest
        var beamMaterial = UnlitMaterial(color: FocusEffectTextures.color(FocusTunnel.beamColor))
        beamMaterial.blending = .transparent(opacity: .init(floatLiteral: 0.16))
        let beamMesh = MeshResource.generateBox(width: 0.018, height: 0.018, depth: length)
        for index in 0..<FocusTunnel.beams {
            let angle = Float(index) / Float(FocusTunnel.beams) * 2 * .pi
            let beam = ModelEntity(mesh: beamMesh, materials: [beamMaterial])
            let reach = FocusTunnel.radius * 0.96
            beam.position = [cos(angle) * reach, sin(angle) * reach, FocusTunnel.behind - length / 2]
            beams.addChild(beam)
        }
        beams.components.set(FocusEffectComponent(part: .tunnelBeams, head: head, started: started))
        holder.addChild(beams)
        // The light at the far end.
        let glowSize = 128
        let glowTexture = try await FocusEffectTextures.texture(named: "tunnel-glow-1-\(glowSize)", width: glowSize, height: glowSize) {
            FocusTunnel.glowPixels(size: glowSize)
        }
        let glow = ModelEntity(mesh: .generatePlane(width: 14, height: 14),
                               materials: [FocusEffectTextures.unlit(glowTexture, edges: .clampToZero)])
        glow.position = [0, FocusTunnel.axisHeight, -FocusTunnel.farthest - 2]
        glow.components.set(BillboardComponent())
        holder.addChild(glow)
        return holder
    }

    private static func dunes() async throws -> Entity {
        let holder = Entity()
        let started = CACurrentMediaTime()
        // The sand, lit once per device: its picture is its light and shadow.
        let lightSize = 768
        let light = try await FocusEffectTextures.texture(named: "dunes-light-1-\(lightSize)", width: lightSize, height: lightSize) {
            FocusDunes.lightmapPixels(size: lightSize)
        }
        let sand = FocusDunes.mesh()
        var descriptor = MeshDescriptor(name: "sand")
        descriptor.positions = MeshBuffers.Positions(sand.positions)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(sand.coordinates)
        descriptor.primitives = .triangles(sand.indices)
        var sandMaterial = UnlitMaterial()
        sandMaterial.color = .init(texture: .init(light))
        holder.addChild(ModelEntity(mesh: try MeshResource.generate(from: [descriptor]), materials: [sandMaterial]))
        // Ripples over the near sand, in three bands each fainter, so they fade rather than end.
        let rippleSize = 256
        let rippleTexture = try await FocusEffectTextures.texture(named: "dunes-ripples-1-\(rippleSize)", width: rippleSize,
                                                                  height: rippleSize) { FocusDunes.ripplePixels(size: rippleSize) }
        let near = FocusDunes.mesh(squares: 96, reach: FocusDunes.rippleReach)
        let lifted = near.positions.map { SIMD3<Float>($0.x, $0.y + 0.015, $0.z) }
        let coordinates = near.positions.map { SIMD2<Float>($0.x / FocusDunes.rippleSize, -$0.z / FocusDunes.rippleSize) }
        let reach = FocusDunes.rippleReach
        for (band, (from, to, opacity)) in [(Float(0), reach * 0.55, Float(1)), (reach * 0.55, reach * 0.78, 0.6),
                                            (reach * 0.78, reach, 0.3)].enumerated() {
            var indices: [UInt32] = []
            for start in stride(from: 0, to: near.indices.count - 2, by: 3) {
                let corners = near.indices[start..<(start + 3)]
                let middle = corners.reduce(SIMD3<Float>()) { $0 + near.positions[Int($1)] } / 3
                let distance = simd_length(SIMD2<Float>(middle.x, middle.z))
                if distance >= from, distance < to { indices += corners }
            }
            guard !indices.isEmpty else { continue }
            var ripples = MeshDescriptor(name: "ripples-\(band)")
            ripples.positions = MeshBuffers.Positions(lifted)
            ripples.textureCoordinates = MeshBuffers.TextureCoordinates(coordinates)
            ripples.primitives = .triangles(indices)
            let entity = ModelEntity(mesh: try MeshResource.generate(from: [ripples]),
                                     materials: [FocusEffectTextures.unlit(rippleTexture)])
            entity.components.set(OpacityComponent(opacity: opacity))
            entity.components.set(FocusTextureMotionComponent(motion: .drift(FocusDunes.rippleDrift), started: started))
            holder.addChild(entity)
        }
        // Dust round the horizon, inside the sky, going slowly round.
        let dustWidth = 1024
        let dustTexture = try await FocusEffectTextures.texture(named: "dunes-dust-1-\(dustWidth)", width: dustWidth,
                                                                height: dustWidth / 2) { FocusDunes.dustPixels(width: dustWidth) }
        var dustMaterial = UnlitMaterial()
        dustMaterial.color = .init(texture: .init(dustTexture))
        dustMaterial.blending = .transparent(opacity: .init(floatLiteral: 1))
        dustMaterial.faceCulling = .none
        let dust = ModelEntity(mesh: .generateSphere(radius: 600), materials: [dustMaterial])
        dust.scale = [-1, 1, 1]
        dust.position = [0, Float(FocusEnvironmentArt.eyeHeight), 0]
        dust.orientation = simd_quatf(angle: FocusEnvironmentScenes.skyTurn, axis: [0, 1, 0])
        dust.components.set(OpacityComponent(opacity: 1))
        dust.components.set(FocusEffectComponent(part: .dust, head: .standing, started: started))
        holder.addChild(dust)
        return holder
    }
}

// MARK: - Every frame

extension FocusLiveMotionSystem {
    /// A layer's texture moved.
    static func move(_ entity: Entity, _ layer: FocusTextureMotionComponent, now: TimeInterval, still: Bool) {
        let seconds = now - layer.started
        let offset: SIMD2<Float>
        switch layer.motion {
        case .still:
            return
        case .rings:
            offset = [0, FocusContours.scroll(at: seconds, reduceMotion: still)]
        case .drift(let perSecond):
            offset = FocusDrift.offset(perSecond, at: seconds, reduceMotion: still)
        case .swayAndBreathe:
            offset = FocusDrift.sway(FocusStainedGlass.sway, period: FocusStainedGlass.swayPeriod, at: seconds, reduceMotion: still)
            entity.components.set(OpacityComponent(opacity: FocusDrift.breath(
                low: FocusStainedGlass.dimmest, high: FocusStainedGlass.brightest, period: FocusStainedGlass.cloudPeriod,
                at: seconds, reduceMotion: still)))
        case .fall(let index):
            guard FocusWireframe.rains.indices.contains(index) else { return }
            offset = FocusWireframe.fall(FocusWireframe.rains[index], at: seconds, reduceMotion: still)
        }
        guard var model = entity.components[ModelComponent.self],
              var material = model.materials.first as? UnlitMaterial else { return }
        material.textureCoordinateTransform.offset = offset
        model.materials = [material]
        entity.components.set(model)
    }

    /// An object or a world's part moved, or its shape changed.
    static func move(_ entity: Entity, _ effect: FocusEffectComponent, now: TimeInterval, still: Bool) {
        let seconds = now - effect.started
        switch effect.part {
        case .lava(let index, let mesh):
            guard FocusLava.blobs.indices.contains(index) else { return }
            let blob = FocusLava.blobs[index]
            let (position, stretch) = FocusLava.place(blob, at: seconds, head: effect.head, reduceMotion: still)
            entity.position = position
            let shape = Self.ball(rings: 24, segments: 32)
            let corners = FocusBall.corners(shape, radius: blob.radius, stretch: stretch, waves: blob.waves,
                                            at: Float(still ? 0 : seconds))
            mesh.update(positions: corners.positions, normals: corners.normals, coordinates: shape.coordinates)
        case .quicksilver(let mesh):
            entity.position = FocusQuicksilver.center(at: seconds, head: effect.head, reduceMotion: still)
            let shape = Self.ball(rings: 40, segments: 56)
            let corners = FocusBall.corners(shape, radius: FocusQuicksilver.radius, waves: FocusQuicksilver.waves,
                                            at: Float(still ? 0 : seconds))
            mesh.update(positions: corners.positions, normals: corners.normals, coordinates: shape.coordinates)
        case .droplet(let index):
            guard FocusQuicksilver.droplets.indices.contains(index) else { return }
            entity.position = FocusQuicksilver.droplet(FocusQuicksilver.droplets[index], at: seconds, head: effect.head,
                                                       reduceMotion: still)
        case .anemone(let mesh):
            let shape = FocusAnemone.mesh(at: seconds, reduceMotion: still)
            mesh.update(positions: shape.positions, normals: shape.normals, coordinates: shape.coordinates)
        case .bubble(let index):
            guard FocusBubbles.bubbles.indices.contains(index) else { return }
            let (position, opacity) = FocusBubbles.place(FocusBubbles.bubbles[index], at: seconds, head: effect.head,
                                                         reduceMotion: still)
            entity.position = position
            entity.components.set(OpacityComponent(opacity: opacity))
        case .tunnelRing(let index):
            entity.components.set(OpacityComponent(opacity: FocusTunnel.brightness(at: FocusTunnel.ringPlace(index), seconds: seconds,
                                                                                    reduceMotion: still)))
        case .tunnelBeams:
            entity.orientation = simd_quatf(angle: FocusTunnel.beamTurn(at: seconds, reduceMotion: still), axis: [0, 0, 1])
        case .dust:
            let turn = still ? 0 : Float(seconds / 60 * FocusDunes.dustDrift * .pi / 180)
            entity.orientation = simd_quatf(angle: FocusEnvironmentScenes.skyTurn + turn, axis: [0, 1, 0])
            entity.components.set(OpacityComponent(opacity: FocusDrift.breath(low: FocusDunes.dustThinnest, high: 1,
                                                                              period: FocusDunes.dustPeriod, at: seconds,
                                                                              reduceMotion: still)))
        }
    }

    /// The balls' shapes, made once each.
    private static var balls: [Int: FocusBall.Shape] = [:]

    private static func ball(rings: Int, segments: Int) -> FocusBall.Shape {
        let key = rings * 1000 + segments
        if let shape = balls[key] { return shape }
        let shape = FocusBall.shape(rings: rings, segments: segments)
        balls[key] = shape
        return shape
    }
}
#endif
