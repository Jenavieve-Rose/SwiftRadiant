// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: main and ProcessModels, id's q3map/bsp.c

import RadiantBSP
public import RadiantFoundation
public import RadiantMap

/// What the BSP stage made from a map.
public struct GeometryResult: Equatable, Sendable {
    /// The BSP file, without visibility, light, the light grid or the entity lights.
    public var bsp: BSPFile

    /// The portal file for vis, in id's `PRT1` text form; empty when the map leaks.
    public var portalText: String

    /// The leak's trail from outside the map to the entity that leaked, or nil when sealed.
    public var leak: [SIMD3<Float>]?

    /// The entity that leaked, by its place in the map's file, or nil when sealed.
    public var leakEntity: Int?

    /// What there is to say about the map.
    public var messages: [CompileMessage] = []

    /// The entities as they are written into the BSP file, in its order.
    public var entities: [CompiledEntity] = []
}

/// The BSP stage of the map compiler (`q3map -bsp`).
public struct GeometryCompiler: Sendable {
    /// The parsed map.
    public let document: MapSource

    /// The game's shaders.
    public let shaders: GeometryShaders

    /// The switches.
    public let options: GeometryOptions

    /// The map's file name, for errors.
    public let file: String

    /// Creates a compiler for one map.
    ///
    /// - Parameters:
    ///   - document: The parsed map.
    ///   - shaders: The game's shaders.
    ///   - options: The switches.
    ///   - file: The map's file name, for errors.
    public init(
        document: MapSource, shaders: GeometryShaders, options: GeometryOptions = GeometryOptions(),
        file: String = "map"
    ) {
        self.document = document
        self.shaders = shaders
        self.options = options
        self.file = file
    }

    /// Compiles the map.
    ///
    /// - Parameter monitor: What follows the work and stops it.
    /// - Returns: The BSP file, the portal text and any leak.
    /// - Throws: ``MapCompileError`` when the map cannot be compiled, or when stopped.
    public func compile(monitor: WorkMonitor = WorkMonitor()) throws(MapCompileError) -> GeometryResult {
        try MapCompileError.check(monitor)
        var loader = MapLoader(file: file, shaders: shaders, options: options)
        do { try loader.load(document) } catch { throw .broken(error, entity: nil) }
        var compile = GeometryCompile(loader: loader, monitor: monitor)
        try compile.reach(0.1)
        try compile.run()
        return GeometryResult(
            bsp: compile.bsp, portalText: compile.portalText, leak: compile.leak, leakEntity: compile.leakEntity,
            messages: compile.messages,
            entities: compile.entities.lazy.filter { !$0.pairs.isEmpty }.map { entity in
                CompiledEntity(
                    source: entity.sourceIndex,
                    pairs: entity.pairs.map {
                        MapKeyValue(
                            key: MapLoader.strippingTrailing($0.key), value: MapLoader.strippingTrailing($0.value))
                    })
            })
    }
}

/// The state of one compile, from loading to the written lumps.
struct GeometryCompile {
    /// The map's file name, for errors.
    let file: String

    /// The switches.
    let options: GeometryOptions

    /// The planes.
    var planes: PlaneSet

    /// The shaders used.
    var shaders: ShaderTable

    /// The kept entities.
    var entities: [GeometryEntity]

    /// The output being filled.
    var bsp = BSPFile()

    /// The output shader numbers by name, surface flags and contents.
    var shaderRecords: [String: Int] = [:]

    /// The lightmap allocator.
    var lightmaps = LightmapAllocator()

    /// The lightmap coordinates each slot of q3map's `FixSurfaceJunctions` stack array last held.
    var junctionSlotValues: [SIMD2<Float>] = []

    /// The portal text.
    var portalText = ""

    /// The leak trail, if any.
    var leak: [Vec3]?

    /// The entity that leaked, by its place in the map's file.
    var leakEntity: Int?

    /// What there is to say about the map.
    var messages: [CompileMessage]

    /// What follows the work and stops it.
    let monitor: WorkMonitor

    /// Takes over what the loader made.
    ///
    /// - Parameters:
    ///   - loader: The loader after loading.
    ///   - monitor: What follows the work and stops it.
    init(loader: MapLoader, monitor: WorkMonitor) {
        self.monitor = monitor
        messages = loader.messages
        file = loader.file
        options = loader.options
        planes = loader.planes
        shaders = loader.shaders
        entities = loader.entities
    }

    /// Runs every stage after loading (`main` after `LoadMapFile`).
    ///
    /// - Throws: ``MapCompileError`` when the world cannot be built, or when stopped.
    mutating func run() throws(MapCompileError) {
        setModelNumbers()
        setLightStyles()
        for entity in entities.indices {
            for brush in entities[entity].brushes.indices { entities[entity].brushes[brush].original = brush }
        }
        bsp.leafs.append(Self.emptyLeaf)
        try processWorld()
        processSubmodels()
        bsp.planes = planes.planes.map { BSPPlane(normal: $0.normal, distance: $0.distance) }
        bsp.entities = unparsedEntities()
        let pages = (bsp.surfaces.map(\.lightmap).max() ?? -1) + 1
        bsp.lightmaps = [UInt8](repeating: 0, count: pages * LightmapAllocator.pageBytes)
    }

    /// Says how much of the stage is done, and throws when it should stop.
    ///
    /// - Parameter share: The share that is done, about as `swamp1` spends its time.
    /// - Throws: ``MapCompileError/stopped``.
    func reach(_ share: Double) throws(MapCompileError) {
        monitor.part(share...share, of: 1).advance()
        try MapCompileError.check(monitor)
    }

    /// Names each entity with brushes or patches as an inline model (`SetModelNumbers`).
    private mutating func setModelNumbers() {
        var models = 1
        for index in entities.indices.dropFirst()
        where !entities[index].brushes.isEmpty || !entities[index].patches.isEmpty {
            entities[index].setValue("*\(models)", forKey: "model")
            models += 1
        }
    }

    /// Gives each switched light a style from 32 up by its target name (`SetLightStyles`).
    private mutating func setLightStyles() {
        var targets: [String] = []
        for index in entities.indices.dropFirst() {
            guard entities[index].value(forKey: "classname").lowercased().hasPrefix("light") else { continue }
            let target = entities[index].value(forKey: "targetname")
            guard !target.isEmpty else { continue }
            let style = targets.firstIndex(of: target) ?? targets.count
            if style == targets.count { targets.append(target) }
            entities[index].setValue("\(32 + style)", forKey: "style")
        }
    }

    /// The entity text (`UnparseEntities`).
    ///
    /// - Returns: Each entity's pairs in list order between braces.
    private func unparsedEntities() -> String {
        var text = ""
        for entity in entities where !entity.pairs.isEmpty {
            text += "{\n"
            for pair in entity.pairs {
                text += "\"\(MapLoader.strippingTrailing(pair.key))\" \"\(MapLoader.strippingTrailing(pair.value))\"\n"
            }
            text += "}\n"
        }
        return text
    }
}
