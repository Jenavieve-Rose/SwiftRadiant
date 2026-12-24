// SPDX-License-Identifier: GPL-2.0-or-later

/// Copies of whole groups.
extension MapDocument {
    /// The keys with which TrenchBroom links copies of a group, and says how each is moved and turned.
    private static let linkKeys: Set<String> = ["_tb_linked_group_id", "_tb_transformation"]

    /// Adds a copy of a group with everything in it, beside the original.
    ///
    /// The groups inside it are copied too. The copy isn't linked to the original.
    ///
    /// ```swift
    /// session.selection = try document.copyGroup(lamp)
    /// ```
    ///
    /// - Parameter id: The group.
    /// - Returns: What is in the copy: its entities, and the brushes and patches of its groups. The groups themselves
    ///   are left out.
    /// - Throws: ``MapEditError/noEntity`` when the map has no such group.
    public mutating func copyGroup(_ id: ObjectID) throws(MapEditError) -> Set<ObjectID> {
        let outline = MapOutline(self)
        guard outline.groups.contains(where: { $0.id == id }) else { throw .noEntity }
        return try addCopies(
            of: entities.filter { $0.id == id || outline.isInside($0.id, [id]) }, keepsPlaces: true
        ).objects
    }

    /// Adds copies of entities, and gives the groups among them numbers of their own.
    ///
    /// - Parameters:
    ///   - originals: The entities, which can be another map's. An entity in one of the groups comes into its copy.
    ///   - keepsPlaces: Whether the others stay in the layer or group they name, and not in none.
    /// - Returns: What can be selected of the copies, and the entities and groups that aren't in one of the new groups.
    /// - Throws: ``MapEditError`` for an object that the map can't hold. Some may have been added then.
    mutating func addCopies(
        of originals: [Entity], keepsPlaces: Bool
    ) throws(MapEditError) -> (objects: Set<ObjectID>, roots: Set<ObjectID>) {
        var number = MapOutline(self).largestNumber
        var numbers: [String: String] = [:]
        for group in originals where group.containerKind == LayerKey.group {
            number += 1
            if let old = group.value(forKey: LayerKey.number) { numbers[old] = "\(number)" }
        }
        var (objects, roots): (Set<ObjectID>, Set<ObjectID>) = ([], [])
        for original in originals {
            let isGroup = original.isContainer
            var isRoot = true
            var pairs: [Pair] = []
            for pair in original.pairs {
                switch pair.key {
                case LayerKey.number where isGroup:
                    pairs.append(Pair(key: pair.key, value: numbers[pair.value] ?? pair.value))
                case LayerKey.group where numbers[pair.value] != nil:
                    pairs.append(Pair(key: pair.key, value: numbers[pair.value] ?? ""))
                    isRoot = false
                case LayerKey.group, LayerKey.layer: if keepsPlaces { pairs.append(pair) }
                case _ where isGroup && Self.linkKeys.contains(pair.key): break
                default: pairs.append(pair)
                }
            }
            var copy = original
            copy.pairs = pairs
            let id = try addEntity(copy)
            if isRoot { roots.insert(id) }
            if isGroup {
                objects.formUnion(entities.last?.primitives.map(\.id) ?? [])
            } else {
                objects.insert(id)
            }
        }
        return (objects, roots)
    }
}
