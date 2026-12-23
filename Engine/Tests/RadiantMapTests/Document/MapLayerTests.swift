// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantMap

/// Layers and groups, kept in the keys that TrenchBroom reads and writes.
@Suite("Layers and groups")
struct MapLayerTests {
    /// A map with a brush in the world, one in a layer and one in a group in that layer, and a light in the group.
    static let text = """
        {
        "classname" "worldspawn"
        {
        ( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) a 0 0 0 1 1
        }
        }
        {
        "classname" "func_group"
        "_tb_type" "_tb_layer"
        "_tb_name" "Roof"
        "_tb_id" "3"
        "_tb_layer_sort_index" "0"
        {
        ( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) b 0 0 0 1 1
        }
        }
        {
        "classname" "func_group"
        "_tb_type" "_tb_group"
        "_tb_name" "Lamp"
        "_tb_id" "4"
        "_tb_layer" "3"
        {
        ( 0 0 0 ) ( 0 1 0 ) ( 0 0 1 ) c 0 0 0 1 1
        }
        }
        {
        "classname" "light"
        "_tb_group" "4"
        }

        """

    /// Reads ``text``.
    ///
    /// - Returns: The map.
    private func document() throws -> MapDocument {
        try MapDocument(bytes: Array(Self.text.utf8), file: "layers.map", dialect: .everything)
    }

    /// Returns the texture of every brush in a layer or group, with those of the groups in it.
    ///
    /// - Parameters:
    ///   - id: The layer or group.
    ///   - document: The map.
    /// - Returns: The textures, sorted.
    private func textures(in id: MapDocument.ObjectID, of document: MapDocument) -> [String] {
        let members = document.members(of: id)
        return document.entities.flatMap(\.brushes).filter { members.contains($0.id) }.map { $0.faces[0].texture }
            .sorted()
    }

    @Test("Layers and groups are found with their names and members")
    func read() throws {
        let map = try document()
        #expect(map.layers.map(\.name) == ["Default Layer", "Roof"])
        let group = try #require(map.groups.first)
        #expect(group.name == "Lamp" && group.parent == map.layers[1].id)
        #expect(textures(in: map.layers[0].id, of: map) == ["a"])
        #expect(textures(in: map.layers[1].id, of: map) == ["b", "c"])
        #expect(map.members(of: group.id).contains(map.entities[3].id))
        #expect(map.layer(of: map.entities[3].id) == map.layers[1].id)
        #expect(map.layer(of: map.entities[0].brushes[0].id) == map.layers[0].id)
        let (loose, light) = (map.entities[0].brushes[0].id, map.entities[3].id)
        #expect(map.layers(holding: [loose]).map(\.name) == ["Default Layer"])
        #expect(map.layers(holding: [light, loose]).map(\.name) == ["Default Layer", "Roof"])
        #expect(map.layers(holding: []).isEmpty)
    }

    @Test("A new layer takes brushes and entities, and can give them back")
    func addLayer() throws {
        var map = try document()
        let layer = try map.addLayer(named: "Cellar")
        #expect(map.layers.map(\.name) == ["Default Layer", "Roof", "Cellar"])
        #expect(map.entities[4].value(forKey: "_tb_id") == "5")
        let brush = map.entities[0].brushes[0].id
        let light = map.entities[3].id
        try map.move([brush, light], toLayer: layer)
        #expect(map.members(of: layer) == [brush, light])
        #expect(map.entities[3].value(forKey: "_tb_group") == nil)
        #expect(map.entities[3].value(forKey: "_tb_layer") == "5")
        try map.move([brush, light], toLayer: map.layers[0].id)
        #expect(map.entities[3].value(forKey: "_tb_layer") == nil)
        #expect(map.world?.brushes.map(\.id) == [brush])
        #expect(map.layers.count == 3, "an empty layer stays")
    }

    @Test("A group is made in the layer of its objects, and goes with its last one")
    func addGroup() throws {
        var map = try document()
        let brush = map.entities[1].brushes[0].id
        let lamp = try #require(map.groups.first).id
        let outer = try map.addGroup(named: "Outer", of: [brush, lamp])
        let group = try #require(map.groups.first { $0.id == outer })
        #expect(group.parent == map.layers[1].id)
        #expect(map.groups.first { $0.id == lamp }?.parent == outer)
        #expect(textures(in: outer, of: map) == ["b", "c"])
        try map.remove([outer])
        #expect(map.groups.isEmpty)
        #expect(map.entities.count == 2, "the light in the inner group goes too")
    }

    @Test("A group whose last brush is removed stays while an entity is in it")
    func groupOfEntities() throws {
        var map = try document()
        let lamp = try #require(map.groups.first).id
        try map.remove([map.entities[2].brushes[0].id])
        #expect(map.groups.map(\.id) == [lamp])
        try map.remove([map.entities[3].id])
        #expect(map.groups.isEmpty)
    }

    @Test("Dissolving a layer or a group moves what is in it to where it was")
    func dissolve() throws {
        var map = try document()
        let lamp = try #require(map.groups.first).id
        try map.dissolve(lamp)
        #expect(map.groups.isEmpty)
        #expect(textures(in: map.layers[1].id, of: map) == ["b", "c"])
        try map.dissolve(map.layers[1].id)
        #expect(map.layers.count == 1)
        #expect(textures(in: map.layers[0].id, of: map) == ["a", "b", "c"])
        #expect(throws: MapEditError.worldIsNeeded) { try map.dissolve(map.layers[0].id) }
    }

    @Test("Hiding, locking and renaming a layer change only its keys")
    func settings() throws {
        var map = try document()
        let roof = map.layers[1].id
        try map.setHidden(true, layer: roof)
        try map.setLocked(true, layer: roof)
        #expect(map.layers[1].isHidden && map.layers[1].isLocked)
        #expect(map.untouchableObjects.count == 5)
        try map.setHidden(false, layer: roof)
        try map.setLocked(false, layer: roof)
        #expect(map.bytes == Array(Self.text.utf8))
        #expect(map.untouchableObjects.isEmpty)
        try map.rename(roof, to: "Attic")
        #expect(String(gameBytes: map.bytes) == Self.text.replacing("Roof", with: "Attic"))
    }

    @Test("A group that is said to be inside itself is read as one in the world")
    func cycle() throws {
        let text = Self.text.replacing("\"_tb_layer\" \"3\"", with: "\"_tb_group\" \"4\"")
        let map = try MapDocument(bytes: Array(text.utf8), file: "cycle.map", dialect: .everything)
        #expect(map.groups.first?.parent == map.layers[0].id)
        #expect(textures(in: map.layers[0].id, of: map) == ["a", "c"])
    }
}
