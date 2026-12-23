// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LoadMapFile and ParseMapEntity, id's q3map/map.c, and MAX_MAP_ENTITIES, id's common/qfiles.h

public import RadiantFoundation

/// A `.map` file as its author saved it: entities with their keys, brushes and patches, in file order.
///
/// It is what the map compiler reads before it does anything with the map (`LoadMapFile`, `q3map/map.c`).
/// Nothing is merged, moved or dropped: `func_group` entities, origin brushes and comments' brush numbers
/// are the compile's business (C.2). Comments are not kept.
///
/// ```swift
/// let document = try MapDocument(bytes: Array(text.utf8), file: "maps/box.map")
/// print(document.entities.first?.value(forKey: "classname") ?? "")  // worldspawn
/// ```
public struct MapDocument: Hashable, Sendable {
    /// The largest number of entities a map may hold (`MAX_MAP_ENTITIES`, `common/qfiles.h`).
    public static let maximumEntityCount = 0x800

    /// The map's entities in file order; the first is the world.
    public var entities: [MapEntity]

    /// Creates a document from its entities.
    ///
    /// - Parameter entities: The entities in file order.
    public init(entities: [MapEntity]) {
        self.entities = entities
    }

    /// Reads a `.map` file.
    ///
    /// - Parameters:
    ///   - bytes: The file's text.
    ///   - file: The file's name, which errors carry.
    /// - Throws: ``MalformedDataError`` with the line where the text stops making sense.
    public init(bytes: [UInt8], file: String) throws(MalformedDataError) {
        var reader = MapReader(tokenizer: MapTokenizer(bytes: bytes, file: file))
        self = try reader.readDocument()
    }

    /// The number of brushes in every entity together.
    public var brushCount: Int { entities.reduce(0) { $0 + $1.brushes.count } }

    /// The number of patches in every entity together.
    public var patchCount: Int { entities.reduce(0) { $0 + $1.patches.count } }
}

/// One entity of a map: its keys and the brushes and patches it owns.
public struct MapEntity: Hashable, Sendable {
    /// The entity's keys and values in file order.
    ///
    /// A key may appear more than once.
    public var pairs: [MapKeyValue]

    /// The entity's brushes and patches in file order.
    public var primitives: [MapPrimitive]

    /// Creates an entity.
    ///
    /// - Parameters:
    ///   - pairs: The keys and values in file order.
    ///   - primitives: The brushes and patches in file order.
    public init(pairs: [MapKeyValue] = [], primitives: [MapPrimitive] = []) {
        self.pairs = pairs
        self.primitives = primitives
    }

    /// Returns the value of a key, or `nil` when the entity lacks it (`ValueForKey`, `q3map/map.c`).
    ///
    /// id's entities keep their pairs newest first, so a repeated key reads as its last value in the file.
    ///
    /// - Parameter key: The key, compared exactly.
    /// - Returns: The key's last value in file order.
    public func value(forKey key: String) -> String? {
        pairs.last { $0.key == key }?.value
    }

    /// The entity's brushes in file order.
    public var brushes: [MapBrush] {
        primitives.compactMap { if case .brush(let brush) = $0 { brush } else { nil } }
    }

    /// The entity's patches in file order.
    public var patches: [MapPatch] {
        primitives.compactMap { if case .patch(let patch) = $0 { patch } else { nil } }
    }
}

/// A key and its value, as an entity line holds them (`epair_t`).
public struct MapKeyValue: Hashable, Sendable {
    /// The longest key, in bytes, plus one (`MAX_KEY`, `common/qfiles.h`).
    public static let keyLimit = 32

    /// The longest value, in bytes, plus one (`MAX_VALUE`, `common/qfiles.h`).
    public static let valueLimit = 1024

    /// The key, without trailing whitespace.
    public var key: String

    /// The value, without trailing whitespace.
    public var value: String

    /// Creates a pair.
    ///
    /// - Parameters:
    ///   - key: The key.
    ///   - value: The value.
    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}

/// A brush or a patch: the two kinds of geometry a map entity holds.
public enum MapPrimitive: Hashable, Sendable {
    /// A convex solid bounded by planes.
    case brush(MapBrush)

    /// A curved surface of quadratic Bézier patches (`patchDef2`).
    case patch(MapPatch)
}
