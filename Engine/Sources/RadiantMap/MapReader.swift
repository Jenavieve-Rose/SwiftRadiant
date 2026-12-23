// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: LoadMapFile and ParseMapEntity, id's q3map/map.c, and ParseEpair and StripTrailing, id's
// common/bspfile.c

import RadiantFoundation

/// Reads a `.map` file's entities, keys, brushes and patches (`LoadMapFile` and `ParseMapEntity`,
/// `q3map/map.c`), keeping everything the file says.
///
/// Where id's reader prints a warning and goes on, this one does the same by keeping the text for the compile
/// to judge; where id's stops with `Error`, this one throws.
struct MapReader {
    /// The reader of the file's words.
    var tokenizer: MapTokenizer

    /// Reads every entity to the end of the file.
    ///
    /// - Returns: The document.
    /// - Throws: ``MalformedDataError`` for text id's compiler would stop at.
    mutating func readDocument() throws(MalformedDataError) -> MapDocument {
        var entities: [MapEntity] = []
        while let entity = try readEntity() {
            guard entities.count < MapDocument.maximumEntityCount else {
                throw tokenizer.error("num_entities == MAX_MAP_ENTITIES")
            }
            entities.append(entity)
        }
        return MapDocument(entities: entities)
    }

    /// Reads one entity in braces (`ParseMapEntity`).
    ///
    /// - Returns: The entity, or `nil` at the end of the file.
    /// - Throws: ``MalformedDataError`` when the entity does not start with `{` or never closes.
    mutating func readEntity() throws(MalformedDataError) -> MapEntity? {
        guard let first = try tokenizer.next() else { return nil }
        guard first == "{" else { throw tokenizer.error("ParseEntity: { not found, found \(first)") }
        var entity = MapEntity()
        while true {
            guard let word = try tokenizer.next() else {
                throw tokenizer.error("ParseEntity: EOF without closing brace")
            }
            if word == "}" { return entity }
            if word == "{" {
                entity.primitives.append(try readPrimitive())
            } else {
                entity.pairs.append(try readPair(key: word))
            }
        }
    }

    /// Reads a brush or a patch, whose opening brace has been read.
    ///
    /// - Returns: The primitive.
    /// - Throws: ``MalformedDataError`` for a primitive that F.A.K.K.2's maps never hold (`brushDef`,
    ///   `terrainDef`), or bad text inside one.
    private mutating func readPrimitive() throws(MalformedDataError) -> MapPrimitive {
        let word = try tokenizer.required()
        switch word {
        case "patchDef2":
            return .patch(try readPatch())
        case "brushDef", "terrainDef":
            throw tokenizer.error("\(word) is not part of the F.A.K.K.2 map format")
        default:
            tokenizer.unget()
            return .brush(try readBrush())
        }
    }

    /// Reads a key's value and makes the pair (`ParseEpair`, `q3map/map.c`).
    ///
    /// - Parameter key: The key, already read.
    /// - Returns: The pair, with trailing whitespace stripped from both (`StripTrailing`, `common/cmdlib.c`).
    /// - Throws: ``MalformedDataError`` when the value is missing from the line, or either is too long.
    private mutating func readPair(key: String) throws(MalformedDataError) -> MapKeyValue {
        guard key.utf8.count < MapKeyValue.keyLimit - 1 else { throw tokenizer.error("ParseEpar: token too long") }
        let value = try tokenizer.required(crossingLines: false)
        guard value.utf8.count < MapKeyValue.valueLimit - 1 else {
            throw tokenizer.error("ParseEpar: token too long")
        }
        return MapKeyValue(key: Self.strippingTrailingWhitespace(key), value: Self.strippingTrailingWhitespace(value))
    }

    /// Returns text without the whitespace at its end, as id's `StripTrailing` judges whitespace.
    ///
    /// - Parameter text: The text.
    /// - Returns: The text up to its last byte above 32, read as a signed `char`.
    static func strippingTrailingWhitespace(_ text: String) -> String {
        let bytes = text.gameBytes
        guard let last = bytes.lastIndex(where: { !$0.isGameWhitespace }) else { return "" }
        return last == bytes.count - 1 ? text : String(gameBytes: bytes[...last])
    }
}
