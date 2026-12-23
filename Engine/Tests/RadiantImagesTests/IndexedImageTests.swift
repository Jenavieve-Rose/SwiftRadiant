// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantImages

/// Quake's and Quake II's palette images decode, and damaged ones say where (T1.5).
@Suite("Palette images")
struct IndexedImageTests {
    @Test("A palette gives an index its colour")
    func palette() throws {
        let palette = try Palette(contents: [UInt8](QuakeFiles.palette), file: "gfx/palette.lmp")
        let image = IndexedImage(width: 2, height: 1, pixels: [0, 200])
        #expect(image.colored(with: palette).pixels == [0, 255, 7, 255, 200, 55, 7, 255])
        let cutOut = IndexedImage(width: 2, height: 1, pixels: [255, 1]).colored(with: palette, transparentIndex: 255)
        #expect(cutOut.hasAlpha && cutOut.pixels == [0, 0, 0, 0, 1, 254, 7, 255])
        #expect(throws: MalformedDataError.self) { try Palette(contents: [1, 2, 3], file: "gfx/palette.lmp") }
    }

    @Test("A Quake texture has its name, size and four sizes")
    func quakeTexture() throws {
        let bytes = QuakeFiles.texture(named: "Wall_1", width: 32, height: 16) { column, row in UInt8(column + row * 8)
        }
        let texture = try QuakeTexture(contents: [UInt8](bytes), file: "wall")
        #expect(texture.name == "Wall_1")
        #expect(texture.levels.map(\.width) == [32, 16, 8, 4] && texture.levels.map(\.height) == [16, 8, 4, 2])
        #expect(texture.levels[0].pixels[33] == 9)
        #expect(texture.levels[3].pixels == Array(repeating: 3, count: 8))
        #expect(!texture.isCutOut)
        let fence = QuakeFiles.texture(named: "{fence", width: 16, height: 16) { _, _ in 255 }
        #expect(try QuakeTexture(contents: [UInt8](fence), file: "fence").isCutOut)
    }

    @Test("A Quake II texture also has its flags and next frame")
    func wal() throws {
        let bytes = QuakeFiles.wal(
            named: "e1u1/lava", width: 16, height: 16, next: "e1u1/lava2", flags: (0x9, 0x8, 300)
        ) { _, _ in 5 }
        let texture = try WALTexture(contents: [UInt8](bytes), file: "textures/e1u1/lava.wal")
        #expect(texture.name == "e1u1/lava" && texture.nextFrame == "e1u1/lava2")
        #expect(texture.surfaceFlags == 0x9 && texture.contentFlags == 0x8 && texture.value == 300)
        #expect(texture.levels.count == 4 && texture.levels[0].pixels.allSatisfy { $0 == 5 })
    }

    @Test("A map's textures are read, gaps left out", arguments: [29, 0x3250_5342, 0x4253_5032] as [Int32])
    func mapTextures(version: Int32) throws {
        let first = QuakeFiles.texture(named: "a", width: 16, height: 16) { _, _ in 1 }
        let second = QuakeFiles.texture(named: "b", width: 16, height: 32) { _, _ in 2 }
        let map = QuakeFiles.map(textures: [first, nil, second], version: version)
        let textures = try QuakeTexture.textures(inMap: [UInt8](map), file: "maps/a.bsp")
        #expect(textures.map(\.name) == ["a", "b"])
        #expect(textures[1].levels[0].height == 32)
    }

    @Test("A map of another game is refused")
    func otherMap() {
        #expect(throws: MalformedDataError.self) {
            try QuakeTexture.textures(inMap: [UInt8]("IBSP".utf8) + [38, 0, 0, 0], file: "maps/a.bsp")
        }
    }

    @Test("Textures cut short anywhere are refused with their file", arguments: [0, 10, 39, 41, 300, 379])
    func cutShort(length: Int) {
        let bytes = QuakeFiles.texture(named: "wall", width: 16, height: 16) { _, _ in 0 }
        let error = #expect(throws: MalformedDataError.self) {
            try QuakeTexture(contents: [UInt8](bytes.prefix(length)), file: "wall")
        }
        #expect(error?.file == "wall")
        let wal = QuakeFiles.wal(named: "wall", width: 16, height: 16) { _, _ in 0 }
        #expect(throws: MalformedDataError.self) {
            try WALTexture(contents: [UInt8](wal.prefix(length)), file: "wall.wal")
        }
    }

    @Test("An impossible size is refused before anything is allocated", arguments: [0, 5000, 0xFFFF_FFFF])
    func badSize(width: Int) {
        var header = ByteBuilder()
        header.append(text: "wall", paddedTo: 16)
        header.append(UInt32(width))
        for value in [16, 40, 40, 40, 40] as [UInt32] { header.append(value) }
        #expect(throws: MalformedDataError.self) { try QuakeTexture(contents: [UInt8](header.data), file: "wall") }
    }
}

/// PCX pictures decode, including ones id's own reader gets wrong.
@Suite("PCX")
struct PCXImageTests {
    /// Decodes a picture.
    ///
    /// - Parameter data: The file.
    /// - Returns: The picture.
    /// - Throws: The decoder's error.
    private func decode(_ data: Data) throws -> PCXImage { try PCXImage(contents: [UInt8](data), file: "a.pcx") }

    @Test("Runs and single bytes decode, and the palette comes along")
    func decodes() throws {
        // A run of three 5s then a 6; and a 200, which must be written as a run of one.
        let picture = try decode(QuakeFiles.pcx(width: 4, rows: [[0xC3, 5, 6], [0xC1, 200, 1, 2, 3]], rowSize: 4))
        #expect(picture.image == IndexedImage(width: 4, height: 2, pixels: [5, 5, 5, 6, 200, 1, 2, 3]))
        #expect(picture.palette.colors[3] == SIMD3(3, 252, 7))
    }

    @Test("Rows padded to an even length keep their place, where LoadPCX skews them")
    func paddedRows() throws {
        let picture = try decode(QuakeFiles.pcx(width: 3, rows: [[1, 2, 3, 0], [4, 5, 6, 0]], rowSize: 4))
        #expect(picture.image.pixels == [1, 2, 3, 4, 5, 6])
    }

    @Test("A run longer than its row stays inside the picture, where LoadPCX writes past the end")
    func longRun() throws {
        let picture = try decode(QuakeFiles.pcx(width: 2, rows: [[0xFF, 9]], rowSize: 2))
        #expect(picture.image.pixels == [9, 9])
    }

    @Test("Cut short, or another kind of PCX, is refused")
    func refused() {
        let good = QuakeFiles.pcx(width: 4, rows: [[1, 2, 3, 4]], rowSize: 4)
        for length in [0, 60, 127, 500] {
            #expect(throws: MalformedDataError.self) { try decode(good.prefix(length)) }
        }
        var deep = good
        deep[3] = 24
        #expect(throws: MalformedDataError.self) { try decode(deep) }
        #expect(throws: MalformedDataError.self) { try decode(QuakeFiles.pcx(width: 4, rows: [[1]], rowSize: 4)) }
    }
}
