// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantMap

/// The map tokenizer's words, comments, lines and errors (`common/scriplib.c`).
@Suite("Map tokenizer")
struct MapTokenizerTests {
    /// Returns every word of a text.
    ///
    /// - Parameter text: The text.
    /// - Returns: The words in order.
    /// - Throws: ``MalformedDataError`` as the tokenizer throws it.
    func words(_ text: String) throws -> [String] {
        var tokenizer = MapTokenizer(bytes: Array(text.utf8), file: "test.map")
        var words: [String] = []
        while let word = try tokenizer.next() { words.append(word) }
        return words
    }

    @Test("Quoted text is one word; ; # and // start comments only at a word's start")
    func comments() throws {
        #expect(try words("\"a b\" c // d\n; e\n# f\ng") == ["a b", "c", "g"])
        #expect(try words("x#y a//b") == ["x#y", "a//b"])
        #expect(try words("ab;cd") == ["ab"])
        #expect(try words("{\n( 1 2 3 )\n}") == ["{", "(", "1", "2", "3", ")", "}"])
    }

    @Test("A block comment ends at */, even when it holds a lone * and a lone / (id's loop stops at either)")
    func blockComment() throws {
        #expect(try words("a /* b */ c") == ["a", "c"])
        #expect(try words("a /* x/y */ c") == ["a", "c"])
        #expect(try words("a /* x * y / z */ c") == ["a", "c"])
        #expect(try words("a /* never closed * /") == ["a"])
    }

    @Test("Asking twice for a word on the line, at the end of a face, says no both times (id's says yes)")
    func availableTwice() throws {
        var tokenizer = MapTokenizer(bytes: Array("( 0 0 0 ) tex\n}\n(".utf8), file: "test.map")
        for _ in 0..<6 { _ = try tokenizer.next() }
        #expect(try !tokenizer.hasWordOnLine())
        #expect(try !tokenizer.hasWordOnLine())
        #expect(try tokenizer.next() == "}")
        #expect(tokenizer.line == 2)
        #expect(throws: MalformedDataError.self) { try tokenizer.expect(")") }
        #expect(tokenizer.error("x").section == "line 3")
    }

    @Test("A word put back is read again; a word on the line is reported without being read")
    func ungetAndAvailable() throws {
        var tokenizer = MapTokenizer(bytes: Array("a b\nc".utf8), file: "test.map")
        #expect(try tokenizer.next() == "a")
        tokenizer.unget()
        #expect(try tokenizer.next() == "a")
        #expect(try tokenizer.hasWordOnLine())
        #expect(try tokenizer.next(crossingLines: false) == "b")
        #expect(try !tokenizer.hasWordOnLine())
        #expect(try tokenizer.next() == "c")
        #expect(tokenizer.line == 2)
        #expect(try tokenizer.next() == nil)
    }

    @Test("A word that must stay on its line throws at a line break, a comment or the end")
    func incompleteLine() throws {
        for text in ["a\nb", "a // b", "a"] {
            var tokenizer = MapTokenizer(bytes: Array(text.utf8), file: "test.map")
            _ = try tokenizer.next()
            #expect(throws: MalformedDataError.self) { try tokenizer.next(crossingLines: false) }
        }
        var tokenizer = MapTokenizer(bytes: Array("( 1 )".utf8), file: "test.map")
        #expect(throws: MalformedDataError.self) { try tokenizer.expect("{") }
    }

    @Test("A word of 1,024 bytes is too long; one of 1,023 is not")
    func tokenLimit() throws {
        #expect(try words(String(repeating: "x", count: 1023)).first?.count == 1023)
        #expect(throws: MalformedDataError.self) { try words(String(repeating: "x", count: 1024)) }
        #expect(throws: MalformedDataError.self) { try words("\"" + String(repeating: "x", count: 1024) + "\"") }
    }
}
