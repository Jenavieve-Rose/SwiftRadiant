// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `tiki.cpp` `Parser::init`, `Parser::frameSpec`, `Parser::commands`
import RadiantFoundation

extension TikiParser {
    /// Reads the `server` and `client` blocks of an `init` block.
    mutating func readInit() throws(MalformedDataError) {
        while true {
            guard let word = cursor.next() else { return closedByEnd("init") }
            if word.isBrace("}") { return }
            switch word.text.lowercasedASCII {
            case "server":
                try open()
                definition.initServer = try readCommands(into: definition.initServer, withFrames: false)
            case "client":
                try open()
                definition.initClient = try readCommands(into: definition.initClient, withFrames: false)
            default:
                warn(word, "'\(word.text)' skipped inside init")
                skipLineOrBlock()
            }
        }
    }

    /// Returns the frame a word names, or `nil` when it names none (`frameSpec`).
    ///
    /// - Parameter word: The first word of a command line.
    /// - Returns: A frame number or a ``TikiFrame`` value.
    private static func frame(of word: TikiToken) -> Int? {
        switch word.text.lowercasedASCII {
        case "start", "first": return TikiFrame.first
        case "end": return TikiFrame.end
        case "last": return TikiFrame.last
        case "every": return TikiFrame.every
        case "exit": return TikiFrame.exit
        case "entry", "enter": return TikiFrame.entry
        default:
            guard let number = integer(word.text), number >= 0 else { return nil }
            return number
        }
    }

    /// Reads the commands of a block, up to its `}` (`commands`).
    ///
    /// Inside an animation's blocks each line starts with a frame; `(` and `)` pass through as commands and the
    /// lines between them carry no frame, as the client's emitter definitions need.
    ///
    /// - Parameters:
    ///   - list: The commands already read for this block.
    ///   - withFrames: Whether lines start with a frame.
    /// - Returns: The list with the block's commands added.
    /// - Throws: ``MalformedDataError`` for a bad frame or too many words or commands.
    mutating func readCommands(
        into list: [TikiCommand], withFrames: Bool
    ) throws(MalformedDataError) -> [TikiCommand] {
        var list = list
        var inGroup = false
        var frame = TikiFrame.first
        while true {
            guard let word = cursor.next() else {
                closedByEnd("command block")
                return list
            }
            if word.isBrace("}") { return list }
            var command = TikiCommand(frame: frame, arguments: [], line: word.line)
            if word.isBrace("(") || word.isBrace(")") {
                // openmohaa passes these through without pairing them.
                if word.isBrace("(") == inGroup {
                    warn(word, inGroup ? "( inside an open group" : ") with no open group")
                }
                inGroup = word.isBrace("(")
                command.arguments = [word.text]
            } else if withFrames, !inGroup {
                try readFramedLine(word, into: &command, frame: &frame)
            } else {
                command.arguments = [word.text] + cursor.restOfLine()
            }
            guard command.arguments.count <= TikiScript.maximumArguments else {
                throw failure(
                    "command '\(command.arguments[0])' has more than \(TikiScript.maximumArguments) arguments")
            }
            guard list.count < TikiScript.maximumCommands else {
                throw failure("more than \(TikiScript.maximumCommands) commands in one block")
            }
            list.append(command)
            if cursor.isOpen { throw failure("unexpected { after a command") }
        }
    }

    /// Reads a line of an animation's block, which starts with a frame.
    private mutating func readFramedLine(
        _ word: TikiToken, into command: inout TikiCommand, frame: inout Int
    ) throws(MalformedDataError) {
        if let number = Self.frame(of: word) {
            command.frame = number
            frame = number
            command.arguments = cursor.restOfLine()
            if command.arguments.isEmpty { throw failure("frame \(word.text) has no command") }
        } else {
            // No frame number: openmohaa's atoi() makes it frame 0.
            warn(word, "command '\(word.text)' has no frame number; it runs at frame 0")
            command.frame = TikiFrame.first
            command.isUnframed = true
            command.arguments = [word.text] + cursor.restOfLine()
        }
    }
}
