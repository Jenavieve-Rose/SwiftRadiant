// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: game/fgame/gamescript.cpp (GameScript::FindLabels), game/fgame/scriptmaster.cpp (ScriptThread::Execute)
import RadiantFoundation

/// Something in a script that the game can't do, or will not do as it seems.
///
/// ```swift
/// print("\(problem.file), line \(problem.line): \(problem.message)")
/// ```
public struct ScriptProblem: Hashable, Sendable {
    /// The script's path among the game's files.
    public let file: String

    /// The number of the line, from 1.
    public let line: Int

    /// What is wrong, as a sentence without a full stop.
    public let message: String
}

/// A script of the game: its lines and labels, and what is wrong with its writing.
///
/// A script that the game couldn't read is read as far as possible, so that all of its problems can be shown.
/// ``ScriptChecker`` looks at what the lines say.
///
/// ```swift
/// let script = Script(contents: bytes, file: "maps/cemetery.scr")
/// script.hasLabel("lightning_thread")  // true
/// ```
public struct Script: Equatable, Sendable {
    /// A line with words.
    public struct Line: Equatable, Sendable {
        /// Its number, from 1.
        public let number: Int

        /// Its words, without comments and quotation marks; at least one.
        public let words: [String]
    }

    /// The most words of a line that the game looks at.
    static let maximumWordCount = 20

    /// The script's path among the game's files.
    public let file: String

    /// The lines that have words, from top to bottom.
    public private(set) var lines: [Line] = []

    /// The lines of the labels, by the label without its colon.
    public private(set) var labels: [String: Int] = [:]

    /// What the game can't read, or leaves out, in the order of the lines.
    public private(set) var problems: [ScriptProblem] = []

    /// Reads a script.
    ///
    /// - Parameters:
    ///   - contents: The file.
    ///   - file: Its path among the game's files.
    public init(contents: [UInt8], file: String) {
        self.file = file
        var reader = ScriptWordReader(contents)
        while reader.hasWord(acrossLines: true) {
            let number = reader.line
            var words: [String] = []
            do throws(ScriptWordReader.Failure) {
                repeat { words.append(try reader.word()) } while reader.hasWord(acrossLines: false)
            } catch {
                report(
                    error == .openText
                        ? "The text has no closing quote, so the game can’t read the script"
                        : "A word is longer than \(ScriptWordReader.maximumLength) letters, so the game can’t read the script",
                    line: number)
                reader.skipToEndOfLine()
            }
            if !words.isEmpty { add(Line(number: number, words: words)) }
        }
    }

    /// Returns whether the script has a label.
    ///
    /// - Parameter label: The label, with or without its colon.
    /// - Returns: `true` if there is such a label in the same letters; otherwise, `false`.
    public func hasLabel(_ label: String) -> Bool { labels[Self.name(ofLabel: label) ?? label] != nil }

    /// Returns the name of a label from the word that marks it.
    ///
    /// - Parameter word: A word.
    /// - Returns: The word without its colon, or `nil` when it marks no label.
    static func name(ofLabel word: String) -> String? {
        word.utf8.count > 1 && word.hasSuffix(":") ? String(word.dropLast()) : nil
    }

    /// Adds a line, and its labels.
    ///
    /// The game takes every word with a colon at its end for a label, wherever it is.
    ///
    /// - Parameter line: The line.
    private mutating func add(_ line: Line) {
        lines.append(line)
        for word in line.words {
            guard let name = Self.name(ofLabel: word) else { continue }
            if let first = labels[name] {
                report("The label “\(name)” is on line \(first) too, and only that one counts", line: line.number)
            } else {
                labels[name] = line.number
            }
        }
        if line.words.count > 1, let name = Self.name(ofLabel: line.words[0]) {
            report("What follows the label “\(name)” on its line is never run", line: line.number)
        }
        if line.words.count > Self.maximumWordCount {
            report(
                "The line has more than \(Self.maximumWordCount) words, and the game leaves the rest out",
                line: line.number)
        }
    }

    /// Notes a problem.
    ///
    /// - Parameters:
    ///   - message: What is wrong.
    ///   - line: The number of the line.
    private mutating func report(_ message: String, line: Int) {
        problems.append(ScriptProblem(file: file, line: line, message: message))
    }
}
