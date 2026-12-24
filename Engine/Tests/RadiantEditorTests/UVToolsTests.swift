// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantEditor

/// Drags in the UV editor, on maps of the four games (5.4, T5.9).
@MainActor
@Suite("UV editor drags")
struct UVToolsTests {
    /// Opens a map with a box of 64 units whose top is selected, with a picture of 64 pixels on it.
    ///
    /// - Parameters:
    ///   - game: The map's game.
    ///   - isCurve: Whether the box becomes a curve, which is selected then.
    /// - Returns: The map's tools.
    /// - Throws: An error when the map can't hold it.
    private func open(_ game: GameID = .quake3, isCurve: Bool = false) throws -> EditorTools {
        let session = EditorSession(profile: .profile(for: game))
        let world = try #require(session.document.world?.id)
        var ids: [MapDocument.ObjectID] = []
        try session.edit("Add") { document throws(MapEditError) in
            let box = MapBox(minimum: .zero, maximum: [64, 64, 64])
            ids = try document.add([.brush(.filling(box, like: nil, format: document.format))], to: world)
        }
        let tools = EditorTools(session: session)
        tools.textureFacts = { _ in TextureFacts(size: [64, 64]) }
        session.selection = Set(ids)
        if isCurve {
            tools.makePatches(.sheet, along: .z)
        } else {
            session.selection = []
            session.faces = [MapFaceID(brush: ids[0], index: 0)]
        }
        tools.fitTexture()
        return tools
    }

    /// Returns where the picture that is shown first begins, which differs from format to format.
    ///
    /// - Parameter tools: The map's tools, before a drag.
    /// - Returns: The place, in whole pictures.
    private func corner(_ tools: EditorTools) -> SIMD2<Double> {
        (tools.textureOutline?.low ?? .zero).rounded(.toNearestOrAwayFromZero)
    }

    /// Returns the box around the outline that the UV editor shows.
    ///
    /// - Parameters:
    ///   - tools: The map's tools.
    ///   - base: Where to count from.
    /// - Returns: The smallest and the largest place on the picture.
    /// - Throws: An error when nothing is shown.
    private func box(_ tools: EditorTools, _ base: SIMD2<Double>) throws -> [SIMD2<Double>] {
        let outline = try #require(tools.textureOutline)
        return [outline.low - base, outline.high - base].map { ($0 * 1e6).rounded(.toNearestOrAwayFromZero) / 1e6 }
    }

    /// Does a whole drag.
    ///
    /// - Parameters:
    ///   - handle: What is taken hold of.
    ///   - start: Where the pointer begins, from the corner of the picture that is shown.
    ///   - end: Where it ends.
    ///   - tools: The map's tools.
    ///   - modifiers: The keys that are held.
    private func drag(
        _ handle: TextureHandle, _ start: SIMD2<Double>, _ end: SIMD2<Double>, _ tools: EditorTools,
        _ modifiers: DragModifiers = []
    ) {
        let base = corner(tools)
        tools.beginTextureDrag(handle, at: base + start, grid: 0.125)
        tools.dragTexture(to: base + (start + end) / 2, modifiers: modifiers)
        tools.dragTexture(to: base + end, modifiers: modifiers)
        tools.release()
    }

    @Test("A drag shifts, scales or turns the texture, in one undo step", arguments: FaceToolsTests.games)
    func everyGame(game: GameID) throws {
        let isWithCurves = GameProfile.profile(for: game).features.contains(.patches)
        for isCurve in isWithCurves ? [false, true] : [false] {
            let tools = try open(game, isCurve: isCurve)
            let base = corner(tools)
            #expect(try box(tools, base) == [.zero, .one])
            let before = tools.session.document.bytes

            drag(.inside, [0.5, 0.5], [0.76, 0.24], tools)
            #expect(try box(tools, base) == [[0.25, -0.25], [1.25, 0.75]])
            #expect(tools.session.undoName == "Shift Texture")
            tools.session.undo()
            #expect(tools.session.document.bytes == before)

            drag(.edge([1, 1]), [1, 1], [2.02, 1.49], tools)
            #expect(try box(tools, base) == [.zero, [2, 1.5]])
            #expect(tools.session.undoName == "Scale Texture")
            tools.session.undo()

            drag(.edge([-1, 0]), [0, 0.5], [0.5, 3], tools)
            #expect(try box(tools, base) == [[0.5, 0], [1, 1]])
            tools.session.undo()

            drag(.ring, [1.5, 0.5], [0.5, 1.5], tools)
            #expect(try box(tools, base) == [.zero, .one])
            #expect(tools.session.undoName == "Rotate Texture")
            #expect(tools.session.document.bytes != before)
            tools.session.undo()
            #expect(tools.session.document.bytes == before)
        }
    }

    @Test("Turning goes in steps of 15°, or freely with Command")
    func steps() throws {
        let tools = try open()
        let (base, version) = (corner(tools), tools.session.version)
        tools.beginTextureDrag(.ring, at: base + [1.5, 0.5], grid: 0.125)
        tools.dragTexture(to: base + [1.5, 0.75])
        #expect(tools.turnedDegrees == 15)
        tools.dragTexture(to: base + [1.5, 0.75], modifiers: .free)
        #expect(abs((tools.turnedDegrees ?? 0) - 14.036) < 0.001)
        tools.cancel()
        #expect(tools.session.version == version && tools.turnedDegrees == nil)
    }

    @Test("Command moves by whole pixels, and Shift keeps to one axis or the proportions")
    func keys() throws {
        let tools = try open()
        let base = corner(tools)
        drag(.inside, [0.5, 0.5], [0.61, 0.52], tools, .free)
        #expect(try box(tools, base)[0] == [7.0 / 64, 1.0 / 64])
        tools.session.undo()
        drag(.inside, [0.5, 0.5], [0.76, 0.7], tools, .straight)
        #expect(try box(tools, base)[0] == [0.25, 0])
        tools.session.undo()
        drag(.edge([1, 1]), [1, 1], [2, 1.2], tools, .straight)
        #expect(try box(tools, base) == [.zero, [2, 2]])
        tools.session.undo()
        // A wall can't become smaller than a pixel, or turn over.
        drag(.edge([1, 1]), [1, 1], [-3, -3], tools)
        #expect(try box(tools, base)[1].min() > 0)
    }

    @Test("A drag that ends where it began changes nothing")
    func noDrag() throws {
        let tools = try open()
        let version = tools.session.version
        drag(.inside, [0.5, 0.5], [0.51, 0.49], tools)
        #expect(tools.session.version == version && tools.session.undoName != "Shift Texture")
    }

    @Test("The editor shows chosen faces and curves with the first one's texture, and no whole brushes")
    func shown() throws {
        let tools = try open()
        let brush = try #require(tools.session.faces.first?.brush)
        tools.session.faces.insert(MapFaceID(brush: brush, index: 2))
        #expect(tools.textureOutline?.walls.count == 2)
        tools.session.faces = [MapFaceID(brush: brush, index: 2)]
        tools.applyTexture("other")
        tools.session.faces.insert(MapFaceID(brush: brush, index: 0))
        let outline = try #require(tools.textureOutline)
        #expect(outline.walls.count == 1 && outline.texture != "other")
        tools.session.faces = []
        tools.session.selection = [brush]
        #expect(tools.textureOutline == nil)
        tools.beginTextureDrag(.inside, at: .zero, grid: 0.125)
        #expect(!tools.isDragging)

        let curve = try open(isCurve: true)
        #expect(curve.textureOutline?.walls.isEmpty == true && curve.textureOutline?.nets.count == 6)
    }

    @Test("Rotate 90° and Flip keep each face's middle, whatever is selected")
    func commands() throws {
        let tools = try open()
        let (base, before) = (corner(tools), tools.session.document.bytes)
        for _ in 0..<4 { tools.turnTexture() }
        #expect(try box(tools, base) == [.zero, .one])
        #expect(tools.session.document.bytes == before && tools.session.undoName == "Rotate Texture")
        tools.flipTexture(isVertical: false)
        #expect(try box(tools, base) == [.zero, .one] && tools.session.undoName == "Flip Texture")
        #expect(tools.session.document.bytes != before)
        tools.flipTexture(isVertical: false)
        #expect(try box(tools, base) == [.zero, .one])
    }
}
