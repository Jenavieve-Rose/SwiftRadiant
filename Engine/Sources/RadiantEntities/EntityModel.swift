// SPDX-License-Identifier: GPL-2.0-or-later

/// A model to draw in an entity's place, as a `model="..."` line of its description names it.
///
/// id's maps don't say what a health pack or a monster looks like: the game's code does. A description says it with
/// a line such as this, where `flags` are the bits of `spawnflags` that must all be set and `skin` is the model's
/// skin. Both can be left out.
///
/// ```
/// model="maps/b_bh100.bsp" flags="2" skin="1"
/// ```
public struct EntityModel: Equatable, Sendable {
    /// The model's path among the game's files.
    public let path: String

    /// The bits of `spawnflags` that must all be set, or 0 for a model that needs none.
    public let requiredFlags: UInt32

    /// The number of the skin to draw it with.
    public let skin: Int

    /// Creates a model.
    ///
    /// - Parameters:
    ///   - path: The model's path among the game's files.
    ///   - requiredFlags: The bits of `spawnflags` that must all be set.
    ///   - skin: The number of the skin.
    public init(path: String, requiredFlags: UInt32 = 0, skin: Int = 0) {
        self.path = path
        self.requiredFlags = requiredFlags
        self.skin = skin
    }

    /// Returns `true` if a line sets out to name a model; otherwise, `false`.
    ///
    /// - Parameter line: The line, without the space around it.
    /// - Returns: `true` if it begins with `model="`.
    static func isLine(_ line: Substring) -> Bool { line.prefixMatch(of: /model\s*=\s*"/) != nil }

    /// Reads a line that names a model.
    ///
    /// Words after the path other than `flags` and `skin` are passed over, as other editors have their own. A damaged
    /// line makes the initialiser return `nil`.
    ///
    /// - Parameter line: The line, without the space around it.
    init?(line: Substring) {
        guard let match = line.prefixMatch(of: /model\s*=\s*"([^"]+)"/) else { return nil }
        var rest = line[match.range.upperBound...]
        var (flags, skin) = (UInt32(0), 0)
        while !rest.isEmpty {
            guard let word = rest.prefixMatch(of: /\s+(\w+)\s*=\s*"([^"]*)"/) else { return nil }
            let value = String(word.2)
            if word.1 == "flags" {
                guard let number = UInt32(value) else { return nil }
                flags = number
            } else if word.1 == "skin" {
                guard let number = Int(value), number >= 0 else { return nil }
                skin = number
            }
            rest = rest[word.range.upperBound...]
        }
        self.init(path: String(match.1), requiredFlags: flags, skin: skin)
    }
}

extension EntityClass {
    /// The `model` key that an entity of the class needs, because a TIKI file describes it, or `nil`.
    ///
    /// F.A.K.K.² knows such a class only by its file, and leaves an entity without the key out.
    public var ownModel: String? {
        guard source.lowercased().hasSuffix(".tik") else { return nil }
        // The game's maps leave the folder out.
        return source.lowercased().hasPrefix("models/") ? String(source.dropFirst("models/".count)) : source
    }

    /// The path of the model to show for an entity with no spawn flags, or `nil`.
    public var model: String? { model(spawnFlags: 0)?.path }

    /// Returns the model to show for an entity.
    ///
    /// ```swift
    /// let box = catalog["item_health"]?.model(spawnFlags: 2)
    /// ```
    ///
    /// - Parameter spawnFlags: The entity's `spawnflags`.
    /// - Returns: Of the models whose flags are all set, the first with the most flags, or `nil` when none fits.
    public func model(spawnFlags: UInt32) -> EntityModel? {
        var best: EntityModel?
        for model in models where spawnFlags & model.requiredFlags == model.requiredFlags {
            if let best, best.requiredFlags.nonzeroBitCount >= model.requiredFlags.nonzeroBitCount { continue }
            best = model
        }
        return best
    }
}
