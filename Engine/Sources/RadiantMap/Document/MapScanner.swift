// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: GetToken, id's qutils/QBSP/MAP.C and common/scriplib.c

import RadiantFoundation

/// A reader of a map file's words that says where each one is.
///
/// ``MapTokenizer`` reads the same words for the compiler. This one leaves the text in place, so that a document
/// can keep it.
struct MapScanner {
    /// A word's place in the file.
    struct Word {
        /// The word's bytes, without its quotes.
        let content: Range<Int>

        /// The word's bytes, with its quotes.
        let range: Range<Int>

        /// A Boolean value that indicates whether a line break comes between the last word and this one.
        let startsLine: Bool

        /// A Boolean value that indicates whether the word is in quotes.
        var isQuoted: Bool { content != range }
    }

    /// The file.
    let bytes: [UInt8]

    /// The file's name, for errors.
    private let file: String

    /// A Boolean value that indicates whether `;`, `#` and `/*` start comments.
    private let hasScriptComments: Bool

    /// The position after the last word that was taken.
    private(set) var offset = 0

    /// The next word, once it has been looked at.
    private var upcoming: Word?

    /// Creates a scanner at the start of a file.
    ///
    /// - Parameters:
    ///   - bytes: The file.
    ///   - file: The file's name.
    ///   - comments: What starts a comment.
    init(bytes: [UInt8], file: String, comments: MapDialect.Comments) {
        self.bytes = bytes
        self.file = file
        hasScriptComments = comments == .script
    }

    /// Returns the next word without taking it.
    ///
    /// - Returns: The word, or `nil` at the end of the file.
    /// - Throws: ``MalformedDataError`` for a quote that never ends.
    mutating func peek() throws(MalformedDataError) -> Word? {
        if let upcoming { return upcoming }
        upcoming = try scan()
        return upcoming
    }

    /// Takes the next word.
    ///
    /// - Parameter onSameLine: `true` if the word must be on the last word's line.
    /// - Returns: The word.
    /// - Throws: ``MalformedDataError`` when there is no such word.
    mutating func take(onSameLine: Bool = false) throws(MalformedDataError) -> Word {
        guard let word = try peek() else { throw error("the file ends too early", at: bytes.count) }
        if onSameLine, word.startsLine { throw error("the line ends too early") }
        upcoming = nil
        offset = word.range.upperBound
        return word
    }

    /// Takes a word that has to be there.
    ///
    /// - Parameter expected: The word.
    /// - Returns: The word's place.
    /// - Throws: ``MalformedDataError`` when another word, or nothing, comes next.
    @discardableResult
    mutating func expect(_ expected: StaticString) throws(MalformedDataError) -> Word {
        guard let word = try peek() else { throw error("the file ends too early", at: bytes.count) }
        guard matches(word, expected) else {
            throw error("\(expected) expected, not \(text(word))", at: word.range.lowerBound)
        }
        return try take()
    }

    /// Takes a number.
    ///
    /// - Returns: The number.
    /// - Throws: ``MalformedDataError`` when the word isn't on this line or isn't a number.
    mutating func number() throws(MalformedDataError) -> Double {
        let word = try take(onSameLine: true)
        guard let number = MapNumberText.number(in: bytes, word.content) else {
            throw error("\(text(word)) is not a number", at: word.range.lowerBound)
        }
        return number
    }

    /// Takes the comment that follows on the current line, if there is one.
    ///
    /// - Returns: The position after the comment, or ``offset`` when there is none.
    mutating func takeTrailingComment() -> Int {
        var position = offset
        while position < bytes.count, bytes[position].isGameWhitespace, bytes[position] != UInt8(ascii: "\n") {
            position += 1
        }
        guard position < bytes.count, startsLineComment(at: position) else { return offset }
        while position < bytes.count, bytes[position] != UInt8(ascii: "\n") { position += 1 }
        if bytes[position - 1] == UInt8(ascii: "\r") { position -= 1 }
        offset = position
        // A word that was looked at now has the comment before it, not after it, and is still the next one.
        return position
    }

    /// Returns `true` if a word without quotes has a given text; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - word: The word.
    ///   - text: The text.
    /// - Returns: `true` if it has that text.
    func matches(_ word: Word, _ text: StaticString) -> Bool {
        guard !word.isQuoted, word.content.count == text.utf8CodeUnitCount else { return false }
        return text.withUTF8Buffer { unsafe $0.elementsEqual(bytes[word.content]) }
    }

    /// Returns a word's text, without its quotes.
    ///
    /// - Parameter word: The word.
    /// - Returns: The text.
    func text(_ word: Word) -> String { String(gameBytes: bytes[word.content]) }

    /// Returns an error that names a line.
    ///
    /// - Parameters:
    ///   - reason: What is wrong, in a few words.
    ///   - position: The place in the file, or `nil` for the last word that was taken.
    /// - Returns: The error.
    func error(_ reason: String, at position: Int? = nil) -> MalformedDataError {
        let position = position ?? offset
        let line = 1 + bytes[..<position].count { $0 == UInt8(ascii: "\n") }
        return MalformedDataError(file: file, section: "line \(line)", offset: position, reason: reason)
    }
}

extension MapScanner {
    /// Finds the next word.
    ///
    /// - Returns: The word, or `nil` at the end of the file.
    /// - Throws: ``MalformedDataError`` for a quote that never ends.
    private func scan() throws(MalformedDataError) -> Word? {
        let (start, startsLine) = endOfGap()
        guard start < bytes.count else { return nil }
        var end = start
        if bytes[start] == UInt8(ascii: "\"") {
            end += 1
            while end < bytes.count, bytes[end] != UInt8(ascii: "\"") { end += 1 }
            guard end < bytes.count else { throw error("a quote never ends", at: start) }
            return Word(content: start + 1..<end, range: start..<end + 1, startsLine: startsLine)
        }
        while end < bytes.count, !bytes[end].isGameWhitespace {
            if hasScriptComments, bytes[end] == UInt8(ascii: ";") { break }
            end += 1
        }
        return Word(content: start..<end, range: start..<end, startsLine: startsLine)
    }

    /// Returns where the spaces and comments after ``offset`` end, and whether they hold a line break.
    private func endOfGap() -> (end: Int, hasLineBreak: Bool) {
        var position = offset
        var hasLineBreak = false
        while position < bytes.count {
            if bytes[position].isGameWhitespace {
                if bytes[position] == UInt8(ascii: "\n") { hasLineBreak = true }
                position += 1
            } else if startsLineComment(at: position) {
                while position < bytes.count, bytes[position] != UInt8(ascii: "\n") { position += 1 }
            } else if hasScriptComments, isPair(UInt8(ascii: "/"), UInt8(ascii: "*"), at: position) {
                position += 2
                while position < bytes.count, !isPair(UInt8(ascii: "*"), UInt8(ascii: "/"), at: position) {
                    if bytes[position] == UInt8(ascii: "\n") { hasLineBreak = true }
                    position += 1
                }
                position = min(position + 2, bytes.count)
            } else {
                break
            }
        }
        return (position, hasLineBreak)
    }

    /// Returns `true` if a comment that runs to the end of its line starts at a position; otherwise, `false`.
    ///
    /// - Parameter position: The position, inside the file.
    /// - Returns: `true` if a comment starts there.
    private func startsLineComment(at position: Int) -> Bool {
        let byte = bytes[position]
        if hasScriptComments, byte == UInt8(ascii: ";") || byte == UInt8(ascii: "#") { return true }
        return isPair(UInt8(ascii: "/"), UInt8(ascii: "/"), at: position)
    }

    /// Returns `true` if two given bytes are at a position; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - first: The first byte.
    ///   - second: The second byte.
    ///   - position: The position.
    /// - Returns: `true` if both bytes are there.
    private func isPair(_ first: UInt8, _ second: UInt8, at position: Int) -> Bool {
        position + 1 < bytes.count && bytes[position] == first && bytes[position + 1] == second
    }
}
