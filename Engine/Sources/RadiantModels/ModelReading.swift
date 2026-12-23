// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `ReadFixedString`, `RangeOk` and `IndexOk` in the reference's `engine/formats/src/util.h`
import RadiantFoundation

extension BinaryReader {
    /// Reads a zero-padded name from a field of fixed width, which must hold a terminating zero
    /// (`ReadFixedString`).
    ///
    /// - Parameters:
    ///   - width: The field's size in bytes, all of which are consumed.
    ///   - what: What the name belongs to, for the error.
    /// - Returns: The text before the first zero byte.
    /// - Throws: ``MalformedDataError`` when too few bytes are left or the field has no zero byte.
    mutating func readModelName(width: Int, of what: String) throws(MalformedDataError) -> String {
        let start = self
        let field = try readBytes(width)
        guard let end = field.firstIndex(of: 0) else {
            throw start.malformed("\(what) name is not terminated")
        }
        return String(gameBytes: field[..<end])
    }

    /// Reads a count or offset stored as a 32-bit signed integer.
    ///
    /// - Returns: The value, widened.
    /// - Throws: ``MalformedDataError`` when fewer than four bytes are left.
    mutating func readInt() throws(MalformedDataError) -> Int {
        Int(try read(Int32.self))
    }
}

/// Model-file range checks shared by the decoders.
enum ModelRange {
    /// Returns whether `count` bytes or items starting at `first` lie inside `0..<total` (`RangeOk`).
    ///
    /// - Parameters:
    ///   - first: The first position.
    ///   - count: The number of positions.
    ///   - total: The size of the whole.
    /// - Returns: `true` when the range fits, with no overflow.
    static func fits(_ first: Int, count: Int, within total: Int) -> Bool {
        first >= 0 && count >= 0 && first <= total && count <= total - first
    }

    /// Returns whether an index lies in `0..<total` (`IndexOk`).
    ///
    /// - Parameters:
    ///   - index: The index.
    ///   - total: The number of items.
    /// - Returns: `true` when the index is in range.
    static func contains(_ index: Int, below total: Int) -> Bool {
        index >= 0 && index < total
    }
}
