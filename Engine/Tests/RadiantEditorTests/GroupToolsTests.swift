// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEntities
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// Clicks on groups, and the commands for groups and layers (5.5a).
@MainActor
@Suite("Groups and layers")
struct GroupToolsTests {
    /// The tools of a map with six boxes along x, 64 units wide and 100 apart.
    private let tools: EditorTools

    /// The boxes.
    private let boxes: [MapDocument.ObjectID]

    /// The map.
    private var session: EditorSession { tools.session }

    /// Makes the map.
    ///
    /// - Throws: An error when the map can't hold the boxes.
    init() throws {
        let session = EditorSession(profile: .profile(for: .fakk2))
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            guard let world = document.world?.id else { return }
            ids = try document.add((0..<6).map { .brush(Self.box(at: Double($0) * 100, document.format)) }, to: world)
        }
        tools = EditorTools(session: session)
        boxes = ids
    }

    /// Makes a box.
    ///
    /// - Parameters:
    ///   - x: Its lowest x.
    ///   - format: The map's format.
    /// - Returns: The box.
    private static func box(at x: Double, _ format: MapFormat) -> MapDocument.Brush {
        .filling(MapBox(minimum: [x, 0, 0], maximum: [x + 64, 64, 64]), like: nil, format: format)
    }

    /// Works out the map's shapes as they are now.
    ///
    /// - Returns: The shapes.
    private func shapes() async -> MapShapes {
        var shapes = MapShapes()
        _ = await shapes.update(to: session.document) { _ in EntityLook(box: MapBox(minimum: .zero, maximum: .one)) }
        return shapes
    }

    /// Makes a group of boxes 0 and 1, and around it one with box 2.
    ///
    /// - Returns: The inner and the outer group.
    /// - Throws: An error when there aren't two groups then.
    private func makeGroups() throws -> (inner: MapDocument.ObjectID, outer: MapDocument.ObjectID) {
        session.selection = [boxes[0], boxes[1]]
        tools.groupSelection()
        let inner = try #require(session.document.groups.first).id
        session.selection = Set(boxes[0...2])
        tools.groupSelection()
        let outer = try #require(session.document.groups.first { $0.id != inner }).id
        return (inner, outer)
    }

    @Test("Group makes one group of what is selected, with whole groups inside it, and Ungroup takes it apart")
    func grouping() throws {
        #expect(!tools.canGroup && !tools.canUngroup)
        let before = session.document.bytes
        let (inner, outer) = try makeGroups()
        #expect(session.undoName == "Group" && session.selection == Set(boxes[0...2]))
        #expect(session.document.groups.first { $0.id == inner }?.parent == outer)
        #expect(session.document.groups.map(\.name).sorted() == ["Group 1", "Group 2"])
        #expect(tools.selectedGroups.map(\.id) == [outer])
        #expect(!tools.canGroup && tools.canUngroup, "One group is a group already")

        tools.ungroupSelection()
        #expect(session.undoName == "Ungroup" && session.document.groups.map(\.id) == [inner])
        #expect(session.selection == Set(boxes[0...2]) && tools.selectedGroups.map(\.id) == [inner])
        tools.ungroupSelection()
        #expect(session.document.groups.isEmpty && !tools.canUngroup)
        for _ in 0..<4 { session.undo() }
        #expect(session.document.bytes == before)
    }

    @Test("A click selects the whole group, a double-click goes inside, and Escape or a click beside it comes out")
    func clicking() async throws {
        let (inner, outer) = try makeGroups()
        let shapes = await shapes()
        tools.select(boxes[0], in: shapes, adds: false)
        #expect(session.selection == Set(boxes[0...2]) && session.openGroup == nil)
        tools.select(boxes[4], in: shapes, adds: true)
        #expect(session.selection.count == 4)
        tools.select(boxes[1], in: shapes, adds: true)
        #expect(session.selection == [boxes[4]], "Shift lets go of the whole group")
        #expect(!tools.enterGroup(holding: boxes[4], in: shapes))

        #expect(tools.enterGroup(holding: boxes[0], in: shapes))
        #expect(session.openGroup == outer && session.selection == Set(boxes[0...1]))
        #expect(tools.selectedGroups.map(\.id) == [inner])
        tools.select(boxes[2], in: shapes, adds: false)
        #expect(session.openGroup == outer && session.selection == [boxes[2]])
        #expect(tools.enterGroup(holding: boxes[0], in: shapes))
        #expect(session.openGroup == inner && session.selection == [boxes[0]])
        tools.select(boxes[1], in: shapes, adds: false)
        #expect(session.selection == [boxes[1]])

        // Beside the inner group, but in the outer one.
        tools.select(boxes[2], in: shapes, adds: false)
        #expect(session.openGroup == outer && session.selection == [boxes[2]])
        #expect(tools.leaveGroup())
        #expect(session.openGroup == nil && session.selection == Set(boxes[0...2]))
        #expect(!tools.leaveGroup())
        _ = tools.enterGroup(holding: boxes[0], in: shapes)
        tools.select(boxes[5], in: shapes, adds: false)
        #expect(session.openGroup == nil && session.selection == [boxes[5]])
        _ = tools.enterGroup(holding: boxes[0], in: shapes)
        tools.select(nil, in: shapes, adds: false)
        #expect(session.openGroup == nil && session.selection.isEmpty)
    }

    @Test("A copy of a group is a group of its own, and one that is pasted too")
    func copying() async throws {
        let (_, outer) = try makeGroups()
        tools.duplicate(by: [0, 200, 0])
        #expect(session.document.groups.count == 4 && session.selection.count == 3)
        #expect(session.selection.isDisjoint(with: boxes))
        let copy = try #require(tools.selectedGroups.first)
        #expect(tools.selectedGroups.count == 1 && copy.id != outer)

        let text = try #require(tools.copiedText())
        try tools.paste(text)
        #expect(session.document.groups.count == 6 && tools.selectedGroups.count == 1)
        #expect(session.selection.count == 3)

        // With Option held, a drag moves copies.
        session.selection = Set(boxes[0...2])
        tools.beginMove(at: .flat(.top, .zero), grabbed: .zero, grid: 8, copies: true)
        tools.drag(to: .flat(.top, [0, -200]))
        tools.drag(to: .flat(.top, [0, -400]))
        tools.release()
        #expect(session.undoName == "Duplicate" && session.document.groups.count == 8)
        #expect(session.document.world?.primitives.count == 3)

        // Inside a group, a copy of a brush stays with it.
        let shapes = await shapes()
        _ = tools.enterGroup(holding: boxes[2], in: shapes)
        tools.duplicate(by: [0, 0, 64])
        #expect(session.document.groups.count == 8)
        #expect(session.document.members(of: outer).isSuperset(of: session.selection))
    }

    @Test("What is drawn, pasted or added while a group is open comes into it")
    func addingInside() async throws {
        let (_, outer) = try makeGroups()
        _ = tools.enterGroup(holding: boxes[0], in: await shapes())
        tools.beginDraw(at: .flat(.top, [0, 200]), on: nil, depth: 0...64, grid: 16)
        tools.drag(to: .flat(.top, [64, 264]))
        tools.release()
        #expect(session.undoName == "Draw Brush")
        #expect(session.document.members(of: outer).isSuperset(of: session.selection) && session.selection.count == 1)
        let text = try #require(tools.copiedText())
        try tools.paste(text, around: [0, 0, 500])
        #expect(session.document.members(of: outer).isSuperset(of: session.selection))
        let light = try #require(EntityCatalog([try BundledEntities.file(named: "fakk2")])["light"])
        tools.addEntity(light, at: [0, 0, 100], grid: 8)
        #expect(session.document.members(of: outer).isSuperset(of: session.selection))

        // Once the group is gone, new objects come into the world.
        session.selection = session.document.members(of: outer)
        #expect(tools.deleteSelection())
        try tools.paste(text)
        #expect(session.document.groups.isEmpty)
        #expect(session.document.world?.primitives.contains { session.selection.contains($0.id) } == true)
    }

    @Test("Touching and Inside select groups as wholes")
    func selecting() async throws {
        _ = try makeGroups()
        session.selection = [boxes[3]]
        tools.setPosition(.x, to: 264, of: MapBox(minimum: [300, 0, 0], maximum: [364, 64, 64]))
        tools.selectTouching(in: await shapes())
        #expect(session.selection.isSuperset(of: boxes[0...3]))

        session.undo()
        session.selection = [boxes[5]]
        tools.setPosition(.x, to: -8, of: MapBox(minimum: [500, 0, 0], maximum: [564, 64, 64]))
        tools.setSize(.x, to: 200, of: MapBox(minimum: [-8, 0, 0], maximum: [56, 64, 64]))
        tools.selectInside(in: await shapes())
        #expect(session.selection == [boxes[5]], "Two of the group's three boxes are inside")
        tools.setSize(.x, to: 300, of: MapBox(minimum: [-8, 0, 0], maximum: [192, 64, 64]))
        tools.selectInside(in: await shapes())
        #expect(session.selection == Set(boxes[0...2]))
    }

    @Test("A layer is added, named and removed, and what is selected moves into it with its groups")
    func layers() throws {
        let (inner, outer) = try makeGroups()
        let layer = try #require(tools.addLayer())
        #expect(session.undoName == "New Layer" && session.document.layers.map(\.name) == ["Default Layer", "Layer 1"])
        #expect(session.selection == Set(boxes[0...2]))
        #expect(tools.rename(layer, to: "Roof") && session.undoName == "Rename Layer")
        #expect(tools.rename(outer, to: "Lamp \"A\"") && session.undoName == "Rename Group")
        #expect(session.document.groups.first { $0.id == outer }?.name == "Lamp 'A'")
        let version = session.version
        #expect(!tools.rename(layer, to: "  "))
        #expect(tools.rename(layer, to: "Roof") && session.version == version, "The same name is no change")

        tools.moveSelection(toLayer: layer)
        #expect(session.undoName == "Move to Layer" && session.document.groups.count == 2)
        #expect(session.document.layer(of: boxes[0]) == layer && session.selection == Set(boxes[0...2]))
        #expect(session.document.groups.first { $0.id == inner }?.parent == outer)
        session.selection = [boxes[3]]
        let other = try #require(tools.moveSelectionToNewLayer())
        #expect(session.document.layer(of: boxes[3]) == other && session.document.layers.count == 3)
        session.undo()
        #expect(session.document.layers.count == 2, "One step takes both back")

        tools.removeLayer(layer)
        #expect(session.undoName == "Delete Layer" && session.document.layers.count == 1)
        #expect(session.document.members(of: outer).isSuperset(of: boxes[0...2]), "Nothing in it is lost")
    }

    @Test("What is known about a whole group is its name, and for a part of it where it belongs")
    func facts() throws {
        _ = try makeGroups()
        #expect(SelectionFacts(session).title == "Group 2 (3 brushes)")
        session.selection = [boxes[0]]
        let facts = SelectionFacts(session)
        #expect(facts.title == "1 brush" && facts.owner == "Group 1")
    }
}
