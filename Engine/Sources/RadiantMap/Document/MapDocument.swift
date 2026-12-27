// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
public import RadiantFoundation

/// A map that is being edited.
///
/// It is a value: an edit makes a new version, and the versions share everything that didn't change, so keeping
/// them all for undo is cheap. Every object keeps its text from the file. ``bytes`` puts those texts together
/// again and writes new text only for what changed, so a map nobody touched is saved byte for byte.
///
/// The compiler reads ``MapSource`` instead, from the bytes this type would save.
///
/// ```swift
/// var document = try MapDocument(bytes: bytes, file: "start.map", dialect: profile.map)
/// try document.updateEntities([light.id]) { entity throws(MapEditError) in
///     try entity.setValue("300", forKey: "light")
/// }
/// try Data(document.bytes).write(to: url)
/// ```
public struct MapDocument: Sendable {
    /// Names an entity, a brush, a patch or an unknown block for as long as the map is open.
    ///
    /// An object keeps its identifier through edits, undo and redo. It isn't saved.
    public struct ObjectID: Hashable, Comparable, Sendable, CustomStringConvertible {
        /// The number, which grows with each new object.
        ///
        /// It is 0 for an object that isn't in a map yet.
        let number: Int

        /// The identifier of an object that isn't in a map yet.
        static let none = ObjectID(number: 0)

        /// The number as text, which a running game knows a new entity by.
        public var description: String { "\(number)" }

        /// Returns `true` if the first object was made before the second; otherwise, `false`.
        ///
        /// - Parameters:
        ///   - first: An identifier.
        ///   - second: Another identifier.
        /// - Returns: `true` if the first is older.
        public static func < (first: ObjectID, second: ObjectID) -> Bool { first.number < second.number }
    }

    /// What the map's game accepts in a file.
    public let dialect: MapDialect

    /// How the file's faces say where their textures lie, which new faces must follow.
    public let format: MapFormat

    /// The entities in file order.
    ///
    /// The first is the world.
    public internal(set) var entities: SharedList<Entity>

    /// What follows the last entity in the file.
    let end: ArraySlice<UInt8>

    /// The file's line break.
    let lineBreak: String

    /// The number for the next new object.
    private(set) var nextNumber: Int

    /// Creates an empty map: a world without brushes.
    ///
    /// - Parameters:
    ///   - dialect: What the map's game accepts.
    ///   - format: The format, or `nil` for the one the dialect prefers.
    public init(dialect: MapDialect, format: MapFormat? = nil) {
        self.dialect = dialect
        self.format = format ?? dialect.formats.first ?? .standard
        lineBreak = "\n"
        end = [UInt8(ascii: "\n")]
        var pairs = [Pair(key: "classname", value: "worldspawn")]
        // Tools tell the format from this key; id's own formats have none.
        if self.format == .valve { pairs.append(Pair(key: "mapversion", value: "220")) }
        entities = SharedList(CollectionOfOne(Entity(id: ObjectID(number: 1), pairs: pairs, primitives: SharedList())))
        nextNumber = 2
    }

    /// Reads a map.
    ///
    /// - Parameters:
    ///   - bytes: The file.
    ///   - file: The file's name, which errors carry.
    ///   - dialect: What the map's game accepts.
    /// - Throws: ``MalformedDataError`` with the line where the text stops making sense.
    public init(bytes: [UInt8], file: String, dialect: MapDialect) throws(MalformedDataError) {
        var reader = MapDocumentReader(bytes: bytes, file: file, dialect: dialect)
        entities = try reader.readEntities()
        self.dialect = dialect
        format = reader.format ?? dialect.formats.first ?? .standard
        end = bytes[reader.end...]
        nextNumber = reader.nextNumber
        let firstBreak = bytes.firstIndex(of: UInt8(ascii: "\n")) ?? 0
        lineBreak = firstBreak > 0 && bytes[firstBreak - 1] == UInt8(ascii: "\r") ? "\r\n" : "\n"
    }

    /// The first entity, whose brushes are the map's fixed structure.
    public var world: Entity? { entities.first }

    /// Returns a new identifier.
    mutating func makeID() -> ObjectID {
        defer { nextNumber += 1 }
        return ObjectID(number: nextNumber)
    }

    /// Makes sure that new objects get other identifiers than those of another version of the map.
    ///
    /// After an undo, the objects of the undone version could otherwise share theirs with new ones.
    ///
    /// - Parameter other: The other version.
    public mutating func avoidIDs(of other: MapDocument) {
        nextNumber = max(nextNumber, other.nextNumber)
    }
}
