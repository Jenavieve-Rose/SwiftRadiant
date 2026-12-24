// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantScripts

/// The scripts that a map can run, for ``IssueChecker``.
///
/// ```swift
/// let scripts = ScriptFacts(level: "maps/cemetery.scr", commands: commands) { try? files.contents(of: $0) }
/// ```
public struct ScriptFacts: Sendable {
    /// The path of the map's own script, or `nil` for a map that was never saved.
    ///
    /// The world's `script` key names another one.
    public var level: String?

    /// The game's commands.
    public var commands: ScriptCommands

    /// A number that is another one when the scripts may have changed.
    public var revision: Int

    /// Returns the contents of a file of the game, or `nil` when there is none at the path.
    public var read: @Sendable (String) -> [UInt8]?

    /// Creates the facts.
    ///
    /// - Parameters:
    ///   - level: The path of the map's own script, or `nil` for a map that was never saved.
    ///   - commands: The game's commands.
    ///   - revision: A number that is another one when the scripts may have changed.
    ///   - read: Returns the contents of a file of the game, or `nil` when there is none at the path.
    public init(
        level: String?, commands: ScriptCommands, revision: Int = 0, read: @escaping @Sendable (String) -> [UInt8]?
    ) {
        self.level = level
        self.commands = commands
        self.revision = revision
        self.read = read
    }
}
