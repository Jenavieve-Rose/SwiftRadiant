// SPDX-License-Identifier: GPL-2.0-or-later

extension MapDocument {
    /// An entity of the map: its keys, and the brushes and patches it owns.
    public struct Entity: Identifiable, Sendable {
        /// The entity's name while the map is open.
        public internal(set) var id: ObjectID

        /// The keys and values in file order.
        ///
        /// A key may appear more than once.
        public internal(set) var pairs: [Pair]

        /// The brushes, patches and unknown blocks in file order.
        public internal(set) var primitives: SharedList<Primitive>

        /// The opening brace's text, or `nil` for a new entity.
        var opening: MapText?

        /// The closing brace's text, or `nil` for a new entity.
        var closing: MapText?

        /// Creates an entity that isn't in a map yet.
        ///
        /// - Parameters:
        ///   - pairs: The keys and values.
        ///   - primitives: The brushes and patches.
        public init(pairs: [Pair], primitives: [Primitive] = []) {
            self.init(id: .none, pairs: pairs, primitives: SharedList(primitives))
        }

        /// Creates an entity.
        ///
        /// - Parameters:
        ///   - id: The entity's identifier.
        ///   - pairs: The keys and values.
        ///   - primitives: The brushes and patches.
        ///   - opening: The opening brace's text.
        ///   - closing: The closing brace's text.
        init(
            id: ObjectID, pairs: [Pair], primitives: SharedList<Primitive>, opening: MapText? = nil,
            closing: MapText? = nil
        ) {
            self.id = id
            self.pairs = pairs
            self.primitives = primitives
            self.opening = opening
            self.closing = closing
        }

        /// The kind of entity (`classname`), or an empty text when it doesn't say.
        public var className: String { value(forKey: "classname") ?? "" }

        /// The brushes in file order, without patches and unknown blocks.
        public var brushes: [Brush] {
            primitives.compactMap { primitive in
                if case .brush(let brush) = primitive { brush } else { nil }
            }
        }

        /// Returns a key's value.
        ///
        /// The compilers take the last one when a key appears twice (`ValueForKey`, `q3map/map.c`), so this does too.
        ///
        /// - Parameter key: The key, compared exactly.
        /// - Returns: The value, or `nil` when the entity lacks the key.
        public func value(forKey key: String) -> String? {
            pairs.last { $0.key == key }?.value
        }
    }

    /// A key of an entity and its value.
    public struct Pair: Equatable, Sendable {
        /// The key.
        public let key: String

        /// The value.
        public internal(set) var value: String {
            didSet { if value != oldValue { state.invalidate() } }
        }

        /// The pair's text.
        var state = MapTextState.new

        /// The number of brushes and patches before the pair in the file, which is almost always 0.
        var primitivesBefore = 0

        /// Creates a pair.
        ///
        /// - Parameters:
        ///   - key: The key.
        ///   - value: The value.
        public init(key: String, value: String) {
            self.key = key
            self.value = value
        }

        /// Returns `true` if two pairs have the same key and value; otherwise, `false`.
        ///
        /// - Parameters:
        ///   - first: A pair.
        ///   - second: Another pair.
        /// - Returns: `true` if they are equal.
        public static func == (first: Pair, second: Pair) -> Bool {
            first.key == second.key && first.value == second.value
        }
    }
}
