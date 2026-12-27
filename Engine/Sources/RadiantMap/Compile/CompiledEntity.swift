// SPDX-License-Identifier: GPL-2.0-or-later

/// An entity as a compiler wrote it into the game's map.
///
/// A compiler leaves layers and groups out, turns the order of the keys round, and adds keys of its own, such as the
/// `model` of an entity with brushes. This says which entity of the map's file each written one was.
public struct CompiledEntity: Equatable, Sendable {
    /// The entity's place in the map's file, where the world is 0.
    public let source: Int

    /// The keys and values as the game reads them.
    public let pairs: [MapKeyValue]

    /// Creates the record of a written entity.
    ///
    /// - Parameters:
    ///   - source: The entity's place in the map's file.
    ///   - pairs: The keys and values as the game reads them.
    public init(source: Int, pairs: [MapKeyValue]) { (self.source, self.pairs) = (source, pairs) }
}
