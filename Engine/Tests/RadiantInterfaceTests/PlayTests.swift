// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantCompile
import RadiantEditor
import RadiantGames
import RadiantMap
import RadiantTestSupport
import Testing

@testable import RadiantInterface

/// Playing from the map's window, with a stand-in for the game.
@Suite("Playing from the window", .tags(.retailData), InstalledGame.fakk2.enabled)
@MainActor
struct PlayTests {
    /// A game that only knows whether it runs.
    ///
    /// ``Starter`` makes one with each start. A test ends it by setting ``isRunning``, as a player would by quitting.
    @MainActor private final class StandIn: RunningGame {
        /// The name that messages show.
        let name = "Game"

        /// A Boolean value that indicates whether the game hasn't ended yet.
        var isRunning = true

        /// A Boolean value that indicates whether the game quits when it is asked to.
        var isPolite = true

        /// Ends the game, unless it isn't polite.
        func quit() async { if isPolite { isRunning = false } }
    }

    /// What starts the stand-ins in place of the system.
    ///
    /// It counts the starts, and can hold one up so that a test can do something meanwhile.
    @MainActor private final class Starter {
        /// The games that were started, the first one first, each with its words.
        private(set) var games: [(game: StandIn, words: [String])] = []

        /// A Boolean value that indicates whether starts wait until this is `false` again.
        var isSlow = false

        /// The number of starts that have begun, also of those that wait.
        private(set) var begun = 0

        /// Starts a stand-in and returns it.
        ///
        /// - Parameter words: The words that the game would get.
        /// - Returns: The stand-in, which runs.
        func start(_ words: [String]) async -> StandIn {
            begun += 1
            while isSlow { try? await Task.sleep(for: .milliseconds(5)) }
            let game = StandIn()
            games.append((game, words))
            return game
        }
    }

    /// The window with the room.
    private let window: CompileWindow

    /// What starts the games.
    private let starter = Starter()

    /// Creates a window whose game is played with a stand-in.
    ///
    /// - Throws: An error when the files can't be made.
    init() async throws {
        window = try await CompileWindow.open()
        let library = window.model.library
        library.launcher = GameLauncher(after: nil, patience: .milliseconds(100)) { [starter] _, words in
            await starter.start(words)
        }
        let app = window.workspace.root.appending(path: "Game.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        #expect(await library.chooseProgram(app, for: .fakk2) != nil)
    }

    /// Adds an entity to the map.
    ///
    /// - Parameters:
    ///   - session: The map.
    ///   - name: The entity's class.
    /// - Throws: An error when the map can't take it.
    private func edit(_ session: EditorSession, _ name: String = "info_null") throws {
        try session.edit("Add") { document throws(MapEditError) in
            try document.addEntity(.init(pairs: [.init(key: "classname", value: name)]))
        }
    }

    /// Returns the file through which a game that was started learns of changes.
    ///
    /// - Parameter index: The game's position among those that were started.
    /// - Returns: The file's path.
    /// - Throws: An error when the game wasn't told one.
    private func changes(of index: Int) throws -> String {
        let words = starter.games[index].words
        return words[try #require(words.firstIndex(of: "sv_editorFile")) + 1]
    }

    @Test("A map that is as it was compiled is played without another compile")
    func plays() async throws {
        await window.model.play()
        let date = try window.output.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        await window.model.play()
        #expect(starter.games.count == 2 && !starter.games[0].game.isRunning)
        #expect(starter.games[1].words.suffix(2) == ["+devmap", "room"])
        let again = try URL(filePath: window.output.path()).resourceValues(forKeys: [.contentModificationDateKey])
        #expect(again.contentModificationDate == date)
        #expect(try window.model.playProblem == nil && window.compile.outcome == .finished)
    }

    @Test("Another window's map of the same name isn't taken for this one")
    func sameName() async throws {
        let other = try await window.openAnother("other/room.map", start: "200 200 32")
        #expect(await window.model.compile())
        let bytes = try Data(contentsOf: window.output)
        #expect(await other.model.compile())
        #expect(try Data(contentsOf: window.output) != bytes)
        await window.model.play()
        #expect(try starter.games.count == 1 && Data(contentsOf: window.output) == bytes)
    }

    @Test("A map that is saved under another name isn't taken for the one that was compiled there before")
    func savedAs() async throws {
        #expect(await window.model.compile())
        let old = try Data(contentsOf: window.output)
        let file = try #require(try window.session.fileURL)
        #expect(await window.model.save(to: window.workspace.root.appending(path: "hall.map")))
        try edit(try window.session)
        #expect(await window.model.compile())
        #expect(await window.model.save(to: file, replacingOtherChanges: true))
        await window.model.play()
        #expect(try starter.games.count == 1 && Data(contentsOf: window.output) != old)
    }

    @Test("Play twice, or Play When Done, during Play's own compile starts one game")
    func twiceWhileCompiling() async throws {
        let compile = try window.compile
        let first = Task { await window.model.play() }
        try await wait { compile.isRunning }
        await window.model.play()
        compile.playsWhenDone = true
        await first.value
        #expect(starter.games.count == 1 && starter.games[0].game.isRunning)
    }

    @Test("Play twice while the game starts starts one game, which follows the map")
    func twiceWhileStarting() async throws {
        #expect(await window.model.compile())
        starter.isSlow = true
        let first = Task { await window.model.play() }
        try await wait { starter.begun == 1 }
        let second = Task { await window.model.play() }
        try await Task.sleep(for: .milliseconds(50))
        starter.isSlow = false
        await first.value
        await second.value
        #expect(starter.games.count == 1 && window.model.map?.link.state == .started)
        #expect(FileManager.default.fileExists(atPath: try changes(of: 0)))
    }

    @Test("A map that is edited while it compiles for Play is compiled again")
    func editedMeanwhile() async throws {
        let (compile, session) = (try window.compile, try window.session)
        let work = Task { await window.model.play() }
        try await wait { compile.isRunning }
        try edit(session)
        await work.value
        #expect(starter.games.count == 1 && compile.compiledVersion == session.settledVersion)
    }

    @Test("Settings that change during a compile aren't taken for those it used")
    func settingsMeanwhile() async throws {
        let compile = try window.compile
        compile.settings.choice = .quick
        let work = Task { await window.model.compile() }
        try await wait { compile.isRunning }
        compile.settings.choice = .final
        #expect(await work.value)
        #expect(!compile.isCurrent(try window.session.settledVersion))
        compile.settings.choice = .quick
        #expect(compile.isCurrent(try window.session.settledVersion))
    }

    @Test("Stop ends Play too")
    func stopped() async throws {
        let compile = try window.compile
        let work = Task { await window.model.play() }
        try await wait { compile.isRunning }
        compile.stop()
        await work.value
        #expect(starter.games.isEmpty && compile.outcome == .stopped)
    }

    @Test("A game that doesn't quit goes on following the map")
    func stillRunning() async throws {
        await window.model.play()
        let game = starter.games[0].game
        game.isPolite = false
        await window.model.play()
        #expect(window.model.playProblem != nil && starter.games.count == 1)
        #expect(window.model.map?.link.state == .started)
        let file = try changes(of: 0)
        try edit(try window.session)
        try await wait { (try? String(contentsOfFile: file, encoding: .utf8))?.contains("info_null") == true }
        let folder = URL(filePath: file).deletingLastPathComponent()
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        #expect(files.contains { $0.lastPathComponent == URL(filePath: file).lastPathComponent })
        game.isRunning = false
        try await wait { window.model.map?.link.state == .off }
    }

    @Test("A script that is deleted beside the map goes from the game's folder, but not one of someone else")
    func deletedScript() async throws {
        let script = try window.workspace.write(Data("main:\nend\n".utf8), to: "room.scr")
        let copy = window.output.deletingPathExtension().appendingPathExtension("scr")
        await window.model.play()
        #expect(FileManager.default.fileExists(atPath: copy.path()))
        try FileManager.default.removeItem(at: script)
        await window.model.play()
        #expect(!FileManager.default.fileExists(atPath: copy.path()))
        try Data("mine".utf8).write(to: copy)
        await window.model.play()
        #expect(try starter.games.count == 3 && Data(contentsOf: copy) == Data("mine".utf8))
    }
}
