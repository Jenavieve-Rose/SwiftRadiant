// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFileSystem
import RadiantFoundation
import RadiantImages
import RadiantTestSupport
import Testing

@testable import RadiantGames

/// Every archive of the four installed games opens, and every texture in them decodes (T1.1).
@Suite("Retail games", .tags(.retailData))
struct RetailGameTests {
    /// One game folder on this Mac: a base game, or one of its mission packs.
    struct Installation: Sendable, CustomTestStringConvertible {
        /// The installed game.
        let game: InstalledGame
        /// The game's profile.
        let profile: GameProfile
        /// The mission pack, or `nil` for the base game.
        let addOn: AddOn?

        var testDescription: String { "\(game.rawValue) \(addOn?.folder ?? profile.files.baseFolder)" }

        /// Opens the files.
        ///
        /// - Returns: The files.
        /// - Throws: The file system's error, or a test failure when the game isn't there.
        func files() throws -> GameFiles {
            let root = try #require(game.directory)
            let games = [profile.files.baseFolder] + (addOn.map { [$0.folder] } ?? [])
            return try GameFiles(folders: GameFolders(roots: [root], games: games, archives: profile.files.archives))
        }
    }

    /// Every game and mission pack that is installed.
    static let installations: [Installation] = InstalledGame.installed.flatMap { game -> [Installation] in
        let profile = GameProfile.profile(for: GameID(rawValue: game.rawValue) ?? .quake)
        let present = profile.addOns.filter { addOn in
            let folder = game.directory?.appending(path: addOn.folder).path(percentEncoded: false) ?? ""
            return FileManager.default.fileExists(atPath: folder)
        }
        return ([nil] + present).map { Installation(game: game, profile: profile, addOn: $0) }
    }

    @Test("Every archive opens and every file in it reads", arguments: installations)
    func archives(_ installation: Installation) throws {
        let files = try installation.files()
        #expect(files.problems == [])
        #expect(files.mounts.contains { ($0.fileCount ?? 0) > 0 })
        for signature in installation.profile.files.signatureFiles {
            #expect(files.fileExists(at: signature), "\(signature)")
        }
        let records = files.records().filter { $0.place.lowercased().hasSuffix(".pak") || $0.place.hasSuffix(".pk3") }
        let failures = ParallelStage.mapNow(records, isParallel: true) { record -> String? in
            do {
                let size = try files.contents(of: record.path)?.count
                return size == record.size ? nil : "\(record.path): \(size ?? -1) bytes, not \(record.size)"
            } catch { return "\(error)" }
        }
        #expect(failures.compactMap(\.self) == [])
    }

    @Test("Every texture decodes", arguments: installations)
    func textures(_ installation: Installation) throws {
        let library = try TextureLibrary(profile: installation.profile, files: installation.files())
        #expect(library.problems == [])
        let results = ParallelStage.mapNow(library.names, isParallel: true) { name -> (String, Bool)? in
            do {
                guard let texture = try library.texture(named: name) else { return (name, true) }
                return texture.width > 0 && texture.height > 0 ? nil : ("\(name) is empty", false)
            } catch { return ("\(error)", false) }
        }
        let failures = results.compactMap(\.self)
        #expect(failures.filter { !$0.1 }.map(\.0) == [])
        // Shaders that name no picture at all, such as clip brushes without an editor image, are not failures.
        print(
            "\(installation.testDescription): \(library.names.count) textures, "
                + "\(failures.count) without a picture: \(failures.map(\.0).prefix(12))")
    }
}
