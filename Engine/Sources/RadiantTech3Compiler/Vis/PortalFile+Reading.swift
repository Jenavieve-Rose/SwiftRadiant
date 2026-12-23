// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LoadPortals, id's q3map/vis.c
public import RadiantFoundation

extension PortalFile {
    /// Reads a `PRT1` file as `LoadPortals` reads it with `fscanf`.
    ///
    /// The header is the magic word and three counts (clusters, portals, faces); each portal line is a point
    /// count, two clusters, a hint flag and the points as `(x y z )`; each face line is a point count, a cluster
    /// and the points. Numbers are read as `%i` and `%lf` read them, the points rounded to single precision.
    ///
    /// - Parameters:
    ///   - bytes: The file's text.
    ///   - file: The name errors carry.
    /// - Throws: ``MalformedDataError`` where `LoadPortals` would stop, or ``validate(file:)`` fails.
    public init(bytes: [UInt8], file: String) throws(MalformedDataError) {
        var scanner = PortalScanner(bytes: bytes, file: file)
        guard let magic = scanner.word(), let clusters = scanner.integer(), let portalCount = scanner.integer(),
            let faceCount = scanner.integer()
        else { throw scanner.error("header", "LoadPortals: failed to read header") }
        guard magic == Self.magic else { throw scanner.error("header", "LoadPortals: not a portal file") }
        guard clusters >= 0, portalCount >= 0, faceCount >= 0 else {
            throw scanner.error("header", "LoadPortals: negative count")
        }
        var portals: [Portal] = []
        for index in 0..<portalCount {
            portals.append(try Self.readPortal(index, clusters: clusters, from: &scanner))
        }
        var faces: [Face] = []
        for index in 0..<faceCount {
            let section = "face \(index)"
            guard let pointCount = scanner.integer(), let cluster = scanner.integer() else {
                throw scanner.error(section, "LoadPortals: reading portal \(index)")
            }
            guard pointCount <= Self.maximumPoints else { throw scanner.error(section, "NewWinding: too many points") }
            let points = try Self.readPoints(pointCount, section: section, from: &scanner)
            faces.append(Face(points: points, cluster: cluster))
        }
        self.init(clusterCount: clusters, portals: portals, faces: faces)
        try validate(file: file)
    }

    /// Reads one portal line.
    ///
    /// - Parameters:
    ///   - index: The portal's number, for errors.
    ///   - clusters: The cluster count.
    ///   - scanner: The reader.
    /// - Returns: The portal.
    /// - Throws: ``MalformedDataError`` when the line is incomplete or out of range.
    private static func readPortal(
        _ index: Int, clusters: Int, from scanner: inout PortalScanner
    ) throws(MalformedDataError) -> Portal {
        let section = "portal \(index)"
        guard let pointCount = scanner.integer(), let front = scanner.integer(), let back = scanner.integer() else {
            throw scanner.error(section, "LoadPortals: reading portal \(index)")
        }
        guard pointCount <= maximumPoints else {
            throw scanner.error(section, "LoadPortals: portal \(index) has too many points")
        }
        guard (0..<clusters).contains(front), (0..<clusters).contains(back) else {
            throw scanner.error(section, "LoadPortals: reading portal \(index)")
        }
        guard let hint = scanner.integer() else { throw scanner.error(section, "LoadPortals: reading hint state") }
        let points = try readPoints(pointCount, section: section, from: &scanner)
        return Portal(points: points, frontCluster: front, backCluster: back, isHint: hint != 0)
    }

    /// Reads `(x y z )` points.
    ///
    /// - Parameters:
    ///   - count: The number of points.
    ///   - section: The line's name, for errors.
    ///   - scanner: The reader.
    /// - Returns: The points, each coordinate read as a double and kept as a float.
    /// - Throws: ``MalformedDataError`` when a point is incomplete.
    private static func readPoints(
        _ count: Int, section: String, from scanner: inout PortalScanner
    ) throws(MalformedDataError) -> [SIMD3<Float>] {
        var points: [SIMD3<Float>] = []
        for _ in 0..<max(count, 0) {
            scanner.skipSpace()
            guard scanner.literal(UInt8(ascii: "(")), let x = scanner.number(), let y = scanner.number(),
                let z = scanner.number()
            else { throw scanner.error(section, "LoadPortals: reading \(section)") }
            scanner.skipSpace()
            guard scanner.literal(UInt8(ascii: ")")) else {
                throw scanner.error(section, "LoadPortals: reading \(section)")
            }
            points.append(SIMD3(Float(x), Float(y), Float(z)))
        }
        return points
    }
}

/// A reader of the text of a portal file, after C's `fscanf` conversions.
struct PortalScanner {
    /// The text.
    private let bytes: [UInt8]

    /// The name errors carry.
    private let file: String

    /// The position of the next byte.
    private(set) var offset = 0

    /// Creates a reader at the start of a text.
    ///
    /// - Parameters:
    ///   - bytes: The text.
    ///   - file: The name errors carry.
    init(bytes: [UInt8], file: String) {
        self.bytes = bytes
        self.file = file
    }

    /// Returns an error at the current position.
    ///
    /// - Parameters:
    ///   - section: The part being read.
    ///   - reason: What is wrong.
    /// - Returns: The error.
    func error(_ section: String, _ reason: String) -> MalformedDataError {
        MalformedDataError(file: file, section: section, offset: offset, reason: reason)
    }

    /// The byte at the current position, or `nil` at the end.
    private var current: UInt8? { offset < bytes.count ? bytes[offset] : nil }

    /// Skips white space as a space in a `scanf` format does (`isspace`).
    mutating func skipSpace() {
        while let byte = current, byte == 0x20 || (0x09...0x0D).contains(byte) { offset += 1 }
    }

    /// Reads one byte if it is the expected one.
    ///
    /// - Parameter byte: The expected byte.
    /// - Returns: `true` if it was there and was read; otherwise, `false`.
    mutating func literal(_ byte: UInt8) -> Bool {
        guard current == byte else { return false }
        offset += 1
        return true
    }

    /// Reads a word of up to 79 bytes that aren't white space (`%79s`).
    ///
    /// - Returns: The word, or `nil` at the end of the text.
    mutating func word() -> String? {
        skipSpace()
        let start = offset
        while let byte = current, offset - start < 79, !(byte == 0x20 || (0x09...0x0D).contains(byte)) { offset += 1 }
        return offset > start ? String(decoding: bytes[start..<offset], as: UTF8.self) : nil
    }

    /// Reads an integer as `%i` does: a sign, then hexadecimal after `0x`, octal after `0`, else decimal.
    ///
    /// - Returns: The integer, or `nil` when no digit follows.
    mutating func integer() -> Int? {
        skipSpace()
        let start = offset
        var negative = false
        if current == UInt8(ascii: "-") || current == UInt8(ascii: "+") {
            negative = current == UInt8(ascii: "-")
            offset += 1
        }
        var radix = 10
        if current == UInt8(ascii: "0") {
            radix = 8
            if offset + 1 < bytes.count, bytes[offset + 1] | 0x20 == UInt8(ascii: "x"),
                offset + 2 < bytes.count, Self.digit(bytes[offset + 2], radix: 16) != nil
            {
                radix = 16
                offset += 2
            }
        }
        var value = 0
        var digits = 0
        while let byte = current, let digit = Self.digit(byte, radix: radix), value < Int(Int32.max) {
            value = value * radix + digit
            digits += 1
            offset += 1
        }
        guard digits > 0 else {
            offset = start
            return nil
        }
        return negative ? -value : value
    }

    /// Reads a decimal number as `%lf` does.
    ///
    /// - Returns: The number, or `nil` when none follows.
    mutating func number() -> Double? {
        skipSpace()
        let start = offset
        if current == UInt8(ascii: "-") || current == UInt8(ascii: "+") { offset += 1 }
        let mantissa = digitRun() + (literal(UInt8(ascii: ".")) ? digitRun() : 0)
        guard mantissa > 0 else {
            offset = start
            return nil
        }
        if let byte = current, byte | 0x20 == UInt8(ascii: "e") {
            let mark = offset
            offset += 1
            if current == UInt8(ascii: "-") || current == UInt8(ascii: "+") { offset += 1 }
            if digitRun() == 0 { offset = mark }
        }
        return Double(String(decoding: bytes[start..<offset], as: UTF8.self))
    }

    /// Reads decimal digits.
    ///
    /// - Returns: How many were read.
    private mutating func digitRun() -> Int {
        let start = offset
        while let byte = current, (0x30...0x39).contains(byte) { offset += 1 }
        return offset - start
    }

    /// Returns a digit's value in a radix.
    ///
    /// - Parameters:
    ///   - byte: The character.
    ///   - radix: 8, 10 or 16.
    /// - Returns: The value, or `nil` when the character isn't a digit of the radix.
    private static func digit(_ byte: UInt8, radix: Int) -> Int? {
        let value: Int
        switch byte {
        case 0x30...0x39: value = Int(byte - 0x30)
        case 0x61...0x66: value = Int(byte - 0x61 + 10)
        case 0x41...0x46: value = Int(byte - 0x41 + 10)
        default: return nil
        }
        return value < radix ? value : nil
    }
}
