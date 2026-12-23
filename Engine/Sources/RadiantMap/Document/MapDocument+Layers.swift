// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: TrenchBroom's manual, "Linked groups", and the keys in the maps it saves (no source was read)

import RadiantFoundation

/// Layers and groups, as TrenchBroom saves them.
///
/// Each is a `func_group` entity with a number. It owns the brushes in it, and an entity in it names that number.
/// The compilers for Quake II and later merge a `func_group` with the world; id's compiler for the first Quake
/// doesn't.
extension MapDocument {
    /// The keys and values that TrenchBroom uses.
    enum LayerKey {
        /// The key that says that a `func_group` is a layer or a group.
        static let type = "_tb_type"

        /// The type of a layer, and the key with which an object names its layer.
        static let layer = "_tb_layer"

        /// The type of a group, and the key with which an object names its group.
        static let group = "_tb_group"

        /// The name that the editor shows.
        static let name = "_tb_name"

        /// The number that others refer to.
        static let number = "_tb_id"

        /// The layer's place in the list.
        static let sortIndex = "_tb_layer_sort_index"

        /// `1` when the layer is hidden.
        static let hidden = "_tb_layer_hidden"

        /// `1` when the layer is locked.
        static let locked = "_tb_layer_locked"
    }

    /// A part of the map that can be hidden and locked.
    ///
    /// Every object is in exactly one.
    public struct Layer: Identifiable, Equatable, Sendable {
        /// The entity that stands for the layer: the world for the default layer.
        public let id: ObjectID

        /// The layer's name.
        public let name: String

        /// A Boolean value that indicates whether the layer isn't shown.
        public let isHidden: Bool

        /// A Boolean value that indicates whether the layer's objects can't be selected.
        public let isLocked: Bool
    }

    /// Objects that are selected and moved together.
    public struct Group: Identifiable, Equatable, Sendable {
        /// The entity that stands for the group.
        public let id: ObjectID

        /// The group's name.
        public let name: String

        /// The layer or the group that this group is in.
        public let parent: ObjectID
    }

    /// The layers in the order of the list, the default layer first.
    public var layers: [Layer] { MapOutline(self).layers }

    /// The groups in file order.
    public var groups: [Group] { MapOutline(self).groups }

    /// The layer or group that each entity is directly in.
    ///
    /// The layers themselves aren't there.
    public var parents: [ObjectID: ObjectID] { MapOutline(self).parents }

    /// Returns everything in a layer or a group, with what is in the groups inside it.
    ///
    /// - Parameter id: The layer or the group.
    /// - Returns: The entities, brushes and patches, without `id` itself.
    public func members(of id: ObjectID) -> Set<ObjectID> { members(of: Set([id])) }

    /// Returns everything in some layers and groups, with what is in the groups inside them.
    ///
    /// - Parameter ids: The layers and groups.
    /// - Returns: The entities, brushes and patches.
    func members(of ids: Set<ObjectID>) -> Set<ObjectID> { MapOutline(self).members(of: ids, in: self) }

    /// Returns the layer that an object is in.
    ///
    /// - Parameter id: An entity, a brush or a patch.
    /// - Returns: The layer, or `nil` when the object isn't in the map.
    public func layer(of id: ObjectID) -> ObjectID? {
        let entity = entities.first { $0.id == id || $0.primitives.contains { $0.id == id } }
        return entity.flatMap { MapOutline(self).layer(of: $0.id) }
    }

    /// Returns the layers that some objects are in.
    ///
    /// - Parameter ids: Entities, brushes and patches.
    /// - Returns: The layers in the order of ``layers``, each once.
    public func layers(holding ids: Set<ObjectID>) -> [Layer] {
        guard !ids.isEmpty else { return [] }
        let outline = MapOutline(self)
        let holders = entities.lazy.filter { entity in
            ids.contains(entity.id) || entity.primitives.contains { ids.contains($0.id) }
        }
        let found = Set(holders.map { outline.layer(of: $0.id) })
        return outline.layers.filter { found.contains($0.id) }
    }

    /// The objects in hidden and locked layers, which can't be selected.
    public var untouchableObjects: Set<ObjectID> {
        let closed = layers.filter { $0.isHidden || $0.isLocked }.map(\.id)
        guard !closed.isEmpty else { return [] }
        return members(of: Set(closed)).union(closed)
    }
}

/// Which layer or group each entity of a map is in.
struct MapOutline {
    /// The layers in the order of the list, the default layer first.
    private(set) var layers: [MapDocument.Layer] = []

    /// The groups in file order.
    private(set) var groups: [MapDocument.Group] = []

    /// The layer or group that each entity is in, except for the layers themselves.
    private(set) var parents: [MapDocument.ObjectID: MapDocument.ObjectID] = [:]

    /// The largest number that a layer or a group has.
    private(set) var largestNumber = 0

    /// Reads the outline of a map.
    ///
    /// - Parameter document: The map.
    init(_ document: MapDocument) {
        guard let world = document.world else { return }
        var numbered: [String: [String: MapDocument.ObjectID]] = [:]
        for entity in document.entities {
            guard let kind = entity.containerKind, let number = entity.value(forKey: MapDocument.LayerKey.number)
            else { continue }
            numbered[kind, default: [:]][number] = entity.id
            largestNumber = max(largestNumber, Int(number) ?? 0)
        }
        for entity in document.entities.dropFirst() where entity.containerKind != MapDocument.LayerKey.layer {
            let named = [MapDocument.LayerKey.group, MapDocument.LayerKey.layer].lazy.compactMap { key in
                entity.value(forKey: key).flatMap { numbered[key]?[$0] }
            }
            parents[entity.id] = named.first ?? world.id
        }
        breakCycles(world: world.id)
        layers = Self.layers(of: document, world: world)
        groups = document.entities.filter { $0.containerKind == MapDocument.LayerKey.group }.map { entity in
            MapDocument.Group(
                id: entity.id, name: entity.value(forKey: MapDocument.LayerKey.name) ?? "",
                parent: parents[entity.id] ?? world.id)
        }
    }

    /// Puts a group that is inside itself, which only a damaged map has, into the world.
    ///
    /// - Parameter world: The world.
    private mutating func breakCycles(world: MapDocument.ObjectID) {
        for start in parents.keys.sorted() {
            var seen: Set = [start]
            var place = start
            while let parent = parents[place] {
                guard seen.insert(parent).inserted else {
                    parents[place] = world
                    break
                }
                place = parent
            }
        }
    }

    /// Reads the layers of a map.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - world: The world, which is the default layer.
    /// - Returns: The layers, the default one first and the others in the order their numbers give.
    private static func layers(of document: MapDocument, world: MapDocument.Entity) -> [MapDocument.Layer] {
        let others = document.entities.dropFirst().filter { $0.containerKind == MapDocument.LayerKey.layer }
        let order = { (entity: MapDocument.Entity) in
            entity.value(forKey: MapDocument.LayerKey.sortIndex).flatMap { Int($0) } ?? .max
        }
        let sorted = others.enumerated().sorted { (order($0.element), $0.offset) < (order($1.element), $1.offset) }
        return ([world] + sorted.map(\.element)).map { entity in
            MapDocument.Layer(
                id: entity.id,
                name: entity.id == world.id
                    ? "Default Layer" : entity.value(forKey: MapDocument.LayerKey.name) ?? "",
                isHidden: entity.value(forKey: MapDocument.LayerKey.hidden) == "1",
                isLocked: entity.value(forKey: MapDocument.LayerKey.locked) == "1")
        }
    }

    /// Returns the layer that an entity is in.
    ///
    /// - Parameter id: The entity, which can be a layer itself.
    /// - Returns: The layer.
    func layer(of id: MapDocument.ObjectID) -> MapDocument.ObjectID {
        var place = id
        while let parent = parents[place] { place = parent }
        return place
    }

    /// Returns everything in some layers and groups, with what is in the groups inside them.
    ///
    /// - Parameters:
    ///   - ids: The layers and groups.
    ///   - document: The map.
    /// - Returns: The entities, brushes and patches, without `ids` themselves unless one is inside another.
    func members(
        of ids: Set<MapDocument.ObjectID>, in document: MapDocument
    ) -> Set<MapDocument.ObjectID> {
        var members: Set<MapDocument.ObjectID> = []
        for entity in document.entities {
            let isInside = isInside(entity.id, ids)
            if isInside { members.insert(entity.id) }
            if isInside || ids.contains(entity.id) { members.formUnion(entity.primitives.lazy.map(\.id)) }
        }
        return members
    }

    /// Returns `true` if an entity is somewhere inside one of some layers and groups; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - id: The entity.
    ///   - containers: The layers and groups.
    /// - Returns: `true` if one of them holds the entity or a group that does.
    func isInside(_ id: MapDocument.ObjectID, _ containers: Set<MapDocument.ObjectID>) -> Bool {
        var place = id
        while let parent = parents[place] {
            if containers.contains(parent) { return true }
            place = parent
        }
        return false
    }
}

extension MapDocument.Entity {
    /// A Boolean value that indicates whether the entity only holds others: a layer or a group.
    public var isContainer: Bool { containerKind != nil }

    /// The value of `_tb_type` when the entity is a layer or a group, or `nil`.
    var containerKind: String? {
        guard className == "func_group", let type = value(forKey: MapDocument.LayerKey.type),
            type == MapDocument.LayerKey.layer || type == MapDocument.LayerKey.group
        else { return nil }
        return type
    }
}
