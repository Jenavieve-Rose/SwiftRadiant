// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the reference's `tiki.cpp` `Flattener`
import RadiantFoundation

/// Expands `$include` and `$define` of a `.tik` file into one list of words.
struct TikiFlattener {
    /// The words of every file, in order, with the defines applied.
    private(set) var tokens: [TikiToken] = []

    /// The files read, in the order they were opened.
    ///
    /// The first is the model's own file.
    private(set) var files: [String] = []

    /// The files `$include` named, as written after substitution.
    private(set) var includes: [String] = []

    /// The value of each `$define`, by name.
    private var defines: [String: String] = [:]

    /// The files being read now, outermost first, in lower case, to refuse a file that includes itself.
    private var stack: [String] = []

    /// Creates a flattener with nothing read.
    init() {}

    /// Reads a file and the files it includes.
    ///
    /// - Parameters:
    ///   - path: The file's game path.
    ///   - bytes: The file's contents.
    ///   - reader: Returns a file's contents by game path, or `nil` when there is none.
    ///   - depth: How many files include this one.
    /// - Throws: ``MalformedDataError`` when includes nest too deep or in a circle, a file can't be read or
    ///   split into words, or a `$include` or `$define` is incomplete.
    mutating func add(
        _ path: String, bytes: [UInt8], reader: (String) -> [UInt8]?, depth: Int
    ) throws(MalformedDataError) {
        let key = TikiScript.normalised(path)
        if let start = stack.firstIndex(of: key) {
            let chain = (stack[start...] + [key]).joined(separator: " -> ")
            throw problem(path, 0, "include cycle: \(chain)")
        }
        guard depth <= TikiScript.maximumIncludeDepth else {
            throw problem(path, 0, "includes nest deeper than \(TikiScript.maximumIncludeDepth)")
        }
        let words = try ScriptWords(bytes: bytes, file: path).words
        let index = files.count
        files.append(path)
        stack.append(key)
        defer { stack.removeLast() }
        var position = 0
        while position < words.count {
            let word = words[position]
            position += 1
            if !word.isQuoted, word.text.matchesIgnoringCase("$include") {
                try include(words, at: &position, after: word, path: path, reader: reader, depth: depth)
            } else if !word.isQuoted, word.text.matchesIgnoringCase("$define") {
                try define(words, at: &position, after: word, path: path)
            } else {
                tokens.append(
                    TikiToken(
                        text: substitute(word.text), line: word.line, offset: word.offset, isQuoted: word.isQuoted,
                        file: index))
            }
        }
    }

    /// Reads the file a `$include` names and adds it.
    private mutating func include(
        _ words: [ScriptWord], at position: inout Int, after word: ScriptWord, path: String,
        reader: (String) -> [UInt8]?, depth: Int
    ) throws(MalformedDataError) {
        guard position < words.count, words[position].line == word.line else {
            throw problem(path, word.offset, "$include without a file (line \(word.line))")
        }
        let target = substitute(words[position].text)
        position += 1
        includes.append(target)
        guard let bytes = reader(target) else {
            throw problem(path, words[position - 1].offset, "cannot read \(target)")
        }
        try add(target, bytes: bytes, reader: reader, depth: depth + 1)
    }

    /// Reads a `$define`: a name and a value of one or more words on the line.
    private mutating func define(
        _ words: [ScriptWord], at position: inout Int, after word: ScriptWord, path: String
    ) throws(MalformedDataError) {
        guard position + 1 < words.count, words[position].line == word.line, words[position + 1].line == word.line
        else {
            throw problem(path, word.offset, "$define needs a name and a value (line \(word.line))")
        }
        let name = words[position].text
        var value = substitute(words[position + 1].text)
        position += 2
        while position < words.count, words[position].line == word.line {
            value += " " + substitute(words[position].text)
            position += 1
        }
        defines[name] = value
    }

    /// Replaces `$name$` for every define, in the order of the names' bytes (a `std::map`).
    ///
    /// - Parameter text: A word.
    /// - Returns: The word with the defines applied.
    private func substitute(_ text: String) -> String {
        guard text.utf8.contains(UInt8(ascii: "$")) else { return text }
        var bytes = text.gameBytes
        let names = defines.keys.sorted { $0.gameBytes.lexicographicallyPrecedes($1.gameBytes) }
        for name in names {
            let key = Array("$".utf8) + name.gameBytes + Array("$".utf8)
            bytes = Self.replacing(key, with: (defines[name] ?? "").gameBytes, in: bytes)
        }
        return String(gameBytes: bytes)
    }

    /// Replaces each occurrence of a byte sequence, scanning on after the replacement.
    private static func replacing(_ key: [UInt8], with value: [UInt8], in bytes: [UInt8]) -> [UInt8] {
        var result: [UInt8] = []
        var index = 0
        while index < bytes.count {
            if bytes[index...].starts(with: key) {
                result += value
                index += key.count
            } else {
                result.append(bytes[index])
                index += 1
            }
        }
        return result
    }

    /// Returns the error for a file.
    private func problem(_ file: String, _ offset: Int, _ reason: String) -> MalformedDataError {
        MalformedDataError(file: file, section: "tiki", offset: offset, reason: reason)
    }
}
