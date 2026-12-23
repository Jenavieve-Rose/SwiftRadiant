// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseRawBrush, id's q3map/map.c, and ParsePatch, id's q3map/patch.c

import RadiantFoundation

extension MapReader {
    /// Reads a brush's sides up to its closing brace (`ParseRawBrush`, `q3map/map.c`).
    ///
    /// - Returns: The brush.
    /// - Throws: ``MalformedDataError`` for a bad side or more than ``MapBrush/maximumSideCount`` sides.
    mutating func readBrush() throws(MalformedDataError) -> MapBrush {
        var sides: [MapBrushSide] = []
        while let word = try tokenizer.next(), word != "}" {
            tokenizer.unget()
            guard sides.count < MapBrush.maximumSideCount else { throw tokenizer.error("MAX_BUILD_SIDES") }
            sides.append(try readSide())
        }
        return MapBrush(sides: sides)
    }

    /// Reads one side's line: three points, the texture and its placement, then the optional flags and
    /// Ritual's settings.
    ///
    /// - Returns: The side.
    /// - Throws: ``MalformedDataError`` when a point or a texture number is missing.
    private mutating func readSide() throws(MalformedDataError) -> MapBrushSide {
        var points: [MapPoint] = []
        for _ in 0..<3 {
            let numbers = try MapNumber.readMatrix(count: 3, from: &tokenizer)
            points.append(MapPoint(numbers[0], numbers[1], numbers[2]))
        }
        let texture = try tokenizer.required(crossingLines: false)
        var numbers: [Double] = []
        for _ in 0..<5 { numbers.append(try MapNumber.read(from: &tokenizer)) }
        let projection = MapTextureProjection(
            shift: [numbers[0], numbers[1]], rotation: numbers[2], scale: [numbers[3], numbers[4]])
        // id reads the three numbers only when the line goes on; Ritual's settings follow them.
        let flags = try tokenizer.hasWordOnLine() ? try readFlags() : nil
        var settings: [MapSurfaceSetting] = []
        while try tokenizer.hasWordOnLine() {
            let keyword = try tokenizer.required(crossingLines: false)
            settings.append(try MapSurfaceSetting.read(keyword: keyword, from: &tokenizer))
        }
        return MapBrushSide(
            points: points, texture: texture, projection: projection, flags: flags, settings: settings)
    }

    /// Reads a patch after its `patchDef2` (`ParsePatch`, `q3map/patch.c`, with Ritual's header).
    ///
    /// - Returns: The patch.
    /// - Throws: ``MalformedDataError`` for a bad header, a size outside 0 to ``MapPatch/maximumSize``, or a
    ///   missing point or brace.
    mutating func readPatch() throws(MalformedDataError) -> MapPatch {
        try tokenizer.expect("{")
        let texture = try tokenizer.required()
        try tokenizer.expect("(")
        // id reads the size as floats and stores them in integers.
        let width = Int(try MapNumber.read(from: &tokenizer))
        let height = Int(try MapNumber.read(from: &tokenizer))
        let flags = try readFlags()
        var settings: [MapSurfaceSetting] = []
        var keyword = try tokenizer.required(crossingLines: false)
        while keyword != ")" {
            settings.append(try MapSurfaceSetting.read(keyword: keyword, from: &tokenizer))
            keyword = try tokenizer.required(crossingLines: false)
        }
        guard (0...MapPatch.maximumSize).contains(width), (0...MapPatch.maximumSize).contains(height) else {
            throw tokenizer.error("ParsePatch: bad size")
        }
        let columns = try readControlPoints(width: width, height: height)
        try tokenizer.expect("}")
        try tokenizer.expect("}")
        return MapPatch(
            texture: texture, width: width, height: height, flags: flags, settings: settings, columns: columns)
    }

    /// Reads a patch's grid of control points.
    ///
    /// - Parameters:
    ///   - width: The number of columns, each in its own parentheses.
    ///   - height: The number of points in a column.
    /// - Returns: The columns of points, in file order.
    /// - Throws: ``MalformedDataError`` when a parenthesis or number is missing.
    private mutating func readControlPoints(width: Int, height: Int) throws(MalformedDataError) -> [[MapPatchVertex]] {
        try tokenizer.expect("(")
        var columns: [[MapPatchVertex]] = []
        for _ in 0..<width {
            try tokenizer.expect("(")
            var column: [MapPatchVertex] = []
            for _ in 0..<height {
                let numbers = try MapNumber.readMatrix(count: 5, from: &tokenizer)
                column.append(
                    MapPatchVertex(
                        position: MapPoint(numbers[0], numbers[1], numbers[2]),
                        textureCoordinate: [numbers[3], numbers[4]]))
            }
            try tokenizer.expect(")")
            columns.append(column)
        }
        try tokenizer.expect(")")
        return columns
    }

    /// Reads the contents, surface flags and value, which must be on the current line.
    ///
    /// - Returns: The three numbers, each read as `atoi` reads it.
    /// - Throws: ``MalformedDataError`` when the line ends first.
    private mutating func readFlags() throws(MalformedDataError) -> MapSurfaceFlags {
        MapSurfaceFlags(
            contents: try MapNumber.readInteger(from: &tokenizer),
            surfaceFlags: try MapNumber.readInteger(from: &tokenizer),
            value: try MapNumber.readInteger(from: &tokenizer))
    }
}
