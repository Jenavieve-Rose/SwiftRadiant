// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `ParseBspHeader` and `ValidateBspLumps` in the reference's `engine/formats/src/bsp.cpp`
public import RadiantFoundation

/// The 12 bytes and 20-entry directory that start a map.
///
/// ```swift
/// let header = try BSPHeader(bytes: bytes, name: "maps/m1l1.bsp")
/// ```
public struct BSPHeader: Equatable, Sendable {
    /// The identifier `FAKK`, read as a little-endian number.
    public static let ident: UInt32 = 0x4B4B_4146

    /// The only version the game reads.
    public static let version: Int32 = 12

    /// The header's size in bytes: three numbers and 20 directory entries.
    public static let size = 12 + BSPLump.allCases.count * 8

    /// The map compiler's checksum.
    public let checksum: UInt32

    /// Where each lump lies, in the order of ``BSPLump``.
    public let lumps: [BSPLumpLocation]

    /// Reads and checks a map's header.
    ///
    /// Every lump with bytes must start after the header, end inside the file and hold a whole number of
    /// records. Errors name the lump and give its start; a lump of no bytes is not checked.
    ///
    /// - Parameters:
    ///   - bytes: The whole file.
    ///   - name: The file's path, for errors.
    /// - Throws: ``MalformedDataError`` when the file is short, has another ident or version, or a lump is bad.
    public init(bytes: [UInt8], name: String) throws(MalformedDataError) {
        var reader = BinaryReader(bytes, file: name, section: "header")
        guard bytes.count >= Self.size else {
            throw MalformedDataError(
                file: name, section: "header", offset: 0, reason: "file is shorter than the header")
        }
        guard try reader.read(UInt32.self) == Self.ident else {
            throw MalformedDataError(file: name, section: "header", offset: 0, reason: "wrong ident (expected FAKK)")
        }
        let version = try reader.read(Int32.self)
        guard version == Self.version else {
            throw MalformedDataError(
                file: name, section: "header", offset: 4,
                reason: "wrong version \(version) (expected \(Self.version))")
        }
        checksum = try reader.read(UInt32.self)
        var lumps: [BSPLumpLocation] = []
        for _ in BSPLump.allCases {
            let offset = try reader.read(UInt32.self)
            let length = try reader.read(UInt32.self)
            lumps.append(BSPLumpLocation(offset: Int(offset), length: Int(length)))
        }
        self.lumps = lumps
        for lump in BSPLump.allCases {
            try Self.validate(lump, at: lumps[lump.rawValue], fileSize: bytes.count, name: name)
        }
    }

    /// Checks one lump's place in the file.
    ///
    /// - Parameters:
    ///   - lump: The lump.
    ///   - location: Where the directory puts it.
    ///   - fileSize: The file's size in bytes.
    ///   - name: The file's path.
    /// - Throws: ``MalformedDataError`` when it is outside the file or not a whole number of records.
    private static func validate(
        _ lump: BSPLump, at location: BSPLumpLocation, fileSize: Int, name: String
    ) throws(MalformedDataError) {
        guard location.length != 0 else { return }
        if location.offset < size || location.offset + location.length > fileSize {
            throw MalformedDataError(
                file: name, section: lump.name, offset: location.offset,
                reason: "lump is out of range (\(location.length) bytes at \(location.offset) of \(fileSize))")
        }
        if location.length % lump.recordSize != 0 {
            throw MalformedDataError(
                file: name, section: lump.name, offset: location.offset,
                reason: "length \(location.length) is not a multiple of \(lump.recordSize)")
        }
    }
}
