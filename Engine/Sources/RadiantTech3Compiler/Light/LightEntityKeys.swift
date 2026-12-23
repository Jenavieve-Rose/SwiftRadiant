// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ValueForKey, FloatForKey and GetVectorForKey, id's common/bspfile.c
import RadiantFoundation
import RadiantMap

extension MapEntity {
    /// Returns a key's value as a number the way C's `atof` reads it (`FloatForKey`).
    ///
    /// Leading spaces are skipped and the longest number at the start is read; a missing key or text that
    /// doesn't start with a number gives 0.
    ///
    /// - Parameter key: The key.
    /// - Returns: The number.
    func lightFloat(_ key: String) -> Float { Float(lightDouble(key)) }

    /// Returns a key's value as `atof` returns it, before any store to a `float`.
    ///
    /// - Parameter key: The key.
    /// - Returns: The number, or 0 as for ``lightFloat(_:)``.
    func lightDouble(_ key: String) -> Double {
        guard let value = value(forKey: key) else { return 0 }
        return Self.leadingNumbers(in: value, count: 1).first ?? 0
    }

    /// Returns a key's value as three numbers (`GetVectorForKey`).
    ///
    /// Numbers that are missing are 0, as `sscanf` leaves them in id's zeroed vector.
    ///
    /// - Parameter key: The key.
    /// - Returns: The vector.
    func lightVector(_ key: String) -> Vector3 {
        guard let value = value(forKey: key) else { return .zero }
        let numbers = Self.leadingNumbers(in: value, count: 3)
        var vector = Vector3.zero
        for (index, number) in numbers.enumerated() { vector[index] = Float(number) }
        return vector
    }

    /// Returns whether a key is present with a non-empty value.
    ///
    /// - Parameter key: The key.
    /// - Returns: Whether `ValueForKey` gives a non-empty string.
    func hasLightKey(_ key: String) -> Bool {
        !(value(forKey: key) ?? "").isEmpty
    }

    /// Reads numbers separated by white space from the start of a text, stopping at the first that isn't one.
    ///
    /// Each number is read as a `double`, as `atof` and `%lf` do.
    ///
    /// - Parameters:
    ///   - text: The text.
    ///   - count: The most numbers to read.
    /// - Returns: The numbers read.
    static func leadingNumbers(in text: String, count: Int) -> [Double] {
        var numbers: [Double] = []
        let bytes = Array(text.utf8)
        var index = 0
        while numbers.count < count {
            while index < bytes.count && (bytes[index] == 0x20 || (0x09...0x0D).contains(bytes[index])) {
                index += 1
            }
            var end = index
            if end < bytes.count && (bytes[end] == 0x2B || bytes[end] == 0x2D) { end += 1 }
            var digits = 0
            while end < bytes.count && (0x30...0x39).contains(bytes[end]) {
                end += 1
                digits += 1
            }
            if end < bytes.count && bytes[end] == 0x2E {
                end += 1
                while end < bytes.count && (0x30...0x39).contains(bytes[end]) {
                    end += 1
                    digits += 1
                }
            }
            if digits == 0 { break }
            end = exponentEnd(bytes, end)
            guard let number = Double(String(decoding: bytes[index..<end], as: UTF8.self)) else { break }
            numbers.append(number)
            index = end
        }
        return numbers
    }

    /// Returns where an exponent after a number's digits ends, or the given position when none follows.
    ///
    /// - Parameters:
    ///   - bytes: The text.
    ///   - start: The position after the digits.
    /// - Returns: The position after the exponent.
    private static func exponentEnd(_ bytes: [UInt8], _ start: Int) -> Int {
        guard start < bytes.count, bytes[start] == 0x65 || bytes[start] == 0x45 else { return start }
        var end = start + 1
        if end < bytes.count && (bytes[end] == 0x2B || bytes[end] == 0x2D) { end += 1 }
        let digitsStart = end
        while end < bytes.count && (0x30...0x39).contains(bytes[end]) { end += 1 }
        return end > digitsStart ? end : start
    }
}
