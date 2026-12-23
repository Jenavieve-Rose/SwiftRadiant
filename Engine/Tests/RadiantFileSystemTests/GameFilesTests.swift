// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantFileSystem

/// The read-only view of a game's files: what it finds, what it refuses and what it reports.
@Suite("Game files")
struct GameFilesTests {
    /// The temporary folder that holds the game folders.
    let workspace: TemporaryWorkspace

    /// Makes `fakk` with an archive and loose files, and the mod `mymod`.
    init() throws {
        workspace = try TemporaryWorkspace()
        try PrecedenceTests.build(
            [
                "fakk/pak0.pk3": ["a.txt", "b.txt", "q3key", "Maps/One.bsp"], "fakk/b.txt": nil,
                "mymod/a.txt": nil, "outside.txt": nil,
            ], in: workspace.root)
    }

    /// Reads a file as text.
    ///
    /// - Parameters:
    ///   - path: The file's path.
    ///   - games: The game folders, the last one searched first.
    /// - Returns: The text, or `nil` when there is no such file.
    /// - Throws: ``MalformedDataError`` when the folders can't be mounted or the file is damaged.
    private func text(_ path: String, games: [String] = ["fakk"]) throws -> String? {
        try GameFiles(folders: GameFolders(roots: [workspace.root], games: games)).contents(of: path)
            .map { String(gameBytes: $0) }
    }

    @Test("A mod's file wins over the base game's, and a loose file over an archive beside it")
    func ordersPlaces() throws {
        #expect(try text("a.txt") == "fakk/pak0.pk3:a.txt\n")
        #expect(try text("a.txt", games: ["fakk", "mymod"]) == "mymod/a.txt\n")
        #expect(try text("b.txt", games: ["fakk", "mymod"]) == "fakk/b.txt\n")
    }

    @Test("Archived files are found in any case and with either slash")
    func ignoresCaseInArchives() throws {
        #expect(try text("maps\\one.BSP") == "fakk/pak0.pk3:Maps/One.bsp\n")
        #expect(try text("/maps/one.bsp") != nil)
    }

    @Test(
        "Paths out of the game folder, empty ones and the CD key find nothing",
        arguments: ["../outside.txt", "maps/../../outside.txt", "", "/", "a::b", "q3key", "Q3KEY"])
    func refusesPath(path: String) throws {
        let files = try GameFiles(folders: GameFolders(roots: [workspace.root], games: ["fakk"]))
        #expect(try files.contents(of: path) == nil)
        #expect(!files.fileExists(at: path))
    }

    @Test("A game that isn't a folder's name is refused", arguments: ["", "..", "a/b", "a\\b", "c:", ".hidden"])
    func refusesGame(name: String) {
        #expect(throws: MalformedDataError.self) {
            try GameFiles(folders: GameFolders(roots: [workspace.root], games: ["fakk", name]))
        }
    }

    @Test("A damaged archive is left out and reported, and the others still work")
    func reportsDamagedArchive() throws {
        try Data("not a zip".utf8).write(to: workspace.root.appending(path: "fakk/pak1.pk3"))
        let files = try GameFiles(folders: GameFolders(gameFolder: workspace.root.appending(path: "fakk")))
        #expect(files.problems.map(\.file).map { $0.hasSuffix("fakk/pak1.pk3") } == [true])
        #expect(files.fileExists(at: "a.txt"))
    }

    @Test("Archives opened at once make the same search path as archives opened in turn")
    func mountsAsSerialDoes() throws {
        for index in 1...12 {
            try PrecedenceTests.build(["fakk/extra\(index).pk3": ["a.txt", "\(index).txt"]], in: workspace.root)
        }
        try Data("damaged".utf8).write(to: workspace.root.appending(path: "fakk/extra5.pk3"))
        let folders = GameFolders(roots: [workspace.root], games: ["fakk", "mymod"])
        let (parallel, serial) = (
            try GameFiles(folders: folders, isParallel: true), try GameFiles(folders: folders, isParallel: false)
        )
        #expect(parallel.searchPathText == serial.searchPathText)
        #expect(parallel.problems == serial.problems)
        #expect(parallel.problems.count == 1)
    }

    @Test("An archive replaced on disk keeps giving the files it had when it was mounted")
    func keepsOpenArchive() throws {
        let files = try GameFiles(folders: GameFolders(roots: [workspace.root], games: ["fakk"]))
        try FileManager.default.removeItem(at: workspace.root.appending(path: "fakk/pak0.pk3"))
        try PrecedenceTests.build(["fakk/pak0.pk3": ["other.txt"]], in: workspace.root)
        #expect(try files.contents(of: "a.txt").map { String(gameBytes: $0) } == "fakk/pak0.pk3:a.txt\n")
        #expect(!files.fileExists(at: "other.txt"))
    }
}
