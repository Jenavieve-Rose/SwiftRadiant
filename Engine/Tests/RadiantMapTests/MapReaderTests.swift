// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantMap

/// Reading and writing built `.map` text in Ritual's format.
@Suite("Map reader")
struct MapReaderTests {
    /// A world with a brush in Ritual's format, a side without flags and a patch with Ritual's header.
    static let sample = """
        // entity 0
        {
        "classname" "worldspawn"
        "message" "Sample  "
        "message" "Last"
        // brush 0
        {
        ( 0 0 64 ) ( 64 0 64 ) ( 0 64 64 ) common/clip 0 -1 0.00 1 0.5 65536 16529 0 -surfaceparm solid \
        +surfaceparm monsterclip
        ( 0 0 0 ) ( 0 64 0 ) ( 64 0 0 ) eden/fl_grass 8 0 90 1 1 0 0 0 surfaceDensity 16 subdivisions 24.5
        ( 0 0 0 ) ( 0 0 64 ) ( 0 64 0 ) eden/wall 0 0 0 1 1 0 0 0 surfaceLight 100 surfaceColor 0.25 0.5 1
        ( 64 0 0 ) ( 64 64 0 ) ( 64 0 64 ) eden/wall 0 0 0 1 1
        }
        // brush 1
        {
         patchDef2
         {
          metals/silvermetal
          ( 3 1 0 536870912 0 -surfaceparm solid subdivisions 32.496174 )
        (
        ( ( 0 0 0 0 0 ) )
        ( ( 8 0 4 0.5 0 ) )
        ( ( 16 0 0 1 -2.593750 ) )
        )
         }
        }
        }
        {
        "classname" "func_door"
        }
        """

    /// The sample's document.
    let document: MapDocument

    init() throws { document = try MapDocument(bytes: Array(Self.sample.utf8), file: "sample.map") }

    @Test("Entities keep their pairs in file order, stripped at the end; the last of a repeated key wins")
    func entities() {
        #expect(document.entities.count == 2)
        let world = document.entities[0]
        #expect(world.pairs.map(\.key) == ["classname", "message", "message"])
        #expect(world.pairs[1].value == "Sample")
        #expect(world.value(forKey: "message") == "Last")
        #expect(world.value(forKey: "origin") == nil)
        #expect(document.entities[1].primitives.isEmpty)
        #expect(document.brushCount == 1 && document.patchCount == 1)
    }

    @Test("A side keeps its points, texture, placement, flags and Ritual's settings")
    func sides() throws {
        let sides = try #require(document.entities[0].brushes.first).sides
        #expect(sides.count == 4)
        #expect(sides[0].points == [[0, 0, 64], [64, 0, 64], [0, 64, 64]])
        #expect(sides[0].texture == "common/clip")
        #expect(sides[0].projection == MapTextureProjection(shift: [0, -1], rotation: 0, scale: [1, 0.5]))
        #expect(sides[0].flags == MapSurfaceFlags(contents: 65536, surfaceFlags: 16529, value: 0))
        #expect(sides[0].settings == [.removeParameter("solid"), .addParameter("monsterclip")])
        #expect(sides[1].settings == [.density(16), .subdivisions(24.5)])
        #expect(sides[2].settings == [.light(100), .color([0.25, 0.5, 1])])
        #expect(sides[3].flags == nil && sides[3].settings.isEmpty)
    }

    @Test("A patch keeps Ritual's header and its columns of control points")
    func patch() throws {
        let patch = try #require(document.entities[0].patches.first)
        #expect(patch.texture == "metals/silvermetal")
        #expect(patch.width == 3 && patch.height == 1)
        #expect(patch.flags == MapSurfaceFlags(contents: 0, surfaceFlags: 536_870_912, value: 0))
        #expect(patch.settings == [.removeParameter("solid"), .subdivisions(32.496174)])
        #expect(patch.vertex(row: 0, column: 1)?.position == [8, 0, 4])
        #expect(patch.vertex(row: 0, column: 2)?.textureCoordinate == [1, -2.59375])
        #expect(patch.vertex(row: 1, column: 0) == nil)
    }

    @Test("Written text reads back as the same document, and writing again gives the same text")
    func roundTrip() throws {
        let text = MapWriter.text(of: document)
        let again = try MapDocument(bytes: Array(text.utf8), file: "again.map")
        #expect(again == document)
        #expect(MapWriter.text(of: again) == text)
    }

    @Test(
        "Text id's compiler stops at throws",
        arguments: [
            "\"classname\" \"worldspawn\"",
            "{ \"classname\" \"worldspawn\"",
            "{ \"classname\"\n\"worldspawn\" }",
            "{ \"\(String(repeating: "k", count: 31))\" \"v\" }",
            "{ { brushDef { } } }",
            "{ { terrainDef { } } }",
            "{ { ( 0 0 0 ) ( 1 0 0 ) ( 0 1 0 ) tex 0 0 0 1 1 0 0 0 surfaceFoo 1\n} }",
            "{ { patchDef2 { tex ( 33 3 0 0 0 ) ( ) } } }",
            "{ { ( 0 0 0 ) ( 1 0 0 ) tex 0 0 0 1 1\n} }",
        ])
    func errors(text: String) {
        #expect(throws: MalformedDataError.self) { try MapDocument(bytes: Array(text.utf8), file: "bad.map") }
    }

    @Test("A key of 30 bytes is kept; numbers read as atof and atoi read them")
    func limitsAndNumbers() throws {
        let key = String(repeating: "k", count: 30)
        let text = "{ \"\(key)\" \"v\"\n{\n( 1e1 2x 0 ) ( 1 0 0 ) ( 0 1 0 ) tex 0 0 0 1 1 7.9 x -3\n} }"
        let entity = try #require(try MapDocument(bytes: Array(text.utf8), file: "n.map").entities.first)
        #expect(entity.pairs.first?.key == key)
        let side = try #require(entity.brushes.first?.sides.first)
        #expect(side.points[0] == [10, 2, 0])
        #expect(side.flags == MapSurfaceFlags(contents: 7, surfaceFlags: 0, value: -3))
    }
}
