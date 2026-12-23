// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: VectorNormalize, ColorNormalize, MakeNormalVectors, PlaneFromPoints, PlaneTypeForNormal and
// NormalToLatLong, id's common/mathlib.c; AngleVectors, id's code/game/q_math.c
import Foundation
import RadiantFoundation

/// The vector arithmetic of id's tools, with their precision.
///
/// `vec_t` is `float`, but the processors the tools were built for worked every expression in `double` and rounded
/// only when a value was stored. So sums and products here are worked in `double` and narrowed where the original
/// tool stores them; relighting retail's maps tells which values it stored and which it kept wide.
enum LightMath {
    /// Scales a vector to unit length and returns its old length (`VectorNormalize`).
    ///
    /// A zero vector stays zero and gives 0.
    ///
    /// - Parameter vector: The vector, changed in place.
    /// - Returns: The length before the change.
    @discardableResult
    static func normalize(_ vector: inout Vector3) -> Float {
        let result = GeometryMath.normalize(vector)
        vector = result.vector
        return result.length
    }

    /// Returns a vector scaled to unit length (`VectorNormalize( in, out )`).
    ///
    /// - Parameter vector: The vector.
    /// - Returns: The unit vector, or zero.
    static func normalized(_ vector: Vector3) -> Vector3 {
        var result = vector
        normalize(&result)
        return result
    }

    /// Returns a vector's length (`VectorLength`).
    ///
    /// - Parameter vector: The vector.
    /// - Returns: The length.
    static func length(_ vector: Vector3) -> Float { Float(wideLength(vector)) }

    /// Returns a vector's length in `double`, as `VectorLength` returns it.
    ///
    /// - Parameter vector: The vector.
    /// - Returns: The length.
    static func wideLength(_ vector: Vector3) -> Double { GeometryMath.wideDot(vector, vector).squareRoot() }

    /// Returns the point a fraction of the way from one point to another, each coordinate worked in `double`.
    ///
    /// - Parameters:
    ///   - start: The start.
    ///   - stop: The end.
    ///   - fraction: The fraction.
    /// - Returns: The point.
    @inline(__always)
    static func between(_ start: Vector3, _ stop: Vector3, _ fraction: Double) -> Vector3 {
        Vector3(
            Float(Double(start.x) + fraction * (Double(stop.x) - Double(start.x))),
            Float(Double(start.y) + fraction * (Double(stop.y) - Double(start.y))),
            Float(Double(start.z) + fraction * (Double(stop.z) - Double(start.z))))
    }

    /// Scales a colour so that its largest component is 1 (`ColorNormalize`).
    ///
    /// - Parameter color: The colour.
    /// - Returns: The scaled colour, or white when every component is 0.
    static func colorNormalized(_ color: Vector3) -> Vector3 {
        let largest = max(color.x, max(color.y, color.z))
        if largest == 0 { return Vector3(1, 1, 1) }
        let scale = Float(1.0 / Double(largest))
        return color * scale
    }

    /// Returns two unit vectors perpendicular to a unit vector and to each other (`MakeNormalVectors`).
    ///
    /// - Parameter forward: The unit vector.
    /// - Returns: The right and up vectors.
    static func normalVectors(_ forward: Vector3) -> (right: Vector3, up: Vector3) {
        var right = Vector3(forward.z, -forward.x, forward.y)
        right = GeometryMath.multiplyAdd(right, Double(-GeometryMath.dot(right, forward)), forward)
        normalize(&right)
        return (right, GeometryMath.cross(right, forward))
    }

    /// Returns the plane through three points, or `nil` for a degenerate triangle (`PlaneFromPoints`).
    ///
    /// The normal points out of the clock for clockwise points.
    ///
    /// - Parameters:
    ///   - a: The first point.
    ///   - b: The second point.
    ///   - c: The third point.
    /// - Returns: The normal in `xyz` and the distance in `w`, or `nil`.
    static func plane(_ a: Vector3, _ b: Vector3, _ c: Vector3) -> SIMD4<Float>? {
        var normal = GeometryMath.cross(c - a, b - a)
        if normalize(&normal) == 0 { return nil }
        return SIMD4(normal, GeometryMath.dot(a, normal))
    }

    /// Returns the axis a normal lies along, 0 to 2, or 3 when it lies along none (`PlaneTypeForNormal`).
    ///
    /// - Parameter normal: The unit normal.
    /// - Returns: The plane type.
    static func planeType(_ normal: Vector3) -> Int {
        if normal.x == 1 || normal.x == -1 { return 0 }
        if normal.y == 1 || normal.y == -1 { return 1 }
        if normal.z == 1 || normal.z == -1 { return 2 }
        return 3
    }

    /// Encodes a unit normal in two bytes, longitude then latitude (`NormalToLatLong`).
    ///
    /// Rounding can leave a unit vector's height a little over 1, where id's `acos` isn't a number and its cast
    /// to `int` is undefined; the byte is then 0, as on the processors the tools were built for.
    ///
    /// - Parameter normal: The unit normal.
    /// - Returns: The two bytes.
    static func latLong(_ normal: Vector3) -> (UInt8, UInt8) {
        if normal.x == 0 && normal.y == 0 {
            return normal.z > 0 ? (0, 0) : (128, 0)
        }
        let scale = Double(Float(255.0) / Float(360.0))
        let a = atan2(Double(normal.y), Double(normal.x)) * 180 / Double.pi * scale
        let b = acos(Double(normal.z)) * 180 / Double.pi * scale
        // The processor turns a value that isn't a number into 0x80000000, whose low byte is 0.
        return (b.isNaN ? 0 : UInt8(truncatingIfNeeded: Int(b)), a.isNaN ? 0 : UInt8(truncatingIfNeeded: Int(a)))
    }

    /// Returns the forward vector of pitch, yaw and roll angles in degrees (`AngleVectors`).
    ///
    /// The angles in radians, and each sine and cosine, are stored as `float`; π is exact. All 400 spotlights of a
    /// test map built with the original tool agree.
    ///
    /// - Parameter angles: Pitch, yaw and roll.
    /// - Returns: The unit vector the angles face.
    static func forward(_ angles: Vector3) -> Vector3 {
        let toRadians = Double.pi * 2 / 360
        let yaw = Float(Double(angles.y) * toRadians)
        let pitch = Float(Double(angles.x) * toRadians)
        let sy = Float(sin(Double(yaw)))
        let cy = Float(cos(Double(yaw)))
        let sp = Float(sin(Double(pitch)))
        let cp = Float(cos(Double(pitch)))
        return Vector3(cp * cy, cp * sy, -sp)
    }
}
