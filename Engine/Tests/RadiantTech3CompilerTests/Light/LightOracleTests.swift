// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantTech3Compiler

/// TC.4: relighting Ritual's compiled oracle maps gives retail's lightmaps, vertex colours, light grids and sphere
/// lights, byte for byte.
@Suite("Light stage oracle (TC.4)", MapSources.enabled)
struct LightOracleTests {
    /// The light options each oracle map was compiled with: the defaults, but swamp1 without extra sampling
    /// (Ritual lit it without `-extra`).
    ///
    /// - Parameter name: The map's name.
    /// - Returns: The options.
    static func options(_ name: String) -> LightOptions {
        var options = LightOptions()
        if name == "swamp1" { options.extraSampling = false }
        return options
    }

    /// Reads and relights an oracle map.
    ///
    /// - Parameter name: The map's name.
    /// - Returns: The retail map and the relit result.
    /// - Throws: When the map is missing or malformed.
    static func relight(_ name: String) async throws -> (BSPMap, LightResult) {
        let bytes = try #require(MapSources.bytes(at: "\(name).bsp"))
        let map = try BSPMap(bytes: bytes, name: name)
        let start = ContinuousClock.now
        let result = try await MapLighter.light(try LightInput(map: map), options: options(name))
        print("\(name): relit in \(ContinuousClock.now - start)")
        if let folder = ProcessInfo.processInfo.environment["SWIFTRADIANT_LIGHT_DUMP"] {
            // Diagnostics only: the relit lumps, for comparing with retail outside the tests.
            let colors = result.vertexColors.flatMap { [$0.x, $0.y, $0.z, $0.w] }
            for (suffix, bytes) in [("lightmaps", result.lightmaps), ("grid", result.lightGrid), ("colors", colors)] {
                try Data(bytes).write(to: URL(filePath: folder).appending(path: "\(name).\(suffix)"))
            }
        }
        return (map, result)
    }

    @Test(
        "Relit lightmaps, vertex colours and grids equal retail's byte for byte", .tags(.long), LongTests.enabled,
        arguments: ["swamp1", "homes2evil"])
    func matchesRetail(name: String) async throws {
        let (map, result) = try await Self.relight(name)
        let texels = LightDifference(result.lightmaps, map.lightmaps, itemSize: 3)
        let bytes = { (colors: [SIMD4<UInt8>]) in colors.flatMap { [$0.x, $0.y, $0.z, $0.w] } }
        let vertices = LightDifference(bytes(result.vertexColors), bytes(map.drawVerts.map(\.color)), itemSize: 4)
        let grid = LightDifference(result.lightGrid, map.lightGrid, itemSize: 8)
        print("\(name) lightmaps \(texels), vertices \(vertices), grid \(grid)")
        #expect(texels.isExact && vertices.isExact && grid.isExact)
        #expect(result.mismatchedPatches == 0)
    }

    @Test(
        "Sphere lights equal retail's entity light lump", .tags(.long), LongTests.enabled,
        arguments: ["swamp1", "homes2evil"])
    func sphereLights(name: String) async throws {
        let bytes = try #require(MapSources.bytes(at: "\(name).bsp"))
        let map = try BSPMap(bytes: bytes, name: name)
        let stage = LightStage(input: try LightInput(map: map), options: Self.options(name))
        let ours = stage.sphereLights()
        try #require(ours.count == map.entLights.count)
        let differing = zip(ours, map.entLights).filter { mine, theirs in
            mine.origin != theirs.origin || mine.color != theirs.color || mine.intensity != theirs.intensity
                || mine.leaf != theirs.leaf || mine.needsTrace != theirs.needsTrace
                || mine.isSpotLight != theirs.isSpotLight || mine.spotDirection != theirs.spotDirection
                || mine.spotRadiusByDistance != theirs.spotRadiusByDistance
        }
        print("\(name) entLights: \(differing.count) of \(ours.count) differ")
        #expect(differing.isEmpty)
        let visibility = stage.sphereLightVisibility(ours)
        if let folder = ProcessInfo.processInfo.environment["SWIFTRADIANT_LIGHT_DUMP"] {
            try Data(visibility).write(to: URL(filePath: folder).appending(path: "\(name).vis"))
        }
        let match = Self.matchingLeafLists(visibility, map.entLightsVis)
        print("\(name) entLightsVis: \(match.equal) of \(match.total) leaf lists equal")
        #expect(match.total == map.leafs.count)
        #expect(match.equal == match.total)
    }

    @Test("Lighting in parallel gives the same bytes as lighting on one worker", .tags(.long), LongTests.enabled)
    func parallelMatchesSerial() async throws {
        let bytes = try #require(MapSources.bytes(at: "swamp1.bsp"))
        let input = try LightInput(map: try BSPMap(bytes: bytes, name: "swamp1"))
        var serial = Self.options("swamp1")
        serial.workerCount = 1
        let one = try await MapLighter.light(input, options: serial)
        let many = try await MapLighter.light(input, options: Self.options("swamp1"))
        #expect(one == many)
    }

    /// Splits two entity light visibility lumps into their per-leaf lists and counts the equal ones.
    ///
    /// - Parameters:
    ///   - ours: The relit lump.
    ///   - theirs: Retail's lump.
    /// - Returns: The number of equal lists and the number of lists in retail's lump.
    static func matchingLeafLists(_ ours: [UInt8], _ theirs: [UInt8]) -> (equal: Int, total: Int) {
        func lists(_ bytes: [UInt8]) -> [[Int32]] {
            var result: [[Int32]] = []
            var current: [Int32] = []
            for offset in stride(from: 0, to: bytes.count - 3, by: 4) {
                let value = Int32(
                    bitPattern:
                        UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2]) << 16
                        | UInt32(bytes[offset + 3]) << 24)
                if value == -1 {
                    result.append(current)
                    current = []
                } else {
                    current.append(value)
                }
            }
            return result
        }
        let mine = lists(ours)
        let retail = lists(theirs)
        let equal = zip(mine, retail).filter { $0 == $1 }.count
        return (equal, retail.count)
    }
}
