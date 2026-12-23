// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation

/// One file of a game, from the place it would be read from.
///
/// ```swift
/// for record in files.records(under: "maps/", endingIn: [".bsp"]) { print(record.path, record.size) }
/// ```
public struct GameFileRecord: Hashable, Sendable {
    /// The file's path in the game, in lower case with forward slashes.
    public let path: String

    /// The file's size in bytes.
    public let size: Int

    /// The path of the archive or folder that holds it.
    public let place: String
}

/// One archive or folder that a game's files are read from.
///
/// ```swift
/// for mount in files.mounts { print(mount.path, mount.fileCount ?? "folder") }
/// ```
public struct GameMount: Hashable, Sendable {
    /// The archive's or folder's path.
    public let path: String

    /// The number of files in an archive, or `nil` for a folder, whose files are not counted.
    public let fileCount: Int?
}

extension GameFiles {
    /// The places files are read from, the first one searched first.
    public var mounts: [GameMount] {
        searchPath.places.map { place in
            switch place {
            case .archive(let archive): GameMount(path: archive.consolePath, fileCount: archive.fileCount)
            case .folder(let folder): GameMount(path: folder.consolePath, fileCount: nil)
            }
        }
    }

    /// Returns the files whose paths begin and end in a given way, each one once.
    ///
    /// A file that is in several places is listed from the one ``contents(of:)`` reads.
    ///
    /// ```swift
    /// let textures = files.records(under: "textures/", endingIn: [".wal"])
    /// ```
    ///
    /// - Parameters:
    ///   - prefix: The start of the paths, in any case, or an empty string for every file.
    ///   - endings: The endings to list, in lower case, or none for every file.
    /// - Returns: The files, in the order of their paths' bytes.
    /// - Complexity: O(*n* log *n*), where *n* is the number of files in every place.
    public func records(under prefix: String = "", endingIn endings: [String] = []) -> [GameFileRecord] {
        let prefix = GameFilePath.archiveKey(for: prefix)
        var found: [String: GameFileRecord] = [:]
        for place in searchPath.places {
            let (path, sizes) =
                switch place {
                case .archive(let archive): (archive.consolePath, archive.sizes)
                case .folder(let folder): (folder.consolePath, folder.sizes(under: prefix))
                }
            for (key, size) in sizes where found[key] == nil && key.hasPrefix(prefix) {
                guard endings.isEmpty || endings.contains(where: key.hasSuffix) else { continue }
                found[key] = GameFileRecord(path: key, size: size, place: path)
            }
        }
        return found.values.sorted { $0.path.utf8.lexicographicallyPrecedes($1.path.utf8) }
    }
}

extension GameFolder {
    /// Returns the size of each file in the folder and the folders in it, but not of archives beside them.
    ///
    /// - Parameter prefix: The start of the paths wanted, in the form of ``GameFilePath/archiveKey``. Only the
    ///   folder it names is walked.
    /// - Returns: The files' paths in the form of ``GameFilePath/archiveKey``, with their sizes in bytes.
    fileprivate func sizes(under prefix: String) -> [(key: String, size: Int)] {
        let parent = prefix.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")
        let start = parent.isEmpty ? url : url.appending(path: parent.diskText)
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        guard let walk = FileManager.default.enumerator(at: start, includingPropertiesForKeys: Array(keys)) else {
            return []
        }
        let depth = start.standardizedFileURL.resolvingSymlinksInPath().pathComponents.count
        var sizes: [(key: String, size: Int)] = []
        for case let file as URL in walk {
            guard let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            let names = file.standardizedFileURL.resolvingSymlinksInPath().pathComponents.dropFirst(depth)
            let path = ((parent.isEmpty ? [] : [parent]) + names.map { String(diskText: $0) }).joined(separator: "/")
            let key = GameFilePath.archiveKey(for: path)
            if names.count == 1, parent.isEmpty, key.hasSuffix(".pak") || key.hasSuffix(".pk3") { continue }
            sizes.append((key, values.fileSize ?? 0))
        }
        return sizes
    }
}
