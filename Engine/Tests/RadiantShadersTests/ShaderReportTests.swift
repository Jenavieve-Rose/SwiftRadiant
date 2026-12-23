// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantBSP
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantShaders

/// T3.3: the shader report for the retail data, compared with the reference's.
///
/// Follows: `testEveryRetailScriptParsesAndEveryMapShaderResolves` in the reference's `ShaderTests.cpp`.
@Suite("Shader report")
struct ShaderReportTests {
    /// The report's lines that the parts built so far can produce, and the library behind them.
    private struct Report {
        /// The lines.
        var lines: [String] = []

        /// The number of `.shader` entries read in every archive.
        var entryCount = 0

        /// The number of shaders by name.
        var shaderCount = 0

        /// The number of maps whose shaders and fogs were checked.
        var mapCount = 0
    }

    /// Builds the report lines for the scripts, unknown words, missing images and duplicates.
    ///
    /// - Parameter assets: The retail data.
    /// - Returns: The report.
    /// - Throws: ``MalformedDataError`` when a script doesn't parse.
    private func buildReport(from assets: RetailAssets) throws -> Report {
        var report = Report()
        var scripts: Set<String> = []
        for entry in assets.entries(withExtension: "shader") {
            _ = try ShaderFile(contents: try assets.contents(of: entry), file: entry.name)
            scripts.insert(entry.name.lowercasedASCII)
            report.entryCount += 1
        }
        let ordered = scripts.sorted { $0.gameBytes.lexicographicallyPrecedes($1.gameBytes) }
        let library = try ShaderLibrary(scripts: ordered, rule: .first) { assets.contents(atPath: $0) }
        report.shaderCount = library.byName.count
        var lines = Set(library.unknown.map { "unknown \($0.file):\($0.line) \($0.message)" })
        for (entry, shaders, fogs) in try mapShaders(in: assets) {
            for shader in shaders where !library.resolves(shader, exists: assets.exists) {
                lines.insert("unresolved '\(shader)' <- \(entry.name)")
            }
            for fog in fogs where !library.resolves(fog, exists: assets.exists) {
                lines.insert("unresolved fog '\(fog)' <- \(entry.name)")
            }
            report.mapCount += 1
        }
        // The shaders TIKI surfaces name (`unresolved model shader '…' <- models/….tik`) need the TIKI parser,
        // which is in RadiantModels: its `ModelShaderReportTests` (T3.3b) checks those lines against the same fixture.
        for definition in library.byName.values {
            for texture in definition.stages.flatMap(\.textures)
            where TextureReference.resolve(texture, exists: assets.exists) == nil {
                lines.insert("missing image \(texture) <- \(definition.file) \(definition.name)")
            }
        }
        lines.insert("duplicate definitions: \(library.duplicates.count)")
        report.lines = lines.sorted()
        return report
    }

    /// Decodes every map at once (D18) and returns the shaders and fog shaders each names, in the maps' order.
    ///
    /// - Parameter assets: The retail data.
    /// - Returns: Each map's entry, its shaders' names and its fogs' shaders.
    /// - Throws: ``MalformedDataError`` for the first map, in order, that doesn't decode.
    private func mapShaders(
        in assets: RetailAssets
    ) throws -> [(entry: RetailAssets.Entry, shaders: [String], fogs: [String])] {
        let entries = assets.entries(withExtension: "bsp")
        let decoded = ParallelStage.mapNow(entries, isParallel: true) { entry in
            Result { () throws(MalformedDataError) in
                let map = try BSPMap(bytes: assets.contents(of: entry), name: entry.name)
                return (map.shaders.map(\.name), map.fogs.map(\.shader))
            }
        }
        return try zip(entries, decoded).map { entry, result in
            let (shaders, fogs) = try result.get()
            return (entry, shaders, fogs)
        }
    }

    /// Whether a difference concerns a part of the report that only RadiantModels can build.
    ///
    /// - Parameter difference: A line of ``ReportFixture/differences(from:)``.
    /// - Returns: `true` for lines from TIKI models, which RadiantModelsTests' `ModelShaderReportTests` checks.
    private func isDeferred(_ difference: String) -> Bool {
        difference.hasPrefix("- unresolved model shader")
    }

    @Test("The retail shader report matches the reference's", .tags(.retailData), RetailData.enabled)
    func retailShaderReport() throws {
        let assets = try RetailAssets()
        let report = try buildReport(from: assets)
        #expect(report.entryCount == 63)
        #expect(report.shaderCount == 1590)
        #expect(report.mapCount == 49)
        let fixture = try ReportFixture(named: "shader-report.txt")
        let differences = fixture.differences(from: report.lines).filter { !isDeferred($0) }
        #expect(differences == [])
    }
}
