import RadiantFoundation
// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// The shape of everything in a map, kept in step with it.
///
/// ``update(to:look:)`` works out only what changed since the last version of the map, on several processors.
///
/// ```swift
/// var shapes = MapShapes()
/// var change = await shapes.update(to: document) { looks.look(of: $0) }
/// ```
public struct MapShapes: Sendable {
    /// What an object looks like.
    public enum Outline: Equatable, Sendable {
        /// A solid.
        case brush(BrushShape)

        /// A curved surface.
        case patch(PatchShape)

        /// An entity without brushes, shown as a box or a model.
        case entity(EntityLook)
    }

    /// An object of the map and its shape.
    public struct Shape: Identifiable, Sendable {
        /// The object.
        public let id: MapDocument.ObjectID

        /// The entity it belongs to, which is itself for an entity.
        public let owner: MapDocument.ObjectID

        /// What it looks like.
        public let outline: Outline

        /// What the shape was made from, to see whether it changed.
        fileprivate let source: Source

        /// The box around the shape.
        public var box: MapBox {
            switch outline {
            case .brush(let brush): brush.box
            case .patch(let patch): patch.box
            case .entity(let look): look.box
            }
        }

        /// The faces of the map's brush, or an empty list.
        public var faces: [MapDocument.Face] { if case .brush(let brush) = source { brush.faces } else { [] } }

        /// The map's patch, or `nil`.
        public var patch: MapPatch? { if case .patch(let patch) = source { patch } else { nil } }

        /// Whether it is a brush or a patch, which have textures of their own.
        public var hasTexture: Bool { if case .entity = source { false } else { true } }

        /// The model of an entity, or `nil`.
        public var model: PlacedModel? { if case .entity(let look) = source { look.model } else { nil } }
    }

    /// The part of the map that a shape was made from.
    fileprivate enum Source: Sendable {
        /// A brush.
        case brush(MapDocument.Brush)

        /// A patch.
        case patch(MapPatch)

        /// How an entity is shown.
        case entity(EntityLook)

        /// Returns `true` if both are certainly the same; otherwise, `false`.
        ///
        /// Two versions of a map share what didn't change, so comparing where the lists are kept is enough. A list
        /// that was written anew with the same content counts as changed.
        ///
        /// - Parameter other: The other source.
        /// - Returns: `true` if nothing changed.
        func isShared(with other: Source) -> Bool {
            switch (self, other) {
            case (.brush(let first), .brush(let second)): first.faces.isTriviallyIdentical(to: second.faces)
            case (.patch(let first), .patch(let second)):
                first.columns.isTriviallyIdentical(to: second.columns) && first.texture == second.texture
                    && first.width == second.width && first.height == second.height
            case (.entity(let first), .entity(let second)): first == second
            default: false
            }
        }
    }

    /// What an update did.
    public struct Change: Equatable, Sendable {
        /// The objects with a new shape, in the map's order.
        public var changed: [MapDocument.ObjectID] = []

        /// The objects that are gone.
        public var removed: Set<MapDocument.ObjectID> = []

        /// Whether objects came, went, or changed places or owners.
        public var hasOtherObjects = false

        /// A Boolean value that indicates whether everything is as it was.
        public var isEmpty: Bool { changed.isEmpty && removed.isEmpty }
    }

    /// The shapes by object.
    public private(set) var shapes: [MapDocument.ObjectID: Shape] = [:]

    /// The objects with a shape, in the map's order.
    public private(set) var order: [MapDocument.ObjectID] = []

    /// Creates the shapes of an empty map.
    public init() {}

    /// The shape of an object, or `nil` when it has none.
    ///
    /// - Parameter id: The object.
    public subscript(id: MapDocument.ObjectID) -> Shape? { shapes[id] }

    /// The box around the whole map.
    public var box: MapBox {
        shapes.values.reduce(into: .empty) { box, shape in
            if !shape.box.isEmpty { box.insert(shape.box) }
        }
    }

    /// Follows the map to another version.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - look: Returns how an entity without brushes is shown. It is asked again on every call, so a model that has
    ///     been loaded since then shows up.
    /// - Returns: The objects whose shape changed.
    @concurrent
    public mutating func update(
        to document: MapDocument, look: @Sendable (MapDocument.Entity) -> EntityLook
    ) async -> Change {
        var change = Change()
        var jobs: [Job] = []
        var order: [MapDocument.ObjectID] = []
        order.reserveCapacity(self.order.count)
        for job in Self.jobs(in: document, look: look) {
            order.append(job.id)
            if let old = shapes[job.id] {
                if old.owner != job.owner {
                    change.hasOtherObjects = true
                } else if old.source.isShared(with: job.source) {
                    continue
                }
            }
            jobs.append(job)
        }
        let dialect = document.dialect
        let ranges = ParallelStage.ranges(count: jobs.count, size: 64).map { jobs[$0] }
        let made = await ParallelStage.map(ranges, isParallel: true) { part in
            part.map { $0.shape(dialect: dialect) }
        }
        change.changed = jobs.map(\.id)
        for shape in made.joined() { shapes[shape.id] = shape }
        if order != self.order {
            change.hasOtherObjects = true
            change.removed = Set(shapes.keys).subtracting(order)
            for id in change.removed { shapes[id] = nil }
            self.order = order
        }
        return change
    }

    /// A shape to work out.
    private struct Job: Sendable {
        /// The object.
        let id: MapDocument.ObjectID

        /// The entity it belongs to.
        let owner: MapDocument.ObjectID

        /// What to make the shape from.
        let source: Source

        /// Works out the shape.
        ///
        /// - Parameter dialect: How the map's game reads the numbers of a face.
        /// - Returns: The shape.
        func shape(dialect: MapDialect) -> Shape {
            let outline: Outline =
                switch source {
                case .brush(let brush): .brush(BrushShape(brush, dialect: dialect))
                case .patch(let patch): .patch(PatchShape(patch))
                case .entity(let look): .entity(look)
                }
            return Shape(id: id, owner: owner, outline: outline, source: source)
        }
    }

    /// Works out the box around a few objects, without the shapes of the rest of the map.
    ///
    /// - Parameters:
    ///   - ids: The objects. An entity stands for its brushes.
    ///   - document: The map.
    ///   - look: Returns how an entity without brushes is shown.
    /// - Returns: The box, or an empty one when none has a shape.
    public static func box(
        of ids: Set<MapDocument.ObjectID>, in document: MapDocument, look: (MapDocument.Entity) -> EntityLook
    ) -> MapBox {
        jobs(in: document, only: ids, look: look).reduce(into: .empty) { box, job in
            let part = job.shape(dialect: document.dialect).box
            if !part.isEmpty { box.insert(part) }
        }
    }

    /// Lists what has a shape in a map.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - ids: The objects to list, or `nil` for all. An entity stands for its brushes.
    ///   - look: Returns how an entity without brushes is shown.
    /// - Returns: The objects in the map's order.
    private static func jobs(
        in document: MapDocument, only ids: Set<MapDocument.ObjectID>? = nil,
        look: (MapDocument.Entity) -> EntityLook
    ) -> [Job] {
        var jobs: [Job] = []
        for (position, entity) in document.entities.enumerated() {
            let isWhole = ids?.contains(entity.id) ?? true
            if !isWhole, let ids, !entity.primitives.contains(where: { ids.contains($0.id) }) { continue }
            if entity.primitives.isEmpty, position > 0, !entity.isContainer {
                jobs.append(Job(id: entity.id, owner: entity.id, source: .entity(look(entity))))
            }
            for primitive in entity.primitives where isWhole || ids?.contains(primitive.id) == true {
                switch primitive {
                case .brush(let brush): jobs.append(Job(id: brush.id, owner: entity.id, source: .brush(brush)))
                case .patch(let patch): jobs.append(Job(id: patch.id, owner: entity.id, source: .patch(patch.shape)))
                case .unknown: break
                }
            }
        }
        return jobs
    }
}
