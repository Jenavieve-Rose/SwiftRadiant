// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: main, id's q3map/bsp.c (running -bsp, -vis and -light one after another), and the leak check of
// ProcessModels and LeakFile, id's q3map/bsp.c and q3map/leakfile.c

import RadiantBSP
public import RadiantFoundation
import RadiantMap

/// The map compiler: the BSP stage, then visibility, then light, assembled into one BSP file.
///
/// Where q3map is three programs run one after another on files, this runs the stages in memory: the BSP
/// stage's portal text goes straight to vis, and the light stage reads the map as the engine will load it. A
/// map that leaks stops before vis, as q3map's `-bsp` does. Each stage runs its independent work in parallel
/// and the file is the same for any number of cores.
///
/// ```swift
/// let document = try MapDocument(bytes: bytes, file: "swamp1.map")
/// let result = try await MapCompiler.compile(document: document, shaders: shaders)
/// try Data(result.bsp.bytes()).write(to: url)
/// ```
public enum MapCompiler {
    /// Compiles a map.
    ///
    /// - Parameters:
    ///   - document: The parsed map.
    ///   - shaders: The game's shaders.
    ///   - options: The switches.
    ///   - file: The map's file name, for errors.
    /// - Returns: The finished BSP file and what each stage took.
    /// - Throws: ``MalformedDataError`` when the map cannot be compiled, or when it leaks; the error names the
    ///   leak's trail.
    public static func compile(
        document: MapDocument, shaders: GeometryShaders, options: MapCompileOptions = MapCompileOptions(),
        file: String = "map"
    ) async throws(MalformedDataError) -> MapCompileResult {
        var timings: [StageTiming] = []
        let clock = ContinuousClock()

        var geometryOptions = options.geometry
        geometryOptions.isParallel = geometryOptions.isParallel && options.concurrency > 1
        if options.fixesKnownBugs { geometryOptions.fixesRitualBugs = true }
        let started = clock.now
        let geometry = try GeometryCompiler(
            document: document, shaders: shaders, options: geometryOptions, file: file
        ).compile()
        timings.append(StageTiming(stage: "geometry", duration: clock.now - started))
        if let leak = geometry.leak { throw leakError(leak, file: file) }

        var bsp = geometry.bsp
        let clusterCount = (bsp.leafs.map { Int($0.cluster) }.max() ?? -1) + 1
        let visStarted = clock.now
        bsp.visibility = try await visibility(
            of: geometry.portalText, clusterCount: clusterCount,
            farplane: farplane(of: document, options: options), options: options, file: file)
        timings.append(StageTiming(stage: "vis", duration: clock.now - visStarted))

        var mismatched = 0
        if options.lights {
            let lightStarted = clock.now
            mismatched = try await light(&bsp, options: options, file: file)
            timings.append(StageTiming(stage: "light", duration: clock.now - lightStarted))
        }
        let pages = (bsp.surfaces.map(\.lightmap).max() ?? -1) + 1
        return MapCompileResult(
            bsp: bsp, timings: timings, clusterCount: clusterCount, lightmapPages: pages,
            mismatchedPatches: mismatched)
    }

    /// Works out the visibility lump for the mode.
    ///
    /// - Parameters:
    ///   - portalText: The BSP stage's portal file.
    ///   - clusterCount: The number of clusters.
    ///   - farplane: The far plane, or `nil` for none.
    ///   - options: The switches.
    ///   - file: The map's file name, for errors.
    /// - Returns: The visibility.
    /// - Throws: ``MalformedDataError`` when vis meets a portal file it cannot use.
    private static func visibility(
        of portalText: String, clusterCount: Int, farplane: Float?, options: MapCompileOptions, file: String
    ) async throws(MalformedDataError) -> BSPVisibility {
        if options.vis == .none { return .allVisible(clusterCount: clusterCount) }
        let portals = try PortalFile(bytes: Array(portalText.utf8), file: "\(file).prt")
        let visOptions = visOptions(options, farplane: farplane)
        return BSPVisibility(try await VisibilityCompiler.compile(portals, options: visOptions, file: "\(file).prt"))
    }

    /// Returns the vis stage's options for a compile's switches.
    ///
    /// ``VisMethod/passages`` is newq3map's flow, with id's separator cache unless `-fixbugs` asks for the fix;
    /// ``VisMethod/portals`` is q3map.exe's, which never had the cache.
    ///
    /// - Parameters:
    ///   - options: The switches.
    ///   - farplane: The far plane, or `nil` for none.
    /// - Returns: The options.
    static func visOptions(_ options: MapCompileOptions, farplane: Float?) -> VisibilityCompiler.Options {
        var visOptions = VisibilityCompiler.Options(window: options.visWindow, concurrency: options.concurrency)
        visOptions.flow = options.vis == .fast ? .fast : options.visMethod == .passages ? .passagePortal : .portal
        visOptions.cachesSeparators = options.visMethod == .passages && !options.fixesKnownBugs
        visOptions.farplane = farplane
        return visOptions
    }

    /// Returns the far plane vis culls at.
    ///
    /// `-nofarplane` turns the far plane off; else `-farplane` gives it, whatever the worldspawn says; else a
    /// worldspawn `farplane_cull` of 0 turns it off; else the worldspawn's `farplane` gives it. A distance of 0
    /// or less is no far plane.
    ///
    /// `farplane_cull` follows the game's documentation ("whether or not the far plane should cull, default is
    /// yes"), as the owner chose. Ritual's `newq3map` reads it backwards: there 1 turns the culling off and 0
    /// leaves it on. No retail map has the key, so no retail lump depends on the difference.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - options: The switches.
    /// - Returns: The distance, or `nil`.
    static func farplane(of document: MapDocument, options: MapCompileOptions) -> Float? {
        if options.noFarplane { return nil }
        let world = document.entities.first
        let distance: Float
        if let forced = options.farplane {
            distance = forced
        } else if let world, world.value(forKey: "farplane_cull") == nil || world.lightFloat("farplane_cull") != 0 {
            distance = world.lightFloat("farplane")
        } else {
            distance = 0
        }
        return distance > 0 ? distance : nil
    }

    /// Makes the error for a map that leaks.
    ///
    /// The trail is what q3map's `LeakFile` writes to a `.lin` file.
    ///
    /// - Parameters:
    ///   - trail: The points from outside the map to the entity that leaked.
    ///   - file: The map's file name.
    /// - Returns: The error.
    private static func leakError(_ trail: [SIMD3<Float>], file: String) -> MalformedDataError {
        func text(_ point: SIMD3<Float>) -> String { "(\(point.x) \(point.y) \(point.z))" }
        var reason = "map leaks: the trail has \(trail.count) points"
        if let first = trail.first, let last = trail.last {
            reason += " from \(text(first)) outside to \(text(last)) at the entity"
            if trail.count > 2 {
                reason += ", through " + trail.dropFirst().dropLast().prefix(6).map(text).joined(separator: " ")
            }
        }
        return MalformedDataError(file: file, section: "leak", offset: 0, reason: reason)
    }
}
