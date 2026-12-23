// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: DotProduct, CrossProduct, VectorNormalize, VectorMA, ClearBounds, AddPointToBounds, PlaneTypeForNormal
// and Q_rint, id's common/mathlib.c and q3map/qbsp.h

/// A point or direction as q3map keeps it: three `float`s (`vec3_t` with `vec_t` as `float`).
typealias Vec3 = SIMD3<Float>

/// The constants q3map's geometry shares (`qbsp.h`, `polylib.h`, `qfiles.h`).
enum GeometryConstants {
    /// The distance within which a point lies on a plane (`ON_EPSILON`, `polylib.h`).
    static let onEpsilon: Float = 0.1

    /// The most points a winding may have (`MAX_POINTS_ON_WINDING`, `polylib.h`).
    static let maximumWindingPoints = 64

    /// The largest coordinate in the world (`MAX_WORLD_COORD`, FAKK's `qfiles.h`).
    ///
    /// Ritual's header has `128*128`, not id's `128*1024`, and their compiler's base windings are that size:
    /// only windings cut from a 16384-unit square give `swamp1.bsp` model 24 its bounds to the bit
    /// (-43.00045394897461 to 45) and its origin (2307, not 2308).
    static let maximumWorldCoordinate: Float = 128 * 128

    /// The smallest coordinate in the world (`MIN_WORLD_COORD`, FAKK's `qfiles.h`).
    static let minimumWorldCoordinate: Float = -128 * 128

    /// The width of the world (`WORLD_SIZE`, `qfiles.h`).
    static let worldSize: Float = maximumWorldCoordinate - minimumWorldCoordinate

    /// The epsilon of the BSP's face splits (`CLIP_EPSILON`, `qbsp.h`).
    static let clipEpsilon: Float = 0.1

    /// The plane number that marks a leaf (`PLANENUM_LEAF`, `qbsp.h`).
    static let leafPlane = -1

    /// The bounds `ClearBounds` starts from.
    static let clearedBound: Float = 99999
}

/// The vector operations of id's `mathlib.c`, written out so that no step is fused or reordered.
enum GeometryMath {
    /// The dot product, summed left to right in `float` (`DotProduct`).
    ///
    /// - Parameters:
    ///   - a: The first vector.
    ///   - b: The second vector.
    /// - Returns: `a.x * b.x + a.y * b.y + a.z * b.z`.
    @inline(__always)
    static func dot(_ a: Vec3, _ b: Vec3) -> Float {
        Float(wideDot(a, b))
    }

    /// The dot product kept in `double`, as Ritual's x87 build evaluates it before storing the result.
    ///
    /// Products of two floats are exact in a double; only the sums round.
    ///
    /// - Parameters:
    ///   - a: The first vector.
    ///   - b: The second vector.
    /// - Returns: `a.x * b.x + a.y * b.y + a.z * b.z` in `double`.
    @inline(__always)
    static func wideDot(_ a: Vec3, _ b: Vec3) -> Double {
        Double(a.x) * Double(b.x) + Double(a.y) * Double(b.y) + Double(a.z) * Double(b.z)
    }

    /// The cross product (`CrossProduct`).
    ///
    /// - Parameters:
    ///   - a: The first vector.
    ///   - b: The second vector.
    /// - Returns: `a × b`.
    @inline(__always)
    static func cross(_ a: Vec3, _ b: Vec3) -> Vec3 {
        let (ax, ay, az) = (Double(a.x), Double(a.y), Double(a.z))
        let (bx, by, bz) = (Double(b.x), Double(b.y), Double(b.z))
        return Vec3(Float(ay * bz - az * by), Float(az * bx - ax * bz), Float(ax * by - ay * bx))
    }

    /// The vector's length (`VectorLength`), the square root taken in `double`.
    ///
    /// - Parameter v: The vector.
    /// - Returns: Its length.
    @inline(__always)
    static func length(_ v: Vec3) -> Float {
        Float(wideDot(v, v).squareRoot())
    }

    /// The vector scaled to length 1 and its old length (`VectorNormalize`).
    ///
    /// The length and its reciprocal are stored as `float` before the scaling, as id's `vec_t` code does: the
    /// planes of Ritual's files match this to the bit and miss a normalisation kept in `double`.
    ///
    /// - Parameter v: The vector.
    /// - Returns: The unit vector, or zero when `v` is zero, and the length.
    @inline(__always)
    static func normalize(_ v: Vec3) -> (vector: Vec3, length: Float) {
        let length = Float(wideDot(v, v).squareRoot())
        guard length != 0 else { return (.zero, 0) }
        let inverse = Double(Float(1.0 / Double(length)))
        let vector = Vec3(Float(Double(v.x) * inverse), Float(Double(v.y) * inverse), Float(Double(v.z) * inverse))
        return (vector, length)
    }

    /// `a + scale * b`, each component computed in `double` as `VectorMA` takes a `double` scale.
    ///
    /// - Parameters:
    ///   - a: The start.
    ///   - scale: The scale.
    ///   - b: The direction.
    /// - Returns: The sum, rounded to `float`.
    @inline(__always)
    static func multiplyAdd(_ a: Vec3, _ scale: Double, _ b: Vec3) -> Vec3 {
        Vec3(
            Float(Double(a.x) + scale * Double(b.x)), Float(Double(a.y) + scale * Double(b.y)),
            Float(Double(a.z) + scale * Double(b.z)))
    }

    /// Rounds to the nearest integer, halves up (`Q_rint`: `floor(x + 0.5)`).
    ///
    /// - Parameter value: The value.
    /// - Returns: The rounded value.
    @inline(__always)
    static func rint(_ value: Float) -> Float {
        Float((Double(value) + 0.5).rounded(.down))
    }

    /// The plane type of a normal: 0, 1 or 2 when it lies along that axis, else 3 (`PlaneTypeForNormal`).
    ///
    /// - Parameter normal: The unit normal.
    /// - Returns: The type.
    static func planeType(_ normal: Vec3) -> Int {
        if normal.x == 1 || normal.x == -1 { return 0 }
        if normal.y == 1 || normal.y == -1 { return 1 }
        if normal.z == 1 || normal.z == -1 { return 2 }
        return 3
    }
}

/// An axis-aligned box that grows to take in points (`ClearBounds` and `AddPointToBounds`).
struct Bounds: Equatable, Sendable {
    /// The smallest corner.
    var mins = Vec3(repeating: GeometryConstants.clearedBound)

    /// The largest corner.
    var maxs = Vec3(repeating: -GeometryConstants.clearedBound)

    /// Whether no point has been added (`mins > maxs` on the first axis).
    var isEmpty: Bool { mins.x > maxs.x }

    /// Grows the box to take in a point (`AddPointToBounds`).
    ///
    /// - Parameter point: The point.
    mutating func add(_ point: Vec3) {
        mins = pointwiseMin(mins, point)
        maxs = pointwiseMax(maxs, point)
    }
}
