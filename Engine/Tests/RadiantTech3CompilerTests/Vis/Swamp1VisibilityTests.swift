// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantTech3Compiler

/// The vis stage on `swamp1/swamp1.prt`, against the visibility lump of `swamp1/swamp1.bsp`.
///
/// That BSP is the 2023 recompile the portal file came from: a fast vis with the worldspawn's far plane of 1800
/// (Ritual's compilers, run on this portal file, write the same lump byte for byte). The retail oracle is
/// `OracleVisibilityTests`.
@Suite("swamp1 visibility (TC.3)", MapSources.enabled)
struct Swamp1VisibilityTests {
    /// How the stage's rows compare with the BSP's.
    struct Comparison: CustomStringConvertible {
        /// Rows equal byte for byte.
        var equalRows = 0
        /// Pairs the BSP sees that the stage doesn't (over-culled).
        var missingPairs = 0
        /// Pairs the stage sees that the BSP doesn't.
        var extraPairs = 0
        /// Rows whose visible count is more than 20% from the BSP's.
        var rowsOutside20 = 0
        /// Visible pairs in the BSP and in the stage's rows.
        var bspPairs = 0
        /// Visible pairs in the stage's rows.
        var ourPairs = 0
        /// The number of rows.
        var rowCount = 0

        var description: String {
            "rows equal \(equalRows)/\(rowCount), pairs bsp \(bspPairs) ours \(ourPairs), missing \(missingPairs), "
                + "extra \(extraPairs), rows outside ±20% \(rowsOutside20)"
        }

        /// Compares the stage's rows with the BSP's.
        ///
        /// - Parameters:
        ///   - ours: The stage's visibility.
        ///   - bsp: The BSP's.
        init(_ ours: ClusterVisibility, _ bsp: BSPVisibility) {
            rowCount = ours.clusterCount
            let width = ours.clusterBytes
            for cluster in 0..<ours.clusterCount {
                let mine = ours.rows[cluster * width..<(cluster + 1) * width]
                let theirs = bsp.bits[cluster * width..<(cluster + 1) * width]
                if mine.elementsEqual(theirs) { equalRows += 1 }
                var mineCount = 0
                var theirCount = 0
                for (a, b) in zip(mine, theirs) {
                    missingPairs += (b & ~a).nonzeroBitCount
                    extraPairs += (a & ~b).nonzeroBitCount
                    mineCount += a.nonzeroBitCount
                    theirCount += b.nonzeroBitCount
                }
                bspPairs += theirCount
                ourPairs += mineCount
                if Double(abs(mineCount - theirCount)) > 0.2 * Double(theirCount) { rowsOutside20 += 1 }
            }
        }
    }

    /// Reads the portal file and the BSP's visibility.
    ///
    /// - Returns: Both.
    /// - Throws: When a file is missing or bad.
    func load() throws -> (PortalFile, BSPVisibility) {
        let prt = try #require(MapSources.bytes(at: "swamp1/swamp1.prt"))
        let bsp = try #require(MapSources.bytes(at: "swamp1/swamp1.bsp"))
        let portals = try PortalFile(bytes: prt, file: "swamp1.prt")
        let map = try BSPMap(bytes: bsp, name: "swamp1.bsp")
        return (portals, map.visibility)
    }

    @Test("The portal file reads, has the BSP's clusters, and its text reads back the same")
    func reads() throws {
        let (portals, bsp) = try load()
        #expect(portals.clusterCount == 2039)
        #expect(portals.portals.count == 7572)
        #expect(portals.faces.count == 6332)
        #expect(bsp.clusterCount == portals.clusterCount)
        #expect(bsp.clusterBytes == ClusterVisibility.rowBytes(clusterCount: portals.clusterCount))
        // Not the same text: the file was written from double-precision windings, these are floats.
        #expect(try PortalFile(bytes: Array(portals.text.utf8), file: "again.prt") == portals)
    }

    @Test("Fast vis with the far plane gives the BSP's lump byte for byte")
    func fast() async throws {
        let (portals, bsp) = try load()
        let ours = try await VisibilityCompiler.compile(portals, options: .init(flow: .fast, farplane: 1800))
        let comparison = Comparison(ours, bsp)
        print("swamp1 fast, far plane 1800: \(comparison)")
        #expect(comparison.equalRows == comparison.rowCount)
        #expect(ours.rows == bsp.bits)
    }

    @Test("Fast vis without the far plane never over-culls the BSP")
    func fastWithoutFarplane() async throws {
        let (portals, bsp) = try load()
        let ours = try await VisibilityCompiler.compile(portals, options: .init(flow: .fast))
        #expect(Comparison(ours, bsp).missingPairs == 0)
    }

    /// The full flow on swamp1 with the far plane: a lump of the BSP's size that never sees more than fast vis.
    @Test("Full vis gives a lump of the BSP's size inside fast vis's bound", .tags(.long), LongTests.enabled)
    func full() async throws {
        let (portals, bsp) = try load()
        let clock = ContinuousClock()
        let start = clock.now
        let ours = try await VisibilityCompiler.compile(portals, options: .init(farplane: 1800))
        print("swamp1 full, far plane 1800: \(Comparison(ours, bsp)) in \(clock.now - start)")
        #expect(zip(ours.rows, bsp.bits).allSatisfy { $0 & ~$1 == 0 })
        #expect(ours.lumpBytes.count == ClusterVisibility.headerSize + bsp.bits.count)
    }
}
