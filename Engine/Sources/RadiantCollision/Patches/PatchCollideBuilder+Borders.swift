// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

// Follows: engine/qcommon/cm_patch.c:CM_PatchCollideFromGrid, CM_GridPlane, CM_EdgePlaneNum, CM_SetBorderInward,
// CM_ValidateFacet

/// The four borders of a grid cell before they become a facet's (`borders` and `noAdjust`, indexed by
/// `edgeName_t`: top, right, bottom, left).
struct CellBorders {
    /// Each edge's plane.
    var planes = [-1, -1, -1, -1]

    /// Whether each edge's border is the cell's own triangle plane (`noAdjust`).
    var noAdjust = [false, false, false, false]
}

extension PatchCollideBuilder {
    /// Works out a cell's four borders from its neighbours' planes, or makes edge planes where there are none
    /// (the border part of `CM_PatchCollideFromGrid`), in the reference's order: top, bottom, left, right.
    ///
    /// - Parameters:
    ///   - i: The cell's column.
    ///   - j: The cell's row.
    /// - Returns: The borders, indexed top, right, bottom, left.
    /// - Throws: `EngineError.drop("MAX_PATCH_PLANES")` when the table is full.
    mutating func cellBorders(_ i: Int, _ j: Int) throws(EngineError) -> CellBorders {
        var result = CellBorders()
        var top = -1
        if j > 0 { top = gridPlane(i, j - 1, 1) } else if grid.wrapHeight { top = gridPlane(i, grid.height - 2, 1) }
        try settle(&result, 0, top, ownPlane: gridPlane(i, j, 0), i, j, .top)

        var bottom = -1
        if j < grid.height - 2 {
            bottom = gridPlane(i, j + 1, 0)
        } else if grid.wrapHeight {
            bottom = gridPlane(i, 0, 0)
        }
        try settle(&result, 2, bottom, ownPlane: gridPlane(i, j, 1), i, j, .bottom)

        var left = -1
        if i > 0 { left = gridPlane(i - 1, j, 0) } else if grid.wrapWidth { left = gridPlane(grid.width - 2, j, 0) }
        try settle(&result, 3, left, ownPlane: gridPlane(i, j, 1), i, j, .left)

        var right = -1
        if i < grid.width - 2 { right = gridPlane(i + 1, j, 1) } else if grid.wrapWidth { right = gridPlane(0, j, 1) }
        try settle(&result, 1, right, ownPlane: gridPlane(i, j, 0), i, j, .right)
        return result
    }

    /// Stores one border: the neighbour's plane, or an edge plane when there is none or it is the cell's own.
    private mutating func settle(
        _ result: inout CellBorders, _ slot: Int, _ neighbour: Int, ownPlane: Int, _ i: Int, _ j: Int,
        _ edge: CellEdge
    ) throws(EngineError) {
        result.noAdjust[slot] = neighbour == ownPlane
        result.planes[slot] = neighbour
        if neighbour == -1 || result.noAdjust[slot] {
            result.planes[slot] = try edgePlane(i, j, edge)
        }
    }

    /// Returns a triangle's plane, or the other triangle's when it has none (`CM_GridPlane`, `cm_patch.c`).
    ///
    /// - Returns: The plane, or −1 when neither triangle has one (the reference warns "unresolvable").
    func resolvedGridPlane(_ i: Int, _ j: Int, _ triangle: Int) -> Int {
        let plane = gridPlane(i, j, triangle)
        if plane != -1 { return plane }
        return gridPlane(i, j, 1 - triangle)
    }

    /// Returns the plane standing on a cell's edge, at right angles to the cell (`CM_EdgePlaneNum`, `cm_patch.c`).
    ///
    /// - Parameters:
    ///   - i: The cell's column.
    ///   - j: The cell's row.
    ///   - edge: The edge.
    /// - Returns: The plane's index, or −1 when the cell has no plane.
    /// - Throws: `EngineError.drop("MAX_PATCH_PLANES")` when the table is full.
    mutating func edgePlane(_ i: Int, _ j: Int, _ edge: CellEdge) throws(EngineError) -> Int {
        let (p1, p2, triangle, reversed): (Vector3, Vector3, Int, Bool) =
            switch edge {
            case .top: (grid[i, j], grid[i + 1, j], 0, false)
            case .bottom: (grid[i, j + 1], grid[i + 1, j + 1], 1, true)
            case .left: (grid[i, j], grid[i, j + 1], 1, true)
            case .right: (grid[i + 1, j], grid[i + 1, j + 1], 0, false)
            case .diagonalOutOfFirst: (grid[i + 1, j + 1], grid[i, j], 0, false)
            case .diagonalOutOfSecond: (grid[i, j], grid[i + 1, j + 1], 1, false)
            }
        let plane = resolvedGridPlane(i, j, triangle)
        if plane == -1 { return -1 }
        let up = PatchMath.multiplyAdd(p1, 4, table.planes[plane].normal)
        return try reversed ? table.findPlane(p2, p1, up) : table.findPlane(p1, p2, up)
    }

    /// Decides which way each border faces from the side the facet's corners are on (`CM_SetBorderInward`).
    ///
    /// A border with every corner on it is a flat side and loses its plane (−1); one with corners on both sides
    /// faces outward, as the reference's warning case does.
    ///
    /// - Parameters:
    ///   - facet: The facet.
    ///   - i: The cell's column.
    ///   - j: The cell's row.
    ///   - which: −1 for the whole quad, 0 or 1 for a triangle.
    func setBorderInward(_ facet: inout FacetDraft, _ i: Int, _ j: Int, which: Int) {
        let corners: [Vector3] =
            switch which {
            case 0: [grid[i, j], grid[i + 1, j], grid[i + 1, j + 1]]
            case 1: [grid[i + 1, j + 1], grid[i, j + 1], grid[i, j]]
            default: [grid[i, j], grid[i + 1, j], grid[i + 1, j + 1], grid[i, j + 1]]
            }
        for slot in 0..<facet.numBorders {
            var front = 0
            var back = 0
            for corner in corners {
                switch table.side(of: corner, plane: facet.planes[slot]) {
                case .front: front += 1
                case .back: back += 1
                case .on: break
                }
            }
            if front > 0 && back == 0 {
                facet.inward[slot] = true
            } else if back > 0 && front == 0 {
                facet.inward[slot] = false
            } else if front == 0 && back == 0 {
                facet.planes[slot] = -1  // flat side border
            } else {
                facet.inward[slot] = false  // bisecting side border
            }
        }
    }

    /// Returns whether a facet's borders enclose a reasonable piece of its plane (`CM_ValidateFacet`).
    ///
    /// - Parameter facet: The facet.
    /// - Returns: `false` when it has no plane, a border lost its plane, the borders cut everything away, or
    ///   what is left is wider than the world.
    /// - Throws: `EngineError.drop(_:)` when a winding gets too many corners.
    func validate(_ facet: FacetDraft) throws(EngineError) -> Bool {
        if facet.surfacePlane == -1 { return false }
        let surface = table.planes[facet.surfacePlane]
        var winding = try PatchWinding(plane: surface.normal, distance: surface.distance)
        for slot in 0..<facet.numBorders {
            if facet.planes[slot] == -1 { return false }
            let (normal, distance) = facingPlane(facet.planes[slot], inward: facet.inward[slot])
            guard try winding.chop(normal: normal, distance: distance, epsilon: 0.1) else { return false }
        }
        let box = winding.bounds
        for axis in 0..<3 where box.maximum[axis] - box.minimum[axis] > PatchMath.mapSize {
            return false  // we must be missing a plane
        }
        return true
    }

    /// Returns a border's plane turned to face the facet, as `CM_ValidateFacet` and `CM_AddFacetBevels` do:
    /// an outward plane is subtracted from the origin.
    ///
    /// - Parameters:
    ///   - index: The plane's index.
    ///   - inward: Whether the plane already faces the facet.
    /// - Returns: The normal and distance.
    func facingPlane(_ index: Int, inward: Bool) -> (Vector3, Float) {
        let plane = table.planes[index]
        if inward { return (plane.normal, plane.distance) }
        return (PatchMath.fromOrigin(plane.normal), -plane.distance)
    }
}
