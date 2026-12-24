// SPDX-License-Identifier: GPL-2.0-or-later

extension MapDocument {
    /// Adds an empty layer at the end of the list.
    ///
    /// - Parameter name: The layer's name.
    /// - Returns: The layer.
    /// - Throws: ``MapEditError/unwritableText(_:)`` for a name that a map can't hold.
    @discardableResult
    public mutating func addLayer(named name: String) throws(MapEditError) -> ObjectID {
        let outline = MapOutline(self)
        let used = entities.compactMap { $0.value(forKey: LayerKey.sortIndex).flatMap { Int($0) } }
        return try addContainer(
            LayerKey.layer, named: name, number: outline.largestNumber + 1,
            extra: [Pair(key: LayerKey.sortIndex, value: "\((used.max() ?? -1) + 1)")])
    }

    /// Makes a group of some objects.
    ///
    /// The group is put where the objects are, or in the first one's layer when they are in different places. Other
    /// groups that are left with nothing are removed.
    ///
    /// - Parameters:
    ///   - name: The group's name.
    ///   - ids: The objects. A brush of an entity stands for the whole entity.
    /// - Returns: The group.
    /// - Throws: ``MapEditError`` for a name that a map can't hold, or when no object is in the map.
    @discardableResult
    public mutating func addGroup(named name: String, of ids: Set<ObjectID>) throws(MapEditError) -> ObjectID {
        let outline = MapOutline(self)
        let places = places(of: ids, outline)
        guard let first = places.first else { throw .noEntity }
        let parent = places.allSatisfy { $0 == first } ? first : outline.layer(of: first)
        let before = self
        let group = try addContainer(LayerKey.group, named: name, number: outline.largestNumber + 1)
        do {
            try place([group], in: parent)
            try place(ids, in: group)
            removeEmptyGroups()
        } catch {
            self = before
            throw error
        }
        return group
    }

    /// Moves objects to a layer.
    ///
    /// Those in a group leave it, and a group that has nothing left is removed.
    ///
    /// - Parameters:
    ///   - ids: The objects. A brush of an entity stands for the whole entity.
    ///   - layer: The layer.
    /// - Throws: ``MapEditError/noEntity`` when the map doesn't have the layer.
    public mutating func move(_ ids: Set<ObjectID>, toLayer layer: ObjectID) throws(MapEditError) {
        guard layers.contains(where: { $0.id == layer }) else { throw .noEntity }
        try place(ids, in: layer)
        removeEmptyGroups()
    }

    /// Removes a layer or a group and leaves what is in it.
    ///
    /// The contents of a layer go to the default layer, and those of a group to where the group was.
    ///
    /// - Parameter id: The layer or the group.
    /// - Throws: ``MapEditError/worldIsNeeded`` for the default layer, or ``MapEditError/noEntity`` when the map has
    ///   no such layer or group.
    public mutating func dissolve(_ id: ObjectID) throws(MapEditError) {
        guard let world, id != world.id else { throw .worldIsNeeded }
        guard let container = entities.first(where: { $0.id == id }), container.containerKind != nil else {
            throw .noEntity
        }
        let outline = MapOutline(self)
        let contents = outline.parents.filter { $0.value == id }.map(\.key) + container.primitives.map(\.id)
        try place(Set(contents), in: outline.parents[id] ?? world.id)
        entities.edit { $0.id == id ? .remove : .keep }
    }

    /// Renames a layer or a group.
    ///
    /// - Parameters:
    ///   - id: The layer or the group. The default layer has no name of its own.
    ///   - name: The name.
    /// - Throws: ``MapEditError/unwritableText(_:)`` for a name that a map can't hold.
    public mutating func rename(_ id: ObjectID, to name: String) throws(MapEditError) {
        try updateEntities([id]) { entity throws(MapEditError) in
            if entity.containerKind != nil { try entity.setValue(name, forKey: LayerKey.name) }
        }
    }

    /// Hides or shows a layer.
    ///
    /// - Parameters:
    ///   - isHidden: `true` to hide it.
    ///   - layer: The layer.
    /// - Throws: Never for a layer of this map.
    public mutating func setHidden(_ isHidden: Bool, layer: ObjectID) throws(MapEditError) {
        try updateEntities([layer]) { entity throws(MapEditError) in
            try entity.setValue(isHidden ? "1" : nil, forKey: LayerKey.hidden)
        }
    }

    /// Shows and unlocks the default layer, where new objects go.
    ///
    /// In a hidden layer they would be saved and compiled without ever being seen, and in a locked one they couldn't be
    /// selected again.
    ///
    /// - Throws: Never for a map that has a world.
    public mutating func openDefaultLayer() throws(MapEditError) {
        guard let layer = layers.first else { return }
        if layer.isHidden { try setHidden(false, layer: layer.id) }
        if layer.isLocked { try setLocked(false, layer: layer.id) }
    }

    /// Locks or unlocks a layer.
    ///
    /// - Parameters:
    ///   - isLocked: `true` to lock it.
    ///   - layer: The layer.
    /// - Throws: Never for a layer of this map.
    public mutating func setLocked(_ isLocked: Bool, layer: ObjectID) throws(MapEditError) {
        try updateEntities([layer]) { entity throws(MapEditError) in
            try entity.setValue(isLocked ? "1" : nil, forKey: LayerKey.locked)
        }
    }
}

extension MapDocument {
    /// Adds the entity of a new layer or group.
    ///
    /// - Parameters:
    ///   - kind: ``LayerKey/layer`` or ``LayerKey/group``.
    ///   - name: The name.
    ///   - number: The number that others refer to.
    ///   - extra: More keys.
    /// - Returns: The entity.
    /// - Throws: ``MapEditError/unwritableText(_:)`` for a name that a map can't hold.
    private mutating func addContainer(
        _ kind: String, named name: String, number: Int, extra: [Pair] = []
    ) throws(MapEditError) -> ObjectID {
        try addEntity(
            Entity(
                pairs: [
                    Pair(key: "classname", value: "func_group"), Pair(key: LayerKey.type, value: kind),
                    Pair(key: LayerKey.name, value: name), Pair(key: LayerKey.number, value: "\(number)"),
                ] + extra))
    }

    /// Returns the layer or group that each of some objects is directly in.
    ///
    /// - Parameters:
    ///   - ids: The objects.
    ///   - outline: The map's outline.
    /// - Returns: The layers and groups, in file order.
    private func places(of ids: Set<ObjectID>, _ outline: MapOutline) -> [ObjectID] {
        entities.compactMap { entity in
            if ids.contains(entity.id), let parent = outline.parents[entity.id] { return parent }
            guard entity.primitives.contains(where: { ids.contains($0.id) }) else { return nil }
            return entity.id == world?.id || entity.containerKind != nil ? entity.id : outline.parents[entity.id]
        }
    }

    /// Puts objects directly into a layer or a group.
    ///
    /// - Parameters:
    ///   - ids: The objects. A brush of an entity stands for the whole entity. A layer, and a group that holds
    ///     `container`, stay where they are.
    ///   - container: The layer or the group.
    /// - Throws: ``MapEditError/noEntity`` when the map doesn't have `container`.
    private mutating func place(_ ids: Set<ObjectID>, in container: ObjectID) throws(MapEditError) {
        guard let target = entities.first(where: { $0.id == container }) else { throw .noEntity }
        let outline = MapOutline(self)
        let worldID = world?.id
        var loose: Set<ObjectID> = []
        var named: Set<ObjectID> = []
        for entity in entities {
            let isContainer = entity.id == worldID || entity.containerKind != nil
            let owned = entity.primitives.lazy.map(\.id).filter(ids.contains)
            if isContainer { loose.formUnion(owned) }
            guard ids.contains(entity.id) || (!isContainer && !owned.isEmpty), outline.parents[entity.id] != nil,
                entity.id != container, !outline.isInside(container, [entity.id])
            else { continue }
            named.insert(entity.id)
        }
        let kind = target.containerKind
        let number = target.value(forKey: LayerKey.number)
        try updateEntities(named) { entity throws(MapEditError) in
            for key in [LayerKey.layer, LayerKey.group] {
                try entity.setValue(key == kind ? number : nil, forKey: key)
            }
        }
        if !loose.isEmpty { try move(loose, to: container) }
    }

    /// Returns the world, layer or group that the first of some objects is directly in.
    ///
    /// - Parameter ids: The objects.
    /// - Returns: The place, or `nil` when none of them is in the map.
    func place(of ids: Set<ObjectID>) -> ObjectID? { places(of: ids, MapOutline(self)).first }

    /// Puts objects directly into a layer or a group.
    ///
    /// - Parameters:
    ///   - ids: The objects. A brush of an entity stands for the whole entity.
    ///   - container: The layer or the group.
    /// - Throws: ``MapEditError/noEntity`` when the map doesn't have `container`.
    public mutating func put(_ ids: Set<ObjectID>, in container: ObjectID) throws(MapEditError) {
        try place(ids, in: container)
    }

    /// Removes the groups that have neither brushes nor entities, and those that held only such groups.
    mutating func removeEmptyGroups() {
        while true {
            let outline = MapOutline(self)
            let used = Set(outline.parents.values)
            let isEmpty = { (entity: Entity) in
                entity.containerKind == LayerKey.group && entity.primitives.isEmpty && !used.contains(entity.id)
            }
            guard entities.edit({ isEmpty($0) ? .remove : .keep }) else { return }
        }
    }
}
