// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: radiant select.cpp.
public import RadiantGeometry
import RadiantMap

/// The commands that select objects by what is selected.
extension EditorTools {
    /// How far apart two boxes may be and still touch, in the map's units.
    private static let touchingReach = 1.0

    /// Whether faces, brushes or patches are selected, whose textures can be looked for.
    public var canSelectSameTexture: Bool { !session.settledFaces.isEmpty || !session.settledSelection.isEmpty }

    /// Whether an entity or a brush of one is selected, whose class can be looked for.
    public var canSelectSameClass: Bool { !selectedClasses.isEmpty }

    /// The classes of the selected entities, and of those with a selected brush, in small letters.
    private var selectedClasses: Set<String> {
        let (document, selection) = (session.settledDocument, session.settledSelection)
        guard !selection.isEmpty else { return [] }
        let entities = document.entities.filter { entity in
            !entity.isContainer && entity.id != document.world?.id
                && (selection.contains(entity.id) || entity.primitives.contains { selection.contains($0.id) })
        }
        return Set(entities.map { $0.className.lowercased() })
    }

    /// Adds everything whose box touches the box of something that is selected.
    ///
    /// - Parameter shapes: The map's shapes.
    public func selectTouching(in shapes: MapShapes) {
        let boxes = selectedBoxes(in: shapes)
        let looseOwners = looseOwners
        let found = shapes.shapes.values.filter { shape in
            let box = shape.box
            return boxes.contains { other in
                (0..<3).allSatisfy {
                    box.minimum[$0] <= other.maximum[$0] + Self.touchingReach
                        && box.maximum[$0] >= other.minimum[$0] - Self.touchingReach
                }
            }
        }
        select(session.selection.union(found.map { $0.unit(looseOwners) }))
    }

    /// Selects everything that is wholly inside the box of something that is selected, in place of what is.
    ///
    /// id's editor deletes the brush that marks the room, and this doesn't. When nothing is inside, the selection stays.
    ///
    /// - Parameter shapes: The map's shapes.
    public func selectInside(in shapes: MapShapes) {
        let boxes = selectedBoxes(in: shapes)
        let looseOwners = looseOwners
        let old = session.selection
        var (inside, outside): (Set<MapDocument.ObjectID>, Set<MapDocument.ObjectID>) = ([], [])
        for shape in shapes.shapes.values {
            let box = shape.box
            let isInside = boxes.contains { other in
                (0..<3).allSatisfy {
                    box.minimum[$0] >= other.minimum[$0] && box.maximum[$0] <= other.maximum[$0]
                }
            }
            let unit = shape.unit(looseOwners)
            if isInside && !box.isEmpty { inside.insert(unit) } else { outside.insert(unit) }
        }
        // An entity is inside with all its brushes or not at all.
        let owners = Set(old.compactMap { shapes[$0]?.unit(looseOwners) })
        let found = inside.subtracting(outside).subtracting(old).subtracting(owners)
        guard !found.isEmpty else { return }
        select(found)
        if session.selection.isEmpty { session.selection = old }
    }

    /// Selects every face with a texture of the selected faces, or everything with a texture of the selected objects.
    public func selectSameTexture() {
        cancel()
        let document = session.document
        let faces = session.faces
        guard faces.isEmpty else {
            var names: Set<String> = []
            for entity in document.entities {
                for case .brush(let brush) in entity.primitives {
                    for (index, face) in brush.faces.enumerated()
                    where faces.contains(MapFaceID(brush: brush.id, index: index)) {
                        names.insert(Self.plainName(face.texture))
                    }
                }
            }
            var found: Set<MapFaceID> = []
            for entity in document.entities {
                for case .brush(let brush) in entity.primitives {
                    for (index, face) in brush.faces.enumerated() where names.contains(Self.plainName(face.texture)) {
                        found.insert(MapFaceID(brush: brush.id, index: index))
                    }
                }
            }
            session.faces = found
            return
        }
        let selection = session.selection
        var names: Set<String> = []
        for entity in document.entities {
            for primitive in entity.primitives where selection.contains(primitive.id) || selection.contains(entity.id) {
                names.formUnion(primitive.textures.map(Self.plainName))
            }
        }
        guard !names.isEmpty else { return }
        var found: Set<MapDocument.ObjectID> = []
        for entity in document.entities {
            let isLoose = entity.id == document.world?.id || entity.isContainer
            for primitive in entity.primitives
            where primitive.textures.contains(where: { names.contains(Self.plainName($0)) }) {
                found.insert(isLoose ? primitive.id : entity.id)
            }
        }
        session.selection = found
    }

    /// Selects what was clicked.
    ///
    /// A brush of an entity such as a door stands for the whole entity. One in a layer or a group is selected by itself,
    /// like one of the world.
    ///
    /// - Parameters:
    ///   - id: The brush, the patch or the entity, or `nil` for nothing.
    ///   - shapes: The map's shapes.
    ///   - adds: Whether the rest stays selected, and something that was selected no longer is.
    public func select(_ id: MapDocument.ObjectID?, in shapes: MapShapes, adds: Bool) {
        guard let id, let shape = shapes[id] else {
            if !adds { session.selection = [] }
            return
        }
        let unit = shape.unit(looseOwners)
        session.selection = adds ? session.selection.symmetricDifference([unit]) : [unit]
    }

    /// Selects every entity of the classes that the selected entities have.
    public func selectSameClass() {
        cancel()
        let classes = selectedClasses
        guard !classes.isEmpty else { return }
        session.selection = Set(
            session.document.entities.lazy.filter { !$0.isContainer && classes.contains($0.className.lowercased()) }
                .map(\.id))
    }

    /// Selects objects, after ending what a tool is doing.
    ///
    /// - Parameter ids: The objects.
    private func select(_ ids: Set<MapDocument.ObjectID>) {
        cancel()
        session.selection = ids
    }

    /// Returns the boxes of what is selected.
    ///
    /// - Parameter shapes: The map's shapes.
    /// - Returns: A box for each brush, patch and entity without brushes.
    private func selectedBoxes(in shapes: MapShapes) -> [MapBox] {
        let selection = session.selection
        return shapes.shapes.values.filter { selection.contains($0.id) || selection.contains($0.owner) }.map(\.box)
            .filter { !$0.isEmpty }
    }

    /// The world, the layers and the groups, whose brushes are selected one by one.
    private var looseOwners: Set<MapDocument.ObjectID> {
        let document = session.document
        return Set(document.entities.lazy.filter { $0.id == document.world?.id || $0.isContainer }.map(\.id))
    }
}

extension MapShapes.Shape {
    /// Returns what a click on the shape selects: the brush itself when it is loose, else its entity.
    ///
    /// - Parameter looseOwners: The world, the layers and the groups.
    /// - Returns: The object.
    fileprivate func unit(_ looseOwners: Set<MapDocument.ObjectID>) -> MapDocument.ObjectID {
        looseOwners.contains(owner) ? id : owner
    }
}

extension MapDocument.Primitive {
    /// The names of the textures on it, as the map spells them.
    var textures: Set<String> {
        switch self {
        case .brush(let brush): Set(brush.faces.map(\.texture))
        case .patch(let patch): [patch.shape.texture]
        case .unknown: []
        }
    }
}
