// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantEntities
import RadiantFileSystem
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantGames

/// A game's catalogue joins the descriptions that come with SwiftRadiant and those in the game's own files.
@Suite("Game entities")
struct GameEntitiesTests {
    /// The folder the test's games are made in, which lasts as long as the test.
    private let workspace: TemporaryWorkspace

    /// Makes the folder.
    ///
    /// - Throws: A file error.
    init() throws { workspace = try TemporaryWorkspace() }

    /// Opens the entities of a game made for a test.
    ///
    /// - Parameters:
    ///   - game: The game.
    ///   - addOn: The folder of one of its mission packs, or `nil`.
    ///   - contents: The game's files, as text by path.
    /// - Returns: The catalogue.
    /// - Throws: A file error.
    private func catalog(
        _ game: GameID, addOn: String? = nil, _ contents: [String: String] = [:]
    ) throws -> EntityCatalog {
        let profile = GameProfile.profile(for: game)
        for (path, text) in contents {
            try workspace.write(Data(text.utf8), to: "\(profile.files.baseFolder)/\(path)")
        }
        let folders = GameFolders(
            roots: [workspace.root], games: [profile.files.baseFolder], archives: profile.files.archives)
        let files = try GameFiles(folders: folders)
        return try EntityCatalog(profile: profile, addOn: profile.addOns.first { $0.folder == addOn }, files: files)
    }

    @Test("A mission pack's descriptions come before the base game's, and both are there")
    func pack() throws {
        let base = try catalog(.quake2)
        let rogue = try catalog(.quake2, addOn: "rogue")
        #expect(base["trigger_push"]?.flags.count == 1 && rogue["trigger_push"]?.flags.count == 3)
        #expect(base["monster_widow"] == nil && rogue["monster_widow"] != nil && rogue["misc_banner"] != nil)
    }

    @Test("F.A.K.K.²'s TIKI files add classes, with the file each is from; ours win")
    func tiki() throws {
        let catalog = try catalog(
            .fakk2,
            [
                "models/b.tik": "TIKI\n/*QUAKED Props_Barrel(1 0 0) (-8 -8 0) (8 8 16)\nA barrel\n*/\n",
                "models/a.tik": "/*QUAKED light (1 0 0) ?\nnot this\n*/",
                "models/c.txt": "/*QUAKED nothing (1 0 0) ?\n*/",
                "models/d.tik": "/*QUAKED broken\n*/",
            ])
        #expect(catalog["props_barrel"]?.source == "models/b.tik")
        #expect(catalog["light"]?.source == "fakk2.def")
        #expect(catalog["nothing"] == nil)
        #expect(catalog.problems.map(\.file) == ["models/d.tik"])
    }
}

/// Every class that the retail maps use is described, or is on a list that says why not (T1.3).
extension RetailGameTests {
    /// The classes without a description, and why.
    static let undescribed: [String: String] = [
        "health_mushroomglowing": "F.A.K.K.²: used in zoo; the game ships no TIKI file of that name",
        "monster_dragon": "Quake 2021: a bonus map uses Dissolution of Eternity's dragon, which id1 doesn't have",
        "info_firstplace": "Quake III: left from before the podium was built by the game; nothing reads it",
        "info_secondplace": "Quake III: as info_firstplace",
        "info_thirdplace": "Quake III: as info_firstplace",
        "info_spectator_start": "Quake III: nothing in the game reads it",
        "sound_wind1": "Quake 2021: a bonus map's leftover; the game has no such class",
        "sound_thunder": "Quake 2021: as sound_wind1",
        "light_torch_3legs_white": "Quake 2021: as sound_wind1",
        "light_torch_tall_3legs_yellow": "Quake 2021: as sound_wind1",
        "plat_4x128": "Quake 2021: as sound_wind1",
        "func_dm_only": "Quake 2021: as sound_wind1",
    ]

    @Test("Every class the maps use is described or explained", arguments: installations)
    func classes(_ installation: Installation) throws {
        let files = try installation.files()
        let catalog = try EntityCatalog(profile: installation.profile, addOn: installation.addOn, files: files)
        // One of Ritual's files ends inside its comment. The class is read all the same.
        let unfinished = installation.game == .fakk2 ? ["models/obj_valve_static.tik"] : []
        #expect(catalog.problems.map(\.file) == unfinished)
        let maps = files.records(under: "maps/", endingIn: [".bsp"]).map(\.path)
        let used = ParallelStage.mapNow(maps, isParallel: true) { path in
            Self.classNames(inMap: (try? files.contents(of: path)) ?? [], game: installation.profile.id)
        }
        #expect(used.allSatisfy { !$0.isEmpty })
        let unknown = zip(maps, used).flatMap { map, names in
            names.filter { catalog[$0] == nil && Self.undescribed[$0] == nil }.map { "\($0) in \(map)" }
        }
        #expect(unknown == [])
    }

    /// Returns the class names in a compiled map's entity text.
    ///
    /// - Parameters:
    ///   - bytes: The map.
    ///   - game: The game, which decides where the map keeps the place of its entity text.
    /// - Returns: The names in lower case, each once.
    static func classNames(inMap bytes: [UInt8], game: GameID) -> Set<String> {
        let entry =
            switch game {
            case .quake: 4
            case .quake2, .quake3: 8
            case .fakk2: 12 + 14 * 8
            }
        guard bytes.count > entry + 8 else { return [] }
        let numbers = [entry, entry + 4].map { place in
            (0..<4).reduce(0) { $0 | Int(bytes[place + $1]) << (8 * $1) }
        }
        guard numbers[0] <= bytes.count else { return [] }
        // Quake II's ztnmap1 is 113 bytes short, in the middle of its last entity.
        let text = String(gameBytes: bytes[numbers[0]..<min(numbers[0] + numbers[1], bytes.count)])
        return Set(text.matches(of: /"classname"\s*"([^"]*)"/).map { $0.1.lowercased() })
    }
}
