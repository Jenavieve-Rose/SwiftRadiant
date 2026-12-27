// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the search loops of `FS_FOpenFileRead` and `FS_FileExists`, in id's files.c and the reference's
// `files.cpp`
public import Foundation
public import RadiantFoundation

/// A game's files as its engine finds them: loose files and archives, the same one winning.
///
/// Mounting reads each archive's directory; contents are read when asked for. The value never changes and never
/// writes, so any number of tasks may read from copies of it at once. An archive replaced on disk after it was
/// mounted keeps giving the files it had.
///
/// ```swift
/// let files = try GameFiles(folders: GameFolders(gameFolder: fakkFolder))
/// if let bytes = try files.contents(of: "scripts/common.shader") { parse(bytes) }
/// ```
public struct GameFiles: Sendable {
    /// Where a file was found.
    enum Location: Sendable {
        /// In an archive, at a position in its directory.
        case archive(GameArchive, index: Int)

        /// In a folder.
        case loose(URL)
    }

    /// The places to look, in order.
    let searchPath: SearchPath

    /// Mounts the game folders.
    ///
    /// A damaged archive is left out, and ``problems`` says why. A folder that doesn't exist holds nothing.
    ///
    /// - Parameter folders: Which game folders to read, and where.
    /// - Throws: ``MalformedDataError`` when a game is not the name of a folder.
    public init(folders: GameFolders) throws(MalformedDataError) {
        try self.init(folders: folders, isParallel: true)
    }

    /// Mounts the game folders, opening their archives at once or one after another.
    ///
    /// - Parameters:
    ///   - folders: Which game folders to read, and where.
    ///   - isParallel: Whether to open the archives at once. The result is the same either way.
    /// - Throws: ``MalformedDataError`` when a game is not the name of a folder.
    init(folders: GameFolders, isParallel: Bool) throws(MalformedDataError) {
        try folders.validate()
        searchPath = SearchPath(folders, archives: OpenedArchives(for: folders, isParallel: isParallel))
    }

    /// What was wrong with each archive or file in an archive that had to be left out.
    public var problems: [MalformedDataError] { searchPath.problems }

    /// What there is to say about the language archives, one sentence each.
    public var notices: [String] { searchPath.notices }

    /// The mounted PK3 archives, the first one searched first.
    public var archives: [ZipArchive] { searchPath.archives.compactMap(\.zip) }

    /// Reads a whole file.
    ///
    /// - Parameter path: The file's path in the game, with `/` or `\` between folders, in any case for a file in
    ///   an archive.
    /// - Returns: The contents, or `nil` when there is no such file or the path leads outside the game.
    /// - Throws: ``MalformedDataError`` when the file is in an archive and damaged.
    public func contents(of path: String) throws(MalformedDataError) -> [UInt8]? {
        guard let location = locate(path) else { return nil }
        switch location {
        case .archive(let archive, let index): return try archive.contents(at: index)
        case .loose(let url): return (try? Data(contentsOf: url)).map { [UInt8]($0) }
        }
    }

    /// Returns `true` if there is a file at a path; otherwise, `false`.
    ///
    /// - Parameter path: The file's path in the game.
    /// - Returns: `true` if ``contents(of:)`` would find it.
    public func fileExists(at path: String) -> Bool { locate(path) != nil }

    /// Returns whether an archive holds a file, even if a loose file hides it.
    ///
    /// - Parameter path: The file's path in the game, in any case.
    /// - Returns: `true` if one does.
    public func archivesHold(_ path: String) -> Bool {
        guard let path = GameFilePath(path) else { return false }
        return searchPath.archives.contains { $0.index(of: path) != nil }
    }

    /// Finds a file by its path as text.
    ///
    /// A path that could lead out of a folder is looked for only among the names in PAKs.
    ///
    /// - Parameter path: The file's path in the game.
    /// - Returns: Where the first place that has the file keeps it, or `nil`.
    private func locate(_ path: String) -> Location? {
        if let path = GameFilePath(path) { return locate(path) }
        guard let path = GameFilePath(inPack: path) else { return nil }
        for archive in searchPath.archives where archive.isPack {
            if let index = archive.index(of: path) { return .archive(archive, index: index) }
        }
        return nil
    }

    /// Finds a file (the search in `FS_FOpenFileRead`).
    ///
    /// - Parameter path: The file's path.
    /// - Returns: Where the first place that has the file keeps it, or `nil`.
    func locate(_ path: GameFilePath) -> Location? {
        // A player's CD key is nobody's business, and no tool has a use for it.
        if path.archiveKey.contains("q3key") { return nil }
        for place in searchPath.places {
            switch place {
            case .archive(let archive):
                if let index = archive.index(of: path) { return .archive(archive, index: index) }
            case .folder(let folder):
                let url = folder.url(of: path)
                if url.isFile { return .loose(url) }
            }
        }
        return nil
    }
}
