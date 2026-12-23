// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `script.cpp` `Tokenize` and `ScriptCursor::restOfLine`

/// One word of a line-based script, with the line it is on.
public struct ScriptWord: Equatable, Sendable {
    /// The word's text, one scalar for each byte (see `String(gameBytes:)`).
    public let text: String

    /// The line the word is on, from 1.
    public let line: Int

    /// The position of the word's first byte in the file.
    public let offset: Int

    /// Whether the word was in quotes.
    public let isQuoted: Bool
}

/// Splits the text of a sound script into words and hands them out line by line.
///
/// The sound manager's `.snd` files, soundtracks (`.mus`) and alias lines in level scripts follow Quake III's
/// rules: whitespace separates words, `//` and `/* */` are comments, double quotes group words, and `{` and `}`
/// are words of their own. The DOS end-of-file byte (0x1A) counts as whitespace. This is the reference's
/// `Tokenize` and `ScriptCursor`.
///
/// ```swift
/// var words = try ScriptWords(bytes: bytes, file: "music/default.mus")
/// while let first = words.next() { print(first.text, words.restOfLine()) }
/// ```
public struct ScriptWords: Sendable {
    /// The largest text that is split, in bytes.
    public static let maximumBytes = 8 << 20

    /// The longest word that is kept, in bytes (`MAX_TOKEN_CHARS`).
    public static let maximumWordLength = 1024

    /// The words in file order.
    public let words: [ScriptWord]

    /// The index of the next word.
    private var position = 0

    /// Whether every word has been read.
    public var isAtEnd: Bool { position >= words.count }

    /// Splits a file into words.
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - file: The file's path, for error messages.
    /// - Throws: ``MalformedDataError`` when the file is too large, a quote is not closed on its line, or a word
    ///   is too long.
    public init(bytes: [UInt8], file: String) throws(MalformedDataError) {
        guard bytes.count <= Self.maximumBytes else {
            throw MalformedDataError(
                file: file, section: "script", offset: 0, reason: "larger than \(Self.maximumBytes) bytes")
        }
        var scanner = Scanner(bytes: bytes, file: file)
        try scanner.run()
        words = scanner.words
    }

    /// Returns the next word, or `nil` at the end.
    public mutating func next() -> ScriptWord? {
        guard position < words.count else { return nil }
        defer { position += 1 }
        return words[position]
    }

    /// Returns the rest of the line of the word read last, leaving out unquoted braces.
    ///
    /// - Returns: The texts of the words on the same line that follow.
    public mutating func restOfLine() -> [String] {
        var rest: [String] = []
        while position > 0, position < words.count, words[position].line == words[position - 1].line,
            words[position].isQuoted || (words[position].text != "{" && words[position].text != "}")
        {
            rest.append(words[position].text)
            position += 1
        }
        return rest
    }

    /// The scanner that builds the words.
    private struct Scanner {
        /// The file.
        let bytes: [UInt8]

        /// The file's path, for error messages.
        let file: String

        /// The words found.
        var words: [ScriptWord] = []

        /// The line of the byte being read.
        var line = 1

        /// The position of the byte being read.
        var index = 0

        /// Creates a scanner at the start of a file.
        init(bytes: [UInt8], file: String) {
            self.bytes = bytes
            self.file = file
        }

        /// Whether a byte is whitespace to the tokenizer.
        private static func isSpace(_ byte: UInt8) -> Bool {
            [0x20, 0x09, 0x0D, 0x0A, 0x0C, 0x0B, 0x1A, 0].contains(byte)
        }

        /// Returns the byte at a position, or 0 past the end.
        private func byte(_ position: Int) -> UInt8 { position < bytes.count ? bytes[position] : 0 }

        /// Reads the whole file.
        mutating func run() throws(MalformedDataError) {
            while index < bytes.count {
                let current = bytes[index]
                if current == 0x0A {
                    line += 1
                    index += 1
                } else if Self.isSpace(current) {
                    index += 1
                } else if current == UInt8(ascii: "/"), byte(index + 1) == UInt8(ascii: "/") {
                    while index < bytes.count, bytes[index] != 0x0A { index += 1 }
                } else if current == UInt8(ascii: "/"), byte(index + 1) == UInt8(ascii: "*") {
                    skipBlockComment()
                } else {
                    try readWord()
                }
            }
        }

        /// Skips a block comment; one that is never closed runs to the end of the file.
        private mutating func skipBlockComment() {
            index += 2
            while index + 1 < bytes.count, !(bytes[index] == UInt8(ascii: "*") && bytes[index + 1] == UInt8(ascii: "/"))
            {
                if bytes[index] == 0x0A { line += 1 }
                index += 1
            }
            index = index + 1 >= bytes.count ? bytes.count : index + 2
        }

        /// Reads a quoted word, a brace or a plain word.
        private mutating func readWord() throws(MalformedDataError) {
            let start = index
            var text: [UInt8] = []
            var quoted = false
            if bytes[index] == UInt8(ascii: "\"") {
                quoted = true
                index += 1
                while index < bytes.count, bytes[index] != UInt8(ascii: "\"") {
                    guard bytes[index] != 0x0A else { throw unclosedQuote(at: start) }
                    text.append(bytes[index])
                    index += 1
                }
                guard index < bytes.count else { throw unclosedQuote(at: start) }
                index += 1
            } else if bytes[index] == UInt8(ascii: "{") || bytes[index] == UInt8(ascii: "}") {
                text = [bytes[index]]
                index += 1
            } else {
                while index < bytes.count, !Self.isSpace(bytes[index]), bytes[index] != UInt8(ascii: "{"),
                    bytes[index] != UInt8(ascii: "}"), bytes[index] != UInt8(ascii: "\""),
                    !(bytes[index] == UInt8(ascii: "/")
                        && (byte(index + 1) == UInt8(ascii: "/") || byte(index + 1) == UInt8(ascii: "*")))
                {
                    text.append(bytes[index])
                    index += 1
                }
            }
            guard text.count <= ScriptWords.maximumWordLength else {
                throw MalformedDataError(
                    file: file, section: "script", offset: start, reason: "word on line \(line) is too long")
            }
            words.append(ScriptWord(text: String(gameBytes: text), line: line, offset: start, isQuoted: quoted))
        }

        /// Returns the error for a quote that is not closed.
        private func unclosedQuote(at start: Int) -> MalformedDataError {
            MalformedDataError(
                file: file, section: "script", offset: start, reason: "the quote opened on line \(line) is not closed")
        }
    }
}
