// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ProcessWorldModel and ProcessSubModel, id's q3map/bsp.c

import RadiantBSP
import RadiantFoundation
import RadiantMap

extension GeometryCompile {
    /// The leaf q3map keeps at number 0 (`BeginBSPFile`).
    static let emptyLeaf = BSPLeaf(
        cluster: 0, area: 0, mins: .zero, maxs: .zero, firstLeafSurface: 0, leafSurfaceCount: 0, firstLeafBrush: 0,
        leafBrushCount: 0)

    /// Builds the world's tree, portals and surfaces and writes them (`ProcessWorldModel`).
    ///
    /// - Throws: ``MapCompileError`` when the world has no structural brushes, or when stopped.
    mutating func processWorld() throws(MapCompileError) {
        let model = beginModel(entity: 0)
        var surfaces = patchSurfaces(entity: 0)
        var builder = FaceTreeBuilder(planes: planes)
        builder.build(FaceTreeBuilder.faces(of: entities[0].brushes, shaders: shaders, visibleHulls: false))
        planes = builder.planes
        var tree = builder.tree
        try partition(&tree)
        try reach(0.4)
        let origins = entities.map(\.origin)
        if tree.floodEntities(origins: origins, planes: planes) {
            tree.fillOutside()
            clipSides(entity: 0, tree: tree)
            var rebuilt = FaceTreeBuilder(planes: planes)
            rebuilt.build(FaceTreeBuilder.faces(of: entities[0].brushes, shaders: shaders, visibleHulls: true))
            planes = rebuilt.planes
            tree = rebuilt.tree
            try partition(&tree)
            try reach(0.6)
        } else {
            let trail = tree.leakTrail(origins: origins)
            leak = trail.points
            leakEntity = trail.entity.map { entities[$0].sourceIndex }
            clipSides(entity: 0, tree: tree)
        }
        let counts = tree.numberClusters()
        if leak == nil { portalText = PortalFileWriter(tree: tree, counts: counts).text }
        var portalAreas = [SIMD2<Int>](repeating: SIMD2(-1, -1), count: entities[0].brushes.count)
        tree.floodAreas(portalAreas: &portalAreas, asID: options.fixesRitualBugs)
        tree.filter(entities[0].brushes, isDetail: true, planes: planes, isParallel: options.isParallel)
        surfaces += sideSurfaces(entity: 0)
        surfaces += try staticModelSurfaces()
        try reach(0.7)
        if !options.noFog { surfaces = fogSurfaces(surfaces, brushes: entities[0].brushes) }
        surfaces = finishSurfaces(surfaces, entity: 0)
        fillJunctionSlots(&surfaces)
        endModel(model, entity: 0, surfaces: surfaces, tree: &tree)
        try reach(0.9)
    }

    /// Makes the portals of the world's tree, and puts the structural brushes in its leaves.
    ///
    /// - Parameter tree: The tree.
    /// - Throws: ``MapCompileError`` when the world has no structural brushes, or when stopped.
    private func partition(_ tree: inout BSPTree) throws(MapCompileError) {
        try MapCompileError.check(monitor)
        do { try tree.makePortals(planes: planes, file: file) } catch { throw .broken(error, entity: 0) }
        tree.filter(entities[0].brushes, isDetail: false, planes: planes, isParallel: options.isParallel)
    }

    /// Builds and writes every inline model (`ProcessSubModel` for each entity after the world).
    ///
    /// The surfaces of the models are made in parallel; lightmaps and output follow in entity order. A model's
    /// one leaf lists its brushes last first, as Ritual's files do (`homes2evil.bsp` leaf 6381 lists 2733 to
    /// 2730, `swamp1.bsp` leaf 4152 1633 to 1631).
    mutating func processSubmodels() {
        let numbers = entities.indices.dropFirst().filter {
            !entities[$0].brushes.isEmpty || !entities[$0].patches.isEmpty
        }
        for entity in numbers { clipSides(entity: entity, tree: Self.singleLeafTree()) }
        let compile = self
        let prepared = ParallelStage.mapNow(Array(numbers), isParallel: options.isParallel) { entity in
            var surfaces = compile.patchSurfaces(entity: entity)
            surfaces += compile.sideSurfaces(entity: entity)
            return compile.finishSurfaces(surfaces, entity: entity)
        }
        for (entity, prepared) in zip(numbers, prepared) {
            var surfaces = prepared
            fillJunctionSlots(&surfaces)
            let model = beginModel(entity: entity)
            var tree = Self.singleLeafTree()
            tree.nodes[tree.head].brushes = Array(entities[entity].brushes.indices)
            endModel(model, entity: entity, surfaces: surfaces, tree: &tree)
        }
    }

    /// Gives each vertex that fixing t-junctions added the lightmap coordinates its slot of q3map's
    /// `FixSurfaceJunctions` array held from the faces before it, in the order q3map fixes them: the world's
    /// faces, then each inline model's.
    ///
    /// q3map copies only the position, normal and texture coordinates into the slot, so the rest is what the
    /// slot held before. A face that gets a lightmap has the coordinates replaced; Ritual's files keep them on
    /// faces that don't (`homes2evil.bsp` surfaces 7763 to 7765).
    ///
    /// - Parameter surfaces: An entity's surfaces.
    mutating func fillJunctionSlots(_ surfaces: inout [DrawSurface]) {
        for index in surfaces.indices where !surfaces[index].junctionSlots.isEmpty {
            let slots = surfaces[index].junctionSlots
            for (vertex, slot) in slots.enumerated() where slot < 0 {
                let place = -1 - slot
                surfaces[index].verts[vertex].lightmap =
                    place < junctionSlotValues.count ? junctionSlotValues[place] : .zero
            }
            for (vertex, slot) in slots.enumerated() where slot >= 0 {
                while junctionSlotValues.count <= slot { junctionSlotValues.append(.zero) }
                junctionSlotValues[slot] = surfaces[index].verts[vertex].lightmap
            }
        }
    }

    /// A tree that is one open leaf (the tree of `ProcessSubModel`).
    ///
    /// - Returns: The tree.
    static func singleLeafTree() -> BSPTree {
        var tree = BSPTree()
        tree.head = tree.add(TreeNode())
        tree.outside = tree.head
        return tree
    }

    /// Subdivides and fixes the t-junctions of an entity's surfaces (the steps between `ClipSidesIntoTree` and
    /// `AllocateLightmaps`).
    ///
    /// - Parameters:
    ///   - surfaces: The entity's surfaces.
    ///   - entity: The entity's number.
    /// - Returns: The surfaces.
    func finishSurfaces(_ surfaces: [DrawSurface], entity: Int) -> [DrawSurface] {
        var result = surfaces
        if !options.noSubdivide { result = subdivide(result, brushes: entities[entity].brushes) }
        if !options.noTJunctions {
            var fixer = TJunctionFixer()
            result = fixer.fix(result, shaders: shaders)
        }
        return result
    }
}
