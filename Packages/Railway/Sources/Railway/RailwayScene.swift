import CoreGraphics
import Foundation
import GameCore
import RealityKit
import simd

/// The model railway in RealityKit: lays out a ``RailwayState`` and moves its parts when the state changes.
///
/// Knows nothing about the screen it is drawn on; ``RailwayRenderer`` draws it, only when ``needsFrame``.
@MainActor
final class RailwayScene {
    /// Everything on the table, and the light on it.
    let root = Entity()
    let camera = Entity()

    private let timeline = Timeline()
    private let materials: RailwayMaterials
    private let sun = Entity()
    private let ground: ModelEntity
    private let tracks: Entity
    private let crate: Entity
    private let station: Entity
    private let clockTower: Entity
    private let landscape: [Entity]
    private let gantries: Entity
    private var trips: [StationCode: (plan: RailwayTrip, entity: Entity)] = [:]
    private var state: RailwayState?
    private var size = CGSize(width: 1, height: 1)
    private var margins = RailwayMargins()
    /// Where the camera leans now, and where it is going.
    private var lean = (now: SIMD2<Float>.zero, target: SIMD2<Float>.zero)

    /// The most a movement goes on in one frame. A slow device, or an app come back to, plays it slower instead of
    /// missing it.
    private static let longestStep: TimeInterval = 0.06

    /// Builds the models off the main actor, so nothing else on the screen waits for them.
    init() async throws {
        let models = await RailwayModels.build()
        materials = try await RailwayMaterials()
        tracks = try await Self.entity(models.tracks)
        crate = try await Self.entity(models.crate)
        station = try await Self.entity(models.station)
        clockTower = try await Self.entity(models.clockTower)
        station.addChild(clockTower)
        station.isEnabled = false

        var landscape: [Entity] = []
        for (model, place) in models.landscape {
            let part = try await Self.entity(model)
            part.transform = Transform(matrix: place)
            landscape.append(part)
        }
        self.landscape = landscape

        gantries = Entity()
        let gantry = try await Self.entity(models.gantry)
        for distance in RailwayLayout.gantries {
            let copy = gantry.clone(recursive: true)
            copy.position.x = -distance
            gantries.addChild(copy)
        }

        ground = ModelEntity(mesh: .generatePlane(width: 160, depth: 90), materials: [materials.ground])
        camera.components.set(OrthographicCameraComponent())
        // As on the website: from high on the left, in front.
        sun.look(at: [-6, 0, 0], from: [-13, 24, 15], relativeTo: nil)

        for part in [ground, tracks, crate, station, gantries, sun, camera] + landscape { root.addChild(part) }
        placeCamera()
        setDark(false)
    }

    // MARK: Drawing

    /// Whether something changed since the last ``advance(by:)``, or still moves.
    private(set) var needsFrame = true

    /// The light around the table, for the renderer.
    var environment: EnvironmentResource { materials.environment }
    var environmentExponent: Float { materials.environmentExponent }
    /// The color the table stands on, the same as the screen around it.
    var groundColor: CGColor { materials.palette.ground.cgColor }

    /// Moves everything on by `interval` seconds, for the next frame.
    func advance(by interval: TimeInterval) {
        let step = min(interval, Self.longestStep)
        timeline.advance(by: step)
        let isLeaning = follow(by: Float(step))
        needsFrame = timeline.isMoving || isLeaning
    }

    /// Leans the camera with the phone: x to the left around the table, y up over it, both from -1 to 1. It follows
    /// smoothly.
    func setLean(_ target: SIMD2<Float>) {
        guard target != lean.target else { return }
        lean.target = target
        needsFrame = true
    }

    /// Moves the camera towards its lean. Whether it still has some way to go.
    private func follow(by step: Float) -> Bool {
        let left = lean.target - lean.now
        guard left != .zero else { return false }
        let hasArrived = length(left) < 0.002
        lean.now = hasArrived ? lean.target : lean.now + left * (1 - exp(-step * 10))
        placeCamera()
        return !hasArrived
    }

    func setSize(_ size: CGSize, margins: RailwayMargins = RailwayMargins()) {
        guard size != self.size || margins != self.margins else { return }
        self.size = size
        self.margins = margins
        placeCamera()
    }

    /// Dresses the whole railway for day or night.
    func setDark(_ isDark: Bool) {
        materials.setDark(isDark)
        sun.components.set(materials.sun)
        sun.components.set(RailwayMaterials.shadow)
        materials.apply(to: root)
        needsFrame = true
    }

    /// Whether movements jump to their end.
    func setStill(_ isStill: Bool) {
        timeline.isStill = isStill
        needsFrame = true
    }

    private func placeCamera() {
        let view = RailwayCamera(size: size, margins: margins, lean: lean.now)
        camera.transform = Transform(matrix: view.transform)
        var lens = OrthographicCameraComponent()
        lens.near = 1
        lens.far = 160
        lens.scaleDirection = .vertical
        lens.scale = view.visibleHeight / 2
        camera.components.set(lens)
        needsFrame = true
    }

    // MARK: The game

    func setState(_ next: RailwayState) {
        guard next != state else { return }
        let previous = state
        state = next
        // Another puzzle's guesses are kept ones, so they are simply there.
        let isAtRest = previous?.puzzle != next.puzzle
        // Nothing of the last puzzle moves on into this one: a crate still lifting would end up hidden.
        if isAtRest { timeline.finishAll() }

        let kept = Dictionary(uniqueKeysWithValues: next.trips.map { ($0.guess, $0) })
        for (guess, trip) in trips where kept[guess] == nil {
            trip.entity.removeFromParent()
            trips[guess] = nil
        }
        for trip in next.trips {
            let earlier = trips[trip.guess]
            guard earlier?.plan != trip else { continue }
            // Laid again without moving: a guess can name a change on an earlier one.
            earlier?.entity.removeFromParent()
            trips[trip.guess] = (trip, lay(trip, plays: !isAtRest && earlier == nil))
        }

        if previous == nil { setOut() }
        if next.isOpen, isAtRest || previous?.isOpen == false {
            openCrate(plays: !isAtRest, isWon: next.isWon)
        } else if !next.isOpen {
            closeCrate()
        }
        needsFrame = true
    }

    /// Lays a guess's trip. When it `plays`, its trains run; otherwise they stand at the end.
    private func lay(_ trip: RailwayTrip, plays: Bool) -> Entity {
        let group = Entity()
        group.position.z = RailwayLayout.trackZ(trip.track)
        root.addChild(group)

        // The longer the trip, the longer its trains take.
        let perUnit = 0.7 / Double(abs(trip.start)) + 0.075
        let depart = 0.26

        let dot = part(.startDot())
        dot.position.x = trip.start - 0.3
        group.addChild(dot)
        if plays {
            timeline.add(duration: 0.32, easing: .back) { dot.scale = Self.grown($0) }
        }

        for ride in trip.rides {
            let bed = part(.bed(for: ride))
            bed.position.x = ride.from
            let train = part(.train(for: ride))
            group.addChild(bed)
            group.addChild(train)
            let run = ride.length - 0.1
            func drive(_ progress: Float) {
                bed.scale.x = max(0.001, ride.length * progress)
                train.position.x = ride.from + run * progress
            }
            guard plays else {
                drive(1)
                continue
            }
            let delay = depart + Double(ride.from - trip.start) * perUnit
            let duration = Double(ride.length) * perUnit
            timeline.add(delay: delay, duration: duration, update: drive)
            timeline.add(delay: delay, duration: min(0.26, duration), easing: .easeOut) {
                train.scale = Self.grown($0)
            }
        }

        for change in trip.changes {
            let platform = part(.platform(for: change))
            platform.position.x = (change.from + change.to) / 2
            group.addChild(platform)
            if plays {
                timeline.add(
                    delay: depart + Double(change.from - trip.start) * perUnit, duration: 0.38, easing: .back
                ) { platform.scale = Self.grown($0) }
            }
        }
        return group
    }

    /// The one movement of its own: the railway is set out as the screen opens.
    private func setOut() {
        let (tracks, crate) = (tracks, crate)
        timeline.add(duration: 0.8, easing: .easeOut) { tracks.scale.x = max(0.001, $0) }
        timeline.add(delay: 0.25, duration: 0.75, easing: .drop) { crate.position.y = (1 - $0) * 24 }
        for (index, part) in landscape.enumerated() {
            timeline.add(delay: 0.35 + Double(index) * 0.045, duration: 0.42, easing: .back) {
                part.scale = Self.grown($0)
            }
        }
    }

    /// Lifts the crate off the station.
    private func openCrate(plays: Bool, isWon: Bool) {
        station.isEnabled = true
        guard plays else {
            crate.isEnabled = false
            return
        }
        let (crate, clockTower) = (crate, clockTower)
        timeline.add(delay: 0.25, duration: 1.15, easing: .linear) { progress in
            // A tug first, then up and away.
            let tug = sin(min(1, progress / 0.3) * .pi) * 0.35
            let away = Easing.easeIn(max(0, (progress - 0.25) / 0.75))
            crate.position.y = tug + away * 30
            crate.orientation = simd_quatf(angle: -away * 0.5, axis: .xAxis)
            crate.isEnabled = progress < 1
        }
        timeline.add(delay: 0.95, duration: 0.7, easing: .back) { clockTower.scale.y = 0.62 + 0.38 * $0 }
        if isWon { throwPaper() }
    }

    /// Another puzzle: the crate is back on.
    private func closeCrate() {
        guard !crate.isEnabled || station.isEnabled else { return }
        station.isEnabled = false
        crate.isEnabled = true
        crate.position.y = 0
        crate.orientation = simd_quatf(angle: 0, axis: .xAxis)
    }

    /// Bits of paper in the three line colors, thrown up once and gone.
    private func throwPaper() {
        // With less motion there is no throw to see, only paper that is already gone.
        guard !timeline.isStill else { return }
        let sheets = [RailwayPaint.line1, .line2, .line3].map { part(.paper($0)) }
        let paper = Entity()
        paper.position.x = RailwayModel.crateSize.x / 2
        root.addChild(paper)
        let pieces = (0..<150).map { index in
            let piece = sheets[index % sheets.count].clone(recursive: true)
            paper.addChild(piece)
            return (
                entity: piece, x: Float.random(in: -9.75...5.25), z: Float.random(in: -7.6...11.4),
                peak: Float.random(in: 9...15), spin: Float.random(in: 5...17)
            )
        }
        timeline.add(delay: 0.42, duration: 2.6, easing: .linear) { progress in
            guard progress < 1 else {
                paper.removeFromParent()
                return
            }
            paper.isEnabled = progress > 0
            let out = Easing.easeOut(min(1, progress * 1.6))
            for piece in pieces {
                piece.entity.position = [
                    piece.x * out, 3 + piece.peak * 4 * progress * (1 - progress) - 3 * progress, piece.z * out,
                ]
                piece.entity.orientation =
                    simd_quatf(angle: progress * piece.spin, axis: .xAxis)
                    * simd_quatf(angle: piece.spin, axis: .yAxis)
                    * simd_quatf(angle: progress * piece.spin * 0.7, axis: .zAxis)
                piece.entity.scale = SIMD3(repeating: min(1, (1 - progress) * 6))
            }
        }
    }

    // MARK: Parts

    /// A part's scale as it grows in. Never quite nothing: a mesh without a size has no way back.
    private static func grown(_ progress: Float) -> SIMD3<Float> { SIMD3(repeating: max(0.001, progress)) }

    /// A small part made on the spot, in today's paint.
    private func part(_ model: RailwayModel) -> Entity {
        let (paints, meshes) = model.meshes
        // A part that cannot be made is left out; the guess list still shows the trip.
        guard let mesh = try? MeshResource.generate(from: meshes) else { return Entity() }
        let entity = Entity()
        entity.components.set(ModelComponent(mesh: mesh, materials: []))
        entity.components.set(PaintComponent(paints: paints))
        materials.apply(to: entity)
        return entity
    }

    /// A large part, its mesh made off the main actor. ``setDark(_:)`` paints it.
    private static func entity(_ model: RailwayModel) async throws -> Entity {
        let (paints, meshes) = model.meshes
        let mesh = try await MeshResource(from: meshes)
        let entity = Entity()
        entity.components.set(ModelComponent(mesh: mesh, materials: []))
        entity.components.set(PaintComponent(paints: paints))
        return entity
    }
}

/// The models that stand on the table from the start.
private struct RailwayModels: Sendable {
    let tracks: RailwayModel
    let crate: RailwayModel
    let station: RailwayModel
    let clockTower: RailwayModel
    let gantry: RailwayModel
    let landscape: [(model: RailwayModel, place: simd_float4x4)]

    @concurrent
    static func build() async -> RailwayModels {
        RailwayModels(
            tracks: .tracks(), crate: .crate(), station: .station(), clockTower: .clockTower(), gantry: .gantry(),
            landscape: RailwayModel.landscape())
    }
}

/// The paints of an entity's mesh, in the order of its materials, so it can be painted again for day or night.
struct PaintComponent: Component {
    var paints: [RailwayPaint]
}

extension RailwayModel {
    /// One mesh descriptor for each paint, and the paints in the same order.
    fileprivate var meshes: (paints: [RailwayPaint], meshes: [MeshDescriptor]) {
        let paints = parts.keys.sorted()
        let meshes = paints.enumerated().compactMap { index, paint -> MeshDescriptor? in
            guard let geometry = parts[paint] else { return nil }
            var mesh = MeshDescriptor(name: "\(paint)")
            mesh.positions = MeshBuffer(geometry.positions)
            mesh.normals = MeshBuffer(geometry.normals)
            // Only the lamps' pools have a picture on them, over the whole of a flat rectangle.
            if paint == .lamp { mesh.textureCoordinates = MeshBuffer(geometry.squareCoordinates) }
            mesh.primitives = .triangles(geometry.indices)
            mesh.materials = .allFaces(UInt32(index))
            return mesh
        }
        return (paints, meshes)
    }
}

extension Geometry {
    /// Texture coordinates over each flat rectangle, two triangles of three corners each, whatever its size.
    fileprivate var squareCoordinates: [SIMD2<Float>] {
        // The corner order of `addFace`: a, b, c, then a, c, d.
        let square: [SIMD2<Float>] = [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]
        return positions.indices.map { square[$0 % square.count] }
    }
}
