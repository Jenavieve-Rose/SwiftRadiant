// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation

/// A PK3 in the search path, with an index of its files by name (`pack_t`, `files.c`).
///
/// ``SearchPath`` makes one for each archive in a game folder.
///
/// ```swift
/// let archive = try GameArchive(at: url, shownAs: "/Games/FAKK2/fakk/pak0.pk3")
/// let script = archive.entry(for: path)
/// ```
struct GameArchive: Sendable {
    /// The archive's file.
    let zip: ZipArchive

    /// The archive's path, as messages show it.
    let consolePath: String

    /// The position in the archive's directory of each file, by its ``GameFilePath/archiveKey``.
    private let positions: [String: Int]

    /// Opens an archive (`FS_LoadZipFile`).
    ///
    /// Of files whose names differ only in case, the last one is found.
    ///
    /// - Parameters:
    ///   - url: The archive's location.
    ///   - consolePath: The archive's path, as messages show it.
    /// - Throws: `MalformedDataError` when the file is not an archive that can be read.
    init(at url: URL, shownAs consolePath: String) throws(MalformedDataError) {
        zip = try ZipArchive(at: url, name: consolePath)
        self.consolePath = consolePath
        let keys = zip.entries.enumerated().map { (GameFilePath.archiveKey(for: $1.name), $0) }
        positions = Dictionary(keys) { _, last in last }
    }

    /// Returns a file's entry.
    ///
    /// - Parameter path: The file's path.
    /// - Returns: The entry, or `nil` when the archive doesn't hold the file.
    func entry(for path: GameFilePath) -> ZipEntry? {
        positions[path.archiveKey].map { zip.entries[$0] }
    }
}
