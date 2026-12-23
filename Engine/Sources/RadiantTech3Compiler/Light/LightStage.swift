// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LightMain, SetEntityOrigins, LightWorld and GridAndVertexLighting, id's q3map/light.c
import RadiantBSP
import RadiantFoundation
import RadiantMap

/// The switches of the light stage, the options of `LightMain`.
public struct LightOptions: Equatable, Sendable {
    /// The lightmap sample size, in world units, of a surface whose light definition gives none
    /// (`-samplesize`).
    public var sampleSize = 16

    /// Whether each texel averages four samples a quarter texel from its centre (`-extra`).
    ///
    /// On by default, unlike id's tool, which only samples once without `-extra`. Ritual lit some maps with
    /// it and some without, and the BSP doesn't record which: homes2evil's lightmaps match retail exactly
    /// with it (mean difference 2.0 without), swamp1's exactly without (0.6 with). Turn it off to light like
    /// id's tool, or to rebuild swamp1 as shipped.
    public var extraSampling = true

    /// Whether curved patches cast shadows (`-patchshadows`).
    ///
    /// On by default, unlike id's: Ritual's maps were lit with patch shadows (swamp1's lightmaps match retail
    /// exactly with them, and differ by 0.9 on average without).
    public var patchShadows = true

    /// Whether to skip shadow tracing (`-notrace`).
    public var noTrace = false

    /// The light grid's spacing when the world doesn't set `gridsize`: Ritual's 192 × 192 × 320 (the
    /// renderer's `LIGHTING_GRIDSIZE`).
    public var gridSize = Vector3(192, 192, 320)

    /// Whether to light the grid.
    public var lightGrid = true

    /// The most workers to run at once; 0 means one per processor.
    public var workerCount = 0

    /// Whether a translucent-shadow surface without an image blocks light, as id's comment intends
    /// (`SetFacetFilter`).
    ///
    /// Off by default for parity: id's code clears a copy of the hit point instead of the trace's filter
    /// (`VectorClear( point )`), so such a surface lets all light through. Only `alphashadow` shaders reach
    /// this, and neither retail oracle has one.
    public var fixAlphaShadowWithoutImage = false

    /// Whether an area light's form factor divides by 2π (`PointToPolygonFormFactor`).
    ///
    /// Off by default for parity: id's code divides by `2 * 3.141592657`, a mistyped π that makes every
    /// area light about 2.4e-8 brighter than meant. Every surface light reaches it, and retail's lightmaps
    /// match exactly with id's constant.
    public var exactFormFactorPi = false

    /// Whether a point light closer than 16 units to a surface shines as from 16, as in id's `LightingAtSample`.
    ///
    /// Off by default for parity: Ritual's compiler keeps that floor only for spotlights, so a point light
    /// almost on a surface makes a hot spot. Retail has 124 such lightmap texels in `homes2evil.bsp` and 13 in
    /// `swamp1.bsp`.
    public var limitsNearLights = false

    /// Whether a trace that tests every surface keeps the point where it entered solid when no surface is
    /// hit first (`TraceLine`).
    ///
    /// Off by default for parity: id's code stops at the first solid leaf, then sets the hit point from the
    /// surfaces' hit fraction alone, so a sun trace that ends in solid without crossing a surface reports
    /// the far end of the segment as its hit. Shadow traces only read whether solid was crossed, so only
    /// the sun's sky test can change.
    public var keepSolidHitPoint = false

    /// Creates the default options.
    public init() {}
}

/// The light stage's prepared state: the map, its lights and tracer, shared read-only by every worker.
struct LightStage: Sendable {
    /// The map.
    let input: LightInput

    /// The options.
    let options: LightOptions

    /// The tracer, lights, ambient light and sun.
    let world: LightWorld

    /// The lights: entity lights in entity order, then surface lights in surface order.
    let createdLights: [LightSource]

    /// The offset of each surface's entity, for brush models with an `origin` key (`surfaceOrigin`).
    let surfaceOrigins: [Vector3]

    /// The light grid's layout.
    let grid: LightGridLayout

    /// Prepares a map for lighting (`LightMain` up to `LightWorld`).
    ///
    /// - Parameters:
    ///   - input: The map.
    ///   - options: The options.
    ///   - images: The alpha image of each translucent-shadow shader, by shader index, where known.
    init(input: LightInput, options: LightOptions, images: [Int: LightAlphaImage] = [:]) {
        self.input = input
        self.options = options
        let tests = LightSurfaceTest.tests(for: input, images: images)
        let tracer = LightTracer(
            tree: LightTraceTree(input: input), surfaceTests: tests,
            leafRanges: input.leafs.map { $0.firstLeafSurface..<($0.firstLeafSurface + $0.leafSurfaceCount) },
            leafSurfaces: input.leafSurfaces, patchShadows: options.patchShadows,
            fixAlphaShadowWithoutImage: options.fixAlphaShadowWithoutImage,
            keepSolidHitPoint: options.keepSolidHitPoint)
        let entityLights = LightSource.entityLights(input.entities)
        let surfaceLights = LightSource.surfaceLights(input, tests: tests)
        createdLights = entityLights + surfaceLights
        // Id's code puts each new light at the head of a list, and makes surface lights first.
        world = LightWorld(
            tracer: tracer, lights: (surfaceLights + entityLights).reversed(), ambient: Self.ambient(input.world),
            sun: LightSun(world: input.world, skyBounds: LightSun.skyBounds(input)),
            exactFormFactorPi: options.exactFormFactorPi, limitsNearLights: options.limitsNearLights)
        surfaceOrigins = Self.surfaceOrigins(input)
        var gridSize = options.gridSize
        if input.world.hasLightKey("gridsize") { gridSize = input.world.lightVector("gridsize") }
        grid = LightGridLayout(world: input.models.first, size: gridSize)
    }

    /// Returns the light every sample starts with.
    ///
    /// Ritual's maps give it as `ambientlight`, in lightmap units; id's `_color` times `ambient` is used when
    /// that is missing.
    ///
    /// - Parameter world: The world entity.
    /// - Returns: The ambient colour.
    static func ambient(_ world: MapEntity) -> Vector3 {
        if world.hasLightKey("ambientlight") { return world.lightVector("ambientlight") }
        return world.lightVector("_color") * world.lightFloat("ambient")
    }

    /// Returns each surface's entity origin, for brush models with an `origin` key (`SetEntityOrigins`).
    ///
    /// - Parameter input: The map.
    /// - Returns: One offset per surface; zero for most.
    static func surfaceOrigins(_ input: LightInput) -> [Vector3] {
        var origins = [Vector3](repeating: .zero, count: input.surfaces.count)
        for entity in input.entities {
            guard let model = entity.value(forKey: "model"), model.hasPrefix("*"), entity.hasLightKey("origin"),
                let number = Int(model.dropFirst()), input.models.indices.contains(number)
            else { continue }
            let range = input.models[number]
            let origin = entity.lightVector("origin")
            for surface in range.firstSurface..<(range.firstSurface + range.surfaceCount)
            where origins.indices.contains(surface) {
                origins[surface] = origin
            }
        }
        return origins
    }
}
