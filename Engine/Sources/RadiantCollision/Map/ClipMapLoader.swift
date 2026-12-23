// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_LoadMapFAKK and the CMod_Load* functions it calls (CMod_LoadShaders, CMod_LoadPlanes,
// CMod_LoadPatches, CMod_LoadLeafs, CMod_LoadBrushSides, CMod_LoadBrushes, CM_BoundBrush, CMod_LoadSubmodels,
// CMod_LoadVisibility), CM_ValidateMap and CM_InitBoxHull, the reference's engine/qcommon/cm_load.c
import RadiantBSP
import RadiantFoundation

/// Builds the parts of a ``ClipMap`` from a decoded map, with the checks the reference's loader adds.
///
/// Errors carry offset 0: the decoded map no longer knows where its records were, so the reason names the
/// record instead.
struct ClipMapLoader {
    /// The decoded map.
    let map: BSPMap

    /// The fewest control points a curved surface's collider divides an edge into (`MIN_MAP_SUBDIVISIONS`).
    static let minimumSubdivisions = 16

    /// The most control points a curved surface can have (`MAX_PATCH_VERTS`).
    static let maximumPatchPoints = 1024

    /// Makes an error about a lump.
    ///
    /// - Parameters:
    ///   - lump: The lump.
    ///   - reason: What is wrong.
    /// - Returns: The error.
    func error(_ lump: BSPLump, _ reason: String) -> MalformedDataError {
        MalformedDataError(file: map.name, section: lump.name, offset: 0, reason: reason)
    }

    /// Checks the counts the loaders refuse (`Map with no shaders`, `MAX_SUBMODELS exceeded` and the rest).
    ///
    /// - Throws: ``MalformedDataError`` for an empty lump the loader needs, or too many models.
    func checkCounts() throws(MalformedDataError) {
        if map.shaders.isEmpty { throw error(.shaders, "Map with no shaders") }
        if map.planes.isEmpty { throw error(.planes, "Map with no planes") }
        if map.leafs.isEmpty { throw error(.leafs, "Map with no leafs") }
        if map.nodes.isEmpty { throw error(.nodes, "Map has no nodes") }
        if map.models.isEmpty { throw error(.models, "Map with no models") }
        if map.models.count > ClipMap.maxModels { throw error(.models, "MAX_SUBMODELS exceeded") }
    }

    /// Returns the planes, then the box hull's twelve (`CMod_LoadPlanes`, `CM_InitBoxHull`).
    ///
    /// - Returns: The planes.
    func planes() -> [ClipPlane] {
        map.planes.map { ClipPlane(normal: $0.normal, distance: $0.distance) }
            + (0..<ClipBox.planeCount).map(ClipBox.templatePlane)
    }

    /// Returns the leafs (`CMod_LoadLeafs`).
    ///
    /// - Returns: The leafs.
    func leafs() -> [ClipLeaf] {
        map.leafs.map {
            ClipLeaf(
                cluster: $0.cluster, area: $0.area, firstLeafBrush: $0.firstLeafBrush,
                leafBrushCount: $0.leafBrushCount, firstLeafSurface: $0.firstLeafSurface,
                leafSurfaceCount: $0.leafSurfaceCount)
        }
    }

    /// Returns the brush sides, then the box hull's six (`CMod_LoadBrushSides`, `CM_InitBoxHull`).
    ///
    /// - Parameter shaders: The materials.
    /// - Returns: The sides. The box's sides use planes `2i + (i & 1)` of the box's twelve, with shader 0 and no
    ///   surface flags, as the reference's zeroed memory leaves them.
    func brushSides(shaders: [ClipShader]) -> [ClipBrushSide] {
        let boxFirstPlane = map.planes.count
        return map.brushSides.map {
            ClipBrushSide(plane: $0.plane, shader: $0.shader, surfaceFlags: shaders[$0.shader].surfaceFlags)
        }
            + (0..<ClipBox.sideCount).map { side in
                ClipBrushSide(plane: boxFirstPlane + side * 2 + (side & 1), shader: 0, surfaceFlags: [])
            }
    }

    /// Returns the brushes, then the box hull's (`CMod_LoadBrushes`, `CM_BoundBrush`, `CM_InitBoxHull`).
    ///
    /// - Parameters:
    ///   - shaders: The materials.
    ///   - sides: The brush sides.
    ///   - planes: The planes.
    /// - Returns: The brushes. The box's has zero bounds and ``FAKKAssets/ContentFlags/boundingBox`` contents
    ///   until a ``ClipBox`` stands in for it.
    /// - Throws: ``MalformedDataError`` when a brush has fewer than six sides.
    func brushes(
        shaders: [ClipShader], sides: [ClipBrushSide], planes: [ClipPlane]
    ) throws(MalformedDataError) -> [ClipBrush] {
        var brushes: [ClipBrush] = []
        brushes.reserveCapacity(map.brushes.count + 1)
        for brush in map.brushes {
            guard brush.sideCount >= 6 else {
                throw error(.brushes, "CMod_LoadBrushes: bad sides \(brush.firstSide)+\(brush.sideCount)")
            }
            // CM_BoundBrush: the first six sides are the axial ones, least x first.
            let distance = { (side: Int) in planes[sides[brush.firstSide + side].plane].distance }
            brushes.append(
                ClipBrush(
                    shader: brush.shader, contents: shaders[brush.shader].contentFlags,
                    mins: Vector3(-distance(0), -distance(2), -distance(4)),
                    maxs: Vector3(distance(1), distance(3), distance(5)),
                    firstSide: brush.firstSide, sideCount: brush.sideCount))
        }
        brushes.append(
            ClipBrush(
                shader: 0, contents: .boundingBox, mins: .zero, maxs: .zero, firstSide: map.brushSides.count,
                sideCount: ClipBox.sideCount))
        return brushes
    }

    /// The models and the lists their leafs point into.
    struct ModelLists {
        /// The world, then the submodels.
        var models: [ClipModel] = []
        /// The box's model.
        var boxModel = ClipModel(mins: .zero, maxs: .zero, leaf: .zero)
        /// The leaf brushes, then the box's, then the submodels'.
        var leafBrushes: [Int]
        /// The leaf surfaces, then the submodels'.
        var leafSurfaces: [Int]
    }

    /// Returns the models, each submodel with a leaf of its own brushes and surfaces (`CMod_LoadSubmodels`), and
    /// the box's model (`CM_InitBoxHull`).
    ///
    /// - Returns: The models and lists.
    func modelLists() -> ModelLists {
        var lists = ModelLists(leafBrushes: map.leafBrushes, leafSurfaces: map.leafSurfaces)
        lists.boxModel.leaf.firstLeafBrush = lists.leafBrushes.count
        lists.boxModel.leaf.leafBrushCount = 1
        lists.leafBrushes.append(map.brushes.count)
        for (index, model) in map.models.enumerated() {
            // spread the mins / maxs by a pixel
            var clip = ClipModel(mins: model.mins - 1, maxs: model.maxs + 1, leaf: .zero)
            if index > 0 {
                clip.leaf.leafBrushCount = model.brushCount
                clip.leaf.firstLeafBrush = model.brushCount > 0 ? lists.leafBrushes.count : -1
                lists.leafBrushes += (0..<model.brushCount).map { model.firstBrush + $0 }
                clip.leaf.leafSurfaceCount = model.surfaceCount
                clip.leaf.firstLeafSurface = model.surfaceCount > 0 ? lists.leafSurfaces.count : 0
                lists.leafSurfaces += (0..<model.surfaceCount).map { model.firstSurface + $0 }
            }
            lists.models.append(clip)
        }
        return lists
    }

    /// Returns the visibility (`CMod_LoadVisibility`).
    ///
    /// Without a visibility lump, the leafs decide the number of clusters, and the one row, all ones, is
    /// rounded up to a multiple of 32 bytes.
    ///
    /// - Parameter leafs: The leafs.
    /// - Returns: The clusters, the bytes in a row, whether the map is vised, and the rows.
    func visibility(leafs: [ClipLeaf]) -> (Int, Int, Bool, [UInt8]) {
        guard map.visibility == .empty else {
            let visibility = map.visibility
            return (visibility.clusterCount, visibility.clusterBytes, true, visibility.bits)
        }
        let clusters = max((leafs.map(\.cluster).max() ?? -1) + 1, 0)
        let rowBytes = (clusters + 31) & ~31
        return (clusters, rowBytes, false, [UInt8](repeating: 255, count: rowBytes))
    }

    /// Checks the leafs against the counts the loaders found (`CMod_LoadLeafs`, `CM_ValidateMap`).
    ///
    /// - Parameters:
    ///   - leafs: The leafs.
    ///   - clusterCount: The number of clusters.
    ///   - areaCount: The number of areas.
    /// - Throws: ``MalformedDataError`` when a leaf's cluster or area is out of range.
    func validate(leafs: [ClipLeaf], clusterCount: Int, areaCount: Int) throws(MalformedDataError) {
        for (index, leaf) in leafs.enumerated() {
            guard leaf.area >= -1, leaf.area < BSPMap.maxAreas, leaf.cluster >= -1, leaf.cluster < clusterCount
            else { throw error(.leafs, "CM_LoadMap: leaf \(index) cluster or area out of range") }
        }
        if areaCount > BSPMap.maxAreas { throw error(.leafs, "CM_LoadMap: too many areas") }
    }
}
