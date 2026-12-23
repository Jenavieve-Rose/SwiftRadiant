// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `SwapBSPFile` in id's common/bspfile.c, with the record layouts of `LoadBsp` in the reference's
// `engine/formats/src/bsp.cpp`
import RadiantBSP
import RadiantFoundation

/// The writers of the records of the lumps for materials, planes, vertices and brushes.
extension BSPFile {
    /// Writes a shader (`dshader_t`): a 64-byte name, the surface and content flags, the subdivisions.
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - shader: The shader.
    static func write(_ writer: inout ByteWriter, _ shader: BSPShader) {
        writeName(&writer, shader.name)
        writer.write(shader.surfaceFlags.rawValue)
        writer.write(shader.contentFlags.rawValue)
        writer.write(int: shader.subdivisions)
    }

    /// Writes a plane (`dplane_t`): the normal and the distance.
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - plane: The plane.
    static func write(_ writer: inout ByteWriter, _ plane: BSPPlane) {
        writer.write(vector: plane.normal)
        writer.write(plane.distance)
    }

    /// Writes a vertex (`drawVert_t`): position, texture and lightmap coordinates, normal, four colour bytes.
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - vertex: The vertex.
    static func write(_ writer: inout ByteWriter, _ vertex: BSPDrawVertex) {
        writer.write(vector: vertex.position)
        writer.write(vertex.textureCoordinates.x)
        writer.write(vertex.textureCoordinates.y)
        writer.write(vertex.lightmapCoordinates.x)
        writer.write(vertex.lightmapCoordinates.y)
        writer.write(vector: vertex.normal)
        writer.write(bytes: [vertex.color.x, vertex.color.y, vertex.color.z, vertex.color.w])
    }

    /// Writes a number of an index lump (draw indexes, leaf brushes, leaf surfaces).
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - index: The number.
    static func write(_ writer: inout ByteWriter, _ index: Int) {
        writer.write(int: index)
    }

    /// Writes a brush side (`dbrushside_t`): the plane and the shader.
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - side: The side.
    static func write(_ writer: inout ByteWriter, _ side: BSPBrushSide) {
        writer.write(int: side.plane)
        writer.write(int: side.shader)
    }

    /// Writes a brush (`dbrush_t`): the first side, the side count and the shader.
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - brush: The brush.
    static func write(_ writer: inout ByteWriter, _ brush: BSPBrush) {
        writer.write(int: brush.firstSide)
        writer.write(int: brush.sideCount)
        writer.write(int: brush.shader)
    }

    /// Writes a fog (`dfog_t`): a 64-byte shader name, the brush and the visible side.
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - fog: The fog.
    static func write(_ writer: inout ByteWriter, _ fog: BSPFog) {
        writeName(&writer, fog.shader)
        writer.write(int: fog.brush)
        writer.write(int: fog.visibleSide)
    }

    /// Writes a 64-byte name field.
    ///
    /// A name too long to leave a zero byte is cut to 63 bytes, since the reader refuses a name without one.
    ///
    /// - Parameters:
    ///   - writer: The buffer.
    ///   - name: The name.
    private static func writeName(_ writer: inout ByteWriter, _ name: String) {
        writer.write(bytes: name.gameBytes.prefix(63))
        writer.write(bytes: repeatElement(UInt8(0), count: 64 - min(name.gameBytes.count, 63)))
    }
}

/// Little writers for the number shapes the records share.
extension ByteWriter {
    /// Appends an `Int` as a 32-bit signed number, wrapping what does not fit.
    ///
    /// - Parameter value: The number.
    mutating func write(int value: Int) {
        write(Int32(truncatingIfNeeded: value))
    }

    /// Appends three floats.
    ///
    /// - Parameter vector: The vector.
    mutating func write(vector: Vector3) {
        write(vector.x)
        write(vector.y)
        write(vector.z)
    }

    /// Appends three 32-bit signed numbers.
    ///
    /// - Parameter vector: The vector.
    mutating func write(intVector vector: SIMD3<Int32>) {
        write(vector.x)
        write(vector.y)
        write(vector.z)
    }

    /// Appends a flag as a 32-bit number, 1 for true.
    ///
    /// - Parameter flag: The flag.
    mutating func write(flag: Bool) {
        write(Int32(flag ? 1 : 0))
    }
}
