// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantMap

/// Reading a map for editing: what is in it, and that every byte of it is kept.
@Suite("Map document reader")
struct MapDocumentReaderTests {
    /// A map with one box side as each format writes it, in the layout of the editors that wrote it.
    static let samples: [(name: String, text: String)] = [
        (
            "Quake, tabs and a comment on a face",
            "{\n\"classname\"\t\"worldspawn\"\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) {fence 0 7.13211e-013 -90 1 0.5 //TX1\n}\n}\n"
        ),
        (
            "Quake II, Windows line ends, no last line break",
            "{\r\n\"classname\" \"worldspawn\"\r\n// brush 0\r\n{\r\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) e1u1/floor1 0 0 0 1 1 1 128 300\r\n}\r\n}"
        ),
        (
            "Ritual's settings and a space at the end of a line",
            "{\n\"classname\" \"worldspawn\"\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) common/clip 0 0 0.00 1 1 0 0 0 +surfaceparm solid surfaceColor 1 0.5 0 \n}\n}\n"
        ),
        (
            "Valve 220",
            "// Game: Quake\n// Format: Valve\n// entity 0\n{\n\"mapversion\" \"220\"\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) city [ 0 -1 0 8 ] [ 0 0 -1 -4.5 ] 0 1 1\n}\n}\n"
        ),
        (
            "Brush primitives",
            "{\n{\nbrushDef\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) ( ( 0.5 0 1 ) ( 0 0.25 2 ) ) base/wall 134217728 0 0\n}\n}\n}\n"
        ),
        (
            "A patch, then terrain nobody can edit yet",
            "{\n{\n patchDef2\n {\n  base/wall\n  ( 1 2 0 0 0 )\n(\n( ( 0 0 0 0 0 ) ( 0 8 0 0 1.5 ) )\n)\n }\n}\n{\nterrainDef\n{\nTEX( a 1 ) V(\n{ 3 } )\n}\n}\n}\n"
        ),
        (
            "A key after a brush",
            "{\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) a 0 0 0 1 1\n}\n\"classname\" \"worldspawn\"\n}\n// the end"
        ),
    ]

    @Test("Every sample is written back byte for byte", arguments: samples)
    func roundTrip(name: String, text: String) throws {
        let document = try MapDocument(bytes: Array(text.utf8), file: name, dialect: .everything)
        #expect(String(gameBytes: document.bytes) == text)
    }

    /// Reads a map that holds one face.
    ///
    /// - Parameter line: The face's line.
    /// - Returns: The face.
    /// - Throws: `MalformedDataError` when the face can't be read.
    private func face(_ line: String) throws -> MapDocument.Face {
        let text = "{\n{\n\(line)\n}\n}\n"
        let document = try MapDocument(bytes: Array(text.utf8), file: "face.map", dialect: .everything)
        return try #require(document.world?.brushes.first?.faces.first)
    }

    @Test("A face's points, texture, placement and flags are read")
    func standardFace() throws {
        let face = try face("( 1 2 3 ) ( -4.5 5 6 ) ( 7 8 9e1 ) e1u1/floor 16 -8 45 0.5 2 1 128 300")
        #expect(face.points == MapPlanePoints([1, 2, 3], [-4.5, 5, 6], [7, 8, 90]))
        #expect(face.texture == "e1u1/floor")
        #expect(face.projection == .standard(MapTextureProjection(shift: [16, -8], rotation: 45, scale: [0.5, 2])))
        #expect(face.flags == MapSurfaceFlags(contents: 1, surfaceFlags: 128, value: 300))
    }

    @Test("A Valve face's axes are read")
    func valveFace() throws {
        let face = try face("( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) city [ 0 -1 0 8 ] [ 0 0 -1 -4.5 ] 30 1 2")
        let expected = MapValveProjection(
            horizontal: [0, -1, 0], vertical: [0, 0, -1], shift: [8, -4.5], rotation: 30, scale: [1, 2])
        #expect(face.projection == .valve(expected))
        #expect(face.flags == nil)
    }

    @Test("A brush primitive's matrix is read")
    func primitiveFace() throws {
        let text =
            "{\n{\nbrushDef\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) ( ( 0.5 0 1 ) ( 0 0.25 2 ) ) base/wall 0 4 0\n}\n}\n}\n"
        let document = try MapDocument(bytes: Array(text.utf8), file: "p.map", dialect: .everything)
        let face = try #require(document.world?.brushes.first?.faces.first)
        #expect(face.projection == .primitive(MapTextureMatrix(s: [0.5, 0, 1], t: [0, 0.25, 2])))
        #expect(face.texture == "base/wall")
        #expect(document.format == .brushPrimitives)
    }

    @Test("Ritual's settings are read, and words nobody knows are kept")
    func settings() throws {
        let face = try face("( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) a 0 0 0 1 1 0 0 0 surfaceLight 300 lightmapScale 2")
        #expect(face.settings == [.light(300)])
        #expect(face.unknownWords == ["lightmapScale", "2"])
    }

    @Test("A patch's grid is read")
    func patch() throws {
        let sample = Self.samples[5].text
        let document = try MapDocument(bytes: Array(sample.utf8), file: "patch.map", dialect: .everything)
        let primitives = try #require(document.world).primitives
        guard case .patch(let patch) = primitives[0], case .unknown(let terrain) = primitives[1] else {
            Issue.record("expected a patch and an unknown block")
            return
        }
        #expect(patch.shape.vertex(row: 1, column: 0)?.position == [0, 8, 0])
        #expect(patch.shape.vertex(row: 1, column: 0)?.textureCoordinate == [0, 1.5])
        #expect(terrain.keyword == "terrainDef")
    }

    @Test("Only id's later games take ; and # as comments")
    func comments() throws {
        let line = "( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) #water 0 0 0 1 1"
        let text = "{\n{\n\(line)\n}\n}\n"
        let quake = MapDialect(formats: [.standard], comments: .slashes)
        let document = try MapDocument(bytes: Array(text.utf8), file: "q.map", dialect: quake)
        #expect(document.world?.brushes.first?.faces.first?.texture == "#water")
        #expect(throws: MalformedDataError.self) {
            try MapDocument(bytes: Array(text.utf8), file: "q.map", dialect: .everything)
        }
    }

    @Test(
        "Damage is reported with its line",
        arguments: [
            ("{\n\"classname\" \"worldspawn\"\n", 3), ("{\n\"classname\"\n\"worldspawn\"\n}\n", 2),
            ("{\n\"message\" \"no end\n}\n", 2), ("{\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) a 0 0 0 1\n}\n}\n", 3),
            ("{\n{\n( 0 0 0 ) ( 0 1 ) ( 0 0 1 ) a 0 0 0 1 1\n}\n}\n", 3), ("}\n", 1), ("", 1), ("// nothing\n", 2),
            ("{\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) a 0 0 0 1 1 2 3\n}\n}\n", 3),
            ("{\n{\npatchDef2\n{\na\n( 3 -1 0 0 0 )\n(\n)\n}\n}\n}\n", 6), ("{\n{\nterrainDef\n{\n}\n", 6),
            ("{\n{\n( x 0 0 ) ( 0 1 0 ) ( 0 0 1 ) a 0 0 0 1 1\n}\n}\n", 3),
        ])
    func damage(text: String, line: Int) {
        let error = #expect(throws: MalformedDataError.self) {
            try MapDocument(bytes: Array(text.utf8), file: "bad.map", dialect: .everything)
        }
        #expect(error?.section == "line \(line)")
    }
}
