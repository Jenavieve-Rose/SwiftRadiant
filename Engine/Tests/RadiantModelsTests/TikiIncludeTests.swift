// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantModels
import Testing

/// A5.1: include cycles are refused with a clear error, not followed until memory runs out.
@Suite("TIKI includes")
struct TikiIncludeTests {
    /// Parses a model out of in-memory files and returns the error, if any.
    private func error(of name: String, _ files: [String: String]) -> MalformedDataError? {
        do {
            _ = try TikiScript.parse(Array((files[name] ?? "").utf8), file: name) { path in
                files[path].map { Array($0.utf8) }
            }
            return nil
        } catch {
            return error
        }
    }

    @Test("A file that includes itself is refused and the error names the circle")
    func selfInclude() throws {
        let failure = try #require(error(of: "a.tik", ["a.tik": "TIKI\n$include a.tik\n"]))
        #expect(failure.reason == "include cycle: a.tik -> a.tik")
        #expect(failure.file == "a.tik")
    }

    @Test("Two files that include each other are refused, whatever the letter case or slash")
    func mutualInclude() throws {
        let files = [
            "models/a.tik": "$include models/b.tik\n",
            "models/b.tik": "$include Models\\A.tik\n",
            "Models\\A.tik": "$include models/b.tik\n",
        ]
        let failure = try #require(error(of: "models/a.tik", files))
        #expect(failure.reason.hasPrefix("include cycle: "))
        #expect(failure.reason.contains("models/b.tik"))
    }

    @Test("A file included twice, not inside itself, is not a cycle")
    func diamond() throws {
        let files = [
            "root.tik": "$include a.tik\n$include b.tik\n",
            "a.tik": "$include shared.tik\n",
            "b.tik": "$include shared.tik\n",
            "shared.tik": "setup\n{\n  scale 2\n}\n",
        ]
        #expect(error(of: "root.tik", files) == nil)
    }

    @Test("Includes nest eight deep and no deeper")
    func depthLimit() throws {
        func chain(_ depth: Int) -> [String: String] {
            var files = ["f0.tik": "$include f1.tik\n"]
            for index in 1..<depth { files["f\(index).tik"] = "$include f\(index + 1).tik\n" }
            files["f\(depth).tik"] = "setup\n{\n  scale 2\n}\n"
            return files
        }
        #expect(error(of: "f0.tik", chain(8)) == nil)
        let failure = try #require(error(of: "f0.tik", chain(9)))
        #expect(failure.reason == "includes nest deeper than 8")
    }
}
