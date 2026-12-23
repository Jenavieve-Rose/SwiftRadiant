// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
public import RadiantFileSystem
public import RadiantFoundation

/// The retail data opened for tests: every mounted pak's own entries, and the file system's winning copy
/// of each file.
///
/// The reference's reports walk the entries of every pak (a file patched in `pak4.pk3` is seen in `pak0.pk3` too)
/// and read other files through the search path, so both views are here.
public struct RetailAssets: Sendable {
    /// One file in one pak.
    public struct Entry: Sendable {
        /// The pak, as an index into ``RetailAssets/paks``.
        public let pak: Int

        /// The entry in that pak.
        public let entry: ZipEntry

        /// The file's path in the pak, as stored.
        public var name: String { entry.name }

        /// The file's extension after the last dot of its last component, in lower case, or "" when it has none.
        public var fileExtension: String {
            let last = name.split(separator: "/").last.map(String.init) ?? name
            guard let dot = last.lastIndex(of: ".") else { return "" }
            return String(last[last.index(after: dot)...]).lowercasedASCII
        }
    }

    /// The mounted paks, highest precedence first.
    public let paks: [ZipArchive]

    /// The file system over the retail data, for the winning copy of each file.
    public let files: GameFiles

    /// Opens the retail data that ``RetailData/directory`` names.
    ///
    /// - Throws: An error when there is no retail data or it can't be mounted.
    public init() throws {
        guard let fakk = RetailData.directory?.resolvingSymlinksInPath() else {
            throw MalformedDataError(file: "retail data", section: "folder", offset: 0, reason: "not found")
        }
        files = try GameFiles(folders: GameFolders(gameFolder: fakk))
        paks = files.archives
    }

    /// Returns every file with an extension in every pak, in pak order and then the pak's own order.
    ///
    /// - Parameter fileExtension: The extension in lower case, without its dot.
    /// - Returns: The entries.
    public func entries(withExtension fileExtension: String) -> [Entry] {
        paks.enumerated().flatMap { index, pak in
            pak.entries.filter { !$0.name.hasSuffix("/") }.map { Entry(pak: index, entry: $0) }
        }
        .filter { $0.fileExtension == fileExtension }
    }

    /// Returns the bytes of one pak's copy of a file.
    ///
    /// - Parameter entry: The entry.
    /// - Returns: The bytes.
    /// - Throws: ``MalformedDataError`` when the entry can't be read.
    public func contents(of entry: Entry) throws(MalformedDataError) -> [UInt8] {
        try paks[entry.pak].contents(of: entry.entry)
    }

    /// Returns the bytes of the winning copy of a file, or `nil` when no pak or folder has it.
    ///
    /// - Parameter path: The game path.
    /// - Returns: The bytes, or `nil`.
    public func contents(atPath path: String) -> [UInt8]? {
        (try? files.contents(of: path)) ?? nil
    }

    /// Returns `true` if the search path has a file; otherwise, `false`.
    ///
    /// - Parameter path: The game path.
    /// - Returns: `true` if the file exists.
    public func exists(_ path: String) -> Bool { files.fileExists(at: path) }
}
