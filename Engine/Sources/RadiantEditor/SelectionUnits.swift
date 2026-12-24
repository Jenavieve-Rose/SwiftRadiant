// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantMap

/// Which objects of a map a click selects together.
///
/// A closed group is selected with everything in it, an entity such as a door with its brushes, and a brush of the world
/// or a layer by itself. The groups that are open, one inside the other, show what is in them one by one.
///
/// ```swift
/// let units = SelectionUnits(session.document, openGroup: session.openGroup)
/// session.selection = units.objects(of: [units.key(of: brush, ownedBy: world)])
/// ```
struct SelectionUnits {
    /// The map.
    private let document: MapDocument

    /// The layer or group that each entity is directly in.
    private let parents: [MapDocument.ObjectID: MapDocument.ObjectID]

    /// The groups.
    private let groups: Set<MapDocument.ObjectID>

    /// The open group and those that it is in.
    private let openGroups: Set<MapDocument.ObjectID>

    /// Reads which groups a map has.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - openGroup: The group that is open, or `nil`. One that the map doesn't have counts as none.
    init(_ document: MapDocument, openGroup: MapDocument.ObjectID?) {
        self.document = document
        parents = document.parents
        groups = Set(document.groups.map(\.id))
        var open: Set<MapDocument.ObjectID> = []
        var place = openGroup
        while let group = place, groups.contains(group) {
            open.insert(group)
            place = parents[group]
        }
        openGroups = open
    }

    /// Returns the closed group that stands for an entity: the outermost that holds it, or the entity itself.
    ///
    /// - Parameter entity: The entity, layer or group.
    /// - Returns: The group, or `nil` when the entity is in none, or only in open ones.
    func closedGroup(holding entity: MapDocument.ObjectID) -> MapDocument.ObjectID? {
        var found: MapDocument.ObjectID?
        var place: MapDocument.ObjectID? = entity
        while let current = place, !openGroups.contains(current) {
            if groups.contains(current) { found = current }
            place = parents[current]
        }
        return found
    }

    /// Returns the innermost open group that holds an entity.
    ///
    /// - Parameter entity: The entity, layer or group.
    /// - Returns: The group, or `nil` when the entity is in none of the open ones.
    func openGroup(holding entity: MapDocument.ObjectID) -> MapDocument.ObjectID? {
        var place: MapDocument.ObjectID? = entity
        while let current = place, !openGroups.contains(current) { place = parents[current] }
        return place
    }

    /// Returns what stands for all that a click on an object selects.
    ///
    /// - Parameters:
    ///   - id: The brush, the patch or the entity.
    ///   - owner: The entity that it belongs to.
    /// - Returns: The closed group, the brush itself when it belongs to no entity, or else the entity.
    func key(of id: MapDocument.ObjectID, ownedBy owner: MapDocument.ObjectID) -> MapDocument.ObjectID {
        if let group = closedGroup(holding: owner) { return group }
        // The world and the layers are the only ones that are in nothing.
        return parents[owner] == nil || groups.contains(owner) ? id : owner
    }

    /// Returns the objects that some keys stand for.
    ///
    /// - Parameter keys: What ``key(of:ownedBy:)`` returned.
    /// - Returns: The entities, brushes and patches, with what is in the groups in place of these.
    func objects(of keys: Set<MapDocument.ObjectID>) -> Set<MapDocument.ObjectID> {
        let chosen = keys.intersection(groups)
        guard !chosen.isEmpty else { return keys }
        return keys.subtracting(chosen).union(contents(of: chosen))
    }

    /// Returns the closed groups of which everything is selected.
    ///
    /// - Parameter selection: The selected objects.
    /// - Returns: The groups. One that is in another of them is left out.
    func wholeGroups(in selection: Set<MapDocument.ObjectID>) -> Set<MapDocument.ObjectID> {
        guard !selection.isEmpty, !groups.isEmpty else { return [] }
        var (found, broken): (Set<MapDocument.ObjectID>, Set<MapDocument.ObjectID>) = ([], [])
        for entity in document.entities {
            guard let group = closedGroup(holding: entity.id), !broken.contains(group) else { continue }
            let isWhole =
                entity.isContainer
                ? entity.primitives.allSatisfy { selection.contains($0.id) } : selection.contains(entity.id)
            guard isWhole else {
                broken.insert(group)
                continue
            }
            if !entity.isContainer || !entity.primitives.isEmpty { found.insert(group) }
        }
        return found.subtracting(broken)
    }

    /// Returns a selection with each whole group in place of what is in it.
    ///
    /// - Parameter selection: The selected objects.
    /// - Returns: The groups and the other objects.
    func folded(_ selection: Set<MapDocument.ObjectID>) -> Set<MapDocument.ObjectID> {
        let whole = wholeGroups(in: selection)
        guard !whole.isEmpty else { return selection }
        return selection.subtracting(contents(of: whole)).union(whole)
    }

    /// Returns what is in some groups, without the groups inside them.
    ///
    /// - Parameter chosen: The groups.
    /// - Returns: The entities, and the brushes and patches that belong to none.
    private func contents(of chosen: Set<MapDocument.ObjectID>) -> Set<MapDocument.ObjectID> {
        var found: Set<MapDocument.ObjectID> = []
        for entity in document.entities {
            var place: MapDocument.ObjectID? = entity.id
            while let current = place, !chosen.contains(current) { place = parents[current] }
            guard place != nil else { continue }
            if entity.isContainer {
                found.formUnion(entity.primitives.lazy.map(\.id))
            } else {
                found.insert(entity.id)
            }
        }
        return found
    }
}
