// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: FilterBrushIntoTree_r, FilterDetailBrushesIntoTree and FilterStructuralBrushesIntoTree, id's
// q3map/brush.c

import RadiantFoundation

extension BSPTree {
    /// Adds the structural or the detail brushes to the leaves they touch, marking solid and area portal leaves
    /// (`FilterStructuralBrushesIntoTree`, `FilterDetailBrushesIntoTree`).
    ///
    /// Each brush is cut down the tree on its own, in parallel when asked; the leaves are then marked brush by
    /// brush in list order, as q3map does.
    ///
    /// - Parameters:
    ///   - brushes: The entity's brushes in list order.
    ///   - isDetail: Whether to add the detail brushes rather than the structural ones.
    ///   - planes: The map's planes.
    ///   - isParallel: Whether to cut brushes on several cores.
    mutating func filter(_ brushes: [Brush], isDetail: Bool, planes: PlaneSet, isParallel: Bool) {
        let chosen = brushes.indices.filter { brushes[$0].isDetail == isDetail }
        let tree = self
        let pieces = ParallelStage.mapNow(chosen, isParallel: isParallel) { index in
            var found: [(leaf: Int, brush: Brush)] = []
            tree.filter(brushes[index], node: tree.head, planes: planes, into: &found)
            return found
        }
        for found in pieces {
            for (leaf, piece) in found { add(piece, to: leaf) }
        }
    }

    /// Puts a brush piece in a leaf and classifies the leaf by it (the leaf case of `FilterBrushIntoTree_r`).
    ///
    /// - Parameters:
    ///   - brush: The piece.
    ///   - leaf: The leaf's number.
    private mutating func add(_ brush: Brush, to leaf: Int) {
        nodes[leaf].brushes.append(brush.original)
        guard !brush.isDetail else { return }
        if brush.isOpaque {
            nodes[leaf].isOpaque = true
            nodes[leaf].isAreaPortal = false
        } else if brush.contents & MapLoader.Contents.areaPortal != 0 && !nodes[leaf].isOpaque {
            nodes[leaf].isAreaPortal = true
        }
    }

    /// Cuts a brush down the tree, collecting the pieces that reach leaves (`FilterBrushIntoTree_r`).
    ///
    /// - Parameters:
    ///   - brush: The brush or piece.
    ///   - node: The node's number.
    ///   - planes: The map's planes.
    ///   - found: The leaves and pieces so far, in q3map's order.
    private func filter(_ brush: Brush, node: Int, planes: PlaneSet, into found: inout [(leaf: Int, brush: Brush)]) {
        guard nodes[node].plane != GeometryConstants.leafPlane else {
            found.append((node, brush))
            return
        }
        let parts = brush.split(by: nodes[node].plane, planes: planes)
        if let front = parts.front { filter(front, node: nodes[node].children[0], planes: planes, into: &found) }
        if let back = parts.back { filter(back, node: nodes[node].children[1], planes: planes, into: &found) }
    }
}
