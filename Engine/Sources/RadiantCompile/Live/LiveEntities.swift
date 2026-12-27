// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
public import RadiantGames
public import RadiantMap

/// The entities of a map that a game was started in, to tell the game what has changed since.
///
/// The game knows an entity by its place in the compiled map. ``changes(in:)`` compares a later version of the map with
/// the one that was compiled, and gives the whole difference each time. So the game can miss a step, and an undo is only
/// a smaller difference.
///
/// ```swift
/// let live = LiveEntities(document: document, compiled: map, rules: rules)
/// let changes = live.changes(in: session.settledDocument)
/// try Data(live.file(changes, revision: 2)).write(to: file, options: .atomic)
/// ```
public struct LiveEntities: Sendable {
    /// What is different from the compiled map.
    public struct Changes: Equatable, Sendable {
        /// The entities that differ, each with its keys as they are now.
        ///
        /// One that was deleted has none.
        var text = ""

        /// Whether something differs that the game gets only from a compile, such as a brush or a light.
        public internal(set) var needsCompile = false

        /// Creates an empty difference.
        public init() {}

        /// Whether the game has anything to change.
        public var areForGame: Bool { !text.isEmpty }
    }

    /// An entity as the game knows it.
    private struct Known {
        /// Its place in the compiled map.
        let place: Int

        /// The keys that the compiler added or changed.
        let added: [MapKeyValue]
    }

    /// The classes whose brushes the compiler gives to the world, so that the game never hears of the entity.
    private static let mergedClasses: Set = ["func_group", "detail"]

    /// The map that was compiled.
    private let document: MapDocument

    /// The entities that the game has.
    private let known: [MapDocument.ObjectID: Known]

    /// The names of the entities that lights shine at.
    private let lightTargets: Set<String>

    /// What tells the compiled map's entities from those of another.
    private let identity: String

    /// What the game can't change.
    private let rules: LiveChanges

    /// Creates the record of a compiled map.
    ///
    /// - Parameters:
    ///   - document: The map that was compiled.
    ///   - compiled: What the compiler made of it.
    ///   - rules: What the game can't change.
    public init(document: MapDocument, compiled: CompiledMap, rules: LiveChanges) {
        self.init(document: document, entities: compiled.entities, entityText: compiled.entityText, rules: rules)
    }

    /// Creates the record of a compiled map.
    ///
    /// - Parameters:
    ///   - document: The map that was compiled.
    ///   - entities: The entities as they were written, in order.
    ///   - entityText: All of them as the text in the compiled map.
    ///   - rules: What the game can't change.
    package init(document: MapDocument, entities: [CompiledEntity], entityText: String, rules: LiveChanges) {
        (self.document, self.rules) = (document, rules)
        var known: [MapDocument.ObjectID: Known] = [:]
        for (place, entity) in entities.enumerated() where document.entities.indices.contains(entity.source) {
            let source = document.entities[entity.source]
            let added = entity.pairs.filter { Self.trimmed(source.value(forKey: $0.key) ?? "") != $0.value }
            known[source.id] = Known(place: place, added: added)
        }
        self.known = known
        lightTargets = Set(
            document.entities.lazy.filter { rules.isLight($0.value(forKey:)) }.compactMap { $0.value(forKey: "target") }
        )
        // The 64-bit FNV-1a hash, which the game works out from its own copy.
        let hash = entityText.gameBytes.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        identity = String(hash, radix: 16)
    }

    /// Returns what is different in a later version of the map.
    ///
    /// - Parameter later: The map as it is now.
    /// - Returns: The difference.
    /// - Complexity: O(*n*) in the number of entities and their keys.
    public func changes(in later: MapDocument) -> Changes {
        var changes = Changes()
        var remaining: [MapDocument.ObjectID: MapDocument.Entity] = [:]
        for entity in later.entities { remaining[entity.id] = entity }
        for before in document.entities { compare(before, with: remaining.removeValue(forKey: before.id), &changes) }
        for entity in later.entities where remaining[entity.id] != nil { add(entity, to: &changes) }
        return changes
    }

    /// Returns the file for the game.
    ///
    /// - Parameters:
    ///   - changes: What is different.
    ///   - revision: The number of the file, which grows with each one.
    /// - Returns: The file's bytes.
    public func file(_ changes: Changes, revision: Int) -> [UInt8] {
        "editorchanges 1 revision \(revision) map \(identity)\n\(changes.text)".gameBytes
    }

    /// Notes what is different in an entity of the compiled map.
    ///
    /// - Parameters:
    ///   - before: The entity as it was compiled.
    ///   - now: The entity as it is, or `nil` when it was deleted.
    ///   - changes: What is different so far.
    private func compare(_ before: MapDocument.Entity, with now: MapDocument.Entity?, _ changes: inout Changes) {
        guard let now else {
            if !before.primitives.isEmpty || isInLight(before) { changes.needsCompile = true }
            if let known = known[before.id], known.place > 0 { changes.text += "entity \(known.place) { }\n" }
            return
        }
        let hasSameShape = now.primitives.sharesStorage(with: before.primitives)
        if !hasSameShape || Self.isMerged(before) != Self.isMerged(now) { changes.needsCompile = true }
        guard let known = known[before.id], !Self.isMerged(now) else { return }
        var keys = Self.gameKeys(now)
        // The compiler counts the corners from the origin, so another one needs other corners.
        if hasSameShape, !now.primitives.isEmpty {
            keys = Self.keys(keys, withOriginOf: Self.gameKeys(before))
            if keys != Self.gameKeys(now) { changes.needsCompile = true }
        }
        let isDifferent = Self.gameKeys(before) != keys
        let isBuiltIn = isInLight(before) || isInLight(now) || known.place == 0
        if isBuiltIn, Self.compilerKeys(before) != Self.compilerKeys(now) { changes.needsCompile = true }
        guard isDifferent, known.place > 0 else { return }
        switch (rules.isBuiltIn(before.value(forKey:)), rules.isBuiltIn(now.value(forKey:))) {
        case (true, true): break
        case (false, true): changes.text += "entity \(known.place) { }\n"
        case (_, false): changes.text += "entity \(known.place) \(Self.text(keys, with: known.added))\n"
        }
    }

    /// Notes a new entity.
    ///
    /// - Parameters:
    ///   - entity: The entity.
    ///   - changes: What is different so far.
    private func add(_ entity: MapDocument.Entity, to changes: inout Changes) {
        guard entity.primitives.isEmpty, !rules.isBuiltIn(entity.value(forKey:)) else {
            changes.needsCompile = true
            return
        }
        guard !entity.isContainer else { return }
        changes.text += "new \(entity.id) \(Self.text(Self.gameKeys(entity), with: []))\n"
    }

    /// Returns whether an entity has a part in what is built into the map.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: `true` for a light, for what a light shines at, and for a static model.
    private func isInLight(_ entity: MapDocument.Entity) -> Bool {
        rules.isBuiltIn(entity.value(forKey:)) || entity.value(forKey: "targetname").map(lightTargets.contains) ?? false
    }

    /// Returns whether the compiler gives an entity's brushes to the world.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: `true` for a layer or a group; otherwise, `false`.
    private static func isMerged(_ entity: MapDocument.Entity) -> Bool {
        mergedClasses.contains(entity.value(forKey: "classname") ?? "")
    }

    /// Returns an entity's keys with the origin that it was compiled with.
    ///
    /// - Parameters:
    ///   - keys: The entity's keys.
    ///   - compiled: Its keys when it was compiled.
    /// - Returns: The keys, without an origin when it had none.
    private static func keys(_ keys: [MapKeyValue], withOriginOf compiled: [MapKeyValue]) -> [MapKeyValue] {
        var keys = keys
        let (place, old) = (
            keys.firstIndex { $0.key == "origin" }, compiled.firstIndex { $0.key == "origin" }
        )
        switch (place, old) {
        case (let place?, let old?): keys[place] = compiled[old]
        case (let place?, nil): keys.remove(at: place)
        case (nil, let old?): keys.insert(compiled[old], at: min(old, keys.count))
        case (nil, nil): break
        }
        return keys
    }

    /// Returns an entity's keys as text for the game: the last first, and the compiler's own at the end.
    ///
    /// A compiled map has the compiler's own at the front instead.
    ///
    /// - Parameters:
    ///   - keys: The keys that the game reads, in the file's order.
    ///   - added: The keys that the compiler added or changed, whose values stay.
    /// - Returns: The text in braces.
    private static func text(_ keys: [MapKeyValue], with added: [MapKeyValue]) -> String {
        let own = keys.filter { pair in !added.contains { $0.key == pair.key } }.reversed()
        return "{ " + (Array(own) + added).map { "\"\($0.key)\" \"\($0.value)\"" }.joined(separator: " ") + " }"
    }

    /// Returns the keys that the game reads, which leaves out those that begin with an underscore.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The keys and values in the file's order.
    private static func gameKeys(_ entity: MapDocument.Entity) -> [MapKeyValue] {
        compilerKeys(entity).filter { !$0.key.hasPrefix("_") }
    }

    /// Returns the keys that the compiler reads, which leaves out the editor's.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: The keys and values in the file's order.
    private static func compilerKeys(_ entity: MapDocument.Entity) -> [MapKeyValue] {
        entity.pairs.filter { !$0.key.hasPrefix("_tb_") }
            .map { MapKeyValue(key: trimmed($0.key), value: trimmed($0.value)) }
    }

    /// Returns a text without the spaces at its end, which compilers leave out.
    ///
    /// - Parameter text: The text.
    /// - Returns: The text without them.
    private static func trimmed(_ text: String) -> String {
        guard let last = text.unicodeScalars.lastIndex(where: { $0.value > 32 }) else { return "" }
        return String(text.unicodeScalars[...last])
    }
}
