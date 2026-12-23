// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LoadBSPFile's use in LightMain and ParseEntities, id's q3map/light.c
public import RadiantBSP
public import RadiantFoundation
import RadiantMap

/// What the light stage reads from a compiled map: its geometry, lightmap layout, entities and the light
/// settings of each surface.
///
/// The BSP stage fills these in; ``init(map:)`` takes them from a compiled map, to light it again.
public struct LightInput: Sendable {
    /// The map's name, which errors carry.
    public var name: String

    /// The shaders surfaces and brush sides refer to, with their surface and content flags.
    public var shaders: [BSPShader]

    /// The planes.
    public var planes: [BSPPlane]

    /// The drawn surfaces, with their lightmap pages, positions and vectors.
    public var surfaces: [BSPSurface]

    /// The draw vertices.
    public var drawVerts: [BSPDrawVertex]

    /// The draw indexes, relative to each surface's first vertex.
    public var drawIndexes: [Int]

    /// The surfaces each leaf holds.
    public var leafSurfaces: [Int]

    /// The leaves.
    public var leafs: [BSPLeaf]

    /// The nodes.
    public var nodes: [BSPNode]

    /// The brush sides.
    public var brushSides: [BSPBrushSide]

    /// The brushes.
    public var brushes: [BSPBrush]

    /// The models; model 0 is the world.
    public var models: [BSPModel]

    /// The entities, the first being the world.
    public var entities: [MapEntity]

    /// The cluster visibility.
    public var visibility: BSPVisibility

    /// The light settings of each surface: its light value, colour and lightmap sample size.
    public var lightDefs: [BSPLightDef]

    /// The number of lightmap pages the surfaces use.
    public var lightmapCount: Int

    /// Takes what the light stage needs from a compiled map.
    ///
    /// - Parameter map: The map.
    /// - Throws: ``MalformedDataError`` when the map's entity text doesn't parse.
    public init(map: BSPMap) throws(MalformedDataError) {
        name = map.name
        shaders = map.shaders
        planes = map.planes
        surfaces = map.surfaces
        drawVerts = map.drawVerts
        drawIndexes = map.drawIndexes
        leafSurfaces = map.leafSurfaces
        leafs = map.leafs
        nodes = map.nodes
        brushSides = map.brushSides
        brushes = map.brushes
        models = map.models
        entities = try MapDocument(bytes: Array(map.entities.utf8), file: map.name).entities
        visibility = map.visibility
        lightDefs = map.lightDefs
        lightmapCount = map.lightmapCount
    }

    /// The world's entity, or an empty one when there are none.
    var world: MapEntity { entities.first ?? MapEntity() }
}
