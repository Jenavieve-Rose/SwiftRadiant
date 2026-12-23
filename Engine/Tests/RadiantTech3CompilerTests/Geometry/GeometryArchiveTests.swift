// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the TC.2 archive check of the map compiler plan

import RadiantTestSupport
import Testing

@testable import RadiantMap
@testable import RadiantTech3Compiler

/// The BSP stage over every map source in the archive.
@Suite("The BSP stage over the archive's map sources", MapSources.enabled)
struct GeometryArchiveTests {
    /// The sources that leak, with the entity the flood reached: Ritual's files for them are not sealed either.
    static let knownLeaks: Set<String> = []

    @Test(
        "Every archive map compiles, sealed unless it is a known leak", .tags(.long), LongTests.enabled,
        arguments: MapSources.mapPaths)
    func compiles(path: String) throws {
        guard let bytes = MapSources.bytes(at: path), let shaders = try GeometryTestData.shaders() else { return }
        let clock = ContinuousClock()
        let start = clock.now
        let document = try MapDocument(bytes: bytes, file: path)
        let result = try GeometryCompiler(document: document, shaders: shaders).compile()
        let took = clock.now - start
        #expect(result.bsp.models.count >= 1)
        #expect((result.leak == nil) != Self.knownLeaks.contains(path), "leak trail \(result.leak?.count ?? 0)")
        print(
            "ARCHIVE \(path): \(took), leak \(result.leak.map { "\($0.count) points to \($0.last ?? .zero)" } ?? "none"), "
                + "surfaces \(result.bsp.surfaces.count), leafs \(result.bsp.leafs.count), "
                + "models \(result.bsp.models.count)")
    }
}
