// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadBsp` in the reference's `engine/formats/src/bsp.cpp`, whose lumps are decoded one after another;
// here they can be decoded at once, and the checks still fail in the reference's order
import RadiantFoundation

/// The outcome of decoding one lump.
typealias BSPLumpResult<Value> = Result<Value, MalformedDataError>

/// Every lump of a map, each decoded on its own into a success or the error that stopped it.
///
/// A lump's checks need only the record counts of the lumps it indexes into, which the header gives, so most
/// lumps decode without waiting for any other. Three need another lump's records: the surfaces check their
/// indexes against the index lump, the fogs check their brushes' sides, and the leafs check their clusters
/// against the visibility; each of those decodes after the lump it needs, in the same task.
///
/// ``BSPMap`` then takes the results in the reference's order and throws the first failure, so a map with
/// several faults fails with the same error whether the lumps were decoded at once or one after another. A
/// count from the header equals the decoded lump's count whenever that lump succeeded, and a lump that failed
/// is met, and thrown, before any lump that used its count.
struct BSPDecodedLumps: Sendable {
    /// The lightmap pages.
    var lightmaps: BSPLumpResult<[UInt8]>
    /// The light grid.
    var lightGrid: BSPLumpResult<[UInt8]>
    /// The sphere lights' visibility bytes.
    var entLightsVis: BSPLumpResult<[UInt8]>
    /// The entity text.
    var entities: BSPLumpResult<String>
    /// The materials.
    var shaders: BSPLumpResult<[BSPShader]>
    /// The planes.
    var planes: BSPLumpResult<[BSPPlane]>
    /// The vertices.
    var drawVerts: BSPLumpResult<[BSPDrawVertex]>
    /// The vertex indexes, then the surfaces checked against them.
    var drawIndexesAndSurfaces: (BSPLumpResult<[Int]>, BSPLumpResult<[BSPSurface]>)
    /// The brush sides.
    var brushSides: BSPLumpResult<[BSPBrushSide]>
    /// The brushes, then the fogs checked against them.
    var brushesAndFogs: (BSPLumpResult<[BSPBrush]>, BSPLumpResult<[BSPFog]>)
    /// The leafs' surface numbers.
    var leafSurfaces: BSPLumpResult<[Int]>
    /// The leafs' brush numbers.
    var leafBrushes: BSPLumpResult<[Int]>
    /// The visibility, then the leafs checked against it.
    var visibilityAndLeafs: (BSPLumpResult<BSPVisibility>, BSPLumpResult<[BSPLeaf]>)
    /// The nodes.
    var nodes: BSPLumpResult<[BSPNode]>
    /// The models.
    var models: BSPLumpResult<[BSPModel]>
    /// The sphere lights.
    var entLights: BSPLumpResult<[BSPSphereLight]>
    /// The light definitions.
    var lightDefs: BSPLumpResult<[BSPLightDef]>
}

extension BSPDecodedLumps {
    /// Decodes every lump one after another, in the reference's order.
    ///
    /// - Parameter table: The map's lumps.
    init(serially table: BSPLumpTable) {
        lightmaps = table.result { table throws(MalformedDataError) in try table.byteRun(.lightmaps) }
        lightGrid = table.result { table throws(MalformedDataError) in try table.byteRun(.lightGrid) }
        entLightsVis = table.result { table throws(MalformedDataError) in try table.byteRun(.entLightsVis) }
        entities = table.result { table throws(MalformedDataError) in try table.entityText() }
        shaders = table.result { table throws(MalformedDataError) in try table.shaders() }
        planes = table.result { table throws(MalformedDataError) in try table.planes() }
        drawVerts = table.result { table throws(MalformedDataError) in try table.drawVertices() }
        drawIndexesAndSurfaces = table.drawIndexesAndSurfaces()
        brushSides = table.result { table throws(MalformedDataError) in try table.brushSidesByCount() }
        brushesAndFogs = table.brushesAndFogs()
        leafSurfaces = table.result { table throws(MalformedDataError) in try table.leafSurfacesByCount() }
        leafBrushes = table.result { table throws(MalformedDataError) in try table.leafBrushesByCount() }
        visibilityAndLeafs = table.visibilityAndLeafs()
        nodes = table.result { table throws(MalformedDataError) in try table.nodesByCount() }
        models = table.result { table throws(MalformedDataError) in try table.modelsByCount() }
        entLights = table.result { table throws(MalformedDataError) in try table.sphereLightsByCount() }
        lightDefs = table.result { table throws(MalformedDataError) in try table.lightDefs() }
    }

    /// Decodes every lump at once, each in a child task.
    ///
    /// - Parameter table: The map's lumps.
    /// - Returns: The same results as ``init(serially:)``.
    static func concurrently(_ table: BSPLumpTable) async -> Self {
        async let lightmaps = table.result { table throws(MalformedDataError) in try table.byteRun(.lightmaps) }
        async let lightGrid = table.result { table throws(MalformedDataError) in try table.byteRun(.lightGrid) }
        async let entLightsVis = table.result { table throws(MalformedDataError) in try table.byteRun(.entLightsVis) }
        async let entities = table.result { table throws(MalformedDataError) in try table.entityText() }
        async let shaders = table.result { table throws(MalformedDataError) in try table.shaders() }
        async let planes = table.result { table throws(MalformedDataError) in try table.planes() }
        async let drawVerts = table.result { table throws(MalformedDataError) in try table.drawVertices() }
        async let drawIndexesAndSurfaces = table.drawIndexesAndSurfaces()
        async let brushSides = table.result { table throws(MalformedDataError) in try table.brushSidesByCount() }
        async let brushesAndFogs = table.brushesAndFogs()
        async let leafSurfaces = table.result { table throws(MalformedDataError) in try table.leafSurfacesByCount() }
        async let leafBrushes = table.result { table throws(MalformedDataError) in try table.leafBrushesByCount() }
        async let visibilityAndLeafs = table.visibilityAndLeafs()
        async let nodes = table.result { table throws(MalformedDataError) in try table.nodesByCount() }
        async let models = table.result { table throws(MalformedDataError) in try table.modelsByCount() }
        async let entLights = table.result { table throws(MalformedDataError) in try table.sphereLightsByCount() }
        async let lightDefs = table.result { table throws(MalformedDataError) in try table.lightDefs() }
        return await Self(
            lightmaps: lightmaps, lightGrid: lightGrid, entLightsVis: entLightsVis, entities: entities,
            shaders: shaders, planes: planes, drawVerts: drawVerts, drawIndexesAndSurfaces: drawIndexesAndSurfaces,
            brushSides: brushSides, brushesAndFogs: brushesAndFogs, leafSurfaces: leafSurfaces,
            leafBrushes: leafBrushes, visibilityAndLeafs: visibilityAndLeafs, nodes: nodes, models: models,
            entLights: entLights, lightDefs: lightDefs)
    }
}
