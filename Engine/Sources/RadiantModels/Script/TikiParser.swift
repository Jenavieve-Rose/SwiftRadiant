// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `tiki.cpp` `Parser`
import RadiantFoundation

/// The parser of the flattened words of a `.tik` file: the top-level sections and the helpers every section uses.
struct TikiParser {
    /// The words.
    var cursor: TikiCursor

    /// The files the words came from, in the order they were opened.
    let files: [String]

    /// What has been read so far.
    var definition: TikiModelDefinition

    /// Reads every section (`Parser::run`).
    mutating func run() throws(MalformedDataError) {
        while let word = cursor.next() {
            switch word.text.lowercasedASCII {
            case "tiki":
                continue
            case "setup":
                try open()
                try readSetup()
            case "init":
                try open()
                try readInit()
            case "animations":
                try open()
                try readAnimations()
            default:
                if word.isBrace("}") {
                    warn(word, "stray } at the top level")
                } else {
                    unknown(word, "unknown section '\(word.text)'")
                    skipLineOrBlock()
                }
            }
        }
    }

    /// Returns the error for the place the cursor is at (`Parser::err`).
    ///
    /// - Parameter message: What is wrong.
    /// - Returns: The error.
    func failure(_ message: String) -> MalformedDataError {
        let token = cursor.peek ?? cursor.last
        let file = token.flatMap { files.indices.contains($0.file) ? files[$0.file] : nil } ?? definition.name
        return MalformedDataError(
            file: file, section: "tiki", offset: token?.offset ?? 0,
            reason: "line \(cursor.line): \(message)")
    }

    /// Records a problem in the file of a word.
    private func problem(_ word: TikiToken, _ message: String) -> TikiProblem {
        TikiProblem(file: files[word.file], line: word.line, message: message)
    }

    /// Records structure the parser tolerated.
    mutating func warn(_ word: TikiToken, _ message: String) {
        definition.warnings.append(problem(word, message))
    }

    /// Records a keyword the parser doesn't know.
    mutating func unknown(_ word: TikiToken, _ message: String) {
        definition.unknown.append(problem(word, message))
    }

    /// Records that the end of the file closed a block, as the retail parser allowed (`closedByEnd`).
    ///
    /// The reference names the last file opened, which is an included file when the last block's words came from
    /// one, and the line of the last word read.
    mutating func closedByEnd(_ what: String) {
        let file = files.last ?? definition.name
        definition.warnings.append(
            TikiProblem(file: file, line: cursor.line, message: "\(what) closed by the end of the file"))
    }

    /// Reads the `{` that opens a block.
    mutating func open() throws(MalformedDataError) {
        guard let word = cursor.next(), word.text == "{" else { throw failure("expected {") }
    }

    /// Reads the rest of the line, and a block that follows it, without using them.
    mutating func skipLineOrBlock() {
        _ = cursor.restOfLine()
        if cursor.isOpen {
            _ = cursor.next()
            cursor.skipBlock()
        }
    }

    /// Reads a float (`ParseFloat`).
    ///
    /// - Parameter text: A word.
    /// - Returns: The number.
    /// - Throws: ``MalformedDataError`` when the word isn't a finite number.
    func number(_ text: String) throws(MalformedDataError) -> Float {
        guard let value = Float(text), value.isFinite else { throw failure("'\(text)' is not a number") }
        return value
    }

    /// Reads an integer (`ParseInt`), or `nil` when the word isn't one that fits 32 bits.
    static func integer(_ text: String) -> Int? {
        Int32(text).map(Int.init)
    }
}
