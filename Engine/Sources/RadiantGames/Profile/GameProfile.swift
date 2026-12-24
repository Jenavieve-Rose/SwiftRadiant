// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// Everything the editor and the compilers need to know about one game.
///
/// There is one constant value for each ``GameID``, from ``profile(for:)``. The rest of the app never tests which
/// game is open: it asks the profile whether a feature exists, which flags a face has, or what a compile stage can
/// be told. So a new game is a new profile and the readers its formats need.
///
/// ```swift
/// let profile = GameProfile.profile(for: .quake3)
/// if profile.features.contains(.patches) { showPatchTools() }
/// ```
public struct GameProfile: Equatable, Identifiable, Sendable {
    /// The game.
    public let id: GameID

    /// The game's full name, as its makers write it.
    public let name: String

    /// The game's name where there is little room.
    public let shortName: String

    /// Where the game's files are, and how its engine searches them.
    public let files: GameFileLayout

    /// What the game's tools accept in a map source.
    public let map: MapDialect

    /// The compiled map's format.
    public let bsp: BSPFormat

    /// Where the game's textures come from.
    public let textures: TextureSource

    /// The map's units for each pixel of a texture that nobody has scaled yet, as the game's own maps have it.
    public let textureScale: Double

    /// The kinds of image file a shader's texture can be, the first one found winning whatever the shader says.
    ///
    /// It is empty for games without shaders.
    public let imageFormats: [ImageFormat]

    /// The game's sounds, and the entity that plays one.
    public let sounds: SoundSource

    /// What the game lets a mapper do beyond plain brushes and entities.
    public let features: Set<EditingFeature>

    /// Whether SwiftRadiant knows every word that the game's shaders can have, and so can tell a wrong one.
    public internal(set) var knowsShaderWords = false

    /// The kinds of model a map can place.
    public let models: Set<ModelFormat>

    /// The surface flags, lowest bit first, or none when the game has no such flags.
    public let surfaceFlags: [FlagDefinition]

    /// The content flags, lowest bit first, or none when the game has no such flags.
    public let contentFlags: [FlagDefinition]

    /// The bits of `spawnflags` that mean the same for every entity, lowest bit first.
    public let entityFlags: [FlagDefinition]

    /// Where descriptions of the game's entities come from, the first one winning.
    public let entities: [EntitySource]

    /// The compile stages, in the order they run.
    public let stages: [CompileStage]

    /// The mission packs the game's makers sold or authorised.
    ///
    /// Any other folder with game files can be added as a mod.
    public let addOns: [AddOn]

    /// How to start the game on a map.
    public let launch: LaunchSettings

    /// Every profile, in the order of ``GameID``.
    public static let all = GameID.allCases.map(profile(for:))

    /// Returns a game's profile.
    ///
    /// - Parameter game: The game.
    /// - Returns: The profile, the same value every time.
    public static func profile(for game: GameID) -> GameProfile {
        switch game {
        case .fakk2: fakk2
        case .quake3: quake3
        case .quake2: quake2
        case .quake: quake
        }
    }

    /// Returns `true` if two profiles are of the same game; otherwise, `false`.
    ///
    /// Each game has one profile, so nothing else needs comparing.
    ///
    /// - Parameters:
    ///   - first: A profile.
    ///   - second: Another profile.
    /// - Returns: `true` if their ``id`` is equal.
    public static func == (first: GameProfile, second: GameProfile) -> Bool { first.id == second.id }
}
