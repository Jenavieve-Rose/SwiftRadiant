// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Map_ExportSelected and Map_ImportBuffer, id's q3radiant/MAP.CPP

/// Parts of a map as a text of their own, for the clipboard.
extension MapDocument {
    /// Returns a map that holds only some objects of this one.
    ///
    /// Brushes and patches that aren't in one of the entities, or are in a layer's or a group's, come into the world. The
    /// entities leave out which layer and group they were in, as another map has others.
    ///
    /// - Parameters:
    ///   - primitives: The brushes and patches.
    ///   - chosen: The entities, with all they own.
    /// - Returns: The map, in this one's format.
    /// - Throws: ``MapEditError`` for an object that can't be written.
    public func excerpt(
        primitives: Set<ObjectID>, entities chosen: Set<ObjectID>
    ) throws(MapEditError) -> MapDocument {
        var excerpt = MapDocument(dialect: dialect, format: format)
        guard let world = excerpt.world?.id else { return excerpt }
        for entity in entities {
            if chosen.contains(entity.id), !entity.isContainer, entity.id != self.world?.id {
                var copy = entity
                copy.pairs.removeAll { $0.key == LayerKey.layer || $0.key == LayerKey.group }
                try excerpt.addEntity(copy)
            } else {
                let loose = entity.primitives.filter { primitives.contains($0.id) }
                if !loose.isEmpty { try excerpt.add(loose, to: world) }
            }
        }
        return excerpt
    }

    /// Adds everything in another map: what is in its world and its layers and groups to the world, and the other
    /// entities as they are.
    ///
    /// - Parameter other: The other map.
    /// - Returns: The new brushes and patches of the world, and the new entities.
    /// - Throws: ``MapEditError`` for an object that this map can't hold. The map is then as it was.
    public mutating func add(contentsOf other: MapDocument) throws(MapEditError) -> Set<ObjectID> {
        guard let world = world?.id else { throw .noEntity }
        let before = self
        var added: Set<ObjectID> = []
        do {
            for entity in other.entities {
                if entity.className == "worldspawn" || entity.isContainer {
                    added.formUnion(try add(Array(entity.primitives), to: world))
                } else {
                    var copy = entity
                    copy.pairs.removeAll { $0.key == LayerKey.layer || $0.key == LayerKey.group }
                    added.insert(try addEntity(copy))
                }
            }
        } catch {
            self = before
            throw error
        }
        return added
    }
}
