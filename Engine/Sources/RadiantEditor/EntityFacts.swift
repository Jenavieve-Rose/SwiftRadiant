// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantEntities
import RadiantGames
public import RadiantMap

/// What is known about the selected entities, or about the world: their class, keys and flags.
///
/// ```swift
/// let facts = EntityFacts(session, catalog: catalog)
/// for row in facts.rows { show(row.key.title, row.value) }
/// ```
public struct EntityFacts: Equatable, Sendable {
    /// A key with what the entities have for it.
    public struct Row: Identifiable, Equatable, Sendable {
        /// The key, as the class describes it or, for the map's own, as it is written there.
        public let key: EntityKey

        /// What the entities have, with `nil` for none.
        public let value: Answer<String?>

        /// Whether the class describes the key.
        public let isDescribed: Bool

        /// The key's name.
        public var id: String { key.name }

        /// Whether any of the entities has the key.
        public var isSet: Bool { value != .same(nil) }
    }

    /// A flag with what the entities have for it.
    public struct FlagRow: Identifiable, Equatable, Sendable {
        /// The flag.
        public let flag: EntityFlag

        /// Whether it is on.
        public let value: Answer<Bool>

        /// The flag's bit.
        public var id: Int { flag.bit }
    }

    /// The entities.
    public private(set) var ids: Set<MapDocument.ObjectID> = []

    /// Their class, or `nil` when there is no entity.
    public private(set) var className: Answer<String>?

    /// What the game's files say about the class, or `nil` when they say nothing or the entities have different ones.
    public private(set) var definition: EntityClass?

    /// The keys: those of the class in its order, then the map's own.
    public private(set) var rows: [Row] = []

    /// The flags of the class, then those that every entity of the game has.
    public private(set) var flags: [FlagRow] = []

    /// A Boolean value that indicates whether there is no entity.
    public var isEmpty: Bool { ids.isEmpty }

    /// Works out what is known about the selected entities.
    ///
    /// Layers and groups aren't among them.
    ///
    /// - Parameters:
    ///   - session: The map.
    ///   - catalog: The game's kinds of entities, or `nil` before they are known.
    @MainActor
    public init(_ session: EditorSession, catalog: EntityCatalog?) {
        let (document, selection) = (session.document, session.selection)
        let world = document.world?.id
        let entities =
            selection.isEmpty
            ? [] : document.entities.filter { selection.contains($0.id) && !$0.isContainer && $0.id != world }
        self.init(entities, catalog: catalog, common: session.profile.entityFlags)
    }

    /// Works out what is known about the world.
    ///
    /// - Parameters:
    ///   - session: The map.
    ///   - catalog: The game's kinds of entities, or `nil` before they are known.
    @MainActor
    public init(worldOf session: EditorSession, catalog: EntityCatalog?) {
        self.init(session.document.world.map { [$0] } ?? [], catalog: catalog, common: [])
    }

    /// Works out what is known about some entities.
    ///
    /// - Parameters:
    ///   - entities: The entities.
    ///   - catalog: The game's kinds of entities.
    ///   - common: The flags that every entity of the game has.
    private init(_ entities: [MapDocument.Entity], catalog: EntityCatalog?, common: [FlagDefinition]) {
        guard !entities.isEmpty else { return }
        ids = Set(entities.map(\.id))
        for entity in entities { Answer.add(entity.className, to: &className) }
        // Hundreds of entities can be selected, so each key is put into small letters only once.
        let tables = entities.map { entity in
            Dictionary(entity.pairs.map { ($0.key.lowercased(), $0.value) }) { _, last in last }
        }
        definition = className?.value.flatMap { catalog?[$0] }
        // These have controls of their own, or belong to the editor.
        var known: Set = ["classname", "spawnflags"]
        for key in definition?.keys ?? [] where known.insert(key.name.lowercased()).inserted {
            rows.append(Row(key: key, value: Self.value(of: key.name, in: tables), isDescribed: true))
        }
        for pair in entities.lazy.flatMap(\.pairs) where !pair.key.hasPrefix("_tb_") {
            guard known.insert(pair.key.lowercased()).inserted else { continue }
            let key = EntityKey(name: pair.key, title: pair.key, help: "", kind: .text)
            rows.append(Row(key: key, value: Self.value(of: pair.key, in: tables), isDescribed: false))
        }
        let bits = entities.map(\.spawnFlags)
        let own = definition?.flags ?? []
        let others = common.map {
            EntityFlag(bit: $0.bits.trailingZeroBitCount, name: $0.name, help: $0.help)
        }
        flags = (own + others.filter { other in !own.contains { $0.bit == other.bit } }).map { flag in
            var value: Answer<Bool>?
            for bits in bits { Answer.add(bits & (1 << UInt32(flag.bit)) != 0, to: &value) }
            return FlagRow(flag: flag, value: value ?? .same(false))
        }
    }

    /// Returns what entities have for a key.
    ///
    /// - Parameters:
    ///   - key: The key in any case.
    ///   - tables: The entities' values by their keys in small letters.
    /// - Returns: The value they share.
    private static func value(of key: String, in tables: [[String: String]]) -> Answer<String?> {
        let key = key.lowercased()
        var answer: Answer<String?>?
        for table in tables { Answer.add(table[key], to: &answer) }
        return answer ?? .same(nil)
    }
}
