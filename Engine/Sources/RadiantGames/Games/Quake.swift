// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the switches of main in id's qutils/qbsp/qbsp.c, qutils/vis/vis.c and qutils/light/light.c, and
// `COM_InitFilesystem`, WinQuake's common.c
import RadiantFileSystem
import RadiantMap

extension GameProfile {
    /// Quake's profile.
    static let quake = GameProfile(
        id: .quake,
        name: "Quake",
        shortName: "Quake",
        files: GameFileLayout(
            baseFolder: "id1", archives: .packsInSequence, signatureFiles: ["gfx/palette.lmp", "progs/player.mdl"]),
        // id's qbsp reads only the first; the maps sold in 2021 also use the second.
        map: MapDialect(
            formats: [.standard, .valve], comments: .slashes, hasWholeShifts: true, hasWholeRotation: true,
            snapsPlanes: false, hasWholePoints: true),
        bsp: BSPFormat(signature: "", version: 29),
        textures: .wad,
        textureScale: 1,
        imageFormats: [],
        sounds: SoundSource(endings: [".wav"], speaker: nil, namesFolder: true),
        features: [],
        models: [.mdl, .bsp],
        surfaceFlags: [],
        contentFlags: [],
        entityFlags: skillFlags,
        entities: [.bundled("quake")],
        stages: [
            CompileStage(.geometry, quakeGeometry), CompileStage(.visibility, quakeVisibility),
            CompileStage(.light, quakeLight),
        ],
        addOns: [
            AddOn(
                folder: "hipnotic", name: "Mission Pack 1: Scourge of Armagon", entities: [.bundled("quake-hipnotic")],
                launchFlag: "-hipnotic"),
            AddOn(
                folder: "rogue", name: "Mission Pack 2: Dissolution of Eternity", entities: [.bundled("quake-rogue")],
                launchFlag: "-rogue"),
        ],
        launch: LaunchSettings(
            folderWords: ["-basedir"], addOnWords: ["-game"], fixedWords: [], mapWord: "+map", joinsWords: false)
    )

    /// The bits that keep an entity out of a game, which Quake, Quake II and F.A.K.K.² share.
    static let skillFlags = [
        FlagDefinition(1 << 8, "not on easy", "Leaves it out when the skill is easy."),
        FlagDefinition(1 << 9, "not on normal", "Leaves it out when the skill is normal."),
        FlagDefinition(1 << 10, "not on hard", "Leaves it out when the skill is hard."),
        FlagDefinition(1 << 11, "not in deathmatch", "Leaves it out of deathmatch games."),
    ]

    /// The options of `qbsp`.
    private static let quakeGeometry: [CompileOption] = [
        .toggle("-nofill", "Keep the outside", "Keeps the faces outside the map, for looking into a leak."),
        .toggle("-notjunc", "Leave T-junctions", "Skips the step that closes thin cracks between faces."),
        .toggle("-noclip", "No clipping hulls", "Leaves out the hulls that players and monsters collide with."),
        .toggle("-onlyents", "Entities only", "Replaces the entities in the last BSP and compiles nothing else."),
        .number(
            "-subdivide", "Largest face", 240, in: 16...240,
            "The largest size of a lit face, in units. The engine can't light a larger one."),
    ]

    /// The options of `vis`.
    private static let quakeVisibility: [CompileOption] = [
        .toggle("-fast", "Fast", "Makes a quick estimate, which leaves too much visible."),
        .number("-level", "Accuracy", 2, in: 0...4, "How much work goes into each test of what can be seen."),
    ]

    /// The options of `light`.
    private static let quakeLight: [CompileOption] = [
        .toggle("-extra", "Extra samples", "Takes four samples for each one, so shadows have smoother edges."),
        .number("-dist", "Distance scale", 1, in: 0.1...10, "Makes light fade faster above 1 and slower below it."),
        .number("-range", "Brightness scale", 0.5, in: 0.1...2, "Scales the brightness of the finished light."),
    ]
}
