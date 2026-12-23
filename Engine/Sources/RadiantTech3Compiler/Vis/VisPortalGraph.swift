// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: vportal_t, leaf_t and LoadPortals, id's q3map/vis.h and q3map/vis.c

/// One side of a portal: the way from one cluster into its neighbour (`vportal_t`).
struct VisPortal: Sendable {
    /// The polygon, wound so that its plane faces back into the cluster it leaves.
    var winding: VisWinding

    /// The portal's plane, its normal pointing into the neighbour (`plane`).
    var plane: VisPlane

    /// The cluster the portal leads into (`leaf`).
    var leaf: Int

    /// The centre of a sphere around the polygon, for quick tests (`origin`).
    var origin: SIMD3<Float>

    /// The radius of that sphere (`radius`).
    var radius: Float

    /// Creates a one-way portal and its bounding sphere (`SetPortalSphere`).
    ///
    /// - Parameters:
    ///   - winding: The polygon.
    ///   - plane: The plane facing into the neighbour.
    ///   - leaf: The neighbour.
    init(winding: VisWinding, plane: VisPlane, leaf: Int) {
        self.winding = winding
        self.plane = plane
        self.leaf = leaf
        (origin, radius) = winding.sphere
    }
}

/// The clusters and one-way portals the visibility stage flows through (`portals`, `leafs`).
struct VisPortalGraph: Sendable {
    /// The one-way portals, two for each portal of the file: the forward one at `2i`, the backward at `2i + 1`.
    let portals: [VisPortal]

    /// For each cluster, the one-way portals leading out of it, in the order the file adds them.
    let clusterPortals: [[Int]]

    /// The 64-bit words in a bit row over the one-way portals (`portallongs`).
    let words: Int

    /// Builds the graph as `LoadPortals` does.
    ///
    /// Each file portal becomes a forward portal, kept as written and leading from its first cluster to its
    /// second, and a backward one, its points reversed, leading back.
    ///
    /// - Parameter file: The portal file, already validated.
    init(file: PortalFile) {
        var portals: [VisPortal] = []
        var clusterPortals = [[Int]](repeating: [], count: file.clusterCount)
        for portal in file.portals {
            let winding = VisWinding(portal.points)
            let plane = winding.plane
            clusterPortals[portal.frontCluster].append(portals.count)
            portals.append(VisPortal(winding: winding, plane: plane.flipped, leaf: portal.backCluster))
            clusterPortals[portal.backCluster].append(portals.count)
            portals.append(VisPortal(winding: winding.reversed, plane: plane, leaf: portal.frontCluster))
        }
        self.portals = portals
        self.clusterPortals = clusterPortals
        words = (portals.count + 63) / 64
    }
}

/// Bit rows over the one-way portals, 64 to a word, bit `i` of word `n` standing for portal `64n + i`; in
/// memory this is q3map's byte layout (`portal >> 3`, `1 << (portal & 7)`) on a little-endian machine.
enum PortalBits {
    /// Returns `true` if a portal's bit is set; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - row: The bits.
    ///   - portal: The portal.
    ///   - offset: The index of the row's first word.
    /// - Returns: Whether the bit is set.
    @inline(__always)
    static func test(_ row: [UInt64], _ portal: Int, offset: Int = 0) -> Bool {
        row[offset + (portal >> 6)] & (1 << UInt64(portal & 63)) != 0
    }

    /// Sets a portal's bit.
    ///
    /// - Parameters:
    ///   - row: The bits.
    ///   - portal: The portal.
    @inline(__always)
    static func set(_ row: inout [UInt64], _ portal: Int) {
        row[portal >> 6] |= 1 << UInt64(portal & 63)
    }

    /// Returns the number of bits set (`CountBits`).
    ///
    /// - Parameter row: The bits.
    /// - Returns: The count.
    static func count(_ row: [UInt64]) -> Int {
        row.reduce(0) { $0 + $1.nonzeroBitCount }
    }
}
