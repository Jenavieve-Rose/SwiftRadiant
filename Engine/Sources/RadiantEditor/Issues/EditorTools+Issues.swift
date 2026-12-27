// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantGeometry
public import RadiantMap

/// Repairing what the issue list found.
extension EditorTools {
    /// Returns whether a fix would change anything: whether an issue has one, and isn't in a hidden or locked layer.
    ///
    /// - Parameter issues: The issues.
    /// - Returns: `true` if at least one can be fixed.
    public func canFix(_ issues: [MapIssue]) -> Bool { !fixable(issues, in: session.settledDocument).isEmpty }

    /// Repairs issues, in one undo step.
    ///
    /// Those that only the mapper can repair stay, and so do those of objects in hidden and locked layers and of brushes
    /// too small for walls on whole units. When there are no others, ``refusal`` says why nothing changed.
    ///
    /// - Parameter issues: The issues, as they were found in the map as it is.
    public func fix(_ issues: [MapIssue]) {
        cancel()
        var chosen = fixable(issues, in: session.document)
        guard !chosen.isEmpty else {
            if issues.contains(where: \.hasFix) { refuse(.untouchable) }
            return
        }
        let moved = session.document.compiledBrushes(chosen.filter { $0.kind == .movedWall }.flatMap(\.objects))
        chosen.removeAll { $0.kind == .movedWall && moved[$0.objects[0]] == nil }
        guard !chosen.isEmpty else {
            refuse(.tooSmall)
            return
        }
        let slid = Set(chosen.filter { $0.kind == .slidTexture }.compactMap(\.wall))
        try? session.edit(chosen.count == 1 ? "Fix Issue" : "Fix Issues") { document throws(MapEditError) in
            try document.updatePrimitives(Set(moved.keys)) { primitive throws(MapEditError) in
                if let brush = moved[primitive.id] { primitive = .brush(brush) }
            }
            try alignSlidWalls(slid, in: &document)
            for issue in chosen where issue.kind == .missingTarget {
                try document.updateEntities(Set(issue.objects)) { entity throws(MapEditError) in
                    try entity.setValue(nil, forKey: issue.id.part)
                }
            }
            let gone = chosen.filter { [.unbuildable, .duplicate].contains($0.kind) }.flatMap(\.objects)
            try document.removeWithEmptyOwners(Set(gone))
            // Groups inside groups go with them, and some may be gone already.
            let groups = Set(chosen.filter { $0.kind == .emptyGroup }.flatMap(\.objects))
            for group in document.groups.map(\.id) where groups.contains(group) { try document.dissolve(group) }
            let plain = document.entities.map(\.id).filter(groups.contains)
            // Removing something takes every empty group with it, also those that aren't to be fixed.
            if !plain.isEmpty { try document.remove(Set(plain)) }
        }
        keepSlidWalls()
        slidMemory.settle(slid, version: session.settledVersion)
    }

    /// Selects what an issue is about: the wall, or the objects.
    ///
    /// The group that an object is in opens, so that it can be changed by itself. What is in a hidden or locked layer
    /// isn't selected.
    ///
    /// - Parameter issue: The issue.
    public func show(_ issue: MapIssue) {
        show(Set(issue.objects))
        if let wall = issue.wall { session.faces = [wall] }
    }

    /// Selects objects by themselves, although they are in a group, which opens.
    ///
    /// What is gone, or in a hidden or locked layer, isn't selected.
    ///
    /// - Parameter objects: The objects.
    public func show(_ objects: Set<MapDocument.ObjectID>) {
        cancel()
        let document = session.document
        let holder = document.entities.first { entity in
            objects.contains(entity.id) || entity.primitives.contains { objects.contains($0.id) }
        }
        let place = holder.flatMap { $0.isContainer ? $0.id : document.parents[$0.id] }
        session.openGroup = document.groups.first { $0.id == place }?.id
        // An empty group has nothing to select.
        session.selection = objects.subtracting(document.groups.map(\.id))
    }

    /// Returns those of some issues that a fix can repair.
    ///
    /// - Parameters:
    ///   - issues: The issues.
    ///   - document: The map.
    /// - Returns: The issues.
    private func fixable(_ issues: [MapIssue], in document: MapDocument) -> [MapIssue] {
        let candidates = issues.filter(\.hasFix)
        guard !candidates.isEmpty else { return [] }
        let untouchable = document.untouchableObjects
        return candidates.filter { untouchable.isDisjoint(with: $0.objects) }
    }

    /// Returns the walls whose texture slid while textures were locked, and wasn't placed again since.
    ///
    /// - Returns: The walls as they are in the settled map.
    public func slidWalls() -> [MapFaceID: MapDocument.Face] {
        keepSlidWalls()
        return slidMemory.walls
    }

    /// Notes the walls that slid in the last finished change, and what became of the others.
    func keepSlidWalls() {
        let version = session.settledVersion
        slidMemory.follow(session.settledDocument, version: version, slid: slid?.version == version ? slid?.walls : nil)
    }

    /// Puts the corner of each wall's texture on the wall's corner.
    ///
    /// - Parameters:
    ///   - walls: The walls.
    ///   - document: The map.
    /// - Throws: ``MapEditError`` for a number that the map can't hold.
    private func alignSlidWalls(_ walls: Set<MapFaceID>, in document: inout MapDocument) throws(MapEditError) {
        let dialect = document.dialect
        try document.updatePrimitives(Set(walls.map(\.brush))) { primitive throws(MapEditError) in
            guard case .brush(var brush) = primitive else { return }
            for wall in BrushShape(brush, dialect: dialect).faces
            where walls.contains(MapFaceID(brush: brush.id, index: wall.index)) {
                let size = textureFacts(brush.faces[wall.index].texture).size
                for edge in [TextureEdge.left, .top] {
                    brush.faces[wall.index].projection = brush.faces[wall.index].projection.aligned(
                        edge, on: wall, pictureSize: size, dialect: dialect)
                }
            }
            primitive = .brush(brush)
        }
    }
}

extension MapIssue {
    /// The wall that the issue is about, or `nil`.
    public var wall: MapFaceID? {
        guard let face, let brush = objects.first else { return nil }
        return MapFaceID(brush: brush, index: face)
    }
}

extension MapDocument {
    /// Returns brushes with their walls where the game's compiler leaves them alone.
    ///
    /// - Parameter ids: The brushes.
    /// - Returns: The new brushes, without those that are too small for that.
    fileprivate func compiledBrushes(_ ids: [ObjectID]) -> [ObjectID: Brush] {
        guard !ids.isEmpty else { return [:] }
        let wanted = Set(ids)
        var brushes: [ObjectID: Brush] = [:]
        for case .brush(let brush) in entities.lazy.flatMap(\.primitives) where wanted.contains(brush.id) {
            brushes[brush.id] = brush.asCompiled(by: dialect)
        }
        return brushes
    }

    /// Removes brushes and patches, and each entity such as a door that has none left.
    ///
    /// - Parameter ids: The brushes and patches.
    /// - Throws: ``MapEditError`` when the map can't be changed.
    fileprivate mutating func removeWithEmptyOwners(_ ids: Set<ObjectID>) throws(MapEditError) {
        guard !ids.isEmpty else { return }
        let owners = entities.dropFirst().filter { entity in
            !entity.isContainer && !entity.primitives.isEmpty && entity.primitives.allSatisfy { ids.contains($0.id) }
        }
        try remove(ids.union(owners.map(\.id)))
    }
}
