// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Drag_Begin, Drag_MouseMoved and Drag_MouseUp, id's q3radiant/Drag.cpp
import RadiantFoundation
import RadiantGeometry
import RadiantMap

extension MapDocument {
    /// Returns the brushes, patches and entities that some selected objects stand for.
    ///
    /// - Parameter selection: The objects. An entity stands for what it owns, and a layer or group for its members.
    /// - Returns: The primitives and the entities, without the world.
    func bodies(of selection: Set<ObjectID>) -> (primitives: Set<ObjectID>, entities: Set<ObjectID>) {
        var ids = selection
        for entity in entities where entity.isContainer && selection.contains(entity.id) {
            ids.formUnion(members(of: entity.id))
        }
        let worldID = world?.id
        var found: (primitives: Set<ObjectID>, entities: Set<ObjectID>) = ([], [])
        for entity in entities {
            let isWhole = ids.contains(entity.id) && entity.id != worldID
            if isWhole { found.entities.insert(entity.id) }
            for primitive in entity.primitives where isWhole || ids.contains(primitive.id) {
                found.primitives.insert(primitive.id)
            }
        }
        return found
    }

    /// Moves, turns or stretches objects.
    ///
    /// - Parameters:
    ///   - selection: The objects.
    ///   - change: The change.
    ///   - locksTextures: Whether textures stay in place.
    ///   - sliding: Gets the walls whose texture can't stay in place.
    /// - Returns: `false` when an object can't be changed that way.
    /// - Throws: ``MapEditError`` for an object that the map can't hold.
    mutating func transform(
        _ selection: Set<ObjectID>, by change: MapTransform, locksTextures: Bool,
        sliding: inout [EditorTools.SlidingWall]
    ) throws(MapEditError) -> Bool {
        let bodies = bodies(of: selection)
        let dialect = dialect
        var isPossible = true
        var walls: [EditorTools.SlidingWall] = []
        // Hundreds of brushes in every frame of a drag are worth all the cores.
        let brushes = entities.flatMap { entity in
            entity.primitives.compactMap { primitive -> Brush? in
                guard case .brush(let brush) = primitive, bodies.primitives.contains(brush.id) else { return nil }
                return brush
            }
        }
        let parts = ParallelStage.ranges(count: brushes.count, size: 32).map { Array(brushes[$0]) }
        let results = ParallelStage.mapNow(parts, isParallel: true) { part in
            part.map { brush -> (change: BrushChange, sliding: [Int])? in
                guard let new = brush.workedOut(change, dialect: dialect, locksTextures: locksTextures) else {
                    return nil
                }
                return (new, locksTextures ? brush.slidingWalls(after: change, in: new, dialect: dialect) : [])
            }
        }
        var changed: [ObjectID: Brush] = [:]
        changed.reserveCapacity(brushes.count)
        for (brush, result) in zip(brushes, results.joined()) {
            guard let result else { return false }
            let new = brush.applying(result.change)
            changed[brush.id] = new
            walls += result.sliding.map {
                EditorTools.SlidingWall(brush: brush.id, face: $0, texture: new.faces[$0].texture)
            }
        }
        try updatePrimitives(bodies.primitives) { primitive in
            switch primitive {
            case .brush(let brush): primitive = .brush(changed[brush.id] ?? brush)
            case .patch(let patch): primitive = .patch(patch.transformed(by: change))
            case .unknown: isPossible = false
            }
        }
        try updateEntities(bodies.entities) { entity throws(MapEditError) in try entity.transform(by: change) }
        sliding = walls
        return isPossible
    }

    /// What becomes of the parts of a cut.
    enum CutStage {
        /// Both are in the map, and those that stay are selected.
        case preview

        /// One stays.
        case one

        /// Both stay.
        case both
    }

    /// Cuts brushes in two.
    ///
    /// A brush that lies wholly on the side that goes, goes with it. Patches and entities without brushes stay, and so do
    /// brushes whose sides can't be worked out.
    ///
    /// - Parameters:
    ///   - selection: The objects.
    ///   - plane: Three points of the plane to cut along.
    ///   - keepsFront: Whether the part in front of the plane stays.
    ///   - stage: What becomes of the parts.
    /// - Returns: `false` when the plane goes through none of the brushes.
    /// - Throws: ``MapEditError`` for a brush that the map can't hold.
    mutating func cut(
        _ selection: inout Set<ObjectID>, by plane: MapPlanePoints, keepsFront: Bool, stage: CutStage
    ) throws(MapEditError) -> Bool {
        let chosen = bodies(of: selection).primitives
        var changed: [ObjectID: Brush] = [:]
        var added: [(brush: Brush, owner: ObjectID)] = []
        var (staying, going): (Set<ObjectID>, Set<ObjectID>) = ([], [])
        for entity in entities {
            for case .brush(let brush) in entity.primitives where chosen.contains(brush.id) {
                guard let parts = brush.cut(by: plane, dialect: dialect) else {
                    staying.insert(brush.id)
                    continue
                }
                let (kept, other) = keepsFront ? (parts.front, parts.back) : (parts.back, parts.front)
                switch (kept, other) {
                case (let kept?, let other?):
                    changed[brush.id] = kept
                    added.append((other, entity.id))
                    staying.insert(brush.id)
                case (nil, _): going.insert(brush.id)
                default: staying.insert(brush.id)
                }
            }
        }
        guard !changed.isEmpty else { return false }
        try updatePrimitives(Set(changed.keys)) { primitive in
            if let brush = changed[primitive.id] { primitive = .brush(brush) }
        }
        switch stage {
        case .preview:
            for part in added { try add([.brush(part.brush)], to: part.owner) }
            selection = staying
        case .one:
            if !going.isEmpty { try remove(going) }
            selection.subtract(going)
        case .both:
            for part in added {
                let ids = try add([.brush(part.brush)], to: part.owner)
                if !selection.contains(part.owner) { selection.formUnion(ids) }
            }
        }
        return true
    }

    /// Adds copies of objects: a brush or patch to its own entity, and an entity or a group with all in it.
    ///
    /// - Parameter originals: The objects.
    /// - Returns: The copies, with what is in the new groups in place of these.
    /// - Throws: ``MapEditError`` for an object that the map can't hold.
    mutating func copy(_ originals: Set<ObjectID>) throws(MapEditError) -> Set<ObjectID> {
        var copies: Set<ObjectID> = []
        let chosen = Set(groups.map(\.id)).intersection(originals)
        let bodies = bodies(of: originals.subtracting(chosen))
        for group in chosen { copies.formUnion(try copyGroup(group)) }
        for entity in Array(entities) {
            if bodies.entities.contains(entity.id), !entity.isContainer {
                copies.insert(try addEntity(entity))
            } else {
                let chosen = entity.primitives.filter { bodies.primitives.contains($0.id) }
                if !chosen.isEmpty { copies.formUnion(try add(chosen, to: entity.id)) }
            }
        }
        return copies
    }

    /// Moves a side of objects.
    ///
    /// - Parameters:
    ///   - selection: The objects.
    ///   - drag: The side.
    ///   - side: Its new place.
    ///   - locksTextures: Whether textures stay in place.
    /// - Returns: `false` when a brush can't be made that way.
    /// - Throws: ``MapEditError`` for an object that the map can't hold.
    mutating func resize(
        _ selection: Set<ObjectID>, by drag: ResizeDrag, to side: Double, locksTextures: Bool
    ) throws(MapEditError) -> Bool {
        let dialect = dialect
        var isPossible = true
        try updatePrimitives(bodies(of: selection).primitives) { primitive in
            switch primitive {
            case .brush(let brush):
                guard
                    let resized = drag.resized(brush, to: side, dialect: dialect, locksTextures: locksTextures)
                else {
                    isPossible = false
                    return
                }
                primitive = .brush(resized)
            case .patch(let patch): primitive = .patch(drag.resized(patch, to: side))
            case .unknown: break
            }
        }
        return isPossible
    }
}
