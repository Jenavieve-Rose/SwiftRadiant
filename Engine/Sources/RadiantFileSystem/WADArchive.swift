// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `wadinfo_t` and `lumpinfo_t`, WinQuake's wad.h, and `W_GetLumpinfo`, its wad.c
public import RadiantFoundation

/// What a lump of a WAD holds (`TYP_*`).
///
/// A number the original engine doesn't know is kept as it is, because mods use some.
///
/// ```swift
/// let textures = archive.lumps.filter { $0.kind == .texture }
/// ```
public struct WADLumpKind: RawRepresentable, Hashable, Sendable {
    /// The number in the archive's directory.
    public let rawValue: UInt8

    /// Creates a kind from the number in an archive's directory.
    ///
    /// - Parameter rawValue: The number.
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    /// A palette (`TYP_PALETTE`).
    public static let palette = WADLumpKind(rawValue: 64)

    /// A picture of the status bar or a menu (`TYP_QPIC`).
    public static let picture = WADLumpKind(rawValue: 66)

    /// A wall texture (`TYP_MIPTEX`).
    ///
    /// Quake's `gfx.wad` also marks its font so, though the font is bare pixels.
    public static let texture = WADLumpKind(rawValue: 68)
}

/// A WAD archive: Quake's texture collections, and `gfx.wad` with its status bar.
///
/// A mapper picks textures from WADs, and the compiler copies the ones used into the map. The archive lies in a PAK
/// or beside the game, so it is read from bytes that are loaded already.
///
/// ```swift
/// let archive = try WADArchive(contents: bytes, file: "gfx/base.wad")
/// if let lump = archive.lump(named: "METAL1_1") { decode(archive.contents(of: lump)) }
/// ```
public struct WADArchive: Sendable {
    /// One entry of a WAD.
    ///
    /// ```swift
    /// let bytes = archive.contents(of: lump)
    /// ```
    public struct Lump: Equatable, Sendable {
        /// The name, as the archive spells it.
        public let name: String

        /// What the lump holds.
        public let kind: WADLumpKind

        /// Where the bytes lie in the archive.
        let range: Range<Int>
    }

    /// The size of a directory entry in bytes.
    private static let entrySize = 32

    /// The lumps, in the order of the archive's directory.
    public let lumps: [Lump]

    /// The whole archive.
    private let bytes: [UInt8]

    /// The position in ``lumps`` of each name in lower case, the first of two equal ones.
    private let positions: [String: Int]

    /// Reads an archive's directory.
    ///
    /// - Parameters:
    ///   - contents: The whole file.
    ///   - file: The file's path, for error messages.
    /// - Throws: `MalformedDataError` when it isn't a WAD, is cut short, or holds a compressed lump, which no
    ///   Quake tool ever wrote.
    public init(contents: [UInt8], file: String) throws(MalformedDataError) {
        let whole = BinaryReader(contents, file: file)
        var header = whole
        guard try header.readBytes(4) == Array("WAD2".utf8) else { throw whole.malformed("not a Quake WAD") }
        let count = Int(try header.read(Int32.self))
        let offset = Int(try header.read(Int32.self))
        guard count >= 0 else { throw header.malformed("\(count) lumps") }
        var directory = try whole.section("directory", at: offset, count: count * Self.entrySize)
        var lumps: [Lump] = []
        lumps.reserveCapacity(count)
        while !directory.isAtEnd { lumps.append(try Self.readLump(from: &directory, in: whole)) }
        self.lumps = lumps
        bytes = contents
        positions = Dictionary(lumps.enumerated().map { ($1.name.lowercasedASCII, $0) }) { first, _ in first }
    }

    /// Reads one entry of the directory.
    ///
    /// - Parameters:
    ///   - directory: The directory's reader, which moves to the next entry.
    ///   - archive: A reader over the whole archive.
    /// - Returns: The lump.
    /// - Throws: `MalformedDataError` when the entry is cut short, compressed or outside the archive.
    private static func readLump(
        from directory: inout BinaryReader, in archive: BinaryReader
    ) throws(MalformedDataError) -> Lump {
        let start = directory
        let offset = Int(try directory.read(Int32.self))
        let size = Int(try directory.read(Int32.self))
        try directory.skip(4)
        let kind = WADLumpKind(rawValue: try directory.read(UInt8.self))
        let compression = try directory.read(UInt8.self)
        try directory.skip(2)
        let name = try directory.readText(width: 16)
        guard compression == 0 else { throw start.malformed("\(name) is compressed") }
        _ = try archive.section(name, at: offset, count: size)
        return Lump(name: name, kind: kind, range: offset..<offset + size)
    }

    /// Returns the first lump with a name.
    ///
    /// - Parameter name: The name, in any case.
    /// - Returns: The lump, or `nil` when there is none.
    public func lump(named name: String) -> Lump? { positions[name.lowercasedASCII].map { lumps[$0] } }

    /// Returns a lump's bytes.
    ///
    /// - Parameter lump: One of ``lumps``.
    /// - Returns: The bytes, or none when the lump is another archive's and lies outside this one.
    public func contents(of lump: Lump) -> [UInt8] { Array(bytes[lump.range.clamped(to: bytes.indices)]) }
}
