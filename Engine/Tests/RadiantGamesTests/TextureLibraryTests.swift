// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFileSystem
import RadiantFoundation
import RadiantImages
import RadiantTestSupport
import Testing

@testable import RadiantGames

/// A texture's name leads to its picture in each game's own way.
@Suite("Texture library")
struct TextureLibraryTests {
    /// The folder the test's games are made in, which lasts as long as the test.
    private let workspace: TemporaryWorkspace

    /// Makes the folder.
    ///
    /// - Throws: A file error.
    init() throws { workspace = try TemporaryWorkspace() }

    /// Opens the textures of a game made for a test.
    ///
    /// - Parameters:
    ///   - game: The game.
    ///   - files: The loose files, by path in the game.
    /// - Returns: The library.
    /// - Throws: The library's error.
    private func library(_ game: GameID, _ files: [String: Data]) throws -> TextureLibrary {
        let profile = GameProfile.profile(for: game)
        for (path, bytes) in files { try workspace.write(bytes, to: "\(profile.files.baseFolder)/\(path)") }
        let folders = GameFolders(
            roots: [workspace.root], games: [profile.files.baseFolder], archives: profile.files.archives)
        return try TextureLibrary(profile: profile, files: GameFiles(folders: folders))
    }

    /// A one-colour uncompressed Targa image.
    ///
    /// - Parameters:
    ///   - width: The width in pixels.
    ///   - height: The height in pixels.
    ///   - red: How red every pixel is.
    /// - Returns: The bytes.
    private func targa(width: Int, height: Int, red: UInt8) -> Data {
        var file = ByteBuilder()
        file.append(bytes: [0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        file.append(UInt16(width))
        file.append(UInt16(height))
        file.append(bytes: [24, 0])
        for _ in 0..<width * height { file.append(bytes: [0, 0, red]) }
        return file.data
    }

    @Test("Quake's come from WADs, and from maps when no WAD has them")
    func quake() throws {
        let inBoth = { (value: UInt8) in
            QuakeFiles.texture(named: "wall", width: 16, height: 16) { _, _ in value }
        }
        let onlyInMap = QuakeFiles.texture(named: "{fence", width: 32, height: 16) { x, _ in x == 0 ? 255 : 9 }
        let library = try library(
            .quake,
            [
                "gfx/palette.lmp": QuakeFiles.palette, "gfx/base.wad": QuakeFiles.wad([("WALL", 68, inBoth(1))]),
                "maps/a.bsp": QuakeFiles.map(textures: [inBoth(2), onlyInMap]),
            ])
        #expect(library.names == ["wall", "{fence"])
        let wall = try #require(try library.texture(named: "Wall"))
        #expect(wall.image.pixels.prefix(4) == [1, 254, 7, 255] && wall.source == "gfx/base.wad")
        let fence = try #require(try library.texture(named: "{fence"))
        #expect(fence.image.pixels.prefix(8) == [0, 0, 0, 0, 9, 246, 7, 255] && fence.source == "maps/a.bsp")
        #expect(fence.width == 32 && fence.height == 16)
        #expect(try library.texture(named: "floor") == nil)
        #expect(library.problems.isEmpty)
    }

    @Test("Quake II's come from WAL files, with their flags")
    func quake2() throws {
        let wal = QuakeFiles.wal(named: "x", width: 16, height: 16, flags: (1, 0x800_0000, 250)) { _, _ in 4 }
        let colormap = QuakeFiles.pcx(width: 1, rows: [[0]], rowSize: 1)
        let library = try library(
            .quake2, ["textures/e1u1/Lamp.wal": wal, "pics/colormap.pcx": colormap, "textures/e1u1/a.txt": Data()])
        #expect(library.names == ["e1u1/lamp"])
        let lamp = try #require(try library.texture(named: "E1U1/lamp"))
        #expect(lamp.surfaceFlags == 1 && lamp.contentFlags == 0x800_0000 && lamp.value == 250)
        #expect(lamp.image.pixels.prefix(4) == [4, 251, 7, 255])
    }

    @Test("A shader shows its editor image, else its own name's, else its first stage's")
    func shaders() throws {
        let script = """
            textures/a/named
            {
                qer_editorimage textures/a/shown.tga
                { map textures/a/other.tga }
            }
            textures/a/plain
            {
                surfaceparm nomarks
                { map $lightmap }
                { map textures/a/other.tga }
            }
            textures/a/nothing
            {
                { map $lightmap }
            }
            """
        let library = try library(
            .quake3,
            [
                "scripts/a.shader": Data(script.utf8), "textures/a/shown.tga": targa(width: 8, height: 4, red: 10),
                "textures/a/other.tga": targa(width: 4, height: 4, red: 20),
            ])
        #expect(
            library.names == ["a/named", "a/nothing", "a/other", "a/plain", "a/shown"])
        let named = try #require(try library.texture(named: "a/named"))
        #expect(named.width == 8 && named.image.pixels[0] == 10 && named.source == "textures/a/shown.tga")
        #expect(try library.texture(named: "a/plain")?.image.pixels[0] == 20)
        #expect(try library.texture(named: "a/other")?.image.pixels[0] == 20)
        #expect(try library.texture(named: "a/nothing") == nil)
    }

    @Test(
        "Of two definitions in one script, the editor shows the one the game draws",
        arguments: [(.fakk2, 20), (.quake3, 10)] as [(game: GameID, red: UInt8)])
    func shaderDefinedTwice(game: GameID, red: UInt8) throws {
        let script = """
            textures/a/arch
            {
                { map textures/a/first.tga }
            }
            textures/a/arch
            {
                { map textures/a/last.tga }
            }
            """
        let library = try library(
            game,
            [
                "scripts/a.shader": Data(script.utf8), "textures/a/first.tga": targa(width: 4, height: 4, red: 10),
                "textures/a/last.tga": targa(width: 4, height: 4, red: 20),
            ])
        #expect(try library.texture(named: "a/arch")?.image.pixels[0] == red)
    }

    @Test("An editor sees through what its shader says")
    func transparency() throws {
        let script = """
            textures/a/clip
            {
                qer_trans 0.40
                surfaceparm nodraw
                { map textures/a/plain.tga }
            }
            textures/a/fire
            {
                { map textures/a/plain.tga
                  blendFunc GL_ONE GL_ONE }
            }
            textures/a/wall
            {
                { map $lightmap }
                { map textures/a/plain.tga
                  blendFunc filter }
            }
            """
        let library = try library(
            .quake3,
            ["scripts/a.shader": Data(script.utf8), "textures/a/plain.tga": targa(width: 4, height: 4, red: 1)])
        let expected: [String: TextureTransparency] = [
            "clip": .blended(0.4), "fire": .blended(0.5), "wall": .none, "plain": .none,
        ]
        for (name, transparency) in expected {
            #expect(try library.texture(named: "a/\(name)")?.transparency == transparency, "\(name)")
            #expect(try library.texture(named: "a/\(name)")?.isHelper == (name == "clip"), "\(name)")
        }
    }

    @Test("A shader can ask an editor never to cut brushes with it")
    func carving() throws {
        let library = try library(
            .quake3,
            [
                "scripts/test.shader": Data(
                    """
                    textures/test/fog
                    {
                        qer_editorimage textures/test/wall.tga
                        QER_NoCarve
                    }
                    """.utf8),
                "textures/test/wall.tga": targa(width: 8, height: 8, red: 10),
            ])
        #expect(try library.texture(named: "test/fog")?.forbidsCarving == true)
        #expect(try library.texture(named: "test/wall")?.forbidsCarving == false)
    }

    @Test("Water, triggers and a face's own flags let see through, by the game's rules")
    func transparencyByNameAndFlag() {
        #expect(TextureTransparency(ofName: "*water1", hasAlpha: false) == .blended(0.5))
        #expect(TextureTransparency(ofName: "trigger", hasAlpha: false) == .blended(0.5))
        #expect(TextureTransparency(ofName: "{fence", hasAlpha: true) == .holes)
        #expect(TextureTransparency(ofName: "wall", hasAlpha: false) == .none)
        #expect(TextureTransparency.isHelper("e1u1/trigger") && !TextureTransparency.isHelper("e1u1/clip_1"))
        #expect(GameProfile.quake2.opacity(ofSurfaceFlags: 0x10 | 1) == 0.33)
        #expect(GameProfile.quake2.opacity(ofSurfaceFlags: 1) == 1)
    }

    @Test("A dot in a name is part of it unless an image's extension follows")
    func dottedName() throws {
        let library = try library(.quake3, ["textures/a/lamp.glow.tga": targa(width: 4, height: 4, red: 30)])
        #expect(library.names == ["a/lamp.glow"])
        #expect(try library.texture(named: "a/lamp.glow")?.image.pixels[0] == 30)
    }

    @Test("What is wrong in a shader is named with its file and line, words only where all are known")
    func shaderProblems() throws {
        let shader = """
            textures/a/good
            {
                { 
                    map $lightmap
                }
                {
                    map textures/a/there.tga
                }
            }
            textures/a/bad
            {
                surfaceparm nodrow
                {
                    clampmap textures/a/gone.tga
                    blendfun add
                }
            }
            """
        for (game, words) in [(GameID.fakk2, true), (.quake3, false)] {
            let files = [
                "scripts/a.shader": Data(shader.utf8), "textures/a/there.tga": targa(width: 4, height: 4, red: 1),
            ]
            let library = try library(game, files)
            #expect(library.shaderProblems(of: "a/good") == [] && library.shaderProblems(of: "a/there") == [])
            let all = [
                "a.shader, line 12: Unknown surfaceparm value “nodrow”",
                "a.shader, line 14: The game has no picture “textures/a/gone.tga”",
                "a.shader, line 15: Unknown stage keyword “blendfun”",
            ]
            #expect(library.shaderProblems(of: "A\\Bad") == (words ? all : [all[1]]))
        }
    }

    @Test("A damaged file is named, and the others still load")
    func damaged() throws {
        let good = QuakeFiles.texture(named: "good", width: 16, height: 16) { _, _ in 1 }
        let library = try library(
            .quake,
            [
                "gfx/palette.lmp": QuakeFiles.palette, "gfx/a.wad": Data("WAD2".utf8),
                "gfx/b.wad": QuakeFiles.wad([("good", 68, good), ("bad", 68, good.prefix(50))]),
            ])
        #expect(library.problems.map(\.file) == ["gfx/a.wad"])
        #expect(try library.texture(named: "good") != nil)
        let error = #expect(throws: MalformedDataError.self) { try library.texture(named: "bad") }
        #expect(error?.file == "gfx/b.wad, bad")
    }

    @Test("Without its palette a game's textures can't be shown")
    func noPalette() {
        let error = #expect(throws: MalformedDataError.self) { try library(.quake2, [:]) }
        #expect(error?.file == "pics/colormap.pcx")
    }
}
