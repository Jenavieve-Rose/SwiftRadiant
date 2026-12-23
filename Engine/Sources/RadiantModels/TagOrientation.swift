// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `BoneTransform` in the reference's `engine/formats/include/fakk/skeletal.h`, `TanTagFrame` in `tan.h`,
// and `Identity`, `LerpOrientation` and the scaling in `SkeletalTag` and `TanTag` in
// `engine/fakkcompat/fc_tiki.cpp` (Ritual's `orientation_t`)
import RadiantFoundation

/// A bone's or tag's placement in model space: an origin and three axes (Ritual's `orientation_t`).
///
/// The rows of ``axis`` are the bone's own x, y and z axes, as model-space directions. Skeletal poses give one per
/// bone; TAN models store one per tag per frame.
///
/// ```swift
/// let hand = pose.bones[model.boneIndex(named: "tag_weapon_right") ?? 0]
/// let muzzle = hand.origin + 12 * hand.axis.forward
/// ```
public struct TagOrientation: Equatable, Sendable {
    /// The point, in model units.
    public var origin: Vector3

    /// The bone's x, y and z axes, as rows.
    public var axis: Axis

    /// The placement of a bone that is not moved or turned (`Identity`, `fc_tiki.cpp`).
    public static let identity = TagOrientation(origin: Vector3(0, 0, 0), axis: .identity)

    /// Creates a placement.
    ///
    /// - Parameters:
    ///   - origin: The point, in model units.
    ///   - axis: The axes, as rows.
    public init(origin: Vector3, axis: Axis) {
        self.origin = origin
        self.axis = axis
    }

    /// Returns the placement with its origin scaled and its axes kept, as the game asks for a tag of a model
    /// drawn at a scale (`SkeletalTag`, `TanTag`).
    ///
    /// ```swift
    /// let tag = orientation.scaled(by: entityScale * tikiScale)
    /// ```
    ///
    /// - Parameter scale: The scale: the entity's times the `.tik` file's.
    /// - Returns: The scaled placement.
    public func scaled(by scale: Float) -> TagOrientation {
        TagOrientation(origin: Vector3(origin.x * scale, origin.y * scale, origin.z * scale), axis: axis)
    }

    /// Returns a placement part of the way between two others, with each axis made unit length again
    /// (`LerpOrientation`, `fc_tiki.cpp`).
    ///
    /// ```swift
    /// let tag = TagOrientation.interpolated(from: previous, to: next, fraction: 1 - backlerp)
    /// ```
    ///
    /// - Parameters:
    ///   - from: The placement at fraction 0.
    ///   - to: The placement at fraction 1.
    ///   - fraction: How far to go, from 0 to 1.
    /// - Returns: The blend.
    public static func interpolated(
        from: TagOrientation, to: TagOrientation, fraction: Float
    ) -> TagOrientation {
        var forward = lerp(from.axis.forward, to.axis.forward, fraction)
        var left = lerp(from.axis.left, to.axis.left, fraction)
        var up = lerp(from.axis.up, to.axis.up, fraction)
        forward.normalize()
        left.normalize()
        up.normalize()
        return TagOrientation(
            origin: lerp(from.origin, to.origin, fraction), axis: Axis(forward: forward, left: left, up: up))
    }

    /// Returns `a + (b - a) * fraction` for each component, in the C's order.
    ///
    /// - Parameters:
    ///   - a: The value at fraction 0.
    ///   - b: The value at fraction 1.
    ///   - fraction: How far to go.
    /// - Returns: The blend.
    private static func lerp(_ a: Vector3, _ b: Vector3, _ fraction: Float) -> Vector3 {
        Vector3(a.x + (b.x - a.x) * fraction, a.y + (b.y - a.y) * fraction, a.z + (b.z - a.z) * fraction)
    }
}
