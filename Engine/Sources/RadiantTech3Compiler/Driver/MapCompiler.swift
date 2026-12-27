// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: main, id's q3map/bsp.c (running -bsp, -vis and -light one after another), and the leak check of
// ProcessModels and LeakFile, id's q3map/bsp.c and q3map/leakfile.c

import RadiantBSP
public import RadiantFoundation
public import RadiantMap

/// The map compiler: the BSP stage, then visibility, then light, assembled into one BSP file.
///
/// Where q3map is three programs run one after another on files, this runs the stages in memory: the BSP
/// stage's portal text goes straight to vis, and the light stage reads the map as the engine will load it. A
/// map that leaks stops before vis, as q3map's `-bsp` does. Each stage runs its independent work in parallel
/// and the file is the same for any number of cores.
///
/// ```swift
/// let document = try MapSource(bytes: bytes, file: "swamp1.map")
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
    ///   - monitor: What follows the stages `geometry`, `vis` and `light`, and stops them. Cancelling the task
    ///     stops them too.
    /// - Returns: The finished BSP file and what each stage took.
    /// - Throws: ``MapCompileError`` when the map cannot be compiled, when it leaks, or when stopped.
    public static func compile(
        document: MapSource, shaders: GeometryShaders, options: MapCompileOptions = MapCompileOptions(),
        file: String = "map", monitor: WorkMonitor = WorkMonitor()
    ) async throws(MapCompileError) -> MapCompileResult {
        let result: Result<MapCompileResult, MapCompileError> = await withTaskCancellationHandler {
            do throws(MapCompileError) {
                return .success(
                    try await run(
                        document: document, shaders: shaders, options: options, file: file, monitor: monitor))
            } catch {
                return .failure(error)
            }
        } onCancel: {
            monitor.stop()
        }
        return try result.get()
    }

    /// Runs the stages.
    ///
    /// - Parameters:
    ///   - document: The parsed map.
    ///   - shaders: The game's shaders.
    ///   - options: The switches.
    ///   - file: The map's file name, for errors.
    ///   - monitor: What follows the stages and stops them.
    /// - Returns: The finished BSP file and what each stage took.
    /// - Throws: ``MapCompileError`` when the map cannot be compiled, when it leaks, or when stopped.
    private static func run(
        document: MapSource, shaders: GeometryShaders, options: MapCompileOptions, file: String,
        monitor: WorkMonitor
    ) async throws(MapCompileError) -> MapCompileResult {
        var timings: [StageTiming] = []
        let clock = ContinuousClock()

        var geometryOptions = options.geometry
        geometryOptions.isParallel = geometryOptions.isParallel && options.concurrency > 1
        if options.fixesKnownBugs { geometryOptions.fixesRitualBugs = true }
        let started = clock.now
        monitor.begin("geometry")
        let geometry = try GeometryCompiler(
            document: document, shaders: shaders, options: geometryOptions, file: file
        ).compile(monitor: monitor)
        monitor.end()
        timings.append(StageTiming(stage: "geometry", duration: clock.now - started))
        if let leak = geometry.leak { throw .leak(MapLeak(trail: leak.reversed(), entity: geometry.leakEntity)) }
        let portals = try MapCompileError.reading { () throws(MalformedDataError) in
            try PortalFile(bytes: Array(geometry.portalText.utf8), file: "\(file).prt")
        }

        var bsp = geometry.bsp
        let clusterCount = (bsp.leafs.map { Int($0.cluster) }.max() ?? -1) + 1
        let visStarted = clock.now
        monitor.begin("vis")
        try MapCompileError.check(monitor)
        bsp.visibility = try await visibility(
            of: portals, clusterCount: clusterCount,
            farplane: farplane(of: document, options: options), options: options, file: file,
            monitor: monitor)
        monitor.end()
        timings.append(StageTiming(stage: "vis", duration: clock.now - visStarted))

        var mismatched = 0
        if options.lights {
            let lightStarted = clock.now
            monitor.begin("light")
            try MapCompileError.check(monitor)
            mismatched = try await light(&bsp, options: options, file: file, monitor: monitor)
            monitor.end()
            timings.append(StageTiming(stage: "light", duration: clock.now - lightStarted))
        }
        var messages = geometry.messages
        if mismatched > 0 {
            messages.append(CompileMessage("\(mismatched) curves stay dark: their light doesn't fit their shape."))
        }
        let pages = (bsp.surfaces.map(\.lightmap).max() ?? -1) + 1
        return MapCompileResult(
            bsp: bsp, timings: timings, clusterCount: clusterCount, lightmapPages: pages,
            mismatchedPatches: mismatched, portals: portals.portals.map(\.points), messages: messages,
            entities: geometry.entities)
    }

    /// Works out the visibility lump for the mode.
    ///
    /// - Parameters:
    ///   - portals: The BSP stage's portals.
    ///   - clusterCount: The number of clusters.
    ///   - farplane: The far plane, or `nil` for none.
    ///   - options: The switches.
    ///   - file: The map's file name, for errors.
    ///   - monitor: What follows the work and stops it.
    /// - Returns: The visibility.
    /// - Throws: ``MapCompileError`` when vis meets a portal file it cannot use, or when stopped.
    private static func visibility(
        of portals: PortalFile, clusterCount: Int, farplane: Float?, options: MapCompileOptions, file: String,
        monitor: WorkMonitor
    ) async throws(MapCompileError) -> BSPVisibility {
        if options.vis == .none { return .allVisible(clusterCount: clusterCount) }
        let visOptions = visOptions(options, farplane: farplane)
        return BSPVisibility(
            try await VisibilityCompiler.compile(
                portals, options: visOptions, file: "\(file).prt", monitor: monitor))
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
    static func farplane(of document: MapSource, options: MapCompileOptions) -> Float? {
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
}
