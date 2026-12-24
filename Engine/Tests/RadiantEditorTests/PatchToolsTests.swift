// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantEditor

/// The Patch menu's commands and the Bend tool, on a map (5.3, T5.1).
@MainActor
@Suite("Curve tools")
struct PatchToolsTests {
    /// The games that have curves, whose maps differ in how a curve is written.
    nonisolated static let games: [GameID] = [.quake3, .fakk2]

    /// The box of the brushes.
    private static let box = MapBox(minimum: [-32, -32, 0], maximum: [32, 32, 128])

    /// Opens a map with a brush, which is selected.
    ///
    /// - Parameters:
    ///   - game: The map's game.
    ///   - boxes: The brushes' boxes.
    /// - Returns: The map's tools.
    /// - Throws: An error when the map can't hold it.
    private func open(_ game: GameID = .quake3, _ boxes: [MapBox] = [Self.box]) throws -> EditorTools {
        let session = EditorSession(profile: .profile(for: game))
        let world = try #require(session.document.world?.id)
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            let model = MapDocument.Brush.filling(boxes[0], like: nil, format: document.format).faces[0]
            var face = model
            face.texture = "test/pipe"
            ids = try document.add(
                boxes.map { .brush(.filling($0, like: face, format: document.format)) }, to: world)
        }
        session.selection = Set(ids)
        let tools = EditorTools(session: session)
        tools.textureFacts = { _ in TextureFacts(size: [128, 128]) }
        return tools
    }

    /// Returns the map's curves as the game reads its file.
    ///
    /// - Parameter tools: The map's tools.
    /// - Returns: The curves.
    /// - Throws: An error when the file can't be read.
    private func patches(_ tools: EditorTools) throws -> [MapPatch] {
        let document = tools.session.document
        let read = try MapDocument(bytes: document.bytes, file: "test.map", dialect: document.dialect)
        return read.entities.flatMap(\.primitives).compactMap { primitive in
            if case .patch(let patch) = primitive { patch.shape } else { nil }
        }
    }

    /// Returns the box around a curve's control points.
    ///
    /// - Parameter patch: The curve.
    /// - Returns: The box.
    private func box(_ patch: MapPatch) -> MapBox { MapBox(containing: patch.columns.joined().map(\.position)) }

    @Test("Each command does its work in one step to undo", arguments: games)
    func commands(game: GameID) throws {
        let commands: [(name: String, count: Int, run: (EditorTools) -> Void)] = [
            ("Cap", 3, { $0.capPatches(.ends) }), ("Cap", 5, { $0.capPatches(.corners) }),
            ("Thicken", 4, { _ = $0.thickenPatches(by: 8, closesEdges: true) }),
            ("Insert Columns", 1, { $0.insertPoints(.columns) }), ("Insert Rows", 1, { $0.insertPoints(.rows) }),
            ("Remove Columns", 1, { $0.removePoints(.columns) }),
            ("Turn Inside Out", 1, { $0.turnPatchesInsideOut() }),
        ]
        for command in commands {
            let tools = try open(game)
            let brush = tools.session.document.bytes
            #expect(tools.canMakePatches && !tools.canEditPatches)
            tools.makePatches(.cylinder, along: nil)
            #expect(tools.session.undoName == "New Patch" && tools.canEditPatches && !tools.canMakePatches)
            let before = tools.session.document.bytes
            #expect(try patches(tools).map(\.texture) == ["test/pipe"])
            #expect(try patches(tools).map(box) == [Self.box])

            command.run(tools)
            #expect(tools.refusal == nil && tools.session.undoName == command.name)
            #expect(try patches(tools).count == command.count, "\(command.name)")
            #expect(tools.session.selection.count == command.count)
            #expect(tools.session.document.bytes != before)
            #expect(try patches(tools).allSatisfy { $0.texture == "test/pipe" })
            tools.session.undo()
            #expect(tools.session.document.bytes == before)
            tools.session.undo()
            #expect(tools.session.document.bytes == brush && tools.canMakePatches)
        }
    }

    @Test("Every new curve and what is made of it has its picture as large as on a wall")
    func pictures() throws {
        for (game, turns) in [(GameID.quake3, 4.0), (.fakk2, 2)] {
            let tools = try open(game, [MapBox(minimum: .zero, maximum: [256, 256, 256])])
            tools.makePatches(.sheet, along: nil, points: [5, 3])
            let sheet = try #require(try patches(tools).first)
            #expect(sheet.width == 5 && sheet.height == 3)
            let places = sheet.columns.joined().map(\.textureCoordinate)
            #expect(places.map(\.x).max() == turns && places.map(\.y).max() == turns)
            tools.session.undo()
            tools.makePatches(.cylinder, along: nil)
            tools.capPatches(.ends)
            for cap in try patches(tools).dropFirst() {
                let places = cap.columns.joined().map(\.textureCoordinate)
                let size = (places.map(\.x).max() ?? 0) - (places.map(\.x).min() ?? 0)
                #expect(abs(size - turns) < 1e-6)
            }
        }
    }

    @Test("Several brushes become curves at once, each in its place and its entity")
    func several() throws {
        let far = Self.box.moved(by: [256, 0, 0])
        let tools = try open(.quake3, [Self.box, far])
        tools.makePatches(.halfCylinder, along: .y)
        #expect(Set(try patches(tools).map { box($0).minimum.x }) == [-32, 224])
        #expect(tools.session.selection.count == 2)
        tools.insertPoints(.rows)
        #expect(try patches(tools).allSatisfy { $0.height == 5 })
    }

    @Test("A command that can't be done says why and changes nothing")
    func refusals() throws {
        let tools = try open()
        tools.makePatches(.sheet, along: nil)
        let before = tools.session.version
        tools.capPatches(.ends)
        #expect(tools.refusal == .nothingToCap)
        tools.removePoints(.columns)
        #expect(tools.refusal == .tooFewPoints)
        #expect(tools.thickenPatches(by: 0, closesEdges: true) == .shapes(.wallsTooThin))
        #expect(tools.session.version == before)
        for _ in 0..<14 { tools.insertPoints(.columns) }
        #expect(tools.refusal == nil)
        tools.insertPoints(.columns)
        #expect(tools.refusal == .tooManyPoints)

        // The caps are there already.
        let capped = try open()
        capped.makePatches(.cylinder, along: nil)
        capped.capPatches(.ends)
        capped.capPatches(.ends)
        #expect(capped.refusal == .nothingToCap)
        #expect(try patches(capped).count == 3)
    }

    @Test("Games without curves make none")
    func noCurves() throws {
        for game in [GameID.quake, .quake2] {
            let tools = try open(game)
            #expect(!tools.canMakePatches)
            tools.makePatches(.cylinder, along: nil)
            #expect(try patches(tools).isEmpty)
        }
    }

    // MARK: Points

    @Test("The Vertices tool moves a curve's points, and those of a seam together")
    func points() throws {
        let tools = try open()
        tools.makePatches(.cylinder, along: nil)
        tools.tool = .vertices
        // Eight around in three rows: the ninth column lies on the first.
        #expect(tools.cornerHandles.count == 24)
        let seam = try #require(tools.cornerHandles.first { $0.place == [-32, 0, 128] })
        tools.beginCornerMove(seam, at: .flat(.top, [-32, 0]), grid: 16)
        tools.drag(to: .flat(.top, [-64, 0]))
        tools.release()
        #expect(tools.session.undoName == "Move Vertices")
        let patch = try #require(try patches(tools).first)
        let moved = patch.columns.joined().filter { $0.position == [-64, 0, 128] }
        #expect(moved.count == 2 && patch.columns[0][2] == moved[0] && patch.columns[8][2] == moved[1])
        #expect(tools.chosenHandles.map(\.place) == [[-64, 0, 128]])
        tools.tool = .edges
        #expect(tools.cornerHandles.isEmpty)
    }

    @Test("Points are added and taken away beside the chosen one")
    func chosenPoint() throws {
        let tools = try open()
        tools.makePatches(.sheet, along: .z, points: [5, 3])
        tools.tool = .vertices
        tools.chosenHandles = Set(tools.cornerHandles.filter { $0.place.x == 16 && $0.place.y == 0 })
        tools.insertPoints(.columns)
        let places = try #require(try patches(tools).first).columns.map { $0[0].position.x }
        #expect(places == [-32, -16, 0, 8, 16, 24, 32])
    }

    // MARK: Bending

    @Test("A pipe is bent by a drag around it, from the end that is nearer to the pointer")
    func bend() throws {
        let tools = try open()
        tools.makePatches(.cylinder, along: nil)
        let before = tools.session.document.bytes
        tools.tool = .bend
        #expect(tools.bendAxes == [.x, .y])
        // In the front view z is up and x to the right; the pointer goes a quarter around from the top.
        tools.beginBend(.y, at: .flat(.front, [0, 128]))
        tools.drag(to: .flat(.front, [64, 128]))
        #expect(tools.turnedDegrees == 45)
        tools.drag(to: .flat(.front, [64, 64]))
        #expect(tools.turnedDegrees == 90)
        tools.release()
        #expect(tools.session.undoName == "Bend")
        let patch = try #require(try patches(tools).first)
        #expect(patch.columns.allSatisfy { $0[0].position.z == 0 && $0[2].position.x == 64 })
        tools.session.undo()
        #expect(tools.session.document.bytes == before)

        tools.beginBend(.y, at: .flat(.front, [0, 0]))
        tools.drag(to: .flat(.front, [-64, 64]))
        tools.release()
        let other = try #require(try patches(tools).first)
        #expect(other.columns.allSatisfy { $0[2].position.z == 128 && $0[0].position.x == -64 })
    }

    @Test("A bend back to where it began changes nothing, and brushes can't be bent")
    func noBend() throws {
        let tools = try open()
        tools.tool = .bend
        #expect(tools.bendAxes.isEmpty)
        tools.beginBend(.y, at: .flat(.front, [0, 128]))
        #expect(!tools.isDragging)
        tools.makePatches(.cylinder, along: nil)
        let before = tools.session.version
        tools.beginBend(.y, at: .flat(.front, [0, 128]))
        tools.drag(to: .flat(.front, [64, 64]))
        tools.drag(to: .flat(.front, [0, 128]))
        tools.release()
        #expect(tools.session.version == before && tools.session.undoName == "New Patch")
    }

    @Test("A sheet can be bent along either side")
    func bendSheet() throws {
        let tools = try open(.quake3, [MapBox(minimum: .zero, maximum: [128, 64, 8])])
        tools.makePatches(.sheet, along: nil)
        #expect(tools.bendAxes.isEmpty)
        tools.tool = .bend
        #expect(tools.bendAxes == [.x, .y, .z])
    }
}
