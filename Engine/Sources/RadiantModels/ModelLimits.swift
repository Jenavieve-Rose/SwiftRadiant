// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the `kSkel*` and `kTan*` limits in the reference's `engine/formats/include/fakk/skeletal.h` and
// `tan.h` (Ritual's `TIKI_*` limits in `qfiles.h`)

/// The largest counts a skeletal or TAN model file may hold (Ritual's `TIKI_*` limits).
///
/// Decoders check every count in a file against these before they allocate anything.
public enum ModelLimits {
    /// The most bones in a skeleton (`TIKI_SKEL_MAXBONES`).
    public static let bones = 100

    /// The most surfaces in a model (`TIKI_MAX_SURFACES`).
    public static let surfaces = 32

    /// The most vertices in a surface (`TIKI_MAX_VERTS`).
    public static let vertices = 1200

    /// The most triangles in a surface (`TIKI_MAX_TRIANGLES`).
    public static let triangles = 4096

    /// The most frames in an animation (`TIKI_MAX_FRAMES`).
    public static let frames = 2048

    /// The most bone weights on one skeletal vertex: one per bone.
    public static let weights = bones

    /// The most tags in a TAN model (`TIKI_MAX_TAGS`).
    public static let tags = 16
}
