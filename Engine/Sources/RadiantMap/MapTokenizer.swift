// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: GetToken, UnGetToken, TokenAvailable and MatchToken, id's common/scriplib.c. Departs from id, by the
// owner's decision of 21 Dec 2026, in two places: a `/* */` comment ends at `*/` (id's loop uses `&&` where `||`
// is needed and stops at the first `*` or before the first `/`), and `TokenAvailable` asked twice stays right
// (id's `UnGetToken` does not rewind the line, so a word put back from the next line counts as on this one).
import RadiantFoundation

/// A reader of the words in a `.map` file, as the map compiler reads them.
///
/// It is id's script reader (`common/scriplib.c`: `GetToken`, `UnGetToken`, `TokenAvailable`, `MatchToken`)
/// with its globals made into state of its own. It differs from the game's ``ScriptTokenizer``: `;` and `#`
/// start comments as well as `//`, a `;` ends a word, a search that must stay on its line throws instead of
/// returning nothing, and a word can be put back.
///
/// ```swift
/// var tokenizer = MapTokenizer(bytes: Array("{ \"classname\" \"worldspawn\" }".utf8), file: "box.map")
/// while let word = try tokenizer.next() { print(word) }  // {  classname  worldspawn  }
/// ```
public struct MapTokenizer: Sendable {
    /// The longest word, in bytes, that the reader holds (`MAXTOKEN`, `common/scriplib.h`).
    public static let maximumTokenLength = 1024

    /// The file's text.
    private let bytes: [UInt8]

    /// The file's name, which errors carry.
    public let file: String

    /// The position of the next byte to read (`script_p`).
    public private(set) var offset = 0

    /// The number of the line the reader is on, counted from 1 (`script->line`).
    public private(set) var line = 1

    /// The last word read (`token`).
    public private(set) var token = ""

    /// A Boolean value that indicates whether ``token`` was put back to be read again (`tokenready`).
    private var isTokenWaiting = false

    /// A Boolean value that indicates whether a line break came between the word before ``token`` and it.
    private var tokenStartsLine = false

    /// Creates a reader at the start of a file.
    ///
    /// - Parameters:
    ///   - bytes: The file's text.
    ///   - file: The file's name, which errors carry.
    public init(bytes: [UInt8], file: String) {
        self.bytes = bytes
        self.file = file
    }

    /// Returns the next word (`GetToken`).
    ///
    /// ```swift
    /// let name = try tokenizer.next(crossingLines: false)
    /// ```
    ///
    /// - Parameter crossingLines: `false` when the word must be on the current line.
    /// - Returns: The word, or `nil` at the end of the file.
    /// - Throws: ``MalformedDataError`` when the word must be on the current line and is not, or is too long.
    public mutating func next(crossingLines: Bool = true) throws(MalformedDataError) -> String? {
        if isTokenWaiting {
            isTokenWaiting = false
            return token
        }
        let startLine = line
        guard try skipToWord(crossingLines: crossingLines) else { return nil }
        tokenStartsLine = line != startLine
        token = try byte(at: offset) == UInt8(ascii: "\"") ? quotedWord() : plainWord()
        if token == "$include" { throw error("$include is not supported") }
        return token
    }

    /// Reads a word that the file must hold, on any line.
    ///
    /// - Parameter crossingLines: `false` when the word must be on the current line.
    /// - Returns: The word.
    /// - Throws: ``MalformedDataError`` at the end of the file, or as ``next(crossingLines:)`` throws.
    public mutating func required(crossingLines: Bool = true) throws(MalformedDataError) -> String {
        guard let word = try next(crossingLines: crossingLines) else { throw error("unexpected end of file") }
        return word
    }

    /// Puts the last word back, so that the next read returns it again (`UnGetToken`).
    public mutating func unget() {
        isTokenWaiting = true
    }

    /// Reads a word that has to be there (`MatchToken`).
    ///
    /// ```swift
    /// try tokenizer.expect("(")
    /// ```
    ///
    /// - Parameter expected: The word that must come next, on any line.
    /// - Throws: ``MalformedDataError`` when another word, or nothing, comes next.
    public mutating func expect(_ expected: String) throws(MalformedDataError) {
        let found = try next() ?? ""
        guard found == expected else { throw error("MatchToken: \(found) != \(expected)") }
    }

    /// Returns `true` if another word follows on the current line; otherwise, `false` (`TokenAvailable`).
    ///
    /// id compares line numbers, and its `UnGetToken` does not rewind the line, so asking twice after a word
    /// on the next line was put back answers yes. This reader remembers whether a line break came before that
    /// word, so the question can be asked twice; Ritual's face settings loop asks it twice on every face
    /// without settings (departure from id, owner's decision of 21 Dec 2026).
    ///
    /// - Returns: `true` if the next word is on this line. The word is left to be read.
    /// - Throws: ``MalformedDataError`` when the next word is too long.
    public mutating func hasWordOnLine() throws(MalformedDataError) -> Bool {
        if !isTokenWaiting {
            guard try next() != nil else { return false }
        }
        unget()
        return !tokenStartsLine
    }

    /// Returns an error at the reader's position.
    ///
    /// - Parameter reason: What is wrong, in a few words.
    /// - Returns: The error, whose section names the line.
    public func error(_ reason: String) -> MalformedDataError {
        MalformedDataError(file: file, section: "line \(line)", offset: offset, reason: reason)
    }
}

extension MapTokenizer {
    /// Moves past whitespace and comments to the start of the next word.
    ///
    /// - Parameter crossingLines: `false` when the word must be on the current line.
    /// - Returns: `true` if a word starts at ``offset``, or `false` at the end of the file (`EndOfScript`).
    /// - Throws: ``MalformedDataError`` when a line break or comment comes first and the word must be on this line.
    private mutating func skipToWord(crossingLines: Bool) throws(MalformedDataError) -> Bool {
        while offset < bytes.count {
            let current = bytes[offset]
            if current.isGameWhitespace {
                offset += 1
                if current == UInt8(ascii: "\n") {
                    guard crossingLines else { throw error("Line \(line) is incomplete") }
                    line += 1
                }
            } else if current == UInt8(ascii: ";") || current == UInt8(ascii: "#") || startsLineComment {
                guard crossingLines else { throw error("Line \(line) is incomplete") }
                skipLineComment()
            } else if current == UInt8(ascii: "/"), (try? byte(at: offset + 1)) == UInt8(ascii: "*") {
                guard crossingLines else { throw error("Line \(line) is incomplete") }
                skipBlockComment()
            } else {
                return true
            }
        }
        if !crossingLines { throw error("Line \(line) is incomplete") }
        return false
    }

    /// A Boolean value that indicates whether `//` starts at ``offset``.
    private var startsLineComment: Bool {
        offset + 1 < bytes.count && bytes[offset] == UInt8(ascii: "/") && bytes[offset + 1] == UInt8(ascii: "/")
    }

    /// Moves past the rest of the line and its line break.
    private mutating func skipLineComment() {
        while offset < bytes.count {
            offset += 1
            if bytes[offset - 1] == UInt8(ascii: "\n") {
                line += 1
                return
            }
        }
    }

    /// Moves past a `/* */` comment.
    ///
    /// The comment ends at `*/`, or at the end of the file. id's loop (`scriplib.c`) tests `*` and `/` with
    /// `&&` where `||` is needed, so it stops at the first `*` or before the first `/`; this reader departs from
    /// it on purpose (owner's decision, 21 Dec 2026). No Ritual map source holds a `/*`.
    private mutating func skipBlockComment() {
        offset += 2
        while offset + 1 < bytes.count, bytes[offset] != UInt8(ascii: "*") || bytes[offset + 1] != UInt8(ascii: "/") {
            if bytes[offset] == UInt8(ascii: "\n") { line += 1 }
            offset += 1
        }
        offset = min(offset + 2, bytes.count)
    }

    /// Reads quoted text, without its quotes.
    ///
    /// - Returns: The text up to the closing quote or the end of the file.
    /// - Throws: ``MalformedDataError`` when the text reaches ``maximumTokenLength`` bytes.
    private mutating func quotedWord() throws(MalformedDataError) -> String {
        offset += 1
        let start = offset
        while offset < bytes.count, bytes[offset] != UInt8(ascii: "\"") {
            offset += 1
            if offset - start == Self.maximumTokenLength { throw error("Token too large on line \(line)") }
        }
        let word = String(gameBytes: bytes[start..<offset])
        offset = min(offset + 1, bytes.count)
        return word
    }

    /// Reads a word without quotes, which ends at whitespace or `;`.
    ///
    /// - Returns: The word.
    /// - Throws: ``MalformedDataError`` when the word reaches ``maximumTokenLength`` bytes.
    private mutating func plainWord() throws(MalformedDataError) -> String {
        let start = offset
        while offset < bytes.count, !bytes[offset].isGameWhitespace, bytes[offset] != UInt8(ascii: ";") {
            offset += 1
            if offset - start == Self.maximumTokenLength { throw error("Token too large on line \(line)") }
        }
        return String(gameBytes: bytes[start..<offset])
    }

    /// Returns a byte of the file.
    ///
    /// - Parameter index: The byte's position.
    /// - Returns: The byte.
    /// - Throws: ``MalformedDataError`` past the end of the file.
    private func byte(at index: Int) throws(MalformedDataError) -> UInt8 {
        guard index < bytes.count else { throw error("unexpected end of file") }
        return bytes[index]
    }
}
