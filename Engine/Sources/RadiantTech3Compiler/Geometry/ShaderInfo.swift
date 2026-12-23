// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: shaderInfo_t, AllocShaderInfo and infoParms, id's q3map/shaders.h and q3map/shaders.c

/// What the BSP stage knows of one shader (`shaderInfo_t`).
///
/// Built from the shader's script by ``GeometryShaders``; a face with Ritual's `+surfaceparm` or
/// `-surfaceparm` settings gets a variant of its shader with other flags, which the BSP's shader lump keeps
/// as a record of its own.
struct ShaderInfo: Equatable, Sendable {
    /// The shader's name, `textures/…`, without an extension.
    var name: String

    /// The surface flags (`SURF_*`).
    var surfaceFlags: UInt32 = 0

    /// The content flags (`CONTENTS_*`); `CONTENTS_SOLID` unless a parameter clears it.
    var contents: UInt32 = ShaderInfo.solid

    /// The light value the shader gives its surfaces (`q3map_surfacelight`, Ritual's `surfaceLight`).
    var value: Int32 = 0

    /// The texture image's width in texels, which texture coordinates divide by.
    var width = 64

    /// The texture image's height in texels.
    var height = 64

    /// The image's colour scaled so its largest channel is 1 (`ColorNormalize` of the average).
    var color = Vec3(1, 1, 1)

    /// Whether texture coordinates keep their world offset (`q3map_globaltexture`).
    var globalTexture = false

    /// Whether the surface turns to face the viewer (`deformVertexes autosprite*`).
    var autosprite = false

    /// Whether t-junctions on the surface are left alone (`q3map_notjunc`).
    var noTJunctions = false

    /// The size, in units, of the pieces the surface is cut into (`tesssize`); 0 for none.
    var subdivisions: Float = 0

    /// The patch subdivision Ritual's editor stored on the face (`subdivisions` after a patch); 0 for none.
    var faceSubdivisions: Float = 0

    /// The units per lightmap texel; 0 for the compile's default (`q3map_lightmapsamplesize`, `surfaceDensity`).
    var lightmapSampleSize = 0

    /// Whether the shader has a `light` keyword, which makes q3map emit a flare surface (`flareShader`).
    var hasFlare = false

    /// The light's angle in degrees (Ritual's `surfaceAngle`).
    var lightAngle: Float = 0

    /// The light's colour when the shader names one (Ritual's `surfaceColor`).
    var lightColor: Vec3?

    /// How far apart the light's sample points are (`q3map_lightsubdivide`); 0 for the default.
    var lightSubdivide: Float = 0

    /// The share of light bounced back off the surface (`q3map_backsplash`).
    var backsplashFraction: Float = 0.05

    /// How far in front of the surface the bounced light sits (`q3map_backsplash`).
    var backsplashDistance: Float = 24

    /// Whether both sides are drawn (`cull none`).
    var twoSided = false

    /// Whether an image was found for the shader, which gave ``width``, ``height`` and ``color``.
    var hasImage = false

    /// `CONTENTS_SOLID`.
    static let solid: UInt32 = 1

    /// Creates an info with q3map's defaults (`AllocShaderInfo`).
    ///
    /// - Parameter name: The shader's name.
    init(name: String) {
        self.name = name
    }
}

/// One `surfaceparm` name and what it sets (`infoParm_t`).
struct SurfaceParameter: Sendable {
    /// The name after `surfaceparm`.
    var name: String

    /// Whether it clears `CONTENTS_SOLID`.
    var clearsSolid: Bool

    /// The surface flags it adds.
    var surfaceFlags: UInt32

    /// The content flags it adds.
    var contents: UInt32
}

extension SurfaceParameter {
    /// Ritual's table of surface parameters: id's names with FAKK's flag values, plus Ritual's clips, shadows
    /// and surface types (`infoParms`; the types follow `SURF_TYPE_*` in Ritual's `surfaceflags.h`).
    static let table: [String: SurfaceParameter] = {
        let entries: [(String, Bool, UInt32, UInt32)] = [
            ("water", true, 0, 1 << 5), ("slime", true, 0, 1 << 4), ("lava", true, 0, 1 << 3),
            ("playerclip", true, 0, 1 << 16), ("monsterclip", true, 0, 1 << 17), ("cameraclip", true, 0, 1 << 18),
            ("weaponclip", true, 0, 1 << 19), ("nodrop", true, 0, 1 << 31), ("nonsolid", true, 1 << 14, 0),
            ("origin", true, 0, 1 << 24), ("trans", false, 0, 1 << 29), ("detail", false, 0, 1 << 27),
            ("structural", false, 0, 1 << 28), ("areaportal", true, 0, 1 << 15), ("fog", true, 0, 1 << 6),
            ("sky", false, 1 << 2, 0), ("alphashadow", false, 1 << 11, 0), ("hint", false, 1 << 24, 0),
            ("slick", false, 1 << 1, 0), ("noimpact", false, 1 << 4, 0), ("nomarks", false, 1 << 5, 0),
            ("ladder", false, 1 << 3, 0), ("nodamage", false, 1 << 0, 0), ("nosteps", false, 1 << 13, 0),
            ("nodraw", false, 1 << 7, 0), ("nolightmap", false, 1 << 10, 0), ("nodlight", false, 1 << 23, 0),
            ("castshadow", false, 1 << 6, 0), ("ricochet", false, 1 << 15, 0), ("wood", false, 1 << 16, 0),
            ("metal", false, 1 << 17, 0), ("rock", false, 1 << 18, 0), ("stone", false, 1 << 18, 0),
            ("dirt", false, 1 << 19, 0), ("grill", false, 1 << 20, 0), ("organic", false, 1 << 21, 0),
            ("grass", false, 1 << 21, 0), ("squishy", false, 1 << 22, 0), ("flesh", false, 1 << 22, 0),
            ("mud", false, 1 << 22, 0), ("solid", false, 0, 1 << 0),
        ]
        var table: [String: SurfaceParameter] = [:]
        for (name, clears, flags, contents) in entries {
            table[name] = SurfaceParameter(name: name, clearsSolid: clears, surfaceFlags: flags, contents: contents)
        }
        return table
    }()

    /// The surface type flag for each letter of Ritual's `scripts/surfacelist.txt`.
    static let typeLetters: [Character: UInt32] = [
        "w": 1 << 16, "m": 1 << 17, "r": 1 << 18, "d": 1 << 19, "g": 1 << 20, "o": 1 << 21, "s": 1 << 22,
    ]

    /// Applies a face's `+surfaceparm` (adding) or `-surfaceparm` (removing) to a shader's flags.
    ///
    /// Adding sets the flags and clears `CONTENTS_SOLID` when the parameter does, as the shader's own
    /// `surfaceparm` would; removing clears the parameter's flags. `-surfaceparm solid` clears
    /// `CONTENTS_SOLID`.
    ///
    /// - Parameters:
    ///   - name: The parameter's name, any case.
    ///   - isAdding: Whether the setting is `+surfaceparm`.
    ///   - surfaceFlags: The flags to change.
    ///   - contents: The contents to change.
    static func apply(_ name: String, isAdding: Bool, surfaceFlags: inout UInt32, contents: inout UInt32) {
        guard let parameter = table[name.lowercased()] else { return }
        if isAdding {
            if parameter.clearsSolid { contents &= ~ShaderInfo.solid }
            surfaceFlags |= parameter.surfaceFlags
            contents |= parameter.contents
        } else {
            surfaceFlags &= ~parameter.surfaceFlags
            contents &= ~parameter.contents
        }
    }
}
