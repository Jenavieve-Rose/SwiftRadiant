// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantEditor

/// Selecting, moving and texturing single faces (4.2a, 4.2c, T4.1).
@MainActor
@Suite("Face tools")
struct FaceToolsTests {
    /// The games whose maps the tools are tried on.
    nonisolated static let games: [GameID] = [.quake, .quake2, .quake3, .fakk2]

    /// The position of the top in a brush that fills a box.
    static let top = 0

    /// The position of the east side.
    static let east = 2

    /// Opens a map with two boxes side by side, 64 units wide.
    ///
    /// - Parameter game: The map's game.
    /// - Returns: The tools and the boxes.
    /// - Throws: An error when the map can't hold them.
    func open(_ game: GameID = .quake3) throws -> (tools: EditorTools, brushes: [MapDocument.ObjectID]) {
        let session = EditorSession(profile: .profile(for: game))
        let world = try #require(session.document.world?.id)
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            for x in [0.0, 128] {
                var box = MapDocument.Brush.filling(
                    MapBox(minimum: [x, 0, 0], maximum: [x + 64, 64, 64]), like: nil, format: document.format)
                for index in box.faces.indices {
                    box.faces[index].texture = "old"
                    if document.dialect.hasFaceFlags {
                        box.faces[index].flags = MapSurfaceFlags(contents: 0, surfaceFlags: 0, value: 0)
                    }
                }
                ids += try document.add([.brush(box)], to: world)
            }
        }
        let tools = EditorTools(session: session)
        tools.textureFacts = { name in
            switch name {
            case "old": TextureFacts(size: [64, 64], surfaceFlags: 1 << 5, contentFlags: 1, value: 0)
            case "lamp": TextureFacts(size: [32, 128], surfaceFlags: 1 << 0, contentFlags: 1, value: 300)
            default: TextureFacts(size: [128, 128])
            }
        }
        return (tools, ids)
    }

    /// Returns a face.
    ///
    /// - Parameters:
    ///   - brush: Its brush.
    ///   - index: Its position.
    ///   - tools: The map's tools.
    /// - Returns: The face.
    /// - Throws: An error when there is none.
    func face(
        _ brush: MapDocument.ObjectID, _ index: Int, _ tools: EditorTools
    ) throws -> MapDocument.Face {
        for case .brush(let found) in tools.session.document.entities.flatMap(\.primitives) where found.id == brush {
            return found.faces[index]
        }
        throw MapEditError.noEntity
    }

    @Test(
        "Make Detail sets the game's flag on every face and nothing else, and Quake has no such thing", arguments: games
    )
    func detail(game: GameID) throws {
        let (tools, brushes) = try open(game)
        let before = tools.session.document.bytes
        tools.session.selection = [brushes[0]]
        guard tools.session.profile.features.contains(.detailBrushes) else {
            #expect(!tools.canSetDetail)
            tools.setDetail(true)
            #expect(tools.session.document.bytes == before)
            return
        }
        let bit = try #require(tools.session.profile.contentFlags.first { $0.name == "detail" }).bits
        #expect(tools.canSetDetail && SelectionFacts(tools.session).brushKind == "Structural")
        tools.setDetail(true)
        for index in 0..<6 {
            let flags = try #require(try face(brushes[0], index, tools).flags)
            #expect(flags == MapSurfaceFlags(contents: Int32(bitPattern: bit), surfaceFlags: 0, value: 0))
        }
        #expect(SelectionFacts(tools.session).brushKind == "Detail" && tools.session.undoName == "Make Detail")
        tools.session.selection = Set(brushes)
        #expect(SelectionFacts(tools.session).brushKind == "Mixed")
        tools.setDetail(false)
        #expect(SelectionFacts(tools.session).brushKind == "Structural" && tools.session.document.bytes == before)
        // A whole brush is detail or not, so single faces don't offer it.
        tools.session.faces = [MapFaceID(brush: brushes[0], index: 0)]
        #expect(!tools.canSetDetail)
    }

    /// Returns the textures of a brush.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - tools: The map's tools.
    /// - Returns: The names, one for each face.
    /// - Throws: An error when there is no such brush.
    func textures(_ brush: MapDocument.ObjectID, _ tools: EditorTools) throws -> [String] {
        try (0..<6).map { try face(brush, $0, tools).texture }
    }

    // MARK: Selecting

    @Test("Faces and objects are never selected at once, and undo brings the faces back")
    func selecting() throws {
        let (tools, brushes) = try open()
        let session = tools.session
        session.selection = [brushes[0]]
        let top = MapFaceID(brush: brushes[0], index: Self.top)
        session.faces = [top]
        #expect(session.selection.isEmpty && session.faces == [top])
        tools.applyTexture("new")
        session.faces = []
        session.undo()
        #expect(session.faces == [top])
        session.selection = [brushes[1]]
        #expect(session.faces.isEmpty)
    }

    @Test("A face that isn't in the map can't be selected, and a removed brush takes its faces with it")
    func gone() throws {
        let (tools, brushes) = try open()
        let session = tools.session
        session.faces = [MapFaceID(brush: brushes[0], index: 6), MapFaceID(brush: brushes[1], index: 5)]
        #expect(session.faces == [MapFaceID(brush: brushes[1], index: 5)])
        try session.edit("Delete") { document throws(MapEditError) in try document.remove([brushes[1]]) }
        #expect(session.faces.isEmpty)
    }

    // MARK: Moving a wall

    @Test("A dragged face moves its wall onto the grid, and the others stay", arguments: games)
    func moving(game: GameID) throws {
        let (tools, brushes) = try open(game)
        let east = MapFaceID(brush: brushes[0], index: Self.east)
        tools.session.faces = [east]
        tools.beginFaceMove(east, at: .flat(.top, [66, 20]), grid: 16)
        tools.drag(to: .flat(.top, [99, 90]))
        tools.release()
        #expect(tools.session.undoName == "Move Face")
        #expect(box(brushes[0], tools) == MapBox(minimum: .zero, maximum: [96, 64, 64]))
        #expect(tools.session.faces == [east])
        // Past the other side there is no brush, so the wall stays where it last could be.
        tools.beginFaceMove(east, at: .flat(.top, [96, 20]), grid: 16)
        tools.drag(to: .flat(.top, [40, 20]))
        tools.drag(to: .flat(.top, [-40, 20]))
        tools.release()
        #expect(box(brushes[0], tools)?.maximum.x == 40.0.rounded(to: 16))
    }

    @Test("A face can't be dragged in a view that looks straight at it")
    func headOn() throws {
        let (tools, brushes) = try open()
        tools.beginFaceMove(MapFaceID(brush: brushes[0], index: Self.top), at: .flat(.top, [10, 10]), grid: 16)
        #expect(!tools.isDragging)
    }

    /// Returns the box around a brush.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - tools: The map's tools.
    /// - Returns: The box, or `nil` when there is no such brush.
    private func box(_ brush: MapDocument.ObjectID, _ tools: EditorTools) -> MapBox? {
        for case .brush(let found) in tools.session.document.entities.flatMap(\.primitives) where found.id == brush {
            return BrushShape(found, dialect: tools.session.profile.map).box
        }
        return nil
    }
}

extension Double {
    /// Rounds to a multiple.
    ///
    /// - Parameter step: The step.
    /// - Returns: The nearest multiple.
    fileprivate func rounded(to step: Double) -> Double { (self / step).rounded(.toNearestOrAwayFromZero) * step }
}
