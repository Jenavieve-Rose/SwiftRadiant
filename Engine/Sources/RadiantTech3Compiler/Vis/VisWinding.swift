// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: plane_t, winding_t, VisChopWinding, PassageChopWinding, PlaneFromWinding and SetPortalSphere, id's
// q3map/vis.h, q3map/visflow.c and q3map/vis.c

/// A plane of the visibility stage, in single precision as q3map keeps it (`plane_t`).
struct VisPlane: Equatable, Sendable {
    /// The unit normal.
    var normal: SIMD3<Float>

    /// The distance from the origin along the normal.
    var dist: Float

    /// The same plane facing the other way, negated as q3map negates it (`VectorSubtract (vec3_origin, …)`).
    var flipped: VisPlane {
        VisPlane(normal: SIMD3<Float>(repeating: 0) - normal, dist: -dist)
    }

    /// Returns a point's signed distance from the plane, summed in q3map's order in single precision.
    ///
    /// - Parameter point: The point.
    /// - Returns: `DotProduct (point, normal) - dist`.
    @inline(__always)
    func distance(to point: SIMD3<Float>) -> Float {
        VisMath.dot(point, normal) - dist
    }
}

/// The vector arithmetic of q3map's `mathlib`, kept to its order of operations and its precision.
enum VisMath {
    /// The plane-side tolerance of the vis stage (`ON_EPSILON`), a double in C, so every comparison with it is
    /// made in double precision.
    static let onEpsilon = 0.1

    /// Returns the dot product summed left to right in single precision (`DotProduct`).
    ///
    /// - Parameters:
    ///   - a: The first vector.
    ///   - b: The second vector.
    /// - Returns: `a[0]*b[0] + a[1]*b[1] + a[2]*b[2]`.
    @inline(__always)
    static func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    /// Returns the cross product (`CrossProduct`).
    ///
    /// - Parameters:
    ///   - a: The first vector.
    ///   - b: The second vector.
    /// - Returns: `a × b`.
    @inline(__always)
    static func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    /// Returns a vector scaled to unit length as `VectorNormalize` does: the length's square root is taken in
    /// double precision and kept as a float, and its reciprocal likewise.
    ///
    /// - Parameter v: The vector.
    /// - Returns: The unit vector, or zero for a zero vector.
    static func normalize(_ v: SIMD3<Float>) -> SIMD3<Float> {
        let length = Float((Double(v.x * v.x + v.y * v.y + v.z * v.z)).squareRoot())
        if length == 0 { return SIMD3(repeating: 0) }
        let inverse = Float(1.0 / Double(length))
        return v * inverse
    }

    /// Returns a vector's length as `VectorLength` does: float squares summed in double precision.
    ///
    /// - Parameter v: The vector.
    /// - Returns: The length.
    static func length(_ v: SIMD3<Float>) -> Double {
        var sum = 0.0
        sum += Double(v.x * v.x)
        sum += Double(v.y * v.y)
        sum += Double(v.z * v.z)
        return sum.squareRoot()
    }
}

/// A convex polygon of the visibility stage (`winding_t`).
///
/// q3map gives every stack winding room for ``fixedCapacity`` points and a portal's own winding room for as
/// many as it has, up to ``capacity``. This type keeps up to ``fixedCapacity`` points in line, which every
/// chopped winding fits, and a larger portal's points in an array; a chop still gives up, as q3map's does, when
/// its result would pass ``fixedCapacity``.
struct VisWinding: Sendable {
    /// The most points a portal's winding may have (`MAX_POINTS_ON_WINDING`).
    static let capacity = 64

    /// The most points a chopped winding may have (`MAX_POINTS_ON_FIXED_WINDING`).
    static let fixedCapacity = 12

    /// The number of points in use (`numpoints`).
    private(set) var count = 0

    /// The points of a winding of up to ``fixedCapacity`` points; the first ``count`` are in use.
    private var small = InlineArray<12, SIMD3<Float>>(repeating: SIMD3(repeating: 0))

    /// The points of a larger winding; empty otherwise.
    private var large: [SIMD3<Float>] = []

    /// Creates a winding with no points.
    init() {}

    /// Creates a winding from points.
    ///
    /// - Parameter points: The points, at most ``capacity``.
    init(_ points: [SIMD3<Float>]) {
        if points.count > Self.fixedCapacity {
            large = Array(points.prefix(Self.capacity))
            count = large.count
        } else {
            for point in points { append(point) }
        }
    }

    /// The point at a position.
    ///
    /// - Parameter index: The position, below ``count``.
    @inline(__always)
    subscript(index: Int) -> SIMD3<Float> {
        count > Self.fixedCapacity ? large[index] : small[index]
    }

    /// The points in use, in order.
    var points: [SIMD3<Float>] {
        (0..<count).map { self[$0] }
    }

    /// The points in reverse order, as the back of a portal holds them.
    var reversed: VisWinding {
        VisWinding(points.reversed())
    }

    /// Adds a point at the end of a winding of fewer than ``fixedCapacity`` points.
    ///
    /// - Parameter point: The point.
    @inline(__always)
    mutating func append(_ point: SIMD3<Float>) {
        small[count] = point
        count += 1
    }

    /// The plane through the first three points (`PlaneFromWinding`).
    var plane: VisPlane {
        let v1 = self[2] - self[1]
        let v2 = self[0] - self[1]
        let normal = VisMath.normalize(VisMath.cross(v2, v1))
        return VisPlane(normal: normal, dist: VisMath.dot(self[0], normal))
    }

    /// The centre and radius of a sphere around the points (`SetPortalSphere`).
    var sphere: (origin: SIMD3<Float>, radius: Float) {
        var total = SIMD3<Float>(repeating: 0)
        for index in 0..<count { total += self[index] }
        total /= Float(count)
        var best: Float = 0
        for index in 0..<count {
            let radius = Float(VisMath.length(self[index] - total))
            if radius > best { best = radius }
        }
        return (total, best)
    }
}
