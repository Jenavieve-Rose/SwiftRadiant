// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseBrush, id's qutils/QBSP/MAP.C and bsp/qbsp3/map.c; ParseRawBrush, id's q3map/map.c; ParsePatch,
// id's q3map/patch.c, with Ritual's settings

import RadiantFoundation

extension MapDocumentReader {
    /// Reads a brush whose opening braces were taken.
    ///
    /// - Parameters:
    ///   - id: The brush's identifier.
    ///   - brace: The first opening brace.
    ///   - isPrimitive: `true` after `brushDef {`, when two braces close the brush.
    /// - Returns: The brush.
    /// - Throws: ``MalformedDataError`` where the text stops making sense.
    mutating func readBrush(
        id: MapDocument.ObjectID, brace: MapScanner.Word, isPrimitive: Bool
    ) throws(MalformedDataError) -> MapDocument.Brush {
        var brush = MapDocument.Brush(faces: [])
        brush.id = id
        brush.opening = takeText(from: brace, withTrail: false)
        while true {
            let word = try scanner.take()
            if scanner.matches(word, "}") {
                if isPrimitive { try scanner.expect("}") }
                brush.closing = takeText(from: word)
                return brush
            }
            guard scanner.matches(word, "(") else {
                throw scanner.error("( expected, not \(scanner.text(word))", at: word.range.lowerBound)
            }
            brush.faces.append(try readFace(first: word, isPrimitive: isPrimitive))
        }
    }

    /// Reads a face whose first parenthesis was taken.
    ///
    /// - Parameters:
    ///   - first: The first parenthesis.
    ///   - isPrimitive: `true` if a matrix stands before the texture's name.
    /// - Returns: The face.
    /// - Throws: ``MalformedDataError`` where the text stops making sense.
    private mutating func readFace(
        first: MapScanner.Word, isPrimitive: Bool
    ) throws(MalformedDataError) -> MapDocument.Face {
        let points = MapPlanePoints(try readPoint(isOpen: true), try readPoint(), try readPoint())
        let projection: MapFaceProjection
        let texture: String
        if isPrimitive {
            try scanner.expect("(")
            let matrix = MapTextureMatrix(s: try readPoint(), t: try readPoint())
            try scanner.expect(")")
            projection = .primitive(matrix)
            texture = scanner.text(try scanner.take(onSameLine: true))
        } else {
            texture = scanner.text(try scanner.take(onSameLine: true))
            projection = try readPlacement()
        }
        if format == nil { format = projection.format }
        let flags = try nextOnLineIsNumber() ? try readFlags() : nil
        let (settings, unknownWords) = MapSurfaceSetting.settings(in: try readRestOfLine())
        var face = MapDocument.Face(
            points: points, texture: texture, projection: projection, flags: flags, settings: settings)
        face.unknownWords = unknownWords
        face.state = .current(takeText(from: first))
        return face
    }

    /// Reads a texture's placement after its name: Valve's axes, or a shift, a rotation and a scale.
    ///
    /// - Returns: The placement.
    /// - Throws: ``MalformedDataError`` for a missing number or bracket.
    private mutating func readPlacement() throws(MalformedDataError) -> MapFaceProjection {
        guard let word = try scanner.peek(), scanner.matches(word, "[") else {
            return .standard(
                MapTextureProjection(
                    shift: [try scanner.number(), try scanner.number()], rotation: try scanner.number(),
                    scale: [try scanner.number(), try scanner.number()]))
        }
        let horizontal = try readAxis()
        let vertical = try readAxis()
        return .valve(
            MapValveProjection(
                horizontal: horizontal.direction, vertical: vertical.direction,
                shift: [horizontal.shift, vertical.shift], rotation: try scanner.number(),
                scale: [try scanner.number(), try scanner.number()]))
    }

    /// Reads one of Valve's axes, `[ x y z shift ]`.
    ///
    /// - Returns: The axis and the shift along it.
    /// - Throws: ``MalformedDataError`` for a missing number or bracket.
    private mutating func readAxis() throws(MalformedDataError) -> (direction: SIMD3<Double>, shift: Double) {
        try scanner.expect("[")
        let direction = SIMD3(try scanner.number(), try scanner.number(), try scanner.number())
        let shift = try scanner.number()
        try scanner.expect("]")
        return (direction, shift)
    }

    /// Reads three numbers in parentheses.
    ///
    /// - Parameter isOpen: `true` if the opening parenthesis was taken.
    /// - Returns: The numbers.
    /// - Throws: ``MalformedDataError`` for a missing number or parenthesis.
    private mutating func readPoint(isOpen: Bool = false) throws(MalformedDataError) -> SIMD3<Double> {
        if !isOpen { try scanner.expect("(") }
        let point = SIMD3(try scanner.number(), try scanner.number(), try scanner.number())
        try scanner.expect(")")
        return point
    }

    /// Returns `true` if the next word is a number on the current line; otherwise, `false`.
    ///
    /// - Throws: ``MalformedDataError`` for a quote that never ends.
    private mutating func nextOnLineIsNumber() throws(MalformedDataError) -> Bool {
        guard let word = try scanner.peek(), !word.startsLine else { return false }
        return MapNumberText.number(in: scanner.bytes, word.content) != nil
    }

    /// Reads the contents, the surface flags and the value.
    ///
    /// - Returns: The three numbers, each read as `atoi` reads it.
    /// - Throws: ``MalformedDataError`` when one is missing.
    private mutating func readFlags() throws(MalformedDataError) -> MapSurfaceFlags {
        MapSurfaceFlags(
            contents: try readInteger(), surfaceFlags: try readInteger(), value: try readInteger())
    }

    /// Reads a whole number, without the fraction it may have.
    ///
    /// - Returns: The number, clamped to 32 bits.
    /// - Throws: ``MalformedDataError`` when the word isn't on this line or isn't a number.
    private mutating func readInteger() throws(MalformedDataError) -> Int32 {
        let number = try scanner.number()
        return Int32(exactly: number.rounded(.towardZero)) ?? (number < 0 ? .min : .max)
    }

    /// Reads the words up to the end of the line, or to the end of the face.
    ///
    /// - Returns: The words' texts.
    /// - Throws: ``MalformedDataError`` for a quote that never ends.
    private mutating func readRestOfLine() throws(MalformedDataError) -> [String] {
        var words: [String] = []
        while let word = try scanner.peek(), !word.startsLine, !scanner.matches(word, "}"), !scanner.matches(word, "("),
            !scanner.matches(word, ")")
        {
            words.append(scanner.text(try scanner.take()))
        }
        return words
    }

    /// Reads a patch whose `patchDef2` was taken.
    ///
    /// - Parameters:
    ///   - id: The patch's identifier.
    ///   - brace: The first opening brace.
    /// - Returns: The patch.
    /// - Throws: ``MalformedDataError`` where the text stops making sense.
    mutating func readPatch(
        id: MapDocument.ObjectID, brace: MapScanner.Word
    ) throws(MalformedDataError) -> MapDocument.Patch {
        try scanner.expect("{")
        let texture = scanner.text(try scanner.take())
        try scanner.expect("(")
        let (width, height) = (try readInteger(), try readInteger())
        guard width >= 0, height >= 0 else { throw scanner.error("a patch can't be \(width) by \(height) points") }
        let flags = try readFlags()
        let (settings, unknownWords) = MapSurfaceSetting.settings(in: try readRestOfLine())
        try scanner.expect(")")
        try scanner.expect("(")
        var columns: [[MapPatchVertex]] = []
        for _ in 0..<width { columns.append(try readColumn(height: height)) }
        try scanner.expect(")")
        try scanner.expect("}")
        try scanner.expect("}")
        var patch = MapDocument.Patch(
            shape: MapPatch(
                texture: texture, width: Int(width), height: Int(height), flags: flags, settings: settings,
                columns: columns))
        patch.id = id
        patch.unknownWords = unknownWords
        patch.state = .current(takeText(from: brace))
        return patch
    }

    /// Reads one column of a patch's control points.
    ///
    /// - Parameter height: The number of points.
    /// - Returns: The points.
    /// - Throws: ``MalformedDataError`` for a missing number or parenthesis.
    private mutating func readColumn(height: Int32) throws(MalformedDataError) -> [MapPatchVertex] {
        try scanner.expect("(")
        var column: [MapPatchVertex] = []
        for _ in 0..<height {
            try scanner.expect("(")
            column.append(
                MapPatchVertex(
                    position: MapPoint(try scanner.number(), try scanner.number(), try scanner.number()),
                    textureCoordinate: [try scanner.number(), try scanner.number()]))
            try scanner.expect(")")
        }
        try scanner.expect(")")
        return column
    }
}

extension MapSurfaceSetting {
    /// Reads Ritual's settings from the end of a face's line.
    ///
    /// - Parameter words: The words after the flags.
    /// - Returns: The settings, and every word from the first one that is no setting.
    static func settings(in words: [String]) -> (settings: [MapSurfaceSetting], unknownWords: [String]) {
        var settings: [MapSurfaceSetting] = []
        var rest = words[...]
        while let keyword = rest.first, let setting = setting(keyword, rest.dropFirst()) {
            settings.append(setting)
            rest = rest.dropFirst(1 + setting.arguments.count)
        }
        return (settings, Array(rest))
    }

    /// Reads one setting.
    ///
    /// - Parameters:
    ///   - keyword: The setting's first word.
    ///   - words: The words after it.
    /// - Returns: The setting, or `nil` when it isn't one or lacks a word.
    private static func setting(_ keyword: String, _ words: ArraySlice<String>) -> MapSurfaceSetting? {
        guard let first = words.first else { return nil }
        let numbers = words.prefix(3).map { MapNumberText.number(in: $0.gameBytes, 0..<$0.gameBytes.count) }
        switch keyword {
        case "+surfaceparm": return .addParameter(first)
        case "-surfaceparm": return .removeParameter(first)
        case "subdivisions": return numbers.first.flatMap(\.self).map(MapSurfaceSetting.subdivisions)
        case "surfaceDensity": return numbers.first.flatMap(\.self).map(MapSurfaceSetting.density)
        case "surfaceLight": return numbers.first.flatMap(\.self).map(MapSurfaceSetting.light)
        case "surfaceColor":
            let color = numbers.compactMap(\.self)
            return color.count == 3 ? .color(SIMD3(color)) : nil
        default: return nil
        }
    }
}
