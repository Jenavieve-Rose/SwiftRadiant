// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Brush_Write, id's q3radiant/Brush.cpp, and Patch_Write, id's q3radiant/PMESH.CPP

import RadiantFoundation

/// A word of an object's text, for writing an object that changed.
enum MapWord {
    /// A bracket or a keyword, which is the same in every object of its kind.
    case symbol(StaticString)

    /// A name, which is put in quotes when it needs them.
    case name(String)

    /// A key or a value, which is always in quotes.
    case quoted(String)

    /// A number.
    case number(Double)

    /// A line break, unless the text that is followed has something else there.
    case lineBreak

    /// Returns the words of a point or a row: three numbers in parentheses.
    ///
    /// - Parameter point: The numbers.
    /// - Returns: The words.
    static func triple(_ point: SIMD3<Double>) -> [MapWord] {
        [.symbol("("), .number(point.x), .number(point.y), .number(point.z), .symbol(")")]
    }

    /// Returns the words of a face's or patch's flags.
    ///
    /// - Parameter flags: The flags.
    /// - Returns: The words.
    static func flags(_ flags: MapSurfaceFlags) -> [MapWord] {
        [flags.contents, flags.surfaceFlags, flags.value].map { .number(Double($0)) }
    }

    /// Returns the words of Ritual's settings and those nobody knows.
    ///
    /// - Parameters:
    ///   - settings: The settings.
    ///   - unknownWords: The words after them.
    /// - Returns: The words.
    static func settings(_ settings: [MapSurfaceSetting], _ unknownWords: [String]) -> [MapWord] {
        (settings.flatMap { [$0.keyword] + $0.arguments } + unknownWords).map { word in
            let bytes = word.gameBytes
            return MapNumberText.number(in: bytes, 0..<bytes.count).map(MapWord.number) ?? .name(word)
        }
    }
}

extension MapDocument.Pair {
    /// The pair's words.
    var words: [MapWord] { [.quoted(key), .quoted(value)] }
}

extension MapDocument.Face {
    /// The words of the face's line.
    var words: [MapWord] {
        var words = [points.first, points.second, points.third].flatMap(MapWord.triple)
        switch projection {
        case .standard(let placement):
            words.append(.name(texture))
            words += [placement.shift.x, placement.shift.y, placement.rotation].map(MapWord.number)
            words += [.number(placement.scale.x), .number(placement.scale.y)]
        case .valve(let placement):
            words.append(.name(texture))
            for (axis, shift) in [
                (placement.horizontal, placement.shift.x), (placement.vertical, placement.shift.y),
            ] {
                words += [
                    .symbol("["), .number(axis.x), .number(axis.y), .number(axis.z), .number(shift), .symbol("]"),
                ]
            }
            words += [.number(placement.rotation), .number(placement.scale.x), .number(placement.scale.y)]
        case .primitive(let matrix):
            words += [.symbol("(")] + MapWord.triple(matrix.s) + MapWord.triple(matrix.t) + [.symbol(")")]
            words.append(.name(texture))
        }
        if let flags { words += MapWord.flags(flags) }
        return words + MapWord.settings(settings, unknownWords)
    }
}

extension MapDocument.Patch {
    /// The patch's words, from its first brace to its last.
    var words: [MapWord] {
        var words: [MapWord] = [
            .symbol("{"), .lineBreak, .symbol("patchDef2"), .lineBreak, .symbol("{"), .lineBreak,
            .name(shape.texture), .lineBreak, .symbol("("), .number(Double(shape.width)),
            .number(Double(shape.height)),
        ]
        words += MapWord.flags(shape.flags) + MapWord.settings(shape.settings, unknownWords)
        words += [.symbol(")"), .lineBreak, .symbol("("), .lineBreak]
        for column in shape.columns {
            words.append(.symbol("("))
            for vertex in column {
                words += [.symbol("("), .number(vertex.position.x), .number(vertex.position.y)]
                words += [.number(vertex.position.z), .number(vertex.textureCoordinate.x)]
                words += [.number(vertex.textureCoordinate.y), .symbol(")")]
            }
            words += [.symbol(")"), .lineBreak]
        }
        return words + [.symbol(")"), .lineBreak, .symbol("}"), .lineBreak, .symbol("}")]
    }
}
