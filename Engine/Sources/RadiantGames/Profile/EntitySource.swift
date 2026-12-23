// SPDX-License-Identifier: GPL-2.0-or-later

/// A place descriptions of a game's entities come from.
///
/// ```swift
/// for case .bundled(let name) in profile.entities { load(name) }
/// ```
public enum EntitySource: Hashable, Sendable {
    /// A `.def` file that comes with SwiftRadiant, by its name without the extension.
    case bundled(String)

    /// The descriptions inside the game's own TIKI files.
    case tikiFiles
}

/// A mission pack or a mod: a folder beside the base game's that is searched before it.
///
/// ```swift
/// let folders = [profile.files.baseFolder, addOn.folder]
/// ```
public struct AddOn: Hashable, Identifiable, Sendable {
    /// The folder's name, such as `hipnotic`.
    public let folder: String

    /// The name the editor shows.
    public let name: String

    /// Where descriptions of the add-on's own entities come from, before the base game's.
    public let entities: [EntitySource]

    /// The switch that starts the game with it, or `nil` when the general one for mods does.
    public let launchFlag: String?

    /// The folder's name, which no other add-on of the game has.
    public var id: String { folder }

    /// Creates an add-on.
    ///
    /// - Parameters:
    ///   - folder: The folder's name.
    ///   - name: The name the editor shows.
    ///   - entities: Where descriptions of its own entities come from.
    ///   - launchFlag: The switch that starts the game with it, or `nil` for the general one.
    public init(folder: String, name: String, entities: [EntitySource] = [], launchFlag: String? = nil) {
        self.folder = folder
        self.name = name
        self.entities = entities
        self.launchFlag = launchFlag
    }
}
