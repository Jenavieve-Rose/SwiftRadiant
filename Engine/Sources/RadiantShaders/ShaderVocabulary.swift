// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the keyword tables at the top of the reference's `engine/formats/src/shader.cpp`
import RadiantFoundation

/// The keywords and values the retail renderer recognises in a shader script.
///
/// Every keyword and value the retail scripts use is among the strings of the retail executable, except the
/// few lines the shader report lists. Words are compared in lower case.
enum ShaderVocabulary {
    /// The keywords outside a stage.
    static let general: Set<String> = [
        "cull", "deformvertexes", "entitymergable", "fogonly", "fogparms", "force32bit", "light", "nomipmaps",
        "nopicmip", "polygonoffset", "portal", "portalsky", "skyparms", "sort", "spritegen", "spritescale",
        "subdivisions", "surfaceangle", "surfacecolor", "surfacedensity", "surfacelight", "surfaceparm",
        "tesssize",
    ]

    /// The keywords inside a stage.
    static let stage: Set<String> = [
        "alphafunc", "alphagen", "animmap", "blendfunc", "clampmap", "depthfunc", "depthmask", "depthwrite",
        "detail", "map", "nextbundle", "nodepthtest", "nomipmaps", "nopicmip", "rgbgen", "tcgen", "tcmod",
    ]

    /// The values a keyword takes as its first argument.
    static let values: [String: Set<String>] = [
        "cull": ["front", "back", "none", "disable", "twosided", "backside", "backsided"],
        "deformvertexes": [
            "wave", "normal", "bulge", "move", "projectionshadow", "autosprite", "autosprite2", "text0", "text1",
            "text2", "text3", "text4", "text5", "text6", "text7", "flap",
        ],
        "surfaceparm": [
            "water", "slime", "lava", "playerclip", "monsterclip", "weaponclip", "nodrop", "nonsolid", "origin",
            "trans", "detail", "structural", "areaportal", "fog", "sky", "lightfilter", "alphashadow", "hint",
            "slick", "noimpact", "nomarks", "ladder", "nodamage", "nosteps", "nodraw", "nolightmap", "pointlight",
            "metalsteps", "nodlight", "dust", "cameraclip", "castshadow", "ricochet", "dirt", "glass", "metal",
            "rock", "stone", "wood", "grill", "flesh", "paper", "grass", "mud", "puddle", "gravel", "sand",
            "fence", "nonsolidclip",
        ],
        "rgbgen": [
            "identity", "identitylighting", "lightingdiffuse", "wave", "colorwave", "const", "constant", "entity",
            "oneminusentity", "vertex", "exactvertex", "oneminusvertex", "global", "fromclient", "fromentity",
            "lightinggrid", "lightingspherical",
        ],
        "alphagen": [
            "identity", "constant", "const", "entity", "oneminusentity", "vertex", "oneminusvertex", "dot",
            "oneminusdot", "lightingspecular", "skyalpha", "oneminusskyalpha", "portal", "wave", "global",
            "fromclient", "fromentity",
        ],
        "tcgen": ["base", "texture", "lightmap", "environment", "vector"],
        "tcmod": ["scroll", "scale", "rotate", "turb", "stretch", "transform", "offset", "macro", "parallax"],
        "alphafunc": ["gt0", "lt128", "ge128"],
        "depthfunc": ["lequal", "equal"],
        "sort": ["portal", "sky", "opaque", "decal", "seethrough", "banner", "additive", "nearest", "underwater"],
        "spritegen": ["parallel", "parallel_oriented", "parallel_upright", "oriented"],
    ]

    /// The one-word `blendfunc` forms.
    static let blendShortcuts: Set<String> = ["add", "filter", "blend"]

    /// The factors of a two-word `blendfunc`.
    static let blendFactors: Set<String> = [
        "gl_one", "gl_zero", "gl_dst_color", "gl_one_minus_dst_color", "gl_src_alpha", "gl_one_minus_src_alpha",
        "gl_dst_alpha", "gl_one_minus_dst_alpha", "gl_src_color", "gl_one_minus_src_color",
        "gl_src_alpha_saturate",
    ]

    /// The functions of a wave.
    static let waveforms: Set<String> = ["sin", "square", "triangle", "sawtooth", "inversesawtooth", "noise"]

    /// The most stages a shader has (`kShaderMaxStages`).
    static let maximumStages = 8

    /// The most frames an `animmap` has (`kShaderMaxAnimFrames`); retail scripts use up to 47.
    static let maximumAnimationFrames = 64

    /// The most shaders a script defines (`kShaderMaxPerFile`).
    static let maximumShadersPerFile = 4096

    /// Returns the position of a keyword line's waveform word, when its form has one.
    ///
    /// - Parameters:
    ///   - keyword: The keyword, in lower case.
    ///   - words: The line's words, the keyword first.
    /// - Returns: The index of the waveform, or `nil`.
    static func waveformIndex(of keyword: String, in words: [String]) -> Int? {
        let form = words.count > 1 ? words[1].lowercasedASCII : ""
        switch keyword {
        case "rgbgen" where form == "wave" && words.count > 2, "alphagen" where form == "wave" && words.count > 2:
            return 2
        case "rgbgen" where form == "colorwave" && words.count > 5: return 5
        case "tcmod" where form == "stretch" && words.count > 2: return 2
        case "deformvertexes" where form == "wave" && words.count > 3: return 3
        case "deformvertexes" where form == "move" && words.count > 5: return 5
        default: return nil
        }
    }
}
