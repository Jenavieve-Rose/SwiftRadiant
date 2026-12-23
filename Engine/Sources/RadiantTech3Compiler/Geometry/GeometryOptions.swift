// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the -nodetail, -nowater, -fulldetail, -nofog, -notjunc, -nosubdivide and -samplesize switches of
// main, id's q3map/bsp.c

/// The switches of the BSP stage (`q3map -bsp`).
public struct GeometryOptions: Equatable, Sendable {
    /// Drops detail brushes (`-nodetail`).
    public var noDetail = false

    /// Drops water, slime and lava brushes (`-nowater`).
    public var noWater = false

    /// Treats detail brushes as structural (`-fulldetail`).
    public var fullDetail = false

    /// Skips cutting surfaces by fog brushes (`-nofog`).
    public var noFog = false

    /// Skips t-junction fixing (`-notjunc`).
    public var noTJunctions = false

    /// Skips `tesssize` subdivision (`-nosubdivide`).
    public var noSubdivide = false

    /// The units per lightmap texel when a shader gives none (`-samplesize`); Ritual's compiler uses 32.
    public var sampleSize = 32

    /// Fixes three bugs of Ritual's compiler that its retail files show; off by default, giving retail's output.
    ///
    /// - A brush moved to its entity's origin gets windings on its bevel sides too, so it makes surfaces of no
    ///   area (9 in `swamp1.bsp`, 73 in `homes2evil.bsp`). Fixed, bevels get no winding, as in id's compiler.
    /// - An area portal leaf the flood reaches after another leaf of the same portal brush keeps no area (-1),
    ///   as two of `homes2evil.bsp`'s do. Fixed, every such leaf gets the area, as in id's compiler.
    /// - A face drawn as a triangle fan writes three times the indexes it uses (the loop id's source marks
    ///   `FIXME`; about 48 KB in `homes2evil.bsp`, 3 KB in `swamp1.bsp`). Fixed, a fan writes only its own, as
    ///   id's released source does.
    ///
    /// None changes how the game plays a retail map; the fixed files are smaller and every leaf has an area.
    public var fixesRitualBugs = false

    /// Whether independent work runs on several cores; the result is the same.
    public var isParallel = true

    /// Creates the default options.
    public init() {}
}
