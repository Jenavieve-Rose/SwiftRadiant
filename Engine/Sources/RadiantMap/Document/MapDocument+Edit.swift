// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

/// Why a map can't be changed as asked.
///
/// The map is left as it was.
public enum MapEditError: Error, Equatable, Sendable, CustomStringConvertible {
    /// A name or a value has a quote, a line break or a character that the game's text doesn't have.
    case unwritableText(String)

    /// The world can't be removed, because every map needs one.
    case worldIsNeeded

    /// A face or a brush places its texture in another format than the map's.
    case otherFormat(MapFormat)

    /// There is no such entity.
    case noEntity

    /// What is wrong, in a sentence.
    public var description: String {
        switch self {
        case .unwritableText(let text): "A map can't hold the text “\(text)”."
        case .worldIsNeeded: "The world can't be removed."
        case .otherFormat(let format): "The map doesn't use the \(format.rawValue) format."
        case .noEntity: "The entity isn't in the map."
        }
    }
}

extension MapDocument.Entity {
    /// Sets a key's value, adds the key, or removes it.
    ///
    /// When a key appears more than once, all of them are set or removed.
    ///
    /// - Parameters:
    ///   - value: The value, or `nil` to remove the key.
    ///   - key: The key.
    /// - Throws: ``MapEditError/unwritableText(_:)`` for text that a map can't hold.
    public mutating func setValue(_ value: String?, forKey key: String) throws(MapEditError) {
        guard let value else {
            pairs.removeAll { $0.key == key }
            return
        }
        try MapEditError.check(key)
        try MapEditError.check(value)
        var isSet = false
        for index in pairs.indices where pairs[index].key == key {
            pairs[index].value = value
            isSet = true
        }
        if !isSet { pairs.append(MapDocument.Pair(key: key, value: value)) }
    }
}

extension MapDocument {
    /// Changes the keys of some entities.
    ///
    /// ```swift
    /// try document.updateEntities(selection) { entity throws(MapEditError) in
    ///     try entity.setValue("300", forKey: "light")
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - ids: The entities. Identifiers that aren't in the map are passed over.
    ///   - change: Changes an entity.
    /// - Throws: What `change` throws. The map is then as it was.
    public mutating func updateEntities(
        _ ids: Set<ObjectID>, _ change: (inout Entity) throws(MapEditError) -> Void
    ) throws(MapEditError) {
        try entities.edit { entity throws(MapEditError) in
            guard ids.contains(entity.id) else { return .keep }
            var changed = entity
            try change(&changed)
            return .replace(changed)
        }
    }

    /// Changes some brushes and patches.
    ///
    /// - Parameters:
    ///   - ids: The brushes and patches. Identifiers that aren't in the map are passed over.
    ///   - change: Changes a primitive. Its identifier stays the same whatever `change` does.
    /// - Throws: What `change` throws, or ``MapEditError`` for a face that the map can't hold. The map is then as it
    ///   was.
    public mutating func updatePrimitives(
        _ ids: Set<ObjectID>, _ change: (inout Primitive) throws(MapEditError) -> Void
    ) throws(MapEditError) {
        let fitter = MapPrimitiveFitter(document: self)
        try editPrimitives { primitive throws(MapEditError) in
            guard ids.contains(primitive.id) else { return .keep }
            var changed = primitive
            try change(&changed)
            changed.id = primitive.id
            return .replace(try fitter.fitted(changed))
        }
    }

    /// Adds brushes and patches to an entity, after those it has.
    ///
    /// A copy of a primitive that is in the map becomes one of its own.
    ///
    /// - Parameters:
    ///   - primitives: The primitives.
    ///   - entity: The entity.
    /// - Returns: Their identifiers in the map.
    /// - Throws: ``MapEditError`` for a face the map can't hold or an entity it doesn't have.
    @discardableResult
    public mutating func add(
        _ primitives: [Primitive], to entity: ObjectID
    ) throws(MapEditError) -> [ObjectID] {
        guard entities.contains(where: { $0.id == entity }) else { throw .noEntity }
        let fitter = MapPrimitiveFitter(document: self)
        var added: [Primitive] = []
        for primitive in primitives {
            var primitive = try fitter.fitted(primitive).withoutLead
            primitive.id = makeID()
            added.append(primitive)
        }
        append(added, to: entity)
        return added.map(\.id)
    }

    /// Adds an entity at the end of the map.
    ///
    /// - Parameter entity: The entity, with the primitives it owns.
    /// - Returns: Its identifier in the map.
    /// - Throws: ``MapEditError`` for a text or a face the map can't hold.
    @discardableResult
    public mutating func addEntity(_ entity: Entity) throws(MapEditError) -> ObjectID {
        var pairs: [Pair] = []
        for pair in entity.pairs {
            try MapEditError.check(pair.key)
            try MapEditError.check(pair.value)
            pairs.append(Pair(key: pair.key, value: pair.value))
        }
        let before = self
        let id = makeID()
        entities.append(Entity(id: id, pairs: pairs, primitives: SharedList()))
        do {
            try add(Array(entity.primitives), to: id)
        } catch {
            self = before
            throw error
        }
        return id
    }

    /// Moves brushes and patches to another entity, after those it has.
    ///
    /// An entity that loses its last primitive this way is removed, unless it is the world, a layer or a group.
    ///
    /// - Parameters:
    ///   - ids: The primitives, which keep their identifiers.
    ///   - entity: The entity they go to.
    /// - Throws: ``MapEditError/noEntity`` when the map doesn't have the entity.
    public mutating func move(_ ids: Set<ObjectID>, to entity: ObjectID) throws(MapEditError) {
        guard entities.contains(where: { $0.id == entity }) else { throw .noEntity }
        let moved = entities.filter { $0.id != entity }.flatMap(\.primitives).filter { ids.contains($0.id) }
        guard !moved.isEmpty else { return }
        append(moved, to: entity)
        removePrimitives(ids, exceptFrom: entity)
    }

    /// Removes entities, brushes and patches.
    ///
    /// What is in a removed layer or group goes with it. An entity that loses its last primitive this way is removed
    /// too, unless it is the world or a layer, or a group that still holds an entity.
    ///
    /// - Parameter ids: The objects.
    /// - Throws: ``MapEditError/worldIsNeeded`` when the world is one of them.
    public mutating func remove(_ ids: Set<ObjectID>) throws(MapEditError) {
        if let world, ids.contains(world.id) { throw .worldIsNeeded }
        let containers = Set(entities.lazy.filter { ids.contains($0.id) && $0.containerKind != nil }.map(\.id))
        let ids = containers.isEmpty ? ids : ids.union(members(of: containers))
        entities.edit { ids.contains($0.id) ? .remove : .keep }
        removePrimitives(ids, exceptFrom: nil)
        removeEmptyGroups()
    }
}

extension MapDocument {
    /// Goes over every primitive once and changes those it is told to.
    ///
    /// - Parameter decide: Returns what to do with a primitive.
    /// - Throws: What `decide` throws.
    private mutating func editPrimitives(
        _ decide: (Primitive) throws(MapEditError) -> SharedList<Primitive>.Edit
    ) throws(MapEditError) {
        try entities.edit { entity throws(MapEditError) in
            var changed = entity
            return try changed.primitives.edit(decide) ? .replace(changed) : .keep
        }
    }

    /// Adds primitives that are ready to an entity.
    ///
    /// - Parameters:
    ///   - primitives: The primitives.
    ///   - id: The entity.
    private mutating func append(_ primitives: [Primitive], to id: ObjectID) {
        guard !primitives.isEmpty else { return }
        entities.edit { entity in
            guard entity.id == id else { return .keep }
            var changed = entity
            for primitive in primitives { changed.primitives.append(primitive) }
            return .replace(changed)
        }
    }

    /// Removes primitives, and the entities that have none left, except the world, layers and groups.
    ///
    /// - Parameters:
    ///   - ids: The primitives.
    ///   - exception: An entity whose primitives stay.
    private mutating func removePrimitives(_ ids: Set<ObjectID>, exceptFrom exception: ObjectID?) {
        let worldID = world?.id
        entities.edit { entity in
            guard entity.id != exception else { return .keep }
            var changed = entity
            guard changed.primitives.edit({ ids.contains($0.id) ? .remove : .keep }) else { return .keep }
            let isKept = !changed.primitives.isEmpty || entity.id == worldID || entity.containerKind != nil
            return isKept ? .replace(changed) : .remove
        }
    }
}
