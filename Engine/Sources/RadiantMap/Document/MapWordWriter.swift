// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

/// Writes the words of one object in the style of an older text.
///
/// Word by word it follows that text: the spaces and comments between the words stay, and so does every word that
/// still says the same. Where the two part, such as in a patch that grew, it goes on in a plain layout.
struct MapWordWriter {
    /// The text that is followed.
    private var scanner: MapScanner

    /// A Boolean value that indicates whether the text still has the same words at the same places.
    private var isFollowing: Bool

    /// The text that was written.
    private var output: [UInt8] = []

    /// What goes between two words where nothing is followed.
    private var separator: [UInt8] = []

    /// The file's line break.
    private let lineBreak: [UInt8]

    /// What starts a comment.
    private let comments: MapDialect.Comments

    /// Returns the text of an object.
    ///
    /// - Parameters:
    ///   - words: The object's words.
    ///   - model: The text to follow, or `nil` for a plain layout.
    ///   - lineBreak: The file's line break.
    ///   - comments: What starts a comment.
    /// - Returns: The text, from the first word to the last.
    static func text(
        _ words: [MapWord], like model: ArraySlice<UInt8>?, lineBreak: String, comments: MapDialect.Comments
    ) -> [UInt8] {
        var writer = MapWordWriter(model: model, lineBreak: lineBreak, comments: comments)
        for word in words { writer.write(word) }
        return writer.output
    }

    /// Creates a writer.
    ///
    /// - Parameters:
    ///   - model: The text to follow, or `nil` for a plain layout.
    ///   - lineBreak: The file's line break.
    ///   - comments: What starts a comment.
    private init(model: ArraySlice<UInt8>?, lineBreak: String, comments: MapDialect.Comments) {
        scanner = MapScanner(bytes: Array(model ?? []), file: "", comments: comments)
        isFollowing = model != nil
        self.lineBreak = lineBreak.gameBytes
        self.comments = comments
    }

    /// Writes one word and what comes before it.
    ///
    /// - Parameter word: The word.
    private mutating func write(_ word: MapWord) {
        if case .lineBreak = word {
            separator = lineBreak
            return
        }
        let gapStart = scanner.offset
        let model = isFollowing ? try? scanner.take() : nil
        if case .symbol(let symbol) = word, let model, !scanner.matches(model, symbol) {
            isFollowing = false
        } else if model == nil {
            isFollowing = false
        }
        if isFollowing, let model {
            output += scanner.bytes[gapStart..<model.range.lowerBound]
            output += text(of: word, like: model)
        } else {
            output += separator + text(of: word, like: nil)
        }
        separator = [UInt8(ascii: " ")]
    }

    /// Returns a word's text.
    ///
    /// - Parameters:
    ///   - word: The word.
    ///   - model: The word it takes the place of, or `nil`.
    /// - Returns: The old word where it says the same, or else a new one in its style.
    private func text(of word: MapWord, like model: MapScanner.Word?) -> [UInt8] {
        let old = model.map { Array(scanner.bytes[$0.range]) }
        switch word {
        case .lineBreak: return lineBreak
        case .symbol(let symbol): return symbol.description.gameBytes
        case .number(let number):
            guard let model, let old else { return MapNumberText.text(number).gameBytes }
            if MapNumberText.number(in: scanner.bytes, model.content) == number { return old }
            return MapNumberText.text(number, decimals: MapNumberText.fixedDecimals(of: old)).gameBytes
        case .quoted(let text):
            if let model, let old, scanner.text(model) == text { return old }
            return Self.quoted(text)
        case .name(let name):
            if let model, let old, scanner.text(model) == name { return old }
            return isOneWord(name) ? name.gameBytes : Self.quoted(name)
        }
    }

    /// Returns a text in quotes.
    ///
    /// - Parameter text: The text, without quotes in it.
    /// - Returns: The text with quotes around it.
    private static func quoted(_ text: String) -> [UInt8] {
        [UInt8(ascii: "\"")] + text.gameBytes + [UInt8(ascii: "\"")]
    }

    /// Returns `true` if a name reads back whole without quotes; otherwise, `false`.
    ///
    /// - Parameter name: The name.
    /// - Returns: `true` if it needs no quotes.
    private func isOneWord(_ name: String) -> Bool {
        let bytes = name.gameBytes
        var scanner = MapScanner(bytes: bytes, file: "", comments: comments)
        guard let word = try? scanner.take() else { return false }
        return word.range == 0..<bytes.count && !["(", ")", "[", "]", "{", "}"].contains(name)
    }
}

extension MapNumberText {
    /// Returns a number's text.
    ///
    /// It never has an exponent, and it reads back as the same number.
    ///
    /// - Parameters:
    ///   - value: The number.
    ///   - decimals: The least number of decimals.
    /// - Returns: The shortest such text.
    static func text(_ value: Double, decimals: Int = 0) -> String {
        var text = value.magnitude < 1e15 && value == value.rounded() ? "\(Int64(value))" : plainText(value)
        guard decimals > 0 else { return text }
        let present = text.split(separator: ".").dropFirst().first?.count ?? 0
        if present == 0 { text += "." }
        return text + String(repeating: "0", count: max(0, decimals - present))
    }

    /// Returns the number of decimals of a word whose number of decimals is fixed, such as `0.00`.
    ///
    /// - Parameter word: The word.
    /// - Returns: The number of decimals, or 0 when the word doesn't end in a decimal 0.
    static func fixedDecimals(of word: [UInt8]) -> Int {
        guard let point = word.firstIndex(of: UInt8(ascii: ".")), word.last == UInt8(ascii: "0"),
            word[(point + 1)...].allSatisfy({ (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) })
        else { return 0 }
        return word.count - point - 1
    }

    /// Returns Swift's shortest text for a number, with its exponent worked in.
    ///
    /// - Parameter value: The number.
    /// - Returns: The text, without an exponent.
    private static func plainText(_ value: Double) -> String {
        let parts = "\(value.magnitude)".split(separator: "e")
        let sign = value < 0 ? "-" : ""
        guard parts.count == 2, let exponent = Int(parts[1]) else { return "\(value)" }
        let mantissa = parts[0].split(separator: ".")
        let whole = String(mantissa[0])
        let fraction = mantissa.count == 2 && mantissa[1] != "0" ? String(mantissa[1]) : ""
        if exponent < 0 {
            return sign + "0." + String(repeating: "0", count: -exponent - 1) + whole + fraction
        }
        return sign + whole + fraction + String(repeating: "0", count: max(0, exponent - fraction.count))
    }
}
