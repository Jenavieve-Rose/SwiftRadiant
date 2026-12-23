// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantFoundation

/// A kind of entity a mapper can place, as its game describes it.
///
/// The readers make them from `QUAKED` comments and `.fgd` files. The editor draws the entity by its ``shape`` and
/// ``color``, offers its ``keys`` and ``flags`` in the inspector, and shows ``help``.
///
/// ```swift
/// if let light = catalog["light"] { print(light.help) }
/// ```
public struct EntityClass: Equatable, Sendable {
    /// What an entity is made of.
    public enum Shape: Equatable, Sendable {
        /// The brushes and patches it holds.
        case brush

        /// A point, drawn as a box around it.
        case point(Bounds)
    }

    /// The name in the entity's `classname` key.
    public var name: String

    /// What the entity is made of.
    public var shape: Shape

    /// The colour to draw it in, as red, green and blue from 0 to 1, or `nil` when the description gives none.
    public var color: SIMD3<Float>?

    /// What the entity is for, in the description's own words, which can have several lines.
    public var help: String

    /// The keys the description names, in its order.
    public var keys: [EntityKey] = []

    /// The spawn flags, the lowest bit first.
    public var flags: [EntityFlag] = []

    /// The models to show in its place, in the description's order; see ``model(spawnFlags:)``.
    public var models: [EntityModel] = []

    /// The file that describes it.
    public var source: String

    /// The line of the file where the description begins, counted from 1.
    public var line: Int
}

/// A key that a kind of entity reads.
///
/// ```swift
/// for key in entityClass.keys { TextField(key.title, text: value(of: key.name)) }
/// ```
public struct EntityKey: Equatable, Sendable {
    /// What a key's value is.
    public enum Kind: Hashable, Sendable {
        /// Any text.
        case text

        /// A whole number.
        case integer

        /// A number that can have a fraction.
        case decimal

        /// One of ``EntityKey/choices``.
        case choices

        /// The name of an entity to act on.
        case target

        /// The name others act on this entity by.
        case targetName

        /// A colour.
        case color

        /// The path of a model.
        case model

        /// The path of a sound.
        case sound
    }

    /// One of the values a key can have.
    public struct Choice: Hashable, Sendable {
        /// The value as the map stores it.
        public let value: String

        /// What the value means.
        public let title: String
    }

    /// The key, as the map stores it.
    public var name: String

    /// The key's name for people, or ``name`` when the description gives no other.
    public var title: String

    /// What the key does.
    public var help: String

    /// What the value is.
    public var kind: Kind

    /// The value the game uses when the key is missing, or an empty string when the description doesn't say.
    public var standard = ""

    /// The values to choose from, if the description lists them.
    public var choices: [Choice] = []
}

/// One bit of an entity's `spawnflags` key.
///
/// ```swift
/// let isSet = spawnFlags & (1 << flag.bit) != 0
/// ```
public struct EntityFlag: Equatable, Sendable {
    /// The bit's number, 0 for the lowest.
    public let bit: Int

    /// The flag's name.
    public let name: String

    /// What the flag does, or an empty string when the description doesn't say.
    public var help: String

    /// A Boolean value that indicates whether a new entity has the flag set.
    public var isOnByDefault = false
}
