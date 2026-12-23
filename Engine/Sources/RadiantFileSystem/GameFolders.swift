// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the folders `FS_Startup` adds, in id's files.c and the reference's `files.cpp`
public import Foundation
import RadiantFoundation

/// Which game folders to read, in which places: what ``GameFiles`` starts from.
///
/// A game's own folder comes first in ``games`` and a mod's after it; an installation comes first in ``roots``
/// and any other place that holds the same game folders after it. Later ones are searched before earlier ones,
/// as the engines do, so a mod's file wins over the base game's.
///
/// ```swift
/// let folders = GameFolders(gameFolder: URL(filePath: "/Games/FAKK2/fakk"))
/// let files = try GameFiles(folders: folders)
/// ```
public struct GameFolders: Equatable, Sendable {
    /// The folders that hold the game folders (`fs_basepath`, `fs_homepath`), the last one searched first.
    public var roots: [URL]

    /// The names of the game folders in each root, such as `fakk` and a mod's, the last one searched first.
    public var games: [String]

    /// The language folder whose `pak1.pk3` is used, such as `deu`, or empty for the one installed
    /// (`fs_language`).
    ///
    /// A F.A.K.K.² Windows disc keeps a `pak1.pk3` for each language in `fakk/enu`, `fakk/deu` and so on, and the
    /// retail installer copies one of them to `fakk/pak1.pk3`. The named one is searched just above `pak1.pk3`.
    public var language: String

    /// Which archives the game opens, and what it searches first.
    public var archives: ArchiveRule

    /// Creates the settings.
    ///
    /// - Parameters:
    ///   - roots: The folders that hold the game folders, the last one searched first.
    ///   - games: The names of the game folders, the last one searched first.
    ///   - language: The language folder whose `pak1.pk3` is used. Empty means the one installed.
    ///   - archives: Which archives the game opens, and what it searches first. F.A.K.K.²'s rule is the default.
    public init(roots: [URL], games: [String], language: String = "", archives: ArchiveRule = .zipsByNumber) {
        self.roots = roots
        self.games = games
        self.language = language
        self.archives = archives
    }

    /// Creates the settings for one game folder on its own.
    ///
    /// - Parameters:
    ///   - gameFolder: The game folder, such as an installation's `fakk`.
    ///   - language: The language folder whose `pak1.pk3` is used. Empty means the one installed.
    ///   - archives: Which archives the game opens, and what it searches first. F.A.K.K.²'s rule is the default.
    public init(gameFolder: URL, language: String = "", archives: ArchiveRule = .zipsByNumber) {
        self.init(
            roots: [gameFolder.deletingLastPathComponent()], games: [String(diskText: gameFolder.lastPathComponent)],
            language: language, archives: archives)
    }

    /// Checks that each game is the name of a folder, so the settings can't lead outside the roots.
    ///
    /// - Throws: ``MalformedDataError`` when a game is a path, is empty or starts with a dot.
    func validate() throws(MalformedDataError) {
        for name in games where !Self.isFolderName(name) {
            throw MalformedDataError(file: name, section: "game folders", offset: 0, reason: "not a folder's name")
        }
    }

    /// Returns `true` if text names a folder directly inside another; otherwise, `false`.
    ///
    /// - Parameter name: The text to test.
    /// - Returns: `true` if it is not empty, has no separator or zero byte and doesn't start with a dot.
    static func isFolderName(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && !name.gameBytes.contains { [0, 0x2F, 0x3A, 0x5C].contains($0) }
    }
}
