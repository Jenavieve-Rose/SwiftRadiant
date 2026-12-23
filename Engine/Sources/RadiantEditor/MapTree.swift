// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
public import RadiantMap

/// The rows of a map's list: its layers, what is in them, and the brushes that belong to no entity.
///
/// Only rows whose parents are open are made, so a map of ten thousand brushes costs little while its layers are closed.
///
/// ```swift
/// let rows = MapTree.rows(of: session.document, open: [world.id], filter: "")
/// ```
public enum MapTree {
    /// What a row stands for.
    public enum Kind: Hashable, Sendable {
        /// A layer.
        case layer(isHidden: Bool, isLocked: Bool)

        /// A group.
        case group

        /// An entity without brushes.
        case point

        /// An entity made of brushes.
        case solid

        /// The brushes and patches of a layer or a group that belong to no other entity.
        case brushes

        /// One brush.
        case brush

        /// One patch.
        case patch

        /// A block that SwiftRadiant can't edit.
        case unknown
    }

    /// Which row it is.
    ///
    /// The row for loose brushes shares its object with the layer it is in.
    public struct RowID: Hashable, Sendable {
        /// The object.
        public let object: MapDocument.ObjectID

        /// Whether it is the row for the object's loose brushes.
        public let isBrushes: Bool

        /// Creates an identifier.
        ///
        /// - Parameters:
        ///   - object: The object.
        ///   - isBrushes: Whether it is the row for the object's loose brushes.
        public init(_ object: MapDocument.ObjectID, isBrushes: Bool = false) {
            self.object = object
            self.isBrushes = isBrushes
        }
    }

    /// One row.
    public struct Row: Identifiable, Equatable, Sendable {
        /// Which row it is.
        public let id: RowID

        /// What it stands for.
        public let kind: Kind

        /// Its text.
        public let title: String

        /// A second text, such as the name that other entities call it by, or an empty string.
        public var detail = ""

        /// How far it is indented, in steps.
        public let depth: Int

        /// The number of objects in it, or `nil` for a single object.
        public var count: Int?

        /// Whether its contents are shown, or `nil` when it has none.
        public var isOpen: Bool?
    }

    /// Returns the rows to show.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - open: The rows whose contents are shown.
    ///   - filter: What a row's texts must contain, in any case. With a filter, every match is shown with the layers and
    ///     groups it is in, whatever is open.
    /// - Returns: The rows from top to bottom.
    public static func rows(of document: MapDocument, open: Set<RowID>, filter: String = "") -> [Row] {
        var maker = TreeMaker(document, open: open, filter: filter.lowercased())
        for layer in document.layers {
            maker.add(
                container: layer.id, kind: .layer(isHidden: layer.isHidden, isLocked: layer.isLocked),
                title: layer.name.isEmpty ? "Unnamed Layer" : layer.name, depth: 0)
        }
        return maker.rows
    }

    /// Returns what is selected when a layer or a group is: its entities and its loose brushes, and the same of its groups.
    ///
    /// An entity made of brushes stands for them, and the groups themselves are left out.
    ///
    /// - Parameters:
    ///   - container: The layer or the group.
    ///   - document: The map.
    /// - Returns: The objects.
    public static func objects(
        in container: MapDocument.ObjectID, of document: MapDocument
    ) -> Set<MapDocument.ObjectID> {
        let members = document.members(of: container)
        var objects: Set<MapDocument.ObjectID> = []
        for entity in document.entities {
            if entity.id == document.world?.id || entity.isContainer {
                objects.formUnion(entity.primitives.lazy.map(\.id).filter(members.contains))
            } else if members.contains(entity.id) {
                objects.insert(entity.id)
            }
        }
        return objects
    }
}

/// Makes the rows of a map's list.
private struct TreeMaker {
    /// The rows so far.
    private(set) var rows: [MapTree.Row] = []

    /// The rows whose contents are shown.
    private let open: Set<MapTree.RowID>

    /// What a row must contain, in lower case.
    private let filter: String

    /// The entities by the layer or group that they are directly in.
    private var children: [MapDocument.ObjectID: [MapDocument.Entity]] = [:]

    /// The layers and groups themselves.
    private var containers: [MapDocument.ObjectID: MapDocument.Entity] = [:]

    /// Sorts a map's entities by where they are.
    ///
    /// - Parameters:
    ///   - document: The map.
    ///   - open: The rows whose contents are shown.
    ///   - filter: What a row must contain, in lower case.
    init(_ document: MapDocument, open: Set<MapTree.RowID>, filter: String) {
        self.open = open
        self.filter = filter
        let parents = document.parents
        for entity in document.entities {
            if let parent = parents[entity.id] { children[parent, default: []].append(entity) }
            if entity.isContainer || entity.id == document.world?.id { containers[entity.id] = entity }
        }
    }

    /// Adds a layer or a group with what is in it.
    ///
    /// - Parameters:
    ///   - id: The layer or the group.
    ///   - kind: Which of them it is.
    ///   - title: Its name.
    ///   - depth: How far it is indented.
    /// - Returns: The number of objects in it, with those in its groups.
    @discardableResult
    mutating func add(container id: MapDocument.ObjectID, kind: MapTree.Kind, title: String, depth: Int) -> Int {
        let row = MapTree.RowID(id)
        let position = rows.count
        let isOpen = open.contains(row) || !filter.isEmpty
        rows.append(MapTree.Row(id: row, kind: kind, title: title, depth: depth, isOpen: isOpen))
        var count = 0
        for entity in children[id] ?? [] where entity.isContainer {
            let name = entity.value(forKey: "_tb_name") ?? ""
            count += add(
                container: entity.id, kind: .group, title: name.isEmpty ? "Unnamed Group" : name, depth: depth + 1)
        }
        for entity in children[id] ?? [] where !entity.isContainer {
            count += 1
            add(entity, depth: depth + 1)
        }
        count += addBrushes(of: id, depth: depth + 1)
        rows[position].count = count
        let hasMatch = rows.count > position + 1 || matches(title)
        if !isOpen {
            rows.removeSubrange((position + 1)...)
            if count == 0 { rows[position].isOpen = nil }
        } else if !filter.isEmpty, !hasMatch {
            rows.removeSubrange(position...)
        } else if rows.count == position + 1 {
            rows[position].isOpen = nil
        }
        return count
    }

    /// Adds an entity.
    ///
    /// - Parameters:
    ///   - entity: The entity.
    ///   - depth: How far it is indented.
    private mutating func add(_ entity: MapDocument.Entity, depth: Int) {
        let name = entity.value(forKey: "targetname") ?? ""
        guard matches(entity.className) || matches(name) else { return }
        rows.append(
            MapTree.Row(
                id: MapTree.RowID(entity.id), kind: entity.primitives.isEmpty ? .point : .solid,
                title: entity.className.isEmpty ? "Unnamed Entity" : entity.className, detail: name, depth: depth))
    }

    /// Adds the row for a layer's or a group's loose brushes, with the brushes when it is open.
    ///
    /// - Parameters:
    ///   - id: The layer or the group.
    ///   - depth: How far the row is indented.
    /// - Returns: The number of brushes.
    private mutating func addBrushes(of id: MapDocument.ObjectID, depth: Int) -> Int {
        guard let primitives = containers[id]?.primitives, !primitives.isEmpty else { return 0 }
        guard filter.isEmpty else { return primitives.count }
        let row = MapTree.RowID(id, isBrushes: true)
        let isOpen = open.contains(row)
        rows.append(
            MapTree.Row(
                id: row, kind: .brushes, title: "Brushes", depth: depth, count: primitives.count, isOpen: isOpen))
        guard isOpen else { return primitives.count }
        for primitive in primitives {
            let (kind, title): (MapTree.Kind, String) =
                switch primitive {
                case .brush: (.brush, "Brush")
                case .patch: (.patch, "Patch")
                case .unknown: (.unknown, "Other Object")
                }
            rows.append(MapTree.Row(id: MapTree.RowID(primitive.id), kind: kind, title: title, depth: depth + 1))
        }
        return primitives.count
    }

    /// Returns `true` if a text has what is looked for; otherwise, `false`.
    ///
    /// - Parameter text: The text.
    /// - Returns: `true` if it contains the filter, or there is none.
    private func matches(_ text: String) -> Bool { filter.isEmpty || text.lowercased().contains(filter) }
}
