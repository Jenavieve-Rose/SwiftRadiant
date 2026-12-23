// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

/// Numbers in a map that is edited: read exactly, and written the way the file writes them.
enum MapNumberText {
    /// The powers of ten that a `Double` holds exactly, up to the most that a short number needs.
    private static let powersOfTen: [Double] = [
        1, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15,
    ]

    /// Reads a word as a number.
    ///
    /// - Parameters:
    ///   - bytes: The file.
    ///   - range: The word's place.
    /// - Returns: The nearest number a `Double` can hold, or `nil` when the word isn't a decimal number.
    static func number(in bytes: [UInt8], _ range: Range<Int>) -> Double? {
        var position = range.lowerBound
        var isNegative = false
        if position < range.upperBound, bytes[position] == UInt8(ascii: "-") || bytes[position] == UInt8(ascii: "+") {
            isNegative = bytes[position] == UInt8(ascii: "-")
            position += 1
        }
        var digits: UInt64 = 0
        var digitCount = 0
        var decimals = 0
        var hasPoint = false
        while position < range.upperBound, digitCount <= 15 {
            let byte = bytes[position]
            if byte == UInt8(ascii: "."), !hasPoint {
                hasPoint = true
            } else if (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) {
                digits = digits * 10 + UInt64(byte - UInt8(ascii: "0"))
                digitCount += 1
                if hasPoint { decimals += 1 }
            } else {
                break
            }
            position += 1
        }
        // Up to 15 digits and the power of ten are both exact, so one division rounds correctly.
        if position == range.upperBound, digitCount > 0, digitCount <= 15 {
            let value = Double(digits) / powersOfTen[decimals]
            return isNegative ? -value : value
        }
        return longNumber(in: bytes, range)
    }

    /// Reads a number with an exponent or many digits.
    ///
    /// - Parameters:
    ///   - bytes: The file.
    ///   - range: The word's place.
    /// - Returns: The number, or `nil` when the word isn't a decimal number.
    private static func longNumber(in bytes: [UInt8], _ range: Range<Int>) -> Double? {
        let allowed = bytes[range].allSatisfy { byte in
            (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
                || [UInt8(ascii: "."), UInt8(ascii: "-"), UInt8(ascii: "+"), UInt8(ascii: "e"), UInt8(ascii: "E")]
                    .contains(byte)
        }
        guard allowed, let value = Double(String(gameBytes: bytes[range])), value.isFinite else { return nil }
        return value
    }
}
