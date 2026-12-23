// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadBsp` and `BspMap` in the reference's `engine/formats/src/bsp.cpp` and `bsp.h`
public import RadiantFoundation

/// A map (`.bsp`, version 12) with every lump decoded and every cross-reference checked.
///
/// ``init(bytes:name:)`` reads a whole file exactly as the reference's `LoadBsp` does: it checks the header and
/// the place of every lump, then each lump's count against its limit before allocating from it, then every
/// index one lump holds into another. A bad map throws a ``MalformedDataError`` that names the map, the lump
/// and the byte offset of the record.
///
/// ```swift
/// let map = try BSPMap(bytes: bytes, name: "maps/m1l1.bsp")
/// let first = map.shaders[map.surfaces[0].shader].name
/// ```
public struct BSPMap: Equatable, Sendable {
    /// The most areas a leaf can name (`kBspMaxAreas`).
    public static let maxAreas = 0x100

    /// The size of one lightmap page: 128 by 128 RGB texels.
    public static let lightmapPageBytes = 128 * 128 * 3

    /// The map's path, as given to the reader.
    public let name: String
    /// The header's checksum.
    public let checksum: UInt32
    /// The materials.
    public let shaders: [BSPShader]
    /// The planes.
    public let planes: [BSPPlane]
    /// The lightmap pages, back to back, `lightmapCount` of ``lightmapPageBytes`` each.
    public let lightmaps: [UInt8]
    /// The surfaces.
    public let surfaces: [BSPSurface]
    /// The vertices.
    public let drawVerts: [BSPDrawVertex]
    /// The vertex indexes.
    public let drawIndexes: [Int]
    /// The brush numbers of the leafs.
    public let leafBrushes: [Int]
    /// The surface numbers of the leafs.
    public let leafSurfaces: [Int]
    /// The leafs.
    public let leafs: [BSPLeaf]
    /// The nodes.
    public let nodes: [BSPNode]
    /// The brush sides.
    public let brushSides: [BSPBrushSide]
    /// The brushes.
    public let brushes: [BSPBrush]
    /// The fog volumes.
    public let fogs: [BSPFog]
    /// The models; the first is the world.
    public let models: [BSPModel]
    /// The entity text, up to its first zero byte.
    public let entities: String
    /// The cluster visibility.
    public let visibility: BSPVisibility
    /// The light grid bytes.
    public let lightGrid: [UInt8]
    /// The sphere lights of entities.
    public let entLights: [BSPSphereLight]
    /// The visibility bytes of the sphere lights.
    public let entLightsVis: [UInt8]
    /// The light definitions.
    public let lightDefs: [BSPLightDef]

    /// The number of lightmap pages.
    public var lightmapCount: Int { lightmaps.count / Self.lightmapPageBytes }

    /// One more than the highest leaf area; areas count from 0 (`numAreas`).
    public var areaCount: Int { (leafs.map(\.area).max() ?? -1) + 1 }

    /// Reads a whole `.bsp` file, one lump after another.
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - name: The file's path, which errors carry.
    /// - Throws: ``MalformedDataError`` when the header, a lump's place or size, a count over its limit or an
    ///   index into another lump is wrong.
    public init(bytes: [UInt8], name: String) throws(MalformedDataError) {
        let table = BSPLumpTable(bytes: bytes, name: name, header: try BSPHeader(bytes: bytes, name: name))
        try self.init(table: table, lumps: BSPDecodedLumps(serially: table))
    }

    /// Reads a whole `.bsp` file, its lumps at once.
    ///
    /// Each lump decodes in a child task, checked against the counts the header gives; a lump that needs
    /// another's records decodes after it in the same task. The map, and the error of a bad one, are the same as
    /// ``init(bytes:name:)`` gives: the first fault in the reference's order.
    ///
    /// ```swift
    /// let map = try await BSPMap(decodingConcurrently: bytes, name: "maps/m1l1.bsp")
    /// ```
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - name: The file's path, which errors carry.
    /// - Throws: ``MalformedDataError`` when the header, a lump's place or size, a count over its limit or an
    ///   index into another lump is wrong.
    public init(decodingConcurrently bytes: [UInt8], name: String) async throws(MalformedDataError) {
        let table = BSPLumpTable(bytes: bytes, name: name, header: try BSPHeader(bytes: bytes, name: name))
        try self.init(table: table, lumps: await BSPDecodedLumps.concurrently(table))
    }

    /// Takes the decoded lumps in the reference's order, failing at the first that failed.
    ///
    /// - Parameters:
    ///   - table: The map's lumps.
    ///   - lumps: Every lump, decoded.
    /// - Throws: The first lump's error, in the reference's order.
    private init(table: BSPLumpTable, lumps: BSPDecodedLumps) throws(MalformedDataError) {
        name = table.name
        checksum = table.header.checksum
        lightmaps = try lumps.lightmaps.get()
        lightGrid = try lumps.lightGrid.get()
        entLightsVis = try lumps.entLightsVis.get()
        guard lightmaps.count % Self.lightmapPageBytes == 0 else {
            throw table.error(
                .lightmaps, at: table.header.lumps[BSPLump.lightmaps.rawValue].offset,
                "lightmaps lump is not a whole number of 128x128 pages")
        }
        entities = try lumps.entities.get()
        shaders = try lumps.shaders.get()
        planes = try lumps.planes.get()
        drawVerts = try lumps.drawVerts.get()
        drawIndexes = try lumps.drawIndexesAndSurfaces.0.get()
        brushSides = try lumps.brushSides.get()
        brushes = try lumps.brushesAndFogs.0.get()
        fogs = try lumps.brushesAndFogs.1.get()
        surfaces = try lumps.drawIndexesAndSurfaces.1.get()
        leafSurfaces = try lumps.leafSurfaces.get()
        leafBrushes = try lumps.leafBrushes.get()
        visibility = try lumps.visibilityAndLeafs.0.get()
        leafs = try lumps.visibilityAndLeafs.1.get()
        nodes = try lumps.nodes.get()
        models = try lumps.models.get()
        entLights = try lumps.entLights.get()
        lightDefs = try lumps.lightDefs.get()
    }
}
