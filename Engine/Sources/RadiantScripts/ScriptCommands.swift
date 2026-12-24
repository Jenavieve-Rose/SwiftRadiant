// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
public import RadiantFoundation

/// The commands that a game's scripts can give.
///
/// `Reference/script_commands.py` writes the lists that come with SwiftRadiant.
///
/// ```swift
/// let commands = try ScriptCommands.bundled(named: "fakk2")
/// commands["moveto"] != nil  // true
/// ```
public struct ScriptCommands: Sendable {
    /// A command: who answers it, and what its words are.
    public struct Command: Equatable, Sendable {
        /// The name, as the game's code writes it.
        public let name: String

        /// Whether a thread answers it, so that it can stand without an entity.
        public internal(set) var isForThreads = false

        /// Whether a variable answers it, if it is written in the same letters as ``name``.
        public internal(set) var isForVariables = false

        /// Whether its first word is a label.
        public internal(set) var takesLabel = false

        /// Whether its first word is a label when an entity gets it.
        public internal(set) var takesLabelFromEntity = false

        /// Whether that label can be left out, or be `null`.
        public internal(set) var canLackLabel = false

        /// The position of the word that starts another command, from 1, or `nil` when none does.
        public internal(set) var nextCommand: Int?

        /// Whether that command is for the same entity, and not for the thread.
        public internal(set) var isForSameEntity = false
    }

    /// The commands by their names in small letters.
    private var byName: [String: Command] = [:]

    /// How many there are.
    public var count: Int { byName.count }

    /// Finds a command.
    ///
    /// - Parameter name: The name, in any letters.
    /// - Returns: The command, or `nil` when the game has none by that name.
    public subscript(name: String) -> Command? { byName[name.lowercasedASCII] }

    /// Reads a list of commands: a line for each, with its name and then its properties.
    ///
    /// - Parameters:
    ///   - contents: The file.
    ///   - file: Its name, for errors.
    /// - Throws: `MalformedDataError` when a property isn't one of those the file's own comment explains.
    init(contents: String, file: String) throws(MalformedDataError) {
        for line in contents.split(separator: "\n") where !line.hasPrefix("//") {
            let words = line.split(separator: " ").map(String.init)
            guard let name = words.first else { continue }
            var command = Command(name: name)
            for word in words.dropFirst() {
                switch word {
                case "thread": command.isForThreads = true
                case "variable": command.isForVariables = true
                case "label": command.takesLabel = true
                case "entitylabel": command.takesLabelFromEntity = true
                case "none": command.canLackLabel = true
                case "same": command.isForSameEntity = true
                default:
                    guard word.hasPrefix("then="), let position = Int(word.dropFirst(5)), position > 0 else {
                        throw MalformedDataError(file: file, offset: 0, reason: "“\(word)” after \(name) is unknown")
                    }
                    command.nextCommand = position
                }
            }
            byName[name.lowercasedASCII] = command
        }
    }

    /// Reads one of the lists that come with SwiftRadiant.
    ///
    /// - Parameter name: The file's name without its extension.
    /// - Returns: The commands.
    /// - Throws: `MalformedDataError` when no such list comes with SwiftRadiant.
    public static func bundled(named name: String) throws(MalformedDataError) -> ScriptCommands {
        let file = "\(name).commands"
        guard let folder = Bundle.module.resourceURL,
            let contents = try? String(contentsOf: folder.appending(path: "Resources/\(file)"), encoding: .utf8)
        else { throw MalformedDataError(file: file, offset: 0, reason: "it doesn't come with SwiftRadiant") }
        return try ScriptCommands(contents: contents, file: file)
    }
}
