// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LightMain's writing of the BSP after LightWorld and GridAndVertexLighting, id's q3map/light.c

import RadiantBSP
import RadiantFoundation

extension MapCompiler {
    /// Lights the map and writes the result into the file.
    ///
    /// The light stage reads the map as the engine loads it, so the file is written out and read back first;
    /// that is also the check that the BSP stage made a loadable map.
    ///
    /// - Parameters:
    ///   - bsp: The file with geometry and visibility; gets lightmaps, vertex colours, the light grid and the
    ///     entity lights.
    ///   - options: The switches.
    ///   - file: The map's file name, for errors.
    /// - Returns: The number of patches the light stage left dark.
    /// - Throws: ``MalformedDataError`` when the file doesn't load.
    static func light(
        _ bsp: inout BSPFile, options: MapCompileOptions, file: String
    ) async throws(MalformedDataError) -> Int {
        let map = try BSPMap(bytes: bsp.bytes(), name: file)
        let result = await MapLighter.light(try LightInput(map: map), options: lightOptions(options))
        bsp.lightmaps = result.lightmaps
        for index in bsp.drawVerts.indices where index < result.vertexColors.count {
            bsp.drawVerts[index].color = result.vertexColors[index]
        }
        bsp.lightGrid = result.lightGrid
        bsp.entLights = result.entLights.map {
            BSPSphereLight(
                origin: $0.origin, color: $0.color, intensity: $0.intensity, leaf: $0.leaf,
                needsTrace: $0.needsTrace, isSpotLight: $0.isSpotLight, spotDirection: $0.spotDirection,
                spotRadiusByDistance: $0.spotRadiusByDistance)
        }
        bsp.entLightsVis = result.entLightsVis
        return result.mismatchedPatches
    }

    /// The light stage's switches for a compile's.
    ///
    /// - Parameter options: The compile's switches.
    /// - Returns: The light stage's.
    static func lightOptions(_ options: MapCompileOptions) -> LightOptions {
        var light = LightOptions()
        light.extraSampling = options.extraSampling
        light.fixAlphaShadowWithoutImage = options.fixesKnownBugs
        light.exactFormFactorPi = options.fixesKnownBugs
        light.keepSolidHitPoint = options.fixesKnownBugs
        light.limitsNearLights = options.fixesKnownBugs
        light.workerCount = options.concurrency
        return light
    }
}
