// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// The commands that select by what is selected, and hiding (4.4b).
@MainActor
@Suite("Selecting and hiding")
struct SelectingTests {
    /// Returns the text of a box of 64 units.
    ///
    /// - Parameters:
    ///   - x: Its lowest x.
    ///   - size: Its width.
    ///   - texture: The texture of its left side. The others have `wall`.
    /// - Returns: The brush.
    private static func box(_ x: Int, size: Int = 64, texture: String = "wall") -> String {
        let (low, high) = (x, x + size)
        return """
            {
            ( \(low) 0 0 ) ( \(low) 1 0 ) ( \(low) 0 1 ) \(texture) 0 0 0 1 1
            ( \(low) 0 0 ) ( \(low) 0 1 ) ( \(low + 1) 0 0 ) wall 0 0 0 1 1
            ( \(low) 0 0 ) ( \(low + 1) 0 0 ) ( \(low) 1 0 ) wall 0 0 0 1 1
            ( \(high) \(size) \(size) ) ( \(high) \(size) \(size + 1) ) ( \(high) \(size + 1) \(size) ) wall 0 0 0 1 1
            ( \(high) \(size) \(size) ) ( \(high + 1) \(size) \(size) ) ( \(high) \(size) \(size + 1) ) wall 0 0 0 1 1
            ( \(high) \(size) \(size) ) ( \(high) \(size + 1) \(size) ) ( \(high + 1) \(size) \(size) ) wall 0 0 0 1 1
            }
            """
    }

    /// Three brushes in a row that touch, a door far away with two brushes, a second door, and a light.
    private static let text = """
        {
        "classname" "worldspawn"
        \(box(0, texture: "Moss"))
        \(box(64))
        \(box(128, texture: "moss"))
        }
        {
        "classname" "func_door"
        \(box(1000))
        \(box(1064))
        }
        {
        "classname" "FUNC_DOOR"
        \(box(2000))
        }
        {
        "classname" "light"
        "origin" "1032 32 32"
        }

        """

    /// Opens the map.
    ///
    /// - Returns: The tools, the shapes, the loose brushes and the entities after the world.
    /// - Throws: An error when it can't be read.
    private func open() async throws -> (
        tools: EditorTools, shapes: MapShapes, brushes: [MapDocument.ObjectID], entities: [MapDocument.Entity]
    ) {
        let session = EditorSession(profile: .profile(for: .quake3))
        try session.edit("Read") { document throws(MapEditError) in
            guard
                let read = try? MapDocument(
                    bytes: Self.text.gameBytes, file: "a.map", dialect: GameProfile.profile(for: .quake3).map)
            else { return }
            document = read
        }
        var shapes = MapShapes()
        _ = await shapes.update(to: session.document) { entity in
            EntityLook(box: MapBox(minimum: [-8, -8, -8], maximum: [8, 8, 8]).moved(by: entity.origin ?? .zero))
        }
        let entities = Array(session.document.entities.dropFirst())
        #expect(entities.count == 3)
        return (EditorTools(session: session), shapes, session.document.world?.primitives.map(\.id) ?? [], entities)
    }

    @Test("Invert selects what isn't selected, and the other brushes of an entity that is selected in part")
    func invert() async throws {
        let (tools, _, brushes, entities) = try await open()
        let session = tools.session
        session.selection = [brushes[0], entities[0].primitives[0].id]
        session.invertSelection()
        let rest = [brushes[1], brushes[2], entities[0].primitives[1].id, entities[1].id, entities[2].id]
        #expect(session.selection == Set(rest))
        session.invertSelection()
        #expect(session.selection == [brushes[0], entities[0].primitives[0].id])
        session.selection = []
        session.invertSelection()
        #expect(session.selection == Set(brushes).union(entities.map(\.id)))
        session.invertSelection()
        #expect(session.selection.isEmpty)
    }

    @Test("Touching adds what is within a unit, and Inside finds what the boxes hold and deletes nothing")
    func boxes() async throws {
        let (tools, shapes, brushes, entities) = try await open()
        let session = tools.session
        session.selection = [brushes[0]]
        tools.selectTouching(in: shapes)
        #expect(session.selection == [brushes[0], brushes[1]])
        session.selection = [entities[2].id]
        tools.selectTouching(in: shapes)
        #expect(session.selection == [entities[2].id, entities[0].id], "The whole door, as a click would")

        session.selection = [entities[0].id]
        let version = session.version
        tools.selectInside(in: shapes)
        #expect(session.selection == [entities[2].id] && session.version == version)
        // Nothing is inside a light, and what is selected stays then.
        tools.selectInside(in: shapes)
        #expect(session.selection == [entities[2].id])
    }

    @Test("Same Texture finds faces for faces and objects for objects, and Same Class every entity of it")
    func same() async throws {
        let (tools, _, brushes, entities) = try await open()
        let session = tools.session
        session.faces = [MapFaceID(brush: brushes[0], index: 0)]
        tools.selectSameTexture()
        #expect(session.faces == [MapFaceID(brush: brushes[0], index: 0), MapFaceID(brush: brushes[2], index: 0)])
        session.selection = [brushes[1]]
        tools.selectSameTexture()
        #expect(session.selection == Set(brushes).union(entities[0...1].map(\.id)))

        session.selection = [entities[0].primitives[0].id]
        #expect(tools.canSelectSameClass)
        tools.selectSameClass()
        #expect(session.selection == [entities[0].id, entities[1].id])
        session.selection = [brushes[0]]
        #expect(!tools.canSelectSameClass)
    }

    @Test("What is hidden can't be selected until it is shown, also after Undo, and the map stays as it is")
    func hiding() async throws {
        let (tools, _, brushes, entities) = try await open()
        let session = tools.session
        session.selection = [brushes[0]]
        try session.edit("Touch") { document throws(MapEditError) in document.avoidIDs(of: document) }
        let (version, bytes) = (session.version, session.document.bytes)
        session.selection = [brushes[0], entities[0].id]
        session.hideSelection()
        #expect(session.selection.isEmpty && session.version == version && session.document.bytes == bytes)
        #expect(session.hiddenObjects == Set([brushes[0], entities[0].id] + entities[0].primitives.map(\.id)))
        session.selectAll()
        #expect(session.selection == [brushes[1], brushes[2], entities[1].id, entities[2].id])
        session.faces = [MapFaceID(brush: brushes[0], index: 0), MapFaceID(brush: brushes[1], index: 0)]
        #expect(session.faces == [MapFaceID(brush: brushes[1], index: 0)])
        session.undo()
        #expect(session.selection.isEmpty, "The version before had a brush selected that is hidden now")
        session.showAll()
        #expect(session.hiddenObjects.isEmpty)
        session.selection = [brushes[0]]
        #expect(session.selection == [brushes[0]])
        // The faces that are selected hide their brushes.
        session.faces = [MapFaceID(brush: brushes[1], index: 2)]
        session.hideSelection()
        #expect(session.hiddenObjects == [brushes[1]] && session.faces.isEmpty)
    }
}
