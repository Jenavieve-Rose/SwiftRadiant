// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `engine/fakkcompat/fc_tiki.cpp` `FillCommands`, `InitCommands`, `Anim_HasCommands`,
// `Frame_Commands`, `Surface_NameToNum`, `Surface_NumToName`, `Surface_Flags`, `Surface_NumSkins`,
// `Tag_NumForName` and `Tag_NameForNum`; `TIKI_CMD_MAX_CMDS` and `TIKI_CMD_MAX_ARGS` in `q_shared.h`
import RadiantFoundation

extension TikiModel {
    /// The most commands one answer holds (`TIKI_CMD_MAX_CMDS`).
    public static let maximumCommands = 128

    /// The most words one command of an answer holds (`TIKI_CMD_MAX_ARGS`).
    public static let maximumCommandArguments = 10

    /// Returns the words of the `init` commands of a side (`InitCommands`).
    ///
    /// - Parameter side: The server or the client.
    /// - Returns: Each command's words, the command first; at most ``maximumCommands`` commands of at most
    ///   ``maximumCommandArguments`` words.
    public func initCommands(for side: TikiCommandSide) -> [[String]] {
        Self.filled(side == .server ? definition.initServer : definition.initClient) { _ in true }
    }

    /// Returns `true` if an animation has commands for a side; otherwise, `false` (`Anim_HasCommands`).
    ///
    /// - Parameters:
    ///   - index: The animation's number.
    ///   - side: The server or the client.
    /// - Returns: `true` if it has any, on any frame.
    public func hasCommands(animation index: Int, for side: TikiCommandSide) -> Bool {
        !(animation(index)?.commands(for: side).isEmpty ?? true)
    }

    /// Returns the words of the commands a side runs on a frame of an animation (`Frame_Commands`).
    ///
    /// A command runs on its own frame; one on `every` runs on every frame from 0. `entry` and `exit` are frames
    /// of their own (-3 and -2), asked for by those numbers.
    ///
    /// - Parameters:
    ///   - index: The animation's number.
    ///   - frame: The frame, or a ``TikiFrame`` value.
    ///   - side: The server or the client.
    /// - Returns: Each command's words, the command first, in the file's order; empty for an animation out of
    ///   range.
    public func commands(animation index: Int, frame: Int, for side: TikiCommandSide) -> [[String]] {
        guard let found = animation(index) else { return [] }
        return Self.filled(found.commands(for: side)) { command in
            command.frame == frame || (frame >= 0 && command.frame == TikiFrame.every)
        }
    }

    /// Returns the words of the commands a test lets through, within the answer's limits (`FillCommands`).
    ///
    /// - Parameters:
    ///   - commands: The commands.
    ///   - wanted: Whether a command belongs in the answer.
    /// - Returns: The words of each command with any.
    private static func filled(_ commands: [TikiCommand], where wanted: (TikiCommand) -> Bool) -> [[String]] {
        var answer: [[String]] = []
        for command in commands where wanted(command) && !command.arguments.isEmpty {
            guard answer.count < maximumCommands else { continue }
            answer.append(Array(command.arguments.prefix(maximumCommandArguments)))
        }
        return answer
    }

    /// Returns the number of the first surface with a name, ignoring case (`Surface_NameToNum`).
    ///
    /// - Parameter name: The surface's name.
    /// - Returns: The number, or `nil` when no surface has the name.
    public func surfaceIndex(named name: String) -> Int? {
        surfaces.firstIndex { $0.name.matchesIgnoringCase(name) }
    }

    /// Returns a surface (`Surface_NumToName`, `Surface_Flags`, `Surface_NumSkins`).
    ///
    /// - Parameter index: The surface's number.
    /// - Returns: The surface, or `nil` for a number out of range.
    public func surface(_ index: Int) -> TikiModelSurface? {
        surfaces.indices.contains(index) ? surfaces[index] : nil
    }

    /// Returns the number of the first tag with a name, ignoring case (`Tag_NumForName`).
    ///
    /// - Parameter name: The tag's name.
    /// - Returns: The number, or `nil` when no tag has the name.
    public func tagIndex(named name: String) -> Int? {
        tagNames.firstIndex { $0.matchesIgnoringCase(name) }
    }

    /// Returns a tag's name (`Tag_NameForNum`).
    ///
    /// - Parameter index: The tag's number.
    /// - Returns: The name, or `nil` for a number out of range.
    public func tagName(_ index: Int) -> String? {
        tagNames.indices.contains(index) ? tagNames[index] : nil
    }
}
