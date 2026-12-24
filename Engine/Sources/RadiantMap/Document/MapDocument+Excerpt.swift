// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Map_ExportSelected and Map_ImportBuffer, id's q3radiant/MAP.CPP

/// Parts of a map as a text of their own, for the clipboard.
extension MapDocument {
    /// Returns a map that holds only some objects of this one.
    ///
    /// Brushes and patches that aren't in one of the entities, or are in a layer's or a group's, come into the world. The
    /// entities leave out which layer and group they were in, as another map has others. A group that is among the
    /// entities comes with all that is in it.
    ///
    /// - Parameters:
    ///   - primitives: The brushes and patches.
    ///   - chosen: The entities, with all they own, and groups. What is in a group is named too.
    /// - Returns: The map, in this one's format.
    /// - Throws: ``MapEditError`` for an object that can't be written.
    public func excerpt(
        primitives: Set<ObjectID>, entities chosen: Set<ObjectID>
    ) throws(MapEditError) -> MapDocument {
        var excerpt = MapDocument(dialect: dialect, format: format)
        guard let world = excerpt.world?.id else { return excerpt }
        var whole: [Entity] = []
        for entity in entities {
            let isWhole = entity.containerKind != LayerKey.layer && entity.id != self.world?.id
            if chosen.contains(entity.id), isWhole {
                whole.append(entity)
            } else {
                let loose = entity.primitives.filter { primitives.contains($0.id) }
                if !loose.isEmpty { try excerpt.add(loose, to: world) }
            }
        }
        _ = try excerpt.addCopies(of: whole, keepsPlaces: false)
        return excerpt
    }

    /// Adds everything in another map: what is in its world and its layers to the world, and its groups and other
    /// entities as they are.
    ///
    /// - Parameters:
    ///   - other: The other map.
    ///   - group: The group that all of it comes into, or `nil` for the world.
    /// - Returns: The new brushes and patches of the world and of the groups, and the new entities. The groups themselves
    ///   are left out.
    /// - Throws: ``MapEditError`` for an object that this map can't hold. The map is then as it was.
    public mutating func add(
        contentsOf other: MapDocument, into group: ObjectID? = nil
    ) throws(MapEditError) -> Set<ObjectID> {
        guard let world = world?.id else { throw .noEntity }
        let before = self
        do {
            var added: Set<ObjectID> = []
            var whole: [Entity] = []
            for entity in other.entities {
                if entity.className == "worldspawn" || entity.containerKind == LayerKey.layer {
                    added.formUnion(try add(Array(entity.primitives), to: group ?? world))
                } else {
                    whole.append(entity)
                }
            }
            let copies = try addCopies(of: whole, keepsPlaces: false)
            if let group { try put(copies.roots, in: group) }
            return added.union(copies.objects)
        } catch {
            self = before
            throw error
        }
    }
}
