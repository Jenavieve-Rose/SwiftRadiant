// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the TC.2 checks of the map compiler plan, against Ritual's own BSP files

import RadiantBSP
import RadiantTestSupport
import Testing

@testable import RadiantMap
@testable import RadiantTech3Compiler

/// The BSP stage against `swamp1.bsp` and `homes2evil.bsp`, built by Ritual from the sources in the archive.
@Suite("The BSP stage against Ritual's own files", MapSources.enabled)
struct GeometryOracleTests {
    /// A retail file and the sources it is checked against.
    struct Oracle: Sendable, CustomTestStringConvertible {
        /// The source the geometry is compiled from.
        let source: String
        /// The source the entities are compiled from.
        ///
        /// `swamp1.bak` holds `swamp1.bsp`'s brushes but not quite its entities; the 2023 re-save `swamp1.map`
        /// holds those.
        let entitySource: String
        /// The retail file.
        let oracle: String
        /// The file's name, as the test's label.
        var testDescription: String { oracle }
    }

    /// The entities known to differ, as sorted `key=value` lines: those only the compile has, then those only
    /// Ritual's file has.
    ///
    /// No archive source holds retail `swamp1.bsp`'s entities: `swamp1.map` is `swamp1.bak` with the worldspawn
    /// keys reordered, both have three `ammo_sling_gas` the retail file lacks, and the retail file has an
    /// `Animal_Flies` and the `script_origin` `flies_parent` neither has. Nothing else may differ.
    static let entityDrift: [String: (ours: [String], oracle: [String])] = [
        "swamp1.bsp": (
            [
                "classname=ammo_sling_gas model=ammo_gasplant.tik origin=-2375.59 -5125.42 667.26 scale=1.0",
                "classname=ammo_sling_gas model=ammo_gasplant.tik origin=-2391.59 -5045.42 667.26 scale=1.0",
                "classname=ammo_sling_gas model=ammo_gasplant.tik origin=-2407.59 -4997.42 667.26 scale=1.0",
            ],
            [
                "classname=Animal_Flies model=fx_flies.tik origin=-2687.18 -2943.20 960.75 scale=1.0 targetname=flies1",
                "classname=script_origin origin=-2816 -2944 960 targetname=flies_parent",
            ]
        )
    ]

    /// The world primitives, by their place in the source's worldspawn, that Ritual's file was built without.
    ///
    /// `swamp1.bak` was saved on 30 July 2000, a day after `swamp1.bsp`, and its worldspawn's first two brushes
    /// are player clips (`common/clip` at -5004, -3875, 870 and -5008, -3512, 912) that no brush of the retail
    /// file has the planes of: it has 18 player-clip brushes to the source's 20, and every other brush pairs
    /// with the compile's by index once these two are left out.
    static let droppedPrimitives: [String: Set<Int>] = ["swamp1/swamp1.bak": [0, 1]]

    /// The surfaces whose lightmap coordinates Ritual's compiler never set: two `adjustable_volumetric` patches
    /// with no lightmap, whose coordinates are leftover memory (`2.28e11`, `-1.29e-9`, ...) and differ again
    /// in Ritual's own compile of `homes2evil.map`.
    static let unsetLightmapCoordinates: [String: Set<Int>] = ["homes2evil.bsp": [8163, 8164]]

    /// The sources and the retail files built from them.
    static let oracles = [
        Oracle(source: "swamp1/swamp1.bak", entitySource: "swamp1/swamp1.map", oracle: "swamp1.bsp"),
        Oracle(
            source: "homes2evil/homes2evil.map", entitySource: "homes2evil/homes2evil.map", oracle: "homes2evil.bsp"),
    ]

    @Test(
        "A compile matches Ritual's file in entities, lumps, shaders, brushes, models, counts and traces",
        .tags(.long), LongTests.enabled, arguments: oracles)
    func matches(oracle: Oracle) throws {
        guard let oracleBytes = MapSources.bytes(at: oracle.oracle), let shaders = try GeometryTestData.shaders(),
            let result = try Self.compile(oracle.source, shaders: shaders)
        else { return }
        let retail = try BSPMap(bytes: oracleBytes, name: oracle.oracle)
        let comparison = OracleComparison(
            ours: try GeometryTestData.loaded(result.bsp, name: oracle.source), oracle: retail)
        var entities = comparison.entityDifference
        if oracle.entitySource != oracle.source, let other = try Self.compile(oracle.entitySource, shaders: shaders) {
            let ours = try GeometryTestData.loaded(other.bsp, name: oracle.entitySource)
            entities = OracleComparison(ours: ours, oracle: retail).entityDifference
        }
        let drift = Self.entityDrift[oracle.oracle] ?? ([], [])
        #expect(entities.ours == drift.ours, "\(entities.ours.prefix(4))")
        #expect(entities.oracle == drift.oracle, "\(entities.oracle.prefix(4))")
        #expect(OracleComparison.filledLumps(comparison.ours) == OracleComparison.filledLumps(comparison.oracle))
        let names = comparison.shaderNames
        #expect(
            names.ours == names.oracle,
            "\(names.ours.subtracting(names.oracle)) | \(names.oracle.subtracting(names.ours))")
        // The shader lump is Ritual's record for record: each brush's record before its sides', a `detail`
        // entity's faces with their sides' detail records, the baked models' shaders after the world's faces.
        let firstOther = zip(comparison.ours.shaders, comparison.oracle.shaders).enumerated()
            .first { $0.element.0 != $0.element.1 }?.offset
        #expect(comparison.ours.shaders == comparison.oracle.shaders, "shader record \(firstOther ?? -1) differs")
        let brushes = comparison.matchingBrushes
        #expect(brushes == comparison.oracle.brushes.count, "\(brushes) of \(comparison.oracle.brushes.count)")
        #expect(comparison.ours.brushes.count == comparison.oracle.brushes.count)
        #expect(comparison.ours.models.count == comparison.oracle.models.count)
        // Every model's bounds are Ritual's to the bit; `swamp1.bsp` model 49's maxs.y came right once bevels
        // of moved brushes got windings, which the bounds take in.
        for (model, difference) in comparison.boundsDifferences.enumerated() {
            #expect(difference == 0, "model \(model) bounds off by \(difference)")
        }
        Self.expectSurfaces(comparison, oracle: oracle.oracle)
        Self.expectWholeLumps(result.bsp.bytes(), oracleBytes, oracle: oracle.oracle)
        #expect(comparison.ours.planes == comparison.oracle.planes)
        #expect(comparison.ours.nodes == comparison.oracle.nodes)
        #expect(comparison.ours.leafBrushes == comparison.oracle.leafBrushes)
        #expect(comparison.otherLeafs.isEmpty, "\(comparison.otherLeafs.prefix(8))")
        let traces = 100_000
        let agreeing = try comparison.agreeingTraces(count: traces, seed: 0x5EED)
        #expect(agreeing == traces, "\(agreeing) of \(traces) traces agree")
        print(
            "TC.2 \(oracle.oracle): traces \(agreeing)/\(traces), brushes \(brushes)/\(comparison.oracle.brushes.count), "
                + "models off \(comparison.modelsWithOtherBounds), entities \(entities.ours.count)/"
                + "\(entities.oracle.count) unmatched, counts "
                + comparison.counts.map { "\($0.name) \($0.ours)/\($0.oracle)" }.joined(separator: ", "))
    }

    /// Checks the counts, surfaces and leaf surface lists against Ritual's, the baked static models included.
    ///
    /// - Parameters:
    ///   - comparison: The comparison.
    ///   - oracle: The retail file's name.
    static func expectSurfaces(_ comparison: OracleComparison, oracle: String) {
        for count in comparison.counts {
            #expect(count.ours == count.oracle, "\(count.name): \(count.ours) against \(count.oracle)")
        }
        #expect(comparison.surfacesWithOtherGeometry.isEmpty, "\(comparison.surfacesWithOtherGeometry.prefix(8))")
        let lightmaps = comparison.surfacesWithOtherLightmaps(unset: Self.unsetLightmapCoordinates[oracle] ?? [])
        #expect(lightmaps.isEmpty, "\(lightmaps.count) lightmaps differ: \(lightmaps.prefix(8))")
        #expect(comparison.leafsWithOtherSurfaces.isEmpty, "\(comparison.leafsWithOtherSurfaces.prefix(8))")
        let drift = comparison.vertexDrift
        #expect(drift.st == 0, "\(drift.st) vertices with other texture coordinates")
        #expect(drift.normal == 0, "\(drift.normal) vertices with another normal")
    }

    /// Compiles a source from the archive, with no leak.
    ///
    /// - Parameters:
    ///   - source: The source's path in the archive.
    ///   - shaders: The shaders.
    /// - Returns: The compile, or `nil` without the archive.
    /// - Throws: `MalformedDataError` when the source does not parse or compile.
    static func compile(_ source: String, shaders: GeometryShaders) throws -> GeometryResult? {
        guard let bytes = MapSources.bytes(at: source) else { return nil }
        var document = try MapDocument(bytes: bytes, file: source)
        if let dropped = droppedPrimitives[source], !document.entities.isEmpty {
            document.entities[0].primitives = document.entities[0].primitives.enumerated()
                .filter { !dropped.contains($0.offset) }.map(\.element)
        }
        let result = try GeometryCompiler(document: document, shaders: shaders).compile()
        #expect(result.leak == nil, "\(source) leaks")
        return result
    }
}
