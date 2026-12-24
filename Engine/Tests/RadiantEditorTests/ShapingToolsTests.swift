// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// Turning, scaling, slanting, flipping and clipping without an interface (4.1e, T4.1).
@MainActor
@Suite("Shaping tools")
struct ShapingToolsTests {
    /// The games whose maps the tools are tried on.
    private nonisolated static let games: [GameID] = [.quake, .quake2, .quake3, .fakk2]

    /// The box of the brush that every test begins with.
    private static let box = MapBox(minimum: .zero, maximum: [64, 32, 16])

    /// Opens a map with one box, which is selected.
    ///
    /// - Parameter game: The map's game.
    /// - Returns: The tools.
    /// - Throws: An error when the map can't hold the box.
    private func open(_ game: GameID = .quake3) throws -> EditorTools {
        let session = EditorSession(profile: .profile(for: game))
        let world = try #require(session.document.world?.id)
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            ids = try document.add([.brush(.filling(Self.box, like: nil, format: document.format))], to: world)
        }
        session.selection = Set(ids)
        return EditorTools(session: session)
    }

    /// Returns the shapes of a map's brushes.
    ///
    /// - Parameter tools: The map's tools.
    /// - Returns: The shapes in the map's order.
    private func shapes(_ tools: EditorTools) -> [BrushShape] {
        tools.session.document.entities.flatMap(\.primitives).compactMap { primitive in
            guard case .brush(let brush) = primitive else { return nil }
            return BrushShape(brush, dialect: tools.session.profile.map)
        }
    }

    @Test("A ring turns in steps of 15 degrees, counterclockwise with the pointer", arguments: games)
    func turning(game: GameID) throws {
        let tools = try open(game)
        // The middle is at 32, 16. The pointer goes from the right of it to above it.
        tools.beginTurn(.z, of: Self.box, at: .flat(.top, [132, 16]))
        tools.drag(to: .flat(.top, [102, 90]))
        #expect(tools.turnedDegrees == 45)
        tools.drag(to: .flat(.top, [34, 116]))
        #expect(tools.turnedDegrees == 90)
        #expect(shapes(tools)[0].box == MapBox(minimum: [16, -16, 0], maximum: [48, 48, 16]))
        tools.release()
        #expect(tools.session.undoName == "Rotate" && tools.turnedDegrees == nil)
        tools.session.undo()
        #expect(shapes(tools)[0].box == Self.box)
    }

    @Test("A ring can be turned more than once around, and freely with Command")
    func turningFar() throws {
        let tools = try open()
        tools.beginTurn(.z, of: Self.box, at: .flat(.top, [132, 16]))
        for angle in stride(from: 0.0, through: 400, by: 40) {
            let radians = angle * .pi / 180
            tools.drag(to: .flat(.top, [32 + cos(radians) * 100, 16 + sin(radians) * 100]), modifiers: .free)
        }
        #expect(abs((tools.turnedDegrees ?? 0) - 400) < 0.01)
        tools.cancel()
        #expect(shapes(tools)[0].box == Self.box)
    }

    @Test("A ring in the 3D view follows the pointer on the ring's plane")
    func turningSolid() throws {
        let tools = try open()
        let above = { (point: MapPoint) in
            PointerPlace.solid(try #require(PickRay(origin: point + [0, 0, 500], direction: [0, 0, -1])))
        }
        tools.beginTurn(.z, of: Self.box, at: try above([132, 16, 8]))
        tools.drag(to: try above([32, 116, 8]))
        #expect(tools.turnedDegrees == 90)
    }

    @Test("Scaling pulls a side or a corner onto the grid, and keeps the other side", arguments: games)
    func scaling(game: GameID) throws {
        let tools = try open(game)
        tools.beginScale(toward: [1, 0, 0], of: Self.box, at: .flat(.top, [64, 16]), grid: 16)
        tools.drag(to: .flat(.top, [130, 50]))
        #expect(shapes(tools)[0].box == MapBox(minimum: .zero, maximum: [128, 32, 16]))
        tools.release()
        #expect(tools.session.undoName == "Scale")
        tools.session.undo()
        tools.beginScale(toward: [-1, 1, 0], of: Self.box, at: .flat(.top, [0, 32]), grid: 16)
        tools.drag(to: .flat(.top, [-64, 48]))
        #expect(shapes(tools)[0].box == MapBox(minimum: [-64, 0, 0], maximum: [64, 48, 16]))
        tools.drag(to: .flat(.top, [-64, 40]), modifiers: .straight)
        #expect(shapes(tools)[0].box == MapBox(minimum: [-64, 0, 0], maximum: [64, 64, 16]))
        // A brush can't be scaled to nothing, or through itself.
        tools.drag(to: .flat(.top, [500, -500]))
        #expect(shapes(tools)[0].box == MapBox(minimum: [48, 0, 0], maximum: [64, 16, 16]))
        tools.cancel()
    }

    @Test("A corner in the 3D view scales everything alike")
    func scalingSolid() throws {
        let tools = try open()
        let place = { (point: MapPoint) in
            PointerPlace.solid(try #require(PickRay(origin: point + [100, -100, 0], direction: [-1, 1, 0])))
        }
        tools.beginScale(toward: [1, 1, 1], of: Self.box, at: try place([64, 32, 16]), grid: 16)
        tools.drag(to: try place([128, 64, 32]))
        #expect(shapes(tools)[0].box == MapBox(minimum: .zero, maximum: [128, 64, 32]))
        tools.cancel()
    }

    @Test("Shearing slides one side along the grid, and the opposite side stays", arguments: games)
    func shearing(game: GameID) throws {
        let tools = try open(game)
        tools.beginShear(.y, isHigh: true, of: Self.box, at: .flat(.top, [32, 32]), grid: 16)
        tools.drag(to: .flat(.top, [66, 90]))
        let places = shapes(tools)[0].faces.flatMap(\.corners).map {
            ($0 * 1000).rounded(.toNearestOrAwayFromZero) / 1000
        }
        let corners = Set(places.filter { $0.z == 0 })
        #expect(corners == [[0, 0, 0], [64, 0, 0], [32, 32, 0], [96, 32, 0]])
        tools.release()
        #expect(tools.session.undoName == "Shear")
        tools.session.undo()
        tools.beginShear(.y, isHigh: false, of: Self.box, at: .flat(.top, [32, 0]), grid: 16)
        tools.drag(to: .flat(.top, [48, 0]))
        #expect(shapes(tools)[0].faces.flatMap(\.corners).contains([80, 0, 0]))
        tools.cancel()
    }

    @Test("Two flips are no change", arguments: games)
    func flipping(game: GameID) throws {
        let tools = try open(game)
        tools.beginShear(.y, isHigh: true, of: Self.box, at: .flat(.top, [32, 32]), grid: 16)
        tools.drag(to: .flat(.top, [64, 32]))
        tools.release()
        let before = shapes(tools)[0]
        tools.flip(.x, of: before.box)
        #expect(tools.session.undoName == "Flip")
        #expect(shapes(tools)[0].box == before.box)
        #expect(shapes(tools)[0].faces.flatMap(\.corners).contains([0, 32, 0]))
        tools.flip(.x, of: before.box)
        #expect(Set(shapes(tools)[0].faces.flatMap(\.corners)) == Set(before.faces.flatMap(\.corners)))
    }

    @Test("Two points in a flat view cut the brush, with either side or both kept", arguments: games)
    func clipping(game: GameID) throws {
        let tools = try open(game)
        let bytes = tools.session.document.bytes
        let brush = try #require(tools.session.selection.first)
        tools.addClipPoint(at: .flat(.top, [33, -10]), on: nil, grid: 16)
        #expect(tools.clipPoints.count == 1 && !tools.canClip)
        tools.addClipPoint(at: .flat(.top, [30, 50]), on: nil, grid: 16)
        #expect(tools.canClip)
        // Both parts are shown, and the one that stays is selected.
        #expect(shapes(tools).count == 2 && tools.session.selection.count == 1)
        #expect(tools.session.selection == [brush])
        let first = shapes(tools)[0].box
        tools.switchClipSide()
        // The part that stays is the brush itself.
        #expect(shapes(tools)[1].box == first && shapes(tools)[0].box != first)
        tools.finishClip(keepsBoth: false)
        #expect(shapes(tools).count == 1 && shapes(tools)[0].box.size == [32, 32, 16])
        #expect(tools.session.undoName == "Clip" && tools.clipPoints.isEmpty)
        #expect(tools.session.selection == [brush])
        tools.session.undo()
        #expect(tools.session.document.bytes == bytes)

        tools.addClipPoint(at: .flat(.top, [32, 0]), on: nil, grid: 16)
        tools.addClipPoint(at: .flat(.top, [0, 0]), on: nil, grid: 16)
        #expect(!tools.canClip && shapes(tools).count == 1)
        tools.moveClipPoint(1, to: .flat(.top, [64, 32]), on: nil, grid: 16)
        #expect(tools.canClip)
        tools.finishClip(keepsBoth: true)
        #expect(shapes(tools).count == 2 && tools.session.selection.count == 2)
        #expect(shapes(tools).allSatisfy { $0.problem == nil })
    }

    @Test("In 3D two points on a wall cut straight into it, and a third tilts the cut")
    func clippingSolid() throws {
        let tools = try open()
        let above = { (x: Double, y: Double) in
            PointerPlace.solid(try #require(PickRay(origin: [x, y, 100], direction: [0, 0, -1])))
        }
        let wall = { (x: Double, y: Double) in (point: MapPoint(x, y, 16), normal: SIMD3<Double>(0, 0, 1)) }
        tools.addClipPoint(at: try above(17, 0), on: wall(17, 0), grid: 16)
        tools.addClipPoint(at: try above(15, 33), on: wall(15, 33), grid: 16)
        #expect(tools.clipPoints == [[16, 0, 16], [16, 32, 16]])
        #expect(Set(shapes(tools).map(\.box.size.x)) == [16, 48])
        let floor = PointerPlace.solid(try #require(PickRay(origin: [32, 0, -100], direction: [0, 0, 1])))
        tools.addClipPoint(at: floor, on: (point: [32, 0, 0], normal: [0, 0, -1]), grid: 16)
        #expect(Set(shapes(tools).map(\.box.size.x)) == [32, 48])
        tools.cancel()
        #expect(tools.clipPoints.isEmpty && shapes(tools).count == 1)
    }

    @Test("Another change, another tool or undo ends a cut that isn't made")
    func leavingClip() throws {
        let tools = try open()
        tools.tool = .clip
        tools.addClipPoint(at: .flat(.top, [32, 0]), on: nil, grid: 16)
        tools.addClipPoint(at: .flat(.top, [32, 32]), on: nil, grid: 16)
        tools.tool = .select
        #expect(tools.clipPoints.isEmpty && shapes(tools).count == 1 && tools.session.undoName == "Add")
        tools.addClipPoint(at: .flat(.top, [32, 0]), on: nil, grid: 16)
        tools.addClipPoint(at: .flat(.top, [32, 32]), on: nil, grid: 16)
        tools.session.undo()
        #expect(!tools.canClip && tools.clipPoints.isEmpty)
        tools.finishClip(keepsBoth: false)
        #expect(shapes(tools).count == 1 && tools.session.undoName == "Add")
    }
}
