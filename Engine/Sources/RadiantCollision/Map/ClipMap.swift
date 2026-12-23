// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: clipMap_t (the reference's engine/qcommon/cm_local.h); CM_LoadMapFAKK, CM_LoadMap, CM_ValidateMap,
// CM_InitBoxHull, CM_ClipHandleToModel, CM_InlineModel, CM_ModelBounds, CM_NumClusters, CM_NumInlineModels,
// CM_EntityString, CM_LeafCluster and CM_LeafArea (engine/qcommon/cm_load.c)
public import RadiantBSP
public import RadiantFoundation

/// A version 12 map as things collide with it (`clipMap_t`).
///
/// It never changes once built, so any number of tasks can query it at the same time. Everything is in flat
/// arrays of values, joined by index, so a query walks nodes, leafs, brushes, sides and planes without
/// allocating. What changes while a game runs is kept elsewhere: ``AreaPortals`` for the doors between areas,
/// ``ClipBox`` for the temporary box, ``ClipVisitMarks`` for each query's marks.
///
/// The arrays keep the reference's indexes. After the map's own entries come the box hull's (`CM_InitBoxHull`):
/// twelve planes, six sides, one brush and one leaf brush, then each submodel's brush and surface lists
/// (`CMod_LoadSubmodels`).
///
/// ```swift
/// let clip = try ClipMap(map: try BSPMap(bytes: bytes, name: "maps/training.bsp"))
/// let leaf = clip.pointLeaf(eye)
/// let water = try clip.pointContents(eye).contains(.water)
/// ```
public struct ClipMap: Sendable {
    /// The most models a map can have, the box handle's slot included (`MAX_SUBMODELS`).
    public static let maxModels = 1024

    /// The map's path.
    public let name: String
    /// The header's checksum.
    public let checksum: UInt32
    /// The materials.
    public let shaders: [ClipShader]
    /// The planes, then the box hull's twelve, which start at ``boxFirstPlane``.
    public let planes: [ClipPlane]
    /// The tree, from its root at index 0.
    public let nodes: [ClipNode]
    /// The leafs of the tree.
    public let leafs: [ClipLeaf]
    /// The brush numbers of the leafs, then the box hull's, then each submodel's.
    public let leafBrushes: [Int]
    /// The surface numbers of the leafs, then each submodel's.
    public let leafSurfaces: [Int]
    /// The brush sides, then the box hull's six, which start at ``boxFirstSide``.
    public let brushSides: [ClipBrushSide]
    /// The brushes, then the box hull's at ``boxBrush``.
    public let brushes: [ClipBrush]
    /// The models: the world, then the submodels (`*1`, `*2`, …).
    public let models: [ClipModel]
    /// The temporary box's model: one leaf brush, the box hull's (`box_model`).
    public let boxModel: ClipModel
    /// The entity text.
    public let entityString: String
    /// The number of visibility clusters (`CM_NumClusters`).
    public let clusterCount: Int
    /// The bytes in each cluster's visibility row.
    public let clusterBytes: Int
    /// A Boolean value that indicates whether the map has visibility; without, every cluster sees all (`vised`).
    public let isVised: Bool
    /// The visibility rows, ``clusterCount`` of ``clusterBytes`` each; one row of all ones when not vised.
    public let visibility: [UInt8]
    /// The number of areas, one more than the highest leaf area.
    public let areaCount: Int
    /// For each of the map's surfaces, its index in ``patchSources``, or -1 when it is not a colliding patch
    /// (`cm.surfaces`, whose `NULL` entries are the -1s).
    public let surfacePatches: [Int]
    /// The colliding patches' inputs, in surface order.
    public let patchSources: [ClipPatchSource]
    /// The colliding patches' colliders (`cPatch_t.pc`, `CM_GeneratePatchCollide`), one for each of
    /// ``patchSources`` in the same order, so ``surfacePatches`` indexes both.
    public let patchCollides: [PatchCollide]
    /// The most planes any one of ``patchCollides`` has.
    ///
    /// It sizes the scratch of a ``TraceContext``.
    public let largestPatchPlaneCount: Int

    /// The index of the box hull's first plane in ``planes``.
    public var boxFirstPlane: Int { planes.count - ClipBox.planeCount }
    /// The index of the box hull's first side in ``brushSides``.
    public var boxFirstSide: Int { brushSides.count - ClipBox.sideCount }
    /// The index of the box hull's brush in ``brushes``.
    public var boxBrush: Int { brushes.count - 1 }
    /// The number of the map's surfaces.
    public var surfaceCount: Int { surfacePatches.count }

    /// Builds the clip map of a map (`CM_LoadMapFAKK`, then `CM_ValidateMap` and `CM_InitBoxHull`).
    ///
    /// The map's reader has already checked its lumps and indexes; this adds the checks the reference's loader
    /// makes on top.
    ///
    /// The curved surfaces' colliders depend only on their own control points, so by default they are made at
    /// once and gathered in surface order: the clip map is the same either way, and a failing patch is the
    /// first in surface order, as in the reference's serial loop.
    ///
    /// - Parameters:
    ///   - map: The decoded map.
    ///   - isParallel: Whether to make the curved surfaces' colliders at once (`com_parallel 1`) or one after
    ///     another.
    /// - Throws: ``MalformedDataError`` when the map lacks shaders, planes, leafs or nodes, has too many models,
    ///   a brush with fewer than six sides, or a curved surface the loader or `CM_GeneratePatchCollide` refuses
    ///   (an `ERR_DROP` in the reference, as every load error is).
    public init(map: BSPMap, isParallel: Bool = true) throws(MalformedDataError) {
        let loader = ClipMapLoader(map: map)
        try loader.checkCounts()
        name = map.name
        checksum = map.checksum
        shaders = map.shaders.map {
            ClipShader(
                name: $0.name, surfaceFlags: $0.surfaceFlags, contentFlags: $0.contentFlags,
                subdivisions: $0.subdivisions)
        }
        planes = loader.planes()
        (surfacePatches, patchSources) = try loader.patches(shaders: shaders)
        patchCollides = try loader.patchCollides(patchSources, isParallel: isParallel)
        largestPatchPlaneCount = patchCollides.map(\.planes.count).max() ?? 0
        leafs = loader.leafs()
        nodes = map.nodes.map { ClipNode(plane: $0.plane, front: Int($0.children.x), back: Int($0.children.y)) }
        brushSides = loader.brushSides(shaders: shaders)
        brushes = try loader.brushes(shaders: shaders, sides: brushSides, planes: planes)
        let lists = loader.modelLists()
        models = lists.models
        boxModel = lists.boxModel
        leafBrushes = lists.leafBrushes
        leafSurfaces = lists.leafSurfaces
        entityString = map.entities
        let visibility = loader.visibility(leafs: leafs)
        (clusterCount, clusterBytes, isVised, self.visibility) = visibility
        areaCount = (leafs.map(\.area).max() ?? -1) + 1
        try loader.validate(leafs: leafs, clusterCount: clusterCount, areaCount: areaCount)
    }

    /// The number of models, the world included (`CM_NumInlineModels`).
    public var modelCount: Int { models.count }

    /// Returns the handle of one of the map's models (`CM_InlineModel`).
    ///
    /// - Parameter index: The model's number: 0 for the world, `n` for `*n`.
    /// - Returns: The handle.
    /// - Throws: ``EngineError/drop(_:)`` when the map has no such model.
    public func inlineModel(_ index: Int) throws(EngineError) -> ClipModelHandle {
        guard index >= 0, index < models.count else { throw .drop("CM_InlineModel: bad number") }
        return ClipModelHandle(rawValue: index)
    }

    /// Returns the model a handle names (`CM_ClipHandleToModel`).
    ///
    /// - Parameter handle: The handle.
    /// - Returns: The model; for ``ClipModelHandle/box``, ``boxModel``.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    public func model(_ handle: ClipModelHandle) throws(EngineError) -> ClipModel {
        let number = handle.rawValue
        guard number >= 0 else { throw .drop("CM_ClipHandleToModel: bad handle \(number)") }
        if number < models.count { return models[number] }
        if handle == .box { return boxModel }
        if number < Self.maxModels {
            throw .drop("CM_ClipHandleToModel: bad handle \(models.count) < \(number) < \(Self.maxModels)")
        }
        throw .drop("CM_ClipHandleToModel: bad handle \(number + Self.maxModels)")
    }

    /// Returns a model's bounds (`CM_ModelBounds`).
    ///
    /// The box's model has zero bounds: the reference never sets them.
    ///
    /// - Parameter handle: The model.
    /// - Returns: Its corners.
    /// - Throws: ``EngineError/drop(_:)`` when the handle names no model.
    public func modelBounds(_ handle: ClipModelHandle) throws(EngineError) -> (mins: Vector3, maxs: Vector3) {
        let model = try model(handle)
        return (model.mins, model.maxs)
    }

    /// Returns a leaf's visibility cluster (`CM_LeafCluster`).
    ///
    /// - Parameter leaf: The leaf.
    /// - Returns: The cluster, or -1 for none.
    /// - Throws: ``EngineError/drop(_:)`` when there is no such leaf.
    public func leafCluster(_ leaf: Int) throws(EngineError) -> Int {
        guard leafs.indices.contains(leaf) else { throw .drop("CM_LeafCluster: bad number") }
        return leafs[leaf].cluster
    }

    /// Returns a leaf's area (`CM_LeafArea`).
    ///
    /// - Parameter leaf: The leaf.
    /// - Returns: The area, or -1 for none.
    /// - Throws: ``EngineError/drop(_:)`` when there is no such leaf.
    public func leafArea(_ leaf: Int) throws(EngineError) -> Int {
        guard leafs.indices.contains(leaf) else { throw .drop("CM_LeafArea: bad number") }
        return leafs[leaf].area
    }

    /// A Boolean value that indicates whether a brush is the box hull's, whose planes come from a ``ClipBox``.
    ///
    /// - Parameter brush: The brush's index.
    /// - Returns: `true` for ``boxBrush``.
    public func isBoxBrush(_ brush: Int) -> Bool { brush == boxBrush }
}
