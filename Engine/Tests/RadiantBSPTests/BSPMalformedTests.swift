// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantBSP

/// Malformed maps are refused with the file, the lump and the byte offset named (T3.2).
@Suite("BSP malformed maps")
struct BSPMalformedTests {
    private let sample = BSPSampleMap()

    /// Decodes bytes and returns the error, or `nil` if they decode.
    private func failure(_ bytes: [UInt8]) -> MalformedDataError? {
        do {
            _ = try BSPMap(bytes: bytes, name: BSPSampleMap.name)
            return nil
        } catch { return error }
    }

    /// Checks a map is refused in a lump at an offset.
    private func expect(
        _ map: BSPSampleMap, section: String, offset: Int, contains: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let described: (MalformedDataError?) -> String = { String(describing: $0) }
        let error = failure(map.bytes)
        #expect(error?.file == BSPSampleMap.name, sourceLocation: sourceLocation)
        #expect(error?.section == section, "\(described(error))", sourceLocation: sourceLocation)
        #expect(error?.offset == offset, "\(described(error))", sourceLocation: sourceLocation)
        #expect(error?.reason.contains(contains) == true, "\(described(error))", sourceLocation: sourceLocation)
    }

    @Test("A file shorter than the header is refused")
    func shortFile() {
        let error = failure([UInt8](sample.bytes.prefix(100)))
        #expect(error?.section == "header" && error?.offset == 0)
    }

    @Test("A wrong ident is refused at offset 0")
    func wrongIdent() {
        var bytes = sample.bytes
        bytes[0] = 0x49
        let error = failure(bytes)
        #expect(error?.section == "header" && error?.offset == 0 && error?.reason.contains("ident") == true)
    }

    @Test("A wrong version is refused at offset 4")
    func wrongVersion() {
        var bytes = sample.bytes
        bytes[4] = 46
        let error = failure(bytes)
        #expect(error?.section == "header" && error?.offset == 4 && error?.reason.contains("version 46") == true)
    }

    @Test("A lump past the end of the file is refused")
    func lumpPastEnd() {
        let bytes = sample.bytes
        let error = failure([UInt8](bytes.dropLast(10)))
        #expect(error?.section == "entlights" || error?.section == "lightdefs")
        #expect(error?.reason.contains("out of range") == true)
    }

    @Test("A lump whose length is not a whole number of records is refused")
    func partialRecord() {
        let map = sample.set(.planes, sample.lumps[.planes].map { $0 + [0] } ?? [])
        expect(map, section: "planes", offset: map.offset(of: .planes), contains: "not a multiple of 16")
    }

    @Test("A count over its limit is refused before anything is allocated")
    func countOverLimit() {
        let map = sample.set(.shaders, [UInt8](repeating: 0, count: 76 * (BSPLump.shaders.limit + 1)))
        expect(map, section: "shaders", offset: map.offset(of: .shaders), contains: "exceeds the limit 1024")
    }

    @Test("Lightmaps must be whole pages")
    func partialLightmapPage() {
        let map = sample.set(.lightmaps, [1, 2, 3])
        expect(map, section: "lightmaps", offset: map.offset(of: .lightmaps), contains: "128x128")
    }

    @Test("A surface that names shader 9999 is refused at its record")
    func surfaceShader() {
        let map = sample.patching(.surfaces, at: 0, to: 9999)
        expect(map, section: "surfaces", offset: map.offset(of: .surfaces), contains: "shader out of range")
    }

    @Test("Each bad cross-reference names its lump and record")
    func crossReferences() {
        let cases: [(BSPLump, Int, Int32, String)] = [
            (.surfaces, 8, 99, "unknown type 99"),
            (.surfaces, 4, 5, "fog out of range"),
            (.surfaces, 16, 5, "vertices or indexes out of range"),
            (.surfaces, 28, 3, "lightmap out of range"),
            (.surfaces, 24, 1, "vertices or indexes out of range"),
            (.leafBrushes, 0, 9, "leaf brush out of range"),
            (.leafSurfaces, 0, 9, "leaf surface out of range"),
            (.leafs, 0, 5, "cluster out of range"),
            (.leafs, 4, 300, "area out of range"),
            (.leafs, 32, 5, "surface or brush list out of range"),
            (.nodes, 0, 5, "plane out of range"),
            (.nodes, 4, 5, "child out of range"),
            (.nodes, 8, -3, "child out of range"),
            (.brushSides, 0, 5, "plane or shader out of range"),
            (.brushes, 0, 5, "sides or a shader out of range"),
            (.fogs, 64, 5, "brush out of range"),
            (.fogs, 68, 5, "visible side out of range"),
            (.models, 24, 5, "surfaces or brushes out of range"),
            (.entLights, 28, 5, "leaf out of range"),
            (.visibility, 0, 9, "visibility header"),
        ]
        for (lump, byteOffset, value, reason) in cases {
            let map = sample.patching(lump, at: byteOffset, to: value)
            let error = failure(map.bytes)
            #expect(error?.section == lump.name, "\(lump.name) \(reason): \(String(describing: error))")
            #expect(error?.reason.contains(reason) == true, "\(lump.name): \(String(describing: error))")
            #expect(error?.offset == map.offset(of: lump), "\(lump.name): \(String(describing: error))")
        }
    }

    @Test("A patch's size must match its vertex count")
    func patchSize() {
        let map = sample.patching(.surfaces, at: 8, to: 2)
        expect(map, section: "surfaces", offset: map.offset(of: .surfaces), contains: "patch size")
    }

    @Test("A map with no world model is refused")
    func noWorld() {
        expect(sample.set(.models, []), section: "models", offset: sample.offset(of: .models), contains: "no world")
    }

    @Test("An unterminated shader name is refused")
    func unterminatedName() {
        let map = sample.set(.shaders, [UInt8](repeating: 0x41, count: 76))
        expect(map, section: "shaders", offset: map.offset(of: .shaders), contains: "not terminated")
    }

    @Test("Truncating a valid map anywhere is refused")
    func truncation() {
        let bytes = sample.bytes
        for cut in [0, 100, bytes.count / 2, bytes.count - 1] {
            #expect(failure([UInt8](bytes.prefix(cut))) != nil, "accepted \(cut) bytes")
        }
    }
}
