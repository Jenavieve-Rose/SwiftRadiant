// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantGames
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantCompile

/// What the editor tells a running game about changed entities.
@Suite("Changed entities for a running game")
struct LiveEntitiesTests {
    /// The map as it was compiled: a world, a layer, a start, a moving part of one brush, a lamp and a light.
    private let map: MapDocument

    /// What the game was started with.
    private let live: LiveEntities

    /// Makes the map, and what a compiler writes for it: keys the last first, without the layer.
    init() throws {
        let brush = """
            {
            ( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) a 0 0 0 1 1 0 0 0
            ( 8 0 0 ) ( 8 0 1 ) ( 8 1 0 ) a 0 0 0 1 1 0 0 0
            ( 0 0 0 ) ( 0 0 1 ) ( 1 0 0 ) a 0 0 0 1 1 0 0 0
            ( 0 8 0 ) ( 1 8 0 ) ( 0 8 1 ) a 0 0 0 1 1 0 0 0
            ( 0 0 0 ) ( 1 0 0 ) ( 0 1 0 ) a 0 0 0 1 1 0 0 0
            ( 0 0 8 ) ( 0 1 8 ) ( 1 0 8 ) a 0 0 0 1 1 0 0 0
            }

            """
        let text = """
            {
            "classname" "worldspawn"
            \(brush)}
            {
            "classname" "func_group"
            "_tb_type" "_tb_layer"
            "_tb_name" "Upstairs"
            "_tb_id" "2"
            \(brush)}
            {
            "classname" "info_player_start"
            "origin" "64 64 32"
            }
            {
            "classname" "script_object"
            "speed" "100"
            \(brush)}
            {
            "classname" "script_origin"
            "targetname" "lamp"
            "origin" "8 0 0"
            }
            {
            "classname" "light"
            "origin" "0 0 64"
            "target" "lamp"
            }

            """
        let profile = GameProfile.profile(for: .fakk2)
        map = try MapDocument(bytes: Array(text.utf8), file: "town.map", dialect: profile.map)
        let written: [(Int, [(String, String)])] = [
            (0, [("classname", "worldspawn")]),
            (2, [("origin", "64 64 32"), ("classname", "info_player_start")]),
            (3, [("origin", "4 4 4"), ("model", "*1"), ("speed", "100"), ("classname", "script_object")]),
            (4, [("origin", "8 0 0"), ("targetname", "lamp"), ("classname", "script_origin")]),
            (5, [("target", "lamp"), ("origin", "0 0 64"), ("classname", "light")]),
        ]
        let entities = written.map { place, pairs in
            CompiledEntity(source: place, pairs: pairs.map { MapKeyValue(key: $0.0, value: $0.1) })
        }
        let rules = try #require(profile.launch.live)
        live = LiveEntities(document: map, entities: entities, entityText: "a", rules: rules)
    }

    /// Sets a key of an entity in a copy of the map.
    private func changed(_ index: Int, _ key: String, _ value: String?) throws -> MapDocument {
        var map = map
        try map.updateEntities([map.entities[index].id]) { entity throws(MapEditError) in
            try entity.setValue(value, forKey: key)
        }
        return map
    }

    @Test("An unchanged map has nothing to tell, and the file begins with its number and the map's identity")
    func unchanged() {
        let changes = live.changes(in: map)
        #expect(changes == LiveEntities.Changes())
        #expect(live.file(changes, revision: 3) == Array("editorchanges 1 revision 3 map af63dc4c8601ec8c\n".utf8))
    }

    @Test("A moved entity is told by its place in the compiled map, which leaves out layers")
    func moved() throws {
        let changes = live.changes(in: try changed(2, "origin", "64 64 40"))
        #expect(changes.text == #"entity 1 { "origin" "64 64 40" "classname" "info_player_start" }"# + "\n")
        #expect(!changes.needsCompile)
    }

    @Test("An entity with brushes keeps what the compiler gave it when a key changes, and its brushes need a compile")
    func part() throws {
        let changes = live.changes(in: try changed(3, "speed", "300"))
        #expect(
            changes.text == #"entity 2 { "speed" "300" "classname" "script_object" "origin" "4 4 4" "model" "*1" }"#
                + "\n")
        #expect(!changes.needsCompile)

        var map = map
        try map.add([.brush(map.entities[3].brushes[0])], to: map.entities[3].id)
        #expect(live.changes(in: map).needsCompile)
    }

    @Test("An origin that changes without its brushes needs a compile, and the game keeps the compiled one")
    func pivot() throws {
        let only = live.changes(in: try changed(3, "origin", "64 0 0"))
        #expect(only.needsCompile && only.text.isEmpty)
        var both = try changed(3, "origin", "64 0 0")
        try both.updateEntities([both.entities[3].id]) { entity throws(MapEditError) in
            try entity.setValue("300", forKey: "speed")
        }
        let changes = live.changes(in: both)
        #expect(changes.needsCompile && changes.text.contains(#""speed" "300""#))
        #expect(changes.text.contains(#""origin" "4 4 4""#) && !changes.text.contains("64 0 0"))
    }

    @Test("A group that becomes an entity of its own, or the other way round, needs a compile")
    func groups() throws {
        let made = live.changes(in: try changed(1, "classname", "script_object"))
        #expect(made.needsCompile && made.text.isEmpty)
        #expect(live.changes(in: try changed(3, "classname", "func_group")).needsCompile)
    }

    @Test(
        "What the game links or counts at the start of a level needs a new start",
        arguments: [
            "func_door", "func_rotatingdoor", "script_door", "NormalDoor", "info_splinepath", "info_grav_pathnode",
            "info_pathnode", "func_rope_base", "func_rope_piece", "trigger_secret",
        ])
    func linked(_ name: String) throws {
        let changes = live.changes(in: try changed(4, "classname", name))
        #expect(changes.needsCompile && changes.text == "entity 3 { }\n")
        var map = map
        try map.addEntity(MapDocument.Entity(pairs: [.init(key: "classname", value: name)]))
        #expect(live.changes(in: map).needsCompile && live.changes(in: map).text.isEmpty)
    }

    @Test("Deleted and new entities")
    func addedAndDeleted() throws {
        var map = map
        try map.remove([map.entities[2].id])
        let id = try map.addEntity(MapDocument.Entity(pairs: [.init(key: "classname", value: "health_01")]))
        let changes = live.changes(in: map)
        #expect(changes.text == "entity 1 { }\nnew \(id.description) { \"classname\" \"health_01\" }\n")
        #expect(!changes.needsCompile)
    }

    @Test("Lights, their targets, static models, path nodes and the world need a compile")
    func builtIn() throws {
        let light = live.changes(in: try changed(5, "origin", "0 0 32"))
        #expect(light.needsCompile && light.text.isEmpty)
        #expect(live.changes(in: try changed(5, "_color", "1 0 0")).needsCompile)
        let target = live.changes(in: try changed(4, "origin", "8 0 8"))
        #expect(target.needsCompile && target.text.hasPrefix("entity 3 {"))
        #expect(live.changes(in: try changed(0, "farplane", "2000")).needsCompile)
        let model = live.changes(in: try changed(4, "make_static", "1"))
        #expect(model.needsCompile && model.text == "entity 3 { }\n")
        #expect(live.changes(in: try changed(2, "classname", "info_pathnode")).needsCompile)
    }

    @Test("What only the editor knows tells the game nothing")
    func editorKeys() throws {
        #expect(live.changes(in: try changed(4, "_tb_layer", "2")) == LiveEntities.Changes())
        #expect(live.changes(in: try changed(5, "_tb_layer", "2")) == LiveEntities.Changes())
        #expect(live.changes(in: try changed(1, "_tb_name", "Attic")) == LiveEntities.Changes())
    }

    @Test("The compiler says which entity became which", .tags(.retailData), InstalledGame.fakk2.enabled)
    func compiled() async throws {
        let folder = try #require(InstalledGame.fakk2.directory)
        let files = try GameInstallation(of: .profile(for: .fakk2), at: folder).files(addOn: nil)
        let room = MapCompileTests().room()
        let map = try await MapCompile.run(
            CompileRequest(game: .fakk2, map: room, name: "room.map", files: files, settings: CompileSettings()))
        #expect(map.entities.map(\.source) == [0, 1, 2])
        #expect(map.entities[1].pairs.map(\.key) == ["origin", "classname"])
        #expect(map.entityText.hasPrefix("{\n\"classname\" \"worldspawn\"\n}\n{\n\"origin\" \"64 64 32\""))
    }
}
