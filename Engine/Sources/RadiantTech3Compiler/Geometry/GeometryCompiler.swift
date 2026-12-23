// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: main and ProcessModels, id's q3map/bsp.c

import RadiantBSP
public import RadiantFoundation
import RadiantMap

/// What the BSP stage made from a map.
public struct GeometryResult: Equatable, Sendable {
    /// The BSP file, without visibility, light, the light grid or the entity lights.
    public var bsp: BSPFile

    /// The portal file for vis, in id's `PRT1` text form; empty when the map leaks.
    public var portalText: String

    /// The leak's trail from outside the map to the entity that leaked, or nil when sealed.
    public var leak: [SIMD3<Float>]?
}

/// The BSP stage of the map compiler (`q3map -bsp`).
public struct GeometryCompiler: Sendable {
    /// The parsed map.
    public let document: MapDocument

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
        document: MapDocument, shaders: GeometryShaders, options: GeometryOptions = GeometryOptions(),
        file: String = "map"
    ) {
        self.document = document
        self.shaders = shaders
        self.options = options
        self.file = file
    }

    /// Compiles the map.
    ///
    /// - Returns: The BSP file, the portal text and any leak.
    /// - Throws: ``MalformedDataError`` when the map cannot be compiled.
    public func compile() throws(MalformedDataError) -> GeometryResult {
        var loader = MapLoader(file: file, shaders: shaders, options: options)
        try loader.load(document)
        var compile = GeometryCompile(loader: loader)
        try compile.run()
        return GeometryResult(bsp: compile.bsp, portalText: compile.portalText, leak: compile.leak)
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

    /// Takes over what the loader made.
    ///
    /// - Parameter loader: The loader after loading.
    init(loader: MapLoader) {
        file = loader.file
        options = loader.options
        planes = loader.planes
        shaders = loader.shaders
        entities = loader.entities
    }

    /// Runs every stage after loading (`main` after `LoadMapFile`).
    ///
    /// - Throws: ``MalformedDataError`` when the world cannot be built.
    mutating func run() throws(MalformedDataError) {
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
