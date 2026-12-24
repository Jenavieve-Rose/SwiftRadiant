// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ConnectEntities and UniqueTargetName, id's q3radiant/MAP.CPP and ENTITY.CPP; SetKeyValuePairs and
// SetSpawnFlags, id's q3radiant/WIN_ENT.CPP
public import RadiantEntities
public import RadiantGeometry
public import RadiantMap

/// Commands for entities: their keys and flags, what they act on, and brushes that become one.
extension EditorTools {
    // MARK: Keys and flags

    /// Sets a key of some entities, or takes it away.
    ///
    /// - Parameters:
    ///   - key: The key. An entity that spells it in another case keeps its spelling.
    ///   - value: The value, or `nil` to take the key away.
    ///   - ids: The entities, which can be the world.
    /// - Throws: ``MapEditError/unwritableText(_:)`` for text that a map can't hold. Nothing is changed then.
    public func setKey(
        _ key: String, to value: String?, of ids: Set<MapDocument.ObjectID>
    ) throws(MapEditError) {
        try change(ids, named: value == nil ? "Remove Key" : "Change Key") { entity throws(MapEditError) in
            try entity.setValue(value, forKey: entity.spelling(of: key) ?? key)
        }
    }

    /// Turns a flag of some entities on or off.
    ///
    /// Their other flags stay.
    ///
    /// - Parameters:
    ///   - bit: The flag's bit, 0 for the lowest.
    ///   - isOn: Whether it is turned on.
    ///   - ids: The entities.
    public func setSpawnFlag(_ bit: Int, isOn: Bool, of ids: Set<MapDocument.ObjectID>) {
        guard (0..<32).contains(bit) else { return }
        // A number can always be written.
        try? change(ids, named: "Change Flag") { entity throws(MapEditError) in
            let mask = UInt32(1) << UInt32(bit)
            let old = entity.spawnFlags
            let new = isOn ? old | mask : old & ~mask
            guard new != old else { return }
            let key = entity.spelling(of: "spawnflags") ?? "spawnflags"
            try entity.setValue(new == 0 ? nil : "\(Int32(bitPattern: new))", forKey: key)
        }
    }

    /// Changes the keys of entities in one undo step, or in none when nothing changes.
    ///
    /// - Parameters:
    ///   - ids: The entities.
    ///   - name: The change's name.
    ///   - change: Changes an entity.
    /// - Throws: What `change` throws.
    private func change(
        _ ids: Set<MapDocument.ObjectID>, named name: String,
        _ change: (inout MapDocument.Entity) throws(MapEditError) -> Void
    ) throws(MapEditError) {
        cancel()
        var isChanged = false
        for entity in session.document.entities where ids.contains(entity.id) {
            var changed = entity
            try change(&changed)
            if changed.pairs != entity.pairs { isChanged = true }
        }
        guard isChanged else { return }
        try session.edit(name) { document throws(MapEditError) in try document.updateEntities(ids, change) }
    }

    // MARK: Targets

    /// The entities that are selected, without layers and groups.
    private var selectedEntities: Set<MapDocument.ObjectID> {
        let (document, selection) = (session.settledDocument, session.settledSelection)
        guard !selection.isEmpty else { return [] }
        let world = document.world?.id
        return Set(
            document.entities.lazy.filter { selection.contains($0.id) && !$0.isContainer && $0.id != world }.map(\.id))
    }

    /// Whether an entity is selected, which can act on another.
    public var canConnect: Bool { !selectedEntities.isEmpty }

    /// Whether a click on an entity connects what is selected to it.
    public var isConnecting: Bool { connectingKey != nil }

    /// Waits for a click on the entity that the selected ones are to act on.
    ///
    /// - Parameter key: The key that gets its name.
    public func beginConnecting(key: String = "target") {
        cancel()
        if canConnect { connectingKey = key }
    }

    /// Makes the selected entities act on another one, which gets a name of its own if it has none.
    ///
    /// - Parameter target: The other entity, or `nil` when the click found none, and the wait goes on.
    public func connect(to target: MapDocument.ObjectID?) {
        guard let key = connectingKey, let target else { return }
        let sources = selectedEntities.subtracting([target])
        let document = session.document
        guard !sources.isEmpty, target != document.world?.id,
            let entity = document.entities.first(where: { $0.id == target }), !entity.isContainer
        else { return }
        connectingKey = nil
        let own = entity.spelling(of: "targetname").flatMap(entity.value(forKey:)) ?? ""
        let name = own.isEmpty ? document.freeTargetName : own
        try? session.edit("Connect to Target") { document throws(MapEditError) in
            if own.isEmpty {
                try document.updateEntities([target]) { entity throws(MapEditError) in
                    try entity.setValue(name, forKey: entity.spelling(of: "targetname") ?? "targetname")
                }
            }
            try document.updateEntities(sources) { entity throws(MapEditError) in
                try entity.setValue(name, forKey: entity.spelling(of: key) ?? key)
            }
        }
    }

    /// Selects the entities that the selected ones act on.
    ///
    /// Without any, the selection stays.
    public func selectTargets() {
        let sources = selectedEntities
        let targets = session.document.links(of: sources).filter { sources.contains($0.from) }.map(\.to)
        if !targets.isEmpty { session.selection = Set(targets) }
    }

    // MARK: Making entities

    /// Whether brushes or patches are selected that belong to no entity.
    public var canMakeEntity: Bool { !looseBodies.isEmpty }

    /// The selected brushes and patches that belong to no entity.
    private var looseBodies: Set<MapDocument.ObjectID> {
        guard !session.settledSelection.isEmpty else { return [] }
        let document = session.settledDocument
        let chosen = document.bodies(of: session.settledSelection).primitives
        let loose = document.entities.lazy.filter { $0.id == document.world?.id || $0.isContainer }
        return Set(loose.flatMap(\.primitives).map(\.id).filter(chosen.contains))
    }

    /// Makes an entity of the selected brushes, and selects it.
    ///
    /// - Parameter kind: The entity's class.
    public func makeEntity(_ kind: EntityClass) {
        cancel()
        let bodies = looseBodies
        guard !bodies.isEmpty else { return }
        add("Make \(kind.name)", kind) { document throws(MapEditError) in
            try document.addEntity(pairs: kind.firstPairs(), owning: bodies)
        }
    }

    /// Adds an entity without brushes, and selects it.
    ///
    /// It moves onto the grid, and on a wall or a floor it stands with its box against it.
    ///
    /// - Parameters:
    ///   - kind: The entity's class.
    ///   - place: Where it stands.
    ///   - normal: The direction that the wall at the place faces, or `nil` for a place without one.
    ///   - box: The entity's box around its place.
    ///   - grid: The grid's step.
    ///   - model: The model it shows, or `nil` for the one that belongs to the class.
    ///   - keys: More keys that it begins with.
    public func addEntity(
        _ kind: EntityClass, at place: MapPoint, against normal: SIMD3<Double>? = nil, box: MapBox = .empty,
        grid: Int, model: String? = nil, keys: [MapDocument.Pair] = []
    ) {
        cancel()
        let step = Double(max(1, grid))
        var origin = (place / step).rounded(.toNearestOrAwayFromZero) * step
        if let normal, !box.isEmpty, let axis = (0..<3).max(by: { abs(normal[$0]) < abs(normal[$1]) }) {
            // The grid would sink it into the wall or lift it off.
            origin[axis] =
                normal[axis] > 0
                ? (place[axis] - box.minimum[axis]).rounded(.up) : (place[axis] - box.maximum[axis]).rounded(.down)
        }
        let words = (0..<3).map { "\(Int(origin[$0].clamped(to: -1e9...1e9)))" }
        var pairs = kind.firstPairs(model: model) + keys
        pairs.append(.init(key: "origin", value: words.joined(separator: " ")))
        add("Add \(kind.name)", kind) { document throws(MapEditError) in
            let group = try groupForNew(in: &document)
            let entity = try document.addEntity(.init(pairs: pairs))
            if let group { try document.put([entity], in: group) }
            return entity
        }
    }

    /// Whether an entity with brushes is selected.
    public var canReturnToWorld: Bool {
        let entities = selectedEntities
        guard !entities.isEmpty else { return false }
        return session.settledDocument.entities.contains { entities.contains($0.id) && !$0.primitives.isEmpty }
    }

    /// Takes the brushes of the selected entities out of them, and selects the brushes.
    public func returnToWorld() {
        cancel()
        guard canReturnToWorld else { return }
        let entities = selectedEntities
        var released: Set<MapDocument.ObjectID> = []
        let selection = session.selection
        try? session.edit("Return to World") { document throws(MapEditError) in
            released = try document.releasePrimitives(of: entities)
        }
        session.selection = selection.union(released)
    }

    /// Adds an entity in one undo step and selects it.
    ///
    /// - Parameters:
    ///   - name: The change's name.
    ///   - kind: The entity's class, which was used last then.
    ///   - change: Adds the entity and returns it.
    private func add(
        _ name: String, _ kind: EntityClass, _ change: (inout MapDocument) throws(MapEditError) -> MapDocument.ObjectID
    ) {
        var added: MapDocument.ObjectID?
        try? session.edit(name) { document throws(MapEditError) in added = try change(&document) }
        guard let added else { return }
        session.selection = [added]
        recentEntities.removeAll { $0 == kind.name }
        recentEntities.insert(kind.name, at: 0)
        if recentEntities.count > Self.recentLimit { recentEntities.removeLast() }
    }
}

extension EntityClass {
    /// Returns the keys of a new entity: its class, its model, and the flags that are on by default.
    ///
    /// - Parameter model: The model, or `nil` for the one that belongs to the class.
    /// - Returns: The keys.
    public func firstPairs(model: String? = nil) -> [MapDocument.Pair] {
        let bits = flags.reduce(UInt32(0)) { $1.isOnByDefault ? $0 | 1 << UInt32($1.bit) : $0 }
        var pairs = [MapDocument.Pair(key: "classname", value: name)]
        if let model = model ?? ownModel { pairs.append(.init(key: "model", value: model)) }
        if bits != 0 { pairs.append(.init(key: "spawnflags", value: "\(Int32(bitPattern: bits))")) }
        return pairs
    }
}

extension MapDocument {
    /// The first name of the kind `t1` that no entity has or acts on.
    fileprivate var freeTargetName: String {
        let used = Set(entities.lazy.flatMap(\.pairs).map { $0.value.lowercased() })
        return (1...).lazy.map { "t\($0)" }.first { !used.contains($0) } ?? "t"
    }
}

extension Double {
    /// Returns the number, or the nearest one in a range.
    ///
    /// - Parameter range: The range.
    /// - Returns: The number in the range.
    func clamped(to range: ClosedRange<Double>) -> Double {
        isNaN ? 0 : min(max(self, range.lowerBound), range.upperBound)
    }
}
