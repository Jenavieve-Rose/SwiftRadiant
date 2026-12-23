// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ClusterMerge, LeafVectorFromPortalVector and LoadPortals (the lump header), id's q3map/vis.c

/// Which clusters can see which: the rows of a BSP's visibility lump, as the vis stage makes them.
///
/// ```swift
/// let visibility = try await VisibilityCompiler.compile(portals)
/// let lump = visibility.lumpBytes  // numClusters, leafBytes, then the rows
/// ```
public struct ClusterVisibility: Equatable, Sendable {
    /// The bytes before the rows in the lump (`VIS_HEADER_SIZE`).
    public static let headerSize = 8

    /// The number of clusters (`portalclusters`).
    public let clusterCount: Int

    /// The bytes in each row, the cluster count rounded up to a multiple of 64 bits (`leafbytes`).
    public let clusterBytes: Int

    /// The rows, `clusterCount` of `clusterBytes`; bit `c & 7` of byte `c >> 3` is set when cluster `c` is
    /// visible.
    public let rows: [UInt8]

    /// Creates the visibility of clusters.
    ///
    /// - Parameters:
    ///   - clusterCount: The number of clusters.
    ///   - rows: The rows, `clusterCount` of ``rowBytes(clusterCount:)`` bytes each.
    public init(clusterCount: Int, rows: [UInt8]) {
        self.clusterCount = clusterCount
        clusterBytes = Self.rowBytes(clusterCount: clusterCount)
        self.rows = rows
    }

    /// Returns the bytes in a row for a cluster count (`((portalclusters+63)&~63)>>3`).
    ///
    /// - Parameter clusterCount: The number of clusters.
    /// - Returns: The bytes.
    public static func rowBytes(clusterCount: Int) -> Int {
        ((clusterCount + 63) & ~63) >> 3
    }

    /// Returns `true` if one cluster can see another; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - cluster: The cluster looked from.
    ///   - other: The cluster looked at.
    /// - Returns: Whether `other`'s bit is set in `cluster`'s row.
    public func isVisible(from cluster: Int, to other: Int) -> Bool {
        rows[cluster * clusterBytes + (other >> 3)] & (1 << UInt8(other & 7)) != 0
    }

    /// The visibility lump as q3map writes it: the cluster count and row size as little-endian 32-bit integers,
    /// then the rows.
    public var lumpBytes: [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(Self.headerSize + rows.count)
        for value in [UInt32(truncatingIfNeeded: clusterCount), UInt32(truncatingIfNeeded: clusterBytes)] {
            for shift in stride(from: 0, to: 32, by: 8) { bytes.append(UInt8(truncatingIfNeeded: value >> shift)) }
        }
        return bytes + rows
    }
}

extension VisPortalGraph {
    /// Returns a cluster's row: the clusters its portals can see, and itself (`ClusterMerge`).
    ///
    /// The portal rows of the cluster's portals are ORed together with the portals themselves, and each portal
    /// in the result marks the cluster it leads into (`LeafVectorFromPortalVector`).
    ///
    /// - Parameters:
    ///   - cluster: The cluster.
    ///   - portalVis: Every portal's final `portalvis` row.
    /// - Returns: The row of ``ClusterVisibility/rowBytes(clusterCount:)`` bytes.
    func clusterRow(_ cluster: Int, portalVis: [[UInt64]]) -> [UInt8] {
        var vector = [UInt64](repeating: 0, count: words)
        for portal in clusterPortals[cluster] {
            for word in 0..<words { vector[word] |= portalVis[portal][word] }
            PortalBits.set(&vector, portal)
        }
        var row = [UInt8](repeating: 0, count: ClusterVisibility.rowBytes(clusterCount: clusterPortals.count))
        row[cluster >> 3] |= 1 << UInt8(cluster & 7)
        for word in 0..<words {
            var bits = vector[word]
            while bits != 0 {
                let leaf = portals[word * 64 + bits.trailingZeroBitCount].leaf
                bits &= bits - 1
                row[leaf >> 3] |= 1 << UInt8(leaf & 7)
            }
        }
        return row
    }
}
