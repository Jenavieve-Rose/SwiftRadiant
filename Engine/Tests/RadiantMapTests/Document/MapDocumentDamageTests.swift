// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantMap

/// Damaged maps: each gives an error that names its line or a map that is saved as it is, and none crashes (T2.5).
@Suite("Damaged map documents")
struct MapDocumentDamageTests {
    /// Reads damaged bytes and checks what comes of it.
    ///
    /// - Parameter bytes: The bytes.
    /// - Returns: `true` if they were refused.
    private func isRefused(_ bytes: [UInt8]) -> Bool {
        do {
            let document = try MapDocument(bytes: bytes, file: "damaged.map", dialect: .everything)
            #expect(document.bytes == bytes)
            return false
        } catch {
            let lines = bytes.count { $0 == UInt8(ascii: "\n") } + 1
            #expect(error.section.hasPrefix("line "))
            #expect((1...lines).contains(Int(error.section.dropFirst(5)) ?? 0))
            return true
        }
    }

    @Test("Every sample, cut short at every byte", arguments: MapDocumentReaderTests.samples)
    func cutShort(name: String, text: String) {
        let bytes = Array(text.utf8)
        let lastBrace = bytes.lastIndex(of: UInt8(ascii: "}")) ?? 0
        for length in 0...lastBrace {
            #expect(isRefused(Array(bytes[..<length])), "\(name) cut to \(length) bytes")
        }
    }

    @Test("Every sample, with each byte changed to each of the bytes that mean something")
    func changedBytes() {
        for (_, text) in MapDocumentReaderTests.samples {
            let bytes = Array(text.utf8)
            for index in bytes.indices {
                for byte in "\"{}()[]/;#-.9 \n\0".utf8 + [0xFF] {
                    var changed = bytes
                    changed[index] = byte
                    _ = isRefused(changed)
                }
            }
        }
    }

    @Test("Real maps cut short at a hundred places", .tags(.retailData), arguments: MapCorpus.found)
    func realMaps(corpus: MapCorpus) async throws {
        let maps = try corpus.maps().sorted { $0.bytes.count < $1.bytes.count }
        let map = maps[maps.count / 2]
        let lastBrace = map.bytes.lastIndex(of: UInt8(ascii: "}")) ?? 0
        await withTaskGroup { group in
            for step in 0..<100 {
                group.addTask { _ = isRefused(Array(map.bytes[..<(lastBrace * step / 100)])) }
            }
        }
        #expect(isRefused(Array(map.bytes[..<lastBrace])), "\(map.name)")
    }
}
