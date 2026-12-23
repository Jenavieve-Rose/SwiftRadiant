// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEntities
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// Keys, flags and targets of entities, and brushes that become entities (4.3a, 4.3b, T4.8).
@MainActor
@Suite("Entity tools")
struct EntityToolsTests {
    /// Two doors and a light, with their comments and odd spaces, and a loose brush.
    private static let text = """
        // a map
        {
        "classname" "worldspawn"
        "message"   "Hello"
        \(box(0))
        }
        {
        "classname" "func_door"
        "speed"  "100" // fast
        "Angle" "90"
        "spawnflags" "33"
        "own" "thing"
        \(box(100))
        }
        {
        "classname" "func_door"
        "speed" "200"
        "angle" "90"
        \(box(200))
        }
        {
        "classname" "light"
        "origin" "0 0 100"
        "targetname" "t1"
        }

        """

    /// Returns the text of a box.
    ///
    /// - Parameter x: Its lowest x.
    /// - Returns: The brush.
    private static func box(_ x: Int) -> String {
        """
        {
        ( \(x) 0 0 ) ( \(x) 1 0 ) ( \(x) 0 1 ) a 0 0 0 1 1
        ( \(x) 0 0 ) ( \(x) 0 1 ) ( \(x + 1) 0 0 ) a 0 0 0 1 1
        ( \(x) 0 0 ) ( \(x + 1) 0 0 ) ( \(x) 1 0 ) a 0 0 0 1 1
        ( \(x + 64) 64 64 ) ( \(x + 64) 64 65 ) ( \(x + 64) 65 64 ) a 0 0 0 1 1
        ( \(x + 64) 64 64 ) ( \(x + 65) 64 64 ) ( \(x + 64) 64 65 ) a 0 0 0 1 1
        ( \(x + 64) 64 64 ) ( \(x + 64) 65 64 ) ( \(x + 65) 64 64 ) a 0 0 0 1 1
        }
        """
    }

    /// Opens the map.
    ///
    /// - Returns: The tools, and the entities in the map's order.
    /// - Throws: An error when it can't be read.
    private func open() throws -> (tools: EditorTools, entities: [MapDocument.ObjectID]) {
        let profile = GameProfile.profile(for: .fakk2)
        let document = try MapDocument(bytes: Self.text.gameBytes, file: "a.map", dialect: profile.map)
        let session = EditorSession(profile: profile)
        try session.edit("Open") { $0 = document }
        return (EditorTools(session: session), document.entities.map(\.id))
    }

    /// The definitions of F.A.K.K.²'s own entities.
    ///
    /// - Returns: The catalog.
    /// - Throws: An error when they can't be read.
    private func catalog() throws -> EntityCatalog { EntityCatalog([try BundledEntities.file(named: "fakk2")]) }

    /// Returns the map as text.
    ///
    /// - Parameter tools: The map's tools.
    /// - Returns: The file.
    private func text(_ tools: EditorTools) -> String { String(gameBytes: tools.session.document.bytes) }

    @Test("Facts say what the selected entities share, with the keys of their definition")
    func facts() throws {
        let (tools, entities) = try open()
        let catalog = try catalog()
        #expect(EntityFacts(tools.session, catalog: catalog).isEmpty)
        tools.session.selection = [entities[1], entities[2]]
        let facts = EntityFacts(tools.session, catalog: catalog)
        #expect(facts.className == .same("func_door") && facts.ids.count == 2)
        #expect(facts.definition?.name == "func_door")
        let rows = Dictionary(uniqueKeysWithValues: facts.rows.map { ($0.key.name, $0) })
        #expect(rows["speed"]?.value == .mixed && rows["lip"]?.value == .same(nil))
        #expect(rows["angle"]?.value == .same("90"), "The case of a key makes no difference")
        #expect(rows["own"]?.value == .mixed && rows["own"]?.isDescribed == false)
        #expect(rows["classname"] == nil && rows["spawnflags"] == nil)
        let flags = Dictionary(uniqueKeysWithValues: facts.flags.map { ($0.flag.name, $0.value) })
        #expect(flags["START_OPEN"] == .mixed && flags["TOGGLE"] == .mixed && flags["AUTO_OPEN"] == .same(false))
        // Different classes share only what both have.
        tools.session.selection = [entities[1], entities[3]]
        #expect(EntityFacts(tools.session, catalog: catalog).definition == nil)
        #expect(EntityFacts(tools.session, catalog: catalog).className == .mixed)
        #expect(EntityFacts(worldOf: tools.session, catalog: catalog).rows.contains { $0.key.name == "message" })
    }

    @Test("Every key and flag of every definition has a control", arguments: ["quake", "quake2", "quake3", "fakk2"])
    func controls(name: String) throws {
        let catalog = EntityCatalog([try BundledEntities.file(named: name)])
        for kind in catalog.classes {
            let session = EditorSession(profile: .profile(for: .fakk2))
            var id: MapDocument.ObjectID?
            try session.edit("Add") { document throws(MapEditError) in
                id = try document.addEntity(.init(pairs: [.init(key: "classname", value: kind.name)]))
            }
            session.selection = [try #require(id)]
            let facts = EntityFacts(session, catalog: catalog)
            let shown = Set(facts.rows.map { $0.key.name.lowercased() })
            let missing = kind.keys.filter { !shown.contains($0.name.lowercased()) }
            #expect(missing.allSatisfy { $0.name == "spawnflags" }, "\(kind.name)")
            #expect(facts.flags.map(\.flag).starts(with: kind.flags), "\(kind.name)")
        }
    }

    @Test("Every entity has the game's own flags, unless its class uses the bit for something else")
    func commonFlags() throws {
        let (tools, entities) = try open()
        tools.session.selection = [entities[3]]
        let facts = EntityFacts(tools.session, catalog: nil)
        #expect(facts.flags.map(\.flag.bit) == [8, 9, 10, 11, 14])
        #expect(EntityFacts(worldOf: tools.session, catalog: nil).flags.isEmpty)
        for name in ["quake", "quake2", "quake3", "fakk2"] {
            for kind in EntityCatalog([try BundledEntities.file(named: name)]).classes {
                #expect(Set(kind.flags.map(\.bit)).count == kind.flags.count, "\(name) \(kind.name)")
            }
        }
    }

    @Test("A key changes in every entity at once, and all other bytes stay")
    func setKey() throws {
        let (tools, entities) = try open()
        tools.session.selection = [entities[1], entities[2]]
        try tools.setKey("angle", to: "180", of: tools.session.selection)
        #expect(tools.session.undoName == "Change Key")
        #expect(
            text(tools)
                == Self.text.replacing("\"Angle\" \"90\"", with: "\"Angle\" \"180\"")
                .replacing("\"angle\" \"90\"", with: "\"angle\" \"180\""))
        try tools.setKey("angle", to: "180", of: tools.session.selection)
        try tools.setKey("angle", to: nil, of: tools.session.selection)
        #expect(!text(tools).contains("ngle\""))
        tools.session.undo()
        tools.session.undo()
        #expect(text(tools) == Self.text, "Nothing was noted for the change that changed nothing")
        #expect(throws: MapEditError.unwritableText("a\"b")) {
            try tools.setKey("message", to: "a\"b", of: [entities[0]])
        }
        #expect(text(tools) == Self.text)
    }

    @Test("A flag changes its own bit alone, and the key goes when no bit is left")
    func setFlag() throws {
        let (tools, entities) = try open()
        tools.setSpawnFlag(0, isOn: false, of: [entities[1]])
        #expect(text(tools) == Self.text.replacing("\"33\"", with: "\"32\""))
        tools.setSpawnFlag(5, isOn: false, of: [entities[1]])
        #expect(!text(tools).contains("spawnflags"))
        tools.setSpawnFlag(31, isOn: true, of: [entities[2]])
        #expect(text(tools).contains("\"spawnflags\" \"-2147483648\""))
    }

    @Test("Connecting names the target if it has no name, and Select Targets follows it")
    func connect() throws {
        let (tools, entities) = try open()
        let session = tools.session
        session.selection = [entities[1]]
        tools.beginConnecting()
        #expect(tools.isConnecting)
        tools.connect(to: entities[2])
        #expect(!tools.isConnecting && session.undoName == "Connect to Target")
        let named = try #require(session.document.entities.first { $0.id == entities[2] })
        #expect(named.value(forKey: "targetname") == "t2", "t1 is taken")
        #expect(session.document.links(of: [entities[1]]) == [EntityLink(from: entities[1], to: entities[2])])
        #expect(session.document.links(of: [entities[2]]).count == 1, "Links that arrive count too")
        tools.selectTargets()
        #expect(session.selection == [entities[2]])
        // Another key than target, as a field of the Inspector asks for.
        session.selection = [entities[1]]
        tools.beginConnecting(key: "killtarget")
        tools.connect(to: entities[3])
        let door = try #require(session.document.entities.first { $0.id == entities[1] })
        #expect(door.value(forKey: "killtarget") == "t1" && door.value(forKey: "target") == "t2")
        tools.beginConnecting()
        tools.cancel()
        #expect(!tools.isConnecting)
    }

    @Test("Loose brushes become an entity in their layer, and go back to where they came from")
    func makeEntity() throws {
        let (tools, entities) = try open()
        let session = tools.session
        let brush = try #require(session.document.world?.brushes.first?.id)
        var layer: MapDocument.ObjectID?
        try session.edit("Layer") { document throws(MapEditError) in
            let new = try document.addLayer(named: "Doors")
            try document.move([brush], toLayer: new)
            layer = new
        }
        let kind = try #require(try catalog()["func_door"])
        #expect(!tools.canMakeEntity)
        tools.makeEntity(kind)
        #expect(session.undoName == "Layer")
        session.selection = [brush]
        #expect(tools.canMakeEntity)
        tools.makeEntity(kind)
        let id = try #require(session.selection.first)
        let door = try #require(session.document.entities.first { $0.id == id })
        #expect(door.className == "func_door" && door.brushes.map(\.id) == [brush])
        #expect(session.document.layer(of: id) == layer && session.undoName == "Make func_door")
        tools.returnToWorld()
        #expect(session.selection == [brush] && !session.document.entities.contains { $0.id == id })
        #expect(session.document.layer(of: brush) == layer)
        session.selection = [entities[1], entities[2], entities[3]]
        tools.returnToWorld()
        #expect(session.document.world?.brushes.count == 2 && session.selection.count == 3)
    }

    @Test("Typing a position moves what is selected, and typing a size stretches it from its lowest corner")
    func place() throws {
        let (tools, _) = try open()
        let brush = try #require(tools.session.document.world?.brushes.first)
        let box = { [dialect = tools.session.document.dialect] in
            BrushShape(try #require(tools.session.document.world?.brushes.first), dialect: dialect).box
        }
        tools.session.selection = [brush.id]
        tools.setPosition(.y, to: 32, of: try box())
        #expect(try box() == MapBox(minimum: [0, 32, 0], maximum: [64, 96, 64]))
        #expect(tools.session.undoName == "Move")
        tools.setSize(.x, to: 128, of: try box())
        #expect(try box() == MapBox(minimum: [0, 32, 0], maximum: [128, 96, 64]))
        #expect(tools.session.undoName == "Resize")
        tools.setSize(.x, to: 0, of: try box())
        tools.setSize(.z, to: -5, of: try box())
        #expect(try box() == MapBox(minimum: [0, 32, 0], maximum: [128, 96, 64]))
    }

    @Test("A new entity stands on the grid with the flags that are on by default")
    func addEntity() throws {
        let (tools, _) = try open()
        let kind = try #require(try catalog()["light"])
        tools.addEntity(kind, at: [13, -5, 100.4], grid: 8)
        let id = try #require(tools.session.selection.first)
        let entity = try #require(tools.session.document.entities.first { $0.id == id })
        #expect(entity.value(forKey: "origin") == "16 -8 104" && entity.className == kind.name)
        #expect(tools.session.undoName == "Add \(kind.name)" && tools.recentEntities == [kind.name])
        // On a floor and under a ceiling its box touches them, whatever the grid.
        let box = MapBox(minimum: [-16, -16, -24], maximum: [16, 16, 32])
        for (normal, height) in [(1.0, "36"), (-1.0, "-20")] {
            tools.addEntity(kind, at: [13, -5, 12], against: [0.1, 0, normal], box: box, grid: 8)
            let id = try #require(tools.session.selection.first)
            let entity = tools.session.document.entities.first { $0.id == id }
            #expect(entity?.value(forKey: "origin") == "16 -8 \(height)")
        }
    }

    @Test("A class that a TIKI file describes gets its model, without which the game leaves it out")
    func ownModel() throws {
        let (tools, _) = try open()
        let file = QuakedReader.read(
            "/*QUAKED Plant_Fern (0 .5 .5) (0 0 0) (0 0 0)\nA fern\n*/".gameBytes, file: "models/plant_fern.tik")
        let fern = try #require(file.classes.first)
        tools.addEntity(fern, at: .zero, grid: 8)
        tools.addEntity(try #require(try catalog()["misc_model"]), at: .zero, grid: 8, model: "obj/bed.tik")
        let models = tools.session.document.entities.suffix(2).map { $0.value(forKey: "model") }
        #expect(models == ["plant_fern.tik", "obj/bed.tik"])
        #expect(try catalog().modelClass?.name == "misc_model")
        let quake = EntityCatalog([try BundledEntities.file(named: "quake")])
        #expect(quake.modelClass == nil && quake["light"]?.ownModel == nil)
    }
}
