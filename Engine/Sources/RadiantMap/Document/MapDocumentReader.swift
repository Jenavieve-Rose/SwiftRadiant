// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseMapEntity, id's q3map/map.c

import RadiantFoundation

/// Reads a map for editing.
///
/// It takes the file apart without losing a byte: each object's ``MapText`` starts where the one before it
/// ended.
struct MapDocumentReader {
    /// The words of the file.
    var scanner: MapScanner

    /// The format of the file's first face, once one was read.
    var format: MapFormat?

    /// The number for the next object.
    private(set) var nextNumber = 1

    /// The end of the last text that was made.
    private(set) var end = 0

    /// Creates a reader at the start of a file.
    ///
    /// - Parameters:
    ///   - bytes: The file.
    ///   - file: The file's name.
    ///   - dialect: What the map's game accepts.
    init(bytes: [UInt8], file: String, dialect: MapDialect) {
        scanner = MapScanner(bytes: bytes, file: file, comments: dialect.comments)
    }

    /// Reads every entity.
    ///
    /// - Returns: The entities, at least one.
    /// - Throws: ``MalformedDataError`` where the text stops making sense, or when it holds no entity.
    mutating func readEntities() throws(MalformedDataError) -> SharedList<MapDocument.Entity> {
        var entities = SharedList<MapDocument.Entity>()
        while try scanner.peek() != nil { entities.append(try readEntity()) }
        guard !entities.isEmpty else {
            throw scanner.error("the map has no entities", at: scanner.bytes.count)
        }
        return entities
    }

    /// Reads one entity.
    ///
    /// - Returns: The entity.
    /// - Throws: ``MalformedDataError`` where the text stops making sense.
    private mutating func readEntity() throws(MalformedDataError) -> MapDocument.Entity {
        let id = makeID()
        let brace = try scanner.expect("{")
        let opening = takeText(from: brace, withTrail: false)
        var pairs: [MapDocument.Pair] = []
        var primitives = SharedList<MapDocument.Primitive>()
        while true {
            let word = try scanner.take()
            if scanner.matches(word, "}") {
                let closing = takeText(from: word)
                return MapDocument.Entity(
                    id: id, pairs: pairs, primitives: primitives, opening: opening, closing: closing)
            }
            if scanner.matches(word, "{") {
                primitives.append(try readPrimitive(brace: word))
            } else {
                var pair = MapDocument.Pair(
                    key: scanner.text(word), value: scanner.text(try scanner.take(onSameLine: true)))
                pair.state = .current(takeText(from: word))
                pair.primitivesBefore = primitives.count
                pairs.append(pair)
            }
        }
    }

    /// Reads a brush, a patch or an unknown block, whose opening brace was taken.
    ///
    /// - Parameter brace: The opening brace.
    /// - Returns: The primitive.
    /// - Throws: ``MalformedDataError`` where the text stops making sense.
    private mutating func readPrimitive(brace: MapScanner.Word) throws(MalformedDataError) -> MapDocument.Primitive {
        let id = makeID()
        guard let word = try scanner.peek() else {
            throw scanner.error("the file ends too early", at: scanner.bytes.count)
        }
        if scanner.matches(word, "(") || scanner.matches(word, "}") {
            return .brush(try readBrush(id: id, brace: brace, isPrimitive: false))
        }
        _ = try scanner.take()
        if scanner.matches(word, "brushDef") {
            try scanner.expect("{")
            return .brush(try readBrush(id: id, brace: brace, isPrimitive: true))
        }
        if scanner.matches(word, "patchDef2") { return .patch(try readPatch(id: id, brace: brace)) }
        var depth = 1
        while depth > 0 {
            let next = try scanner.take()
            if scanner.matches(next, "{") { depth += 1 }
            if scanner.matches(next, "}") { depth -= 1 }
        }
        return .unknown(
            MapDocument.UnknownBlock(id: id, keyword: scanner.text(word), text: takeText(from: brace)))
    }

    /// Makes the text that ends with the last word taken.
    ///
    /// It starts where the last text ended, so what lies between becomes its lead.
    ///
    /// - Parameters:
    ///   - first: The object's first word.
    ///   - withTrail: `true` to take a comment that follows on the same line too.
    /// - Returns: The text.
    mutating func takeText(from first: MapScanner.Word, withTrail: Bool = true) -> MapText {
        let start = end
        let body = first.range.lowerBound..<scanner.offset
        end = withTrail ? scanner.takeTrailingComment() : scanner.offset
        return MapText(bytes: scanner.bytes, range: start..<end, body: body)
    }

    /// Returns a new identifier.
    private mutating func makeID() -> MapDocument.ObjectID {
        defer { nextNumber += 1 }
        return MapDocument.ObjectID(number: nextNumber)
    }
}
