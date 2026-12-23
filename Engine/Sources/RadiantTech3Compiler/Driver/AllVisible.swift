// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ClusterMerge's row layout and the header of LoadPortals, id's q3map/vis.c

public import RadiantBSP

extension BSPVisibility {
    /// The visibility of a map nobody ran vis on: every cluster sees every cluster.
    ///
    /// Rows are in q3map's layout: a multiple of 64 bits for each cluster, bit `c & 7` of byte `c >> 3` set for
    /// cluster `c`. Bits past the last cluster stay clear.
    ///
    /// - Parameter clusterCount: The number of clusters.
    /// - Returns: The visibility lump's contents.
    public static func allVisible(clusterCount: Int) -> BSPVisibility {
        let rowBytes = ClusterVisibility.rowBytes(clusterCount: clusterCount)
        var row = [UInt8](repeating: 0, count: rowBytes)
        for cluster in 0..<clusterCount { row[cluster >> 3] |= 1 << UInt8(cluster & 7) }
        var bits: [UInt8] = []
        bits.reserveCapacity(rowBytes * clusterCount)
        for _ in 0..<clusterCount { bits += row }
        return BSPVisibility(clusterCount: clusterCount, clusterBytes: rowBytes, bits: bits)
    }

    /// The visibility the vis stage made.
    ///
    /// - Parameter visibility: The stage's rows.
    public init(_ visibility: ClusterVisibility) {
        self.init(
            clusterCount: visibility.clusterCount, clusterBytes: visibility.clusterBytes, bits: visibility.rows)
    }
}
