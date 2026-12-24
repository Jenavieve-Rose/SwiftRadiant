// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantEditor

/// Moving corners and edges without an interface (5.1b, T5.5, T5.7).
@MainActor
@Suite("Vertices and Edges")
struct CornerToolsTests {
    /// The games whose maps the tools are tried on.
    private nonisolated static let games: [GameID] = [.quake, .quake2, .quake3, .fakk2]

    /// Opens a map with some boxes, which are selected.
    ///
    /// - Parameters:
    ///   - boxes: The boxes.
    ///   - game: The map's game.
    ///   - tool: The tool to use.
    /// - Returns: The tools, and the brushes in order.
    /// - Throws: An error when the map can't hold a box.
    private func open(
        _ boxes: [MapBox] = [MapBox(minimum: .zero, maximum: [64, 64, 64])], _ game: GameID = .quake3,
        tool: EditorTools.Tool = .vertices
    ) throws -> (tools: EditorTools, brushes: [MapDocument.ObjectID]) {
        let session = EditorSession(profile: .profile(for: game))
        let world = try #require(session.document.world?.id)
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            ids = try document.add(
                boxes.map { .brush(.filling($0, like: nil, format: document.format)) }, to: world)
        }
        session.selection = Set(ids)
        let tools = EditorTools(session: session)
        tools.tool = tool
        return (tools, ids)
    }

    /// Returns the corners of a brush.
    ///
    /// - Parameters:
    ///   - id: The brush.
    ///   - tools: The map's tools.
    /// - Returns: The corners.
    /// - Throws: An error when the brush is broken.
    private func corners(_ id: MapDocument.ObjectID, _ tools: EditorTools) throws -> Set<MapPoint> {
        let brush = try #require(tools.session.document.brush(id))
        return Set(try #require(BrushCorners(brush, dialect: tools.session.document.dialect)).points)
    }

    /// Returns the handles at some places.
    ///
    /// - Parameters:
    ///   - places: The places.
    ///   - tools: The map's tools.
    /// - Returns: The handles.
    private func handles(at places: [MapPoint], _ tools: EditorTools) -> Set<CornerHandle> {
        Set(tools.cornerHandles.filter { places.contains($0.place) })
    }

    @Test("A box has 8 handles for its corners and 12 for its edges, and other tools have none")
    func handles() throws {
        let (tools, _) = try open()
        #expect(Set(tools.cornerHandles.map(\.place)) == Set(MapBox(minimum: .zero, maximum: [64, 64, 64]).corners))
        tools.tool = .edges
        #expect(tools.cornerHandles.count == 12)
        #expect(tools.cornerHandles.contains { $0.place == [32, 0, 0] })
        tools.tool = .select
        #expect(tools.cornerHandles.isEmpty)
        tools.tool = .vertices
        tools.session.selection = []
        #expect(tools.cornerHandles.isEmpty)
    }

    @Test("A dragged corner goes to the grid, in one undo step", arguments: games)
    func dragCorner(game: GameID) throws {
        let (tools, brushes) = try open([MapBox(minimum: .zero, maximum: [64, 64, 60])], game)
        let before = tools.session.document.bytes
        let grabbed = try #require(handles(at: [[64, 64, 60]], tools).first)
        tools.chosenHandles = [grabbed]
        tools.beginCornerMove(grabbed, at: .flat(.front, [64, 60]), grid: 16)
        tools.drag(to: .flat(.front, [90, 71]))
        // 60 isn't on the grid, and goes there once it moves.
        #expect(try corners(brushes[0], tools).contains([96, 64, 64]))
        #expect(tools.cornerHandles.contains { $0.place == [96, 64, 64] })
        tools.release()
        #expect(tools.session.undoName == "Move Vertices")
        #expect(tools.chosenHandles.map(\.place) == [[96, 64, 64]])
        #expect(try corners(brushes[0], tools).count == 8)
        tools.session.undo()
        #expect(tools.session.document.bytes == before)
        #expect(tools.session.undoName == "Add")
    }

    @Test("Corners that brushes share move together, and brushes that aren't selected stay")
    func sharedCorners() throws {
        let boxes = [0.0, 64, 128].map { MapBox(minimum: [$0, 0, 0], maximum: [$0 + 64, 64, 64]) }
        let (tools, brushes) = try open(boxes)
        #expect(tools.cornerHandles.count == 16)
        tools.session.selection = [brushes[0], brushes[1]]
        #expect(tools.cornerHandles.count == 12)
        let chosen = handles(at: [[64, 64, 64], [128, 64, 64]], tools)
        tools.chosenHandles = chosen
        tools.beginCornerMove(try #require(chosen.first), at: .flat(.top, [0, 0]), grid: 8)
        tools.drag(to: .flat(.top, [0, 32]))
        tools.release()
        #expect(try corners(brushes[0], tools).contains([64, 96, 64]))
        #expect(try corners(brushes[1], tools).isSuperset(of: [[64, 96, 64], [128, 96, 64]]))
        #expect(try corners(brushes[2], tools) == Set(boxes[2].corners))
    }

    @Test("An edge moves with both its ends")
    func dragEdge() throws {
        let (tools, brushes) = try open(tool: .edges)
        let edge = try #require(handles(at: [[64, 32, 64]], tools).first)
        tools.chosenHandles = [edge]
        tools.beginCornerMove(edge, at: .flat(.front, [64, 64]), grid: 16)
        tools.drag(to: .flat(.front, [32, 96]))
        tools.release()
        #expect(tools.session.undoName == "Move Edges")
        #expect(try corners(brushes[0], tools).isSuperset(of: [[32, 0, 96], [32, 64, 96]]))
        #expect(tools.chosenHandles.map(\.place) == [[32, 32, 96]])
    }

    @Test("A drag into the brush stops where the brush would break, however fast the pointer goes")
    func stops() throws {
        let (tools, brushes) = try open()
        // Two corners of the east side go west, through the brush.
        let chosen = handles(at: [[64, 0, 64], [64, 64, 64], [64, 0, 0], [64, 64, 0]], tools)
        tools.chosenHandles = chosen
        tools.beginCornerMove(try #require(chosen.first), at: .flat(.top, [64, 32]), grid: 8)
        tools.drag(to: .flat(.top, [-200, 32]))
        #expect(try corners(brushes[0], tools).contains([8, 0, 0]))
        // It goes on from there as soon as it can.
        tools.drag(to: .flat(.top, [40, 32]))
        #expect(try corners(brushes[0], tools).contains([40, 0, 0]))
        tools.drag(to: .flat(.top, [64, 32]))
        tools.release()
        #expect(tools.session.undoName == "Add")
    }

    @Test("A corner dropped on another becomes one with it, and its handle stays chosen")
    func merges() throws {
        let (tools, brushes) = try open()
        let chosen = handles(at: [[64, 0, 64], [64, 64, 64]], tools)
        tools.chosenHandles = chosen
        tools.beginCornerMove(try #require(chosen.first), at: .flat(.front, [64, 64]), grid: 16)
        tools.drag(to: .flat(.front, [64, 0]))
        tools.release()
        #expect(try corners(brushes[0], tools).count == 6)
        #expect(tools.cornerHandles.count == 6)
        #expect(Set(tools.chosenHandles.map(\.place)) == [[64, 0, 0], [64, 64, 0]])
    }

    @Test("Chosen corners follow the arrow keys, and are let go with the tool or for another selection")
    func nudging() throws {
        let boxes = [0.0, 256].map { MapBox(minimum: [$0, 0, 0], maximum: [$0 + 64, 64, 64]) }
        let (tools, brushes) = try open(boxes)
        tools.chosenHandles = handles(at: [[64, 64, 64]], tools)
        tools.nudge(by: [0, 0, 8])
        tools.nudge(by: [0, 0, 8])
        #expect(try corners(brushes[0], tools).contains([64, 64, 80]))
        #expect(tools.chosenHandles.count == 1)
        #expect(!tools.deleteSelection())
        #expect(tools.session.document.brush(brushes[0]) != nil)
        tools.session.selection = [brushes[0]]
        #expect(tools.chosenHandles.isEmpty)
        // Without chosen corners the brush moves.
        tools.nudge(by: [8, 0, 0])
        #expect(try corners(brushes[0], tools).contains([8, 0, 0]))
        tools.chosenHandles = handles(at: [[8, 0, 0]], tools)
        tools.tool = .edges
        #expect(tools.chosenHandles.isEmpty)
    }

    @Test("A position that is typed moves the whole brush, also while a corner is chosen")
    func typedPosition() throws {
        let box = MapBox(minimum: .zero, maximum: [64, 64, 64])
        let (tools, brushes) = try open([box])
        tools.chosenHandles = handles(at: [[64, 64, 64]], tools)
        tools.setPosition(.x, to: 32, of: box)
        #expect(try corners(brushes[0], tools) == Set(box.moved(by: [32, 0, 0]).corners))
    }

    @Test("The brushes of an entity have handles, and broken brushes have none")
    func entities() throws {
        let (tools, brushes) = try open()
        try tools.session.edit("Make Door") { document throws(MapEditError) in
            _ = try document.addEntity(
                pairs: [MapDocument.Pair(key: "classname", value: "func_door")], owning: [brushes[0]])
        }
        let door = try #require(tools.session.document.entities.last)
        tools.session.selection = [door.id]
        #expect(tools.cornerHandles.count == 8)
        let id = try #require(door.primitives.first?.id)
        try tools.session.edit("Break") { document throws(MapEditError) in
            try document.updatePrimitives([id]) { primitive in
                if case .brush(var brush) = primitive {
                    brush.faces.removeLast(3)
                    primitive = .brush(brush)
                }
            }
        }
        #expect(tools.cornerHandles.isEmpty)
    }

    @Test("Thousands of random drags never break a brush, and undoing all gives the first file back", arguments: games)
    func randomDrags(game: GameID) throws {
        let boxes = (0..<6).map { index in
            let corner = MapPoint(Double(index % 3) * 64, Double(index / 3) * 64, 0)
            return MapBox(minimum: corner, maximum: corner + 64)
        }
        let (tools, brushes) = try open(boxes, game)
        let session = tools.session
        let before = session.document.bytes
        var random = SeededRandom(seed: 11)
        var changes = 0
        for _ in 0..<2_500 {
            tools.tool = Bool.random(using: &random) ? .vertices : .edges
            session.selection = Set(brushes.filter { _ in Int.random(in: 0..<3, using: &random) == 0 })
            let chosen = (0..<3).compactMap { _ in tools.cornerHandles.randomElement(using: &random) }
            tools.chosenHandles = Set(chosen)
            let axis = FlatAxis.allCases.randomElement(using: &random) ?? .top
            let place = { (random: inout SeededRandom) in
                PointerPlace.flat(
                    axis, [Double.random(in: -90...90, using: &random), Double.random(in: -90...90, using: &random)])
            }
            // A set has another order each time the tests are started.
            if let handle = chosen.first {
                let grid = [1, 8, 16].randomElement(using: &random) ?? 8
                let version = session.version
                tools.beginCornerMove(handle, at: .flat(axis, .zero), grid: grid)
                for _ in 0..<2 { tools.drag(to: place(&random)) }
                if Int.random(in: 0..<8, using: &random) == 0 { tools.cancel() } else { tools.release() }
                if session.version != version { changes += 1 }
            } else {
                session.undo()
            }
            for id in session.selection {
                let brush = try #require(session.document.brush(id))
                let shape = BrushShape(brush, dialect: session.document.dialect)
                try #require(shape.problem == nil && shape.unusedFaces.isEmpty)
                if session.document.dialect.hasWholePoints {
                    let points = brush.faces.flatMap { [$0.points.first, $0.points.second, $0.points.third] }
                    try #require(points.allSatisfy { $0 == $0.rounded(.toNearestOrAwayFromZero) })
                }
            }
        }
        print(
            "CHANGES \(game) \(changes) \(String(decoding: session.document.bytes, as: UTF8.self).utf8.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1) })"
        )
        // After hundreds of drags the corners lie between whole units, where Quake's walls can't follow every move.
        #expect(changes > (session.document.dialect.hasWholePoints ? 300 : 1_000), "\(changes)")
        while session.undoName != "Add" { session.undo() }
        #expect(session.document.bytes == before)
    }

    @Test("Nearly every drag of a box's corners and edges moves them, in each game alike", arguments: games)
    func freshDrags(game: GameID) throws {
        var random = SeededRandom(seed: 5)
        var changes = [0, 0, 0]
        for _ in 0..<400 {
            let (tools, _) = try open([MapBox(minimum: .zero, maximum: [64, 64, 64])], game)
            for step in changes.indices {
                tools.tool = Bool.random(using: &random) ? .vertices : .edges
                let handle = try #require(tools.cornerHandles.randomElement(using: &random))
                tools.chosenHandles = [handle]
                let version = tools.session.version
                let axis = FlatAxis.allCases.randomElement(using: &random) ?? .top
                let goal = SIMD2(Double.random(in: -40...40, using: &random), .random(in: -40...40, using: &random))
                tools.beginCornerMove(handle, at: .flat(axis, .zero), grid: 8)
                tools.drag(to: .flat(axis, goal))
                tools.release()
                if tools.session.version != version { changes[step] += 1 }
            }
        }
        #expect(changes.allSatisfy { $0 >= 390 }, "\(changes)")
    }

    @Test("The handles of 200 brushes are there without a pause, and follow a drag", arguments: games)
    func manyBrushes(game: GameID) throws {
        let boxes = (0..<200).map { index in
            let corner = MapPoint(Double(index % 20) * 64, Double(index / 20) * 64, 0)
            return MapBox(minimum: corner, maximum: corner + 64)
        }
        let (tools, brushes) = try open(boxes, game)
        let clock = ContinuousClock()
        let time = clock.measure { #expect(tools.cornerHandles.count == 21 * 11 * 2) }
        // Every top corner inside the block, so that each brush gets sloping walls.
        let chosen = tools.cornerHandles.filter { $0.place.z == 64 && Int($0.place.x + $0.place.y) % 128 == 0 }
        tools.chosenHandles = Set(chosen)
        tools.beginCornerMove(try #require(chosen.first), at: .flat(.front, .zero), grid: 1)
        var steps: [Duration] = []
        for step in 1...5 {
            steps.append(clock.measure { tools.drag(to: .flat(.front, [0, Double(step * 3)])) })
        }
        tools.release()
        #expect(try corners(brushes[21], tools).contains { $0.z == 79 })
        // Without optimisation this takes some ten times as long.
        let slowest = try #require(steps.max())
        #expect(time < .milliseconds(500) && slowest < .milliseconds(500))
        print("200 brushes, \(game): handles \(time), a step \(slowest)")
    }
}
