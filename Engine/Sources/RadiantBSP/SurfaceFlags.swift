// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SURF_*` and `CONTENTS_*` in Ritual's `surfaceflags.h`

/// What a surface is like to walk on, shoot at and light (`SURF_*`).
///
/// ```swift
/// if shader.surfaceFlags.contains(.sky) { skipLighting() }
/// ```
public struct SurfaceFlags: OptionSet, Hashable, Sendable {
    /// The bits as the map stores them.
    public let rawValue: UInt32

    /// Creates a set from stored bits; bits without a name are kept.
    ///
    /// - Parameter rawValue: The bits.
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// Falling on it never hurts (`SURF_NODAMAGE`).
    public static let noDamage = SurfaceFlags(rawValue: 1 << 0)
    /// It has almost no friction (`SURF_SLICK`).
    public static let slick = SurfaceFlags(rawValue: 1 << 1)
    /// It shows the sky (`SURF_SKY`).
    public static let sky = SurfaceFlags(rawValue: 1 << 2)
    /// It is a ladder (`SURF_LADDER`).
    public static let ladder = SurfaceFlags(rawValue: 1 << 3)
    /// Missiles vanish on it without exploding (`SURF_NOIMPACT`).
    public static let noImpact = SurfaceFlags(rawValue: 1 << 4)
    /// Missiles leave no marks on it (`SURF_NOMARKS`).
    public static let noMarks = SurfaceFlags(rawValue: 1 << 5)
    /// It casts shadows even when not drawn (`SURF_CASTSHADOW`).
    public static let castShadow = SurfaceFlags(rawValue: 1 << 6)
    /// No draw surface is made for it (`SURF_NODRAW`).
    public static let noDraw = SurfaceFlags(rawValue: 1 << 7)
    /// It needs no lightmap (`SURF_NOLIGHTMAP`).
    public static let noLightmap = SurfaceFlags(rawValue: 1 << 10)
    /// Shadows test its texture's alpha per pixel (`SURF_ALPHASHADOW`).
    public static let alphaShadow = SurfaceFlags(rawValue: 1 << 11)
    /// It makes no footstep sounds (`SURF_NOSTEPS`).
    public static let noSteps = SurfaceFlags(rawValue: 1 << 13)
    /// Collision ignores curves with it (`SURF_NONSOLID`).
    public static let nonSolid = SurfaceFlags(rawValue: 1 << 14)
    /// Bullets ricochet off it (`SURF_RICOCHET`).
    public static let ricochet = SurfaceFlags(rawValue: 1 << 15)
    /// A wood surface (`SURF_TYPE_WOOD`).
    public static let typeWood = SurfaceFlags(rawValue: 1 << 16)
    /// A metal surface (`SURF_TYPE_METAL`).
    public static let typeMetal = SurfaceFlags(rawValue: 1 << 17)
    /// A stone surface (`SURF_TYPE_ROCK`).
    public static let typeRock = SurfaceFlags(rawValue: 1 << 18)
    /// A dirt surface (`SURF_TYPE_DIRT`).
    public static let typeDirt = SurfaceFlags(rawValue: 1 << 19)
    /// A metal grill (`SURF_TYPE_GRILL`).
    public static let typeGrill = SurfaceFlags(rawValue: 1 << 20)
    /// Grass or loamy dirt (`SURF_TYPE_ORGANIC`).
    public static let typeOrganic = SurfaceFlags(rawValue: 1 << 21)
    /// Swamp dirt or flesh (`SURF_TYPE_SQUISHY`).
    public static let typeSquishy = SurfaceFlags(rawValue: 1 << 22)
    /// Dynamic lights skip it (`SURF_NODLIGHT`).
    public static let noDynamicLight = SurfaceFlags(rawValue: 1 << 23)
    /// The compiler prefers its plane as a partitioner (`SURF_HINT`).
    public static let hint = SurfaceFlags(rawValue: 1 << 24)
    /// It is a patch (`SURF_PATCH`).
    public static let patch = SurfaceFlags(rawValue: 1 << 29)

    /// Every material-type bit (`MASK_SURF_TYPE`).
    public static let typeMask: SurfaceFlags = [
        .typeWood, .typeMetal, .typeRock, .typeDirt, .typeGrill, .typeOrganic, .typeSquishy,
    ]
}

/// What a volume of the world is made of (`CONTENTS_*`); a brush can have several.
///
/// ```swift
/// if brush.contents.contains(.water) { swim() }
/// ```
public struct ContentFlags: OptionSet, Hashable, Sendable {
    /// The bits as the map stores them.
    public let rawValue: UInt32

    /// Creates a set from stored bits; bits without a name are kept.
    ///
    /// - Parameter rawValue: The bits.
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// An eye is never valid in it (`CONTENTS_SOLID`).
    public static let solid = ContentFlags(rawValue: 1 << 0)
    /// Lava (`CONTENTS_LAVA`).
    public static let lava = ContentFlags(rawValue: 1 << 3)
    /// Slime (`CONTENTS_SLIME`).
    public static let slime = ContentFlags(rawValue: 1 << 4)
    /// Water (`CONTENTS_WATER`).
    public static let water = ContentFlags(rawValue: 1 << 5)
    /// Fog (`CONTENTS_FOG`).
    public static let fog = ContentFlags(rawValue: 1 << 6)
    /// An area portal (`CONTENTS_AREAPORTAL`).
    public static let areaPortal = ContentFlags(rawValue: 1 << 15)
    /// Blocks players (`CONTENTS_PLAYERCLIP`).
    public static let playerClip = ContentFlags(rawValue: 1 << 16)
    /// Blocks monsters (`CONTENTS_MONSTERCLIP`).
    public static let monsterClip = ContentFlags(rawValue: 1 << 17)
    /// Blocks cameras (`CONTENTS_CAMERACLIP`).
    public static let cameraClip = ContentFlags(rawValue: 1 << 18)
    /// Blocks projectiles and weapon attacks (`CONTENTS_WEAPONCLIP`).
    public static let weaponClip = ContentFlags(rawValue: 1 << 19)
    /// Players walk through it but can shoot it (`CONTENTS_SHOOTABLE_ONLY`).
    public static let shootableOnly = ContentFlags(rawValue: 1 << 20)
    /// Removed before an entity is compiled (`CONTENTS_ORIGIN`).
    public static let origin = ContentFlags(rawValue: 1 << 24)
    /// Only in the game, never on a brush (`CONTENTS_BODY`).
    public static let body = ContentFlags(rawValue: 1 << 25)
    /// A corpse (`CONTENTS_CORPSE`).
    public static let corpse = ContentFlags(rawValue: 1 << 26)
    /// Not used for the tree (`CONTENTS_DETAIL`).
    public static let detail = ContentFlags(rawValue: 1 << 27)
    /// Used for the tree (`CONTENTS_STRUCTURAL`).
    public static let structural = ContentFlags(rawValue: 1 << 28)
    /// Surface fragments inside it are kept (`CONTENTS_TRANSLUCENT`).
    public static let translucent = ContentFlags(rawValue: 1 << 29)
    /// Leaves no bodies or items (`CONTENTS_NODROP`).
    public static let noDrop = ContentFlags(rawValue: 1 << 31)
}
