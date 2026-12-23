// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantTestSupport
import Testing

@testable import RadiantCollision

/// Checks the patch collides of retail maps against the reference's `patchdump` (design doc T4.1, patches).
@Suite("Patch collides on retail maps")
struct PatchCollideRetailTests {
    /// The maps whose every patch the fixture lists.
    static let fullMaps = ["training", "homes2evil", "swamp1", "blood", "shield", "maf208"]

    @Test(
        "T4.1 support: patch collides on 6 retail maps match the reference's patchdump", .tags(.retailData),
        RetailData.enabled)
    func sixMaps() throws {
        let fixture = try PatchDump.fixture()
        let files = try PatchDump.retailFiles()
        for name in Self.fullMaps {
            let path = "maps/\(name).bsp"
            let expected = try #require(fixture[path], "the fixture has no \(path)")
            let lines = try PatchDump.lines(for: try PatchDump.map(path, in: files), path: path)
            let mismatch = zip(expected, lines).first { $0.0 != $0.1 }
            #expect(lines.count == expected.count, "\(path)")
            #expect(mismatch == nil, "\(path): expected\n\(mismatch?.0 ?? "")\ngot\n\(mismatch?.1 ?? "")")
        }
    }

    @Test(
        "Every retail map's patch collides match the reference's patchdump summary", .tags(.retailData, .long),
        RetailData.enabled, LongTests.enabled)
    func everyMap() throws {
        let fixture = try PatchDump.fixture()
        let files = try PatchDump.retailFiles()
        #expect(fixture.count == 49)
        for (path, expected) in fixture.sorted(by: { $0.key < $1.key }) {
            let summary = try PatchDump.lines(for: try PatchDump.map(path, in: files), path: path).last
            #expect(summary == expected.last, "\(path)")
        }
    }
}
