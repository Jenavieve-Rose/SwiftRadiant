// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantMap

/// Copies of whole groups, which are groups of their own (5.5a).
@Suite("Copies of groups")
struct GroupCopyTests {
    /// Reads the map of ``MapLayerTests`` with another group around its group.
    ///
    /// - Returns: The map and the outer group, which holds the group "Lamp" with a brush and a light.
    /// - Throws: An error when it can't be read.
    private func document() throws -> (map: MapDocument, outer: MapDocument.ObjectID) {
        var map = try MapDocument(bytes: Array(MapLayerTests.text.utf8), file: "layers.map", dialect: .everything)
        let lamp = try #require(map.groups.first).id
        let outer = try map.addGroup(named: "Outer", of: [lamp, map.entities[1].primitives[0].id])
        return (map, outer)
    }

    @Test("A copy of a group has its own groups inside, and shares nothing with the original")
    func copying() throws {
        var (map, outer) = try document()
        let old = map.members(of: outer)
        let copies = try map.copyGroup(outer)
        #expect(copies.count == 3, "two brushes and a light")
        #expect(map.groups.map(\.name).sorted() == ["Lamp", "Lamp", "Outer", "Outer"])
        #expect(map.members(of: outer) == old)
        let copy = try #require(map.groups.last { $0.name == "Outer" })
        #expect(copy.id != outer && copy.parent == map.layers[1].id, "beside the original")
        #expect(map.members(of: copy.id).isSuperset(of: copies))
        let numbers = map.entities.compactMap { $0.value(forKey: "_tb_id") }
        #expect(Set(numbers).count == numbers.count)
        // Another editor reads the same.
        let read = try MapDocument(bytes: map.bytes, file: "copy.map", dialect: .everything)
        #expect(read.groups.count == 4 && read.members(of: read.groups[3].id).count == map.members(of: copy.id).count)
        #expect(throws: MapEditError.self) { try map.copyGroup(map.layers[1].id) }
    }

    @Test("A copy of a linked group isn't linked, as its link would say where it was")
    func linkedGroups() throws {
        var (map, outer) = try document()
        try map.updateEntities([outer]) { entity throws(MapEditError) in
            try entity.setValue("63abd115", forKey: "_tb_linked_group_id")
            try entity.setValue("1 0 0 8", forKey: "_tb_transformation")
        }
        _ = try map.copyGroup(outer)
        #expect(map.entities.filter { $0.value(forKey: "_tb_linked_group_id") != nil }.map(\.id) == [outer])
        #expect(map.entities.count { $0.value(forKey: "_tb_transformation") != nil } == 1)
    }

    @Test("A group that is copied as text is pasted as a group, and a part of one without it")
    func excerpts() throws {
        var (map, outer) = try document()
        let lamp = try #require(map.groups.first { $0.name == "Lamp" }).id
        let whole = map.members(of: outer).union([outer])
        let text = try map.excerpt(primitives: whole, entities: whole)
        #expect(text.groups.map(\.name).sorted() == ["Lamp", "Outer"] && text.layers.count == 1)
        let light = try #require(map.entities.first { $0.className == "light" }).id
        let part = try map.excerpt(primitives: [], entities: [light])
        #expect(part.groups.isEmpty && part.entities[1].value(forKey: "_tb_group") == nil)

        let added = try map.add(contentsOf: text)
        #expect(added.count == 3 && map.groups.count == 4)
        let pasted = try #require(map.groups.last { $0.name == "Outer" })
        #expect(pasted.parent == map.world?.id && map.members(of: pasted.id).isSuperset(of: added))

        let inside = try map.add(contentsOf: part, into: lamp)
        #expect(inside.count == 1 && map.members(of: lamp).isSuperset(of: inside))
        let nested = try map.add(contentsOf: text, into: lamp)
        #expect(map.members(of: lamp).isSuperset(of: nested) && map.groups.count == 6)
    }

    @Test("Putting objects of several groups together removes the groups that are left with nothing")
    func emptied() throws {
        var (map, outer) = try document()
        let lamp = try #require(map.groups.first { $0.name == "Lamp" }).id
        let all = map.members(of: outer).subtracting([lamp])
        let new = try map.addGroup(named: "New", of: all)
        #expect(map.groups.map(\.name) == ["New"] && map.members(of: new) == all)
    }
}
