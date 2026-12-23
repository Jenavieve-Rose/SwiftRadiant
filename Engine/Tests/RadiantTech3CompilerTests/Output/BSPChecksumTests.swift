// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantBSP
import RadiantFileSystem
import RadiantFoundation
import RadiantTestSupport
import Testing

/// The header checksum of Ritual's maps, which pins the MD4 behind it (id's `md4.c` declares its word
/// `unsigned long`, 64 bits on today's Macs, so a straight port gets other digests; owner's decision of
/// 21 Dec 2026: test only).
@Suite("BSP header checksum")
struct BSPChecksumTests {
    /// Returns whether a file's stored checksum is the block checksum of its header with that field zero.
    ///
    /// - Parameter bytes: A version 12 map.
    /// - Returns: `true` when the stored value is the computed one.
    /// - Throws: ``MalformedDataError`` when the header is unreadable.
    static func checksumMatches(_ bytes: [UInt8]) throws -> Bool {
        var header = Array(bytes[0..<BSPHeader.size])
        let stored = try BSPHeader(bytes: bytes, name: "map.bsp").checksum
        header.replaceSubrange(8..<12, with: [0, 0, 0, 0])
        return BlockChecksum.checksum(of: header) == stored
    }

    /// The archive's maps: the retail copies at its top, the examples built with Ritual's public tools, and a
    /// 2023 recompile of swamp1.
    static var archivePaths: [String] {
        let examples =
            (MapSources.directory.flatMap {
                try? FileManager.default.contentsOfDirectory(
                    atPath: $0.appending(path: "example").resolvingSymlinksInPath().path(percentEncoded: false))
            } ?? []).filter { $0.hasSuffix(".bsp") }.map { "example/\($0)" }
        return MapSources.bspPaths + examples.sorted() + ["swamp1/swamp1.bsp"]
    }

    @Test("Every archive map's checksum is the block checksum of its zeroed header", MapSources.enabled)
    func archiveMaps() throws {
        let paths = Self.archivePaths
        #expect(paths.count == 63)
        for path in paths {
            let bytes = try #require(MapSources.bytes(at: path))
            #expect(try Self.checksumMatches(bytes), "\(path)")
        }
    }

    @Test("Every map in the retail archives has that checksum", .tags(.retailData), RetailData.enabled)
    func retailMaps() throws {
        let url = try #require(RetailData.archive(named: "pak0.pk3"))
        let archive = try ZipArchive(at: url, name: "fakk/pak0.pk3")
        let maps = archive.entries.filter { $0.name.lowercased().hasSuffix(".bsp") }
        #expect(maps.count >= 30)
        for entry in maps { #expect(try Self.checksumMatches(archive.contents(of: entry)), "\(entry.name)") }
    }
}
