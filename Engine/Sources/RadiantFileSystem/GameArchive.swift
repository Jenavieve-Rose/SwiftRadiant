// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation

/// An archive in the search path, with an index of its files by name (`pack_t`, `files.c`).
///
/// ``SearchPath`` makes one for each archive in a game folder. Whether it is a PK3 or a PAK matters only here.
///
/// ```swift
/// let archive = try GameArchive(at: url, shownAs: "/Games/FAKK2/fakk/pak0.pk3")
/// let script = try archive.index(of: path).map(archive.contents)
/// ```
struct GameArchive: Sendable {
    /// The open archive, of either kind.
    private enum Container: Sendable {
        /// A PK3.
        case zip(ZipArchive)

        /// A PAK.
        case pack(PackArchive)
    }

    /// The open archive.
    private let container: Container

    /// The archive's path, as messages show it.
    let consolePath: String

    /// The position in the archive's directory of each file, by its ``GameFilePath/archiveKey``.
    private let positions: [String: Int]

    /// Opens an archive (`FS_LoadZipFile`, `FS_LoadPackFile`).
    ///
    /// Of files whose names differ only in case, a PK3's last one is found and a PAK's first, as in the engines.
    ///
    /// - Parameters:
    ///   - url: The archive's location. A name that ends in `.pak` is read as a PAK, any other as a PK3.
    ///   - consolePath: The archive's path, as messages show it.
    /// - Throws: `MalformedDataError` when the file is not an archive that can be read.
    init(at url: URL, shownAs consolePath: String) throws(MalformedDataError) {
        self.consolePath = consolePath
        if url.pathExtension.lowercased() == "pak" {
            let pack = try PackArchive(at: url, name: consolePath)
            container = .pack(pack)
            positions = Self.positions(of: pack.entries.map(\.name)) { first, _ in first }
        } else {
            let zip = try ZipArchive(at: url, name: consolePath)
            container = .zip(zip)
            positions = Self.positions(of: zip.entries.map(\.name)) { _, last in last }
        }
    }

    /// Indexes the names of an archive's files.
    ///
    /// - Parameters:
    ///   - names: The names, in the directory's order.
    ///   - choose: Picks one of two positions whose names differ only in case.
    /// - Returns: The position of each name.
    private static func positions(of names: [String], choosing choose: (Int, Int) -> Int) -> [String: Int] {
        Dictionary(names.enumerated().map { (GameFilePath.archiveKey(for: $1), $0) }, uniquingKeysWith: choose)
    }

    /// The archive as a PK3, or `nil` when it is a PAK.
    var zip: ZipArchive? { if case .zip(let zip) = container { zip } else { nil } }

    /// A Boolean value that indicates whether the archive is a PAK.
    var isPack: Bool { zip == nil }

    /// The number of files, without the folders that a PK3 can list.
    var fileCount: Int {
        switch container {
        case .zip(let zip): zip.entries.count { !$0.name.isEmpty && !$0.name.hasSuffix("/") }
        case .pack(let pack): pack.entries.count
        }
    }

    /// What is wrong with files that were left out, though the archive itself could be read.
    var problems: [MalformedDataError] { if case .pack(let pack) = container { pack.problems } else { [] } }

    /// Returns a file's position in the archive.
    ///
    /// - Parameter path: The file's path.
    /// - Returns: The position, or `nil` when the archive doesn't hold the file.
    func index(of path: GameFilePath) -> Int? { positions[path.archiveKey] }

    /// Reads a file.
    ///
    /// - Parameter index: The file's position, from ``index(of:)``.
    /// - Returns: The contents.
    /// - Throws: `MalformedDataError` when the data is damaged.
    func contents(at index: Int) throws(MalformedDataError) -> [UInt8] {
        switch container {
        case .zip(let zip): try zip.contents(of: zip.entries[index])
        case .pack(let pack): try pack.contents(of: pack.entries[index])
        }
    }

    /// The size of each file by its ``GameFilePath/archiveKey``, without folders.
    var sizes: [(key: String, size: Int)] {
        positions.lazy.filter { !$0.key.isEmpty && !$0.key.hasSuffix("/") }.map { key, index in
            switch container {
            case .zip(let zip): (key, zip.entries[index].size)
            case .pack(let pack): (key, pack.entries[index].size)
            }
        }
    }
}
