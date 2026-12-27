// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantEditor
import RadiantGames
import RadiantTestSupport
import Testing

@testable import RadiantInterface

/// A window with a small room, and a folder with links to the game's archives, into which maps are compiled.
///
/// The game's own folder is only read.
///
/// ```swift
/// let window = try await CompileWindow.open()
/// #expect(await window.model.compile())
/// ```
@MainActor
struct CompileWindow {
    /// The window's state.
    let model: MapWindowModel

    /// The folder the game's files are in.
    let workspace: TemporaryWorkspace

    /// The state of the map's compiles.
    ///
    /// - Throws: An error when the window has no map.
    var compile: CompileModel { get throws { try #require(model.map?.compile) } }

    /// The map as it is edited.
    ///
    /// - Throws: An error when the window has no map.
    var session: EditorSession { get throws { try #require(model.map?.session) } }

    /// Where the compiled map goes.
    var output: URL { workspace.root.appending(path: "Game/fakk/maps/room.bsp") }

    /// The walls of a room, with a pillar that divides it into parts, and the ceiling last.
    private static let walls: [(SIMD3<Double>, SIMD3<Double>)] = [
        ([-16, -16, -16], [272, 272, 0]), ([-16, -16, 0], [0, 272, 128]), ([256, -16, 0], [272, 272, 128]),
        ([0, -16, 0], [256, 0, 128]), ([0, 256, 0], [256, 272, 128]), ([112, 112, 0], [144, 144, 128]),
        ([-16, -16, 128], [272, 272, 144]),
    ]

    /// Opens a room in a window of its own.
    ///
    /// - Returns: The window.
    /// - Throws: An error when the files can't be made.
    static func open() async throws -> CompileWindow {
        let workspace = try TemporaryWorkspace()
        let base = workspace.root.appending(path: "Game/fakk")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let game = try #require(InstalledGame.fakk2.directory).appending(path: "fakk")
        let names = try FileManager.default.contentsOfDirectory(atPath: game.path(percentEncoded: false))
        for name in names where name.lowercased().hasSuffix(".pk3") {
            try FileManager.default.createSymbolicLink(
                at: base.appending(path: name),
                withDestinationURL: game.appending(path: name).resolvingSymlinksInPath())
        }
        let defaults = try #require(UserDefaults(suiteName: "CompileTests-\(UUID().uuidString)"))
        let library = GameLibrary(defaults: defaults)
        await library.choose(workspace.root.appending(path: "Game"), for: .fakk2)
        return try await open("room.map", start: "64 64 32", library: library, workspace: workspace)
    }

    /// Opens another room in a second window of the same app.
    ///
    /// - Parameters:
    ///   - path: The map's file in the workspace.
    ///   - start: Where the player starts, which tells the compiled maps apart.
    /// - Returns: The window.
    /// - Throws: An error when the file can't be made.
    func openAnother(_ path: String, start: String) async throws -> CompileWindow {
        try await Self.open(path, start: start, library: model.library, workspace: workspace)
    }

    /// Writes a room and opens it in a window of its own.
    ///
    /// - Parameters:
    ///   - path: The map's file in the workspace.
    ///   - start: Where the player starts.
    ///   - library: The games that are set up.
    ///   - workspace: The folder of the files.
    /// - Returns: The window.
    /// - Throws: An error when the file can't be made.
    private static func open(
        _ path: String, start: String, library: GameLibrary, workspace: TemporaryWorkspace
    ) async throws -> CompileWindow {
        let text =
            "{\n\"classname\" \"worldspawn\"\n" + walls.map(brush).joined() + "}\n"
            + "{\n\"classname\" \"info_player_start\"\n\"origin\" \"\(start)\"\n}\n"
        let file = try workspace.write(Data(text.utf8), to: path)
        let model = MapWindowModel(library: library)
        await model.open(file, for: .fakk2)
        return CompileWindow(model: model, workspace: workspace)
    }

    /// Writes a box as the text of a brush.
    ///
    /// - Parameters:
    ///   - a: The lower corner.
    ///   - b: The upper corner.
    /// - Returns: The text, with the compiler's own texture on every side.
    private static func brush(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> String {
        let sides = [
            "( \(a.x) 0 0 ) ( \(a.x) 1 0 ) ( \(a.x) 0 1 )", "( \(b.x) 0 0 ) ( \(b.x) 0 1 ) ( \(b.x) 1 0 )",
            "( 0 \(a.y) 0 ) ( 0 \(a.y) 1 ) ( 1 \(a.y) 0 )", "( 0 \(b.y) 0 ) ( 1 \(b.y) 0 ) ( 0 \(b.y) 1 )",
            "( 0 0 \(a.z) ) ( 1 0 \(a.z) ) ( 0 1 \(a.z) )", "( 0 0 \(b.z) ) ( 0 1 \(b.z) ) ( 1 0 \(b.z) )",
        ]
        return "{\n" + sides.map { "\($0) general/caulk 0 0 0 1 1 0 0 0\n" }.joined() + "}\n"
    }
}
