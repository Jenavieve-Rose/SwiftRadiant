// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantScripts

/// Reading a script: words, labels, and what stops the game from reading it (T5.3).
@Suite("Scripts")
struct ScriptTests {
    /// Returns a script.
    ///
    /// - Parameter text: Its text.
    /// - Returns: The script, called `maps/test.scr`.
    private func script(_ text: String) -> Script { Script(contents: Array(text.utf8), file: "maps/test.scr") }

    /// Returns the lines and messages of problems.
    ///
    /// - Parameter problems: The problems.
    /// - Returns: `line: message` for each.
    private func words(_ problems: [ScriptProblem]) -> [String] { problems.map { "\($0.line): \($0.message)" } }

    @Test("Lines have their words, without comments, whatever ends them", arguments: ["\n", "\r\n"])
    func lines(end: String) {
        let text = [
            "start: // the first", "", "  $door moveto \"0 0 64\"  ; up", "level.count = 1 # one", "wait 1//now",
            #"print "a \"b\"\n""#, "end",
        ].joined(separator: end)
        let read = script(text)
        #expect(read.lines.map(\.number) == [1, 3, 4, 5, 6, 7])
        #expect(
            read.lines.map(\.words) == [
                ["start:"], ["$door", "moveto", "0 0 64"], ["level.count", "=", "1"], ["wait", "1"],
                ["print", "a \"b\"\n"], ["end"],
            ])
        #expect(read.labels == ["start": 1] && read.problems.isEmpty)
        #expect(read.hasLabel("start") && read.hasLabel("start:") && !read.hasLabel("Start") && !read.hasLabel(""))
    }

    @Test("Nothing in an empty file, and any bytes at all can be read")
    func anything() {
        #expect(script("").lines.isEmpty && script("").problems.isEmpty)
        #expect(script(" \r\n// only this").lines.isEmpty)
        #expect(script("\\").lines.map(\.words) == [["\\"]])
        var random = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            let common: [UInt8] = Array("\"\\\n\r:;#/ $a".utf8)
            let bytes = (0..<Int.random(in: 1...60, using: &random)).map { _ in
                Bool.random(using: &random) ? common.randomElement(using: &random)! : UInt8.random(in: 0...255)
            }
            let read = Script(contents: bytes, file: "random")
            #expect(read.lines.allSatisfy { !$0.words.isEmpty })
        }
    }

    @Test("What the game can't read is named with its line, and the rest is still read")
    func unreadable() {
        let long = String(repeating: "x", count: 256)
        let read = script("one:\nprint \"open\n\(long) 1\nprint \"\(long)\"\ntwo:\nprint \"last")
        #expect(
            words(read.problems) == [
                "2: The text has no closing quote, so the game can’t read the script",
                "3: A word is longer than 255 letters, so the game can’t read the script",
                "4: A word is longer than 255 letters, so the game can’t read the script",
                "6: The text has no closing quote, so the game can’t read the script",
            ])
        #expect(read.labels == ["one": 1, "two": 5])
        #expect(script(String(long.dropLast())).problems.isEmpty)
    }

    @Test("A label that is there twice, and words after one, are named")
    func labels() {
        let read = script("one:\nend\none:\nend\ntwo: print hello\n")
        #expect(
            words(read.problems) == [
                "3: The label “one” is on line 1 too, and only that one counts",
                "5: What follows the label “two” on its line is never run",
            ])
        #expect(read.labels == ["one": 1, "two": 5])
    }
}
