// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantGames
import RadiantTestSupport
import Testing

@testable import RadiantCompile

/// Where compiled maps go, and what is never replaced without asking.
@Suite("The compiled map's file")
struct MapOutputTests {
    /// A folder of its own for each test.
    private let workspace: TemporaryWorkspace

    /// A small game with one map in its archive.
    private let installation: GameInstallation

    init() throws {
        workspace = try TemporaryWorkspace()
        var pack = ZipBuilder()
        for file in GameProfile.profile(for: .fakk2).files.signatureFiles { pack.add(file, "x") }
        pack.add("maps/swamp1.bsp", "the game's own")
        try workspace.write(pack.data, to: "Game/fakk/pak0.pk3")
        try workspace.write(Data("x".utf8), to: "Game/mymod/scripts/a.shader")
        installation = try GameInstallation(of: .profile(for: .fakk2), at: workspace.root.appending(path: "Game"))
    }

    @Test("A map goes into the maps folder of the game, or of the mod")
    func places() throws {
        let base = MapOutput(map: "room", in: installation, addOn: nil)
        #expect(base.file.path(percentEncoded: false).hasSuffix("Game/fakk/maps/room.bsp"))
        let mod = try #require(installation.addOns.first { $0.folder == "mymod" })
        let modded = MapOutput(map: "room", in: installation, addOn: mod)
        #expect(modded.file.path(percentEncoded: false).hasSuffix("Game/mymod/maps/room.bsp"))
    }

    @Test("Only a file that isn't there, or is as the app wrote it, may be replaced")
    func owners() throws {
        var written = WrittenMaps()
        let output = MapOutput(map: "room", in: installation, addOn: nil)
        #expect(output.owner(in: written) == nil)
        written.add(try output.write([1, 2, 3]))
        #expect(output.owner(in: written) == .app)
        #expect(try Data(contentsOf: output.file) == Data([1, 2, 3]))
        // Another program compiles the map: the file is no longer the app's.
        try Data([4, 5]).write(to: output.file)
        #expect(output.owner(in: written) == .someoneElse)
        #expect(MapOutput(map: "room", in: installation, addOn: nil).owner(in: WrittenMaps()) == .someoneElse)
        written.add(try output.write([6]))
        #expect(output.owner(in: written) == .app)
    }

    @Test("The record survives being saved")
    func record() throws {
        var written = WrittenMaps()
        let output = MapOutput(map: "room", in: installation, addOn: nil)
        written.add(try output.write([1]))
        let read = try JSONDecoder().decode(WrittenMaps.self, from: try JSONEncoder().encode(written))
        #expect(output.owner(in: read) == .app)
    }

    @Test("A map of the game's own archives is noticed, a loose one isn't taken for it")
    func gameMaps() throws {
        let files = try installation.files(addOn: nil)
        #expect(MapOutput(map: "Swamp1", in: installation, addOn: nil).hidesMap(of: files))
        let room = MapOutput(map: "room", in: installation, addOn: nil)
        _ = try room.write([1])
        #expect(!room.hidesMap(of: files))
        // Compiled once, the game's map is still hidden the next time.
        _ = try MapOutput(map: "swamp1", in: installation, addOn: nil).write([1])
        #expect(MapOutput(map: "swamp1", in: installation, addOn: nil).hidesMap(of: files))
    }

    @Test("A game's folder that is gone isn't made again")
    func missingGame() throws {
        let output = MapOutput(map: "room", in: installation, addOn: nil)
        try FileManager.default.moveItem(
            at: workspace.root.appending(path: "Game"), to: workspace.root.appending(path: "Elsewhere"))
        #expect(throws: MapOutputError.self) { try output.write([1]) }
        #expect(!FileManager.default.fileExists(atPath: workspace.root.appending(path: "Game").path()))
    }

    @Test("A folder that can't be written leaves the old file whole and says why")
    func unwritable() throws {
        let output = MapOutput(map: "room", in: installation, addOn: nil)
        _ = try output.write([1, 2, 3])
        let folder = output.file.deletingLastPathComponent().path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        #expect(throws: MapOutputError.self) { try output.write([9]) }
        #expect(try Data(contentsOf: output.file) == Data([1, 2, 3]))
    }
}
