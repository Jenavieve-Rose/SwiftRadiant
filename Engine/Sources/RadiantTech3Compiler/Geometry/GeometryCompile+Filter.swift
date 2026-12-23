// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: FilterMapDrawSurfIntoTree, FilterSideIntoTree_r, FilterFaceIntoTree, FilterPatchSurfIntoTree and
// FilterDrawsurfsIntoTree, id's q3map/surface.c

import RadiantFoundation

extension GeometryCompile {
    /// Finds the leaves each surface is in, in parallel, then writes the surfaces and their leaf references in
    /// order (`FilterDrawsurfsIntoTree`).
    ///
    /// - Parameters:
    ///   - surfaces: The entity's surfaces after lightmap allocation.
    ///   - tree: The entity's tree.
    mutating func emitSurfaces(_ surfaces: [DrawSurface], tree: inout BSPTree) {
        let kept = surfaces.filter { !$0.verts.isEmpty }
        let compile = self
        let frozen = tree
        let leaves = ParallelStage.mapNow(kept, isParallel: options.isParallel) { surface in
            compile.leaves(of: surface, tree: frozen)
        }
        for (surface, found) in zip(kept, leaves) {
            for leaf in found { tree.nodes[leaf].surfaceReferences.append(bsp.surfaces.count) }
            emit(surface)
        }
    }

    /// The open leaves a surface touches, in q3map's order.
    ///
    /// Ritual's compiler drops a patch into the tree by its subdivided mesh's points only, the "old point
    /// filtering" id's later q3map keeps beside cutting the mesh's triangles down the tree: with the triangles,
    /// two pipes of `homes2evil.bsp` (surfaces at -2857, -3648 and -3904) land in leaves 2194 and 2207, which
    /// Ritual's do not list; with points alone every leaf's patches match.
    ///
    /// - Parameters:
    ///   - surface: The surface.
    ///   - tree: The tree.
    /// - Returns: The leaves.
    private func leaves(of surface: DrawSurface, tree: BSPTree) -> [Int] {
        var found: [Int] = []
        switch surface.kind {
        case .face(let reference):
            filter(
                Winding(points: surface.verts.map(\.xyz)), plane: reference.plane, node: tree.head, tree: tree,
                into: &found)
        case .patch(let width, let height):
            let mesh = Mesh(width: width, height: height, verts: surface.verts).subdivided(maxError: 8, minLength: 32)
            for vertex in mesh.verts { filter(vertex.xyz, node: tree.head, tree: tree, into: &found) }
        case .flare:
            filter(surface.lightmapOrigin, node: tree.head, tree: tree, into: &found)
        case .model:
            return modelLeaves(surface.verts.map(\.xyz), tree: tree)
        }
        return found
    }

    /// Cuts a face down the tree, its own plane sending it one way (`FilterSideIntoTree_r`).
    ///
    /// - Parameters:
    ///   - winding: The face or piece.
    ///   - plane: The face's plane.
    ///   - node: The node's number.
    ///   - tree: The tree.
    ///   - found: The leaves so far.
    private func filter(_ winding: Winding, plane: Int, node: Int, tree: BSPTree, into found: inout [Int]) {
        let current = tree.nodes[node]
        guard current.plane != GeometryConstants.leafPlane else {
            if !current.isOpaque { found.append(node) }
            return
        }
        if plane == current.plane {
            return filter(winding, plane: plane, node: current.children[0], tree: tree, into: &found)
        }
        if plane == current.plane ^ 1 {
            return filter(winding, plane: plane, node: current.children[1], tree: tree, into: &found)
        }
        let split = planes[current.plane]
        let parts = winding.clip(normal: split.normal, distance: split.distance, epsilon: GeometryConstants.onEpsilon)
        if let front = parts.front { filter(front, plane: plane, node: current.children[0], tree: tree, into: &found) }
        if let back = parts.back { filter(back, plane: plane, node: current.children[1], tree: tree, into: &found) }
    }

    /// Drops a point down the tree, both ways near a plane, adding each open leaf once
    /// (`FilterMapDrawSurfIntoTree`).
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - node: The node's number.
    ///   - tree: The tree.
    ///   - found: The leaves so far.
    private func filter(_ point: Vec3, node: Int, tree: BSPTree, into found: inout [Int]) {
        let current = tree.nodes[node]
        guard current.plane != GeometryConstants.leafPlane else {
            if !current.isOpaque && !found.contains(node) { found.append(node) }
            return
        }
        let split = planes[current.plane]
        let distance = GeometryMath.dot(point, split.normal) - split.distance
        if distance >= -GeometryConstants.onEpsilon {
            filter(point, node: current.children[0], tree: tree, into: &found)
        }
        if distance <= GeometryConstants.onEpsilon {
            filter(point, node: current.children[1], tree: tree, into: &found)
        }
    }

    /// The open leaves a baked model touches: those of its vertices, each once.
    ///
    /// id's `FilterMiscModelSurfIntoTree` also cuts triangles down the tree, taking one at every index rather
    /// than every third. Ritual's compiler drops a model by its vertices alone, as it does a patch: with id's
    /// triangles `swamp1.bsp` gets 217 leaf surfaces more than Ritual's 8338 and `homes2evil.bsp` 13 more than
    /// its 16816, and with true triangles 151 and 10; with points alone every leaf's list is Ritual's.
    ///
    /// - Parameters:
    ///   - points: The model's vertices.
    ///   - tree: The tree.
    /// - Returns: The leaves.
    private func modelLeaves(_ points: [Vec3], tree: BSPTree) -> [Int] {
        var found: [Int] = []
        for point in points { filter(point, node: tree.head, tree: tree, into: &found) }
        return found
    }
}
