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

    /// Looks for what is wrong in the shaders of some textures.
    ///
    /// - Parameter names: The names.
    /// - Returns: The problems of those that have any, by the texture's name in small letters.
    @concurrent
    func shaderProblems(of names: [String]) async -> [String: [String]] {
        guard let library else { return [:] }
        let found = names.map { ($0.lowercased().replacing("\\", with: "/"), library.shaderProblems(of: $0)) }
        return Dictionary(found.filter { !$0.1.isEmpty }, uniquingKeysWith: { first, _ in first })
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
        await looks.loadModels(of: document.entities)
        return looks
    }
}
