// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
public import RadiantMap

/// An entity that acts on another.
public struct EntityLink: Hashable, Sendable {
    /// The entity that acts.
    public let from: MapDocument.ObjectID

    /// The one it acts on.
    public let to: MapDocument.ObjectID
}

extension MapDocument {
    /// The keys that name another entity, in small letters.
    private static let targetKeys: Set = [
        "target", "target2", "target3", "target4", "killtarget", "pathtarget", "deathtarget", "combattarget",
    ]

    /// Returns `true` if a key names an entity to act on; otherwise, `false`.
    ///
    /// - Parameter key: The key, in any case.
    /// - Returns: `true` for `target` and the like.
    static func namesTarget(_ key: String) -> Bool {
        (6...12).contains(key.utf8.count) && targetKeys.contains(key.lowercased())
    }

    /// Returns the links that leave some entities, and those that arrive at them.
    ///
    /// Names are compared without regard to case, as the games do it.
    ///
    /// - Parameter ids: The entities.
    /// - Returns: The links, each once, in file order.
    public func links(of ids: Set<ObjectID>) -> [EntityLink] {
        guard !ids.isEmpty else { return [] }
        var named: [String: [ObjectID]] = [:]
        var targets: [(from: ObjectID, name: String)] = []
        for entity in entities {
            for pair in entity.pairs where !pair.value.isEmpty {
                // Most keys can be told from their length, and small letters take longer to make.
                guard (6...12).contains(pair.key.utf8.count) else { continue }
                let key = pair.key.lowercased()
                if key == "targetname" {
                    named[pair.value.lowercased(), default: []].append(entity.id)
                } else if Self.targetKeys.contains(key) {
                    targets.append((entity.id, pair.value.lowercased()))
                }
            }
        }
        var seen: Set<EntityLink> = []
        return targets.flatMap { target in
            (named[target.name] ?? []).map { EntityLink(from: target.from, to: $0) }
        }
        .filter { (ids.contains($0.from) || ids.contains($0.to)) && seen.insert($0).inserted }
    }

    /// The names that entities can be acted on by, each once and in order.
    public var targetNames: [String] {
        Set(
            entities.compactMap { entity in
                entity.pairs.last { $0.key.utf8.count == 10 && $0.key.lowercased() == "targetname" }?.value
            }
        )
        .filter { !$0.isEmpty }.sorted()
    }
}

extension MapDocument.Entity {
    /// Returns a key as the entity spells it.
    ///
    /// - Parameter key: The key in any case.
    /// - Returns: The entity's own spelling, or `nil` when it doesn't have the key.
    func spelling(of key: String) -> String? {
        if pairs.contains(where: { $0.key == key }) { return key }
        let small = key.lowercased()
        return pairs.last { $0.key.lowercased() == small }?.key
    }

    /// The bits of the entity's `spawnflags`, or 0 when it has none.
    ///
    /// Text after the number doesn't count, as in the games.
    var spawnFlags: UInt32 {
        let text = spelling(of: "spawnflags").flatMap(value(forKey:)) ?? ""
        return UInt32(truncatingIfNeeded: Int64(text) ?? Int64(text.integerPrefix))
    }
}
