// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

/// A word, a quoted text or a sign in an `.fgd` file.
///
/// ```swift
/// let tokens = FGDToken.tokens(of: Array("@PointClass = light []".utf8))
/// ```
struct FGDToken: Equatable {
    /// The word, or the text without its quotes.
    let text: String

    /// Whether it stood in quotes.
    let isText: Bool

    /// The line it is on, counted from 1.
    let line: Int

    /// The signs that stand by themselves.
    private static let signs = Set("@()[]{}=:,+".utf8)

    /// Splits a file into words.
    ///
    /// - Parameter bytes: The file.
    /// - Returns: The words, without comments.
    static func tokens(of bytes: [UInt8]) -> [FGDToken] {
        var tokens: [FGDToken] = []
        var (index, line) = (0, 1)
        while index < bytes.count {
            let byte = bytes[index]
            if byte == UInt8(ascii: "\n") { line += 1 }
            if byte.isGameWhitespace && byte < 128 {
                index += 1
            } else if byte == UInt8(ascii: "/"), index + 1 < bytes.count, bytes[index + 1] == byte {
                index = bytes[index...].firstIndex(of: UInt8(ascii: "\n")) ?? bytes.count
            } else if byte == UInt8(ascii: "\"") {
                let end = bytes[(index + 1)...].firstIndex(of: byte) ?? bytes.count
                tokens.append(FGDToken(text: String(gameBytes: bytes[(index + 1)..<end]), isText: true, line: line))
                line += bytes[index..<end].count { $0 == UInt8(ascii: "\n") }
                index = end + 1
            } else if signs.contains(byte) {
                tokens.append(FGDToken(text: String(gameBytes: [byte]), isText: false, line: line))
                index += 1
            } else {
                let end = bytes[index...].firstIndex { ends($0) } ?? bytes.count
                tokens.append(FGDToken(text: String(gameBytes: bytes[index..<end]), isText: false, line: line))
                index = end
            }
        }
        return tokens
    }

    /// Returns `true` if a byte can't be part of a word; otherwise, `false`.
    ///
    /// - Parameter byte: The byte.
    /// - Returns: `true` for space, quotes and signs.
    private static func ends(_ byte: UInt8) -> Bool {
        (byte.isGameWhitespace && byte < 128) || byte == UInt8(ascii: "\"") || signs.contains(byte)
    }
}

/// A place in the words of an `.fgd` file.
///
/// ```swift
/// try cursor.expect("[")
/// while !cursor.skip("]") { try readKey() }
/// ```
struct FGDCursor {
    /// The file's words.
    let tokens: [FGDToken]

    /// The file's path, for problems.
    let file: String

    /// The position of the next word.
    private var index = 0

    /// Creates a cursor at the start of a file.
    ///
    /// - Parameters:
    ///   - tokens: The file's words.
    ///   - file: The file's path.
    init(tokens: [FGDToken], file: String) {
        self.tokens = tokens
        self.file = file
    }

    /// The next word, or `nil` at the end.
    private var next: FGDToken? { index < tokens.count ? tokens[index] : nil }

    /// The next word's line, or the last word's at the end.
    var line: Int { next?.line ?? tokens.last?.line ?? 1 }

    /// Returns a problem at the next word.
    ///
    /// - Parameter wanted: What should have stood there.
    /// - Returns: The problem.
    private func problem(wanted: String) -> EntityProblem {
        let found = next.map { "\($0.text)" } ?? "the end of the file"
        return EntityProblem(file: file, line: line, message: "expected \(wanted), found \(found)")
    }

    /// Moves to the next `@`, unless it is next already.
    ///
    /// - Returns: `false` if there is none.
    mutating func skipToStatement() -> Bool {
        while let token = next, token.isText || token.text != "@" { index += 1 }
        return next != nil
    }

    /// Returns `true` if a sign is next; otherwise, `false`.
    ///
    /// - Parameter sign: The sign.
    /// - Returns: `true` if it is next and not in quotes.
    func isNext(_ sign: String) -> Bool { next.map { !$0.isText && $0.text == sign } ?? false }

    /// Returns `true` if a word is next, in any case; otherwise, `false`.
    ///
    /// - Parameter word: The word.
    /// - Returns: `true` if it is next and not in quotes.
    func nextWord(is word: String) -> Bool { next.map { !$0.isText && $0.text.matchesIgnoringCase(word) } ?? false }

    /// Moves past a sign if it is next.
    ///
    /// - Parameter sign: The sign.
    /// - Returns: `true` if it was next.
    mutating func skip(_ sign: String) -> Bool {
        guard isNext(sign) else { return false }
        index += 1
        return true
    }

    /// Moves past a sign.
    ///
    /// - Parameter sign: The sign.
    /// - Throws: ``EntityProblem`` when something else is next.
    mutating func expect(_ sign: String) throws(EntityProblem) {
        guard skip(sign) else { throw problem(wanted: sign) }
    }

    /// Reads a word or a text, but not a sign.
    ///
    /// - Returns: The word.
    /// - Throws: ``EntityProblem`` at a sign or the end of the file.
    mutating func word() throws(EntityProblem) -> String {
        guard let token = next, token.isText || !"@()[]{}=:,+".contains(token.text) else {
            throw problem(wanted: "a word")
        }
        index += 1
        return token.text
    }

    /// Reads a text, which can be several joined with `+`.
    ///
    /// - Returns: The whole text.
    /// - Throws: ``EntityProblem`` at a sign or the end of the file.
    mutating func joinedText() throws(EntityProblem) -> String {
        var text = try word()
        while skip("+") { text += try word() }
        return text
    }

    /// Reads everything in a pair of round brackets, the brackets inside it included.
    ///
    /// - Returns: The words between the outer brackets.
    /// - Throws: ``EntityProblem`` when they never close, or a new statement begins first.
    mutating func bracketed() throws(EntityProblem) -> [FGDToken] {
        try expect("(")
        var words: [FGDToken] = []
        var depth = 1
        while let token = next, token.isText || token.text != "@" {
            index += 1
            if !token.isText, token.text == "(" { depth += 1 }
            if !token.isText, token.text == ")" { depth -= 1 }
            if depth == 0 { return words }
            words.append(token)
        }
        throw problem(wanted: ")")
    }
}
