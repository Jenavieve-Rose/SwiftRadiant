// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CalcVis and ClusterMerge, id's q3map/vis.c

import Foundation
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport
import Testing

/// TC.3: the visibility of a compile of each oracle's source, compared with retail's lump row by row.
///
/// The BSP stage gives retail's clusters, numbered as retail numbers them, so the two lumps compare bit by bit.
@Suite("Compiled visibility against retail (TC.3)", .serialized, MapSources.enabled, RetailData.enabled)
struct OracleVisibilityTests {
    /// What the comparison measured.
    struct Measure: CustomStringConvertible {
        /// The clusters.
        var clusters = 0
        /// Rows equal bit for bit.
        var equalRows = 0
        /// Cluster pairs retail sees that ours does not.
        var overCulled = 0
        /// Cluster pairs ours sees that retail does not.
        var extra = 0
        /// Cluster pairs retail sees.
        var retailPairs = 0
        /// Rows whose visible count is outside ±20% of retail's.
        var outside = 0

        var description: String {
            "rows equal \(equalRows)/\(clusters), retail pairs \(retailPairs), over-culled \(overCulled), "
                + "extra \(extra), rows outside ±20% \(outside)"
        }

        /// Compares two lumps of the same clusters.
        ///
        /// - Parameters:
        ///   - ours: Our visibility.
        ///   - retail: Retail's.
        init(_ ours: BSPVisibility, _ retail: BSPVisibility) {
            clusters = retail.clusterCount
            let width = retail.clusterBytes
            for cluster in 0..<clusters {
                let mine = ours.bits[cluster * width..<(cluster + 1) * width]
                let theirs = retail.bits[cluster * width..<(cluster + 1) * width]
                if mine.elementsEqual(theirs) { equalRows += 1 }
                var mineCount = 0
                var theirCount = 0
                for (a, b) in zip(mine, theirs) {
                    overCulled += (b & ~a).nonzeroBitCount
                    extra += (a & ~b).nonzeroBitCount
                    mineCount += a.nonzeroBitCount
                    theirCount += b.nonzeroBitCount
                }
                retailPairs += theirCount
                if Double(abs(mineCount - theirCount)) > 0.2 * Double(theirCount) { outside += 1 }
            }
        }
    }

    /// The owner's rule for TC.3, then the counts reached, pinned as upper limits.
    ///
    /// Retail can't be matched pair for pair. swamp1 was built by newq3map with threads racing, and newq3map run
    /// on one thread on the same portals differs from retail in 5 rows (clusters 104, 683, 745, 746 and 848),
    /// which hold 29 of the 32 pairs our serial flow misses; homes2evil was built by the older q3map.exe with
    /// `-farplane 3500`, which on one thread misses 49 and adds 119. So TC.3 allows 1 missed pair in 10,000 and
    /// no row outside ±20%.
    ///
    /// The limits are at the default window, 32. They come from id's C code with Ritual's far plane and the Visual
    /// C++ 6 sort order, run at window 32 (homes2evil 47 missing, 200 extra; swamp1 16 and 44). That code gave
    /// this compiler's lump byte for byte at window 48 on swamp1 and the same counts at window 64 on homes2evil
    /// (47 missing, 364 extra, cluster 1867 outside ±20% with 263 for retail's 188, the reason for 32).
    @Test(
        "At most 1 in 10,000 of the pairs retail sees are missed, and each row is within 20% of retail's count",
        .tags(.long), LongTests.enabled, arguments: [("homes2evil", 47, 200), ("swamp1", 16, 44)])
    func visibility(name: String, missing: Int, extra: Int) async throws {
        let result = try await OracleCompiles.shared.full(name)
        let ours = try OracleCompiles.loaded(result, name: name)
        let retail = try OracleCompiles.retail(name)
        try #require(ours.visibility.clusterCount == retail.visibility.clusterCount)
        try #require(ours.visibility.clusterBytes == retail.visibility.clusterBytes)
        let measure = Measure(ours.visibility, retail.visibility)
        print("\(name) TC.3: \(measure)")
        #expect(measure.overCulled * 10_000 <= measure.retailPairs)
        #expect(measure.outside == 0)
        #expect(measure.overCulled <= missing)
        #expect(measure.extra <= extra)
    }
}
