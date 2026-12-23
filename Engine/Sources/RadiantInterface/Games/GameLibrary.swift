// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation
public import Observation
public import RadiantGames

/// The games that are set up on this Mac: where each one is, and which add-on is open.
///
/// The app makes one and hands it to its windows. It remembers folders between launches, but only ones that were
/// checked and work. ``checkAll()`` checks them again after a launch, because a folder can move meanwhile.
///
/// ```swift
/// let library = GameLibrary(defaults: .standard)
/// await library.choose(folder, for: profile.id)
/// ```
@MainActor @Observable
public final class GameLibrary {
    /// A folder that was turned down, and why.
    public struct Problem: Equatable {
        /// The folder.
        public let folder: URL

        /// What is wrong with it.
        public let reason: GameFolderProblem
    }

    /// What is known about one game.
    public struct Entry: Equatable {
        /// The game's folder, or `nil` when it isn't set up.
        public fileprivate(set) var installation: GameInstallation?

        /// The mission pack or mod to open, or `nil` for the base game alone.
        public fileprivate(set) var addOn: AddOn?

        /// The last folder that was turned down, or `nil` when the last one was right.
        public fileprivate(set) var problem: Problem?

        /// A Boolean value that indicates whether a folder is being checked.
        public fileprivate(set) var isChecking = false
    }

    /// What is kept between launches for one game.
    private struct Record: Codable {
        /// The path of the folder that holds the base game's.
        var folder: String

        /// The add-on's folder name, or `nil` for the base game alone.
        var addOn: String?
    }

    /// The settings key that holds the records.
    private static let key = "Games"

    /// The key under which the games of maps outside a game's folder are kept.
    private static let mapKey = "MapGames"

    /// Every game SwiftRadiant knows, in the order to show them.
    public let profiles = GameProfile.all

    /// The maps that were opened last.
    let recents: RecentMaps

    /// The game that the next map window starts a new map for.
    @ObservationIgnored var nextNewMap: GameID?

    /// Whether the welcome window's panel to choose a map is open.
    var isChoosingMap = false

    /// The map whose game the welcome window asks for, or `nil`.
    var unknownMap: URL?

    /// What is known about each game that isn't new.
    private var entries: [GameID: Entry] = [:]

    /// What is kept for each game.
    private var records: [String: Record]

    /// The number of the last check of each game, so that an earlier one that ends later changes nothing.
    @ObservationIgnored private var checks: [GameID: Int] = [:]

    /// Where the records are kept.
    private let defaults: UserDefaults

    /// The first check of the remembered folders.
    @ObservationIgnored private var firstCheck: Task<Void, Never>?

    /// Creates a library from what was remembered.
    ///
    /// No folder is looked at yet.
    ///
    /// - Parameter defaults: Where to remember folders.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
        recents = RecentMaps(
            defaults: defaults, folder: URL.cachesDirectory.appending(path: "SwiftRadiant/MapPictures"))
        let data = defaults.data(forKey: Self.key)
        records = data.flatMap { try? JSONDecoder().decode([String: Record].self, from: $0) } ?? [:]
    }

    /// Waits until the folders remembered from before have been checked once.
    func whenReady() async {
        let check = firstCheck ?? Task { await checkAll() }
        firstCheck = check
        await check.value
    }

    /// The games whose folders can be used.
    var readyGames: [GameProfile] { profiles.filter { self[$0.id].installation != nil } }

    /// Returns the game a map was made for: the one whose folder it is in, or the one chosen for it before.
    ///
    /// - Parameter map: The map's file.
    /// - Returns: The game, or `nil` when neither says.
    func game(of map: URL) -> GameID? {
        let path = Self.path(of: map)
        let owner = readyGames.first { profile in
            guard let folder = self[profile.id].installation?.folder else { return false }
            return path.hasPrefix(Self.path(of: folder))
        }
        return owner?.id
            ?? defaults.dictionary(forKey: Self.mapKey)?[path].flatMap { $0 as? String }.flatMap(GameID.init)
    }

    /// Checks whether a map's game is known and set up, and has the welcome window ask when it isn't.
    ///
    /// - Parameter map: The map's file.
    /// - Returns: `true` if the map can be opened now.
    func canOpen(_ map: URL) async -> Bool {
        await whenReady()
        if let game = game(of: map), self[game].installation != nil { return true }
        unknownMap = map
        return false
    }

    /// Remembers which game a map was made for.
    ///
    /// - Parameters:
    ///   - game: The game.
    ///   - map: The map's file.
    func remember(_ game: GameID, for map: URL) {
        var games = defaults.dictionary(forKey: Self.mapKey) ?? [:]
        games[Self.path(of: map)] = game.rawValue
        defaults.set(games, forKey: Self.mapKey)
    }

    /// Returns a file's path with links resolved, and with a slash at the end of a folder's.
    ///
    /// - Parameter url: The file or folder.
    /// - Returns: The path.
    private static func path(of url: URL) -> String {
        url.resolvingSymlinksInPath().path(percentEncoded: false)
    }

    /// Accesses what is known about a game.
    ///
    /// - Parameter game: The game.
    /// - Returns: The entry, which is empty for a game that isn't set up.
    public subscript(game: GameID) -> Entry { entries[game] ?? Entry() }

    /// Accesses the folder name of the add-on to open with a game, for a picker to change.
    ///
    /// - Parameter game: The game.
    /// - Returns: The name, or `nil` for the base game alone.
    subscript(addOnFolder game: GameID) -> String? {
        get { self[game].addOn?.folder }
        set { selectAddOn(newValue, for: game) }
    }

    /// Checks every remembered folder.
    public func checkAll() async {
        await withTaskGroup { group in
            for profile in profiles {
                guard let record = records[profile.id.rawValue] else { continue }
                let folder = URL(filePath: record.folder, directoryHint: .isDirectory)
                group.addTask { await self.check(folder, for: profile.id, isRemembered: true) }
            }
        }
    }

    /// Checks a folder, and uses it for a game from now on if it is right.
    ///
    /// If it is wrong, the game's ``Entry/problem`` says why, and the folder it had stays.
    ///
    /// - Parameters:
    ///   - folder: The folder that holds the game's base folder, or the base folder itself.
    ///   - game: The game.
    public func choose(_ folder: URL, for game: GameID) async {
        await check(folder, for: game, isRemembered: false)
    }

    /// Looks for games in a folder and the folders directly inside it, and sets up those that aren't yet.
    ///
    /// - Parameter folder: The folder.
    /// - Returns: The games that were found, whether or not they were set up before.
    public func search(_ folder: URL) async -> [GameID] {
        let found = await Self.installations(in: folder)
        for installation in found where self[installation.game].installation == nil {
            use(installation, for: installation.game)
        }
        return found.map(\.game)
    }

    /// Chooses the mission pack or mod to open with a game.
    ///
    /// - Parameters:
    ///   - folder: The add-on's folder name, or `nil` for the base game alone. A name the game has no add-on for
    ///     counts as `nil`.
    ///   - game: The game, which has to be set up.
    public func selectAddOn(_ folder: String?, for game: GameID) {
        guard let installation = self[game].installation else { return }
        let addOn = installation.addOns.first { $0.folder == folder }
        entries[game]?.addOn = addOn
        records[game.rawValue]?.addOn = addOn?.folder
        save()
    }

    /// Forgets a game's folder.
    ///
    /// The folder itself stays as it is.
    ///
    /// - Parameter game: The game.
    public func remove(_ game: GameID) {
        checks[game, default: 0] += 1
        entries[game] = nil
        records[game.rawValue] = nil
        save()
    }

    /// Checks a folder for a game.
    ///
    /// - Parameters:
    ///   - folder: The folder.
    ///   - game: The game.
    ///   - isRemembered: Whether it is the folder the game had, which can't be used any more if it is wrong.
    private func check(_ folder: URL, for game: GameID, isRemembered: Bool) async {
        checks[game, default: 0] += 1
        let number = checks[game]
        entries[game, default: Entry()].isChecking = true
        let result = await Self.installation(of: game, at: folder)
        guard checks[game] == number else { return }
        switch result {
        case .success(let installation): use(installation, for: game)
        case .failure(let reason):
            entries[game, default: Entry()].isChecking = false
            entries[game, default: Entry()].problem = Problem(folder: folder, reason: reason)
            if isRemembered { entries[game, default: Entry()].installation = nil }
        }
    }

    /// Uses a checked folder for a game and remembers it.
    ///
    /// - Parameters:
    ///   - installation: The folder.
    ///   - game: The game.
    private func use(_ installation: GameInstallation, for game: GameID) {
        checks[game, default: 0] += 1
        let addOn = installation.addOns.first { $0.folder == records[game.rawValue]?.addOn }
        entries[game] = Entry(installation: installation, addOn: addOn)
        records[game.rawValue] = Record(
            folder: installation.folder.path(percentEncoded: false), addOn: addOn?.folder)
        save()
    }

    /// Writes the records to the settings.
    private func save() {
        // Encoding text by text can't fail.
        guard let data = try? JSONEncoder().encode(records) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// Checks a folder away from the main actor.
    ///
    /// - Parameters:
    ///   - game: The game.
    ///   - folder: The folder.
    /// - Returns: The installation, or why there is none.
    @concurrent
    private nonisolated static func installation(
        of game: GameID, at folder: URL
    ) async -> Result<GameInstallation, GameFolderProblem> {
        Result { () throws(GameFolderProblem) in
            try GameInstallation(of: GameProfile.profile(for: game), at: folder)
        }
    }

    /// Looks for games away from the main actor.
    ///
    /// - Parameter folder: The folder to look in.
    /// - Returns: The first copy of each game.
    @concurrent
    private nonisolated static func installations(in folder: URL) async -> [GameInstallation] {
        GameInstallation.search(folder)
    }
}
