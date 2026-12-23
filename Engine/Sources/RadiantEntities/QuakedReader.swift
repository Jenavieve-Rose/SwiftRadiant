// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `Eclass_InitFromText`, GtkRadiant's radiant/eclass_def.cpp, for the header line
import RadiantFoundation

/// The reader of `QUAKED` comments, which describe entities in game code, TIKI files and `.def` files.
///
/// id's level editor read them straight from the game's source. A comment begins with a header line:
///
/// ```
/// /*QUAKED func_door (0 .5 .8) ? START_OPEN x CRUSHER
/// /*QUAKED light (0 1 0) (-8 -8 -8) (8 8 8) START_OFF
/// ```
///
/// That is the name, the colour, `?` for an entity made of brushes or two corners of a box, and the names of the
/// spawn flags from the lowest bit up, where `x` and `-` are bits without a use. ``QuakedBody`` reads the lines
/// under it.
///
/// ```swift
/// let file = QuakedReader.read(bytes, file: "g_func.c")
/// ```
public enum QuakedReader {
    /// The word that marks a comment as a description.
    private static let mark = Array("QUAKED".utf8)

    /// The end of a comment.
    private static let end = Array("*/".utf8)

    /// Reads every description in a file.
    ///
    /// - Parameters:
    ///   - contents: The file, which can hold anything else besides.
    ///   - file: The file's path, for the classes and the problems.
    /// - Returns: The classes, and the comments that couldn't be read.
    public static func read(_ contents: [UInt8], file: String) -> EntityFile {
        let bytes = contents.filter { $0 != UInt8(ascii: "\r") }
        var result = EntityFile()
        var (index, line) = (0, 1)
        while let start = find(mark, in: bytes, from: index) {
            line += bytes[index..<start].count { $0 == UInt8(ascii: "\n") }
            index = start + mark.count
            guard beginsComment(bytes, before: start) else { continue }
            // A shipped F.A.K.K.² file ends inside its comment, so the end of the file closes it too.
            let close = find(end, in: bytes, from: index) ?? bytes.count
            if close == bytes.count {
                result.problems.append(EntityProblem(file: file, line: line, message: "the comment never ends"))
            }
            let lines = bytes[index..<close].split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
            let text = lines.map { String(gameBytes: $0) }
            do {
                result.classes.append(try entityClass(header: text[0], body: text.dropFirst(), file: file, line: line))
            } catch {
                result.problems.append(error)
            }
            line += lines.count - 1
            index = min(close + end.count, bytes.count)
        }
        return result
    }

    /// Returns the next place where some bytes stand.
    ///
    /// - Parameters:
    ///   - pattern: The bytes to find.
    ///   - bytes: The bytes to look in.
    ///   - start: Where to begin.
    /// - Returns: The index of the first byte of the match, or `nil`.
    private static func find(_ pattern: [UInt8], in bytes: [UInt8], from start: Int) -> Int? {
        guard bytes.count - start >= pattern.count else { return nil }
        return (start...(bytes.count - pattern.count)).first { index in
            bytes[index] == pattern[0] && bytes[index..<index + pattern.count].elementsEqual(pattern)
        }
    }

    /// Returns `true` if nothing but space and asterisks stands between a place and the start of its comment;
    /// otherwise, `false`.
    ///
    /// - Parameters:
    ///   - bytes: The file.
    ///   - place: The index of the first byte after the space.
    /// - Returns: `true` if a comment begins there.
    private static func beginsComment(_ bytes: [UInt8], before place: Int) -> Bool {
        let filler = Array(" \t\n*".utf8)
        guard let last = bytes[..<place].lastIndex(where: { !filler.contains($0) }) else { return false }
        return bytes[last] == UInt8(ascii: "/") && bytes[last + 1] == UInt8(ascii: "*")
    }

    /// Reads one description.
    ///
    /// - Parameters:
    ///   - header: The first line, after the mark.
    ///   - body: The lines under it.
    ///   - file: The file's path.
    ///   - line: The number of the first line.
    /// - Returns: The class.
    /// - Throws: ``EntityProblem`` when the header isn't one.
    private static func entityClass(
        header: String, body: ArraySlice<String>, file: String, line: Int
    ) throws(EntityProblem) -> EntityClass {
        var scanner = HeaderScanner(text: header[...])
        let name = scanner.word()
        guard !name.isEmpty else { throw EntityProblem(file: file, line: line, message: "no name") }
        guard let color = scanner.vector() else {
            throw EntityProblem(file: file, line: line, message: "\(name) has no colour")
        }
        var shape = EntityClass.Shape.brush
        if !scanner.skip("?") {
            guard let minimum = scanner.vector(), let maximum = scanner.vector() else {
                throw EntityProblem(file: file, line: line, message: "\(name) has neither ? nor a box")
            }
            shape = .point(Bounds(minimum: minimum, maximum: maximum))
        }
        let words = scanner.text.split { $0.isWhitespace }.map(String.init)
        let flags = words.prefix(32).enumerated().compactMap { bit, word in
            ["x", "X", "-", "?"].contains(word) ? nil : EntityFlag(bit: bit, name: word, help: "")
        }
        let read = QuakedBody(lines: Array(body), flags: flags)
        return EntityClass(
            name: name, shape: shape, color: SIMD3(color.x, color.y, color.z), help: read.help, keys: read.keys,
            flags: read.flags, models: read.models, source: file, line: line)
    }
}

/// A reader of the words and vectors in a `QUAKED` comment's first line.
private struct HeaderScanner {
    /// What is left to read.
    var text: Substring

    /// Moves past spaces and tabs.
    private mutating func skipSpace() { text = text.drop { $0.isWhitespace } }

    /// Reads a word, which ends at a space or an opening bracket.
    ///
    /// - Returns: The word, or an empty string at the end of the line.
    mutating func word() -> String {
        skipSpace()
        let word = text.prefix { !$0.isWhitespace && $0 != "(" }
        text = text.dropFirst(word.count)
        return String(word)
    }

    /// Moves past a character if it is next.
    ///
    /// - Parameter character: The character.
    /// - Returns: `true` if it was next.
    mutating func skip(_ character: Character) -> Bool {
        skipSpace()
        guard text.first == character else { return false }
        text = text.dropFirst()
        return true
    }

    /// Reads three numbers in brackets.
    ///
    /// - Returns: The numbers, or `nil` when there aren't three.
    mutating func vector() -> Vector3? {
        guard skip("("), let close = text.firstIndex(of: ")") else { return nil }
        let numbers = text[..<close].split { $0.isWhitespace || $0 == "," }.compactMap { Float($0) }
        text = text[text.index(after: close)...]
        return numbers.count == 3 ? Vector3(numbers[0], numbers[1], numbers[2]) : nil
    }
}
