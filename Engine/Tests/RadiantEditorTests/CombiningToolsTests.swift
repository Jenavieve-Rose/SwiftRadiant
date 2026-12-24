// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantEditor

/// Hollow, Merge, Subtract, Intersect and the shapes to draw, on a map (5.2, T5.1).
@MainActor
@Suite("Combining tools")
struct CombiningToolsTests {
    /// The games whose maps the commands are tried on.
    nonisolated static let games: [GameID] = [.quake, .quake2, .quake3, .fakk2]

    /// Opens a map with some boxes in the world.
    ///
    /// - Parameters:
    ///   - boxes: The boxes.
    ///   - game: The map's game.
    /// - Returns: The tools and the brushes.
    /// - Throws: An error when the map can't hold them.
    private func open(
        _ boxes: [MapBox], _ game: GameID = .quake3
    ) throws -> (tools: EditorTools, brushes: [MapDocument.ObjectID]) {
        let session = EditorSession(profile: .profile(for: game))
        let world = try #require(session.document.world?.id)
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            ids = try document.add(
                boxes.map { .brush(.filling($0, like: nil, format: document.format)) }, to: world)
        }
        return (EditorTools(session: session), ids)
    }

    /// Makes a box.
    ///
    /// - Parameters:
    ///   - minimum: The corner with the smallest coordinates.
    ///   - maximum: The corner with the largest coordinates.
    /// - Returns: The box.
    private func box(_ minimum: MapPoint, _ maximum: MapPoint) -> MapBox { MapBox(minimum: minimum, maximum: maximum) }

    /// Returns the boxes around a map's brushes as the game reads its file, the lowest first.
    ///
    /// - Parameter tools: The map's tools.
    /// - Returns: The boxes.
    /// - Throws: An error when the file can't be read.
    private func boxes(_ tools: EditorTools) throws -> [MapBox] {
        let dialect = tools.session.document.dialect
        let read = try MapDocument(bytes: tools.session.document.bytes, file: "test.map", dialect: dialect)
        return read.entities.flatMap(\.brushes).map { BrushShape($0, dialect: dialect).box }
            .sorted { ($0.minimum.x, $0.minimum.y, $0.minimum.z) < ($1.minimum.x, $1.minimum.y, $1.minimum.z) }
    }

    @Test("Each command turns a small map into the expected one, and Undo turns it back", arguments: games)
    func commands(game: GameID) throws {
        let pair = [box(.zero, [64, 64, 64]), box([32, 0, 0], [128, 64, 64])]
        let commands: [(name: String, selected: Int, run: (EditorTools) -> Void, result: [MapBox])] = [
            ("Merge", 2, { $0.merge() }, [box(.zero, [128, 64, 64])]),
            ("Intersect", 2, { $0.intersect() }, [box([32, 0, 0], [64, 64, 64])]),
            ("Subtract", 1, { $0.subtract() }, [pair[0], box([64, 0, 0], [128, 64, 64])]),
            (
                "Hollow", 1, { $0.hollow(thickness: 8) },
                [
                    box(.zero, [64, 64, 8]), box([0, 0, 8], [8, 64, 56]), box([0, 0, 56], [64, 64, 64]),
                    box([8, 0, 8], [56, 8, 56]), box([8, 56, 8], [56, 64, 56]), pair[1],
                    box([56, 0, 8], [64, 64, 56]),
                ]
            ),
        ]
        for command in commands {
            let (tools, brushes) = try open(pair, game)
            let before = tools.session.document.bytes
            tools.session.selection = Set(brushes.prefix(command.selected))
            command.run(tools)
            #expect(tools.refusal == nil)
            #expect(tools.session.undoName == command.name)
            #expect(try boxes(tools) == command.result, "\(command.name)")
            #expect(tools.session.selection.count == (command.name == "Hollow" ? 6 : 1))
            #expect(tools.session.selection.contains(brushes[0]))
            tools.session.undo()
            #expect(tools.session.document.bytes == before)
            #expect(tools.session.selection == Set(brushes.prefix(command.selected)))
        }
    }

    @Test("Walls so thin that they would be gone are refused, and the brush stays", arguments: games)
    func thinWalls(game: GameID) throws {
        let (tools, brushes) = try open([box(.zero, [64, 64, 64])], game)
        tools.session.selection = Set(brushes)
        let before = tools.session.document.bytes
        // Quake and Quake II drop fractions, so a wall there goes to the next whole unit or to none.
        let dropsFractions = tools.session.document.dialect.hasWholePoints
        for thickness in dropsFractions ? [0.01, 0.3, 0.5] : [0.001, 0.01, 0.05] {
            #expect(tools.hollow(thickness: thickness) == .shapes(.wallsTooThin), "\(thickness)")
            #expect(tools.session.document.bytes == before, "\(thickness)")
        }
        #expect(tools.hollow(thickness: dropsFractions ? 1 : 0.5) == nil)
        #expect(try boxes(tools).count == 6)
    }

    @Test("A command that can't be done says why and changes nothing")
    func refusals() throws {
        let (tools, brushes) = try open([box(.zero, [64, 64, 64]), box([100, 0, 0], [164, 64, 32])])
        let session = tools.session
        let before = session.version
        session.selection = Set(brushes)
        #expect(tools.hollow(thickness: 16) == .shapes(.wallsTooThick))
        #expect(tools.refusal == .shapes(.wallsTooThick))
        tools.merge()
        #expect(tools.refusal == .shapes(.notOneShape))
        tools.intersect()
        #expect(tools.refusal == .shapes(.nothingShared))
        tools.subtract()
        #expect(tools.refusal == .nothingToCut)
        #expect(session.version == before && session.undoName == "Add")
        // Another selection makes the reason go away.
        session.selection = [brushes[0]]
        #expect(tools.refusal == nil)
        #expect(tools.canHollow && !tools.canMerge)
        session.selection = []
        #expect(!tools.canHollow)
    }

    @Test("A cutter that covers a brush removes it, and Undo brings it back")
    func covered() throws {
        let (tools, brushes) = try open([box(.zero, [64, 64, 64]), box([8, 8, 8], [56, 56, 56])])
        tools.session.selection = [brushes[0]]
        tools.subtract()
        #expect(try boxes(tools) == [box(.zero, [64, 64, 64])])
        tools.session.undo()
        #expect(try boxes(tools).count == 2)
    }

    @Test("Subtract spares what is hidden or locked, other entities, curves and textures that ask for it")
    func sparing() throws {
        let walls = (0..<7).map { box([Double($0) * 100, 0, 0], [Double($0) * 100 + 64, 64, 64]) }
        let (tools, brushes) = try open(walls + [box([-10, 16, 16], [900, 48, 48])])
        let session = tools.session
        try session.edit("Prepare") { document throws(MapEditError) in
            _ = try document.addEntity(pairs: [.init(key: "classname", value: "func_door")], owning: [brushes[1]])
            let layer = try document.addLayer(named: "Locked")
            try document.move([brushes[2]], toLayer: layer)
            try document.setLocked(true, layer: layer)
            try document.updatePrimitives([brushes[3]]) { primitive in
                guard case .brush(var brush) = primitive else { return }
                for index in brush.faces.indices { brush.faces[index].texture = "fog" }
                primitive = .brush(brush)
            }
        }
        tools.textureFacts = { TextureFacts(forbidsCarving: $0 == "fog") }
        session.selection = [brushes[4]]
        session.hideSelection()
        session.selection = [brushes[7]]
        tools.subtract(sparing: [brushes[5]])
        #expect(session.undoName == "Subtract")
        let whole = Set(try boxes(tools).filter { $0.size == [64, 64, 64] }.map(\.minimum.x))
        #expect(whole == [100, 200, 300, 400, 500])
        // A door that is selected with the cutter is part of what cuts, and its own other brushes are cut.
        session.undo()
        try session.edit("Prepare") { document throws(MapEditError) in
            let door = document.entities.first { $0.className == "func_door" }
            if let door { try document.move([brushes[7]], to: door.id) }
        }
        session.selection = [brushes[7]]
        tools.subtract()
        #expect(try boxes(tools).filter { $0.size == [64, 64, 64] }.map(\.minimum.x) == [200, 300, 400])
    }

    @Test("Brushes of a door stay the door's, and brushes of different entities aren't merged")
    func owners() throws {
        let (tools, brushes) = try open([
            box(.zero, [64, 64, 64]), box([64, 0, 0], [128, 64, 64]), box([128, 0, 0], [192, 64, 64]),
        ])
        let session = tools.session
        var door = brushes[0]
        try session.edit("Door") { document throws(MapEditError) in
            door = try document.addEntity(
                pairs: [.init(key: "classname", value: "func_door")], owning: [brushes[0], brushes[1]])
        }
        session.selection = Set(brushes)
        tools.merge()
        #expect(tools.refusal == .differentEntities)
        session.selection = [door]
        tools.merge()
        #expect(session.selection == [door])
        #expect(session.document.entities.first { $0.id == door }?.brushes.count == 1)
        tools.hollow(thickness: 4)
        #expect(session.selection == [door])
        #expect(session.document.entities.first { $0.id == door }?.brushes.count == 6)
    }

    @Test("What is merged has one kind of contents, as the first brush had", arguments: [GameID.quake2, .quake3])
    func contents(game: GameID) throws {
        let (tools, brushes) = try open([box(.zero, [64, 64, 64]), box([64, 0, 0], [128, 64, 64])], game)
        tools.session.selection = [brushes[0]]
        tools.setDetail(true)
        tools.session.selection = Set(brushes)
        tools.merge()
        let merged = try #require(tools.session.document.brush(brushes[0]))
        #expect(merged.faces.count == 6 && Set(merged.faces.map { $0.flags?.contents }).count == 1)
        #expect(merged.faces[0].flags?.contents == 0x800_0000)
    }

    @Test("The Draw tool draws every shape, from the side and in 3D, in one undo step", arguments: games)
    func drawing(game: GameID) throws {
        for form in BrushForm.allCases {
            let (tools, _) = try open([], game)
            tools.form = form
            let count = form == .arch ? 8 : 1
            tools.beginDraw(at: .flat(.front, [0, 0]), on: nil, depth: 0...32, grid: 16)
            tools.drag(to: .flat(.front, [128, 96]))
            #expect(tools.session.selection.count == count)
            tools.release()
            let around = try boxes(tools).reduce(into: MapBox.empty) { $0.insert($1) }
            let (size, wanted) = (around.size, MapPoint(128, 32, 96))
            #expect((0..<3).allSatisfy { abs(size[$0] - wanted[$0]) < 1 }, "\(form): \(size)")
            #expect(tools.session.undoName == "Draw Brush")
            tools.session.undo()
            let ray = { (point: MapPoint) in try #require(PickRay(origin: point + [0, 0, 100], direction: [0, 0, -1])) }
            tools.beginDraw(at: .solid(try ray(.zero)), on: nil, depth: 0...32, grid: 16)
            tools.drag(to: .solid(try ray([128, 64, 0])))
            tools.release()
            tools.release()
            #expect(try boxes(tools).count == count)
        }
    }
}
