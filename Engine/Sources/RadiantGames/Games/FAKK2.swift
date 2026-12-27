// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SURF_*` and `CONTENTS_*` in Ritual's `surfaceflags.h`, and the switches of `radianttool compile`
import RadiantFileSystem
import RadiantMap
import RadiantShaders

extension GameProfile {
    /// Heavy Metal: F.A.K.K.²'s profile.
    static let fakk2 = GameProfile(
        id: .fakk2,
        name: "Heavy Metal: F.A.K.K.²",
        shortName: "F.A.K.K.²",
        files: GameFileLayout(
            baseFolder: "fakk", archives: .zipsByNumber,
            signatureFiles: ["ai/gasyerass.st", "models/julie.tik"], mapCompanions: ["scr"]),
        // Ritual's compiler keeps the fraction of a rotation, where id's drops it.
        map: MapDialect(formats: [.standard], comments: .script, hasWholeShifts: true, hasFaceFlags: true),
        bsp: BSPFormat(signature: "FAKK", version: 12),
        textures: .shaders(.last),
        textureScale: 1,
        imageFormats: [.ftx, .tga, .jpg],
        sounds: SoundSource(endings: [".wav", ".mp3"], speaker: "sound_speaker", namesFolder: true),
        features: [.patches, .detailBrushes, .areaPortals, .faceParameters, .faceLighting, .faceSubdivision, .scripts],
        knowsShaderWords: true,
        models: [.tiki],
        surfaceFlags: fakk2SurfaceFlags,
        contentFlags: fakk2ContentFlags,
        entityFlags: skillFlags + [
            FlagDefinition(1 << 14, "detail", "Leaves it out when the player turns fine detail off.")
        ],
        entities: [.bundled("fakk2"), .tikiFiles],
        stages: [
            CompileStage(.geometry, fakk2Geometry),
            CompileStage(.visibility, fakk2Visibility, quick: ["-fastvis"]),
            CompileStage(.light, fakk2Light, quick: ["-noextra"]),
        ],
        addOns: [],
        launch: LaunchSettings(
            folderWords: ["+set", "fs_basepath"], addOnWords: ["+set", "fs_game"],
            fixedWords: ["+set", "sv_pure", "0"],
            mapWord: "+devmap",
            live: LiveChanges(
                variable: "sv_editorFile", lightPrefix: "light",
                // The game links or counts all but the first when a level starts.
                builtInClasses: [
                    "misc_model", "info_pathnode", "info_splinepath", "info_grav_pathnode", "normaldoor", "func_door",
                    "func_rotatingdoor", "script_door", "func_rope_base", "func_rope_piece", "trigger_secret",
                ],
                builtInKeys: ["make_static"]))
    )

    /// The options of the first stage.
    private static let fakk2Geometry: [CompileOption] = [
        .toggle("-nodetail", "Leave out detail", "Compiles the map without its detail brushes."),
        .toggle("-fulldetail", "Detail as structure", "Treats detail brushes as ordinary ones."),
        .toggle("-nowater", "Leave out liquids", "Compiles the map without water, slime and lava."),
        .toggle("-fixbugs", "Fix the original's bugs", "Corrects known mistakes of the original compiler."),
    ]

    /// The options of the visibility stage.
    private static let fakk2Visibility: [CompileOption] = [
        .toggle("-novis", "Skip", "Leaves everything visible, for a quick look at the map."),
        .toggle("-fastvis", "Fast", "Makes a quick estimate, which leaves too much visible."),
        .toggle("-oldvis", "Portals only", "Uses the older method, without passages between portals."),
        .toggle("-nofarplane", "Ignore the far plane", "Ignores the distance at which the map stops being drawn."),
        .number("-window", "Portals at once", 32, in: 1...1024, "How many portals are worked out at the same time."),
    ]

    /// The options of the light stage.
    private static let fakk2Light: [CompileOption] = [
        .toggle("-nolight", "Skip", "Leaves the map unlit, for a quick look at it."),
        .toggle("-noextra", "Fewer samples", "Takes one sample for each one the original compiler takes several of."),
    ]
}
