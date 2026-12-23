// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `COM_LoadPackFile`, Quake's common.c, `FS_LoadPackFile`, Quake II's files.c, and `dpackheader_t` and
// `dpackfile_t`, its qfiles.h
public import Foundation
public import RadiantFoundation

/// A PAK archive open for reading, the container of Quake's and Quake II's files.
///
/// The files lie in it uncompressed, and a directory gives each one's name, place and size. Opening an archive reads
/// only the directory. An entry that points outside the file is left out and named in ``problems``, so one bad entry
/// doesn't cost the rest. Copies share the open file, and any number of tasks may read at once.
///
/// ```swift
/// let archive = try PackArchive(at: url, name: "id1/pak0.pak")
/// let palette = try archive.entries.first { $0.name == "gfx/palette.lmp" }.map(archive.contents)
/// ```
public struct PackArchive: Sendable {
    /// One file in a PAK archive.
    ///
    /// ```swift
    /// let largest = archive.entries.max { $0.size < $1.size }
    /// ```
    public struct Entry: Equatable, Sendable {
        /// The file's path in the game, as the archive spells it.
        public let name: String

        /// The distance in bytes from the start of the archive to the contents.
        public let offset: Int

        /// The size of the contents in bytes.
        public let size: Int
    }

    /// The first four bytes of every archive.
    private static let signature = Array("PACK".utf8)

    /// The size of the header in bytes: the signature, then the place and the size of the directory.
    private static let headerSize = 12

    /// The size of the name in a directory entry, in bytes.
    private static let nameSize = 56

    /// The size of a directory entry in bytes: the name, then the place and the size of the contents.
    private static let entrySize = nameSize + 8

    /// The files in the archive, in the order of its directory.
    public let entries: [Entry]

    /// What is wrong with each entry that was left out.
    public let problems: [MalformedDataError]

    /// The archive's file.
    private let file: RandomAccessFile

    /// Opens an archive and reads its directory.
    ///
    /// The engines allow 2,048 files in Quake and 4,096 in Quake II. Neither limit is kept here, because later
    /// engines lifted them and mods use that.
    ///
    /// - Parameters:
    ///   - url: The archive's location.
    ///   - name: The archive's name for error messages.
    /// - Throws: `MalformedDataError` when the file can't be opened, isn't a PAK archive, or is cut short.
    public init(at url: URL, name: String) throws(MalformedDataError) {
        file = try RandomAccessFile(at: url, name: name)
        var header = BinaryReader(
            [UInt8](try file.read(at: 0, count: Self.headerSize, for: "header")), file: name, section: "header")
        guard try header.readBytes(4) == Self.signature else {
            throw MalformedDataError(file: name, section: "header", offset: 0, reason: "not a PAK archive")
        }
        let offset = Int(try header.read(Int32.self))
        let size = Int(try header.read(Int32.self))
        guard size.isMultiple(of: Self.entrySize) else {
            throw header.malformed("a directory of \(size) bytes doesn't hold whole entries")
        }
        let directory = [UInt8](try file.read(at: offset, count: size, for: "directory"))
        var reader = BinaryReader(directory, file: name, section: "directory", startingAt: offset)
        (entries, problems) = try Self.readEntries(from: &reader, fileSize: file.size)
    }

    /// Reads the directory.
    ///
    /// - Parameters:
    ///   - reader: The directory's reader.
    ///   - fileSize: The archive's size in bytes.
    /// - Returns: The entries whose contents lie in the file, and what is wrong with the others.
    /// - Throws: `MalformedDataError` when the directory is cut short.
    private static func readEntries(
        from reader: inout BinaryReader, fileSize: Int
    ) throws(MalformedDataError) -> ([Entry], [MalformedDataError]) {
        var entries: [Entry] = []
        var problems: [MalformedDataError] = []
        while !reader.isAtEnd {
            let start = reader
            let name = try reader.readText(width: nameSize)
            let offset = Int(try reader.read(Int32.self))
            let size = Int(try reader.read(Int32.self))
            if offset >= 0, size >= 0, offset + size <= fileSize {
                entries.append(Entry(name: name, offset: offset, size: size))
            } else {
                problems.append(
                    start.malformed("\(name) is left out: its \(size) bytes at \(offset) aren't in the file"))
            }
        }
        return (entries, problems)
    }

    /// Reads the whole contents of a file in the archive.
    ///
    /// ```swift
    /// let map = try archive.contents(of: entry)
    /// ```
    ///
    /// - Parameter entry: One of ``entries``.
    /// - Returns: The contents.
    /// - Throws: `MalformedDataError` when the entry is not one of this archive's and lies outside it.
    public func contents(of entry: Entry) throws(MalformedDataError) -> [UInt8] {
        [UInt8](try file.read(at: entry.offset, count: entry.size, for: entry.name))
    }
}
