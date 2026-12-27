// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantCompile
import RadiantGames
import RadiantTestSupport
import Testing

@testable import RadiantInterface

/// The games someone set up are checked, remembered and found again (T1.6).
@Suite("Game library") @MainActor
struct GameLibraryTests {
    /// The folder the test's games are made in, which lasts as long as the test.
    private let workspace: TemporaryWorkspace

    /// Where the library keeps its settings: a file in the test's folder, not the app's settings.
    private let defaults: UserDefaults

    /// Makes the folder and the empty settings.
    ///
    /// - Throws: A file error, or a test failure when there is no place for settings.
    init() throws {
        workspace = try TemporaryWorkspace()
        let settings = workspace.root.appending(path: "settings").path(percentEncoded: false)
        defaults = try #require(UserDefaults(suiteName: settings))
    }

    /// Makes a small Quake II with its first mission pack.
    ///
    /// - Parameter folder: The folder to make it in, below the workspace.
    /// - Returns: The folder.
    /// - Throws: A file error.
    private func makeGame(in folder: String) throws -> URL {
        var pack = PackBuilder()
        for name in GameProfile.profile(for: .quake2).files.signatureFiles { pack.add(name, "x") }
        try workspace.write(pack.data, to: "\(folder)/baseq2/pak0.pak")
        try workspace.write(Data(), to: "\(folder)/xatrix/maps/a.bsp")
        return workspace.root.appending(path: folder)
    }

    @Test("At first no game is set up")
    func empty() async {
        let library = GameLibrary(defaults: defaults)
        await library.checkAll()
        #expect(library.profiles.map(\.id) == GameID.allCases)
        #expect(library.profiles.allSatisfy { library[$0.id] == GameLibrary.Entry() })
    }

    @Test("A right folder and the chosen add-on are remembered by the next launch")
    func remembers() async throws {
        let folder = try makeGame(in: "games")
        let library = GameLibrary(defaults: defaults)
        await library.choose(folder, for: .quake2)
        #expect(library[.quake2].installation?.folder.lastPathComponent == "games")
        #expect(library[.quake2].problem == nil && !library[.quake2].isChecking)
        library.selectAddOn("xatrix", for: .quake2)

        let next = GameLibrary(defaults: defaults)
        #expect(next[.quake2].installation == nil)
        await next.checkAll()
        #expect(next[.quake2].installation == library[.quake2].installation)
        #expect(next[.quake2].addOn?.folder == "xatrix")
        #expect(next[.quake3] == GameLibrary.Entry())
    }

    @Test("A wrong folder is explained, and a game that worked still does")
    func wrong() async throws {
        let folder = try makeGame(in: "games")
        let empty = try workspace.makeDirectory("empty")
        let library = GameLibrary(defaults: defaults)
        await library.choose(empty, for: .quake2)
        #expect(library[.quake2].problem?.reason == .noBaseFolder("baseq2"))
        #expect(library[.quake2].problem?.folder == empty && library[.quake2].installation == nil)
        await library.choose(folder, for: .quake2)
        #expect(library[.quake2].problem == nil && library[.quake2].installation != nil)
        await library.choose(empty, for: .quake2)
        #expect(library[.quake2].problem != nil && library[.quake2].installation != nil)
        let next = GameLibrary(defaults: defaults)
        await next.checkAll()
        #expect(next[.quake2].installation != nil && next[.quake2].problem == nil)
    }

    @Test("A remembered folder that is gone is reported, and works again when it returns")
    func returns() async throws {
        let folder = try makeGame(in: "games")
        let library = GameLibrary(defaults: defaults)
        await library.choose(folder, for: .quake2)
        let away = workspace.root.appending(path: "away")
        try FileManager.default.moveItem(at: folder, to: away)
        let second = GameLibrary(defaults: defaults)
        await second.checkAll()
        #expect(second[.quake2].problem?.reason == .missing && second[.quake2].installation == nil)
        try FileManager.default.moveItem(at: away, to: folder)
        await second.checkAll()
        #expect(second[.quake2].problem == nil && second[.quake2].installation != nil)
    }

    @Test("The folder's name is what the add-on picker reads and writes")
    func picker() async throws {
        let library = GameLibrary(defaults: defaults)
        await library.choose(try makeGame(in: "games"), for: .quake2)
        #expect(library[addOnFolder: .quake2] == nil)
        library[addOnFolder: .quake2] = "xatrix"
        #expect(library[.quake2].addOn?.folder == "xatrix" && library[addOnFolder: .quake2] == "xatrix")
    }

    @Test("The welcome window asks for the game of a map that nobody knows, and only until it was chosen")
    func unknownMap() async throws {
        let folder = try makeGame(in: "games")
        let library = GameLibrary(defaults: defaults)
        await library.choose(folder, for: .quake2)
        let (own, other) = (folder.appending(path: "baseq2/maps/a.map"), workspace.root.appending(path: "b.map"))
        #expect(await library.canOpen(own) && library.unknownMap == nil)
        #expect(await !library.canOpen(other) && library.unknownMap == other)
        library.unknownMap = nil
        library.remember(.quake2, for: other)
        #expect(await library.canOpen(other) && library.unknownMap == nil)
        // The game chosen before isn't set up any more.
        library.remember(.quake, for: other)
        #expect(await !library.canOpen(other) && library.unknownMap == other)
    }

    @Test("An add-on that is gone, or is none of the game's, is not selected")
    func missingAddOn() async throws {
        let folder = try makeGame(in: "games")
        let library = GameLibrary(defaults: defaults)
        await library.choose(folder, for: .quake2)
        library.selectAddOn("rogue", for: .quake2)
        #expect(library[.quake2].addOn == nil)
        library.selectAddOn("xatrix", for: .quake2)
        try FileManager.default.removeItem(at: folder.appending(path: "xatrix"))
        await library.checkAll()
        #expect(library[.quake2].addOn == nil && library[.quake2].installation != nil)
    }

    @Test("A search sets up the games it finds, and leaves those that work alone")
    func search() async throws {
        let first = try makeGame(in: "first")
        _ = try makeGame(in: "shelf/second")
        let library = GameLibrary(defaults: defaults)
        #expect(await library.search(workspace.root.appending(path: "shelf")) == [.quake2])
        #expect(library[.quake2].installation?.folder.lastPathComponent == "second")
        await library.choose(first, for: .quake2)
        #expect(await library.search(workspace.root.appending(path: "shelf")) == [.quake2])
        #expect(library[.quake2].installation?.folder.lastPathComponent == "first")
        #expect(await library.search(try workspace.makeDirectory("empty")) == [])
    }

    @Test("What a game is played with is remembered, and what can't be used is explained")
    func programs() async throws {
        let library = GameLibrary(defaults: defaults)
        let app = URL(filePath: "/Applications/Game.app")
        #expect(await library.chooseProgram(app, for: .quake2) == nil, "The game isn't set up")
        await library.choose(try makeGame(in: "games"), for: .quake2)
        #expect(await library.chooseProgram(app, for: .quake2) == .app(path: "/Applications/Game.app"))
        let bottle = workspace.root.appending(path: "Bottles/Old/drive_c")
        for wrong in [workspace.root.appending(path: "game.exe"), bottle.appending(path: "Empty/game.exe")] {
            #expect(await library.chooseProgram(wrong, for: .quake2) == nil)
            #expect(library[.quake2].programProblem != nil && library[.quake2].program != nil)
        }
        let next = GameLibrary(defaults: defaults)
        await next.checkAll()
        #expect(next[.quake2].program == .app(path: "/Applications/Game.app"))
        _ = try makeGame(in: "Bottles/Old/drive_c/Q2")
        let program = await next.chooseProgram(bottle.appending(path: "Q2/quake2.exe"), for: .quake2)
        #expect(program?.name == "quake2.exe in “Old”" && next[.quake2].programProblem == nil)
        await next.chooseProgram(nil, for: .quake2)
        #expect(next[.quake2].program == nil)
    }

    @Test("A game that is removed is forgotten")
    func forgets() async throws {
        let library = GameLibrary(defaults: defaults)
        await library.choose(try makeGame(in: "games"), for: .quake2)
        library.remove(.quake2)
        #expect(library[.quake2] == GameLibrary.Entry())
        let next = GameLibrary(defaults: defaults)
        await next.checkAll()
        #expect(next[.quake2] == GameLibrary.Entry())
    }
}
