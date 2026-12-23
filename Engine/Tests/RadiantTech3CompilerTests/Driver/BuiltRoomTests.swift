// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEditor
import RadiantEntities
import RadiantGames
import RadiantGeometry
import RadiantMap
import Testing

@testable import RadiantTech3Compiler

/// A small level made with the editor's tools alone, and compiled (what T4.2 does by hand).
@MainActor
@Suite("A room built with the tools")
struct BuiltRoomTests {
    /// The tools of the map.
    private let tools = EditorTools(session: EditorSession(profile: .profile(for: .fakk2)))

    /// Draws a brush in the top view.
    ///
    /// - Parameters:
    ///   - low: A corner.
    ///   - high: The opposite corner.
    /// - Returns: The brush.
    /// - Throws: An error when nothing was drawn.
    @discardableResult
    private func draw(_ low: MapPoint, _ high: MapPoint) throws -> MapDocument.ObjectID {
        tools.beginDraw(at: .flat(.top, [low.x, low.y]), on: nil, depth: low.z...high.z, grid: 16)
        tools.drag(to: .flat(.top, [high.x, high.y]))
        tools.release()
        return try #require(tools.session.selection.first)
    }

    /// Builds two rooms with a doorway between them, a door, a light in each, a player start and a turned crate.
    ///
    /// - Returns: The ceiling.
    /// - Throws: An error when a tool doesn't do its work.
    private func build() throws -> MapDocument.ObjectID {
        let catalog = EntityCatalog([try BundledEntities.file(named: "fakk2")])
        tools.applyTexture("test/wall")
        try draw([-16, -16, -16], [528, 272, 0])
        let ceiling = try draw([-16, -16, 128], [528, 272, 144])
        // One wall is drawn and three are copies of it or of each other.
        try draw([-16, -16, 0], [0, 272, 128])
        tools.duplicate(by: [528, 0, 0])
        try draw([0, -16, 0], [512, 0, 128])
        tools.duplicate(by: [0, 272, 0])
        // The wall in the middle, with the doorway left open.
        try draw([256, 0, 0], [272, 96, 128])
        try draw([256, 160, 0], [272, 256, 128])
        try draw([256, 96, 96], [272, 160, 128])
        try draw([256, 96, 0], [272, 160, 96])
        tools.makeEntity(try #require(catalog["func_door"]))
        for x in [128.0, 384] { tools.addEntity(try #require(catalog["light"]), at: [x, 128, 96], grid: 8) }
        tools.addEntity(try #require(catalog["info_player_start"]), at: [64, 128, 24], grid: 8)
        try draw([384, 64, 0], [416, 96, 32])
        tools.setDetail(true)
        return ceiling
    }

    /// Compiles the map as it would be saved.
    ///
    /// - Returns: What the compiler made.
    /// - Throws: An error when the map is broken or leaks.
    private func compile() async throws -> MapCompileResult {
        let source = try MapSource(bytes: tools.session.document.bytes, file: "room.map")
        return try await MapCompiler.compile(
            document: source, shaders: try GeometryTestData.plainShaders(), file: "room.map")
    }

    @Test("Two rooms with a door, lights and a player start compile without a leak, and leak without the ceiling")
    func rooms() async throws {
        let ceiling = try build()
        let result = try await compile()
        let entities = result.bsp.entities
        for name in ["func_door", "light", "info_player_start"] { #expect(entities.contains("\"\(name)\"")) }

        tools.session.selection = [ceiling]
        #expect(tools.deleteSelection())
        await #expect(throws: (any Error).self) { try await compile() }
        tools.session.undo()
        _ = try await compile()
    }
}
