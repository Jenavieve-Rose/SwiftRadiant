// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation
public import RadiantFileSystem
public import RadiantFoundation

/// A copy of a game on this Mac that was checked and can be opened.
///
/// ```swift
/// let installation = try GameInstallation(of: profile, at: chosenFolder)
/// let files = try installation.files(addOn: installation.addOns.first)
/// ```
public struct GameInstallation: Equatable, Sendable {
    /// The folders a mod can have loose files in.
    ///
    /// One of them is enough to tell a mod from any other folder.
    private static let modFolders: Set = ["maps", "models", "progs", "scripts", "textures"]

    /// The game.
    public let game: GameID

    /// The folder that holds the base game's folder.
    public let folder: URL

    /// The mission packs that are there, in the profile's order, then the mods by name.
    public let addOns: [AddOn]

    /// The number of archives the base game opens.
    public let archiveCount: Int

    /// The base folder's name as the disk spells it.
    private let baseFolder: String

    /// Checks that a folder holds a game, and looks for its mission packs and mods.
    ///
    /// This opens the game's archives, so call it away from the main actor.
    ///
    /// - Parameters:
    ///   - profile: The game's profile.
    ///   - folder: The folder that holds the game's base folder, or the base folder itself.
    /// - Throws: ``GameFolderProblem`` when it isn't the full game.
    public init(of profile: GameProfile, at folder: URL) throws(GameFolderProblem) {
        let values = try? folder.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey])
        guard let isDirectory = values?.isDirectory else { throw .missing }
        guard isDirectory else { throw .notAFolder }
        guard let place = Self.place(of: profile, at: folder) else {
            let other = GameProfile.all.first { $0.id != profile.id && Self.place(of: $0, at: folder) != nil }
            throw other.map { .anotherGame($0.id) } ?? .noBaseFolder(profile.files.baseFolder)
        }
        game = profile.id
        self.folder = place.folder
        baseFolder = place.baseFolder
        let folders = GameFolders(roots: [place.folder], games: [place.baseFolder], archives: profile.files.archives)
        guard let files = try? GameFiles(folders: folders) else { throw .noBaseFolder(profile.files.baseFolder) }
        archiveCount = files.mounts.count { $0.fileCount != nil }
        guard archiveCount > 0 else { throw .noArchives(place.baseFolder) }
        if let missing = profile.files.signatureFiles.first(where: { !files.fileExists(at: $0) }) {
            throw .missingFile(missing)
        }
        addOns = Self.addOns(of: profile, beside: place)
    }

    /// Returns the folder that holds the loose files of the game, or of a mission pack or mod.
    ///
    /// - Parameter addOn: The mission pack or mod, or `nil` for the game itself.
    /// - Returns: The folder.
    public func folder(of addOn: AddOn?) -> URL {
        folder.appending(path: addOn?.folder ?? baseFolder, directoryHint: .isDirectory)
    }

    /// Mounts the game's files.
    ///
    /// - Parameter addOn: The mission pack or mod to search first, or `nil` for the base game alone.
    /// - Returns: The files.
    /// - Throws: ``MalformedDataError`` when a folder's name can't be used.
    public func files(addOn: AddOn?) throws(MalformedDataError) -> GameFiles {
        let games = [baseFolder] + (addOn.map { [$0.folder] } ?? [])
        let archives = GameProfile.profile(for: game).files.archives
        return try GameFiles(folders: GameFolders(roots: [folder], games: games, archives: archives))
    }

    /// Looks for every game in a folder and in the folders directly inside it.
    ///
    /// This opens archives, so call it away from the main actor.
    ///
    /// - Parameter folder: The folder.
    /// - Returns: The first copy of each game, in the order of ``GameID``.
    public static func search(_ folder: URL) -> [GameInstallation] {
        let places = [folder] + folders(in: folder).map { folder.appending(path: $0, directoryHint: .isDirectory) }
        return GameProfile.all.compactMap { profile in
            places.lazy.compactMap { try? GameInstallation(of: profile, at: $0) }.first
        }
    }

    /// Finds a game's base folder.
    ///
    /// - Parameters:
    ///   - profile: The game's profile.
    ///   - folder: The folder that may hold it, or be it.
    /// - Returns: The folder above it and its name on disk, or `nil`.
    private static func place(of profile: GameProfile, at folder: URL) -> (folder: URL, baseFolder: String)? {
        let folder = URL(filePath: folder.path(percentEncoded: false), directoryHint: .isDirectory)
            .standardizedFileURL
        if folder.lastPathComponent.matchesIgnoringCase(profile.files.baseFolder) {
            return (folder.deletingLastPathComponent(), folder.lastPathComponent)
        }
        let name = folders(in: folder).first { $0.matchesIgnoringCase(profile.files.baseFolder) }
        return name.map { (folder, $0) }
    }

    /// Finds the mission packs and mods beside a base folder.
    ///
    /// - Parameters:
    ///   - profile: The game's profile.
    ///   - place: Where the base folder is.
    /// - Returns: The mission packs in the profile's order, then the mods by name.
    private static func addOns(of profile: GameProfile, beside place: (folder: URL, baseFolder: String)) -> [AddOn] {
        let names = folders(in: place.folder).filter { $0 != place.baseFolder }
        let packs = profile.addOns.filter { pack in names.contains { $0.matchesIgnoringCase(pack.folder) } }
        let bases = GameProfile.all.map(\.files.baseFolder)
        let mods = names.filter { name in
            !packs.contains { $0.folder.matchesIgnoringCase(name) }
                && !bases.contains { $0.matchesIgnoringCase(name) }
                && holdsGameData(place.folder.appending(path: name, directoryHint: .isDirectory))
        }
        return packs + mods.map { AddOn(folder: $0, name: $0) }
    }

    /// Returns `true` if a folder has an archive or one of the usual folders of game files; otherwise, `false`.
    ///
    /// - Parameter folder: The folder.
    /// - Returns: `true` if a game can use it.
    private static func holdsGameData(_ folder: URL) -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.contains { name in
            let name = name.lowercasedASCII
            return modFolders.contains(name) || name.hasSuffix(".pak") || name.hasSuffix(".pk3")
        }
    }

    /// Returns the names of the folders in a folder.
    ///
    /// - Parameter folder: The folder.
    /// - Returns: The names in alphabetical order, without hidden folders and packages such as apps.
    private static func folders(in folder: URL) -> [String] {
        let contents = try? FileManager.default.contentsOfDirectory(
            at: folder.resolvingSymlinksInPath(), includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
            options: .skipsHiddenFiles)
        return (contents ?? []).filter { url in
            // A link to a folder counts as the folder.
            let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            return values?.isDirectory == true && values?.isPackage != true
        }.map(\.lastPathComponent).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}
