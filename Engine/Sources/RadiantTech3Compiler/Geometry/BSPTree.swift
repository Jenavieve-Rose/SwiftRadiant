// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: node_t, portal_t, tree_t, AllocNode, AllocTree, AddPortalToNodes and RemovePortalFromNode, id's
// q3map/qbsp.h, q3map/brush.c and q3map/portals.c

/// A node or leaf of a BSP tree under construction (`node_t`).
///
/// Lists that q3map keeps as linked lists with new entries put first are kept here in the order the entries
/// were added; readers that walk q3map's lists walk these backwards.
struct TreeNode {
    /// The splitting plane's number, or `GeometryConstants.leafPlane` for a leaf.
    var plane = GeometryConstants.leafPlane

    /// The front and back children's numbers.
    var children = SIMD2<Int>(-1, -1)

    /// The parent's number, if any.
    var parent: Int?

    /// The bounds, from the faces at first and from the portals once they exist.
    var bounds = Bounds(mins: .zero, maxs: .zero)

    /// Whether the splitting plane came from a hint face.
    var isHint = false

    /// Whether the leaf is solid.
    var isOpaque = false

    /// Whether the leaf is inside an area portal brush.
    var isAreaPortal = false

    /// The leaf's vis cluster, or -1 when solid.
    var cluster = 0

    /// The leaf's area, or -1 when none.
    var area = 0

    /// The flood distance from the nearest entity, 0 when not reached.
    var occupied = 0

    /// The entity whose flood reached this leaf first, for the leak trail.
    var occupant: Int?

    /// The brushes in the leaf, by original brush number, oldest first.
    var brushes: [Int] = []

    /// The portals on the node, by number, newest first (q3map's list order).
    var portals: [Int] = []

    /// The draw surfaces referenced from the leaf, by output number, oldest first.
    var surfaceReferences: [Int] = []
}

/// A convex opening between two leaves (`portal_t`).
struct Portal {
    /// The portal's plane normal.
    var normal: Vec3

    /// The portal's plane distance.
    var distance: Float

    /// The node whose plane made the portal, or nil for the six around the tree.
    var onNode: Int?

    /// The nodes in front of and behind the portal, when linked.
    var nodes: (front: Int?, back: Int?) = (nil, nil)

    /// The portal's polygon.
    var winding: Winding?

    /// Whether the plane came from a hint face.
    var isHint = false
}

/// A BSP tree with its portals (`tree_t`).
struct BSPTree {
    /// Every node; the head is `head` and the leaf outside the world is `outside`.
    var nodes: [TreeNode] = []

    /// Every portal ever made; unlinked ones stay in the array.
    var portals: [Portal] = []

    /// The head node's number.
    var head = 0

    /// The number of the leaf outside the world (`outside_node`).
    var outside = 0

    /// The bounds of the faces the tree was built from.
    var bounds = Bounds()

    /// The output number of the entity's first brush, added to the leaves' brush numbers when written.
    var brushOrigins = 0

    /// Adds a node and returns its number (`AllocNode`).
    ///
    /// - Parameter node: The node.
    /// - Returns: Its number.
    mutating func add(_ node: TreeNode) -> Int {
        nodes.append(node)
        return nodes.count - 1
    }

    /// Links a portal to the nodes on its two sides, putting it first in their lists (`AddPortalToNodes`).
    ///
    /// - Parameters:
    ///   - portal: The portal's number.
    ///   - front: The node in front.
    ///   - back: The node behind.
    mutating func link(_ portal: Int, front: Int, back: Int) {
        portals[portal].nodes = (front, back)
        nodes[front].portals.insert(portal, at: 0)
        nodes[back].portals.insert(portal, at: 0)
    }

    /// Unlinks a portal from both of its nodes (`RemovePortalFromNode` on each side).
    ///
    /// - Parameter portal: The portal's number.
    mutating func unlink(_ portal: Int) {
        if let front = portals[portal].nodes.front { nodes[front].portals.removeAll { $0 == portal } }
        if let back = portals[portal].nodes.back { nodes[back].portals.removeAll { $0 == portal } }
        portals[portal].nodes = (nil, nil)
    }

    /// The node across a portal from a node (`p->nodes[!s]`).
    ///
    /// - Parameters:
    ///   - portal: The portal's number.
    ///   - node: The node on one side.
    /// - Returns: The node on the other side.
    func across(_ portal: Int, from node: Int) -> Int {
        let sides = portals[portal].nodes
        return sides.back == node ? (sides.front ?? node) : (sides.back ?? node)
    }

    /// The leaf containing a point (`NodeForPoint`).
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - planes: The map's planes.
    /// - Returns: The leaf's number.
    func leaf(containing point: Vec3, planes: PlaneSet) -> Int {
        var node = head
        while nodes[node].plane != GeometryConstants.leafPlane {
            let plane = planes[nodes[node].plane]
            let distance = GeometryMath.dot(point, plane.normal) - plane.distance
            node = distance >= 0 ? nodes[node].children[0] : nodes[node].children[1]
        }
        return node
    }

    /// Whether both sides of a portal are open leaves (`Portal_Passable`).
    ///
    /// - Parameter portal: The portal's number.
    /// - Returns: Whether the portal can be seen and walked through.
    func isPassable(_ portal: Int) -> Bool {
        guard portals[portal].onNode != nil, let front = portals[portal].nodes.front,
            let back = portals[portal].nodes.back
        else { return false }
        return !nodes[front].isOpaque && !nodes[back].isOpaque
    }
}
