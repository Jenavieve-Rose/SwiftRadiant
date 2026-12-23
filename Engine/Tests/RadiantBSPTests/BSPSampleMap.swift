// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantTestSupport

@testable import RadiantBSP

/// Builds small version 12 maps in memory for the BSP tests; no binary fixtures are kept.
///
/// ``init()`` holds a valid one-of-everything map. A test changes a lump's bytes with ``set(_:_:)`` and
/// reads ``bytes`` to get the file.
struct BSPSampleMap {
    /// The bytes of each lump.
    private(set) var lumps: [BSPLump: [UInt8]] = [:]

    /// The file name the tests read it as.
    static let name = "maps/sample.bsp"

    /// A valid map: one record in every lump, all pointing at each other.
    init() {
        lumps[.shaders] = Self.record(text: "textures/test/wall", ints: [4, 1, 7], extra: 0)
        lumps[.planes] = Self.words([0, 0, 1.0.bitPattern32, 5.0.bitPattern32])
        let none = UInt32(bitPattern: -1)
        lumps[.surfaces] = Self.words([0, none, 1, 0, 0, 0, 0, none] + [UInt32](repeating: 0, count: 19))
        lumps[.brushSides] = Self.words([0, 0])
        lumps[.brushes] = Self.words([0, 1, 0])
        lumps[.leafBrushes] = Self.words([0])
        lumps[.leafSurfaces] = Self.words([0])
        lumps[.leafs] = Self.words([0, 0] + [UInt32](repeating: 0, count: 6) + [0, 1, 0, 1])
        lumps[.nodes] = Self.words([0, none, none] + [UInt32](repeating: 0, count: 6))
        lumps[.models] = Self.words([UInt32](repeating: 0, count: 6) + [0, 1, 0, 1])
        lumps[.fogs] = Self.record(text: "textures/test/fog", ints: [0, none], extra: 0)
        lumps[.visibility] = Self.words([1, 1]) + [0xFF]
        lumps[.entities] = Array("{ \"classname\" \"worldspawn\" }\u{0}".utf8)
        lumps[.entLights] = Self.words([UInt32](repeating: 0, count: 14))
        lumps[.lightDefs] = Self.words([UInt32](repeating: 0, count: 13))
    }

    /// Replaces one lump's bytes.
    ///
    /// - Parameters:
    ///   - lump: The lump.
    ///   - bytes: Its new bytes.
    /// - Returns: The map with the change.
    func set(_ lump: BSPLump, _ bytes: [UInt8]) -> BSPSampleMap {
        var copy = self
        copy.lumps[lump] = bytes
        return copy
    }

    /// Replaces one 32-bit word of a lump.
    ///
    /// - Parameters:
    ///   - lump: The lump.
    ///   - byteOffset: The word's place in the lump.
    ///   - value: The new value.
    /// - Returns: The map with the change.
    func patching(_ lump: BSPLump, at byteOffset: Int, to value: Int32) -> BSPSampleMap {
        var bytes = lumps[lump] ?? []
        for index in 0..<4 { bytes[byteOffset + index] = UInt8(truncatingIfNeeded: value >> (8 * index)) }
        return set(lump, bytes)
    }

    /// The file: the header and directory, then the lumps one after another.
    var bytes: [UInt8] {
        var builder = ByteBuilder()
        builder.append(BSPHeader.ident)
        builder.append(BSPHeader.version)
        builder.append(UInt32(0))
        var position = BSPHeader.size
        for lump in BSPLump.allCases {
            let length = lumps[lump]?.count ?? 0
            builder.append(UInt32(position))
            builder.append(UInt32(length))
            position += length
        }
        for lump in BSPLump.allCases { builder.append(bytes: lumps[lump] ?? []) }
        return Array(builder.data)
    }

    /// The offset in the file where a lump starts.
    ///
    /// - Parameter lump: The lump.
    /// - Returns: The offset.
    func offset(of lump: BSPLump) -> Int {
        var position = BSPHeader.size
        for other in BSPLump.allCases {
            if other == lump { return position }
            position += lumps[other]?.count ?? 0
        }
        return position
    }

    /// Writes 32-bit words.
    private static func words(_ values: [UInt32]) -> [UInt8] {
        var builder = ByteBuilder()
        for value in values { builder.append(value) }
        return Array(builder.data)
    }

    /// Writes a 64-byte name and some words.
    private static func record(text: String, ints: [UInt32], extra _: Int) -> [UInt8] {
        var builder = ByteBuilder()
        builder.append(text: text, paddedTo: 64)
        for value in ints { builder.append(value) }
        return Array(builder.data)
    }
}

extension Double {
    /// The bit pattern of this number as a 32-bit float.
    var bitPattern32: UInt32 { Float(self).bitPattern }
}
