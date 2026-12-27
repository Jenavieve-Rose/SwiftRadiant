// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantCompile
import RadiantEditor
import RadiantGames
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantInterface

/// The file through which a running game learns of changed entities.
@Suite("Following a running game")
@MainActor
struct LiveLinkTests {
    /// Whether the game still runs, which a test ends.
    @MainActor private final class Game {
        /// Whether it runs.
        var isRunning = true
    }

    /// The folder for the file.
    private let workspace: TemporaryWorkspace

    /// A map with a lamp.
    private let session: EditorSession

    /// The link.
    private let link: LiveLink

    /// The compiled map.
    private let entities: LiveEntities

    /// Makes the map and what a compiler wrote for it.
    init() throws {
        workspace = try TemporaryWorkspace()
        let profile = GameProfile.profile(for: .fakk2)
        session = EditorSession(profile: profile)
        try session.edit("New Lamp") { document throws(MapEditError) in
            let pairs = [("classname", "script_origin"), ("origin", "8 0 0")]
            try document.addEntity(MapDocument.Entity(pairs: pairs.map { .init(key: $0.0, value: $0.1) }))
        }
        let document = session.document
        link = LiveLink(of: session, in: workspace.root, interval: .milliseconds(10))
        entities = LiveEntities(
            document: document,
            entities: document.entities.enumerated().map { place, entity in
                CompiledEntity(source: place, pairs: entity.pairs.map { .init(key: $0.key, value: $0.value) })
            },
            entityText: "", rules: try #require(profile.launch.live))
    }

    /// Moves the lamp.
    private func move(to origin: String) throws {
        let lamp = session.document.entities[1].id
        try session.edit("Move") { document throws(MapEditError) in
            try document.updateEntities([lamp]) { entity throws(MapEditError) in
                try entity.setValue(origin, forKey: "origin")
            }
        }
    }

    /// What the file holds.
    private func text(_ file: URL) -> String { (try? String(contentsOf: file, encoding: .utf8)) ?? "" }

    @Test("A change goes into the file, the game's answer is seen, and the file goes with the game")
    func follows() async throws {
        let game = Game()
        let file = try link.prepare(entities)
        #expect(text(file) == "editorchanges 1 revision 1 map cbf29ce484222325\n")
        link.follow { game.isRunning }
        #expect(link.state == .started)
        try move(to: "8 0 32")
        try await wait { text(file).contains("8 0 32") }
        #expect(text(file).hasPrefix("editorchanges 1 revision 2 ") && link.changes.areForGame)
        #expect(link.state == .started, "Nobody has answered")

        let answer = file.appendingPathExtension("answer")
        try Data("2\n".utf8).write(to: answer)
        try await wait { link.state == .following }
        session.undo()
        try await wait { text(file) == "editorchanges 1 revision 3 map cbf29ce484222325\n" }

        game.isRunning = false
        try await wait { link.state == .off }
        #expect(try FileManager.default.contentsOfDirectory(atPath: workspace.root.path()).isEmpty)
    }

    @Test("When the file can't be written, the link ends and nothing says that the game follows")
    func unwritable() async throws {
        let file = try link.prepare(entities)
        try Data("1\n".utf8).write(to: file.appendingPathExtension("answer"))
        link.follow { true }
        try await wait { link.state == .following }
        try FileManager.default.removeItem(at: workspace.root)
        try move(to: "8 0 32")
        try await wait { link.state == .off }
    }

    @Test("The last game is followed until the next one has started, and a start that fails leaves no file")
    func next() async throws {
        func isThere(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path()) }
        let first = try link.prepare(entities)
        link.follow { true }
        let second = try link.prepare(entities)
        #expect(link.state == .started && isThere(first) && isThere(second))
        link.discard()
        #expect(link.state == .started && isThere(first) && !isThere(second))
        let third = try link.prepare(entities)
        link.follow { true }
        #expect(link.state == .started && !isThere(first) && isThere(third))
        link.follow { true }
        #expect(link.state == .off && !isThere(third), "A game that can't take changes isn't followed")
    }

    @Test("A map that is closed takes its file along, and the next game gets a file of its own")
    func ends() async throws {
        let first = try link.prepare(entities)
        link.follow { true }
        link.end()
        #expect(link.state == .off && !FileManager.default.fileExists(atPath: first.path()))
        let second = try link.prepare(entities)
        #expect(second != first)
        link.follow { true }
        #expect(link.state == .started)
        link.end()
    }
}
