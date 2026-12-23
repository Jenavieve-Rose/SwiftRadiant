// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGames
import RadiantGeometry
import RadiantMap

/// How the entities of a map look, kept until their keys change.
///
/// While brushes are dragged, every frame has another version of the map with the same entities. Looking each up in the
/// game's definitions again would take longer than all the rest.
struct EntityMemory: Sendable {
    /// What is known about an entity.
    private struct Entry: Sendable {
        /// The entity's keys when it was looked up.
        let pairs: [MapDocument.Pair]

        /// How it is shown without brushes.
        let look: EntityLook

        /// Its colour, if it has one.
        let color: SIMD3<Float>?
    }

    /// The entities.
    private var entries: [MapDocument.ObjectID: Entry] = [:]

    /// Returns the entities whose keys aren't known yet or have changed.
    ///
    /// - Parameter document: The map.
    /// - Returns: The entities.
    func unknown(in document: MapDocument) -> [MapDocument.Entity] {
        document.entities.filter { entity in
            entries[entity.id]?.pairs.isTriviallyIdentical(to: entity.pairs) != true
        }
    }

    /// Looks entities up.
    ///
    /// - Parameters:
    ///   - entities: The entities.
    ///   - looks: How the game's entities look, or `nil` before that is known.
    mutating func learn(_ entities: [MapDocument.Entity], from looks: EntityLooks?) {
        for entity in entities {
            entries[entity.id] = Entry(
                pairs: entity.pairs, look: looks?.look(of: entity) ?? EntityLooks.plainLook(of: entity),
                color: looks?.color(of: entity))
        }
    }

    /// Returns how an entity is shown without brushes.
    ///
    /// - Parameter entity: The entity.
    /// - Returns: Its look, or a plain one when it is unknown.
    func look(of entity: MapDocument.Entity) -> EntityLook {
        entries[entity.id]?.look ?? EntityLooks.plainLook(of: entity)
    }

    /// Returns an entity's colour.
    ///
    /// - Parameter id: The entity.
    /// - Returns: Red, green and blue from 0 to 1, or `nil` when it has none.
    func color(of id: MapDocument.ObjectID) -> SIMD3<Float>? { entries[id]?.color }
}
