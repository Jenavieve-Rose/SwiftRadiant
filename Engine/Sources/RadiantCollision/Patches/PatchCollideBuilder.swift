// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

// Follows: engine/qcommon/cm_patch.c:CM_PatchCollideFromGrid

/// A facet while it is made: room for every border a `facet_t` holds, filled from the front.
///
/// Like the reference's `Com_Memset` of a fresh facet, every slot starts at zero and `false`.
struct FacetDraft {
    /// The plane the facet lies in, or −1 for none.
    var surfacePlane: Int

    /// The borders in use.
    var numBorders = 0

    /// Each border's plane (`borderPlanes`); −1 marks a flat side found by ``PatchCollideBuilder``.
    var planes = [Int](repeating: 0, count: PatchCollide.maximumBorderCount)

    /// Whether each border's plane faces the facet (`borderInward`).
    var inward = [Bool](repeating: false, count: PatchCollide.maximumBorderCount)

    /// Whether each border keeps its place however big the box is (`borderNoAdjust`).
    var noAdjust = [Bool](repeating: false, count: PatchCollide.maximumBorderCount)

    /// Starts a facet on a plane.
    ///
    /// - Parameter surfacePlane: The plane's index, or −1.
    init(surfacePlane: Int) {
        self.surfacePlane = surfacePlane
    }

    /// Writes a border's slot without counting it (the reference writes slot `numBorders` before it decides).
    ///
    /// - Parameters:
    ///   - slot: The slot.
    ///   - plane: The plane's index.
    ///   - inward: Whether the plane faces the facet.
    ///   - noAdjust: Whether the border keeps its place.
    /// - Throws: `EngineError.drop("too many bevels")` past the last slot, where the reference writes outside
    ///   the facet.
    mutating func set(_ slot: Int, plane: Int, inward: Bool, noAdjust: Bool) throws(EngineError) {
        guard slot < PatchCollide.maximumBorderCount else { throw .drop("ERROR: too many bevels") }
        planes[slot] = plane
        self.inward[slot] = inward
        self.noAdjust[slot] = noAdjust
    }
}

/// The edges of a grid cell whose border planes `CM_EdgePlaneNum` makes (its `k`).
enum CellEdge {
    /// The edge from `[i][j]` to `[i+1][j]` (`k = 0`).
    case top

    /// The edge from `[i+1][j]` to `[i+1][j+1]` (`k = 1`).
    case right

    /// The edge from `[i][j+1]` to `[i+1][j+1]` (`k = 2`).
    case bottom

    /// The edge from `[i][j]` to `[i][j+1]` (`k = 3`).
    case left

    /// The diagonal, out of the first triangle (`k = 4`).
    case diagonalOutOfFirst

    /// The diagonal, out of the second triangle (`k = 5`).
    case diagonalOutOfSecond
}

/// Makes the planes and facets of a subdivided grid (`CM_PatchCollideFromGrid`, `cm_patch.c`).
///
/// ```swift
/// var builder = PatchCollideBuilder(grid: grid)
/// try builder.build()
/// ```
struct PatchCollideBuilder {
    /// The subdivided points.
    let grid: CollisionGrid

    /// The planes found so far.
    var table = PatchPlaneTable()

    /// The plane of each triangle of each cell, `[i][j][tri]`, or −1 (`gridPlanes`).
    private var gridPlanes: [Int]

    /// The finished facets.
    private(set) var facets: [PatchFacet] = []

    /// The finished facets' borders, one facet after another.
    private(set) var borders: [PatchBorder] = []

    /// Prepares to build from a grid.
    ///
    /// - Parameter grid: The subdivided grid.
    init(grid: CollisionGrid) {
        self.grid = grid
        gridPlanes = Array(repeating: -1, count: max(grid.width * grid.height * 2, 0))
    }

    /// Returns the plane of one triangle of a cell (`gridPlanes[i][j][tri]`).
    func gridPlane(_ i: Int, _ j: Int, _ triangle: Int) -> Int {
        gridPlanes[(i * grid.height + j) * 2 + triangle]
    }

    /// Finds every triangle's plane, then makes each cell's facets, cells in column order.
    ///
    /// - Throws: `EngineError.drop(_:)` when the patch needs too many planes, facets or winding points.
    mutating func build() throws(EngineError) {
        for i in 0..<(grid.width - 1) {
            for j in 0..<(grid.height - 1) {
                let first = try table.findPlane(grid[i, j], grid[i + 1, j], grid[i + 1, j + 1])
                gridPlanes[(i * grid.height + j) * 2] = first
                let second = try table.findPlane(grid[i + 1, j + 1], grid[i, j + 1], grid[i, j])
                gridPlanes[(i * grid.height + j) * 2 + 1] = second
            }
        }
        for i in 0..<(grid.width - 1) {
            for j in 0..<(grid.height - 1) {
                try buildCell(i, j)
            }
        }
    }

    /// Makes the facets of one cell: one for a flat quad, or one for each triangle.
    private mutating func buildCell(_ i: Int, _ j: Int) throws(EngineError) {
        let edges = try cellBorders(i, j)
        guard facets.count < PatchCollide.maximumFacetCount else { throw .drop("MAX_FACETS") }
        let first = gridPlane(i, j, 0)
        let second = gridPlane(i, j, 1)
        if first == second {
            if first == -1 { return }  // degenerate
            var facet = FacetDraft(surfacePlane: first)
            for slot in 0..<4 {
                try facet.set(slot, plane: edges.planes[slot], inward: false, noAdjust: edges.noAdjust[slot])
            }
            facet.numBorders = 4
            try finish(&facet, i, j, which: -1)
            return
        }
        // two separate triangles
        var facet = FacetDraft(surfacePlane: first)
        try facet.set(0, plane: edges.planes[0], inward: false, noAdjust: edges.noAdjust[0])
        try facet.set(1, plane: edges.planes[1], inward: false, noAdjust: edges.noAdjust[1])
        try facet.set(
            2, plane: try thirdBorder(second, edges.planes[2], i, j, .diagonalOutOfFirst), inward: false,
            noAdjust: false)
        facet.numBorders = 3
        try finish(&facet, i, j, which: 0)

        guard facets.count < PatchCollide.maximumFacetCount else { throw .drop("MAX_FACETS") }
        var other = FacetDraft(surfacePlane: second)
        try other.set(0, plane: edges.planes[2], inward: false, noAdjust: edges.noAdjust[2])
        try other.set(1, plane: edges.planes[3], inward: false, noAdjust: edges.noAdjust[3])
        try other.set(
            2, plane: try thirdBorder(first, edges.planes[0], i, j, .diagonalOutOfSecond), inward: false,
            noAdjust: false)
        other.numBorders = 3
        try finish(&other, i, j, which: 1)
    }

    /// Returns a triangle's border along the diagonal: the other triangle's plane, else the far edge's border,
    /// else a plane made for the diagonal.
    private mutating func thirdBorder(
        _ otherTriangle: Int, _ farEdge: Int, _ i: Int, _ j: Int, _ diagonal: CellEdge
    ) throws(EngineError) -> Int {
        if otherTriangle != -1 { return otherTriangle }
        if farEdge != -1 { return farEdge }
        return try edgePlane(i, j, diagonal)
    }

    /// Sets the borders' sides, then keeps the facet with its bevels if its borders enclose it.
    private mutating func finish(_ facet: inout FacetDraft, _ i: Int, _ j: Int, which: Int) throws(EngineError) {
        setBorderInward(&facet, i, j, which: which)
        guard try validate(facet) else { return }
        try addBevels(&facet)
        let start = borders.count
        for slot in 0..<facet.numBorders {
            borders.append(
                PatchBorder(plane: facet.planes[slot], isInward: facet.inward[slot], noAdjust: facet.noAdjust[slot]))
        }
        facets.append(PatchFacet(surfacePlane: facet.surfacePlane, borders: start..<borders.count))
    }
}
