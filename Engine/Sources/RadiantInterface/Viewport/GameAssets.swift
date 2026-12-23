// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantEntities
import RadiantFileSystem
import RadiantGames
import RadiantMap

/// What an open map needs from its game: textures, and how entities look.
///
/// All of it is read away from the main actor.
struct GameAssets: Sendable {
    /// The textures, or `nil` when the game's palette is missing, and every face keeps the pattern.
    let library: TextureLibrary?

    /// Finds a game's textures.
    ///
    /// - Parameters:
    ///   - profile: The game.
    ///   - files: Its files.
    @concurrent
    init(profile: GameProfile, files: GameFiles) async { library = try? TextureLibrary(profile: profile, files: files) }

    /// Decodes some textures.
    ///
    /// - Parameter names: The names.
    /// - Returns: The textures, with `nil` for one that is missing or damaged.
    @concurrent
    func textures(_ names: [String]) async -> [GameTexture?] {
        names.map { name in library.flatMap { try? $0.texture(named: name) } }
    }

    /// Reads a game's kinds of entities, and the models of those in a map.
    ///
    /// - Parameters:
    ///   - profile: The game.
    ///   - addOn: Its mission pack or mod.
    ///   - files: Its files.
    ///   - document: The map.
    /// - Returns: The looks, or `nil` when the game's files can't be read, and every entity is a plain box.
    @concurrent
    static func looks(
        profile: GameProfile, addOn: AddOn?, files: GameFiles, document: MapDocument
    ) async -> EntityLooks? {
        guard let catalog = try? EntityCatalog(profile: profile, addOn: addOn, files: files) else { return nil }
        var looks = EntityLooks(profile: profile, catalog: catalog, files: files)
        await looks.loadModels(of: document)
        return looks
    }

    /// Returns the colour of every entity that has one.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - looks: How the game's entities look.
    /// - Returns: Red, green and blue from 0 to 1.
    @concurrent
    static func colors(
        of document: MapDocument, looks: EntityLooks?
    ) async -> [MapDocument.ObjectID: SIMD3<Float>] {
        guard let looks else { return [:] }
        return document.entities.reduce(into: [:]) { $0[$1.id] = looks.color(of: $1) }
    }
}
