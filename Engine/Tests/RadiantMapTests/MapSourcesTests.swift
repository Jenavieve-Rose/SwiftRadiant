// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantMap

/// TC.1: every `.map` source of Ritual's tools parses, and its text round trip is equal after normalising.
@Suite("Map sources (TC.1)", MapSources.enabled)
struct MapSourcesTests {
    /// The number of `.map` files in Ritual's tools: 32 examples, `cemetery`, `cliff1`, `fakkhouse`,
    /// `homes2evil`, `oracle` and `swamp1`.
    static let mapCount = 38

    @Test("The archive holds Ritual's 38 maps")
    func census() {
        #expect(MapSources.mapPaths.count == Self.mapCount)
    }

    @Test(
        "Every map parses; writing it and reading it back gives the same document",
        arguments: MapSources.mapPaths + ["swamp1/swamp1.bak"])
    func roundTrip(path: String) throws {
        let bytes = try #require(MapSources.bytes(at: path))
        let document = try MapDocument(bytes: bytes, file: path)
        #expect(document.entities.first?.value(forKey: "classname") == "worldspawn")
        let text = MapWriter.text(of: document)
        let again = try MapDocument(bytes: Array(text.utf8), file: path)
        #expect(again == document)
        #expect(MapWriter.text(of: again) == text)
        let source = bytes
        #expect(document.patchCount == source.occurrences(of: "patchDef2"))
        // Ritual's editor numbers every entity after the world, and every brush and patch, in comments.
        #expect(document.entities.count == source.occurrences(of: "\n// entity ") + 1)
        let primitiveCount = document.entities.reduce(0) { $0 + $1.primitives.count }
        #expect(primitiveCount == source.occurrences(of: "\n// brush "))
    }

    @Test(
        "The oracle sources hold the entities, brushes and patches their comments number",
        arguments: [("homes2evil/homes2evil.map", 1316, 2941, 149), ("swamp1/swamp1.bak", 932, 1694, 75)])
    func oracleCounts(path: String, entities: Int, brushes: Int, patches: Int) throws {
        let document = try MapDocument(bytes: try #require(MapSources.bytes(at: path)), file: path)
        #expect(document.entities.count == entities)
        #expect(document.brushCount == brushes)
        #expect(document.patchCount == patches)
    }
}

extension [UInt8] {
    /// Returns how many times a text's bytes appear, not overlapping.
    ///
    /// Counted in bytes, because Swift reads a Windows line break as one character.
    ///
    /// - Parameter text: The text to count.
    /// - Returns: The count.
    fileprivate func occurrences(of text: String) -> Int {
        let pattern = Array(text.utf8)
        var count = 0
        var index = startIndex
        while index + pattern.count <= endIndex {
            if self[index..<index + pattern.count].elementsEqual(pattern) {
                count += 1
                index += pattern.count
            } else {
                index += 1
            }
        }
        return count
    }
}
