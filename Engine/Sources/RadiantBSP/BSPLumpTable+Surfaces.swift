// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadBsp` in the reference's `engine/formats/src/bsp.cpp` (surfaces, visibility, leafs, nodes, models)
import RadiantFoundation

/// What the surface decoder checks a surface against.
struct BSPSurfaceContext {
    /// The number of shaders.
    let shaderCount: Int
    /// The number of fogs.
    let fogCount: Int
    /// The number of lightmap pages.
    let lightmapCount: Int
    /// The vertex indexes of every surface.
    let indexes: [Int]
    /// The number of vertices.
    let vertexCount: Int
}

/// Decoders for the lumps that hold surfaces and the tree.
extension BSPLumpTable {
    /// Reads the surfaces.
    ///
    /// - Parameter context: The counts and indexes to check against.
    /// - Returns: The surfaces.
    /// - Throws: ``MalformedDataError`` when the lump is bad or a surface names something that isn't there.
    func surfaces(_ context: BSPSurfaceContext) throws(MalformedDataError) -> [BSPSurface] {
        try records(.surfaces) { (reader: inout BinaryReader) throws(MalformedDataError) in
            try Self.surface(&reader)
        } check: { surface, index in
            Self.problem(with: surface, index: index, context)
        }
    }

    /// Reads one surface record.
    ///
    /// - Parameter reader: The lump's reader.
    /// - Returns: The surface.
    /// - Throws: ``MalformedDataError`` when the surface has an unknown kind or too few bytes are left.
    private static func surface(_ reader: inout BinaryReader) throws(MalformedDataError) -> BSPSurface {
        let start = reader.offset
        let shader = try reader.readInt()
        let fog = try reader.readInt()
        let rawKind = try reader.read(Int32.self)
        guard let kind = BSPSurfaceKind(rawValue: rawKind) else {
            throw MalformedDataError(
                file: reader.file, section: reader.section, offset: start,
                reason: "surface has unknown type \(rawKind)")
        }
        return BSPSurface(
            shader: shader, fog: fog, kind: kind,
            firstVertex: try reader.readInt(), vertexCount: try reader.readInt(),
            firstIndex: try reader.readInt(), indexCount: try reader.readInt(),
            lightmap: try reader.readInt(), lightmapX: try reader.readInt(), lightmapY: try reader.readInt(),
            lightmapWidth: try reader.readInt(), lightmapHeight: try reader.readInt(),
            lightmapOrigin: try reader.readVector(), lightmapSVector: try reader.readVector(),
            lightmapTVector: try reader.readVector(), lightmapNormal: try reader.readVector(),
            patchWidth: try reader.readInt(), patchHeight: try reader.readInt(),
            subdivisions: try reader.readFloat())
    }

    /// Returns what is wrong with a surface's references, in the order `LoadBsp` checks them.
    ///
    /// - Parameters:
    ///   - surface: The surface.
    ///   - index: Its number.
    ///   - context: The counts and indexes to check against.
    /// - Returns: The reason, or `nil` if the surface is fine.
    private static func problem(with surface: BSPSurface, index: Int, _ context: BSPSurfaceContext) -> String? {
        let place = "surface \(index)"
        if !BSPCheck.index(surface.shader, context.shaderCount) { return "\(place) shader out of range" }
        if surface.fog != -1, !BSPCheck.index(surface.fog, context.fogCount) { return "\(place) fog out of range" }
        guard BSPCheck.range(surface.firstVertex, surface.vertexCount, context.vertexCount),
            BSPCheck.range(surface.firstIndex, surface.indexCount, context.indexes.count)
        else { return "\(place) vertices or indexes out of range" }
        if surface.lightmap < -1 || surface.lightmap >= context.lightmapCount {
            return "\(place) lightmap out of range"
        }
        if surface.kind == .patch,
            surface.patchWidth < 1 || surface.patchHeight < 1
                || surface.patchWidth * surface.patchHeight != surface.vertexCount
        {
            return "\(place) patch size does not match its vertex count"
        }
        let indexes = context.indexes[surface.firstIndex..<(surface.firstIndex + surface.indexCount)]
        if indexes.contains(where: { !BSPCheck.index($0, surface.vertexCount) }) {
            return "\(place) index points outside its vertices"
        }
        return nil
    }

    /// Reads the visibility lump: two numbers, then a row of bytes for each cluster.
    ///
    /// - Returns: The visibility, empty when the lump has no bytes.
    /// - Throws: ``MalformedDataError`` when the header doesn't match the lump's size.
    func visibility() throws(MalformedDataError) -> BSPVisibility {
        _ = try checkedCount(.visibility)
        var reader = try reader(.visibility)
        guard reader.remaining > 0 else { return .empty }
        let start = reader.offset
        let bad = error(.visibility, at: start, "visibility header does not match the lump size")
        guard reader.remaining >= 8 else { throw bad }
        let clusters = try reader.readInt()
        let rowBytes = try reader.readInt()
        guard clusters >= 0, rowBytes >= (clusters + 7) / 8, clusters * rowBytes == reader.remaining else {
            throw bad
        }
        return BSPVisibility(
            clusterCount: clusters, clusterBytes: rowBytes, bits: try reader.readBytes(reader.remaining))
    }

    /// Reads the leafs.
    ///
    /// - Parameters:
    ///   - clusterCount: The number of visibility clusters.
    ///   - leafSurfaceCount: The number of leaf surfaces.
    ///   - leafBrushCount: The number of leaf brushes.
    /// - Returns: The leafs.
    /// - Throws: ``MalformedDataError`` when the lump is bad or a leaf's cluster, area or lists are out of range.
    func leafs(
        clusterCount: Int, leafSurfaceCount: Int, leafBrushCount: Int
    ) throws(MalformedDataError) -> [BSPLeaf] {
        try records(.leafs) { (reader: inout BinaryReader) throws(MalformedDataError) in
            BSPLeaf(
                cluster: try reader.readInt(), area: try reader.readInt(),
                mins: try reader.readIntVector(), maxs: try reader.readIntVector(),
                firstLeafSurface: try reader.readInt(), leafSurfaceCount: try reader.readInt(),
                firstLeafBrush: try reader.readInt(), leafBrushCount: try reader.readInt())
        } check: { leaf, index in
            if leaf.cluster != -1, !BSPCheck.index(leaf.cluster, clusterCount) {
                return "leaf \(index) cluster out of range"
            }
            if leaf.area != -1, !BSPCheck.index(leaf.area, BSPMap.maxAreas) { return "leaf \(index) area out of range" }
            return BSPCheck.range(leaf.firstLeafSurface, leaf.leafSurfaceCount, leafSurfaceCount)
                && BSPCheck.range(leaf.firstLeafBrush, leaf.leafBrushCount, leafBrushCount)
                ? nil : "leaf \(index) surface or brush list out of range"
        }
    }

    /// Reads the nodes.
    ///
    /// - Parameters:
    ///   - planeCount: The number of planes.
    ///   - leafCount: The number of leafs.
    /// - Returns: The nodes.
    /// - Throws: ``MalformedDataError`` when the lump is bad or a node's plane or child is out of range.
    func nodes(planeCount: Int, leafCount: Int) throws(MalformedDataError) -> [BSPNode] {
        let nodeCount = recordCount(.nodes)
        return try records(.nodes) { (reader: inout BinaryReader) throws(MalformedDataError) in
            let plane = try reader.readInt()
            let children = SIMD2(try reader.read(Int32.self), try reader.read(Int32.self))
            return BSPNode(
                plane: plane, children: children, mins: try reader.readIntVector(),
                maxs: try reader.readIntVector())
        } check: { node, index in
            if !BSPCheck.index(node.plane, planeCount) { return "node \(index) plane out of range" }
            for child in [Int(node.children.x), Int(node.children.y)] {
                let inside = child >= 0 ? BSPCheck.index(child, nodeCount) : BSPCheck.index(-child - 1, leafCount)
                if !inside { return "node \(index) child out of range" }
            }
            return nil
        }
    }

    /// Reads the models; the first is the world.
    ///
    /// - Parameters:
    ///   - surfaceCount: The number of surfaces.
    ///   - brushCount: The number of brushes.
    /// - Returns: The models.
    /// - Throws: ``MalformedDataError`` when the lump is empty or a model's surfaces or brushes are out of range.
    func models(surfaceCount: Int, brushCount: Int) throws(MalformedDataError) -> [BSPModel] {
        let models = try records(.models) { (reader: inout BinaryReader) throws(MalformedDataError) in
            BSPModel(
                mins: try reader.readVector(), maxs: try reader.readVector(),
                firstSurface: try reader.readInt(), surfaceCount: try reader.readInt(),
                firstBrush: try reader.readInt(), brushCount: try reader.readInt())
        } check: { model, index in
            BSPCheck.range(model.firstSurface, model.surfaceCount, surfaceCount)
                && BSPCheck.range(model.firstBrush, model.brushCount, brushCount)
                ? nil : "model \(index) surfaces or brushes out of range"
        }
        guard !models.isEmpty else {
            throw error(.models, at: header.lumps[BSPLump.models.rawValue].offset, "no world model")
        }
        return models
    }

    /// Reads the sphere lights.
    ///
    /// - Parameter leafCount: The number of leafs.
    /// - Returns: The lights.
    /// - Throws: ``MalformedDataError`` when the lump is bad or a light's leaf is out of range.
    func sphereLights(leafCount: Int) throws(MalformedDataError) -> [BSPSphereLight] {
        try records(.entLights) { (reader: inout BinaryReader) throws(MalformedDataError) in
            BSPSphereLight(
                origin: try reader.readVector(), color: try reader.readVector(),
                intensity: try reader.readFloat(), leaf: try reader.readInt(),
                needsTrace: try reader.readFlag(), isSpotLight: try reader.readFlag(),
                spotDirection: try reader.readVector(), spotRadiusByDistance: try reader.readFloat())
        } check: { light, index in
            BSPCheck.index(light.leaf, leafCount) ? nil : "entity light \(index) leaf out of range"
        }
    }

    /// Reads the light definitions.
    ///
    /// - Returns: The definitions.
    /// - Throws: ``MalformedDataError`` when the lump is bad.
    func lightDefs() throws(MalformedDataError) -> [BSPLightDef] {
        try records(.lightDefs) { (reader: inout BinaryReader) throws(MalformedDataError) in
            BSPLightDef(
                intensity: try reader.readInt(), angle: try reader.readInt(),
                lightmapResolution: try reader.readInt(), twoSided: try reader.readFlag(),
                linear: try reader.readFlag(), color: try reader.readVector(), falloff: try reader.readFloat(),
                backsplashFraction: try reader.readFloat(), backsplashDistance: try reader.readFloat(),
                subdivide: try reader.readFloat(), autosprite: try reader.readFlag())
        }
    }
}
