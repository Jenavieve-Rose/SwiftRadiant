// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the lump globals and `LoadBSPFile` of id's common/bspfile.c, with the lumps of the
// reference's `engine/formats/include/fakk/bsp.h`
public import RadiantBSP

/// The 20 lumps of a version 12 map, as the compiler builds them and ``bytes()`` writes them.
///
/// Where q3map keeps one global array and count for each lump, a `BSPFile` keeps one array. Every stage of the
/// compiler adds to the arrays it owns; ``bytes()`` then writes the file. The record types are those
/// `RadiantBSP.BSPMap` reads, so a file written here reads back as a `BSPMap` that holds the same lumps.
///
/// ```swift
/// var file = BSPFile()
/// file.entities = "{\n\"classname\" \"worldspawn\"\n}\n"
/// let bytes = file.bytes()  // "FAKK", 12, the checksum, the directory and the lumps
/// ```
public struct BSPFile: Equatable, Sendable {
    /// The materials.
    public var shaders: [BSPShader] = []
    /// The planes.
    public var planes: [BSPPlane] = []
    /// The lightmap pages, back to back, 128 by 128 RGB bytes each.
    public var lightmaps: [UInt8] = []
    /// The surfaces.
    public var surfaces: [BSPSurface] = []
    /// The vertices.
    public var drawVerts: [BSPDrawVertex] = []
    /// The vertex indexes.
    public var drawIndexes: [Int] = []
    /// The brush numbers of the leafs.
    public var leafBrushes: [Int] = []
    /// The surface numbers of the leafs.
    public var leafSurfaces: [Int] = []
    /// The leafs.
    public var leafs: [BSPLeaf] = []
    /// The nodes.
    public var nodes: [BSPNode] = []
    /// The brush sides.
    public var brushSides: [BSPBrushSide] = []
    /// The brushes.
    public var brushes: [BSPBrush] = []
    /// The fog volumes.
    public var fogs: [BSPFog] = []
    /// The models; the first is the world.
    public var models: [BSPModel] = []
    /// The entity text, which ``bytes()`` ends with a zero byte.
    public var entities = ""
    /// The cluster visibility.
    public var visibility = BSPVisibility.empty
    /// The light grid bytes.
    public var lightGrid: [UInt8] = []
    /// The sphere lights of entities.
    public var entLights: [BSPSphereLight] = []
    /// The visibility bytes of the sphere lights.
    public var entLightsVis: [UInt8] = []
    /// The light definitions.
    public var lightDefs: [BSPLightDef] = []

    /// Creates a file with every lump empty.
    public init() {}

    /// Creates a file from a map that was read.
    ///
    /// - Parameter map: The map, whose lumps are copied.
    public init(map: BSPMap) {
        shaders = map.shaders
        planes = map.planes
        lightmaps = map.lightmaps
        surfaces = map.surfaces
        drawVerts = map.drawVerts
        drawIndexes = map.drawIndexes
        leafBrushes = map.leafBrushes
        leafSurfaces = map.leafSurfaces
        leafs = map.leafs
        nodes = map.nodes
        brushSides = map.brushSides
        brushes = map.brushes
        fogs = map.fogs
        models = map.models
        entities = map.entities
        visibility = map.visibility
        lightGrid = map.lightGrid
        entLights = map.entLights
        entLightsVis = map.entLightsVis
        lightDefs = map.lightDefs
    }
}
