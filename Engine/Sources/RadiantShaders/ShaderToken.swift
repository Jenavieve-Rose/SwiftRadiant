// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `Tokenize` and `ScriptCursor` in the reference's `engine/formats/src/script.cpp`
import RadiantFoundation

/// One word of a shader script, with the line it is on.
struct ShaderToken: Equatable, Sendable {
    /// The word, without its quotes.
    var text: String

    /// The line the word starts on, from 1.
    var line: Int

    /// Whether the word was in quotes, so that a quoted brace is a word and not a brace.
    var isQuoted: Bool

    /// Whether the token is an unquoted brace.
    ///
    /// - Parameter brace: `{` or `}`.
    /// - Returns: `true` if it is that brace.
    func isBrace(_ brace: String) -> Bool { !isQuoted && text == brace }
}

/// Splits a script into tokens that know their lines (`Tokenize`).
///
/// The rules are Quake III's: whitespace separates words, `//` and `/* */` comments are skipped, double quotes
/// group, and a brace is a word of its own. Unlike ``ScriptTokenizer`` it keeps exact line numbers, which the
/// shader report prints, and the DOS end-of-file byte, 0x1A, is whitespace.
enum ShaderTokenizer {
    /// The longest word in bytes (`kScriptMaxTokenLength`).
    static let maximumTokenLength = 1024

    /// The longest script in bytes (`kScriptMaxBytes`).
    static let maximumScriptLength = 8 << 20

    /// Splits a script into words.
    ///
    /// An unterminated block comment runs to the end of the script, as in Quake III.
    ///
    /// - Parameters:
    ///   - bytes: The whole script.
    ///   - file: The script's path, for error messages.
    /// - Returns: The words, in order.
    /// - Throws: ``MalformedDataError`` for a script over ``maximumScriptLength``, a quote that isn't closed
    ///   on its line, or a word over ``maximumTokenLength``.
    static func tokens(of bytes: [UInt8], file: String) throws(MalformedDataError) -> [ShaderToken] {
        guard bytes.count <= maximumScriptLength else {
            throw MalformedDataError(
                file: file, offset: 0, reason: "script is larger than \(maximumScriptLength) bytes")
        }
        var scanner = Scanner(bytes: bytes)
        var tokens: [ShaderToken] = []
        while let token = try scanner.next(file: file) { tokens.append(token) }
        return tokens
    }

    /// The position in a script, which `Tokenize` keeps in `i` and `line`.
    private struct Scanner {
        /// The script.
        let bytes: [UInt8]

        /// The position of the next byte.
        var index = 0

        /// The line of the next byte, from 1.
        var line = 1

        /// Creates a scanner at the start of a script.
        ///
        /// - Parameter bytes: The script.
        init(bytes: [UInt8]) { self.bytes = bytes }

        /// Returns the byte at a position, or zero past the end.
        ///
        /// - Parameter position: The position.
        /// - Returns: The byte.
        func byte(_ position: Int) -> UInt8 { position < bytes.count ? bytes[position] : 0 }

        /// Whether a byte separates words (`IsSpace`).
        ///
        /// - Parameter value: The byte.
        /// - Returns: `true` for white space, the DOS end-of-file byte and zero.
        static func isSpace(_ value: UInt8) -> Bool {
            value == 0x20 || (0x09...0x0D).contains(value) || value == 0x1A || value == 0
        }

        /// Whether a comment starts at a position.
        ///
        /// - Parameter position: The position.
        /// - Returns: `true` for `//` or `/*`.
        func startsComment(_ position: Int) -> Bool {
            byte(position) == UInt8(ascii: "/")
                && (byte(position + 1) == UInt8(ascii: "/") || byte(position + 1) == UInt8(ascii: "*"))
        }

        /// Skips white space and comments, counting lines.
        ///
        /// - Returns: `false` at the end of the script.
        mutating func skipBlanks() -> Bool {
            while index < bytes.count {
                let current = byte(index)
                if current == UInt8(ascii: "\n") {
                    line += 1
                    index += 1
                } else if Self.isSpace(current) {
                    index += 1
                } else if current == UInt8(ascii: "/"), byte(index + 1) == UInt8(ascii: "/") {
                    while index < bytes.count, byte(index) != UInt8(ascii: "\n") { index += 1 }
                } else if current == UInt8(ascii: "/"), byte(index + 1) == UInt8(ascii: "*") {
                    skipBlockComment()
                } else {
                    return true
                }
            }
            return false
        }

        /// Skips a block comment, which may run to the end of the script.
        mutating func skipBlockComment() {
            index += 2
            while index + 1 < bytes.count, !(byte(index) == UInt8(ascii: "*") && byte(index + 1) == UInt8(ascii: "/")) {
                if byte(index) == UInt8(ascii: "\n") { line += 1 }
                index += 1
            }
            index = index + 1 >= bytes.count ? bytes.count : index + 2
        }

        /// Reads the next word.
        ///
        /// - Parameter file: The script's path, for error messages.
        /// - Returns: The word, or `nil` at the end of the script.
        /// - Throws: ``MalformedDataError`` for an unclosed quote or a word that is too long.
        mutating func next(file: String) throws(MalformedDataError) -> ShaderToken? {
            guard skipBlanks() else { return nil }
            let start = index
            let first = byte(index)
            var word: ArraySlice<UInt8>
            var isQuoted = false
            if first == UInt8(ascii: "\"") {
                isQuoted = true
                index += 1
                let wordStart = index
                while index < bytes.count, byte(index) != UInt8(ascii: "\"") {
                    if byte(index) == UInt8(ascii: "\n") {
                        throw unclosed(file: file, offset: start)
                    }
                    index += 1
                }
                guard index < bytes.count else { throw unclosed(file: file, offset: start) }
                word = bytes[wordStart..<index]
                index += 1
            } else if first == UInt8(ascii: "{") || first == UInt8(ascii: "}") {
                word = bytes[index..<index + 1]
                index += 1
            } else {
                while index < bytes.count, !Self.isSpace(byte(index)), byte(index) != UInt8(ascii: "{"),
                    byte(index) != UInt8(ascii: "}"), byte(index) != UInt8(ascii: "\""), !startsComment(index)
                {
                    index += 1
                }
                word = bytes[start..<index]
            }
            guard word.count <= ShaderTokenizer.maximumTokenLength else {
                throw MalformedDataError(
                    file: file, offset: start, reason: "token on line \(line) exceeds the token size limit")
            }
            return ShaderToken(text: String(gameBytes: word), line: line, isQuoted: isQuoted)
        }

        /// Makes the error for a quote that isn't closed on its line.
        ///
        /// - Parameters:
        ///   - file: The script's path.
        ///   - offset: The position of the opening quote.
        /// - Returns: The error.
        func unclosed(file: String, offset: Int) -> MalformedDataError {
            MalformedDataError(
                file: file, offset: offset, reason: "quote opened on line \(line) is not closed")
        }
    }
}

/// Walks a list of tokens (`ScriptCursor`).
struct ShaderCursor {
    /// The tokens.
    private let tokens: [ShaderToken]

    /// The position of the next token.
    private var position = 0

    /// Creates a cursor at the first token.
    ///
    /// - Parameter tokens: The tokens.
    init(_ tokens: [ShaderToken]) { self.tokens = tokens }

    /// Whether every token has been taken.
    var isAtEnd: Bool { position >= tokens.count }

    /// The next token, without taking it, or `nil` at the end.
    var peek: ShaderToken? { isAtEnd ? nil : tokens[position] }

    /// Takes the next token.
    ///
    /// - Returns: The token, or `nil` at the end.
    mutating func next() -> ShaderToken? {
        guard !isAtEnd else { return nil }
        position += 1
        return tokens[position - 1]
    }

    /// Takes the rest of the line of the last token taken, leaving a brace.
    ///
    /// - Returns: The words.
    mutating func restOfLine() -> [String] {
        var words: [String] = []
        while position > 0, let following = peek, following.line == tokens[position - 1].line,
            following.isQuoted || (following.text != "{" && following.text != "}")
        {
            words.append(following.text)
            position += 1
        }
        return words
    }
}
