// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
public import RadiantGames
public import RadiantMap

/// What is known about the selected objects of a map.
///
/// ```swift
/// let facts = SelectionFacts(session)
/// facts.title  // "2 brushes"
/// ```
public struct SelectionFacts: Equatable, Sendable {
    /// A texture of the selection.
    public struct TextureUse: Identifiable, Equatable, Sendable {
        /// The texture's name.
        public let name: String

        /// The number of faces and patches that have it.
        public let count: Int

        /// The texture's name.
        public var id: String { name }
    }

    /// What is selected in words, such as an entity's class or “2 brushes”.
    public private(set) var title = ""

    /// The one entity that is selected, or `nil`.
    public private(set) var entity: MapDocument.Entity?

    /// Whether the selected brushes are structural or detail, or `nil` when the game doesn't tell them apart.
    public private(set) var brushKind: String?

    /// The name of the layer that everything selected is in, or `nil` when there are several.
    public private(set) var layer: String?

    /// The class of the entity that the selected brushes belong to, or `nil` when it is the entity that is selected or
    /// there are several.
    public private(set) var owner: String?

    /// The textures, the most used first.
    public private(set) var textures: [TextureUse] = []

    /// A Boolean value that indicates whether nothing is selected.
    public var isEmpty: Bool { title.isEmpty }

    /// Works out what is known about a session's selection.
    ///
    /// The steps of a drag change nothing that is told here, so they don't count.
    ///
    /// - Parameter session: The session.
    @MainActor
    public init(_ session: EditorSession) {
        self.init(session.settledDocument, selection: session.settledSelection, profile: session.profile)
    }

    /// Works out what is known about some objects.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - selection: The objects.
    ///   - profile: The map's game.
    public init(_ document: MapDocument, selection: Set<MapDocument.ObjectID>, profile: GameProfile) {
        guard !selection.isEmpty else { return }
        var entities: [MapDocument.Entity] = []
        var loose: [MapDocument.Primitive] = []
        var owners: [MapDocument.Entity] = []
        for entity in document.entities {
            if selection.contains(entity.id) {
                entities.append(entity)
            } else {
                let chosen = entity.primitives.filter { selection.contains($0.id) }
                if !chosen.isEmpty { owners.append(entity) }
                loose += chosen
            }
        }
        title = Self.title(entities: entities, primitives: loose)
        if let group = Self.group(document, selection: selection) { title = "\(group.name) (\(title))" }
        if entities.count == 1, loose.isEmpty { entity = entities.first }
        if entities.isEmpty, owners.count == 1, let first = owners.first {
            owner =
                first.id == document.world?.id
                ? "World"
                : first.isContainer
                    ? document.groups.first { $0.id == first.id }?.name : first.className
        }
        let layers = document.layers(holding: Set((entities + owners).map(\.id)))
        if layers.count == 1 { layer = layers.first?.name }
        let primitives = loose + entities.flatMap(\.primitives)
        textures = Self.textures(of: primitives)
        brushKind = Self.kind(of: primitives, profile: profile)
    }

    /// Returns the group that is selected as a whole, with nothing beside it.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - selection: The objects.
    /// - Returns: The outermost such group, or `nil`.
    private static func group(
        _ document: MapDocument, selection: Set<MapDocument.ObjectID>
    ) -> MapDocument.Group? {
        let groups = SelectionUnits(document, openGroup: nil).folded(selection)
        guard groups.count == 1 else { return nil }
        return document.groups.first { $0.id == groups.first }
    }

    /// Says what is selected.
    ///
    /// - Parameters:
    ///   - entities: The entities.
    ///   - primitives: The brushes and patches of other entities.
    /// - Returns: The words.
    private static func title(entities: [MapDocument.Entity], primitives: [MapDocument.Primitive]) -> String {
        if let entity = entities.first, entities.count == 1, primitives.isEmpty {
            return entity.className.isEmpty ? "Unnamed Entity" : entity.className
        }
        let brushes = primitives.count { if case .brush = $0 { true } else { false } }
        let patches = primitives.count { if case .patch = $0 { true } else { false } }
        let parts = [
            (entities.count, "entity", "entities"), (brushes, "brush", "brushes"), (patches, "patch", "patches"),
            (primitives.count - brushes - patches, "other object", "other objects"),
        ]
        return parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.0 == 1 ? $0.1 : $0.2)" }.joined(separator: ", ")
    }

    /// Counts the textures of some brushes and patches.
    ///
    /// - Parameter primitives: The brushes and patches.
    /// - Returns: The textures, the most used first.
    private static func textures(of primitives: [MapDocument.Primitive]) -> [TextureUse] {
        var counts: [String: Int] = [:]
        for primitive in primitives {
            switch primitive {
            case .brush(let brush): for face in brush.faces { counts[face.texture, default: 0] += 1 }
            case .patch(let patch): counts[patch.shape.texture, default: 0] += 1
            case .unknown: break
            }
        }
        return counts.map { TextureUse(name: $0.key, count: $0.value) }
            .sorted { ($1.count, $0.name) < ($0.count, $1.name) }
    }

    /// Says whether brushes are structural or detail.
    ///
    /// - Parameters:
    ///   - primitives: The brushes and patches.
    ///   - profile: The game, whose flag for detail counts.
    /// - Returns: The words, or `nil` when there are no brushes or the game has no such flag.
    private static func kind(of primitives: [MapDocument.Primitive], profile: GameProfile) -> String? {
        guard profile.features.contains(.detailBrushes),
            let flag = profile.contentFlags.first(where: { $0.name == "detail" })
        else { return nil }
        let kinds = Set(
            primitives.compactMap { primitive -> Bool? in
                guard case .brush(let brush) = primitive else { return nil }
                return brush.faces.contains { UInt32(bitPattern: $0.flags?.contents ?? 0) & flag.bits != 0 }
            })
        guard let first = kinds.first else { return nil }
        return kinds.count > 1 ? "Mixed" : first ? "Detail" : "Structural"
    }

    /// Returns `true` if two values say the same; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - first: A value.
    ///   - second: Another value.
    /// - Returns: `true` if everything in them is equal.
    public static func == (first: SelectionFacts, second: SelectionFacts) -> Bool {
        first.title == second.title && first.entity?.id == second.entity?.id
            && first.entity?.pairs == second.entity?.pairs && first.brushKind == second.brushKind
            && first.layer == second.layer && first.owner == second.owner && first.textures == second.textures
    }
}

/// How much is in a map.
public struct MapCounts: Equatable, Sendable {
    /// The number of brushes.
    public private(set) var brushes = 0

    /// The number of patches.
    public private(set) var patches = 0

    /// The number of entities, without the world, layers and groups.
    public private(set) var entities = 0

    /// Counts what is in a map.
    ///
    /// - Parameter document: The map.
    public init(_ document: MapDocument) {
        for entity in document.entities {
            if entity.id != document.world?.id, !entity.isContainer { entities += 1 }
            for primitive in entity.primitives {
                switch primitive {
                case .brush: brushes += 1
                case .patch: patches += 1
                case .unknown: break
                }
            }
        }
    }
}
