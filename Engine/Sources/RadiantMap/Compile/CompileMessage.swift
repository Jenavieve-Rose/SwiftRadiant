// SPDX-License-Identifier: GPL-2.0-or-later

/// Something a compiler has to say about a map, with what it is about.
public struct CompileMessage: Equatable, Sendable {
    /// What the compiler has to say.
    public let text: String

    /// The entity it is about, by its place in the map's file, or `nil` when it is about the whole map.
    public let entity: Int?

    /// The brush or curve it is about, by its place in the entity, or `nil` when it is about the whole entity.
    public let primitive: Int?

    /// Creates a message.
    ///
    /// - Parameters:
    ///   - text: What the compiler has to say.
    ///   - entity: The entity's place in the map's file.
    ///   - primitive: The brush's or curve's place in the entity.
    public init(_ text: String, entity: Int? = nil, primitive: Int? = nil) {
        (self.text, self.entity, self.primitive) = (text, entity, primitive)
    }
}
