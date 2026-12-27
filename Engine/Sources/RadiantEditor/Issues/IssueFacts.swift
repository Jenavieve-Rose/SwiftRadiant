// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantEntities
public import RadiantMap

/// What ``IssueChecker`` has to know besides the map: what the game has, and what the editor noticed.
///
/// What isn't known yet is left out, and then nothing is reported about it.
///
/// ```swift
/// let facts = IssueFacts(catalog: looks.catalog, missingTextures: scene.missingTextures)
/// ```
public struct IssueFacts: Sendable {
    /// Where a compile found the map open.
    public struct Leak: Equatable, Sendable {
        /// The entity that the outside reaches, or `nil` when it isn't known.
        public let entity: MapDocument.ObjectID?

        /// Whether the map was changed since.
        public let isOutdated: Bool

        /// Creates a leak.
        ///
        /// - Parameters:
        ///   - entity: The entity that the outside reaches, or `nil` when it isn't known.
        ///   - isOutdated: Whether the map was changed since.
        public init(entity: MapDocument.ObjectID?, isOutdated: Bool) {
            (self.entity, self.isOutdated) = (entity, isOutdated)
        }
    }

    /// The game's kinds of entities, or `nil` before they are read.
    public var catalog: EntityCatalog?

    /// The textures that the game doesn't have, in small letters.
    public var missingTextures: Set<String>

    /// What is wrong in textures' shaders, by the texture's name in small letters.
    public var shaderProblems: [String: [String]]

    /// The game's scripts, or `nil` for a game without any.
    public var scripts: ScriptFacts?

    /// The walls whose texture slid, as they were right after that.
    ///
    /// One that has changed since then doesn't count any more.
    public var slidWalls: [MapFaceID: MapDocument.Face]

    /// The leak that the last compile found, or `nil`.
    public var leak: Leak?

    /// Returns the path of the model that an entity shows and the game doesn't have, or `nil`.
    public var missingModel: @Sendable (MapDocument.Entity) -> String?

    /// Creates the facts.
    ///
    /// - Parameters:
    ///   - catalog: The game's kinds of entities, or `nil` before they are read.
    ///   - missingTextures: The textures that the game doesn't have, in small letters.
    ///   - shaderProblems: What is wrong in textures' shaders, by the texture's name in small letters.
    ///   - scripts: The game's scripts, or `nil` for a game without any.
    ///   - slidWalls: The walls whose texture slid, as they were right after that.
    ///   - leak: The leak that the last compile found, or `nil`.
    ///   - missingModel: Returns the path of the model that an entity shows and the game doesn't have, or `nil`.
    public init(
        catalog: EntityCatalog? = nil, missingTextures: Set<String> = [],
        shaderProblems: [String: [String]] = [:], scripts: ScriptFacts? = nil,
        slidWalls: [MapFaceID: MapDocument.Face] = [:], leak: Leak? = nil,
        missingModel: @escaping @Sendable (MapDocument.Entity) -> String? = { _ in nil }
    ) {
        self.catalog = catalog
        self.missingTextures = missingTextures
        self.shaderProblems = shaderProblems
        self.scripts = scripts
        self.slidWalls = slidWalls
        self.leak = leak
        self.missingModel = missingModel
    }
}
