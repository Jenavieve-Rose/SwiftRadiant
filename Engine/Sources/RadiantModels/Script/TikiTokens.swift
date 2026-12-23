// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `script.h` `ScriptCursor`

/// A word of a `.tik` file once includes are spliced in, with the file it came from.
struct TikiToken: Sendable {
    /// The word's text, with `$name$` replaced.
    var text: String

    /// The line the word is on, from 1.
    var line: Int

    /// The position of the word's first byte in its file.
    var offset: Int

    /// Whether the word was in quotes.
    var isQuoted: Bool

    /// The index of its file in the list of files read.
    var file: Int

    /// Whether the word is an unquoted brace of the given kind.
    func isBrace(_ brace: String) -> Bool { !isQuoted && text == brace }
}

/// A walk over the words of a flattened `.tik` file (`ScriptCursor`).
struct TikiCursor: Sendable {
    /// The words.
    private let tokens: [TikiToken]

    /// The index of the next word.
    private var position = 0

    /// Creates a cursor at the first word.
    ///
    /// - Parameter tokens: The words.
    init(tokens: [TikiToken]) { self.tokens = tokens }

    /// Whether every word has been read.
    var isAtEnd: Bool { position >= tokens.count }

    /// The next word, which must exist.
    var peek: TikiToken? { isAtEnd ? nil : tokens[position] }

    /// The word read last, or `nil` before the first.
    var last: TikiToken? { position > 0 ? tokens[position - 1] : nil }

    /// The line of the word read last (`ScriptCursor::line`).
    var line: Int { position > 0 ? tokens[position - 1].line : (tokens.first?.line ?? 0) }

    /// Whether the next word is an unquoted `{`.
    var isOpen: Bool { peek?.isBrace("{") ?? false }

    /// Whether the next word is on the line of the one read last, in the same file.
    var onSameLine: Bool {
        guard let next = peek, let previous = last else { return false }
        return next.line == previous.line && next.file == previous.file
    }

    /// Reads the next word.
    ///
    /// - Returns: The word, or `nil` at the end.
    mutating func next() -> TikiToken? {
        guard !isAtEnd else { return nil }
        defer { position += 1 }
        return tokens[position]
    }

    /// Reads the rest of the line, leaving out unquoted braces (`ScriptCursor::restOfLine`).
    ///
    /// - Returns: The texts of the words.
    mutating func restOfLine() -> [String] {
        var words: [String] = []
        while onSameLine, let next = peek, next.isQuoted || (next.text != "{" && next.text != "}") {
            words.append(next.text)
            position += 1
        }
        return words
    }

    /// Skips to the word after the `}` that closes the block just opened (`ScriptCursor::skipBlock`).
    mutating func skipBlock() {
        var depth = 1
        while let token = next() {
            if token.isQuoted { continue }
            if token.text == "{" {
                depth += 1
            } else if token.text == "}" {
                depth -= 1
                if depth == 0 { return }
            }
        }
    }
}
