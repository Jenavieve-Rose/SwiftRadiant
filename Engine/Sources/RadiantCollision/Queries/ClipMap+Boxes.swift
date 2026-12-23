// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_StoreLeafs, CM_StoreBrushes, CM_BoxLeafnums_r, CM_BoxLeafnums and CM_BoxBrushes (the reference's
// engine/qcommon/cm_test.c); BoxOnPlaneSide (engine/qcommon/q_math.c)
public import RadiantFoundation

/// What a box listing found besides its list.
public struct ClipLeafListing: Equatable, Sendable {
    /// The last leaf reached that has a cluster, stored even when the list is full; 0 when none (`lastLeaf`).
    public var lastLeaf: Int
    /// A Boolean value that indicates whether more leafs were reached than the list could hold.
    public var overflowed: Bool
}

extension ClipMap {
    /// Lists the leafs a box touches (`CM_BoxLeafnums`).
    ///
    /// The leafs are listed in the order the reference reaches them: at a node the box crosses, the front side
    /// first.
    ///
    /// - Parameters:
    ///   - mins: The box's least corner.
    ///   - maxs: The box's greatest corner.
    ///   - limit: The most leafs to list.
    ///   - list: Emptied, then filled with up to `limit` leaf indexes; its storage is reused.
    /// - Returns: The last leaf with a cluster, and whether the list overflowed.
    public func boxLeafs(mins: Vector3, maxs: Vector3, limit: Int, into list: inout [Int]) -> ClipLeafListing {
        list.removeAll(keepingCapacity: true)
        var listing = ClipLeafListing(lastLeaf: 0, overflowed: false)
        boxLeafs(mins: mins, maxs: maxs, node: 0) { leaf in
            // store the lastLeaf even if the list is overflowed
            if leafs[leaf].cluster != -1 { listing.lastLeaf = leaf }
            if list.count >= limit {
                listing.overflowed = true
            } else {
                list.append(leaf)
            }
        }
        return listing
    }

    /// Lists the brushes a box overlaps, each once (`CM_BoxBrushes`).
    ///
    /// A brush counts when the box overlaps its bounds on every axis; touching faces don't count.
    ///
    /// - Parameters:
    ///   - mins: The box's least corner.
    ///   - maxs: The box's greatest corner.
    ///   - limit: The most brushes to list.
    ///   - marks: The query's marks; this starts a query with them.
    ///   - list: Emptied, then filled with up to `limit` brush indexes; its storage is reused.
    /// - Returns: `true` if more brushes overlapped than the list could hold.
    public func boxBrushes(
        mins: Vector3, maxs: Vector3, limit: Int, marks: inout ClipVisitMarks, into list: inout [Int]
    ) -> Bool {
        list.removeAll(keepingCapacity: true)
        marks.beginQuery()
        var overflowed = false
        boxLeafs(mins: mins, maxs: maxs, node: 0) { leaf in
            for entry in leafs[leaf].leafBrushRange {
                let index = leafBrushes[entry]
                // already checked this brush in another leaf
                guard marks.visitBrush(index) else { continue }
                let brush = brushes[index]
                let apart = (0..<3).contains { brush.mins[$0] >= maxs[$0] || brush.maxs[$0] <= mins[$0] }
                if apart { continue }
                if list.count >= limit {
                    overflowed = true
                    return
                }
                list.append(index)
            }
        }
        return overflowed
    }

    /// Walks the tree to every leaf a box touches (`CM_BoxLeafnums_r`).
    ///
    /// - Parameters:
    ///   - mins: The box's least corner.
    ///   - maxs: The box's greatest corner.
    ///   - node: The node, or the leaf `-(node + 1)`, to start from.
    ///   - store: Called with each leaf reached (`storeLeafs`).
    func boxLeafs(mins: Vector3, maxs: Vector3, node: Int, store: (Int) -> Void) {
        var number = node
        while number >= 0 {
            let node = nodes[number]
            switch Self.boxOnPlaneSide(mins: mins, maxs: maxs, plane: planes[node.plane]) {
            case 1: number = node.front
            case 2: number = node.back
            default:
                // go down both
                boxLeafs(mins: mins, maxs: maxs, node: node.front, store: store)
                number = node.back
            }
        }
        store(-1 - number)
    }

    /// Returns which sides of a plane a box reaches (`BoxOnPlaneSide`, `q_math.c`).
    ///
    /// - Parameters:
    ///   - mins: The box's least corner.
    ///   - maxs: The box's greatest corner.
    ///   - plane: The plane.
    /// - Returns: 1 for the front only, 2 for the back only, 3 for both, or 0 for neither.
    public static func boxOnPlaneSide(mins: Vector3, maxs: Vector3, plane: ClipPlane) -> Int {
        // fast axial cases
        if plane.isAxial {
            let axis = Int(plane.type)
            if plane.distance <= mins[axis] { return 1 }
            if plane.distance >= maxs[axis] { return 2 }
            return 3
        }
        // general case: the corner farthest along the normal, and the one farthest against it
        let bits = plane.signBits
        let near = Vector3(
            bits & 1 == 0 ? maxs.x : mins.x, bits & 2 == 0 ? maxs.y : mins.y, bits & 4 == 0 ? maxs.z : mins.z)
        let far = Vector3(
            bits & 1 == 0 ? mins.x : maxs.x, bits & 2 == 0 ? mins.y : maxs.y, bits & 4 == 0 ? mins.z : maxs.z)
        let normal = plane.normal
        let distance1 = normal.x * near.x + normal.y * near.y + normal.z * near.z
        let distance2 = normal.x * far.x + normal.y * far.y + normal.z * far.z
        var sides = 0
        if distance1 >= plane.distance { sides = 1 }
        if distance2 < plane.distance { sides |= 2 }
        return sides
    }
}
