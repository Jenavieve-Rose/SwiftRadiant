// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the archives `FS_AddGameDirectory` and `FS_AddLanguagePak` open, in the reference's `files.cpp`
import Foundation
import RadiantFoundation

/// The archives a search path will hold, opened at once before it is built.
///
/// Opening an archive reads its directory, which needs nothing from any other archive.
/// So the archives of every game folder, and the language archive each will want, are opened in parallel first;
/// ``SearchPath`` then puts them in order one after another exactly as if it had opened each in turn, so the
/// search path and the archives left out are the same either way. An archive it asks for that
/// wasn't opened here (a fallback language tried after another failed) is opened when asked for.
///
/// ```swift
/// let archives = OpenedArchives(for: folders)
/// let searchPath = SearchPath(folders, archives: archives)
/// ```
struct OpenedArchives: Sendable {
    /// An archive to open: where it is and what the game knows it by.
    struct Request: Hashable, Sendable {
        /// The archive's location.
        let url: URL

        /// The archive's path, as messages show it.
        let consolePath: String

        /// Creates the request for an archive in a game folder.
        ///
        /// - Parameters:
        ///   - name: The archive's name in the folder, or a path below it.
        ///   - folder: The game folder.
        init(archiveNamed name: String, in folder: GameFolder) {
            url = folder.url.appending(path: name.diskText)
            consolePath = "\(folder.consolePath)/\(name)"
        }
    }

    /// Each archive opened ahead, or why it couldn't be.
    private let results: [Request: Result<GameArchive, MalformedDataError>]

    /// Opens every archive a search path for some folders will hold.
    ///
    /// - Parameters:
    ///   - folders: Where the files are and which game is running.
    ///   - isParallel: Whether to open the archives at once (the default) or one after another.
    init(for folders: GameFolders, isParallel: Bool = true) {
        let requests = Self.requests(for: folders)
        let opened = ParallelStage.mapNow(requests, isParallel: isParallel) { request in
            Result { () throws(MalformedDataError) in try Self.open(request) }
        }
        results = Dictionary(zip(requests, opened)) { first, _ in first }
    }

    /// Returns an archive, opened ahead or else now.
    ///
    /// - Parameter request: The archive.
    /// - Returns: The archive.
    /// - Throws: `MalformedDataError` when the file is not an archive that can be read.
    func archive(for request: Request) throws(MalformedDataError) -> GameArchive {
        if let result = results[request] { return try result.get() }
        return try Self.open(request)
    }

    /// Opens one archive.
    ///
    /// - Parameter request: The archive.
    /// - Returns: The archive.
    /// - Throws: `MalformedDataError` when the file is not an archive that can be read.
    private static func open(_ request: Request) throws(MalformedDataError) -> GameArchive {
        try GameArchive(at: request.url, shownAs: request.consolePath)
    }

    /// Returns the archives the search path will want, in the order it adds them, each once.
    ///
    /// They are every game folder's archives and, in a folder with `pak0.pk3`, the chosen language's `pak1.pk3`
    /// and, when the folder has no `pak1.pk3` of its own, the first language that has one.
    ///
    /// - Parameter folders: Where the files are and which game is running.
    /// - Returns: The requests.
    private static func requests(for folders: GameFolders) -> [Request] {
        var requests: [Request] = []
        for game in folders.games {
            for root in folders.roots {
                let folder = GameFolder(root: root, name: game)
                let names = SearchPath.items(in: folder).compactMap { item in
                    if case .archive(let name) = item { name } else { nil }
                }
                let languages = languageArchives(in: folder, besides: names, chosen: folders.language)
                requests += (names + languages).map { Request(archiveNamed: $0, in: folder) }
            }
        }
        var seen = Set<Request>()
        return requests.filter { seen.insert($0).inserted }
    }

    /// Returns the language archives a game folder is likely to take.
    ///
    /// - Parameters:
    ///   - folder: The game folder.
    ///   - names: The names of the archives directly in it.
    ///   - chosen: The language folder `fs_language` names, or empty.
    /// - Returns: The paths of the archives below the folder.
    private static func languageArchives(in folder: GameFolder, besides names: [String], chosen: String) -> [String] {
        guard names.contains(where: { $0.matchesIgnoringCase("pak0.pk3") }) else { return [] }
        let exists = { (language: String) in folder.url.appending(path: "\(language)/pak1.pk3".diskText).isFile }
        var languages: [String] = []
        if !chosen.isEmpty, LanguageArchives.isValid(chosen), exists(chosen) { languages.append(chosen) }
        if !names.contains(where: { $0.matchesIgnoringCase("pak1.pk3") }),
            let fallback = LanguageArchives.languages.first(where: exists)
        {
            languages.append(fallback)
        }
        return languages.map { "\($0)/pak1.pk3" }
    }
}
