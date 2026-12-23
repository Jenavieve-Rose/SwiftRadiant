// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: WriteBSPFile, id's common/bspfile.c (the lump table it writes)

import Testing

extension GeometryOracleTests {
    /// The lumps the BSP stage writes in full, by number: shaders, planes, surfaces, indexes, leaf brushes, leaf
    /// surfaces, leafs, nodes, brush sides, brushes, fogs, models and light definitions.
    ///
    /// The others are left out: the lightmaps (2), the vertex colours and some texture coordinates and normals
    /// of the vertices (4, checked field by field), and the visibility and light grid (15 to 18), which other
    /// stages write; and the entities (14) where the source drifted from Ritual's file (``entityDrift``).
    static let wholeLumps = [0, 1, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 19]

    /// One lump's bytes from a file's lump table.
    ///
    /// - Parameters:
    ///   - number: The lump's number.
    ///   - file: The file.
    /// - Returns: The bytes, or none when the table is short.
    static func lump(_ number: Int, of file: [UInt8]) -> ArraySlice<UInt8> {
        let entry = 12 + number * 8
        guard entry + 8 <= file.count else { return [] }
        let word = { (at: Int) in (0..<4).reduce(0) { $0 | Int(file[at + $1]) << (8 * $1) } }
        let (offset, length) = (word(entry), word(entry + 4))
        guard offset + length <= file.count else { return [] }
        return file[offset..<(offset + length)]
    }

    /// Checks that every lump the BSP stage writes is Ritual's byte for byte.
    ///
    /// - Parameters:
    ///   - ours: Our file.
    ///   - retail: Ritual's file.
    ///   - oracle: The retail file's name.
    static func expectWholeLumps(_ ours: [UInt8], _ retail: [UInt8], oracle: String) {
        let entities = entityDrift[oracle] == nil ? [14] : []
        for number in wholeLumps + entities {
            let (mine, theirs) = (lump(number, of: ours), lump(number, of: retail))
            // Neither file has a fog volume, so only the fog lump may be empty.
            #expect(!theirs.isEmpty || number == 12, "lump \(number) is empty")
            let first = zip(mine, theirs).enumerated().first { $0.element.0 != $0.element.1 }?.offset
            #expect(
                mine.elementsEqual(theirs),
                "lump \(number): \(mine.count) bytes against \(theirs.count), first difference at \(first ?? -1)")
        }
    }
}
