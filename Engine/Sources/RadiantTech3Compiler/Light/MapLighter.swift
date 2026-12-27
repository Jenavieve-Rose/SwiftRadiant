// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LightMain, LightWorld, GridAndVertexLighting and RunThreadsOnIndividual's use there, id's
// q3map/light.c
import Foundation
import RadiantBSP
public import RadiantFoundation
public import RadiantMap

/// What the light stage writes into a map.
public struct LightResult: Equatable, Sendable {
    /// The lightmap pages, 128 × 128 RGB texels each, row by row.
    public var lightmaps: [UInt8]

    /// The colour of every draw vertex; vertices of surfaces that aren't lit keep their old colour.
    public var vertexColors: [SIMD4<UInt8>]

    /// The light grid: eight bytes a point (ambient RGB, directed RGB, longitude, latitude), x fastest.
    public var lightGrid: [UInt8]

    /// The game's sphere lights (the entity light lump).
    public var entLights: [LightSphere]

    /// Each leaf's list of sphere lights (the entity light visibility lump).
    public var entLightsVis: [UInt8]

    /// The number of patches whose sample mesh didn't match their lightmap's size, left dark.
    public var mismatchedPatches: Int
}

/// The map compiler's light stage: lightmaps, vertex colours, light grid and the game's sphere lights.
///
/// Surfaces and grid points are lit in parallel, each worker with its own scratch space and the shared
/// state read-only; results are gathered by index, so the output doesn't depend on the number of workers.
///
/// ```swift
/// let result = try await MapLighter.light(try LightInput(map: map))
/// ```
public enum MapLighter {
    /// Lights a map.
    ///
    /// - Parameters:
    ///   - input: The map.
    ///   - options: The options.
    ///   - monitor: What follows the work and stops it.
    /// - Returns: The light.
    /// - Throws: ``MapCompileError/stopped``.
    public static func light(
        _ input: LightInput, options: LightOptions = LightOptions(), monitor: WorkMonitor = WorkMonitor()
    ) async throws(MapCompileError) -> LightResult {
        let stage = LightStage(input: input, options: options)
        let workers = options.workerCount > 0 ? options.workerCount : ProcessInfo.processInfo.activeProcessorCount
        let surfaces = try await parallelMap(
            count: input.surfaces.count, workers: workers, stage: stage,
            part: monitor.part(0...0.8, of: input.surfaces.count)
        ) { $0.lightSurface($1, scratch: &$2) }
        let grid: [[UInt8]]
        if options.lightGrid {
            grid = try await parallelMap(
                count: stage.grid.pointCount, workers: workers, stage: stage,
                part: monitor.part(0.8...1, of: stage.grid.pointCount)
            ) { $0.lightGridPoint($1, scratch: &$2) }
        } else {
            grid = []
        }
        var lightmaps = [UInt8](repeating: 0, count: input.lightmapCount * 128 * 128 * 3)
        var colors = input.drawVerts.map(\.color)
        for (index, result) in surfaces.enumerated() {
            let surface = input.surfaces[index]
            if let vertexColors = result.vertexColors {
                for (offset, color) in vertexColors.enumerated() { colors[surface.firstVertex + offset] = color }
            }
            if let texels = result.texels { place(texels, of: surface, in: &lightmaps) }
        }
        let spheres = stage.sphereLights()
        return LightResult(
            lightmaps: lightmaps, vertexColors: colors, lightGrid: grid.flatMap { $0 }, entLights: spheres,
            entLightsVis: stage.sphereLightVisibility(spheres),
            mismatchedPatches: surfaces.filter(\.meshMismatch).count)
    }

    /// Copies a surface's lightmap block into its page.
    ///
    /// - Parameters:
    ///   - texels: The block, row by row.
    ///   - surface: The surface, giving page and position.
    ///   - lightmaps: The pages, changed.
    private static func place(_ texels: [UInt8], of surface: BSPSurface, in lightmaps: inout [UInt8]) {
        for j in 0..<surface.lightmapHeight {
            for i in 0..<surface.lightmapWidth {
                let page = (surface.lightmap * 128 + surface.lightmapY + j) * 128 + surface.lightmapX + i
                let source = (j * surface.lightmapWidth + i) * 3
                guard page >= 0, page * 3 + 2 < lightmaps.count else { continue }
                lightmaps[page * 3] = texels[source]
                lightmaps[page * 3 + 1] = texels[source + 1]
                lightmaps[page * 3 + 2] = texels[source + 2]
            }
        }
    }

    /// Runs a job for every index on parallel workers and returns the results in index order.
    ///
    /// The indexes are split into contiguous chunks; each chunk runs as one task with its own scratch space.
    ///
    /// - Parameters:
    ///   - count: The number of indexes.
    ///   - workers: The number of processors to plan for.
    ///   - stage: The shared, read-only stage.
    ///   - part: Counts the finished jobs, and says when to stop.
    ///   - job: The job for one index.
    /// - Returns: The results, one per index.
    /// - Throws: ``MapCompileError/stopped``.
    static func parallelMap<Result: Sendable>(
        count: Int, workers: Int, stage: LightStage, part: WorkPart,
        job: @escaping @Sendable (LightStage, Int, inout LightTraceScratch) -> Result
    ) async throws(MapCompileError) -> [Result] {
        let monitor = part.monitor
        if count == 0 { return [] }
        let chunkCount = min(count, max(workers, 1) * 16)
        let chunkSize = (count + chunkCount - 1) / chunkCount
        let surfaceCount = stage.input.surfaces.count
        let chunks = await withTaskGroup(of: (Int, [Result]).self) { group in
            for chunk in 0..<chunkCount {
                let lower = chunk * chunkSize
                if lower >= count { continue }
                let range = lower..<min(count, lower + chunkSize)
                group.addTask {
                    var scratch = LightTraceScratch(surfaceCount: surfaceCount, monitor: monitor)
                    var results: [Result] = []
                    results.reserveCapacity(range.count)
                    for index in range where !monitor.isStopped {
                        results.append(job(stage, index, &scratch))
                        part.advance()
                    }
                    return (chunk, results)
                }
            }
            var gathered = [[Result]](repeating: [], count: chunkCount)
            for await (chunk, results) in group { gathered[chunk] = results }
            return gathered
        }
        try MapCompileError.check(monitor)
        return chunks.flatMap { $0 }
    }
}
