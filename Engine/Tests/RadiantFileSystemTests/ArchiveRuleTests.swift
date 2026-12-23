// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantFileSystem

/// A file in several places comes from the one the original engine would use (T1.4).
@Suite("Archive rules")
struct ArchiveRuleTests {
    /// Makes a game folder whose archives each hold `which.txt` with the archive's own name in it.
    ///
    /// - Parameters:
    ///   - names: The archives, by path below the workspace.
    ///   - workspace: Where to make them.
    /// - Throws: A file error.
    private func makeArchives(_ names: [String], in workspace: TemporaryWorkspace) throws {
        for name in names {
            if name.lowercased().hasSuffix(".pak") {
                var pack = PackBuilder()
                pack.add("which.txt", name)
                pack.add("only/\(name.split(separator: "/").last ?? "")", name)
                try workspace.write(pack.data, to: name)
            } else {
                var zip = ZipBuilder()
                zip.add("which.txt", name)
                try workspace.write(zip.data, to: name)
            }
        }
    }

    /// Returns the text of a file in a workspace's games.
    ///
    /// - Parameters:
    ///   - path: The file's path in the game.
    ///   - workspace: The folder that holds the games.
    ///   - games: The game folders, the last one searched first.
    ///   - rule: How the engine searches.
    /// - Returns: The text, or `nil` when there is no such file.
    /// - Throws: The file system's error.
    private func text(
        _ path: String, in workspace: TemporaryWorkspace, games: [String], _ rule: ArchiveRule
    ) throws -> String? {
        let files = try GameFiles(folders: GameFolders(roots: [workspace.root], games: games, archives: rule))
        return try files.contents(of: path).map { String(gameBytes: $0) }
    }

    @Test("Quake opens pak0, pak1 and so on up to the first gap")
    func sequence() throws {
        let workspace = try TemporaryWorkspace()
        try makeArchives(["id1/pak0.pak", "id1/PAK1.PAK", "id1/pak3.pak", "id1/other.pak"], in: workspace)
        #expect(try text("which.txt", in: workspace, games: ["id1"], .packsInSequence) == "id1/PAK1.PAK")
        #expect(try text("only/pak3.pak", in: workspace, games: ["id1"], .packsInSequence) == nil)
        #expect(try text("only/other.pak", in: workspace, games: ["id1"], .packsInSequence) == nil)
    }

    @Test("Quake II skips a gap and stops at pak9")
    func tenPacks() throws {
        let workspace = try TemporaryWorkspace()
        try makeArchives(["baseq2/pak0.pak", "baseq2/pak3.pak", "baseq2/pak10.pak"], in: workspace)
        #expect(try text("which.txt", in: workspace, games: ["baseq2"], .tenPacks) == "baseq2/pak3.pak")
        #expect(try text("only/pak10.pak", in: workspace, games: ["baseq2"], .tenPacks) == nil)
    }

    @Test("Quake III sorts by letter, F.A.K.K.² by number")
    func zips() throws {
        let workspace = try TemporaryWorkspace()
        try makeArchives(["game/pak2.pk3", "game/pak10.pk3"], in: workspace)
        #expect(try text("which.txt", in: workspace, games: ["game"], .zipsByName) == "game/pak2.pk3")
        #expect(try text("which.txt", in: workspace, games: ["game"], .zipsByNumber) == "game/pak10.pk3")
    }

    @Test(
        "Loose files win only in F.A.K.K.²",
        arguments: [
            (ArchiveRule.packsInSequence, "game/pak0.pak"), (.tenPacks, "game/pak0.pak"),
            (.zipsByName, "game/pak0.pk3"),
            (.zipsByNumber, "loose"),
        ])
    func looseFiles(rule: ArchiveRule, winner: String) throws {
        let workspace = try TemporaryWorkspace()
        try makeArchives(["game/pak0.pak", "game/pak0.pk3"], in: workspace)
        try workspace.write(Data("loose".utf8), to: "game/which.txt")
        try workspace.write(Data("extra".utf8), to: "game/extra.txt")
        #expect(try text("which.txt", in: workspace, games: ["game"], rule) == winner)
        #expect(try text("extra.txt", in: workspace, games: ["game"], rule) == "extra")
    }

    @Test("A mission pack is searched before the base game", arguments: [ArchiveRule.packsInSequence, .tenPacks])
    func missionPack(rule: ArchiveRule) throws {
        let workspace = try TemporaryWorkspace()
        try makeArchives(["base/pak0.pak", "base/pak1.pak", "pack/pak0.pak"], in: workspace)
        #expect(try text("which.txt", in: workspace, games: ["base", "pack"], rule) == "pack/pak0.pak")
        #expect(try text("only/pak1.pak", in: workspace, games: ["base", "pack"], rule) == "base/pak1.pak")
    }

    @Test("A name with .. inside a PAK is only a name; it never leads out of a folder")
    func dottedName() throws {
        let workspace = try TemporaryWorkspace()
        var pack = PackBuilder()
        pack.add("models/tank/../ctank/skin.pcx", "skin")
        try workspace.write(pack.data, to: "baseq2/pak0.pak")
        try workspace.write(Data("secret".utf8), to: "secret.txt")
        #expect(try text("models/tank/../ctank/skin.pcx", in: workspace, games: ["baseq2"], .tenPacks) == "skin")
        #expect(try text("../secret.txt", in: workspace, games: ["baseq2"], .tenPacks) == nil)
        #expect(try text("maps/../../secret.txt", in: workspace, games: ["baseq2"], .tenPacks) == nil)
        var zip = ZipBuilder()
        zip.add("a/../b.txt", "b")
        try workspace.write(zip.data, to: "baseq3/pak0.pk3")
        #expect(try text("a/../b.txt", in: workspace, games: ["baseq3"], .zipsByName) == nil)
    }

    @Test("A damaged archive is reported and the next one still opens")
    func damaged() throws {
        let workspace = try TemporaryWorkspace()
        try makeArchives(["id1/pak0.pak", "id1/pak2.pak"], in: workspace)
        try workspace.write(Data("not a pack".utf8), to: "id1/pak1.pak")
        let folders = GameFolders(roots: [workspace.root], games: ["id1"], archives: .packsInSequence)
        let files = try GameFiles(folders: folders)
        #expect(files.problems.count == 1 && files.problems[0].file.hasSuffix("id1/pak1.pak"))
        #expect(try files.contents(of: "which.txt") == Array("id1/pak2.pak".utf8))
    }

    @Test("A listing gives each file once, from where it would be read")
    func listing() throws {
        let workspace = try TemporaryWorkspace()
        try makeArchives(["id1/pak0.pak", "id1/pak1.pak"], in: workspace)
        try workspace.write(Data("x".utf8), to: "id1/Maps/new.map")
        try workspace.write(Data("x".utf8), to: "id1/which.txt")
        let folders = GameFolders(roots: [workspace.root], games: ["id1"], archives: .packsInSequence)
        let files = try GameFiles(folders: folders)
        let all = files.records()
        #expect(all.map(\.path) == ["maps/new.map", "only/pak0.pak", "only/pak1.pak", "which.txt"])
        #expect(all.last?.place.hasSuffix("id1/pak1.pak") == true)
        #expect(all.last?.size == 12)
        #expect(files.records(under: "maps/", endingIn: [".map"]).map(\.path) == ["maps/new.map"])
        #expect(files.records(under: "MAPS\\", endingIn: [".bsp"]).isEmpty)
        #expect(files.mounts.map(\.fileCount) == [2, 2, nil])
    }
}
