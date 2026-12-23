// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LightWorld and GridAndVertexLighting, id's q3map/light.c

import Foundation
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport
import Testing

/// TC.4: light of a compile of each oracle's source, compared with retail's texel by texel.
///
/// The compile gives the same surfaces, lightmap blocks and vertices as retail, in the same order, so texel,
/// vertex and grid point N of one file belong with N of the other.
@Suite("Compiled light against retail (TC.4)", .serialized, MapSources.enabled, RetailData.enabled)
struct OracleLightTests {
    /// The number of points of each kind held to the owner's limits.
    static let pointCount = 1000

    /// Returns the surfaces whose lightmap block or vertices aren't at the same place in both maps.
    ///
    /// - Parameters:
    ///   - ours: Our map.
    ///   - retail: The retail map.
    /// - Returns: The surfaces' indexes.
    static func misplacedSurfaces(_ ours: BSPMap, _ retail: BSPMap) -> [Int] {
        zip(ours.surfaces, retail.surfaces).enumerated().filter { _, pair in
            let (mine, theirs) = pair
            return mine.lightmap != theirs.lightmap || mine.lightmapX != theirs.lightmapX
                || mine.lightmapY != theirs.lightmapY || mine.lightmapWidth != theirs.lightmapWidth
                || mine.lightmapHeight != theirs.lightmapHeight || mine.firstVertex != theirs.firstVertex
                || mine.vertexCount != theirs.vertexCount
        }.map(\.offset)
    }

    /// Returns every vertex colour of a map, four bytes each.
    ///
    /// - Parameter map: The map.
    /// - Returns: The bytes.
    static func vertexColors(_ map: BSPMap) -> [UInt8] {
        map.drawVerts.flatMap { [$0.color.x, $0.color.y, $0.color.z, $0.color.w] }
    }

    @Test(
        "Every lightmap texel, vertex colour, grid point and sphere light of a compile is retail's",
        .tags(.long), LongTests.enabled, arguments: ["homes2evil", "swamp1"])
    func light(name: String) async throws {
        let result = try await OracleCompiles.shared.full(name)
        let ours = try OracleCompiles.loaded(result, name: name)
        let retail = try OracleCompiles.retail(name)
        try #require(ours.surfaces.count == retail.surfaces.count)
        try #require(ours.lightmaps.count == retail.lightmaps.count)
        try #require(ours.drawVerts.count == retail.drawVerts.count)
        try #require(ours.lightGrid.count == retail.lightGrid.count)
        #expect(Self.misplacedSurfaces(ours, retail).isEmpty)

        // The owner's limits for TC.4: mean at most 8 and 95th percentile at most 24, at 1,000 points.
        let texelOffsets = LightComparison.sample(LightComparison.litTexelOffsets(retail), count: Self.pointCount)
        let points = LightComparison.sample(Array(0..<(retail.lightGrid.count / 8)), count: Self.pointCount)
        #expect(LightComparison(ours.lightmaps, retail.lightmaps, offsets: texelOffsets).passes)
        #expect(LightComparison(ours.lightGrid, retail.lightGrid, offsets: points.map { $0 * 8 }).passes)
        #expect(LightComparison(ours.lightGrid, retail.lightGrid, offsets: points.map { $0 * 8 + 3 }).passes)

        // The level reached, over whole lumps.
        let texels = LightDifference(ours.lightmaps, retail.lightmaps, itemSize: 3)
        let vertices = LightDifference(Self.vertexColors(ours), Self.vertexColors(retail), itemSize: 4)
        let grid = LightDifference(ours.lightGrid, retail.lightGrid, itemSize: 8)
        print("\(name) TC.4 lightmaps \(texels), vertices \(vertices), grid \(grid)")
        #expect(texels.isExact)
        #expect(vertices.isExact)
        #expect(grid.isExact)
        #expect(ours.entLights == retail.entLights)
    }
}
