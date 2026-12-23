// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/fakkcompat/fc_commands.cpp` `TikiDump_f` and `fc_tiki.cpp` `DescribeModel`
import Foundation
import RadiantFoundation
import RadiantModels
import RadiantTestSupport
import Testing

/// T5.3: every retail TIKI model loaded and described as the reference's `tikidump` describes it.
@Suite("TIKI queries", .tags(.retailData))
struct TikiQueryTests {
    /// Returns the game paths `tikidump` lists: every `.tik` under `models`, at any depth, in any pak, each once
    /// whatever its case, in lower case as the file system holds pak names, sorted with `Q_stricmp`.
    private static func modelNames(in data: RetailAssets) -> [String] {
        var seen: Set<String> = []
        let names = data.entries(withExtension: "tik").map(\.name.lowercasedASCII)
            .filter { $0.hasPrefix("models/") && seen.insert($0).inserted }
        return names.sorted { $0.compareIgnoringCase($1) == .orderedAscending }
    }

    /// Returns a mismatch's first differing lines, each with the model it belongs to.
    private static func firstDifferences(_ actual: [String], _ expected: [String], count: Int = 5) -> [String] {
        var model = ""
        var found: [String] = []
        for index in 0..<max(actual.count, expected.count) where found.count < count {
            let mine = index < actual.count ? actual[index] : "(none)"
            let theirs = index < expected.count ? expected[index] : "(none)"
            if !theirs.hasPrefix(" ") { model = String(theirs.prefix { $0 != " " }) }
            guard mine != theirs else { continue }
            found.append("line \(index + 1) of \(model):\n  reference \(theirs)\n  port      \(mine)")
        }
        return found
    }

    @Test("tikidump over every retail model prints the reference's lines", RetailData.enabled)
    func everyRetailModel() async throws {
        let data = try RetailAssets()
        let expected = try ReportFixture(named: "tiki-queries.txt").lines
        let (lines, refused) = await TikiModel.dump(named: Self.modelNames(in: data)) { data.contents(atPath: $0) }
        #expect(refused == [])
        #expect(lines.count == expected.count)
        let differences = Self.firstDifferences(lines, expected)
        #expect(differences.isEmpty, "\(differences.joined(separator: "\n"))")
    }

    @Test("Loading models at once gives what loading them one after another gives", RetailData.enabled)
    func parallelEqualsSerial() async throws {
        let data = try RetailAssets()
        let names = Array(Self.modelNames(in: data).prefix(64))
        let parallel = await TikiModel.loadAll(named: names) { data.contents(atPath: $0) }
        let serial = await TikiModel.loadAll(named: names, isParallel: false) { data.contents(atPath: $0) }
        // Compared as text: some retail .tan frames hold NaN deltas (arc_canopy1.tik's), which `==` never equals.
        let differing = names.indices.filter { "\(parallel[$0] as Any)" != "\(serial[$0] as Any)" }
        #expect(parallel.count == names.count)
        #expect(differing.map { names[$0] } == [])
    }
}
