import Foundation
import simd

/// One movable part of the railway: its geometry by paint, so it draws with one mesh however many shapes it has.
///
/// The models are those of the website's `railway-models.ts`, built from the same shapes at the same sizes. Change them
/// together. There are no model or texture files.
struct RailwayModel: Sendable, Hashable {
    private(set) var parts: [RailwayPaint: Geometry] = [:]

    mutating func add(
        _ paint: RailwayPaint, _ geometry: Geometry, at transform: simd_float4x4 = matrix_identity_float4x4
    ) {
        parts[paint, default: Geometry()].add(geometry, at: transform)
    }

    mutating func add(_ model: RailwayModel, at transform: simd_float4x4) {
        for (paint, geometry) in model.parts { add(paint, geometry, at: transform) }
    }

    /// Adds a box by its size along x, y and z, its center at `x`, `z` and its foot at `y`.
    mutating func addBox(_ paint: RailwayPaint, _ size: SIMD3<Float>, at foot: SIMD3<Float>) {
        add(paint, .box(size), at: .translation(foot + [0, size.y / 2, 0]))
    }
}

// MARK: The railway

extension RailwayModel {
    /// The crate's outer size: along the tracks (x), up (y) and across them (z).
    static let crateSize = SIMD3<Float>(7.4, 6.6, Float(RailwayLayout.trackCount) * RailwayLayout.trackSpacing + 1.2)

    /// How far the empty rails run on, past the edge of any screen.
    private static let railLength: Float = 70

    /// Turns something built in the x, y plane onto the z, y plane, its face towards the tracks (-x).
    private static let facingTracks = simd_float4x4.rotation(-.pi / 2, around: .yAxis)
    /// Lays something built in the x, y plane flat on the table.
    private static let lyingFlat = simd_float4x4.rotation(-.pi / 2, around: .xAxis)

    /// The question mark: three quarters of a ring, a stem and a dot, about `size` high and centered, facing +z.
    static func questionMark(_ paint: RailwayPaint, size: Float, depth: Float) -> RailwayModel {
        var mark = RailwayModel()
        let radius = size * 0.24
        let stroke = size * 0.17
        let segments = 28
        func hook(_ radius: Float) -> [SIMD2<Float>] {
            (0...segments).map { index in
                let angle = Float.pi * (0.96 - 1.46 * Float(index) / Float(segments))
                return [cos(angle) * radius, sin(angle) * radius]
            }
        }
        mark.add(
            paint,
            .extrusion(between: hook(radius - stroke / 2), and: hook(radius + stroke / 2), depth: depth),
            at: .translation([0, size * 0.17, 0]))
        mark.add(
            paint, .box([stroke, size * 0.26, depth]),
            at: .translation([0, size * 0.17 - radius - size * 0.045, depth / 2]))
        mark.add(
            paint, .cylinder(top: stroke * 0.62, bottom: stroke * 0.62, height: depth, segments: 24),
            at: .translation([0, -size * 0.4, depth / 2]) * .rotation(.pi / 2, around: .xAxis))
        return mark
    }

    /// An arched opening's outline from its left foot over the top to its right foot, its feet at y = 0.
    private static func archway(width: Float, height: Float) -> [SIMD2<Float>] {
        let radius = width / 2
        let segments = 12
        let top = (0...segments).map { index -> SIMD2<Float> in
            let angle = Float.pi * (1 - Float(index) / Float(segments))
            return [cos(angle) * radius, height - radius + sin(angle) * radius]
        }
        return [[-radius, 0]] + top + [[radius, 0]]
    }

    /// The six tracks: sleepers and rails, from inside the crate to off the table.
    static func tracks() -> RailwayModel {
        var tracks = RailwayModel()
        let start = crateSize.x - 1.6
        let pitch: Float = 0.62
        let sleeper = Geometry.box([0.24, 0.08, 1.2])
        for track in 0..<RailwayLayout.trackCount {
            let z = RailwayLayout.trackZ(track)
            for x in stride(from: start, to: -railLength, by: -pitch) {
                tracks.add(.sleeper, sleeper, at: .translation([x, 0.04, z]))
            }
            for side: Float in [-1, 1] {
                tracks.addBox(
                    .rail, [railLength + start, 0.1, 0.09], at: [(start - railLength) / 2, 0.12, z + side * 0.36])
            }
        }
        return tracks
    }

    /// The crate over the mystery station: battens along its edges, an arched opening for each track in front, and a
    /// question mark on its side.
    static func crate() -> RailwayModel {
        var crate = RailwayModel()
        let (depth, height, width) = (crateSize.x, crateSize.y, crateSize.z)
        let wall: Float = 0.25

        // The front: a wall whose lower edge runs over each track's opening. Its x becomes the world's z.
        let opening = archway(width: 1.46, height: 1.95)
        let frame = archway(width: 1.7, height: 2.07)
        var lower: [SIMD2<Float>] = [[-width / 2, 0]]
        for track in (0..<RailwayLayout.trackCount).reversed() {
            let z = RailwayLayout.trackZ(track)
            crate.add(
                .crateMark, .extrusion(between: opening, and: frame, depth: 0.16),
                at: .translation([0, 0, z]) * facingTracks)
            lower += opening.map { $0 + [z, 0] }
        }
        lower.append([width / 2, 0])
        crate.add(
            .crate, .extrusion(between: lower, and: lower.map { [$0.x, height] }, depth: wall),
            at: .translation([wall, 0, 0]) * facingTracks)

        crate.addBox(.portal, [0.1, height - 0.4, width - 0.4], at: [wall, 0, 0])
        for side: Float in [-1, 1] {
            crate.addBox(.crate, [depth, height, wall], at: [depth / 2, 0, side * width / 2])
        }
        crate.addBox(.crate, [wall, height, width], at: [depth, 0, 0])
        crate.addBox(.crate, [depth, wall, width], at: [depth / 2, height - wall, 0])

        // Battens along the edges, a little proud of the walls.
        let batten: Float = 0.5
        let proud: Float = 0.12
        let ends: [Float] = [0.1, depth - 0.1]
        for z in [-width / 2, width / 2] {
            crate.addBox(
                .crateTrim, [depth + proud * 2, batten, batten], at: [depth / 2, height - batten + proud, z])
            for x in ends { crate.addBox(.crateTrim, [batten, height, batten], at: [x, 0, z]) }
        }
        for x in ends {
            crate.addBox(.crateTrim, [batten, batten, width], at: [x, height - batten + proud, 0])
        }
        crate.addBox(.crateTrim, [depth, batten * 0.8, batten], at: [depth / 2, 0, width / 2])

        crate.add(
            questionMark(.crateMark, size: 5, depth: 0.3),
            at: .translation([depth / 2, height / 2 + 0.05, width / 2 + 0.1]))
        return crate
    }

    /// Where the station building stands along the tracks, behind its shed.
    private static let buildingX: Float = 0.3 + shedLength + 1
    private static let shedLength: Float = 4.4
    private static let buildingWidth = crateSize.z - 0.8

    /// The station under the crate: a glass train shed over the six tracks and the building behind it. No real station,
    /// so it gives nothing away on any network. Its ``clockTower()`` is a part of its own.
    static func station() -> RailwayModel {
        var station = RailwayModel()
        let radius = crateSize.z / 2 - 0.55
        // The shed is lower than a half circle, as the big ones are.
        let flatten: Float = 0.82

        station.add(
            .glass, .vault(radius: radius, height: radius * flatten, length: shedLength),
            at: .translation([0.3 + shedLength / 2, 0, 0]))
        for rib in 0..<5 {
            station.add(
                .white, .arch(radius: radius, tube: rib == 0 ? 0.2 : 0.11),
                at: .translation([0.3 + Float(rib) * shedLength / 4, 0, 0]) * .rotation(.pi / 2, around: .yAxis)
                    * .scale([1, flatten, 1]))
        }
        // The purlins, along the shed.
        for part: Float in [0.2, 0.35, 0.5, 0.65, 0.8] {
            station.add(
                .white, .box([shedLength, 0.1, 0.1]),
                at: .translation([
                    0.3 + shedLength / 2, sin(part * .pi) * radius * flatten, cos(part * .pi) * radius,
                ]))
        }

        // The building across the tracks' end.
        station.addBox(.white, [1.9, 3.5, buildingWidth], at: [buildingX, 0, 0])
        station.addBox(.ink, [2.1, 0.22, buildingWidth + 0.2], at: [buildingX, 3.5, 0])
        let window = Geometry.extrusion(convex: archway(width: 0.85, height: 1.5).reversed(), depth: 0.05)
        for bay in -3...3 {
            station.add(
                .window, window, at: .translation([buildingX - 0.95, 0.9, Float(bay) * 1.62]) * facingTracks)
        }
        for y: Float in [0.5, 2] {
            station.addBox(.window, [1.1, 0.95, 0.06], at: [buildingX, y, buildingWidth / 2])
        }
        return station
    }

    /// The station's clock tower, which rises once the crate is off.
    static func clockTower() -> RailwayModel {
        var tower = RailwayModel()
        let (x, z) = (buildingX, buildingWidth / 2 - 1.3)
        tower.addBox(.white, [1.7, 6.6, 1.7], at: [x, 0, z])
        tower.addBox(.ink, [1.95, 0.2, 1.95], at: [x, 6.6, z])
        tower.add(
            .roof, .cylinder(top: 0, bottom: 1.25, height: 1.9, segments: 4),
            at: .translation([x, 7.75, z]) * .rotation(.pi / 4, around: .yAxis))

        var clock = RailwayModel()
        clock.add(.ink, .cylinder(top: 0.66, bottom: 0.66, height: 0.1, segments: 28))
        clock.add(.dial, .cylinder(top: 0.54, bottom: 0.54, height: 0.14, segments: 28))
        clock.add(.ink, .box([0.1, 0.2, 0.34]), at: .translation([0, 0, -0.14]))
        clock.add(.ink, .box([0.34, 0.2, 0.09]), at: .translation([0.15, 0, 0]))
        let upright = simd_float4x4.rotation(.pi / 2, around: .xAxis)
        tower.add(clock, at: .translation([x, 5.5, z + 0.88]) * upright)
        // The same clock on the side towards the tracks.
        tower.add(clock, at: .translation([x - 0.88, 5.5, z]) * facingTracks * upright)
        return tower
    }

    /// A gantry over every track, marking half an hour of the guess list's time grid.
    static func gantry() -> RailwayModel {
        var gantry = RailwayModel()
        let half = Float(RailwayLayout.trackCount) * RailwayLayout.trackSpacing / 2 + 0.25
        gantry.addBox(.gantry, [0.13, 0.2, half * 2], at: [0, 2.75, 0])
        for side: Float in [-1, 1] {
            gantry.addBox(.gantry, [0.18, 2.95, 0.18], at: [0, 0, side * half])
            gantry.addBox(.gantry, [0.5, 0.16, 0.5], at: [0, 0, side * half])
            gantry.add(.lamp, .plane(width: 5, depth: 5), at: .translation([0, 0.02, side * half]))
        }
        for track in 0..<RailwayLayout.trackCount {
            gantry.addBox(.ink, [0.16, 0.42, 0.3], at: [-0.05, 2.36, RailwayLayout.trackZ(track)])
        }
        return gantry
    }
}

// MARK: A trip

extension RailwayModel {
    /// A train in a ride's line color, its nose at x = 0 and its cars behind it: as many as the ride has room for.
    static func train(for ride: RailwayRide) -> RailwayModel {
        var train = RailwayModel()
        let longest = min(6.6, ride.length * 0.82)
        let count = max(1, min(3, Int(longest / 1.7)))
        let length = min(2.2, longest / Float(count))
        let gap: Float = 0.12
        let width: Float = 1.08
        let foot: Float = 0.28
        let height: Float = 1.22
        for car in 0..<count {
            let front = -Float(car) * length
            let back = front - length + gap
            let nose: Float = car == 0 ? 0.42 : 0.06

            // The side of the car, its nose rounded off, counterclockwise.
            var side: [SIMD2<Float>] = [[back, 0], [front, 0]]
            let (from, control, to) = (
                SIMD2(front, height * 0.36), SIMD2(front - nose * 0.3, height), SIMD2(front - nose, height)
            )
            side += (0...8).map { index in
                let t = Float(index) / 8
                return from * (1 - t) * (1 - t) + control * 2 * t * (1 - t) + to * t * t
            }
            side += [[back + 0.06, height], [back, height - 0.06]]
            train.add(
                .line(ride.line),
                .extrusion(convex: side, depth: width - 0.12, bevel: (thickness: 0.06, size: 0.05)),
                at: .translation([0, foot, -(width - 0.12) / 2]))

            let middle = (front - nose + back) / 2
            let room = front - nose - back
            train.addBox(
                .window, [max(0.2, room - 0.24), 0.36, width + 0.04], at: [middle - 0.02, foot + 0.6, 0])
            train.addBox(
                .white, [max(0.2, room - 0.1), 0.07, width - 0.24], at: [middle, foot + height + 0.03, 0])
            train.addBox(.ink, [length * 0.72, 0.2, width - 0.34], at: [(front + back) / 2, 0.14, 0])
            if car == 0 {
                train.add(
                    .window, .box([0.06, 0.42, width - 0.34]),
                    at: .translation([front - 0.14, foot + 0.52 + 0.21, 0]) * .rotation(0.3, around: .zAxis))
            }
        }
        // The headlight's pool on the track ahead, at night.
        train.add(.lamp, .plane(width: 3.4, depth: 2.2), at: .translation([0.9, 0.2, 0]))
        return train
    }

    /// The colored bed under a ride, one unit long from x = 0, to be stretched.
    static func bed(for ride: RailwayRide) -> RailwayModel {
        var bed = RailwayModel()
        bed.addBox(.line(ride.line), [1, 0.13, 1.34], at: [0.5, 0, 0])
        return bed
    }

    /// A platform where the player changes trains: the guess list's ring, in the round. Centered on x = 0.
    static func platform(for change: RailwayChange) -> RailwayModel {
        var platform = RailwayModel()
        let radius: Float = 0.86
        let straight = max(0, change.length + 0.3 - radius * 2)
        func pill(inset: Float) -> [SIMD2<Float>] {
            let segments = 20
            return [Float(1), -1].flatMap { side in
                (0...segments).map { index -> SIMD2<Float> in
                    let angle = Float.pi * (Float(index) / Float(segments) - 0.5)
                    return side * SIMD2(straight / 2 + cos(angle) * (radius - inset), sin(angle) * (radius - inset))
                }
            }
        }
        platform.add(.ink, .extrusion(convex: pill(inset: 0), depth: 0.34), at: lyingFlat)
        platform.add(.white, .extrusion(convex: pill(inset: 0.2), depth: 0.4), at: lyingFlat)
        if !change.isKnown {
            // Lying flat, and upright to the viewer.
            platform.add(
                questionMark(.ink, size: 1.3, depth: 0.06),
                at: .translation([0, 0.4, 0]) * .rotation(-RailwayCamera.azimuth, around: .yAxis) * lyingFlat)
        }
        return platform
    }

    /// The guess itself: the guess list's dot, in the round.
    static func startDot() -> RailwayModel {
        var dot = RailwayModel()
        dot.add(.start, .sphere(radius: 0.74, segments: 28, rings: 14, sweep: .pi / 2), at: .scale([1, 0.8, 1]))
        return dot
    }

    /// A bit of paper, thrown up on a win.
    static func paper(_ paint: RailwayPaint) -> RailwayModel {
        var paper = RailwayModel()
        paper.add(paint, .box([0.34, 0.03, 0.22]))
        return paper
    }
}

// MARK: The landscape

extension RailwayModel {
    private static func tree(size: Float) -> RailwayModel {
        var tree = RailwayModel()
        tree.add(
            .trunk, .cylinder(top: 0.1 * size, bottom: 0.13 * size, height: 0.7 * size, segments: 8),
            at: .translation([0, 0.35 * size, 0]))
        tree.add(
            .leaf, .sphere(radius: 0.72 * size, segments: 14, rings: 10),
            at: .translation([0, 1.4 * size, 0]) * .scale([1, 1.25, 1]))
        return tree
    }

    private static func house() -> RailwayModel {
        var house = RailwayModel()
        house.add(
            .white,
            .extrusion(convex: [[-0.85, 0], [0.85, 0], [0.85, 1.3], [0, 2.2], [-0.85, 1.3]], depth: 2),
            at: .translation([0, 0, -1]))
        for side: Float in [-1, 1] {
            house.add(
                .roof, .box([1.42, 0.12, 2.24]),
                at: .translation([side * 0.47, 1.82, 0]) * .rotation(-side * atan2(0.9, 0.85), around: .zAxis))
        }
        house.addBox(.window, [0.42, 0.75, 0.06], at: [-0.3, 0, 1])
        house.addBox(.window, [0.36, 0.36, 0.06], at: [0.38, 0.62, 1])
        house.addBox(.window, [0.36, 0.36, 0.06], at: [0, 1.35, 1])
        return house
    }

    /// Trees and houses in front of the railway, each with its place on the table.
    static func landscape() -> [(model: RailwayModel, place: simd_float4x4)] {
        // Far enough forward that no roof hides a train on the nearest track.
        let front = RailwayLayout.trackZ(0) + 3.7
        let trees: [(x: Float, z: Float, size: Float)] = [
            (0.2, front + 0.6, 1.25),
            (-1.6, front - 0.2, 0.9),
            (-1.2, front + 2.6, 1),
            (-8.6, front + 0.3, 1.1),
            (-9.6, front + 3.4, 1.3),
            (-13.6, front + 1.4, 1),
            (-14.6, front + 0.3, 1.2),
            (-RailwayLayout.boardLength + 1.6, front + 1, 1.1),
        ]
        let houses: [(x: Float, z: Float, turn: Float)] = [
            (-4.6, front + 1, 0.1),
            (-6.2, front + 4.4, 0.32),
            (-11.4, front + 1.6, -0.14),
        ]
        return trees.map { (tree(size: $0.size), .translation([$0.x, 0, $0.z])) }
            + houses.map { (house(), .translation([$0.x, 0, $0.z]) * .rotation($0.turn, around: .yAxis)) }
    }
}
