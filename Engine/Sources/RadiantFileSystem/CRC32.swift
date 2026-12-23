// SPDX-License-Identifier: GPL-2.0-or-later

/// A running CRC-32, the checksum ZIP archives store for each file.
///
/// Feed it a file's contents in order, in pieces of any size, then compare ``value`` with the archive's.
/// It takes eight bytes a step through eight tables ("slicing by eight"), which gives the same checksum as
/// zlib's byte-at-a-time loop several times faster: every file read from an archive is checked with it.
///
/// ```swift
/// var checksum = CRC32()
/// checksum.update(with: Array("123456789".utf8))
/// checksum.value  // 0xCBF43926
/// ```
public struct CRC32: Equatable, Sendable {
    /// The remainders of each byte value for the reversed polynomial 0xEDB88320, then seven more tables of 256,
    /// table *k* giving the remainder of a byte followed by *k* zero bytes.
    private static let remainders: [UInt32] = {
        let first: [UInt32] = (0..<256).map { byte in
            (0..<8).reduce(UInt32(byte)) { remainder, _ in
                remainder & 1 == 1 ? (remainder >> 1) ^ 0xEDB8_8320 : remainder >> 1
            }
        }
        var tables = first
        for table in 1..<8 {
            let previous = tables[((table - 1) * 256)..<(table * 256)]
            tables += previous.map { ($0 >> 8) ^ first[Int($0 & 0xFF)] }
        }
        return tables
    }()

    /// The inverted checksum of the bytes so far.
    private var state = UInt32.max

    /// Creates a checksum of no bytes.
    public init() {}

    /// The checksum of every byte so far, 0 when there is none.
    public var value: UInt32 { ~state }

    /// Adds the next bytes.
    ///
    /// ```swift
    /// checksum.update(with: piece)
    /// ```
    ///
    /// - Parameter bytes: The bytes that follow those already added.
    /// - Complexity: O(*n*), where *n* is the number of bytes.
    public mutating func update(with bytes: [UInt8]) {
        let table = Self.remainders.span
        let bytes = bytes.span
        var state = state
        var index = 0
        while index + 8 <= bytes.count {
            let low =
                state
                ^ (UInt32(bytes[index]) | UInt32(bytes[index + 1]) << 8 | UInt32(bytes[index + 2]) << 16
                    | UInt32(bytes[index + 3]) << 24)
            let high =
                table[3 * 256 + Int(bytes[index + 4])] ^ table[2 * 256 + Int(bytes[index + 5])]
                ^ table[256 + Int(bytes[index + 6])] ^ table[Int(bytes[index + 7])]
            state =
                table[7 * 256 + Int(low & 0xFF)] ^ table[6 * 256 + Int((low >> 8) & 0xFF)]
                ^ table[5 * 256 + Int((low >> 16) & 0xFF)] ^ table[4 * 256 + Int(low >> 24)] ^ high
            index += 8
        }
        while index < bytes.count {
            state = table[Int(UInt8(truncatingIfNeeded: state) ^ bytes[index])] ^ (state >> 8)
            index += 1
        }
        self.state = state
    }
}
