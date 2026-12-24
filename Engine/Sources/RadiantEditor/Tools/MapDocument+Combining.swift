// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: CSG_MakeHollow, CSG_Merge and CSG_Subtract, id's q3radiant/CSG.CPP
import RadiantFoundation
import RadiantGeometry
import RadiantMap

extension MapDocument {
    /// A brush with the entity that has it.
    struct OwnedBrush {
        /// The brush.
        let brush: Brush

        /// The entity.
        let owner: ObjectID

        /// Whether the entity is the world, a layer or a group, so that the brush is part of the level itself.
        let isLoose: Bool
    }

    /// Returns the brushes that some selected objects stand for.
    ///
    /// - Parameter selection: The objects.
    /// - Returns: The brushes in the map's order.
    func brushes(of selection: Set<ObjectID>) -> [OwnedBrush] {
        guard !selection.isEmpty else { return [] }
        let chosen = bodies(of: selection).primitives
        return ownedBrushes.filter { chosen.contains($0.brush.id) }
    }

    /// Every brush of the map, in its order.
    ///
    /// - Complexity: O(*n*) for the map's *n* primitives.
    var ownedBrushes: [OwnedBrush] {
        let worldID = world?.id
        return entities.flatMap { entity in
            let isLoose = entity.id == worldID || entity.isContainer
            return entity.primitives.compactMap { primitive -> OwnedBrush? in
                guard case .brush(let brush) = primitive else { return nil }
                return OwnedBrush(brush: brush, owner: entity.id, isLoose: isLoose)
            }
        }
    }

    /// Puts other brushes in the place of some.
    ///
    /// The first of them takes the old one's place. An entity stays as long as it has any brush.
    ///
    /// - Parameters:
    ///   - changes: The old brushes, each with those that take its place.
    ///   - selection: The selected objects. What takes the place of a selected brush is selected.
    /// - Throws: ``MapEditError`` for a brush that the map can't hold.
    mutating func replace(
        _ changes: [(old: OwnedBrush, new: [Brush])], selection: inout Set<ObjectID>
    ) throws(MapEditError) {
        var first: [ObjectID: Brush] = [:]
        var rest: [(owner: ObjectID, isSelected: Bool, brushes: [Primitive])] = []
        for change in changes {
            first[change.old.brush.id] = change.new.first
            let others = change.new.dropFirst().map { Primitive.brush($0) }
            guard !others.isEmpty else { continue }
            let isSelected = selection.contains(change.old.brush.id)
            if let last = rest.last, last.owner == change.old.owner, last.isSelected == isSelected {
                rest[rest.count - 1].brushes += others
            } else {
                rest.append((change.old.owner, isSelected, others))
            }
        }
        try updatePrimitives(Set(first.keys)) { primitive in
            if let brush = first[primitive.id] { primitive = .brush(brush) }
        }
        for group in rest {
            let ids = try add(group.brushes, to: group.owner)
            if group.isSelected { selection.formUnion(ids) }
        }
        let gone = Set(changes.lazy.filter(\.new.isEmpty).map(\.old.brush.id))
        if !gone.isEmpty { try remove(gone) }
        selection.subtract(gone)
    }

    /// Works out what is left of brushes that others are cut out of.
    ///
    /// - Parameters:
    ///   - cutters: The others.
    ///   - targets: The brushes.
    /// - Returns: The brushes that are cut, each with its pieces.
    func subtracting(_ cutters: [Brush], from targets: [OwnedBrush]) -> [(old: OwnedBrush, new: [Brush])] {
        let dialect = dialect
        let cutters = cutters.compactMap { BrushCutter($0, dialect: dialect) }
        guard !cutters.isEmpty else { return [] }
        let brushes = targets.map(\.brush)
        let parts = ParallelStage.ranges(count: brushes.count, size: 64).map { Array(brushes[$0]) }
        let results = ParallelStage.mapNow(parts, isParallel: true) { part in
            part.map { $0.subtracting(cutters, dialect: dialect) }
        }
        return zip(targets, results.joined()).compactMap { target, pieces in pieces.map { (target, $0) } }
    }
}
