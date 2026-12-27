// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: FloodPortals_r, PlaceOccupant, FloodEntities, FillOutside_r, FloodAreas_r, FindAreas_r,
// NumberLeafs_r, NumberClusters and LeakFile, id's q3map/portals.c, q3map/prtfile.c and q3map/leakfile.c

extension BSPTree {
    /// Floods out from each entity's origin; true when some entity is inside and none reaches the outside leaf
    /// (`FloodEntities`).
    ///
    /// - Parameters:
    ///   - origins: Each entity's origin by entity number; entity 0 and origins at zero are skipped.
    ///   - planes: The map's planes.
    /// - Returns: Whether the map is sealed.
    mutating func floodEntities(origins: [Vec3], planes: PlaneSet) -> Bool {
        nodes[outside].occupied = 0
        var isInside = false
        for (entity, origin) in origins.enumerated().dropFirst() {
            if (0..<3).allSatisfy({ abs(origin[$0]) <= 0.001 }) { continue }
            var point = origin
            point.z += 1
            let leaf = leaf(containing: point, planes: planes)
            guard !nodes[leaf].isOpaque else { continue }
            nodes[leaf].occupant = entity
            flood(from: leaf)
            isInside = true
        }
        return isInside && nodes[outside].occupied == 0
    }

    /// Marks every open leaf reachable from a leaf with its portal distance (`FloodPortals_r`), keeping the
    /// recursion's order with a stack of its own.
    ///
    /// - Parameter start: The leaf the entity is in.
    private mutating func flood(from start: Int) {
        guard nodes[start].occupied == 0, !nodes[start].isOpaque else { return }
        nodes[start].occupied = 1
        var stack: [(node: Int, next: Int)] = [(start, 0)]
        while let top = stack.last {
            guard top.next < nodes[top.node].portals.count else {
                stack.removeLast()
                continue
            }
            stack[stack.count - 1].next += 1
            let other = across(nodes[top.node].portals[top.next], from: top.node)
            guard nodes[other].occupied == 0, !nodes[other].isOpaque else { continue }
            nodes[other].occupied = nodes[top.node].occupied + 1
            stack.append((other, 0))
        }
    }

    /// Makes every leaf no entity reached solid (`FillOutside`).
    mutating func fillOutside() {
        for index in leaves(under: head) where nodes[index].occupied == 0 {
            nodes[index].isOpaque = true
        }
    }

    /// The leaves under a node, front first (the walk of the `_r` functions).
    ///
    /// - Parameter node: The node's number.
    /// - Returns: The leaves' numbers.
    func leaves(under node: Int) -> [Int] {
        var result: [Int] = []
        var stack = [node]
        while let current = stack.popLast() {
            if nodes[current].plane == GeometryConstants.leafPlane {
                result.append(current)
            } else {
                stack.append(nodes[current].children[1])
                stack.append(nodes[current].children[0])
            }
        }
        return result
    }

    /// The vis clusters, portals and solid faces after numbering the open leaves (`NumberClusters`).
    ///
    /// - Returns: The three counts.
    @discardableResult
    mutating func numberClusters() -> (clusters: Int, portals: Int, solidFaces: Int) {
        var counts = (clusters: 0, portals: 0, solidFaces: 0)
        markInnerNodes(under: head)
        for leaf in leaves(under: head) {
            nodes[leaf].area = -1
            if nodes[leaf].isOpaque {
                nodes[leaf].cluster = -1
                continue
            }
            nodes[leaf].cluster = counts.clusters
            counts.clusters += 1
            for portal in nodes[leaf].portals {
                if portals[portal].nodes.front == leaf {
                    if isPassable(portal) { counts.portals += 1 } else { counts.solidFaces += 1 }
                } else if !isPassable(portal) {
                    counts.solidFaces += 1
                }
            }
        }
        return counts
    }

    /// Sets the cluster of every node that is not a leaf to -99, as `NumberLeafs_r` does.
    ///
    /// - Parameter node: The node's number.
    private mutating func markInnerNodes(under node: Int) {
        var stack = [node]
        while let current = stack.popLast() {
            guard nodes[current].plane != GeometryConstants.leafPlane else { continue }
            nodes[current].cluster = -99
            stack.append(nodes[current].children[0])
            stack.append(nodes[current].children[1])
        }
    }

    /// The trail of points from the outside leaf back to the entity that reached it (`LeakFile`).
    ///
    /// - Parameter origins: Each entity's origin by entity number.
    /// - Returns: The portal centres then the entity's origin, and the entity's number; no points when the map is
    ///   sealed.
    func leakTrail(origins: [Vec3]) -> (points: [Vec3], entity: Int?) {
        guard nodes[outside].occupied != 0 else { return ([], nil) }
        var trail: [Vec3] = []
        var node = outside
        while nodes[node].occupied > 1 {
            var next = nodes[node].occupied
            var step: (portal: Int, node: Int)?
            for portal in nodes[node].portals {
                let other = across(portal, from: node)
                if nodes[other].occupied != 0 && nodes[other].occupied < next {
                    step = (portal, other)
                    next = nodes[other].occupied
                }
            }
            guard let step else { break }
            node = step.node
            if let winding = portals[step.portal].winding { trail.append(winding.center) }
        }
        guard let occupant = nodes[node].occupant, occupant < origins.count else { return (trail, nil) }
        return (trail + [origins[occupant]], occupant)
    }
}
