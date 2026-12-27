// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

/// How a running game is told about entities that were changed in the editor.
///
/// Only a game that can take changes has this. The editor names a file with ``variable`` when it starts the game, and
/// writes what has changed into it. What the compiler builds into the map can't change this way.
///
/// ```swift
/// if let live = profile.launch.live, !live.isBuiltIn(entity.value(forKey:)) { tell(entity) }
/// ```
public struct LiveChanges: Equatable, Sendable {
    /// The game's variable for the file's name.
    let variable: String

    /// How the names of the classes that light the map begin, in lower case.
    let lightPrefix: String

    /// The other classes that only a compile or a new start brings into the game, in lower case.
    let builtInClasses: Set<String>

    /// The keys that build an entity into the map when they are a number other than 0.
    let builtInKeys: [String]

    /// Returns whether an entity lights the map.
    ///
    /// - Parameter value: Returns the value of a key, or `nil`.
    /// - Returns: `true` if it is one of the compiler's lights; otherwise, `false`.
    public func isLight(_ value: (String) -> String?) -> Bool {
        value("classname")?.lowercased().hasPrefix(lightPrefix) ?? false
    }

    /// Returns whether the game gets an entity only from a compile.
    ///
    /// - Parameter value: Returns the value of a key, or `nil`.
    /// - Returns: `true` if it is a light or something else that is built into the map; otherwise, `false`.
    public func isBuiltIn(_ value: (String) -> String?) -> Bool {
        isLight(value) || builtInClasses.contains(value("classname")?.lowercased() ?? "")
            || builtInKeys.contains { value($0)?.integerPrefix ?? 0 != 0 }
    }
}
