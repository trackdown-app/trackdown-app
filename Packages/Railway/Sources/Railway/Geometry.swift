import Foundation
import simd

/// A triangle mesh built in code. A plain value, so it can be made off the main actor and unit tested.
///
/// The shapes are those of the website's models, which come from three.js: the same sizes, facets and axes (y up).
struct Geometry: Sendable, Hashable {
    private(set) var positions: [SIMD3<Float>] = []
    private(set) var normals: [SIMD3<Float>] = []
    private(set) var indices: [UInt32] = []

    /// Adds a triangle, turned to face the way its normals point. One without an area is left out.
    mutating func addTriangle(_ corners: [SIMD3<Float>], normals cornerNormals: [SIMD3<Float>]) {
        let facing = cross(corners[1] - corners[0], corners[2] - corners[0])
        guard length_squared(facing) > 1e-12 else { return }
        let outward = cornerNormals[0] + cornerNormals[1] + cornerNormals[2]
        let base = UInt32(positions.count)
        positions += corners
        normals += cornerNormals
        indices += dot(facing, outward) >= 0 ? [base, base + 1, base + 2] : [base, base + 2, base + 1]
    }

    /// Adds a flat four-sided face, its corners in order around it.
    mutating func addFace(
        _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, normal: SIMD3<Float>
    ) {
        addTriangle([a, b, c], normals: [normal, normal, normal])
        addTriangle([a, c, d], normals: [normal, normal, normal])
    }

    /// Adds `other`, moved, turned and scaled by `transform`.
    mutating func add(_ other: Geometry, at transform: simd_float4x4 = matrix_identity_float4x4) {
        let base = UInt32(positions.count)
        let linear = simd_float3x3(
            transform.columns.0.xyz, transform.columns.1.xyz, transform.columns.2.xyz)
        let normalMatrix = linear.inverse.transpose
        positions += other.positions.map { linear * $0 + transform.columns.3.xyz }
        normals += other.normals.map { normalize(normalMatrix * $0) }
        indices += other.indices.map { $0 + base }
    }

    // MARK: Solids

    /// A box around the origin.
    static func box(_ size: SIMD3<Float>) -> Geometry {
        var box = Geometry()
        let half = size / 2
        for axis in 0..<3 {
            for side: Float in [-1, 1] {
                var normal = SIMD3<Float>.zero
                normal[axis] = side
                func corner(_ u: Float, _ v: Float) -> SIMD3<Float> {
                    var point = SIMD3<Float>.zero
                    point[axis] = side * half[axis]
                    point[(axis + 1) % 3] = u * half[(axis + 1) % 3]
                    point[(axis + 2) % 3] = v * half[(axis + 2) % 3]
                    return point
                }
                box.addFace(corner(-1, -1), corner(1, -1), corner(1, 1), corner(-1, 1), normal: normal)
            }
        }
        return box
    }

    /// A flat rectangle on the table, facing up.
    static func plane(width: Float, depth: Float) -> Geometry {
        var plane = Geometry()
        let (x, z) = (width / 2, depth / 2)
        plane.addFace([-x, 0, -z], [x, 0, -z], [x, 0, z], [-x, 0, z], normal: [0, 1, 0])
        return plane
    }

    /// A closed cylinder or, with a `top` of 0, a cone, standing along y around the origin.
    static func cylinder(top: Float, bottom: Float, height: Float, segments: Int) -> Geometry {
        var cylinder = Geometry()
        let half = height / 2
        let slope = (bottom - top) / height
        func around(_ index: Int) -> SIMD3<Float> {
            let angle = Float(index) / Float(segments) * 2 * .pi
            return [sin(angle), 0, cos(angle)]
        }
        for index in 0..<segments {
            let (a, b) = (around(index), around(index + 1))
            let (normalA, normalB) = (normalize(a + [0, slope, 0]), normalize(b + [0, slope, 0]))
            let (topA, topB) = (a * top + [0, half, 0], b * top + [0, half, 0])
            let (bottomA, bottomB) = (a * bottom - [0, half, 0], b * bottom - [0, half, 0])
            cylinder.addTriangle([topA, bottomA, bottomB], normals: [normalA, normalA, normalB])
            cylinder.addTriangle([topA, bottomB, topB], normals: [normalA, normalB, normalB])
            for (y, edge, up) in [(half, (topA, topB), Float(1)), (-half, (bottomA, bottomB), Float(-1))] {
                let normal = SIMD3<Float>(0, up, 0)
                cylinder.addTriangle([[0, y, 0], edge.0, edge.1], normals: [normal, normal, normal])
            }
        }
        return cylinder
    }

    /// A ball around the origin or, with `sweep` at half of pi, its upper half.
    static func sphere(radius: Float, segments: Int, rings: Int, sweep: Float = .pi) -> Geometry {
        var sphere = Geometry()
        func direction(_ segment: Int, _ ring: Int) -> SIMD3<Float> {
            let around = Float(segment) / Float(segments) * 2 * .pi
            let down = Float(ring) / Float(rings) * sweep
            return [cos(around) * sin(down), cos(down), sin(around) * sin(down)]
        }
        for ring in 0..<rings {
            for segment in 0..<segments {
                let corners = [
                    direction(segment, ring), direction(segment, ring + 1), direction(segment + 1, ring + 1),
                    direction(segment + 1, ring),
                ]
                for triangle in [[0, 1, 2], [0, 2, 3]] {
                    let normals = triangle.map { corners[$0] }
                    sphere.addTriangle(normals.map { $0 * radius }, normals: normals)
                }
            }
        }
        return sphere
    }

    /// Half a ring of `tube` thickness, standing in the x, y plane from +x over the top to -x.
    static func arch(radius: Float, tube: Float, tubeSegments: Int = 8, segments: Int = 40) -> Geometry {
        var arch = Geometry()
        func point(_ segment: Int, _ side: Int) -> (position: SIMD3<Float>, normal: SIMD3<Float>) {
            let along = Float(segment) / Float(segments) * .pi
            let around = Float(side) / Float(tubeSegments) * 2 * .pi
            let outward = SIMD3<Float>(cos(along), sin(along), 0)
            let normal = outward * cos(around) + [0, 0, sin(around)]
            return (outward * radius + normal * tube, normal)
        }
        for segment in 0..<segments {
            for side in 0..<tubeSegments {
                let corners = [
                    point(segment, side), point(segment + 1, side), point(segment + 1, side + 1),
                    point(segment, side + 1),
                ]
                for triangle in [[0, 1, 2], [0, 2, 3]] {
                    arch.addTriangle(
                        triangle.map { corners[$0].position }, normals: triangle.map { corners[$0].normal })
                }
            }
        }
        return arch
    }

    /// Half a cylinder's skin along x around the origin, its curve up: the glass of the train shed.
    static func vault(radius: Float, height: Float, length: Float, segments: Int = 40) -> Geometry {
        var vault = Geometry()
        func edge(_ index: Int) -> (position: SIMD3<Float>, normal: SIMD3<Float>) {
            let angle = Float(index) / Float(segments) * .pi
            return (
                [0, sin(angle) * height, cos(angle) * radius],
                normalize([0, sin(angle) / height, cos(angle) / radius])
            )
        }
        let along = SIMD3<Float>(length / 2, 0, 0)
        for index in 0..<segments {
            let (a, b) = (edge(index), edge(index + 1))
            vault.addTriangle(
                [a.position - along, a.position + along, b.position + along], normals: [a.normal, a.normal, b.normal])
            vault.addTriangle(
                [a.position - along, b.position + along, b.position - along], normals: [a.normal, b.normal, b.normal])
        }
        return vault
    }

    // MARK: Extrusions

    /// A convex outline, counterclockwise in the x, y plane, given a thickness from z = 0 to `depth`.
    ///
    /// `bevel` rounds its edges off: the shape grows by `size` all around, over `thickness` more on both sides.
    static func extrusion(
        convex outline: [SIMD2<Float>], depth: Float, bevel: (thickness: Float, size: Float)? = nil
    ) -> Geometry {
        var solid = Geometry()
        /// The outline at each step through the solid.
        var layers: [(z: Float, outline: [SIMD2<Float>])] = [(0, outline), (depth, outline)]
        if let bevel {
            let middle = (thickness: bevel.thickness * cos(.pi / 4), size: bevel.size * sin(.pi / 4))
            layers = [
                (-bevel.thickness, outline),
                (-middle.thickness, grown(outline, by: middle.size)),
                (0, grown(outline, by: bevel.size)),
                (depth, grown(outline, by: bevel.size)),
                (depth + middle.thickness, grown(outline, by: middle.size)),
                (depth + bevel.thickness, outline),
            ]
        }
        for (layer, facing) in [(layers[0], Float(-1)), (layers[layers.count - 1], Float(1))] {
            let normal = SIMD3<Float>(0, 0, facing)
            for index in 1..<(outline.count - 1) {
                solid.addTriangle(
                    [0, index, index + 1].map { SIMD3(layer.outline[$0], layer.z) },
                    normals: [normal, normal, normal])
            }
        }
        for (near, far) in zip(layers, layers.dropFirst()) {
            for index in outline.indices {
                let next = (index + 1) % outline.count
                let a = SIMD3(near.outline[index], near.z)
                let b = SIMD3(near.outline[next], near.z)
                let c = SIMD3(far.outline[next], far.z)
                let d = SIMD3(far.outline[index], far.z)
                let normal = cross(b - a, d - a)
                guard length_squared(normal) > 1e-12 else { continue }
                solid.addFace(a, b, c, d, normal: normalize(normal))
            }
        }
        return solid
    }

    /// The band between two lines in the x, y plane, given a thickness from z = 0 to `depth`: a ring, an arched frame, or
    /// a wall whose lower edge runs over its doorways.
    ///
    /// The lines have as many points; `left` lies on the left of `right` when walking along them.
    static func extrusion(between right: [SIMD2<Float>], and left: [SIMD2<Float>], depth: Float) -> Geometry {
        var solid = Geometry()
        let last = right.count - 1
        for index in 0..<last {
            for (z, facing) in [(Float(0), Float(-1)), (depth, Float(1))] {
                let corners = [right[index], right[index + 1], left[index + 1], left[index]].map { SIMD3($0, z) }
                solid.addFace(corners[0], corners[1], corners[2], corners[3], normal: [0, 0, facing])
            }
        }
        // Around the band: along the right line, back along the left, and across both ends.
        for (a, b) in zip(right, right.dropFirst()) { solid.addEdge(from: a, to: b, depth: depth) }
        for (a, b) in zip(left.dropFirst(), left) { solid.addEdge(from: a, to: b, depth: depth) }
        solid.addEdge(from: left[0], to: right[0], depth: depth)
        solid.addEdge(from: right[last], to: left[last], depth: depth)
        return solid
    }

    /// The side of an extrusion over one edge, facing away from what lies left of it.
    private mutating func addEdge(from a: SIMD2<Float>, to b: SIMD2<Float>, depth: Float) {
        let along = b - a
        guard length_squared(along) > 1e-12 else { return }
        addFace(
            SIMD3(a, 0), SIMD3(b, 0), SIMD3(b, depth), SIMD3(a, depth),
            normal: SIMD3(normalize(SIMD2(along.y, -along.x)), 0))
    }

    /// A convex counterclockwise outline with every edge moved out by `size`.
    private static func grown(_ outline: [SIMD2<Float>], by size: Float) -> [SIMD2<Float>] {
        outline.indices.map { index in
            let point = outline[index]
            let before = normalize(point - outline[(index + outline.count - 1) % outline.count])
            let after = normalize(outline[(index + 1) % outline.count] - point)
            let (normalBefore, normalAfter) = (SIMD2(before.y, -before.x), SIMD2(after.y, -after.x))
            return point + (normalBefore + normalAfter) * size / (1 + dot(normalBefore, normalAfter))
        }
    }
}

extension SIMD4<Float> {
    var xyz: SIMD3<Float> { [x, y, z] }
}

extension simd_float4x4 {
    static func translation(_ offset: SIMD3<Float>) -> simd_float4x4 {
        var matrix = matrix_identity_float4x4
        matrix.columns.3 = SIMD4(offset, 1)
        return matrix
    }

    static func rotation(_ angle: Float, around axis: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(simd_quatf(angle: angle, axis: axis))
    }

    static func scale(_ factor: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(diagonal: SIMD4(factor, 1))
    }
}

extension SIMD3<Float> {
    static let xAxis: SIMD3<Float> = [1, 0, 0]
    static let yAxis: SIMD3<Float> = [0, 1, 0]
    static let zAxis: SIMD3<Float> = [0, 0, 1]
}
