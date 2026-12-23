// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFileSystem
import RadiantTestSupport
import Testing

@testable import RadiantGames

/// A folder is recognised as a game's, or the reason it isn't is clear (T1.6).
@Suite("Game folders")
struct GameInstallationTests {
    /// The folder the test's games are made in, which lasts as long as the test.
    private let workspace: TemporaryWorkspace

    /// Makes the folder.
    ///
    /// - Throws: A file error.
    init() throws { workspace = try TemporaryWorkspace() }

    /// Makes a small game whose archive has the files that mark it.
    ///
    /// - Parameters:
    ///   - game: The game.
    ///   - folder: The folder to make it in, below the workspace.
    ///   - baseFolder: The base folder's name on disk, or `nil` for the usual one.
    ///   - leavingOut: One of the marking files to leave out.
    /// - Throws: A file error.
    private func make(
        _ game: GameID, in folder: String, baseFolder: String? = nil, leavingOut: String? = nil
    ) throws {
        let files = GameProfile.profile(for: game).files
        let base = "\(folder)/\(baseFolder ?? files.baseFolder)"
        let names = files.signatureFiles.filter { $0 != leavingOut }
        if files.archives == .packsInSequence || files.archives == .tenPacks {
            var pack = PackBuilder()
            for name in names { pack.add(name, "x") }
            try workspace.write(pack.data, to: "\(base)/pak0.pak")
        } else {
            var zip = ZipBuilder()
            for name in names { zip.add(name, "x") }
            try workspace.write(zip.data, to: "\(base)/pak0.pk3")
        }
    }

    /// Checks a folder for a game.
    ///
    /// - Parameters:
    ///   - game: The game.
    ///   - path: The folder, below the workspace.
    /// - Returns: The installation.
    /// - Throws: ``GameFolderProblem``.
    private func check(_ game: GameID, _ path: String) throws -> GameInstallation {
        try GameInstallation(of: GameProfile.profile(for: game), at: workspace.root.appending(path: path))
    }

    @Test(
        "Each game is found from the folder above its base folder, and from the base folder", arguments: GameID.allCases
    )
    func found(_ game: GameID) throws {
        try make(game, in: "games")
        let base = GameProfile.profile(for: game).files.baseFolder
        let installation = try check(game, "games")
        #expect(installation.game == game && installation.folder.lastPathComponent == "games")
        #expect(try check(game, "games/\(base)") == installation)
        #expect(installation.archiveCount == 1 && installation.addOns.isEmpty)
    }

    @Test("The base folder's name can be in any case")
    func anyCase() throws {
        try make(.quake, in: "games", baseFolder: "ID1")
        #expect(try check(.quake, "games").game == .quake)
        #expect(try check(.quake, "games/ID1").folder.lastPathComponent == "games")
    }

    @Test("A link to the folder counts as the folder, and so does one to the base folder")
    func links() throws {
        try make(.quake2, in: "games")
        try workspace.write(Data(), to: "games/mod/maps/a.bsp")
        let link = workspace.root.appending(path: "link")
        try FileManager.default.createSymbolicLink(
            at: link, withDestinationURL: workspace.root.appending(path: "games"))
        #expect(try check(.quake2, "link").addOns.map(\.folder) == ["mod"])
        let shelf = try workspace.makeDirectory("shelf")
        try FileManager.default.createSymbolicLink(
            at: shelf.appending(path: "baseq2"), withDestinationURL: workspace.root.appending(path: "games/baseq2"))
        #expect(try check(.quake2, "shelf").folder.lastPathComponent == "shelf")
    }

    @Test("Each kind of wrong folder has its own reason")
    func reasons() throws {
        try workspace.write(Data(), to: "file.txt")
        _ = try workspace.makeDirectory("empty")
        _ = try workspace.makeDirectory("bare/baseq2")
        try make(.quake3, in: "other")
        try make(.quake2, in: "demo", leavingOut: "models/monsters/soldier/tris.md2")
        #expect(throws: GameFolderProblem.missing) { try check(.quake2, "nowhere") }
        #expect(throws: GameFolderProblem.notAFolder) { try check(.quake2, "file.txt") }
        #expect(throws: GameFolderProblem.noBaseFolder("baseq2")) { try check(.quake2, "empty") }
        #expect(throws: GameFolderProblem.noArchives("baseq2")) { try check(.quake2, "bare") }
        #expect(throws: GameFolderProblem.anotherGame(.quake3)) { try check(.quake2, "other") }
        #expect(throws: GameFolderProblem.anotherGame(.quake3)) { try check(.quake2, "other/baseq3") }
        #expect(throws: GameFolderProblem.missingFile("models/monsters/soldier/tris.md2")) {
            try check(.quake2, "demo")
        }
    }

    @Test("Every reason is a sentence for people")
    func sentences() {
        let problems: [GameFolderProblem] = [
            .missing, .notAFolder, .noBaseFolder("id1"), .noArchives("id1"), .missingFile("a"), .anotherGame(.quake),
        ]
        #expect(problems.allSatisfy { $0.explanation.hasSuffix(".") })
        #expect(problems[5].explanation.contains("Quake"))
    }

    @Test("Mission packs come first in the profile's order, then mods by name; other folders are neither")
    func addOns() throws {
        try make(.quake, in: "games")
        for name in ["rogue", "hipnotic", "zed"] { try make(.quake, in: "games", baseFolder: name) }
        try workspace.write(Data(), to: "games/Copper/maps/start.bsp")
        try workspace.write(Data(), to: "games/Manuals/manual.pdf")
        let addOns = try check(.quake, "games").addOns
        #expect(addOns.map(\.folder) == ["hipnotic", "rogue", "Copper", "zed"])
        #expect(addOns[0].name.hasPrefix("Mission Pack") && addOns[2].name == "Copper")
    }

    @Test("An add-on's files are searched before the base game's")
    func opensAddOn() throws {
        try make(.quake2, in: "games")
        try workspace.write(Data("base".utf8), to: "games/baseq2/a.txt")
        try workspace.write(Data("rogue".utf8), to: "games/rogue/a.txt")
        try workspace.write(Data(), to: "games/rogue/maps/a.bsp")
        let installation = try check(.quake2, "games")
        #expect(try installation.files(addOn: nil).contents(of: "a.txt") == Array("base".utf8))
        #expect(try installation.files(addOn: installation.addOns.first).contents(of: "a.txt") == Array("rogue".utf8))
    }

    @Test("One folder can hold several games, itself or in the folders inside it")
    func search() throws {
        try make(.quake2, in: "shelf/Quake 2")
        try make(.quake3, in: "shelf/Quake 3")
        try make(.quake, in: "shelf")
        let found = GameInstallation.search(workspace.root.appending(path: "shelf"))
        #expect(found.map(\.game) == [.quake3, .quake2, .quake])
        #expect(found.map(\.folder.lastPathComponent) == ["Quake 3", "Quake 2", "shelf"])
        #expect(GameInstallation.search(workspace.root.appending(path: "nowhere")).isEmpty)
    }

    @Test("Every installed game is recognised, and as no other", .tags(.retailData), arguments: InstalledGame.installed)
    func retail(_ game: InstalledGame) throws {
        let folder = try #require(game.directory)
        #expect(
            GameInstallation.search(folder).filter { $0.folder == folder }.map(\.game.rawValue)
                == [game == .quakeRerelease ? "quake" : game.rawValue])
    }
}
