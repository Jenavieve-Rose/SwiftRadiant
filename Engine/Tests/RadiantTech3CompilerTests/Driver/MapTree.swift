// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: R_PointInLeaf and CM_PointLeafnum, id's renderer/tr_world.c and qcommon/cm_test.c

import RadiantBSP
import RadiantFoundation

extension BSPMap {
    /// The leaf a point lies in, found by walking the node tree.
    ///
    /// - Parameter point: The point.
    /// - Returns: The leaf's index.
    func leafIndex(at point: SIMD3<Float>) -> Int {
        var node = 0
        while node >= 0 {
            let record = nodes[node]
            let plane = planes[record.plane]
            let distance =
                point.x * plane.normal.x + point.y * plane.normal.y + point.z * plane.normal.z - plane.distance
            node = Int(record.children[distance >= 0 ? 0 : 1])
        }
        return -(node + 1)
    }

    /// The cluster a point lies in, or -1 for solid space.
    ///
    /// - Parameter point: The point.
    /// - Returns: The cluster.
    func cluster(at point: SIMD3<Float>) -> Int { leafs[leafIndex(at: point)].cluster }

    /// Returns `true` if one cluster can see another; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - from: The cluster looked from.
    ///   - to: The cluster looked at.
    /// - Returns: Whether the row's bit is set.
    func sees(from: Int, to: Int) -> Bool {
        visibility.bits[from * visibility.clusterBytes + (to >> 3)] & (1 << UInt8(to & 7)) != 0
    }
}
