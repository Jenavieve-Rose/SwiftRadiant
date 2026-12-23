// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantBSP
import RadiantFileSystem
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantCollision

/// Checks the clip map's leafs, visibility, points and area floods against the reference's `cmdump` on the
/// retail maps (T4.2, T4.4).
@Suite("Visibility and areas")
struct VisibilityAreaTests {
    /// The maps of T4.2, as `Reference/collision.py` names them.
    static let fiveMaps = ["training", "zoo", "homes2evil", "swamp1", "intro"]

    @Test(
        "T4.2: visibility and areas on five maps match the reference's cmdump", .tags(.retailData, .parity),
        RetailData.enabled)
    func fiveMapsMatchCMDump() throws {
        let expected = try Self.fixtureLines("visibility-areas.txt")
        let files = try RetailMaps()
        var lines: [String] = []
        for name in Self.fiveMaps {
            let dump = ClipDump(map: try files.clipMap("maps/\(name).bsp"), path: "maps/\(name).bsp")
            lines += dump.summary() + (try dump.points()) + (try dump.floods(pairs: true))
        }
        #expect(lines.count == expected.count)
        let mismatch = zip(lines, expected).enumerated().first { $0.element.0 != $0.element.1 }
        let shown = mismatch.map { "line \($0.offset): \($0.element.0) ≠ \($0.element.1)" } ?? ""
        #expect(mismatch == nil, "\(shown)")
    }

    @Test(
        "T4.4: every retail map's leafs, visibility and joined areas match the reference's cmdump",
        .tags(.retailData, .parity, .long), RetailData.enabled, LongTests.enabled)
    func everyMapMatchesCMDump() throws {
        let expected = try Self.fixtureLines("visibility-all.txt")
        let files = try RetailMaps()
        let paths = expected.filter { $0.hasPrefix("cmdump map ") }.map { $0.split(separator: " ")[2] }
        #expect(paths.count == 49)
        var lines: [String] = []
        for path in paths.map(String.init) {
            let dump = ClipDump(map: try files.clipMap(path), path: path)
            lines += dump.summary() + (try dump.floods(pairs: false))
        }
        let differences = zip(lines, expected).filter { $0 != $1 }.map { "\($0) ≠ \($1)" }
        #expect(lines.count == expected.count)
        #expect(differences.isEmpty, "\(differences.prefix(10).joined(separator: "\n"))")
    }

    /// Reads a fixture's lines beside this file, comments left out.
    ///
    /// - Parameter name: The file name in `Fixtures`.
    /// - Returns: The lines.
    /// - Throws: The file system's error when the file can't be read.
    static func fixtureLines(_ name: String) throws -> [String] {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/\(name)")
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
            .filter { !$0.hasPrefix("#") }
    }
}

/// The retail data's maps, read through the file system as the reference's `CM_LoadMap` reads them.
struct RetailMaps {
    /// The file system over the retail data.
    let files: GameFiles

    /// Opens the retail data that ``RetailData/directory`` names.
    ///
    /// - Throws: An error when there is no retail data or it can't be mounted.
    init() throws {
        guard let fakk = RetailData.directory?.resolvingSymlinksInPath() else {
            throw MalformedDataError(file: "retail data", section: "folder", offset: 0, reason: "not found")
        }
        files = try GameFiles(folders: GameFolders(gameFolder: fakk))
    }

    /// Loads a map's clip map.
    ///
    /// - Parameter path: The map's game path.
    /// - Returns: The clip map.
    /// - Throws: An error when the map is missing or malformed.
    func clipMap(_ path: String) throws -> ClipMap {
        guard let bytes = try files.contents(of: path) else {
            throw MalformedDataError(file: path, offset: 0, reason: "not found")
        }
        return try ClipMap(map: try BSPMap(bytes: bytes, name: path))
    }
}
