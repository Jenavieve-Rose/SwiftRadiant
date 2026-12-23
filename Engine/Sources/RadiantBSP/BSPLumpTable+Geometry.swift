// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadBsp` in the reference's `engine/formats/src/bsp.cpp` (shaders, planes, vertices, brushes, fogs)
import RadiantFoundation

/// Decoders for the lumps that hold materials, planes, vertices and brushes.
extension BSPLumpTable {
    /// Reads the shaders.
    ///
    /// - Returns: The shaders.
    /// - Throws: ``MalformedDataError`` when the lump is bad.
    func shaders() throws(MalformedDataError) -> [BSPShader] {
        try records(.shaders) { (reader: inout BinaryReader) throws(MalformedDataError) in
            BSPShader(
                name: try reader.readName(),
                surfaceFlags: SurfaceFlags(rawValue: try reader.read(UInt32.self)),
                contentFlags: ContentFlags(rawValue: try reader.read(UInt32.self)),
                subdivisions: try reader.readInt())
        }
    }

    /// Reads the planes.
    ///
    /// - Returns: The planes.
    /// - Throws: ``MalformedDataError`` when the lump is bad.
    func planes() throws(MalformedDataError) -> [BSPPlane] {
        try records(.planes) { (reader: inout BinaryReader) throws(MalformedDataError) in
            BSPPlane(normal: try reader.readVector(), distance: try reader.readFloat())
        }
    }

    /// Reads the vertices.
    ///
    /// - Returns: The vertices.
    /// - Throws: ``MalformedDataError`` when the lump is bad.
    func drawVertices() throws(MalformedDataError) -> [BSPDrawVertex] {
        try records(.drawVerts) { (reader: inout BinaryReader) throws(MalformedDataError) in
            let position = try reader.readVector()
            let texture = SIMD2(try reader.readFloat(), try reader.readFloat())
            let lightmap = SIMD2(try reader.readFloat(), try reader.readFloat())
            let normal = try reader.readVector()
            let color = try reader.readBytes(4)
            return BSPDrawVertex(
                position: position, textureCoordinates: texture, lightmapCoordinates: lightmap, normal: normal,
                color: SIMD4(color[0], color[1], color[2], color[3]))
        }
    }

    /// Reads a lump of 32-bit numbers, checking each is an index below `total`.
    ///
    /// - Parameters:
    ///   - lump: The lump, such as ``BSPLump/leafSurfaces``.
    ///   - total: The number of things the numbers index, or `nil` to accept any.
    ///   - what: What each number names, for the error.
    /// - Returns: The numbers.
    /// - Throws: ``MalformedDataError`` when the lump is bad or a number is out of range.
    func indexList(_ lump: BSPLump, below total: Int?, what: String) throws(MalformedDataError) -> [Int] {
        try records(lump) { (reader: inout BinaryReader) throws(MalformedDataError) in
            try reader.readInt()
        } check: { value, _ in
            guard let total else { return nil }
            return BSPCheck.index(value, total) ? nil : "\(what) out of range"
        }
    }

    /// Reads the brush sides.
    ///
    /// - Parameters:
    ///   - planeCount: The number of planes.
    ///   - shaderCount: The number of shaders.
    /// - Returns: The sides.
    /// - Throws: ``MalformedDataError`` when the lump is bad or a side names a plane or shader that isn't there.
    func brushSides(planeCount: Int, shaderCount: Int) throws(MalformedDataError) -> [BSPBrushSide] {
        try records(.brushSides) { (reader: inout BinaryReader) throws(MalformedDataError) in
            BSPBrushSide(plane: try reader.readInt(), shader: try reader.readInt())
        } check: { side, index in
            BSPCheck.index(side.plane, planeCount) && BSPCheck.index(side.shader, shaderCount)
                ? nil : "brush side \(index) has a plane or shader out of range"
        }
    }

    /// Reads the brushes.
    ///
    /// - Parameters:
    ///   - sideCount: The number of brush sides.
    ///   - shaderCount: The number of shaders.
    /// - Returns: The brushes.
    /// - Throws: ``MalformedDataError`` when the lump is bad or a brush's sides or shader are out of range.
    func brushes(sideCount: Int, shaderCount: Int) throws(MalformedDataError) -> [BSPBrush] {
        try records(.brushes) { (reader: inout BinaryReader) throws(MalformedDataError) in
            BSPBrush(firstSide: try reader.readInt(), sideCount: try reader.readInt(), shader: try reader.readInt())
        } check: { brush, index in
            BSPCheck.range(brush.firstSide, brush.sideCount, sideCount) && BSPCheck.index(brush.shader, shaderCount)
                ? nil : "brush \(index) has sides or a shader out of range"
        }
    }

    /// Reads the fogs.
    ///
    /// - Parameter brushes: The brushes.
    /// - Returns: The fogs.
    /// - Throws: ``MalformedDataError`` when the lump is bad or a fog's brush or side is out of range.
    func fogs(brushes: [BSPBrush]) throws(MalformedDataError) -> [BSPFog] {
        try records(.fogs) { (reader: inout BinaryReader) throws(MalformedDataError) in
            BSPFog(shader: try reader.readName(), brush: try reader.readInt(), visibleSide: try reader.readInt())
        } check: { fog, index in
            guard BSPCheck.index(fog.brush, brushes.count) else { return "fog \(index) brush out of range" }
            if fog.visibleSide != -1, !BSPCheck.index(fog.visibleSide, brushes[fog.brush].sideCount) {
                return "fog \(index) visible side out of range"
            }
            return nil
        }
    }
}

/// The range checks of `LoadBsp` (`IndexOk` and `RangeOk`), without overflow.
enum BSPCheck {
    /// Whether an index lies in `0..<total`.
    ///
    /// - Parameters:
    ///   - index: The index.
    ///   - total: The count.
    /// - Returns: `true` if it is inside.
    static func index(_ index: Int, _ total: Int) -> Bool { index >= 0 && index < total }

    /// Whether `count` things from `first` lie inside `total`.
    ///
    /// - Parameters:
    ///   - first: The first index.
    ///   - count: How many.
    ///   - total: The count of things.
    /// - Returns: `true` if the run is inside.
    static func range(_ first: Int, _ count: Int, _ total: Int) -> Bool {
        first >= 0 && count >= 0 && first <= total && count <= total - first
    }
}
