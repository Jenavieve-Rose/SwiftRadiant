// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LumpLoader` in the reference's `engine/formats/src/bsp.cpp`
import RadiantFoundation

/// A map's bytes and directory, with the checks every lump's decoder shares.
///
/// A decoder asks for a lump's records here. The count is checked against the lump's limit before anything is
/// allocated from it, and a failure names the map, the lump and the byte offset of the record.
struct BSPLumpTable: Sendable {
    /// The whole file.
    let bytes: [UInt8]

    /// The file's path, for errors.
    let name: String

    /// The checked header.
    let header: BSPHeader

    /// The number of records in a lump; the header has already checked that the length is a whole number.
    ///
    /// - Parameter lump: The lump.
    /// - Returns: The count.
    func recordCount(_ lump: BSPLump) -> Int {
        header.lumps[lump.rawValue].length / lump.recordSize
    }

    /// Makes an error for a lump.
    ///
    /// - Parameters:
    ///   - lump: The lump.
    ///   - offset: The distance in bytes from the start of the file.
    ///   - reason: What is wrong.
    /// - Returns: The error.
    func error(_ lump: BSPLump, at offset: Int, _ reason: String) -> MalformedDataError {
        MalformedDataError(file: name, section: lump.name, offset: offset, reason: reason)
    }

    /// Checks a lump's count against its limit.
    ///
    /// - Parameter lump: The lump.
    /// - Returns: The count.
    /// - Throws: ``MalformedDataError`` when the count is over the limit.
    func checkedCount(_ lump: BSPLump) throws(MalformedDataError) -> Int {
        let count = recordCount(lump)
        guard count <= lump.limit else {
            throw error(
                lump, at: header.lumps[lump.rawValue].offset,
                "count \(count) exceeds the limit \(lump.limit)")
        }
        return count
    }

    /// Opens a reader over a lump's bytes.
    ///
    /// - Parameter lump: The lump.
    /// - Returns: The reader; empty when the lump has no bytes.
    /// - Throws: ``MalformedDataError`` when the lump is outside the file.
    func reader(_ lump: BSPLump) throws(MalformedDataError) -> BinaryReader {
        let location = header.lumps[lump.rawValue]
        guard location.length > 0 else {
            return BinaryReader([], file: name, section: lump.name, startingAt: location.offset)
        }
        let whole = BinaryReader(bytes, file: name)
        return try whole.section(lump.name, at: location.offset, count: location.length)
    }

    /// Reads a lump of bytes.
    ///
    /// - Parameter lump: The lump.
    /// - Returns: Its bytes.
    /// - Throws: ``MalformedDataError`` when the lump is over its limit.
    func byteRun(_ lump: BSPLump) throws(MalformedDataError) -> [UInt8] {
        _ = try checkedCount(lump)
        var reader = try reader(lump)
        return try reader.readBytes(reader.remaining)
    }

    /// Reads every record of a lump and checks each as it is read.
    ///
    /// - Parameters:
    ///   - lump: The lump.
    ///   - decode: Reads one record.
    ///   - check: Returns what is wrong with a record, given its index, or `nil` if it is fine.
    /// - Returns: The records.
    /// - Throws: ``MalformedDataError`` for a count over the limit, a bad record or a failed read.
    func records<Record>(
        _ lump: BSPLump,
        decode: (inout BinaryReader) throws(MalformedDataError) -> Record,
        check: (Record, Int) -> String? = { _, _ in nil }
    ) throws(MalformedDataError) -> [Record] {
        let count = try checkedCount(lump)
        var reader = try reader(lump)
        var records: [Record] = []
        records.reserveCapacity(count)
        for index in 0..<count {
            let start = reader.offset
            let record = try decode(&reader)
            if let reason = check(record, index) { throw error(lump, at: start, reason) }
            records.append(record)
        }
        return records
    }
}

/// Which of a record's numbers the file's `int` fields are, for the decoders.
extension BinaryReader {
    /// Reads a 32-bit signed number as an `Int`.
    ///
    /// - Returns: The number.
    /// - Throws: ``MalformedDataError`` when too few bytes are left.
    mutating func readInt() throws(MalformedDataError) -> Int {
        Int(try read(Int32.self))
    }

    /// Reads three 32-bit signed numbers.
    ///
    /// - Returns: The numbers.
    /// - Throws: ``MalformedDataError`` when too few bytes are left.
    mutating func readIntVector() throws(MalformedDataError) -> SIMD3<Int32> {
        SIMD3(try read(Int32.self), try read(Int32.self), try read(Int32.self))
    }

    /// Reads a 32-bit number that is true unless it is zero.
    ///
    /// - Returns: The flag.
    /// - Throws: ``MalformedDataError`` when too few bytes are left.
    mutating func readFlag() throws(MalformedDataError) -> Bool {
        try read(Int32.self) != 0
    }

    /// Reads a 64-byte name field, which must hold a zero byte.
    ///
    /// - Returns: The text before the first zero.
    /// - Throws: ``MalformedDataError`` when the field has no zero byte or too few bytes are left.
    mutating func readName() throws(MalformedDataError) -> String {
        let start = offset
        let field = try readBytes(64)
        guard let end = field.firstIndex(of: 0) else {
            throw MalformedDataError(file: file, section: section, offset: start, reason: "name is not terminated")
        }
        return String(gameBytes: field[..<end])
    }
}
