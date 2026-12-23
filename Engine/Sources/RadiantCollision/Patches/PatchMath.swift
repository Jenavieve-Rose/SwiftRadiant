// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

// Follows: engine/qcommon/q_shared.h:DotProduct, CrossProduct, VectorMA, VectorLength;
// engine/qcommon/q_math.c:VectorNormalize

/// The vector arithmetic of patch collision generation, written out as the reference's macros and functions do
/// it, so the results match it bit for bit.
///
/// The reference is built with `-ffp-contract=off`: every product and sum below rounds on its own, in the
/// order the C writes it. Comparisons against `double` constants (`0.1` and the like) widen the `float` first,
/// as C does.
///
/// ```swift
/// var normal = PatchMath.cross(d2, d1)
/// if PatchMath.normalize(&normal) == 0 { return nil }
/// ```
enum PatchMath {
    /// The size of the world along an axis, in world units (`MAP_SIZE`, `q_shared.h`).
    static let mapSize: Float = 16384

    /// Returns the dot product, summed in x, y, z order (`DotProduct`, `q_shared.h`).
    ///
    /// - Parameters:
    ///   - a: The first vector.
    ///   - b: The second vector.
    /// - Returns: `a.x * b.x + a.y * b.y + a.z * b.z`.
    @inline(__always)
    static func dot(_ a: Vector3, _ b: Vector3) -> Float {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    /// Returns the cross product (`CrossProduct`, `q_shared.h`).
    ///
    /// - Parameters:
    ///   - a: The first vector.
    ///   - b: The second vector.
    /// - Returns: `a × b`.
    @inline(__always)
    static func cross(_ a: Vector3, _ b: Vector3) -> Vector3 {
        Vector3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    /// Returns a point moved along a direction (`VectorMA`, `q_shared.h`): `v + b * s`, each product rounded.
    ///
    /// - Parameters:
    ///   - v: The start.
    ///   - s: The scale.
    ///   - b: The direction.
    /// - Returns: The moved point.
    @inline(__always)
    static func multiplyAdd(_ v: Vector3, _ s: Float, _ b: Vector3) -> Vector3 {
        Vector3(v.x + b.x * s, v.y + b.y * s, v.z + b.z * s)
    }

    /// Scales a vector to unit length as the reference does (`VectorNormalize`, `q_math.c`).
    ///
    /// The squared length is taken in `float`; at or below `FLT_EPSILON` the vector is left as it is and the
    /// squared length is returned. Otherwise the root is taken in `double`, rounded to `float`, and each
    /// component is multiplied by its reciprocal.
    ///
    /// - Parameter v: The vector to scale.
    /// - Returns: The length before scaling, or the squared length when it was too short to scale.
    @discardableResult
    static func normalize(_ v: inout Vector3) -> Float {
        var length = v.x * v.x + v.y * v.y + v.z * v.z
        if length > Float.ulpOfOne {
            length = Float(Double(length).squareRoot())
            let inverse = 1 / length
            v.x *= inverse
            v.y *= inverse
            v.z *= inverse
        }
        return length
    }

    /// Returns the vector's length (`VectorLength`, `q_shared.h`): the root of the `float` sum, taken in `double`.
    ///
    /// - Parameter v: The vector.
    /// - Returns: The length.
    static func length(_ v: Vector3) -> Float {
        Float(Double(v.x * v.x + v.y * v.y + v.z * v.z).squareRoot())
    }

    /// Returns the vector pointing the other way by subtracting it from the origin (`VectorSubtract` from
    /// `vec3_origin`), which turns +0 into +0 where ``Vector3/negated`` (`VectorNegate`) gives −0.
    ///
    /// - Parameter v: The vector.
    /// - Returns: `0 - v` for each component.
    static func fromOrigin(_ v: Vector3) -> Vector3 {
        Vector3(0 - v.x, 0 - v.y, 0 - v.z)
    }
}
