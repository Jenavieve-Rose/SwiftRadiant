// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadBsp` in the reference's `engine/formats/src/bsp.cpp`
import RadiantFoundation

/// The lump decoders as ``BSPDecodedLumps`` calls them: each checks against the counts the header gives, so no
/// lump waits for another unless it needs that lump's records.
extension BSPLumpTable {
    /// Returns a decoder's outcome as a value.
    ///
    /// - Parameter decode: Decodes a lump of this table.
    /// - Returns: The lump, or the error that stopped it.
    func result<Value>(
        _ decode: (BSPLumpTable) throws(MalformedDataError) -> Value
    ) -> BSPLumpResult<Value> {
        do { return .success(try decode(self)) } catch { return .failure(error) }
    }

    /// Reads the entity lump as text up to its first zero byte.
    ///
    /// - Returns: The text.
    /// - Throws: ``MalformedDataError`` when the lump is over its limit.
    func entityText() throws(MalformedDataError) -> String {
        String(gameBytes: try byteRun(.entities).prefix { $0 != 0 })
    }

    /// Reads the vertex indexes, then the surfaces, which are checked against them.
    ///
    /// - Returns: The indexes, then the surfaces; the surfaces carry the indexes' error when the indexes fail.
    func drawIndexesAndSurfaces() -> (BSPLumpResult<[Int]>, BSPLumpResult<[BSPSurface]>) {
        let indexes = result { table throws(MalformedDataError) in
            try table.indexList(.drawIndexes, below: nil, what: "index")
        }
        let surfaces = indexes.flatMap { indexes in
            result { table throws(MalformedDataError) in
                try table.surfaces(
                    BSPSurfaceContext(
                        shaderCount: table.recordCount(.shaders), fogCount: table.recordCount(.fogs),
                        lightmapCount: table.recordCount(.lightmaps) / BSPMap.lightmapPageBytes, indexes: indexes,
                        vertexCount: table.recordCount(.drawVerts)))
            }
        }
        return (indexes, surfaces)
    }

    /// Reads the brush sides, checked against the counts of planes and shaders.
    ///
    /// - Returns: The sides.
    /// - Throws: ``MalformedDataError`` when the lump or a side is bad.
    func brushSidesByCount() throws(MalformedDataError) -> [BSPBrushSide] {
        try brushSides(planeCount: recordCount(.planes), shaderCount: recordCount(.shaders))
    }

    /// Reads the brushes, then the fogs, which are checked against them.
    ///
    /// - Returns: The brushes, then the fogs; the fogs carry the brushes' error when the brushes fail.
    func brushesAndFogs() -> (BSPLumpResult<[BSPBrush]>, BSPLumpResult<[BSPFog]>) {
        let brushes = result { table throws(MalformedDataError) in
            try table.brushes(sideCount: table.recordCount(.brushSides), shaderCount: table.recordCount(.shaders))
        }
        let fogs = brushes.flatMap { brushes in
            result { table throws(MalformedDataError) in try table.fogs(brushes: brushes) }
        }
        return (brushes, fogs)
    }

    /// Reads the leafs' surface numbers, checked against the count of surfaces.
    ///
    /// - Returns: The numbers.
    /// - Throws: ``MalformedDataError`` when the lump or a number is bad.
    func leafSurfacesByCount() throws(MalformedDataError) -> [Int] {
        try indexList(.leafSurfaces, below: recordCount(.surfaces), what: "leaf surface")
    }

    /// Reads the leafs' brush numbers, checked against the count of brushes.
    ///
    /// - Returns: The numbers.
    /// - Throws: ``MalformedDataError`` when the lump or a number is bad.
    func leafBrushesByCount() throws(MalformedDataError) -> [Int] {
        try indexList(.leafBrushes, below: recordCount(.brushes), what: "leaf brush")
    }

    /// Reads the visibility, then the leafs, which are checked against its clusters.
    ///
    /// - Returns: The visibility, then the leafs; the leafs carry the visibility's error when it fails.
    func visibilityAndLeafs() -> (BSPLumpResult<BSPVisibility>, BSPLumpResult<[BSPLeaf]>) {
        let visibility = result { table throws(MalformedDataError) in try table.visibility() }
        let leafs = visibility.flatMap { visibility in
            result { table throws(MalformedDataError) in
                try table.leafs(
                    clusterCount: visibility.clusterCount, leafSurfaceCount: table.recordCount(.leafSurfaces),
                    leafBrushCount: table.recordCount(.leafBrushes))
            }
        }
        return (visibility, leafs)
    }

    /// Reads the nodes, checked against the counts of planes and leafs.
    ///
    /// - Returns: The nodes.
    /// - Throws: ``MalformedDataError`` when the lump or a node is bad.
    func nodesByCount() throws(MalformedDataError) -> [BSPNode] {
        try nodes(planeCount: recordCount(.planes), leafCount: recordCount(.leafs))
    }

    /// Reads the models, checked against the counts of surfaces and brushes.
    ///
    /// - Returns: The models.
    /// - Throws: ``MalformedDataError`` when the lump or a model is bad.
    func modelsByCount() throws(MalformedDataError) -> [BSPModel] {
        try models(surfaceCount: recordCount(.surfaces), brushCount: recordCount(.brushes))
    }

    /// Reads the sphere lights, checked against the count of leafs.
    ///
    /// - Returns: The lights.
    /// - Throws: ``MalformedDataError`` when the lump or a light is bad.
    func sphereLightsByCount() throws(MalformedDataError) -> [BSPSphereLight] {
        try sphereLights(leafCount: recordCount(.leafs))
    }
}
