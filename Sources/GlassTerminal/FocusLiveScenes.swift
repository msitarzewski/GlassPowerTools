//
//  FocusLiveScenes.swift
//  Glass Power Tools — GlassTerminal
//
//  Focus Mode's live environments in RealityKit (`FocusLiveEnvironments.swift` has their
//  arithmetic): Aurora's curtains, each on its own sphere inside Night Sky's, turned and brightened
//  every frame; and Contours, the person's room as visionOS senses it (ARKit's scene
//  reconstruction), drawn with rings whose texture moves outward every frame.
//
//  visionOS has no custom shaders for RealityKit (`CustomMaterial` is unavailable there, checked in
//  the visionOS 27.3 SDK), so the motion is what a material and an entity already offer: a texture
//  coordinate transform, an orientation, an opacity.
//

import SwiftUI
import OSLog

#if os(visionOS)
import ARKit
import RealityKit
import QuartzCore
import UIKit

enum FocusLiveScenes {
    private static var registered = false
    private static let log = Logger(subsystem: "com.glasspowertools", category: "FocusEnvironments")

    /// The components and the system that moves them, once.
    @MainActor
    static func register() {
        guard !registered else { return }
        registered = true
        FocusCurtainComponent.registerComponent()
        FocusTextureMotionComponent.registerComponent()
        FocusEffectComponent.registerComponent()
        FocusLiveMotionSystem.registerSystem()
    }

    // MARK: - Aurora

    /// Aurora's curtains, each on its own sphere, turned as the sky is so their middle is ahead.
    static func auroraCurtains() async throws -> Entity {
        let holder = Entity()
        let started = CACurrentMediaTime()
        for (index, curtain) in FocusAurora.curtains.enumerated() {
            let width = 2048
            // Drawn once per device, as the skies are; the version changes when the drawing does.
            let image = await Task.detached(priority: .userInitiated) {
                FocusEnvironmentScenes.cachedPicture(named: "aurora-curtain-\(index)-1-\(width)") {
                    picture(FocusAurora.pixels(curtain, width: width), width: width, height: width / 2)
                }
            }.value
            guard let image else { continue }
            let texture = try await TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
            var material = UnlitMaterial()
            material.color = .init(texture: .init(texture))
            material.blending = .transparent(opacity: .init(floatLiteral: 1))
            material.faceCulling = .none
            let sphere = ModelEntity(mesh: .generateSphere(radius: curtain.radius), materials: [material])
            sphere.scale = [-1, 1, 1]
            sphere.position = [0, Float(FocusEnvironmentArt.eyeHeight), 0]
            sphere.orientation = simd_quatf(angle: FocusEnvironmentScenes.skyTurn, axis: [0, 1, 0])
            sphere.components.set(FocusCurtainComponent(index: index, turn: FocusEnvironmentScenes.skyTurn, started: started))
            sphere.components.set(OpacityComponent(opacity: FocusAurora.brightest))
            holder.addChild(sphere)
        }
        return holder
    }

    // MARK: - Contours

    /// The rings' material: their texture repeating down, laid over the room.
    static func ringsMaterial() async throws -> UnlitMaterial {
        let width = 4, height = FocusContours.rowsPerRing * FocusContours.ringsPerTurn
        guard let image = picture(FocusContours.texturePixels(width: width), width: width, height: height) else {
            throw FocusEnvironmentScenes.Problem.unreadablePicture
        }
        let texture = try await TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
        let sampler = MTLSamplerDescriptor()
        sampler.sAddressMode = .repeat
        sampler.tAddressMode = .repeat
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

    /// A piece of the room as a layer draws it (`FocusRoomProjection.map`, made away from the main
    /// thread); `MeshDescriptor` isn't Sendable, so it is made from this on the main thread.
    static func descriptor(_ mapped: FocusRoomProjection.Mapped) -> MeshDescriptor {
        var mesh = MeshDescriptor(name: "room")
        mesh.positions = MeshBuffers.Positions(mapped.positions)
        mesh.textureCoordinates = MeshBuffers.TextureCoordinates(mapped.coordinates)
        mesh.primitives = .triangles(mapped.indices)
        return mesh
    }

    /// RGBA pixels, premultiplied, as a picture.
    nonisolated static func picture(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// One of Aurora's curtains: which, the sky's own turn it starts from, and when it started.
struct FocusCurtainComponent: Component {
    var index: Int
    var turn: Float
    var started: TimeInterval
}

/// Every frame: each curtain turned and brightened, each layer on the room moved, each object and
/// world's part moved or reshaped (`FocusEffectScenes.swift`). Reduce Motion holds them all still.
struct FocusLiveMotionSystem: System {
    private static let curtains = EntityQuery(where: .has(FocusCurtainComponent.self))
    private static let layers = EntityQuery(where: .has(FocusTextureMotionComponent.self))
    private static let effects = EntityQuery(where: .has(FocusEffectComponent.self))

    init(scene: RealityKit.Scene) {}

    func update(context: SceneUpdateContext) {
        let now = CACurrentMediaTime()
        let still = UIAccessibility.isReduceMotionEnabled
        for entity in context.entities(matching: Self.curtains, updatingSystemWhen: .rendering) {
            guard let curtain = entity.components[FocusCurtainComponent.self],
                  FocusAurora.curtains.indices.contains(curtain.index) else { continue }
            let motion = FocusAurora.motion(FocusAurora.curtains[curtain.index], at: now - curtain.started, reduceMotion: still)
            entity.orientation = simd_quatf(angle: curtain.turn + motion.yaw, axis: [0, 1, 0])
            entity.components.set(OpacityComponent(opacity: motion.strength))
        }
        for entity in context.entities(matching: Self.layers, updatingSystemWhen: .rendering) {
            guard let layer = entity.components[FocusTextureMotionComponent.self] else { continue }
            Self.move(entity, layer, now: now, still: still)
        }
        for entity in context.entities(matching: Self.effects, updatingSystemWhen: .rendering) {
            guard let effect = entity.components[FocusEffectComponent.self] else { continue }
            Self.move(entity, effect, now: now, still: still)
        }
    }
}

/// The person's room as an effect draws on it (Contours, Paint, Stained Glass, Wireframe): sensed by
/// ARKit's scene reconstruction while Focus Mode shows it, each piece of the room's mesh drawn with
/// each of the effect's layers (`FocusRoomLooks`). A session and provider for each run, as ARKit
/// asserts when a stopped provider runs again (`GlassHeadTracker`).
@MainActor
final class FocusRoomSensing {
    /// Where the room's pieces are: at the space's origin, never moved by walking, as the room
    /// doesn't move.
    let holder = Entity()
    private var session: ARKitSession?
    private var updates: Task<Void, Never>?
    /// Each piece's entities, one for each layer.
    private var pieces: [UUID: [ModelEntity]] = [:]
    /// Each piece's latest reading, so an older one finishing late isn't shown over it.
    private var versions: [UUID: Int] = [:]
    /// Counts starts and stops, so a piece readied for an earlier run is dropped.
    private var run = 0
    private var layers: [FocusRoomLayer] = []
    private var head = FocusHeadPlace.standing
    private var started: TimeInterval = 0
    private static let log = Logger(subsystem: "com.glasspowertools", category: "FocusEnvironments")

    var isSensing: Bool { session != nil || !pieces.isEmpty }

    /// Starts drawing `effect` on the room around `head`, where the person's head is. Returns what
    /// couldn't be done, in words for the person, or nil.
    func start(in root: Entity, effect: FocusBuiltInEnvironment, head: FocusHeadPlace) async -> String? {
        stop()
        let run = self.run
        root.addChild(holder)
        self.head = head
        started = CACurrentMediaTime()
        let name = effect.title
        do {
            let layers = try await FocusRoomLooks.layers(for: effect, head: head)
            guard self.run == run else { return nil }
            self.layers = layers
        } catch {
            Self.log.error("\(name, privacy: .public) couldn't be made: \(String(describing: error), privacy: .public)")
            return "\(name) couldn't be drawn. Choose it again from the moon's menu."
        }
        #if targetEnvironment(simulator)
        // `--demo-stand-in-room`: a room to look at the effect on in the simulator, which senses none.
        if ProcessInfo.processInfo.arguments.contains("--demo-stand-in-room") {
            let room = FocusContours.standInRoom()
            place(id: UUID(), positions: room.positions, indices: room.indices, placement: matrix_identity_float4x4)
            Self.log.info("\(name, privacy: .public): the simulator's stand-in room")
            return nil
        }
        #endif
        Self.log.info("\(name, privacy: .public): scene reconstruction supported \(SceneReconstructionProvider.isSupported, privacy: .public)")
        guard SceneReconstructionProvider.isSupported else {
            return "\(name) draws on your room, and this device can't sense it. On Vision Pro, choose \(name) again."
        }
        let session = ARKitSession()
        let provider = SceneReconstructionProvider()
        self.session = session
        let answers = await session.requestAuthorization(for: SceneReconstructionProvider.requiredAuthorizations)
        guard self.session === session else { return nil }
        Self.log.info("\(name, privacy: .public): surroundings \(String(describing: answers), privacy: .public)")
        guard answers.values.allSatisfy({ $0 == .allowed }) else {
            self.session = nil
            return "\(name) draws on your room, so it needs to sense your walls and furniture. Turn on Glass Power Tools in Settings ▸ Privacy & Security ▸ Surroundings, then choose \(name) again."
        }
        do {
            try await session.run([provider])
        } catch {
            Self.log.error("\(name, privacy: .public): scene reconstruction couldn't start: \(String(describing: error), privacy: .public)")
            if self.session === session { self.session = nil }
            return "\(name) couldn't sense your room. Close Focus Mode and open it again."
        }
        guard self.session === session else { return nil }
        updates = Task { [weak self] in
            for await update in provider.anchorUpdates {
                guard let self, !Task.isCancelled else { return }
                self.apply(update)
            }
        }
        return nil
    }

    func stop() {
        run &+= 1
        updates?.cancel()
        updates = nil
        session?.stop()
        session = nil
        holder.children.removeAll()
        pieces = [:]
        versions = [:]
        layers = []
        holder.removeFromParent()
    }

    private func apply(_ update: AnchorUpdate<MeshAnchor>) {
        let anchor = update.anchor
        switch update.event {
        case .added, .updated:
            let geometry = anchor.geometry
            guard geometry.faces.primitive == .triangle else { return }
            place(id: anchor.id, positions: Self.positions(geometry.vertices), indices: Self.indices(geometry.faces),
                  placement: anchor.originFromAnchorTransform)
        case .removed:
            versions[anchor.id] = (versions[anchor.id] ?? 0) &+ 1
            pieces.removeValue(forKey: anchor.id)?.forEach { $0.removeFromParent() }
        }
    }

    /// A piece of the room, mapped for each layer away from the main thread, then shown, unless a
    /// newer reading of the same piece, or a stop, came first.
    private func place(id: UUID, positions: [SIMD3<Float>], indices: [UInt32], placement: simd_float4x4) {
        let version = (versions[id] ?? 0) &+ 1
        versions[id] = version
        let run = self.run
        let mappings = layers.map(\.mapping)
        Task { [weak self] in
            let ready = await Task.detached(priority: .userInitiated) {
                mappings.map { FocusRoomProjection.map(positions: positions, indices: indices, placement: placement, mapping: $0) }
            }.value
            guard let self, self.run == run, self.versions[id] == version, ready.count == self.layers.count else { return }
            let entities = self.pieces[id] ?? self.layers.map { layer in
                let made = ModelEntity()
                made.components.set(FocusTextureMotionComponent(motion: layer.motion, started: self.started))
                self.holder.addChild(made)
                return made
            }
            self.pieces[id] = entities
            for (index, layer) in self.layers.enumerated() {
                guard let mapped = ready[index],
                      let mesh = try? MeshResource.generate(from: [FocusLiveScenes.descriptor(mapped)]) else { continue }
                entities[index].model = ModelComponent(mesh: mesh, materials: [layer.material])
                entities[index].transform = Transform(matrix: self.towardHead(layer.inset) * placement)
            }
        }
    }

    /// Everything brought `inset` of the way toward the head (1 leaves it where it is).
    private func towardHead(_ inset: Float) -> simd_float4x4 {
        guard inset != 1 else { return matrix_identity_float4x4 }
        var move = matrix_identity_float4x4
        move.columns.3 = SIMD4<Float>(head.position * (1 - inset), 1)
        var scale = matrix_identity_float4x4
        scale.columns.0.x = inset
        scale.columns.1.y = inset
        scale.columns.2.z = inset
        return move * scale
    }

    /// A sensed mesh's corners, read from its buffer.
    private static func positions(_ source: GeometrySource) -> [SIMD3<Float>] {
        guard source.format == .float3 else { return [] }
        let base = source.buffer.contents().advanced(by: source.offset)
        return (0..<source.count).map { index in
            let corner = base.advanced(by: index * source.stride).assumingMemoryBound(to: Float.self)
            return [corner[0], corner[1], corner[2]]
        }
    }

    /// A sensed mesh's triangles, three corners each, read from its buffer.
    private static func indices(_ element: GeometryElement) -> [UInt32] {
        let count = element.count * element.primitive.indexCount
        let base = element.buffer.contents()
        switch element.bytesPerIndex {
        case 4:
            let indices = base.assumingMemoryBound(to: UInt32.self)
            return (0..<count).map { indices[$0] }
        case 2:
            let indices = base.assumingMemoryBound(to: UInt16.self)
            return (0..<count).map { UInt32(indices[$0]) }
        default:
            return []
        }
    }
}
#endif
