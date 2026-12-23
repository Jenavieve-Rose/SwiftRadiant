// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `BonePose`, `NormalizeQuat`, `LerpPose`, `BlendPoses` and `QuatToAxis` in the reference's
// `engine/formats/src/skeletal.cpp` and `skeletal.h`
import RadiantFoundation

/// One bone's rotation and offset relative to its parent (`BonePose`, Ritual's `skelBone_t`).
///
/// The quaternion is (x, y, z, w) as Ritual's exporter wrote it: as a column-vector rotation it is the conjugate
/// of the usual matrix (``FAKKFoundation/Axis/init(boneRotation:)``). The offset is in the parent's frame.
///
/// ```swift
/// let halfway = BonePose.interpolated(from: first, to: second, fraction: 0.5)
/// ```
public struct BonePose: Equatable, Sendable {
    /// The rotation from the bone's frame to its parent's, as Ritual stores it.
    public var rotation: Quaternion

    /// The bone's origin in its parent's frame.
    public var offset: Vector3

    /// The pose of a bone that is not moved or turned.
    public static let identity = BonePose(rotation: .identity, offset: Vector3(0, 0, 0))

    /// Creates a pose.
    ///
    /// - Parameters:
    ///   - rotation: The rotation, as Ritual stores it.
    ///   - offset: The origin in the parent's frame.
    public init(rotation: Quaternion, offset: Vector3) {
        self.rotation = rotation
        self.offset = offset
    }

    /// Returns a pose part of the way between two others (`LerpPose`): the quaternions blended along the shorter
    /// arc and normalised, the offsets blended linearly.
    ///
    /// - Parameters:
    ///   - from: The pose at fraction 0.
    ///   - to: The pose at fraction 1.
    ///   - fraction: How far to go, from 0 to 1.
    /// - Returns: The blend.
    public static func interpolated(from: BonePose, to: BonePose, fraction: Float) -> BonePose {
        let t = fraction
        let a = from.rotation
        let b = to.rotation
        let dot = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w
        let sign: Float = dot < 0 ? -1 : 1  // the shorter arc
        let rotation = normalized(
            Quaternion(
                x: a.x * (1 - t) + b.x * sign * t, y: a.y * (1 - t) + b.y * sign * t,
                z: a.z * (1 - t) + b.z * sign * t, w: a.w * (1 - t) + b.w * sign * t))
        let p = from.offset
        let q = to.offset
        let offset = Vector3(p.x * (1 - t) + q.x * t, p.y * (1 - t) + q.y * t, p.z * (1 - t) + q.z * t)
        return BonePose(rotation: rotation, offset: offset)
    }

    /// Blends two poses bone by bone (`BlendPoses`): `first` weighted `1 - fraction`, `second` weighted `fraction`.
    ///
    /// - Parameters:
    ///   - first: The poses at fraction 0.
    ///   - second: The poses at fraction 1.
    ///   - fraction: How far to go, from 0 to 1.
    /// - Returns: One pose per bone both have.
    public static func blended(_ first: [BonePose], _ second: [BonePose], fraction: Float) -> [BonePose] {
        zip(first, second).map { interpolated(from: $0, to: $1, fraction: fraction) }
    }

    /// Returns a quaternion divided by its length, or the identity for a zero quaternion (`NormalizeQuat`).
    ///
    /// - Parameter q: The quaternion.
    /// - Returns: The unit quaternion.
    private static func normalized(_ q: Quaternion) -> Quaternion {
        let length = (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w).squareRoot()
        guard length > 0 else { return .identity }
        return Quaternion(x: q.x / length, y: q.y / length, z: q.z / length, w: q.w / length)
    }
}

extension Axis {
    /// Creates the axes of a bone rotation as Ritual's exporter wrote it (`QuatToAxis`, `skeletal.cpp`).
    ///
    /// The rows are the bone's axes in its parent's frame. With rows as axes this is the usual matrix of
    /// (x, y, z, w); as a column-vector rotation it is the conjugate.
    ///
    /// - Parameter q: The bone's quaternion.
    public init(boneRotation q: Quaternion) {
        let (x, y, z, w) = (q.x, q.y, q.z, q.w)
        self.init(
            forward: Vector3(1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)),
            left: Vector3(2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)),
            up: Vector3(2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y))
        )
    }
}
