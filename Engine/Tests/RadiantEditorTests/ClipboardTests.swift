// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// Copying objects as map text, pasting, duplicating and nudging (4.4a, T4.9).
@MainActor
@Suite("The clipboard")
struct ClipboardTests {
    /// The games whose maps are tried.
    private nonisolated static let games: [GameID] = [.quake, .quake2, .quake3, .fakk2]

    /// Opens a map with a box in the world, and a door in a layer.
    ///
    /// - Parameter game: The map's game.
    /// - Returns: The tools, the box and the door.
    /// - Throws: An error when the map can't hold them.
    private func open(
        _ game: GameID
    ) throws -> (tools: EditorTools, box: MapDocument.ObjectID, door: MapDocument.ObjectID) {
        let session = EditorSession(profile: .profile(for: game))
        let world = try #require(session.document.world?.id)
        var (box, door) = (world, world)
        try session.edit("Add") { document throws(MapEditError) in
            let brush = MapDocument.Brush.filling(
                MapBox(minimum: [0, 0, 0], maximum: [64, 32, 16]), like: nil, format: document.format)
            box = try document.add([.brush(brush)], to: world)[0]
            door = try document.addEntity(
                .init(pairs: [.init(key: "classname", value: "func_door")], primitives: [.brush(brush)]))
            let layer = try document.addLayer(named: "Doors")
            try document.move([door], toLayer: layer)
        }
        return (EditorTools(session: session), box, door)
    }

    /// Returns the words of an entity's brushes and patches, without their comments and spaces.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - id: The entity.
    /// - Returns: The faces, each as it is.
    private func faces(_ document: MapDocument, of id: MapDocument.ObjectID?) -> [MapDocument.Face] {
        document.entities.first { $0.id == id }?.brushes.flatMap(\.faces) ?? []
    }

    @Test("Copied text pastes into another map as equal objects, and leaves the layer behind", arguments: games)
    func copyAndPaste(game: GameID) throws {
        let (tools, box, door) = try open(game)
        #expect(tools.copiedText() == nil)
        tools.session.selection = [box, door]
        let text = try #require(tools.copiedText())
        #expect(!text.contains("_tb_layer") && !text.contains("Doors"))
        let other = EditorTools(session: EditorSession(profile: .profile(for: game)))
        try other.paste(text)
        let document = other.session.document
        #expect(other.session.undoName == "Paste" && other.session.selection.count == 2)
        #expect(document.entities.count == 2 && document.entities.last?.className == "func_door")
        let original = tools.session.document
        #expect(faces(document, of: document.world?.id) == faces(original, of: original.world?.id))
        #expect(faces(document, of: document.entities.last?.id) == faces(original, of: door))
        other.session.undo()
        #expect(other.session.document.world?.brushes.isEmpty == true)
    }

    @Test("Pasted objects go to a place, on the grid")
    func place() throws {
        let (tools, box, _) = try open(.quake3)
        tools.session.selection = [box]
        try tools.paste(try #require(tools.copiedText()), around: [100, 100, 0], grid: 16)
        let brush = try #require(tools.session.document.world?.brushes.last)
        #expect(brush.id != box && tools.session.selection == [brush.id])
        let place = BrushShape(brush, dialect: tools.session.profile.map).box
        #expect(place == MapBox(minimum: [64, 80, -16], maximum: [128, 112, 0]))
    }

    @Test("Brushes without an entity around them can be pasted, as other editors copy them")
    func looseBrushes() throws {
        let tools = EditorTools(session: EditorSession(profile: .profile(for: .quake)))
        let text = """
            // brush 0
            {
            ( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) a 0 0 0 1 1
            ( 0 0 0 ) ( 0 0 1 ) ( 1 0 0 ) a 0 0 0 1 1
            ( 0 0 0 ) ( 1 0 0 ) ( 0 1 0 ) a 0 0 0 1 1
            ( 64 64 64 ) ( 64 64 65 ) ( 64 65 64 ) a 0 0 0 1 1
            ( 64 64 64 ) ( 65 64 64 ) ( 64 64 65 ) a 0 0 0 1 1
            ( 64 64 64 ) ( 64 65 64 ) ( 65 64 64 ) a 0 0 0 1 1
            }
            """
        try tools.paste(text)
        #expect(tools.session.document.world?.brushes.first?.faces.count == 6)
    }

    @Test("Text that is no map, and a map in another format, change nothing and say why")
    func refused() throws {
        let tools = EditorTools(session: EditorSession(profile: .profile(for: .quake3)))
        for text in ["", "hello", "{ \"classname\" \"worldspawn\" }", "{ {"] {
            #expect(throws: PasteError.noObjects) { try tools.paste(text) }
        }
        let valve = """
            { "classname" "worldspawn" {
            ( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) a [ 0 1 0 0 ] [ 0 0 -1 0 ] 0 1 1
            } }
            """
        #expect(throws: PasteError.otherFormat) { try tools.paste(valve) }
        #expect(tools.session.undoName == nil)
    }

    @Test("Cut copies and removes, and Duplicate puts selected copies beside, in the same layer")
    func cutAndDuplicate() throws {
        let (tools, box, door) = try open(.fakk2)
        let session = tools.session
        session.selection = [door]
        tools.duplicate(by: [16, -16, 0])
        #expect(session.undoName == "Duplicate" && session.selection.count == 1 && session.selection != [door])
        let copy = try #require(session.selection.first)
        #expect(session.document.layer(of: copy) == session.document.layer(of: door))
        session.selection = [box]
        #expect(tools.cutText() != nil)
        #expect(session.undoName == "Cut" && session.document.world?.brushes.isEmpty == true)
    }

    @Test("A nudge moves by the step it is given, each in one undo step")
    func nudge() throws {
        let (tools, box, _) = try open(.quake2)
        tools.session.selection = [box]
        tools.nudge(by: [0, 0, 8])
        let brush = try #require(tools.session.document.world?.brushes.first)
        #expect(BrushShape(brush, dialect: tools.session.profile.map).box.minimum == [0, 0, 8])
        #expect(tools.session.undoName == "Move")
        tools.session.selection = []
        tools.nudge(by: [0, 0, 8])
        tools.session.undo()
        #expect(tools.session.undoName == "Add")
    }
}
