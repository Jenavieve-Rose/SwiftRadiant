// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: FloodAreas_r, FindAreas_r and FloodAreas, id's q3map/portals.c

extension BSPTree {
    /// Gives each open leaf an area, areas being bounded by area portal brushes (`FloodAreas`).
    ///
    /// - Parameters:
    ///   - portalAreas: The two areas each original brush touches, filled in for area portals.
    ///   - asID: Whether every area portal leaf the flood reaches gets the area, as in id's compiler.
    /// - Returns: The number of areas.
    @discardableResult
    mutating func floodAreas(portalAreas: inout [SIMD2<Int>], asID: Bool = false) -> Int {
        var areaCount = 0
        for leaf in leaves(under: head) {
            guard !nodes[leaf].isOpaque, !nodes[leaf].isAreaPortal, nodes[leaf].area == -1 else { continue }
            floodArea(from: leaf, area: areaCount, portalAreas: &portalAreas, asID: asID)
            areaCount += 1
        }
        return areaCount
    }

    /// Spreads one area through passable portals (`FloodAreas_r`), keeping the recursion's order.
    ///
    /// - Parameters:
    ///   - start: The leaf to start from.
    ///   - area: The area's number.
    ///   - portalAreas: The two areas each original brush touches.
    ///   - asID: Whether every area portal leaf reached gets the area.
    private mutating func floodArea(from start: Int, area: Int, portalAreas: inout [SIMD2<Int>], asID: Bool) {
        guard enter(start, area: area, portalAreas: &portalAreas, asID: asID) else { return }
        var stack: [(node: Int, next: Int)] = [(start, 0)]
        while let top = stack.last {
            guard top.next < nodes[top.node].portals.count else {
                stack.removeLast()
                continue
            }
            stack[stack.count - 1].next += 1
            let portal = nodes[top.node].portals[top.next]
            guard isPassable(portal) else { continue }
            let other = across(portal, from: top.node)
            if enter(other, area: area, portalAreas: &portalAreas, asID: asID) { stack.append((other, 0)) }
        }
    }

    /// Takes a leaf into an area; area portal leaves note the area on their brush instead of spreading it.
    ///
    /// Ritual's compiler looks for the area on the portal brush before it gives an area portal leaf the area,
    /// where id's gives it first: once one leaf of a portal brush has met an area, the brush's other leaves
    /// that area reaches keep none. `homes2evil.bsp` shows it: of the three leafs of area portal brush 2583
    /// (2635, 2637 and 2639), only the first the flood of area 3 meets has an area.
    ///
    /// - Parameters:
    ///   - node: The leaf.
    ///   - area: The area's number.
    ///   - portalAreas: The two areas each original brush touches.
    ///   - asID: Whether the leaf gets the area before the brush is looked at, as in id's compiler.
    /// - Returns: Whether the flood goes on through the leaf's portals.
    private mutating func enter(_ node: Int, area: Int, portalAreas: inout [SIMD2<Int>], asID: Bool) -> Bool {
        if nodes[node].isAreaPortal {
            if asID && nodes[node].area == -1 { nodes[node].area = area }
            guard let brush = nodes[node].brushes.last, brush < portalAreas.count else { return false }
            let touched = portalAreas[brush]
            if touched[0] == area || touched[1] == area { return false }
            if nodes[node].area == -1 { nodes[node].area = area }
            if touched[1] != -1 { return false }
            if touched[0] != -1 { portalAreas[brush][1] = area } else { portalAreas[brush][0] = area }
            return false
        }
        guard nodes[node].area == -1, nodes[node].cluster != -1 else { return false }
        nodes[node].area = area
        return true
    }
}
