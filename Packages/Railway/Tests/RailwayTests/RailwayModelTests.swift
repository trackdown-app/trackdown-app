import CoreGraphics
import Foundation
import GameCore
import Testing
import simd

@testable import Railway

@Suite("Railway models")
struct RailwayModelTests {
    /// The volume a closed mesh encloses: only right when every triangle faces out.
    private func volume(_ geometry: Geometry) -> Float {
        stride(from: 0, to: geometry.indices.count, by: 3).reduce(0) { sum, start in
            let corners = (0..<3).map { geometry.positions[Int(geometry.indices[start + $0])] }
            return sum + dot(corners[0], cross(corners[1], corners[2])) / 6
        }
    }

    private func bounds(_ model: RailwayModel) -> (low: SIMD3<Float>, high: SIMD3<Float>) {
        let points = model.parts.values.flatMap(\.positions)
        return (
            points.reduce(SIMD3(repeating: .infinity)) { simd_min($0, $1) },
            points.reduce(SIMD3(repeating: -.infinity)) { simd_max($0, $1) }
        )
    }

    @Test("Closed shapes face outwards and enclose their volume")
    func volumes() {
        #expect(abs(volume(.box([2, 3, 4])) - 24) < 0.001)
        #expect(abs(volume(.cylinder(top: 1, bottom: 1, height: 2, segments: 64)) - 2 * .pi) < 0.05)
        #expect(abs(volume(.sphere(radius: 1, segments: 48, rings: 24)) - 4 / 3 * .pi) < 0.05)
        #expect(abs(volume(.extrusion(convex: [[0, 0], [2, 0], [2, 1], [0, 1]], depth: 3)) - 6) < 0.001)
        let band = Geometry.extrusion(
            between: [[0, 0], [1, 0], [2, 0]], and: [[0, 1], [1, 1], [2, 1]], depth: 3)
        #expect(abs(volume(band) - 6) < 0.001)
    }

    @Test("A bevel grows a shape all around")
    func bevel() {
        let box = Geometry.extrusion(
            convex: [[0, 0], [2, 0], [2, 1], [0, 1]], depth: 1, bevel: (thickness: 0.1, size: 0.2))
        #expect(abs((box.positions.map(\.x).max() ?? 0) - 2.2) < 0.001)
        #expect(abs((box.positions.map(\.z).min() ?? 0) + 0.1) < 0.001)
    }

    @Test("Turning a shape turns its normals with it")
    func turnedNormals() {
        var turned = Geometry()
        turned.add(.plane(width: 1, depth: 1), at: .rotation(.pi / 2, around: .xAxis) * .scale([3, 1, 1]))
        #expect(turned.normals.allSatisfy { distance($0, [0, 0, 1]) < 0.001 })
    }

    @Test("Every model is whole: normals of length one, no index out of range")
    func wholeModels() {
        let ride = RailwayRide(line: 1, from: -9, to: -1)
        var models: [RailwayModel] = [
            .tracks(), .crate(), .station(), .clockTower(), .gantry(), .startDot(), .bed(for: ride), .train(for: ride),
            .platform(for: RailwayChange(isKnown: false, from: -3, to: -1)), .paper(.line1),
        ]
        models += RailwayModel.landscape().map(\.model)
        for geometry in models.flatMap(\.parts.values) {
            #expect(!geometry.indices.isEmpty)
            #expect(geometry.positions.count == geometry.normals.count)
            #expect(geometry.indices.allSatisfy { Int($0) < geometry.positions.count })
            #expect(geometry.normals.allSatisfy { abs(length($0) - 1) < 0.001 })
        }
    }

    @Test("The crate stands on the table, over every track")
    func crate() {
        let (low, high) = bounds(.crate())
        #expect(abs(low.y) < 0.001)
        #expect(high.z > RailwayLayout.trackZ(0) + 1)
        #expect(low.z < RailwayLayout.trackZ(RailwayLayout.trackCount - 1) - 1)
    }

    @Test("The station fits under the crate, tower aside")
    func stationUnderCrate() {
        let (low, high) = bounds(.station())
        let (crateLow, crateHigh) = bounds(.crate())
        #expect(high.y < crateHigh.y)
        #expect(low.z > crateLow.z && high.z < crateHigh.z)
        #expect(high.x < crateHigh.x)
    }

    @Test("A train fits on its ride, however short", arguments: [Float(1.5), 4, 8, 21])
    func trainFits(length: Float) {
        let ride = RailwayRide(line: 0, from: -length, to: 0)
        let train = RailwayModel.train(for: ride)
        let body = train.parts[.line1]?.positions.map(\.x) ?? []
        #expect((body.min() ?? 0) >= -length)
        #expect((body.max() ?? 1) <= 0.1)
    }

    @Test("Only an unknown change carries a question mark")
    func questionMark() {
        let unknown = RailwayModel.platform(for: RailwayChange(isKnown: false, from: -2, to: 0))
        let known = RailwayModel.platform(for: RailwayChange(isKnown: true, from: -2, to: 0))
        #expect((unknown.parts[.ink]?.indices.count ?? 0) > (known.parts[.ink]?.indices.count ?? 0))
    }
}

@Suite("Railway camera")
struct RailwayCameraTests {
    /// Where a point on the table lands in a view of `size`, from -1 to 1 in both directions.
    private func place(_ point: SIMD3<Float>, in size: CGSize, lean: SIMD2<Float> = .zero) -> SIMD2<Float> {
        let camera = RailwayCamera(size: size, lean: lean)
        let seen = camera.transform.inverse * SIMD4(point, 1)
        let halfHeight = camera.visibleHeight / 2
        return [seen.x / (halfHeight * Float(size.width / size.height)), seen.y / halfHeight]
    }

    @Test(
        "Keeps the crate and the longest trip in view at any size",
        arguments: [CGSize(width: 393, height: 330), CGSize(width: 320, height: 200), CGSize(width: 660, height: 300)])
    func keepsEverythingInView(size: CGSize) {
        let crate = RailwayModel.crateSize
        let points: [SIMD3<Float>] = [
            [0, crate.y, -crate.z / 2], [crate.x, crate.y, crate.z / 2], [crate.x, crate.y, -crate.z / 2],
            [0, crate.y, crate.z / 2], [-RailwayLayout.boardLength - 0.5, 0, RailwayLayout.trackZ(0)],
        ]
        for point in points {
            let spot = place(point, in: size)
            #expect(abs(spot.x) <= 1 && abs(spot.y) <= 1, "\(point) at \(spot)")
        }
    }

    @Test("Draws the same railway between its margins")
    func margins() {
        let margins = RailwayMargins(top: 200, bottom: 28)
        let plain = RailwayCamera(size: CGSize(width: 393, height: 330))
        let wide = RailwayCamera(size: CGSize(width: 393, height: 558), margins: margins)
        // As large as without margins.
        #expect(abs(wide.visibleHeight / 558 - plain.visibleHeight / 330) < 0.0001)
        // And in the same place, counted from where the top margin ends.
        let point = SIMD4<Float>(-10, 0, 3, 1)
        let plainY = (0.5 - (plain.transform.inverse * point).y / plain.visibleHeight) * 330
        let wideY = (0.5 - (wide.transform.inverse * point).y / wide.visibleHeight) * 558
        #expect(abs(wideY - 200 - plainY) < 0.01)
    }

    @Test(
        "Keeps the crate's question mark in view however far the phone is tilted",
        arguments: [SIMD2<Float>(1, 1), [1, -1], [-1, 1], [-1, -1]])
    func keepsQuestionMarkInView(lean: SIMD2<Float>) {
        let crate = RailwayModel.crateSize
        let spot = place(
            [crate.x / 2, crate.y / 2, crate.z / 2], in: CGSize(width: 393, height: 330), lean: lean)
        #expect(abs(spot.x) < 0.95 && abs(spot.y) < 0.95)
    }

    @Test("Turns the table as the camera leans")
    func parallax() {
        let size = CGSize(width: 393, height: 330)
        let far = SIMD3<Float>(-5, 0, -20)
        #expect(place(far, in: size, lean: [1, 0]).x < place(far, in: size).x)
        #expect(place([0, 5, 0], in: size, lean: [0, 1]).y < place([0, 5, 0], in: size).y)
    }
}

@Suite("Railway light")
struct MatteLightTests {
    @Test("Every paint has a base color RealityKit can take", arguments: RailwayPaint.allCases, [false, true])
    func inRange(paint: RailwayPaint, isDark: Bool) {
        let palette = RailwayPalette(isDark: isDark)
        let base = MatteLight.linearBase(for: palette.color(of: paint), in: palette)
        #expect(base.min() >= 0 && base.max() <= 1)
    }

    @Test("Takes the boost of a light paint back out")
    func boost() {
        let base = MatteLight.linearBase(for: RailwayColor(0xFFFFFF), in: RailwayPalette(isDark: false))
        #expect(base.max() < 0.8)
        #expect(distance(base * (1 + MatteLight.boost * base), .one) < 0.01)
    }
}
