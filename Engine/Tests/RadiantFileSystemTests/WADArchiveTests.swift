// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantFileSystem

/// Quake's WAD archives list and read, and damaged ones say where.
@Suite("WAD archives")
struct WADArchiveTests {
    /// Three lumps: a palette, a texture, and a kind the original engine doesn't know, which mods use.
    private let example = QuakeFiles.wad([
        ("PALETTE", 64, Data([1, 2])), ("Wall", 68, Data([3])), ("CONCHARS", 69, Data([4, 5, 6])),
    ])

    @Test("Lumps keep their order, names and kinds, and are found in any case")
    func reads() throws {
        let archive = try WADArchive(contents: [UInt8](example), file: "gfx/base.wad")
        #expect(archive.lumps.map(\.name) == ["PALETTE", "Wall", "CONCHARS"])
        #expect(archive.lumps.map(\.kind) == [.palette, .texture, WADLumpKind(rawValue: 69)])
        #expect(archive.lump(named: "wall").map(archive.contents) == [3])
        #expect(archive.lump(named: "floor") == nil)
    }

    @Test("Cut short anywhere, it is refused with its name", arguments: [0, 3, 11, 17, 60, 113])
    func cutShort(length: Int) {
        let error = #expect(throws: MalformedDataError.self) {
            try WADArchive(contents: [UInt8](example.prefix(length)), file: "gfx/base.wad")
        }
        #expect(error?.file == "gfx/base.wad")
    }

    @Test("A compressed lump is refused")
    func compressed() {
        var bytes = [UInt8](example)
        bytes[12 + 6 + 13] = 1
        #expect(throws: MalformedDataError.self) { try WADArchive(contents: bytes, file: "gfx/base.wad") }
    }
}
