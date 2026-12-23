// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGames
import RadiantMap
import Testing

@testable import RadiantEditor

@Suite("The list of a map's objects")
struct MapTreeTests {
    /// A map with two layers, a group, three entities and four brushes.
    private static let text = """
        {
        "classname" "worldspawn"
        \(brush)
        \(brush)
        }
        {
        "classname" "func_group"
        "_tb_type" "_tb_layer"
        "_tb_name" "Gate"
        "_tb_id" "1"
        "_tb_layer_hidden" "1"
        \(brush)
        }
        {
        "classname" "func_group"
        "_tb_type" "_tb_group"
        "_tb_name" "Lamps"
        "_tb_id" "2"
        "_tb_layer" "1"
        }
        {
        "classname" "light"
        "origin" "0 0 0"
        "_tb_group" "2"
        }
        {
        "classname" "func_door"
        "targetname" "gate1"
        "_tb_layer" "1"
        \(brush)
        }
        {
        "classname" "info_player_start"
        "origin" "0 0 0"
        }
        """

    /// A brush of 64 units.
    private static let brush = """
        {
        ( 0 64 64 ) ( 64 64 64 ) ( 64 0 64 ) wall 0 0 0 1 1 134217728 0 0
        ( 64 0 0 ) ( 64 64 0 ) ( 0 64 0 ) wall 0 0 0 1 1 134217728 0 0
        ( 64 0 64 ) ( 64 64 64 ) ( 64 64 0 ) wall 0 0 0 1 1 134217728 0 0
        ( 0 64 0 ) ( 0 64 64 ) ( 0 0 64 ) wall 0 0 0 1 1 134217728 0 0
        ( 64 64 0 ) ( 64 64 64 ) ( 0 64 64 ) wall 0 0 0 1 1 134217728 0 0
        ( 0 0 64 ) ( 64 0 64 ) ( 64 0 0 ) floor 0 0 0 1 1 134217728 0 0
        }
        """

    /// The map.
    private let document: MapDocument

    /// Reads the map.
    init() throws {
        document = try MapDocument(
            bytes: Array(Self.text.utf8), file: "a.map", dialect: GameProfile.profile(for: .quake3).map)
    }

    /// Returns rows as indented text.
    ///
    /// - Parameters:
    ///   - open: The open rows.
    ///   - filter: The filter.
    /// - Returns: A line for each row, with its count.
    private func lines(open: Set<MapTree.RowID>, filter: String = "") -> [String] {
        MapTree.rows(of: document, open: open, filter: filter).map { row in
            String(repeating: "  ", count: row.depth) + row.title + (row.count.map { " \($0)" } ?? "")
        }
    }

    @Test("Layers show their contents only when open, and count them always")
    func layers() throws {
        let (world, gate) = (document.layers[0].id, document.layers[1].id)
        #expect(lines(open: []) == ["Default Layer 3", "Gate 3"])
        #expect(
            lines(open: [MapTree.RowID(world), MapTree.RowID(gate)]) == [
                "Default Layer 3", "  info_player_start", "  Brushes 2", "Gate 3", "  Lamps 1", "  func_door",
                "  Brushes 1",
            ])
        let loose = MapTree.RowID(world, isBrushes: true)
        #expect(lines(open: [MapTree.RowID(world), loose]).filter { $0 == "    Brush" }.count == 2)
    }

    @Test("A filter finds classes and names with the places they are in")
    func filter() {
        #expect(lines(open: [], filter: "LIGHT") == ["Gate 3", "  Lamps 1", "    light"])
        #expect(lines(open: [], filter: "gate1") == ["Gate 3", "  func_door"])
        #expect(lines(open: [], filter: "gate") == ["Gate 3", "  func_door"])
        #expect(lines(open: [], filter: "nothing").isEmpty)
    }

    @Test("Choosing a layer stands for its entities and loose brushes, with those of its groups")
    func objects() throws {
        let gate = document.layers[1].id
        let objects = MapTree.objects(in: gate, of: document)
        let names = document.entities.filter { objects.contains($0.id) }.map(\.className)
        #expect(names == ["light", "func_door"])
        #expect(objects.count == 3)
        #expect(MapTree.objects(in: document.layers[0].id, of: document).count == 3)
    }

    @Test("The Inspector's facts say what is selected, where it is and what is on it")
    func facts() throws {
        let profile = GameProfile.profile(for: .quake3)
        let world = try #require(document.world)
        let brushes = SelectionFacts(document, selection: Set(world.primitives.map(\.id)), profile: profile)
        #expect(brushes.title == "2 brushes")
        #expect(brushes.layer == "Default Layer")
        #expect(brushes.owner == "World")
        #expect(brushes.brushKind == "Detail")
        #expect(brushes.textures.map(\.name) == ["wall", "floor"])
        #expect(brushes.textures.map(\.count) == [10, 2])
        let door = try #require(document.entities.first { $0.className == "func_door" })
        let one = SelectionFacts(document, selection: [door.id], profile: profile)
        #expect(one.title == "func_door" && one.entity?.id == door.id && one.layer == "Gate" && one.owner == nil)
        let both = SelectionFacts(document, selection: [door.id, world.primitives[0].id], profile: profile)
        #expect(both.title == "1 entity, 1 brush" && both.layer == nil && both.entity == nil)
        #expect(SelectionFacts(document, selection: [door.id], profile: .profile(for: .quake)).brushKind == nil)
        #expect(SelectionFacts(document, selection: [], profile: profile).isEmpty)
        let counts = MapCounts(document)
        #expect(counts.brushes == 4 && counts.patches == 0 && counts.entities == 3)
    }
}
