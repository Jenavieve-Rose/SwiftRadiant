// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CM_ClusterPVS, CM_inPVS, CM_LeafInPVS and CM_VisibilityPointer, the reference's
// engine/qcommon/cm_test.c and cm_load.c
public import RadiantFoundation

extension ClipMap {
    /// Returns the clusters one cluster can see: bit `c` of the row is set when cluster `c` is visible
    /// (`CM_ClusterPVS`).
    ///
    /// A cluster out of range, or any cluster of a map without visibility, gets the first row (all ones when
    /// the map is not vised).
    ///
    /// - Parameter cluster: The cluster.
    /// - Returns: The row, ``clusterBytes`` long, sharing the map's storage.
    public func clusterVisibility(_ cluster: Int) -> ArraySlice<UInt8> {
        guard cluster >= 0, cluster < clusterCount, isVised else { return visibility.prefix(clusterBytes) }
        let start = cluster * clusterBytes
        return visibility[start..<(start + clusterBytes)]
    }

    /// Returns `true` if a cluster's row has another cluster's bit set.
    ///
    /// The reference reads the byte before the rows for cluster -1, which in its memory holds zero; here no
    /// cluster outside the rows is visible.
    ///
    /// - Parameters:
    ///   - row: A row from ``clusterVisibility(_:)``.
    ///   - cluster: The cluster to look for.
    /// - Returns: `true` if its bit is set.
    static func row(_ row: ArraySlice<UInt8>, shows cluster: Int) -> Bool {
        let byte = row.startIndex + (cluster >> 3)
        guard cluster >= 0, byte < row.endIndex else { return false }
        return row[byte] & (1 << (cluster & 7)) != 0
    }

    /// Returns `true` if one leaf can see another: the second's cluster is in the first's row and their areas
    /// are connected (`CM_LeafInPVS`).
    ///
    /// - Parameters:
    ///   - leaf1: The first leaf.
    ///   - leaf2: The second leaf.
    ///   - areas: The doors between areas.
    ///   - ignoringAreas: Whether every area counts as connected (`cm_noAreas`).
    /// - Returns: `true` if the second leaf is potentially visible from the first.
    /// - Throws: ``EngineError/drop(_:)`` when a leaf is out of range.
    public func leafInPVS(
        _ leaf1: Int, _ leaf2: Int, areas: AreaPortals, ignoringAreas: Bool = false
    ) throws(EngineError) -> Bool {
        guard leafs.indices.contains(leaf1), leafs.indices.contains(leaf2) else {
            throw .drop("CM_LeafInPVS: bad leaf number")
        }
        let first = leafs[leaf1]
        let second = leafs[leaf2]
        guard Self.row(clusterVisibility(first.cluster), shows: second.cluster) else { return false }
        return try areas.connected(first.area, second.area, ignoringAreas: ignoringAreas)
    }

    /// Returns `true` if one point is potentially visible from another (`CM_inPVS`).
    ///
    /// - Parameters:
    ///   - point1: The first point.
    ///   - point2: The second point.
    ///   - areas: The doors between areas.
    ///   - ignoringAreas: Whether every area counts as connected (`cm_noAreas`).
    /// - Returns: `true` if the second point's leaf is visible from the first's.
    /// - Throws: ``EngineError/drop(_:)`` when the areas' state does not fit the map.
    public func inPVS(
        _ point1: Vector3, _ point2: Vector3, areas: AreaPortals, ignoringAreas: Bool = false
    ) throws(EngineError) -> Bool {
        try leafInPVS(pointLeaf(point1), pointLeaf(point2), areas: areas, ignoringAreas: ignoringAreas)
    }

    /// The visibility rows when the map is vised, else `nil` (`CM_VisibilityPointer`).
    public var visibilityRows: [UInt8]? { isVised ? visibility : nil }
}
