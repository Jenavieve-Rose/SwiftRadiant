// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: class Quat, vector.h; NormalizeQuat, q_math.c

/// A rotation as a quaternion, x, y and z the vector part and w the scalar (Ritual's `Quat`, `float [4]`).
///
/// The arithmetic works on each component in single precision, as the C++ class does. Models' bones and
/// cameras blend rotations with ``slerp(from:to:fraction:)``.
///
/// ```swift
/// let turn = Quaternion(angles: Vector3(0, 90, 0))
/// let halfway = Quaternion.slerp(from: .identity, to: turn, fraction: 0.5)
/// ```
public struct Quaternion: Equatable, Sendable {
    /// The first component of the vector part.
    public var x: Float

    /// The second component of the vector part.
    public var y: Float

    /// The third component of the vector part.
    public var z: Float

    /// The scalar part.
    public var w: Float

    /// The rotation that turns nothing.
    public static let identity = Quaternion(x: 0, y: 0, z: 0, w: 1)

    /// Creates a quaternion from its components (`Quat( x, y, z, w )`).
    ///
    /// - Parameters:
    ///   - x: The first component of the vector part.
    ///   - y: The second.
    ///   - z: The third.
    ///   - w: The scalar part.
    public init(x: Float, y: Float, z: Float, w: Float) {
        self.x = x
        self.y = y
        self.z = z
        self.w = w
    }

    /// The quaternion's length (`Quat::length`).
    public var length: Float { (x * x + y * y + z * z + w * w).squareRoot() }

    /// Scales the quaternion to unit length and returns the length it had (`Quat::normalize`, `NormalizeQuat`).
    ///
    /// A zero quaternion stays zero.
    ///
    /// ```swift
    /// var rotation = Quaternion(x: 0, y: 0, z: 0, w: 2)
    /// rotation.normalize()  // 2, and w is now 1
    /// ```
    ///
    /// - Returns: The length before the change.
    @discardableResult
    public mutating func normalize() -> Float {
        let length = self.length
        if length != 0 {
            let inverse = 1 / length
            x *= inverse
            y *= inverse
            z *= inverse
            w *= inverse
        }
        return length
    }

    /// Returns whether two quaternions differ as Ritual's `operator!=` decides it.
    ///
    /// Ritual's operator reads `x != x' || y != y' || z != z' && w != w'`; the `&&` binds first, so a
    /// difference in z alone or in w alone doesn't count. Use `!=` for the real answer.
    ///
    /// ```swift
    /// Quaternion(x: 0, y: 0, z: 0, w: 1).differs(from: .identity)  // false
    /// ```
    ///
    /// - Parameter other: The other quaternion.
    /// - Returns: The result of Ritual's expression.
    public func differs(from other: Quaternion) -> Bool {
        x != other.x || y != other.y || (z != other.z && w != other.w)
    }

    /// Returns the sum of two quaternions (`operator+`).
    ///
    /// - Parameters:
    ///   - lhs: The first quaternion.
    ///   - rhs: The second quaternion.
    /// - Returns: The sum of each component.
    public static func + (lhs: Quaternion, rhs: Quaternion) -> Quaternion {
        Quaternion(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z, w: lhs.w + rhs.w)
    }

    /// Returns the difference of two quaternions (`operator-`).
    ///
    /// - Parameters:
    ///   - lhs: The first quaternion.
    ///   - rhs: The second quaternion.
    /// - Returns: The difference of each component.
    public static func - (lhs: Quaternion, rhs: Quaternion) -> Quaternion {
        Quaternion(x: lhs.x - rhs.x, y: lhs.y - rhs.y, z: lhs.z - rhs.z, w: lhs.w - rhs.w)
    }

    /// Returns a quaternion scaled (`operator*( Quat, float )`).
    ///
    /// - Parameters:
    ///   - lhs: The quaternion.
    ///   - rhs: The scale.
    /// - Returns: Each component times the scale.
    public static func * (lhs: Quaternion, rhs: Float) -> Quaternion {
        Quaternion(x: lhs.x * rhs, y: lhs.y * rhs, z: lhs.z * rhs, w: lhs.w * rhs)
    }

    /// Returns a quaternion scaled (`operator*( float, Quat )`).
    ///
    /// - Parameters:
    ///   - lhs: The scale.
    ///   - rhs: The quaternion.
    /// - Returns: Each component times the scale.
    public static func * (lhs: Float, rhs: Quaternion) -> Quaternion { rhs * lhs }

    /// Adds a quaternion to this one (`operator+=`).
    ///
    /// - Parameters:
    ///   - lhs: The quaternion to change.
    ///   - rhs: The quaternion to add.
    public static func += (lhs: inout Quaternion, rhs: Quaternion) { lhs = lhs + rhs }

    /// Subtracts a quaternion from this one (`operator-=`).
    ///
    /// - Parameters:
    ///   - lhs: The quaternion to change.
    ///   - rhs: The quaternion to subtract.
    public static func -= (lhs: inout Quaternion, rhs: Quaternion) { lhs = lhs - rhs }

    /// Scales this quaternion (`operator*=`).
    ///
    /// - Parameters:
    ///   - lhs: The quaternion to change.
    ///   - rhs: The scale.
    public static func *= (lhs: inout Quaternion, rhs: Float) { lhs = lhs * rhs }

    /// Returns a quaternion with every component negated, the same rotation (`Quat::operator-`).
    ///
    /// - Parameter operand: The quaternion.
    /// - Returns: The negated quaternion.
    public static prefix func - (operand: Quaternion) -> Quaternion {
        Quaternion(x: -operand.x, y: -operand.y, z: -operand.z, w: -operand.w)
    }
}
