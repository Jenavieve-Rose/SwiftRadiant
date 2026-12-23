// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantBSP

/// Checks that a map decodes as the reference does (T3.1) and ports the reference's reader checks.
@Suite("BSP map")
struct BSPMapTests {
    @Test("A valid sample map decodes every lump")
    func sampleDecodes() throws {
        let map = try BSPMap(bytes: BSPSampleMap().bytes, name: BSPSampleMap.name)
        #expect(map.shaders.first?.name == "textures/test/wall")
        #expect(map.shaders.first?.surfaceFlags == [.sky])
        #expect(map.shaders.first?.contentFlags == [.solid])
        #expect(map.shaders.first?.subdivisions == 7)
        #expect(map.fogs.first?.shader == "textures/test/fog")
        #expect(map.surfaces.first?.kind == .planar)
        #expect(map.planes.first?.distance == 5)
        #expect(map.visibility.clusterCount == 1)
        #expect(map.visibility.bits == [0xFF])
        #expect(map.entities.contains("worldspawn"))
        #expect(!map.entities.contains("\u{0}"))
        #expect(map.areaCount == 1)
        #expect(map.lightmapCount == 0)
        #expect(map.entLights.count == 1 && map.lightDefs.count == 1)
    }

    @Test("A map with no leaf areas has none")
    func noAreas() throws {
        let sample = BSPSampleMap().patching(.leafs, at: 4, to: -1)
        #expect(try BSPMap(bytes: sample.bytes, name: BSPSampleMap.name).areaCount == 0)
    }

    @Test("Flags keep bits that have no name")
    func flagsKeepUnnamedBits() {
        #expect(ContentFlags(rawValue: 0x8000_0000) == .noDrop)
        #expect(SurfaceFlags(rawValue: 0x200).rawValue == 0x200)
        #expect(SurfaceFlags.typeMask.contains(.typeRock))
    }

    @Test(
        "Every retail map decodes and its counts equal the reference's census", .tags(.retailData),
        RetailData.enabled)
    func retailCensus() throws {
        let assets = try RetailAssets()
        var lines: [String: String] = [:]
        for entry in assets.entries(withExtension: "bsp") {
            let map = try BSPMap(bytes: try assets.contents(of: entry), name: entry.name)
            #expect(map.entities.contains("worldspawn"), "\(entry.name)")
            lines[entry.name.lowercasedASCII] = Self.censusLine(of: map, path: entry.name.lowercasedASCII)
        }
        #expect(lines.count == 49)
        let differences = try ReportFixture(named: "bsp-census.txt").differences(from: Array(lines.values))
        #expect(differences.isEmpty, "\(differences.joined(separator: "\n"))")
    }

    /// Prints a map's counts as the reference's `fakkassets bsp` does.
    ///
    /// - Parameters:
    ///   - map: The decoded map.
    ///   - path: The lower-case path.
    /// - Returns: The line.
    static func censusLine(of map: BSPMap, path: String) -> String {
        var line = "\(path) shaders \(map.shaders.count) planes \(map.planes.count)"
        line += " lightmaps \(map.lightmapCount) surfaces \(map.surfaces.count) verts \(map.drawVerts.count)"
        line += " indexes \(map.drawIndexes.count) leafbrushes \(map.leafBrushes.count)"
        line += " leafsurfaces \(map.leafSurfaces.count) leafs \(map.leafs.count) nodes \(map.nodes.count)"
        line += " brushsides \(map.brushSides.count) brushes \(map.brushes.count) fogs \(map.fogs.count)"
        line += " models \(map.models.count) entities \(map.entities.gameBytes.count)"
        line += " clusters \(map.visibility.clusterCount) clusterbytes \(map.visibility.clusterBytes)"
        line += " lightgrid \(map.lightGrid.count) entlights \(map.entLights.count)"
        line += " entlightsvis \(map.entLightsVis.count) lightdefs \(map.lightDefs.count) areas \(map.areaCount)"
        let kinds = Dictionary(grouping: map.surfaces, by: { $0.kind.rawValue })
        for raw in kinds.keys.sorted() { line += " type\(raw) \(kinds[raw]?.count ?? 0)" }
        return line
    }
}
