// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: MakeTnode, PointInSolid_r, PointInSolid and TraceLine_r, id's q3map/light_trace.c
import RadiantBSP
import RadiantFoundation

/// The BSP tree in the form the light stage walks for occlusion (`tnode_t`, `q3map/light_trace.c`).
///
/// A child is a node index when 0 or more, or `-1 - leaf` for a leaf. A leaf outside every cluster is solid.
struct LightTraceTree: Sendable {
    /// One node of the tree.
    struct Node: Sendable {
        /// The axis the plane lies along, 0 to 2, or 3 for any other plane (`PlaneTypeForNormal`).
        var type: Int

        /// The plane's unit normal.
        var normal: Vector3

        /// The plane's distance from the origin.
        var distance: Float

        /// The front and back children.
        var children: SIMD2<Int32>
    }

    /// The nodes, in the BSP file's order; node 0 is the root.
    let nodes: [Node]

    /// Whether each leaf is solid, from its cluster being -1.
    let solidLeaves: [Bool]

    /// How far either side of a plane a segment may reach and still go down only one side
    /// (`TRACE_ON_EPSILON`).
    static let onEpsilon = 0.1

    /// Creates a tree from nodes and leaves.
    ///
    /// - Parameters:
    ///   - nodes: The nodes; node 0 is the root. With none, the root is leaf 0.
    ///   - solidLeaves: Whether each leaf is solid.
    init(nodes: [Node], solidLeaves: [Bool]) {
        self.nodes = nodes
        self.solidLeaves = solidLeaves
    }

    /// The child the tree starts from: node 0, or leaf 0 for a tree without nodes.
    var root: Int32 { nodes.isEmpty ? -1 : 0 }

    /// Builds the tree from a map's nodes (`MakeTnode`).
    ///
    /// - Parameter input: The map.
    init(input: LightInput) {
        nodes = input.nodes.map { node in
            let plane = input.planes[node.plane]
            return Node(
                type: LightMath.planeType(plane.normal), normal: plane.normal, distance: plane.distance,
                children: node.children)
        }
        solidLeaves = input.leafs.map { $0.cluster == -1 }
    }

    /// Returns a point's height above a node's plane, with id's shortcut for axial planes.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - node: The node.
    /// - Returns: The signed distance; for an axial plane, the coordinate less the distance.
    @inline(__always)
    private static func height(_ point: Vector3, _ node: Node) -> Double {
        switch node.type {
        case 0: Double(Float(Double(point.x) - Double(node.distance)))
        case 1: Double(Float(Double(point.y) - Double(node.distance)))
        case 2: Double(Float(Double(point.z) - Double(node.distance)))
        default: Double(Float(GeometryMath.wideDot(point, node.normal) - Double(node.distance)))
        }
    }

    /// Returns whether a point lies in a solid leaf (`PointInSolid`).
    ///
    /// A point exactly on a plane is solid if either side is.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - start: The child to start from; the root when `nil`.
    /// - Returns: Whether the point is in solid.
    func isSolid(_ point: Vector3, from start: Int32? = nil) -> Bool {
        var child = start ?? root
        while child >= 0 {
            let node = nodes[Int(child)]
            let front = Self.height(point, node)
            if front == 0 {
                return isSolid(point, from: node.children[0]) || isSolid(point, from: node.children[1])
            }
            child = front > 0 ? node.children[0] : node.children[1]
        }
        return solidLeaves[Int(-1 - child)]
    }

    /// Walks a segment down the tree, collecting the open leaves it crosses until it reaches a solid one
    /// (`TraceLine_r`).
    ///
    /// - Parameters:
    ///   - child: The child to start from.
    ///   - start: The segment's start.
    ///   - stop: The segment's end.
    ///   - openLeaves: The open leaves crossed so far, in order; extended.
    /// - Returns: The start of the piece that entered a solid leaf, or `nil` if none did.
    func trace(_ child: Int32, _ start: Vector3, _ stop: Vector3, openLeaves: inout [Int]) -> Vector3? {
        if child < 0 {
            let leaf = Int(-1 - child)
            if solidLeaves[leaf] { return start }
            openLeaves.append(leaf)
            return nil
        }
        let node = nodes[Int(child)]
        let front = Self.height(start, node)
        let back = Self.height(stop, node)
        if front >= -Self.onEpsilon && back >= -Self.onEpsilon {
            return trace(node.children[0], start, stop, openLeaves: &openLeaves)
        }
        if front < Self.onEpsilon && back < Self.onEpsilon {
            return trace(node.children[1], start, stop, openLeaves: &openLeaves)
        }
        let side = front < 0 ? 1 : 0
        let fraction = Double(Float(front / (front - back)))
        let middle = LightMath.between(start, stop, fraction)
        if let hit = trace(node.children[side], start, middle, openLeaves: &openLeaves) { return hit }
        return trace(node.children[1 - side], middle, stop, openLeaves: &openLeaves)
    }
}
