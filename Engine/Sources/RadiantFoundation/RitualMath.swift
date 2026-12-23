// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: AngleVectors, q_mathsys.c
import Foundation

/// Ritual's own versions of id's maths, where they round differently from the engine's.
///
/// The type has no cases because it is never instantiated.
public enum RitualMath {
    /// Returns the directions an observer with angles calls forward, left and up (`AngleVectors`).
    ///
    /// Ritual's version gives left where id's gives right, and computes it directly, so its zeros keep the sign
    /// Ritual's arithmetic gives them. The sines and cosines are worked out in double precision, from the angle
    /// in radians rounded to single precision.
    ///
    /// ```swift
    /// let (forward, left, up) = RitualMath.angleVectors(Vector3(0, 90, 0))
    /// ```
    ///
    /// - Parameter angles: Pitch, yaw and roll in degrees.
    /// - Returns: Three unit vectors.
    public static func angleVectors(_ angles: Vector3) -> (forward: Vector3, left: Vector3, up: Vector3) {
        let (sinYaw, cosYaw) = sineAndCosine(degrees: angles.y)
        let (sinPitch, cosPitch) = sineAndCosine(degrees: angles.x)
        let (sinRoll, cosRoll) = sineAndCosine(degrees: angles.z)
        let forward = Vector3(cosPitch * cosYaw, cosPitch * sinYaw, -sinPitch)
        let left = Vector3(
            sinRoll * sinPitch * cosYaw + cosRoll * -sinYaw,
            sinRoll * sinPitch * sinYaw + cosRoll * cosYaw,
            sinRoll * cosPitch
        )
        let up = Vector3(
            cosRoll * sinPitch * cosYaw + -sinRoll * -sinYaw,
            cosRoll * sinPitch * sinYaw + -sinRoll * cosYaw,
            cosRoll * cosPitch
        )
        return (forward, left, up)
    }

    /// Returns the sine and cosine of an angle in degrees as `AngleVectors` works them out.
    ///
    /// - Parameter degrees: The angle.
    /// - Returns: Both values: the angle in radians is rounded to single precision, and each function is
    ///   worked out in double precision.
    private static func sineAndCosine(degrees: Float) -> (sine: Float, cosine: Float) {
        QuakeAngle.sineAndCosine(radians: Float(Double(degrees) * (Double.pi * 2 / 360)))
    }
}
