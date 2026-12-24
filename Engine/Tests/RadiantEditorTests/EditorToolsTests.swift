// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Observation
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantTestSupport
import Synchronization
import Testing

@testable import RadiantEditor

/// Moving, resizing and drawing without an interface (4.1c, T4.1, T4.6).
@MainActor
@Suite("Editor tools")
struct EditorToolsTests {
    /// The games whose maps the tools are tried on.
    nonisolated static let games: [GameID] = [.quake, .quake2, .quake3, .fakk2]

    /// Opens a map with one box and a light, and selects the box.
    ///
    /// - Parameter game: The map's game.
    /// - Returns: The tools, the box and the light.
    /// - Throws: An error when the map can't hold them.
    func open(
        _ game: GameID = .quake3
    ) throws -> (tools: EditorTools, brush: MapDocument.ObjectID, light: MapDocument.ObjectID) {
        let session = EditorSession(profile: .profile(for: game))
        let world = try #require(session.document.world?.id)
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            let box = MapDocument.Brush.filling(
                MapBox(minimum: [0, 0, 0], maximum: [64, 64, 64]), like: nil, format: document.format)
            ids = try document.add([.brush(box)], to: world)
            ids.append(
                try document.addEntity(
                    MapDocument.Entity(pairs: [
                        .init(key: "classname", value: "light"), .init(key: "origin", value: "100 0 0"),
                    ])))
        }
        session.selection = [ids[0]]
        return (EditorTools(session: session), ids[0], ids[1])
    }

    @Test("The steps of a drag don't count as another selection, and its end does")
    func settling() throws {
        let (tools, brush, light) = try open()
        let session = tools.session
        let before = session.document.bytes
        /// Tells whether something makes what reads the settled state run again.
        func disturbs(_ change: () -> Void) -> Bool {
            let changed = Mutex(false)
            withObservationTracking {
                _ = (session.settledSelection, session.settledFaces, SelectionFacts(session), tools.canMakeEntity)
                _ = (tools.canSelectSameClass, tools.canSelectSameTexture, tools.canReturnToWorld, tools.canConnect)
            } onChange: {
                changed.withLock { $0 = true }
            }
            change()
            return changed.withLock(\.self)
        }
        tools.beginMove(at: .flat(.top, .zero), grabbed: .zero, grid: 16)
        for step in 1...3 { #expect(!disturbs { tools.drag(to: .flat(.top, [Double(step) * 16, 0])) }) }
        #expect(session.document.bytes != before)
        #expect(session.settledDocument.bytes == before)
        #expect(disturbs { tools.release() })
        #expect(session.settledDocument.bytes == session.document.bytes)
        #expect(disturbs { session.undo() })
        #expect(session.settledDocument.bytes == before)
        #expect(disturbs { session.selection = [light] })
        #expect(session.settledSelection == [light])
        // A brush that is being drawn is selected from the first step.
        tools.beginDraw(at: .flat(.top, .zero), on: nil, depth: 0...32, grid: 16)
        #expect(disturbs { tools.drag(to: .flat(.top, [32, 32])) })
        #expect(session.settledSelection == session.selection)
        #expect(session.settledSelection != [brush])
        tools.cancel()
        #expect(session.settledSelection == [light])
    }

    /// Returns the boxes of a map's brushes.
    ///
    /// - Parameter session: The map.
    /// - Returns: The boxes in the map's order.
    func boxes(_ session: EditorSession) -> [MapBox] {
        session.document.entities.flatMap(\.primitives).compactMap { primitive in
            guard case .brush(let brush) = primitive else { return nil }
            return BrushShape(brush, dialect: session.profile.map).box
        }
    }

    /// Makes a line down through a point.
    ///
    /// - Parameter point: The point.
    /// - Returns: The place of a pointer that is over it.
    /// - Throws: An error when there is no such line.
    func above(_ point: MapPoint) throws -> PointerPlace {
        .solid(try #require(PickRay(origin: point + [0, -100, 100], direction: [0, 1, -1])))
    }

    @Test("A drag in a flat view moves by whole grid steps, in one undo step", arguments: games)
    func moving(game: GameID) throws {
        let (tools, brush, light) = try open(game)
        tools.session.selection = [brush, light]
        tools.beginMove(at: .flat(.top, [10, 10]), grabbed: [10, 10, 32], grid: 16)
        tools.drag(to: .flat(.top, [20, 10]))
        tools.drag(to: .flat(.top, [45, -21]))
        #expect(boxes(tools.session) == [MapBox(minimum: [32, -32, 0], maximum: [96, 32, 64])])
        tools.release()
        #expect(tools.session.undoName == "Move")
        #expect(tools.session.document.entities.last?.value(forKey: "origin") == "132 -32 0")
        #expect(tools.session.selection == [brush, light])
        tools.session.undo()
        #expect(boxes(tools.session) == [MapBox(minimum: .zero, maximum: [64, 64, 64])])
        #expect(tools.session.undoName == "Add")
    }

    @Test("In 3D a drag follows the floor, and with Command it goes up and down")
    func movingInSolidView() throws {
        let (tools, _, _) = try open()
        tools.beginMove(at: try above([32, 32, 64]), grabbed: [32, 32, 64], grid: 8)
        tools.drag(to: try above([64, 48, 64]))
        #expect(boxes(tools.session)[0].minimum == [32, 16, 0])
        // From there the pointer goes straight up the wall that faces the viewer.
        tools.drag(to: try above([64, 48, 64]), modifiers: .vertical)
        tools.drag(to: try above([64, 48, 88]), modifiers: .vertical)
        #expect(boxes(tools.session)[0].minimum == [32, 16, 24])
        tools.release()
    }

    @Test("Shift keeps a move on one axis")
    func straightMoves() throws {
        let (tools, _, _) = try open()
        tools.beginMove(at: .flat(.top, .zero), grabbed: .zero, grid: 8)
        tools.drag(to: .flat(.top, [40, 17]), modifiers: .straight)
        #expect(boxes(tools.session)[0].minimum == [40, 0, 0])
    }

    @Test("Escape puts everything back, and a drag that ends where it began is no change")
    func cancelling() throws {
        let (tools, brush, _) = try open()
        let before = tools.session.document.bytes
        let version = tools.session.version
        tools.beginMove(at: .flat(.top, .zero), grabbed: .zero, grid: 8, copies: true)
        tools.drag(to: .flat(.top, [40, 0]))
        #expect(boxes(tools.session).count == 2)
        tools.cancel()
        #expect(tools.session.document.bytes == before && tools.session.version == version)
        #expect(tools.session.selection == [brush])
        tools.beginMove(at: .flat(.top, .zero), grabbed: .zero, grid: 8)
        tools.drag(to: .flat(.top, [40, 0]))
        tools.drag(to: .flat(.top, [1, 0]))
        tools.release()
        #expect(tools.session.undoName == "Add" && tools.session.version == version)
    }

    @Test("A drag with Option moves a copy, which is then selected")
    func copies() throws {
        let (tools, brush, light) = try open()
        tools.session.selection = [brush, light]
        tools.beginMove(at: .flat(.top, .zero), grabbed: .zero, grid: 8, copies: true)
        tools.drag(to: .flat(.top, [80, 0]))
        tools.release()
        #expect(tools.session.undoName == "Duplicate")
        #expect(boxes(tools.session).map(\.minimum) == [.zero, [80, 0, 0]])
        #expect(tools.session.document.entities.compactMap { $0.value(forKey: "origin") } == ["100 0 0", "180 0 0"])
        #expect(tools.session.selection.count == 2)
        #expect(tools.session.selection.isDisjoint(with: [brush, light]))
    }

    @Test("A side follows the pointer onto the grid, and stops before the brush is gone", arguments: games)
    func resizing(game: GameID) throws {
        let (tools, _, _) = try open(game)
        let box = MapBox(minimum: .zero, maximum: [64, 64, 64])
        tools.beginResize(.x, isHigh: true, of: box, at: .flat(.top, [66, 10]), grid: 16)
        tools.drag(to: .flat(.top, [99, 40]))
        #expect(boxes(tools.session) == [MapBox(minimum: .zero, maximum: [96, 64, 64])])
        tools.drag(to: .flat(.top, [-200, 40]))
        #expect(boxes(tools.session) == [MapBox(minimum: .zero, maximum: [16, 64, 64])])
        tools.release()
        #expect(tools.session.undoName == "Resize")
    }

    @Test("In 3D a side follows the line it moves along")
    func resizingInSolidView() throws {
        let (tools, _, _) = try open()
        let box = MapBox(minimum: .zero, maximum: [64, 64, 64])
        tools.beginResize(.z, isHigh: true, of: box, at: try above([32, 32, 64]), grid: 8)
        tools.drag(to: try above([32, 32, 129]))
        #expect(boxes(tools.session)[0].maximum.z == 128)
    }

    @Test("Undo during a drag only ends it")
    func undoDuringDrag() throws {
        let (tools, _, _) = try open()
        tools.beginMove(at: .flat(.top, .zero), grabbed: .zero, grid: 8)
        tools.drag(to: .flat(.top, [40, 0]))
        let steps = tools.session.undoName
        #expect(tools.isActing)
        tools.session.undo()
        #expect(boxes(tools.session)[0].minimum == .zero && tools.session.undoName == steps && !tools.isActing)
        tools.drag(to: .flat(.top, [80, 0]))
        tools.release()
        #expect(boxes(tools.session)[0].minimum == .zero && tools.session.redoName == nil)
        tools.session.undo()
        #expect(boxes(tools.session).isEmpty && !tools.session.hasObjects && tools.session.redoName == "Add")
        tools.session.redo()
        #expect(tools.session.hasObjects)
    }

    @Test(
        "A quarter turn names the walls whose texture the oldest format can't hold, until the next change",
        arguments: [(MapFormat.standard, 2), (.brushPrimitives, 0)])
    func texturesThatSlide(format: MapFormat, count: Int) async throws {
        let profile = GameProfile.profile(for: .quake3)
        var document = MapDocument(dialect: profile.map, format: format)
        let world = try #require(document.world?.id)
        var brush = MapDocument.Brush.filling(
            MapBox(minimum: .zero, maximum: [64, 64, 64]), like: nil, format: format)
        // The east and west walls now face x and y alike.
        brush.faces[2].points = MapPlanePoints([64, 0, 64], [0, 64, 64], [0, 64, 0])
        brush.faces[3].points = MapPlanePoints([0, 0, 0], [0, 0, 64], [32, -32, 64])
        _ = try document.add([.brush(brush)], to: world)
        let workspace = try TemporaryWorkspace()
        let url = workspace.root.appending(path: "sloped.map")
        try Data(document.bytes).write(to: url)
        let session = try await EditorSession.open(url, profile: profile)
        let added = try #require(session.document.world?.primitives.first?.id)
        session.selection = [added]
        let tools = EditorTools(session: session)
        tools.apply(.move(by: [8, 0, 0]), named: "Move")
        #expect(tools.slidingWalls.isEmpty)
        tools.apply(.turn(.z, degrees: 90, about: .zero), named: "Rotate")
        #expect(session.undoName == "Rotate")
        #expect(tools.slidingWalls.count == count)
        #expect(tools.slidingWalls.allSatisfy { $0.brush == added && $0.texture == "none" })
        session.selection = []
        #expect(tools.slidingWalls.isEmpty)
        session.selection = [added]
        session.undo()
        #expect(tools.slidingWalls.isEmpty)
    }

    @Test("Thousands of random drags never break a brush, and undoing all gives the first file back", arguments: games)
    func randomDrags(game: GameID) throws {
        let (tools, _, _) = try open(game)
        let session = tools.session
        let before = session.document.bytes
        var random = SeededNumbers(state: 7)
        for _ in 0..<2_500 {
            let bodies = session.document.world?.primitives.map(\.id) ?? []
            if let id = bodies.randomElement(using: &random) { session.selection = [id] }
            let axis = FlatAxis.allCases.randomElement(using: &random) ?? .top
            let place = { (random: inout SeededNumbers) in
                let (x, y) = (
                    Double.random(in: -300...300, using: &random), Double.random(in: -300...300, using: &random)
                )
                return PointerPlace.flat(axis, [x, y])
            }
            let grid = [1, 8, 16].randomElement(using: &random) ?? 8
            switch Int.random(in: 0..<10, using: &random) {
            case 0..<4: tools.beginMove(at: place(&random), grabbed: .zero, grid: grid, copies: bodies.count < 6)
            case 4..<8:
                let side = Bool.random(using: &random) ? axis.across : axis.up
                let box = boxes(session)[bodies.firstIndex { session.selection.contains($0) } ?? 0]
                tools.beginResize(
                    MapAxis(rawValue: side) ?? .x, isHigh: .random(using: &random), of: box, at: place(&random),
                    grid: grid)
            case 8 where bodies.count < 12: tools.beginDraw(at: place(&random), on: nil, depth: 0...64, grid: grid)
            default: session.undo()
            }
            for _ in 0..<3 { tools.drag(to: place(&random)) }
            if Int.random(in: 0..<8, using: &random) == 0 { tools.cancel() } else { tools.release() }
            for primitive in session.document.world?.primitives ?? SharedList() {
                guard case .brush(let brush) = primitive else { continue }
                try #require(BrushShape(brush, dialect: session.profile.map).problem == nil)
            }
        }
        while session.undoName != "Add" { session.undo() }
        #expect(session.document.bytes == before)
    }
}

/// Numbers that are the same on every run (SplitMix64).
private struct SeededNumbers: RandomNumberGenerator {
    /// The state.
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
