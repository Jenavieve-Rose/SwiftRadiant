// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation

/// The places the game looks for a file, in order (`fs_searchpaths`, `files.cpp`).
///
/// A later root comes before an earlier one, a mod before the base game, and in each game folder loose files before
/// archives. Among archives the last in ``PakOrder`` comes first, so `pak10.pk3` overrides
/// `pak2.pk3`, which overrides `pak0.pk3`. ``GameFiles`` builds one from archives that ``OpenedArchives`` opened
/// at once.
///
/// That is F.A.K.K.²'s ``ArchiveRule``. The other games' rules pick and order archives differently and search them
/// before loose files.
///
/// ```swift
/// let searchPath = SearchPath(folders, archives: OpenedArchives(for: folders))
/// for case .archive(let archive) in searchPath.places { print(archive.consolePath) }
/// ```
struct SearchPath: Sendable {
    /// One place to look.
    enum Place: Sendable {
        /// The files in an archive.
        case archive(GameArchive)

        /// The loose files of a game folder.
        case folder(GameFolder)
    }

    /// The most archives read from one folder (`MAX_PAKFILES`, `files.c`).
    private static let archiveLimit = 1024

    /// The places, the first one to look in first.
    private(set) var places: [Place] = []

    /// What was wrong with each archive or file in an archive that had to be left out.
    private(set) var problems: [MalformedDataError] = []

    /// What there is to say about the language archives, one sentence each.
    var notices: [String] = []

    /// Puts the places in order (`FS_Startup`).
    ///
    /// - Parameters:
    ///   - folders: Which game folders to read, and where.
    ///   - archives: The archives of `folders`.
    init(_ folders: GameFolders, archives: OpenedArchives) {
        for game in folders.games {
            for root in folders.roots {
                let folder = GameFolder(root: root, name: game)
                if isKnown(folder) { continue }
                if folders.archives == .zipsByNumber {
                    add(folder, language: folders.language, archives: archives)
                } else {
                    places.insert(.folder(folder), at: 0)
                    for name in Self.archiveNames(in: folder, rule: folders.archives) {
                        add(archiveNamed: name, in: folder, archives: archives)
                    }
                }
            }
        }
    }

    /// The archives in the order they are searched.
    ///
    /// - Complexity: O(*n*), where *n* is the number of places.
    var archives: [GameArchive] {
        places.compactMap { if case .archive(let archive) = $0 { archive } else { nil } }
    }

    /// Puts a game folder, its archives and its `.pk3dir` folders in front of the other places
    /// (`FS_AddGameDirectory`, `files.cpp`).
    ///
    /// Archives and `.pk3dir` folders go in ``PakOrder`` order, each above the last, and the game folder's
    /// loose files above them all. The language archive goes just above `pak1.pk3`, or where it would be.
    ///
    /// - Parameters:
    ///   - folder: The folder.
    ///   - language: The language folder whose `pak1.pk3` is used, or empty.
    ///   - archives: The archives opened ahead.
    private mutating func add(_ folder: GameFolder, language: String, archives: OpenedArchives) {
        var languages = LanguageArchives(folder: folder, chosen: language)
        for item in Self.items(in: folder) {
            switch item {
            case .archive(let name):
                if languages.goesBefore(name) { addLanguageArchive(&languages, fallingBack: true, archives: archives) }
                guard add(archiveNamed: name, in: folder, archives: archives) else { continue }
                if languages.loaded(name) { addLanguageArchive(&languages, fallingBack: false, archives: archives) }
            case .folder(let name):
                places.insert(.folder(GameFolder(root: folder.url, name: name)), at: 0)
            }
        }
        if languages.isStillDue { addLanguageArchive(&languages, fallingBack: true, archives: archives) }
        places.insert(.folder(folder), at: 0)
    }

    /// Returns `true` if a game folder is among the places already; otherwise, `false`.
    ///
    /// - Parameter folder: The folder.
    /// - Returns: `true` if it is, so it stays where it is.
    private func isKnown(_ folder: GameFolder) -> Bool {
        places.contains { place in
            guard case .folder(let known) = place else { return false }
            return known.consolePath.matchesIgnoringCase(folder.consolePath)
        }
    }

    /// Returns the archives a rule opens in a game folder, in the order they go in.
    ///
    /// - Parameters:
    ///   - folder: The game folder.
    ///   - rule: The game's rule.
    /// - Returns: The archives' names, each one above the last.
    static func archiveNames(in folder: GameFolder, rule: ArchiveRule) -> [String] {
        switch rule {
        case .zipsByNumber:
            return items(in: folder).compactMap { if case .archive(let name) = $0 { name } else { nil } }
        case .zipsByName:
            let names = folder.files(withExtension: ".pk3").prefix(archiveLimit)
            return names.sorted { GamePath.compare($0, $1) == .orderedAscending }
        case .packsInSequence, .tenPacks:
            let packs = folder.files(withExtension: ".pak")
            let numbered = { (number: Int) in packs.first { $0.matchesIgnoringCase("pak\(number).pak") } }
            if rule == .tenPacks { return (0..<10).compactMap(numbered) }
            return Array(packs.indices.map(numbered).prefix { $0 != nil }.compactMap(\.self))
        }
    }

    /// A game folder's archives and `.pk3dir` folders, in the order they go in.
    ///
    /// - Parameter folder: The game folder.
    /// - Returns: At most ``archiveLimit`` archives, and the folders, in ``PakOrder`` order.
    static func items(in folder: GameFolder) -> [PakOrder.Item] {
        let archives = folder.files(withExtension: ".pk3").prefix(archiveLimit).map(PakOrder.Item.archive)
        let folders = folder.files(withExtension: "/").filter { $0.lowercasedASCII.hasSuffix(".pk3dir") }
        return PakOrder.merged(archives: Array(archives), folders: folders.map(PakOrder.Item.folder))
    }

    /// Puts an archive in front of the other places.
    ///
    /// - Parameters:
    ///   - name: The archive's name in the folder, or a path below it.
    ///   - folder: The game folder.
    ///   - archives: The archives opened ahead; one that wasn't is opened now.
    /// - Returns: `true` if the archive was read; `false` if it was left out, with the reason in ``problems``.
    @discardableResult
    mutating func add(archiveNamed name: String, in folder: GameFolder, archives: OpenedArchives) -> Bool {
        do {
            let archive = try archives.archive(for: OpenedArchives.Request(archiveNamed: name, in: folder))
            places.insert(.archive(archive), at: 0)
            problems += archive.problems
            return true
        } catch {
            problems.append(error)
            return false
        }
    }
}
