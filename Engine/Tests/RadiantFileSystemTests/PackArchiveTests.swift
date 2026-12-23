// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantFileSystem

/// PAK archives read as Quake and Quake II read them, and damaged ones say where.
@Suite("PAK archives")
struct PackArchiveTests {
    /// Writes an archive and opens it.
    ///
    /// - Parameter data: The archive's bytes.
    /// - Returns: The archive.
    /// - Throws: The archive's error.
    private func open(_ data: Data) throws -> PackArchive {
        let workspace = try TemporaryWorkspace()
        return try PackArchive(at: workspace.write(data, to: "pak0.pak"), name: "id1/pak0.pak")
    }

    @Test("Files keep their directory's order, names and contents")
    func reads() throws {
        var builder = PackBuilder()
        builder.add("maps/start.bsp", "map")
        builder.add("gfx/palette.lmp", "")
        let archive = try open(builder.data)
        #expect(archive.entries.map(\.name) == ["maps/start.bsp", "gfx/palette.lmp"])
        #expect(try archive.contents(of: archive.entries[0]) == Array("map".utf8))
        #expect(try archive.contents(of: archive.entries[1]).isEmpty)
        #expect(archive.problems.isEmpty)
    }

    @Test("An entry outside the file is left out and named; the rest stay")
    func badEntry() throws {
        var builder = PackBuilder()
        builder.add("good.txt", "good")
        builder.addEntry("bad.txt", offset: 5, size: 1_000_000)
        builder.addEntry("worse.txt", offset: -1, size: 4)
        let archive = try open(builder.data)
        #expect(archive.entries.map(\.name) == ["good.txt"])
        #expect(archive.problems.count == 2)
        #expect(archive.problems[0].description.contains("bad.txt"))
        // The directory begins after the 12-byte header and 4 bytes of contents; the bad entry is its second.
        #expect(archive.problems[0].offset == 16 + 64)
    }

    @Test("A file that isn't a whole archive is refused with its name", arguments: [0, 3, 11, 12, 40])
    func cutShort(length: Int) throws {
        var builder = PackBuilder()
        builder.add("good.txt", "good")
        let error = #expect(throws: MalformedDataError.self) { try open(builder.data.prefix(length)) }
        #expect(error?.file == "id1/pak0.pak")
    }

    @Test("Another kind of file is refused")
    func wrongKind() throws {
        let error = #expect(throws: MalformedDataError.self) { try open(Data(repeating: 0x50, count: 100)) }
        #expect(error?.section == "header")
    }
}
