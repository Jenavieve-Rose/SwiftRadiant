// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the switches of main in id's bsp/qbsp3/qbsp3.c, bsp/qvis3/qvis3.c and bsp/qrad3/qrad3.c, and
// `FS_InitFilesystem`, Quake II's qcommon/files.c
import RadiantFileSystem
import RadiantMap

extension GameProfile {
    /// Quake II's profile.
    static let quake2 = GameProfile(
        id: .quake2,
        name: "Quake II",
        shortName: "Quake II",
        files: GameFileLayout(
            baseFolder: "baseq2", archives: .tenPacks,
            signatureFiles: ["pics/colormap.pcx", "models/monsters/soldier/tris.md2"]),
        map: MapDialect(
            formats: [.standard], comments: .script, hasWholeShifts: true, hasWholeRotation: true, hasFaceFlags: true,
            hasWholePoints: true),
        bsp: BSPFormat(signature: "IBSP", version: 38),
        textures: .wal,
        textureScale: 1,
        imageFormats: [],
        sounds: SoundSource(endings: [".wav"], speaker: "target_speaker", namesFolder: false),
        features: [.detailBrushes, .areaPortals, .faceFlags, .faceLightValue],
        models: [.md2],
        surfaceFlags: quake2SurfaceFlags,
        contentFlags: quake2ContentFlags,
        entityFlags: skillFlags + [
            FlagDefinition(
                1 << 12, "not in coop", "Leaves it out of cooperative games. Only Mission Pack 2 follows this.")
        ],
        entities: [.bundled("quake2")],
        stages: [
            CompileStage(.geometry, quake2Geometry), CompileStage(.visibility, quake2Visibility),
            CompileStage(.light, quake2Light),
        ],
        addOns: [
            AddOn(folder: "xatrix", name: "Mission Pack 1: The Reckoning", entities: [.bundled("quake2-xatrix")]),
            AddOn(folder: "rogue", name: "Mission Pack 2: Ground Zero", entities: [.bundled("quake2-rogue")]),
        ],
        launch: LaunchSettings(
            folderWords: ["+set", "basedir"], addOnWords: ["+set", "game"], fixedWords: ["+set", "cheats", "1"],
            mapWord: "+map")
    )

    /// The options of `qbsp3`.
    private static let quake2Geometry: [CompileOption] = [
        .toggle("-nodetail", "Leave out detail", "Compiles the map without its detail brushes."),
        .toggle("-fulldetail", "Detail as structure", "Treats detail brushes as ordinary ones."),
        .toggle("-nowater", "Leave out liquids", "Compiles the map without water, slime and lava."),
        .toggle("-nofill", "Keep the outside", "Keeps the faces outside the map, for looking into a leak."),
        .toggle("-notjunc", "Leave T-junctions", "Skips the step that closes thin cracks between faces."),
        .toggle("-nocsg", "Keep overlaps", "Skips cutting brushes where they overlap."),
        .toggle("-nomerge", "Don't merge faces", "Skips joining faces that could be one."),
        .toggle("-nosubdiv", "Don't divide faces", "Skips cutting faces that are too large to light."),
        .toggle("-onlyents", "Entities only", "Replaces the entities in the last BSP and compiles nothing else."),
        .number(
            "-chop", "Largest face", 240, in: 16...240,
            "The largest size of a lit face, in units. The engine can't light a larger one."),
        .number("-micro", "Smallest brush", 1, in: 0...64, "Reports brush pieces with less volume than this."),
    ]

    /// The options of `qvis3`.
    private static let quake2Visibility: [CompileOption] = [
        .toggle("-fast", "Fast", "Makes a quick estimate, which leaves too much visible.")
    ]

    /// The options of `qrad3`.
    private static let quake2Light: [CompileOption] = [
        .toggle("-extra", "Extra samples", "Takes several samples for each one, so shadows have smoother edges."),
        .number("-bounce", "Bounces", 8, in: 0...100, "How many times light is passed on from surface to surface."),
        .number("-chop", "Patch size", 64, in: 8...256, "The size of the pieces that pass light on, in units."),
        .number("-scale", "Brightness scale", 1, in: 0.1...10, "Scales the brightness of the finished light."),
        .number("-direct", "Surface light scale", 1, in: 0...10, "Scales the light that surfaces give off."),
        .number("-entity", "Entity light scale", 1, in: 0...10, "Scales the light of light entities."),
        .number("-ambient", "Least light", 0, in: 0...1, "Light added everywhere, where 1 is half of full brightness."),
        .number("-maxlight", "Most light", 1.53125, in: 0...2, "The brightest light allowed, where 2 is full."),
        .toggle("-nopvs", "Ignore visibility", "Checks every pair of surfaces, even ones that can't see each other."),
    ]
}
