// SPDX-License-Identifier: GPL-2.0-or-later

/// A condensed row trace from the reference's own source, as `Reference/traces.py` writes it.
///
/// A capture program prints one row per input: the results' 32-bit patterns in hexadecimal. The fixture keeps,
/// for each section, the row count, an FNV-1a 64-bit digest of each block of 1,000 rows, and the first rows in
/// full. A test makes the same rows from the port and hands them to ``mismatches(in:rows:)``, which names the
/// first row shown or the first block that differs.
///
/// ```swift
/// let fixture = try TraceFixture(named: "random.txt")
/// #expect(fixture.mismatches(in: "random 1", rows: rows).isEmpty)
/// ```
public struct TraceFixture: Sendable {
    /// One section: what its rows must add up to.
    public struct Section: Sendable {
        /// How many rows the section has.
        public var rowCount = 0

        /// The digest of each block of ``TraceFixture/blockSize`` rows, in order.
        public var blockDigests: [String] = []

        /// The section's first rows, in full.
        public var shownRows: [String] = []
    }

    /// The rows a block digest covers.
    public static let blockSize = 1000

    /// The sections, by name.
    public let sections: [String: Section]

    /// Reads a fixture from the `Fixtures` folder beside the calling test file.
    ///
    /// - Parameters:
    ///   - name: The fixture's file name.
    ///   - testFile: The path of the test file. Leave it out.
    /// - Throws: The file system's error when the fixture can't be read.
    public init(named name: String, besideTestFile testFile: String = #filePath) throws {
        var sections: [String: Section] = [:]
        var current = ""
        for line in try ReferenceTrace.lines(ofFixture: name, besideTestFile: testFile) {
            if line.hasPrefix("# ") {
                current = String(line.dropFirst(2))
                sections[current] = Section()
            } else if line.hasPrefix("rows ") {
                sections[current]?.rowCount = Int(line.dropFirst(5)) ?? -1
            } else if line.hasPrefix("blocks ") {
                sections[current]?.blockDigests = line.dropFirst(7).split(separator: " ").map(String.init)
            } else if !line.isEmpty {
                sections[current]?.shownRows.append(String(line))
            }
        }
        self.sections = sections
    }

    /// Compares the port's rows for a section with the fixture's.
    ///
    /// - Parameters:
    ///   - name: The section's name, as the capture printed it.
    ///   - rows: The port's rows, in order.
    /// - Returns: Descriptions of what differs: empty when the rows match.
    public func mismatches(in name: String, rows: [String]) -> [String] {
        guard let section = sections[name] else { return ["no section \(name)"] }
        if rows.count != section.rowCount { return ["\(name): \(rows.count) rows, expected \(section.rowCount)"] }
        for (index, (row, expected)) in zip(rows, section.shownRows).enumerated() where row != expected {
            return ["\(name) row \(index): \(row), expected \(expected)"]
        }
        let digests = stride(from: 0, to: rows.count, by: Self.blockSize).map {
            Self.digest(rows[$0..<min($0 + Self.blockSize, rows.count)])
        }
        for (block, (digest, expected)) in zip(digests, section.blockDigests).enumerated() where digest != expected {
            return ["\(name): rows \(block * Self.blockSize)… differ (block digest \(digest), expected \(expected))"]
        }
        return digests.count == section.blockDigests.count ? [] : ["\(name): block count differs"]
    }

    /// FNV-1a, 64 bits, over rows each followed by a line break, as `traces.py` computes it.
    ///
    /// - Parameter rows: The rows.
    /// - Returns: Sixteen lowercase hexadecimal digits.
    public static func digest(_ rows: ArraySlice<String>) -> String {
        var value: UInt64 = 0xcbf2_9ce4_8422_2325
        for row in rows {
            for byte in row.utf8 { value = (value ^ UInt64(byte)) &* 0x100_0000_01b3 }
            value = (value ^ 0x0A) &* 0x100_0000_01b3
        }
        let digits = String(value, radix: 16)
        return String(repeating: "0", count: 16 - digits.count) + digits
    }
}

/// Builds one row of a trace: values written as eight hexadecimal digits each.
///
/// ```swift
/// var row = TraceRow()
/// row.append(1.0 as Float)  // "3f800000"
/// ```
public struct TraceRow: Sendable {
    /// The row so far.
    public private(set) var text = ""

    /// Creates an empty row.
    public init() {}

    /// Appends a float's bit pattern.
    ///
    /// - Parameter value: The value.
    public mutating func append(_ value: Float) { append(bits: value.bitPattern) }

    /// Appends a 32-bit integer.
    ///
    /// - Parameter value: The value.
    public mutating func append(_ value: Int32) { append(bits: UInt32(bitPattern: value)) }

    /// Appends floats' bit patterns.
    ///
    /// - Parameter values: The values, in order.
    public mutating func append(_ values: [Float]) { for value in values { append(value) } }

    /// Appends 32 bits as eight lowercase hexadecimal digits.
    ///
    /// - Parameter bits: The bits.
    private mutating func append(bits: UInt32) {
        let digits = String(bits, radix: 16)
        text += String(repeating: "0", count: 8 - digits.count) + digits
    }
}
