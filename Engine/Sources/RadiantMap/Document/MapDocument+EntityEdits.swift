// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Entity_Create and Select_Ungroup, id's q3radiant/ENTITY.CPP and SELECT.CPP

/// Brushes that become an entity, and go back.
extension MapDocument {
    /// Makes an entity of brushes and patches that are in the world, a layer or a group.
    ///
    /// The entity comes into the layer or the group that the first of them is in.
    ///
    /// - Parameters:
    ///   - pairs: The entity's keys.
    ///   - ids: The brushes and patches, which keep their identifiers.
    /// - Returns: The entity.
    /// - Throws: ``MapEditError`` for a text that a map can't hold, or when none of them is in the map.
    public mutating func addEntity(pairs: [Pair], owning ids: Set<ObjectID>) throws(MapEditError) -> ObjectID {
        guard let place = place(of: ids) else { throw .noEntity }
        let before = self
        do {
            let entity = try addEntity(Entity(pairs: pairs))
            try move(ids, to: entity)
            if place != world?.id { try put([entity], in: place) }
            removeEmptyGroups()
            return entity
        } catch {
            self = before
            throw error
        }
    }

    /// Takes brushes and patches out of their entities, which are removed.
    ///
    /// They come into the layer or the group that their entity was in, or into the world.
    ///
    /// - Parameter ids: The entities. The world, layers, groups and entities without brushes stay.
    /// - Returns: The brushes and patches.
    /// - Throws: ``MapEditError`` when the map has no world.
    public mutating func releasePrimitives(of ids: Set<ObjectID>) throws(MapEditError) -> Set<ObjectID> {
        guard let world = world?.id else { throw .noEntity }
        let parents = parents
        var released: Set<ObjectID> = []
        for entity in Array(entities) where ids.contains(entity.id) && entity.id != world && !entity.isContainer {
            let primitives = Set(entity.primitives.map(\.id))
            guard !primitives.isEmpty else { continue }
            try move(primitives, to: parents[entity.id] ?? world)
            released.formUnion(primitives)
        }
        return released
    }
}
