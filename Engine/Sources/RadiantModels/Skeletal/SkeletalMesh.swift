// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SkelBone`, `SkelWeight`, `SkelVertex` and `SkelSurface` in the reference's
// `engine/formats/include/fakk/skeletal.h` (Ritual's `skelBoneName_t`, `skelWeight_t`, `skelVertex_t` and
// `skelSurface_t` in `qfiles.h`)
import RadiantFoundation

/// One bone of a skeleton (`skelBoneName_t`).
///
/// Parents come before their children in every skeleton, so a pose composes in one pass from the first bone.
public struct SkeletalBone: Equatable, Sendable {
    /// The bone's name, such as `Bip01 Head` or `TAG_WEAPON_RIGHT`.
    public var name: String

    /// The parent's index in the skeleton, or `nil` for a root.
    public var parent: Int?

    /// The bone's flags; version 1 files have none.
    public var flags: Int32

    /// The flag of a bone the legs animation drives (`TIKI_BONEFLAG_LEG`).
    public static let legFlag: Int32 = 1

    /// A Boolean value that indicates whether the legs animation drives the bone rather than the torso's.
    public var isLeg: Bool { flags & Self.legFlag != 0 }

    /// Creates a bone.
    ///
    /// - Parameters:
    ///   - name: The bone's name.
    ///   - parent: The parent's index, or `nil` for a root.
    ///   - flags: The bone's flags.
    public init(name: String, parent: Int?, flags: Int32) {
        self.name = name
        self.parent = parent
        self.flags = flags
    }
}

/// One bone's pull on a vertex (`skelWeight_t`).
public struct SkeletalWeight: Equatable, Sendable {
    /// The bone's index in the skeleton.
    public var bone: Int

    /// The share of the vertex's position this bone gives; a vertex's weights add up to 1.
    public var weight: Float

    /// The vertex's position in the bone's frame.
    public var offset: Vector3
}

/// One vertex of a skeletal surface (`skelVertex_t`).
public struct SkeletalVertex: Equatable, Sendable {
    /// The normal, in the model's rest frame.
    public var normal: Vector3

    /// The texture coordinates.
    public var textureCoordinates: SIMD2<Float>

    /// The bones that place the vertex, at least one.
    public var weights: [SkeletalWeight]
}

/// One surface of a skeletal model: triangles over weighted vertices (`skelSurface_t`).
public struct SkeletalSurface: Equatable, Sendable {
    /// The surface's name, which `.tik` `surface` lines name.
    public var name: String

    /// The fewest vertices the surface keeps when its level of detail drops.
    public var minimumLevelOfDetail: Int

    /// The vertex indexes, three per triangle.
    public var indexes: [Int32]

    /// The vertices.
    public var vertices: [SkeletalVertex]

    /// For each vertex, the vertex it collapses onto when the level of detail drops: itself or a lower one.
    public var collapseMap: [Int32]
}
