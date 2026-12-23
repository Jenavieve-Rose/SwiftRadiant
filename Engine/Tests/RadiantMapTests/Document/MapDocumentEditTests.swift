// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantMap

/// Changing a map: only what changed is written anew, in the style of the text around it.
@Suite("Map document edits")
struct MapDocumentEditTests {
    /// A map in the layout of Ritual's editor: Windows line ends, a space after each face, fixed decimals.
    static let ritual = """
        {
        "classname" "worldspawn"
        "farplane" "0"
        // brush 0
        {
        ( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) common/clip 0 0 0.00 0.500000 1 0 0 0 +surfaceparm solid\u{20}
        ( 64 0 0 ) ( 64 0 1 ) ( 64 1 0 ) base/wall 0 0 0.00 1 1 0 0 0\u{20}
        }
        // brush 1
        {
        ( 8 0 0 ) ( 8 1 0 ) ( 8 0 1 ) base/floor 0 0 0.00 1 1 0 0 0\u{20}
        }
        }
        // entity 1
        {
        "origin" "0 0 32"
        "classname" "light"
        }

        """.replacing("\n", with: "\r\n")

    /// Quake's rules, whose compiler drops fractions of shifts and rotations.
    static let quake = MapDialect(
        formats: [.standard, .valve], comments: .slashes, hasWholeShifts: true, hasWholeRotation: true)

    /// Reads a map.
    ///
    /// - Parameters:
    ///   - text: The map.
    ///   - dialect: What its game accepts.
    /// - Returns: The document.
    /// - Throws: `MalformedDataError` when the map can't be read.
    private func document(_ text: String, _ dialect: MapDialect = .everything) throws -> MapDocument {
        try MapDocument(bytes: text.gameBytes, file: "edit.map", dialect: dialect)
    }

    /// Returns a map's text as it would be saved, after checking that it reads back the same.
    ///
    /// - Parameter document: The map.
    /// - Returns: The text.
    /// - Throws: `MalformedDataError` when the saved map can't be read.
    private func saved(_ document: MapDocument) throws -> String {
        let again = try MapDocument(bytes: document.bytes, file: "again.map", dialect: document.dialect)
        #expect(MapSummary(again) == MapSummary(document))
        #expect(again.bytes == document.bytes)
        return String(gameBytes: document.bytes)
    }

    /// Changes every face of some brushes.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - indexes: The brushes' positions in the world.
    ///   - change: Changes a face.
    /// - Throws: `MapEditError` when the map can't hold a face.
    private func changeFaces(
        of document: inout MapDocument, _ indexes: [Int], _ change: (inout MapDocument.Face) -> Void
    ) throws {
        let brushes = try #require(document.world).brushes
        try document.updatePrimitives(Set(indexes.map { brushes[$0].id })) { primitive throws(MapEditError) in
            guard case .brush(var brush) = primitive else { return }
            for index in brush.faces.indices { change(&brush.faces[index]) }
            primitive = .brush(brush)
        }
    }

    @Test("A moved brush changes only the numbers that moved")
    func moveBrush() throws {
        var map = try document(Self.ritual)
        try changeFaces(of: &map, [0]) { $0.points = $0.points.map { $0 + [0, 0, 8.5] } }
        let expected = Self.ritual
            .replacing("( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) common", with: "( 0 0 8.5 ) ( 0 1 8.5 ) ( 0 0 9.5 ) common")
            .replacing("( 64 0 0 ) ( 64 0 1 ) ( 64 1 0 )", with: "( 64 0 8.5 ) ( 64 0 9.5 ) ( 64 1 8.5 )")
        #expect(try saved(map) == expected)
    }

    @Test("A new number has as many decimals as the one it replaces")
    func fixedDecimals() throws {
        var map = try document(Self.ritual)
        try changeFaces(of: &map, [1]) { face in
            guard case .standard(var placement) = face.projection else { return }
            placement.rotation = 45
            placement.scale.x = 0.25
            face.projection = .standard(placement)
        }
        #expect(try saved(map) == Self.ritual.replacing("base/floor 0 0 0.00 1 1", with: "base/floor 0 0 45.00 0.25 1"))
    }

    @Test("Settings are added after the flags")
    func addSetting() throws {
        var map = try document(Self.ritual)
        try changeFaces(of: &map, [1]) { $0.settings = [.color([1, 0.5, 0]), .light(300)] }
        let line = "base/floor 0 0 0.00 1 1 0 0 0"
        #expect(try saved(map) == Self.ritual.replacing(line, with: line + " surfaceColor 1 0.5 0 surfaceLight 300"))
    }

    @Test("Changing back what was changed leaves a map that says the same")
    func changeBack() throws {
        var map = try document(Self.ritual)
        try changeFaces(of: &map, [0, 1]) { $0.texture = "a" }
        #expect(try saved(map) != Self.ritual)
        let original = try document(Self.ritual)
        let brushes = try #require(original.world).brushes
        try map.updatePrimitives(Set(brushes.map(\.id))) { primitive throws(MapEditError) in
            primitive = brushes.first { $0.id == primitive.id }.map(MapDocument.Primitive.brush) ?? primitive
        }
        #expect(try saved(map) == Self.ritual)
    }

    @Test("Keys are changed, added and removed")
    func keys() throws {
        var map = try document(Self.ritual)
        let light = map.entities[1].id
        try map.updateEntities([light]) { entity throws(MapEditError) in
            try entity.setValue("0 0 64", forKey: "origin")
            try entity.setValue("300", forKey: "light")
        }
        let expected = Self.ritual.replacing("0 0 32", with: "0 0 64")
            .replacing("\"light\"\r\n", with: "\"light\"\r\n\"light\" \"300\"\r\n")
        #expect(try saved(map) == expected)
        try map.updateEntities([light]) { entity throws(MapEditError) in
            try entity.setValue(nil, forKey: "light")
            try entity.setValue("0 0 32", forKey: "origin")
        }
        #expect(try saved(map) == Self.ritual)
    }

    @Test("A new brush, entity and patch follow the layout around them")
    func add() throws {
        var map = try document(Self.ritual)
        let world = try #require(map.world)
        let points = MapPlanePoints([1, 0, 0], [1, 1, 0], [1, 0, 1])
        let face = MapDocument.Face(
            points: points, texture: "base/new", projection: world.brushes[0].faces[0].projection,
            flags: MapSurfaceFlags(contents: 0, surfaceFlags: 0, value: 0))
        let brush = MapDocument.Primitive.brush(MapDocument.Brush(faces: [face, face]))
        try map.add([brush], to: world.id)
        try map.addEntity(
            MapDocument.Entity(pairs: [MapDocument.Pair(key: "classname", value: "func_wall")], primitives: [brush]))
        let line = "( 1 0 0 ) ( 1 1 0 ) ( 1 0 1 ) base/new 0 0 0.00 0.5 1 0 0 0"
        let block = "// brush N\r\n{\r\n\(line) \r\n\(line) \r\n}\r\n"
        let expected =
            Self.ritual.replacing(
                "}\r\n}\r\n// entity 1", with: "}\r\n\(block.replacing("N", with: "2"))}\r\n// entity 1")
            + "// entity 2\r\n{\r\n\"classname\" \"func_wall\"\r\n\(block.replacing("N", with: "0"))}\r\n"
        #expect(try saved(map) == expected)
    }

    @Test("A patch that keeps its size keeps its layout, and one that grows is laid out anew")
    func patches() throws {
        let text = MapDocumentReaderTests.samples[5].text
        var map = try document(text)
        guard case .patch(let patch) = try #require(map.world).primitives[0] else { return }
        try map.updatePrimitives([patch.id]) { primitive throws(MapEditError) in
            guard case .patch(var patch) = primitive else { return }
            patch.shape.columns[0][1].position.z = 4
            primitive = .patch(patch)
        }
        #expect(try saved(map) == text.replacing("( 0 8 0 0 1.5 )", with: "( 0 8 4 0 1.5 )"))
        try map.updatePrimitives([patch.id]) { primitive throws(MapEditError) in
            guard case .patch(var patch) = primitive else { return }
            patch.shape.columns.append(patch.shape.columns[0])
            patch.shape.width = 2
            primitive = .patch(patch)
        }
        #expect(try saved(map).contains("( 2 2 0 0 0 )\n(\n( ( 0 0 0 0 0 ) ( 0 8 4 0 1.5 ) )\n( ( 0 0 0 0 0 )"))
    }

    @Test("Objects are removed with their comments, and an entity goes with its last brush")
    func remove() throws {
        var map = try document(Self.ritual)
        let world = try #require(map.world)
        try map.remove([world.brushes[1].id, map.entities[1].id])
        let start = try #require(Self.ritual.firstRange(of: "// brush 1"))
        #expect(try saved(map) == String(Self.ritual[..<start.lowerBound]) + "}\r\n")

        map = try document(Self.ritual)
        let wall = MapDocument.Entity(pairs: [MapDocument.Pair(key: "classname", value: "func_wall")])
        let id = try map.addEntity(wall)
        try map.move([world.brushes[0].id, world.brushes[1].id], to: id)
        #expect(map.world?.primitives.isEmpty == true)
        #expect(map.entities[2].brushes.map(\.id) == world.brushes.map(\.id))
        _ = try saved(map)
        try map.remove(Set(world.brushes.map(\.id)))
        #expect(map.entities.count == 2)
        #expect(throws: MapEditError.worldIsNeeded) { try map.remove([world.id]) }
    }

    @Test("QuArK's texture comment stays when a face moves and goes when its texture is placed anew")
    func quarkComments() throws {
        let text = "{\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) wall 0 0 0 1 1 //TX1\n}\n}\n"
        var map = try document(text, Self.quake)
        try changeFaces(of: &map, [0]) { $0.points = $0.points.map { $0 + [8, 0, 0] } }
        #expect(try saved(map).contains("( 8 0 1 ) wall 0 0 0 1 1 //TX1\n"))
        try changeFaces(of: &map, [0]) {
            $0.projection = .standard(MapTextureProjection(shift: [16, 0], rotation: 0, scale: [1, 1]))
        }
        #expect(try saved(map).contains("( 8 0 1 ) wall 16 0 0 1 1\n}"))
    }

    @Test("A fraction the compiler would drop is rounded when a texture is placed, and otherwise left alone")
    func wholeNumbers() throws {
        let text = "{\n{\n( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) wall 0.5 0 0 1 1\n}\n}\n"
        var map = try document(text, Self.quake)
        try changeFaces(of: &map, [0]) { $0.texture = "floor" }
        #expect(try saved(map).contains("floor 0.5 0 0 1 1\n"))
        try changeFaces(of: &map, [0]) {
            $0.projection = .standard(MapTextureProjection(shift: [15.7, -0.2], rotation: 44.6, scale: [0.5, 1]))
        }
        #expect(try saved(map).contains("floor 16 0 45 0.5 1\n"))
    }

    @Test("Text that a map can't hold is refused, and a name with a space is put in quotes")
    func unwritableText() throws {
        var map = try document(Self.ritual)
        let world = try #require(map.world)
        for text in ["a \"quote\"", "two\nlines", "\u{4e2d}"] {
            #expect(throws: MapEditError.unwritableText(text)) {
                try map.updateEntities([world.id]) { entity throws(MapEditError) in
                    try entity.setValue(text, forKey: "message")
                }
            }
            #expect(throws: MapEditError.unwritableText(text)) { try changeFaces(of: &map, [0]) { $0.texture = text } }
        }
        #expect(try saved(map) == Self.ritual)
        try changeFaces(of: &map, [1]) { $0.texture = "my wall" }
        #expect(try saved(map) == Self.ritual.replacing("base/floor", with: "\"my wall\""))
    }

    @Test("A face in another format than the map's is refused")
    func otherFormat() throws {
        var map = try document(Self.ritual)
        let valve = MapValveProjection(
            horizontal: [1, 0, 0], vertical: [0, -1, 0], shift: [0, 0], rotation: 0, scale: [1, 1])
        #expect(throws: MapEditError.otherFormat(.valve)) {
            try changeFaces(of: &map, [0]) { $0.projection = .valve(valve) }
        }
        let other = try document(MapDocumentReaderTests.samples[3].text)
        let world = try #require(map.world)
        let copy = try #require(other.world).primitives[0]
        #expect(throws: MapEditError.otherFormat(.valve)) { try map.add([copy], to: world.id) }
        #expect(try saved(map) == Self.ritual)
    }

    @Test("A new map can be built from nothing in every format", arguments: MapFormat.allCases)
    func newMap(format: MapFormat) throws {
        var map = MapDocument(dialect: .everything, format: format)
        let world = try #require(map.world)
        let projection: MapFaceProjection =
            switch format {
            case .standard: .standard(MapTextureProjection(shift: [0, 0], rotation: 0, scale: [1, 1]))
            case .valve:
                .valve(
                    MapValveProjection(
                        horizontal: [1, 0, 0], vertical: [0, -1, 0], shift: [0, 4], rotation: 0, scale: [1, 1]))
            case .brushPrimitives: .primitive(MapTextureMatrix(s: [1, 0, 0], t: [0, 1, 0]))
            }
        let face = MapDocument.Face(
            points: MapPlanePoints([0, 0, 0], [0, 1, 0], [0, 0, 1.0 / 3]), texture: "wall", projection: projection)
        try map.add([.brush(MapDocument.Brush(faces: [face, face]))], to: world.id)
        _ = try saved(map)
        let again = try MapDocument(bytes: map.bytes, file: "new.map", dialect: .everything)
        #expect(again.format == format)
        #expect(again.world?.className == "worldspawn")
    }

    @Test(
        "Numbers are written so that they read back equal",
        arguments: [0.1 + 0.2, 1e-7, -5.79974e-13, 1e21, 1.0 / 3] as [Double])
    func numberText(value: Double) {
        let text = MapNumberText.text(value, decimals: 2)
        #expect(!text.contains("e"))
        #expect(MapNumberText.number(in: text.gameBytes, 0..<text.gameBytes.count) == value)
    }
}

/// What a map says, without its identifiers and texts, so that two readings of it can be compared.
struct MapSummary: Equatable {
    /// Each entity's pairs.
    let pairs: [[MapDocument.Pair]]

    /// Each brush's faces.
    let faces: [[MapDocument.Face]]

    /// Each patch.
    let patches: [MapPatch]

    /// Each block that can't be edited.
    let blocks: [[UInt8]]

    /// Summarises a map.
    ///
    /// - Parameter document: The map.
    init(_ document: MapDocument) {
        let primitives = document.entities.flatMap(\.primitives)
        pairs = document.entities.map(\.pairs)
        faces = document.entities.flatMap(\.brushes).map(\.faces)
        patches = primitives.compactMap { if case .patch(let patch) = $0 { patch.shape } else { nil } }
        blocks = primitives.compactMap { if case .unknown(let block) = $0 { Array(block.text.body) } else { nil } }
    }
}
