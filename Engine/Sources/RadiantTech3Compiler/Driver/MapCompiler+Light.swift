// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LightMain's writing of the BSP after LightWorld and GridAndVertexLighting, id's q3map/light.c

import RadiantBSP
import RadiantFoundation
import RadiantMap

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
    ///   - monitor: What follows the work and stops it.
    /// - Returns: The number of patches the light stage left dark.
    /// - Throws: ``MapCompileError`` when the file doesn't load, or when stopped.
    static func light(
        _ bsp: inout BSPFile, options: MapCompileOptions, file: String, monitor: WorkMonitor
    ) async throws(MapCompileError) -> Int {
        let bytes = bsp.bytes()
        let input = try MapCompileError.reading { () throws(MalformedDataError) in
            try LightInput(map: try BSPMap(bytes: bytes, name: file))
        }
        let result = try await MapLighter.light(input, options: lightOptions(options), monitor: monitor)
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
