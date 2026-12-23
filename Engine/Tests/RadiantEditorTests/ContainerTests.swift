// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEntities
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// What happens to the objects in layers and groups, and to hidden ones, when others are changed (4.4).
@MainActor
@Suite("Layers, groups and hidden objects")
struct ContainerTests {
    /// The text of a brush of 64 units.
    ///
    /// - Parameter x: Its lowest x.
    /// - Returns: The brush.
    private static func brush(_ x: Int) -> String {
        """
        {
        ( \(x) 64 64 ) ( \(x + 64) 64 64 ) ( \(x + 64) 0 64 ) wall 0 0 0 1 1 0 0 0
        ( \(x + 64) 0 0 ) ( \(x + 64) 64 0 ) ( \(x) 64 0 ) wall 0 0 0 1 1 0 0 0
        ( \(x + 64) 0 64 ) ( \(x + 64) 64 64 ) ( \(x + 64) 64 0 ) wall 0 0 0 1 1 0 0 0
        ( \(x) 64 0 ) ( \(x) 64 64 ) ( \(x) 0 64 ) wall 0 0 0 1 1 0 0 0
        ( \(x + 64) 64 0 ) ( \(x + 64) 64 64 ) ( \(x) 64 64 ) wall 0 0 0 1 1 0 0 0
        ( \(x) 0 64 ) ( \(x + 64) 0 64 ) ( \(x + 64) 0 0 ) wall 0 0 0 1 1 0 0 0
        }
        """
    }

    /// Returns a map with a brush, a layer of two brushes and a light, a plain `func_group`, and a door of two brushes.
    ///
    /// - Parameter world: More keys of the world.
    /// - Returns: The map's text.
    private static func text(world: String = "") -> String {
        """
        {
        "classname" "worldspawn"
        \(world)
        \(brush(0))
        }
        {
        "classname" "func_group"
        "_tb_type" "_tb_layer"
        "_tb_name" "Gate"
        "_tb_id" "1"
        \(brush(200))
        \(brush(400))
        }
        {
        "classname" "light"
        "origin" "300 0 0"
        "_tb_layer" "1"
        }
        {
        "classname" "func_group"
        \(brush(600))
        }
        {
        "classname" "func_door"
        "spawnflags" "12.0"
        \(brush(800))
        \(brush(1000))
        }

        """
    }

    /// Opens the map.
    ///
    /// - Parameter world: More keys of the world.
    /// - Returns: The tools and the map's shapes.
    /// - Throws: An error when it can't be read.
    private func open(world: String = "") async throws -> (tools: EditorTools, shapes: MapShapes) {
        let session = EditorSession(profile: .profile(for: .quake3))
        let read = try MapDocument(
            bytes: Array(Self.text(world: world).utf8), file: "a.map", dialect: GameProfile.profile(for: .quake3).map)
        try session.edit("Read") { document throws(MapEditError) in document = read }
        var shapes = MapShapes()
        _ = await shapes.update(to: session.document) { _ in EntityLook(box: MapBox(minimum: .zero, maximum: .one)) }
        return (EditorTools(session: session), shapes)
    }

    @Test("A click on a brush in a layer selects that brush alone, and Delete removes nothing else")
    func clicking() async throws {
        let (tools, shapes) = try await open()
        let session = tools.session
        let entities = session.document.entities
        let (first, second) = (entities[1].primitives[0].id, entities[1].primitives[1].id)
        tools.select(first, in: shapes, adds: false)
        #expect(session.selection == [first])
        tools.select(second, in: shapes, adds: true)
        #expect(session.selection == [first, second])
        tools.select(second, in: shapes, adds: true)
        #expect(tools.deleteSelection())
        #expect(session.document.entities.count == entities.count)
        #expect(session.document.entities[1].primitives.map(\.id) == [second])

        tools.select(entities[4].primitives[1].id, in: shapes, adds: false)
        #expect(session.selection == [entities[4].id], "A door is one object")
        tools.select(nil, in: shapes, adds: true)
        #expect(!session.selection.isEmpty)
        tools.select(nil, in: shapes, adds: false)
        #expect(session.selection.isEmpty)
    }

    @Test("Same Class leaves layers alone")
    func sameClass() async throws {
        let (tools, _) = try await open()
        let plain = tools.session.document.entities[3].id
        tools.session.selection = [plain]
        tools.selectSameClass()
        #expect(tools.session.selection == [plain])
    }

    @Test("What is drawn, pasted or added is seen, also when the default layer was hidden and locked")
    func closedLayer() async throws {
        let (tools, _) = try await open(world: "\"_tb_layer_hidden\" \"1\"\n\"_tb_layer_locked\" \"1\"")
        let session = tools.session
        func isClosed() -> Bool { session.document.layers[0].isHidden || session.document.layers[0].isLocked }
        #expect(isClosed())
        tools.beginDraw(at: .flat(.top, [0, 0]), on: nil, depth: 0...64, grid: 16)
        tools.drag(to: .flat(.top, [64, 64]))
        tools.release()
        #expect(session.undoName == "Draw Brush" && !isClosed())
        session.undo()
        #expect(isClosed(), "One step takes both back")
        try tools.paste(Self.brush(0))
        #expect(session.undoName == "Paste" && !isClosed())
        session.undo()
        let light = try #require(EntityCatalog([try BundledEntities.file(named: "quake3")])["light"])
        tools.addEntity(light, at: .zero, grid: 16)
        #expect(session.undoName == "Add light" && !isClosed() && session.selection.count == 1)
    }

    @Test("Hiding a part of a door hides the door, so that nothing unseen is changed with it")
    func hidingPart() async throws {
        let (tools, shapes) = try await open()
        let session = tools.session
        let door = session.document.entities[4]
        session.faces = [MapFaceID(brush: door.primitives[0].id, index: 0)]
        session.hideSelection()
        #expect(session.hiddenObjects == Set(door.primitives.map(\.id)).union([door.id]))
        tools.select(door.primitives[1].id, in: shapes, adds: false)
        #expect(session.selection.isEmpty)
        // A brush in a layer is hidden by itself.
        session.showAll()
        let loose = session.document.entities[1].primitives[0].id
        session.selection = [loose]
        session.hideSelection()
        #expect(session.hiddenObjects == [loose])
    }

    @Test("A flag is added to a number that ends in other text, as the games read it")
    func flags() async throws {
        let (tools, _) = try await open()
        let door = tools.session.document.entities[4].id
        tools.setSpawnFlag(0, isOn: true, of: [door])
        #expect(tools.session.document.entities[4].value(forKey: "spawnflags") == "13")
    }

    @Test("A cut leaves a brush alone that encloses nothing")
    func cuttingBroken() async throws {
        let (tools, _) = try await open()
        let session = tools.session
        let world = try #require(session.document.world)
        var broken = try #require(world.brushes.first)
        broken.faces.removeLast(3)
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            ids = try document.add([.brush(broken)], to: world.id)
        }
        for keepsFront in [true, false] {
            var document = session.document
            var selection: Set<MapDocument.ObjectID> = Set(ids).union(world.primitives.map(\.id))
            let plane = MapPlanePoints([32, 0, 0], [32, 64, 0], [32, 0, 64])
            #expect(try document.cut(&selection, by: plane, keepsFront: keepsFront, stage: .one))
            #expect(document.world?.primitives.count == 2 && selection.contains(ids[0]))
        }
    }
}
