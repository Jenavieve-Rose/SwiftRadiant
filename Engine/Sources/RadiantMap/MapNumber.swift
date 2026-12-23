// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Parse1DMatrix and Parse2DMatrix, id's common/scriplib.c, and ParseRawBrush, id's q3map/map.c

import RadiantFoundation

/// How numbers in a map file are read and written.
enum MapNumber {
    /// Reads a number that must follow on the current line, as `atof` reads it (`Parse1DMatrix`,
    /// `common/scriplib.c`; `ParseRawBrush`, `q3map/map.c`).
    ///
    /// - Parameter tokenizer: The reader.
    /// - Returns: The number, or 0 for a word that starts with none.
    /// - Throws: ``MalformedDataError`` when the line ends first.
    static func read(from tokenizer: inout MapTokenizer) throws(MalformedDataError) -> Double {
        try tokenizer.required(crossingLines: false).doublePrefix
    }

    /// Reads an integer that must follow on the current line, as `atoi` reads it.
    ///
    /// - Parameter tokenizer: The reader.
    /// - Returns: The integer, or 0 for a word that starts with none.
    /// - Throws: ``MalformedDataError`` when the line ends first.
    static func readInteger(from tokenizer: inout MapTokenizer) throws(MalformedDataError) -> Int32 {
        try tokenizer.required(crossingLines: false).integerPrefix
    }

    /// Reads `( a b c … )`, a parenthesised run of numbers (`Parse1DMatrix`).
    ///
    /// - Parameters:
    ///   - count: The number of numbers.
    ///   - tokenizer: The reader, before the opening parenthesis.
    /// - Returns: The numbers.
    /// - Throws: ``MalformedDataError`` when a parenthesis or number is missing.
    static func readMatrix(count: Int, from tokenizer: inout MapTokenizer) throws(MalformedDataError) -> [Double] {
        try tokenizer.expect("(")
        var numbers: [Double] = []
        for _ in 0..<count { numbers.append(try read(from: &tokenizer)) }
        try tokenizer.expect(")")
        return numbers
    }

    /// Returns the shortest text that reads back as the same number.
    ///
    /// - Parameter value: The number.
    /// - Returns: An integer without a point when the number is whole, else Swift's shortest round-trip form.
    static func text(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return String(value)
    }
}
