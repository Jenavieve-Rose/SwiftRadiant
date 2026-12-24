// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: game/fgame/script.cpp (Script)
import RadiantFoundation

/// Reads a script word by word, as Ritual's `Script` does.
///
/// Words end at a space or a control character. Ritual's characters are signed, so a byte above 127 also counts as a
/// space. `;`, `#` and `//` start a comment that runs to the end of the line, even inside a word. A quoted text is one
/// word. `\n`, `\'`, `\"` and `\\` stand for special characters.
///
/// ```swift
/// var reader = ScriptWordReader(bytes)
/// while reader.hasWord(acrossLines: true) { print(reader.line, try reader.word()) }
/// ```
struct ScriptWordReader {
    /// Why the game can't read a word, which ends the level.
    enum Failure: Error {
        /// A quoted text doesn't end on its line.
        case openText

        /// A word doesn't fit in the game's memory for one.
        case longWord
    }

    /// The most letters a word may have.
    static let maximumLength = 255

    /// The script.
    private let bytes: [UInt8]

    /// The position of the next byte.
    private var offset = 0

    /// The number of the line, from 1.
    private(set) var line = 1

    /// Creates a reader at the start of a script.
    ///
    /// - Parameter bytes: The script.
    init(_ bytes: [UInt8]) { self.bytes = bytes }

    /// Goes to the next word, and returns whether there is one.
    ///
    /// - Parameter acrossLines: Whether the word may be on a later line.
    /// - Returns: `true` if there is a word; otherwise, `false`.
    mutating func hasWord(acrossLines: Bool) -> Bool {
        while offset < bytes.count {
            if Self.isSpace(bytes[offset]) {
                if bytes[offset] == UInt8(ascii: "\n") {
                    if !acrossLines { return false }
                    line += 1
                }
                offset += 1
            } else if isAtComment {
                skipToEndOfLine()
            } else {
                return true
            }
        }
        return false
    }

    /// Goes to the end of the line, before its line break.
    mutating func skipToEndOfLine() { offset = bytes[offset...].firstIndex(of: UInt8(ascii: "\n")) ?? bytes.count }

    /// Reads the word that ``hasWord(acrossLines:)`` found.
    ///
    /// - Returns: The word, without quotation marks.
    /// - Throws: ``Failure`` when the game couldn't read it. The rest of the line is still to be read then.
    mutating func word() throws(Failure) -> String {
        let isText = bytes[offset] == UInt8(ascii: "\"")
        if isText { offset += 1 }
        var word: [UInt8] = []
        while isText || offset < bytes.count && !Self.isSpace(bytes[offset]) && !isAtComment {
            if isText {
                guard offset < bytes.count, bytes[offset] != UInt8(ascii: "\n") else { throw .openText }
                if bytes[offset] == UInt8(ascii: "\"") {
                    offset += 1
                    break
                }
            }
            word.append(letter())
            if word.count > Self.maximumLength { throw .longWord }
        }
        return String(gameBytes: word)
    }

    /// Reads one letter of a word, which may be written as two.
    ///
    /// - Returns: The letter; `\r` gives a line break, as Ritual's does.
    private mutating func letter() -> UInt8 {
        let isEscaped = bytes[offset] == UInt8(ascii: "\\") && offset < bytes.count - 1
        if isEscaped { offset += 1 }
        defer { offset += 1 }
        let byte = bytes[offset]
        return isEscaped && (byte == UInt8(ascii: "n") || byte == UInt8(ascii: "r")) ? UInt8(ascii: "\n") : byte
    }

    /// Whether a comment starts here.
    private var isAtComment: Bool {
        switch bytes[offset] {
        case UInt8(ascii: ";"), UInt8(ascii: "#"): true
        case UInt8(ascii: "/"): offset + 1 < bytes.count && bytes[offset + 1] == UInt8(ascii: "/")
        default: false
        }
    }

    /// Returns whether a byte ends a word.
    ///
    /// - Parameter byte: The byte.
    /// - Returns: `true` for a space, a control character or a byte above 127; otherwise, `false`.
    private static func isSpace(_ byte: UInt8) -> Bool { Int8(bitPattern: byte) <= 32 }
}
