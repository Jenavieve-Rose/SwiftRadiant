// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the switches of main, VisMain and LightMain in id's q3map/bsp.c, vis.c and light.c, those of main in
// id's code/bspc/bspc.c, and `FS_Startup`, Quake III's qcommon/files.c
import RadiantFileSystem
import RadiantMap
import RadiantShaders

extension GameProfile {
    /// Quake III Arena's profile.
    static let quake3 = GameProfile(
        id: .quake3,
        name: "Quake III Arena",
        shortName: "Quake III",
        files: GameFileLayout(
            baseFolder: "baseq3", archives: .zipsByName,
            signatureFiles: ["scripts/base.shader", "models/players/sarge/head.md3"]),
        map: MapDialect(
            formats: [.standard, .brushPrimitives], comments: .script, hasWholeShifts: true, hasWholeRotation: true,
            hasFaceFlags: true),
        bsp: BSPFormat(signature: "IBSP", version: 46),
        textures: .shaders(.first),
        textureScale: 0.5,
        imageFormats: [.tga, .jpg],
        sounds: SoundSource(endings: [".wav"], speaker: "target_speaker", namesFolder: true),
        features: [.patches, .detailBrushes, .areaPortals],
        models: [.md3],
        surfaceFlags: quake3SurfaceFlags,
        contentFlags: quake3ContentFlags,
        // The game reads keys such as `notsingle` in their place.
        entityFlags: [],
        entities: [.bundled("quake3")],
        stages: [
            CompileStage(.geometry, quake3Geometry), CompileStage(.visibility, quake3Visibility),
            CompileStage(.light, quake3Light), CompileStage(.botAreas, quake3BotAreas),
        ],
        addOns: [AddOn(folder: "missionpack", name: "Quake III: Team Arena")],
        launch: LaunchSettings(
            folderWords: ["+set", "fs_basepath"], addOnWords: ["+set", "fs_game"],
            fixedWords: ["+set", "sv_pure", "0"],
            mapWord: "+devmap")
    )

    /// The first stage's options, which `q3map` takes.
    private static let quake3Geometry: [CompileOption] = [
        .toggle("-nodetail", "Leave out detail", "Compiles the map without its detail brushes."),
        .toggle("-fulldetail", "Detail as structure", "Treats detail brushes as ordinary ones."),
        .toggle("-nowater", "Leave out liquids", "Compiles the map without water, slime and lava."),
        .toggle("-nofog", "Leave out fog", "Compiles the map without fog."),
        .toggle("-nocurves", "Leave out patches", "Compiles the map without its curved surfaces."),
        .toggle("-nofill", "Keep the outside", "Keeps the faces outside the map, for looking into a leak."),
        .toggle("-notjunc", "Leave T-junctions", "Skips the step that closes thin cracks between faces."),
        .toggle("-nosubdivide", "Don't divide faces", "Ignores the shaders' own sizes for dividing faces."),
        .toggle("-onlyents", "Entities only", "Replaces the entities in the last BSP and compiles nothing else."),
        .number("-samplesize", "Light sample size", 16, in: 1...256, "The distance between light samples, in units."),
        .number("-micro", "Smallest brush", 1, in: 0...64, "Reports brush pieces with less volume than this."),
    ]

    /// The options of `q3map -vis`.
    private static let quake3Visibility: [CompileOption] = [
        .toggle("-fast", "Fast", "Makes a quick estimate, which leaves too much visible."),
        .toggle("-merge", "Merge leaves", "Joins neighbouring leaves first, which is faster and less exact."),
        .toggle("-nopassage", "Portals only", "Uses the older method, without passages between portals."),
    ]

    /// The options of `q3map -light`.
    private static let quake3Light: [CompileOption] = [
        .toggle("-extra", "Extra samples", "Takes several samples for each one, so shadows have smoother edges."),
        .toggle("-extrawide", "Wide samples", "Takes samples over a wider area, so shadows are softer still."),
        .toggle("-patchshadows", "Patches cast shadows", "Lets curved surfaces block light."),
        .toggle("-notrace", "No shadows", "Lights every surface as if nothing were in the way."),
        .toggle("-nosurf", "Ignore drawn surfaces", "Lets only brushes block light, not surfaces."),
        .toggle("-novertex", "No vertex light", "Skips the light stored at the corners of surfaces."),
        .toggle("-nogrid", "No character light", "Skips the grid that lights characters."),
        .number("-point", "Point light scale", 1, in: 0...10, "Scales the light of light entities."),
        .number("-area", "Surface light scale", 1, in: 0...10, "Scales the light that shaders give off."),
        .number("-samplesize", "Light sample size", 16, in: 1...256, "The distance between light samples, in units."),
    ]

    /// The options of `bspc -bsp2aas`.
    private static let quake3BotAreas: [CompileOption] = [
        .toggle("-optimize", "Optimise", "Leaves out what bots don't use, so the file is smaller."),
        .toggle("-grapplereach", "Grapple", "Works out where bots can go with the grappling hook."),
        .toggle("-noliquids", "Leave out liquids", "Ignores water, slime and lava."),
        .toggle("-nocsg", "Keep overlaps", "Skips cutting brushes where they overlap."),
        .toggle("-nobrushmerge", "Don't merge brushes", "Skips joining brushes that could be one."),
        .toggle("-forcesidesvisible", "All sides count", "Treats every side of every brush as visible."),
        .toggle("-breadthfirst", "Breadth first", "Builds the tree level by level."),
    ]
}
