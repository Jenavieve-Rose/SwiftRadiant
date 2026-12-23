// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `WriteBSPFile`, `AddLump` and `SwapBSPFile` in id's common/bspfile.c, and `ParseBspHeader` in the
// reference's `engine/formats/src/bsp.cpp`
import RadiantBSP
import RadiantFoundation

/// Writing a version 12 map.
extension BSPFile {
    /// The file's identifier, the bytes `FAKK`.
    private static let identBytes: [UInt8] = Array("FAKK".utf8)

    /// Returns the header's checksum: the block checksum of the 172-byte header with its checksum field zero.
    ///
    /// It covers the ident, version and lump directory, not the lumps' data, so it changes whenever a lump's
    /// offset or length does. Found from the retail maps: it reproduces all 30 retail BSPs, the 31 example maps
    /// built with Ritual's public tools and a 2023 recompile.
    ///
    /// - Parameter header: The header's 172 bytes; its checksum field is ignored.
    /// - Returns: `Com_BlockChecksum` of the header with that field zero.
    static func checksum(ofHeader header: [UInt8]) -> UInt32 {
        var zeroed = header
        zeroed.replaceSubrange(8..<12, with: repeatElement(UInt8(0), count: 4))
        return BlockChecksum.checksum(of: zeroed)
    }

    /// Returns the file's bytes (`WriteBSPFile`).
    ///
    /// The header holds the ident, the version 12, the checksum (``checksum(ofHeader:)``), and for each of the
    /// 20 lumps its offset and length. The lumps follow in the directory's order, each starting on a multiple
    /// of four bytes: a lump whose length is not one is followed by zero bytes, which its length does not count
    /// (`AddLump`).
    ///
    /// - Returns: The bytes of a `.bsp` file.
    public func bytes() -> [UInt8] {
        let lumps = lumpBytes()
        var directory: [(offset: Int, length: Int)] = []
        var offset = BSPHeader.size
        for lump in lumps {
            directory.append((offset, lump.count))
            offset += (lump.count + 3) & ~3
        }
        var writer = ByteWriter()
        writer.write(bytes: Self.identBytes)
        writer.write(BSPHeader.version)
        writer.write(UInt32(0))
        for entry in directory {
            writer.write(UInt32(truncatingIfNeeded: entry.offset))
            writer.write(UInt32(truncatingIfNeeded: entry.length))
        }
        let checksum = Self.checksum(ofHeader: writer.bytes)
        var header = ByteWriter()
        header.write(checksum)
        var bytes = writer.bytes
        bytes.replaceSubrange(8..<12, with: header.bytes)
        writer = ByteWriter()
        writer.write(bytes: bytes)
        for lump in lumps {
            writer.write(bytes: lump)
            writer.write(bytes: repeatElement(UInt8(0), count: (4 - lump.count % 4) % 4))
        }
        return writer.bytes
    }

    /// Returns each lump's bytes, without padding, in the order of ``BSPLump``.
    ///
    /// - Returns: Twenty byte arrays.
    private func lumpBytes() -> [[UInt8]] {
        [
            Self.encode(shaders, with: Self.write),
            Self.encode(planes, with: Self.write),
            lightmaps,
            Self.encode(surfaces, with: Self.write),
            Self.encode(drawVerts, with: Self.write),
            Self.encode(drawIndexes, with: Self.write),
            Self.encode(leafBrushes, with: Self.write),
            Self.encode(leafSurfaces, with: Self.write),
            Self.encode(leafs, with: Self.write),
            Self.encode(nodes, with: Self.write),
            Self.encode(brushSides, with: Self.write),
            Self.encode(brushes, with: Self.write),
            Self.encode(fogs, with: Self.write),
            Self.encode(models, with: Self.write),
            entityBytes(),
            visibilityBytes(),
            lightGrid,
            Self.encode(entLights, with: Self.write),
            entLightsVis,
            Self.encode(lightDefs, with: Self.write),
        ]
    }

    /// Returns the entity lump: the text and a zero byte.
    ///
    /// - Returns: The bytes.
    private func entityBytes() -> [UInt8] {
        entities.gameBytes + [0]
    }

    /// Returns the visibility lump: the cluster count, the row size and the rows; no bytes when there are no
    /// clusters.
    ///
    /// - Returns: The bytes.
    private func visibilityBytes() -> [UInt8] {
        guard visibility != .empty else { return [] }
        var writer = ByteWriter()
        writer.write(Int32(truncatingIfNeeded: visibility.clusterCount))
        writer.write(Int32(truncatingIfNeeded: visibility.clusterBytes))
        writer.write(bytes: visibility.bits)
        return writer.bytes
    }

    /// Writes every record of a lump into a fresh buffer.
    ///
    /// - Parameters:
    ///   - records: The records.
    ///   - write: Writes one record.
    /// - Returns: The bytes.
    private static func encode<Record>(
        _ records: [Record], with write: (inout ByteWriter, Record) -> Void
    ) -> [UInt8] {
        var writer = ByteWriter()
        for record in records { write(&writer, record) }
        return writer.bytes
    }
}
