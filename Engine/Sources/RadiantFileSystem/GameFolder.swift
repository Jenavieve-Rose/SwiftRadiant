// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation

/// A folder of loose files in the search path, such as `fakk` (`directory_t`, `files.c`).
///
/// It is one game's folder in one of the places ``GameFolders`` names. ``SearchPath`` looks for archives in it,
/// and for loose files after them. Names on disk become game text with one scalar for each UTF-8 byte.
///
/// ```swift
/// let folder = GameFolder(root: installation, name: "fakk")
/// let archives = folder.files(withExtension: ".pk3")
/// ```
struct GameFolder: Equatable, Sendable {
    /// The most names a listing has (`MAX_FOUND_FILES - 1`, `unix_shared.c`).
    static let listingLimit = 0xFFF

    /// The folder that holds the game's folder.
    let root: URL

    /// The game folder's name.
    let name: String

    /// The folder's location.
    var url: URL { root.appending(path: name.diskText, directoryHint: .isDirectory) }

    /// The folder's path, as the console shows it.
    var consolePath: String { "\(root.consolePath)/\(name)" }

    /// Returns the location a path has in the folder, whether or not there is a file.
    ///
    /// - Parameter path: The file's path.
    /// - Returns: The location.
    func url(of path: GameFilePath) -> URL { url.appending(path: path.relativePath) }

    /// Returns the names of the files directly in a folder below this one (`Sys_ListFiles`, `unix_shared.c`).
    ///
    /// Names are in byte order, so a listing doesn't depend on the disk.
    ///
    /// - Parameters:
    ///   - fileExtension: The text names must end in, in any case. Empty matches every name, and `/` asks for
    ///     folders instead of files.
    ///   - path: The path of the folder to list. Empty means this one.
    /// - Returns: The names, at most ``listingLimit`` of them.
    func files(withExtension fileExtension: String, in path: String = "") -> [String] {
        let folder = path.isEmpty ? url : url.appending(path: GamePath.withSlashes(path).diskText)
        let wantsFolders = fileExtension == "/"
        let ending = wantsFolders ? "" : fileExtension.lowercasedASCII
        let matches = Self.names(in: folder).lazy.filter { name in
            let item = folder.appending(path: name.diskText)
            return name.lowercasedASCII.hasSuffix(ending) && (wantsFolders ? item.isFolder : item.isFile)
        }
        return Array(matches.prefix(Self.listingLimit))
    }

    /// Returns the names of everything in a folder.
    ///
    /// - Parameter folder: The folder's location.
    /// - Returns: The names in byte order; empty when there is no such folder.
    static func names(in folder: URL) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.map { String(diskText: $0) }.sorted { $0.gameBytes.lexicographicallyPrecedes($1.gameBytes) }
    }
}
