// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `TanSurface` and the surface loop of `LoadTan` in the reference's `engine/formats/src/tan.cpp` and
// `tan.h` (Ritual's `tikiSurface_t` in `qfiles.h`)
import RadiantFoundation

/// One surface of a TAN model: triangles over vertices stored once per frame (`tikiSurface_t`).
public struct TANSurface: Equatable, Sendable {
    /// The surface's name, which `.tik` `surface` lines name.
    public var name: String

    /// The number of vertices.
    public var vertexCount: Int

    /// The fewest vertices the surface keeps when its level of detail drops.
    public var minimumLevelOfDetail: Int

    /// The vertex indexes, three per triangle.
    public var indexes: [Int32]

    /// For each vertex, the vertex it collapses onto: itself or a lower one.
    public var collapseMap: [Int32]

    /// The texture coordinates, one pair per vertex.
    public var textureCoordinates: [SIMD2<Float>]

    /// The packed positions, three per vertex, frame by frame.
    public var packedPositions: [UInt16]

    /// The packed normals, latitude in the high byte and longitude in the low, one per vertex, frame by frame.
    public var packedNormals: [Int16]
}

extension TANModel {
    /// The size of a surface header in bytes.
    static let surfaceHeaderSize = 104

    /// Reads every surface; each follows the one before at its own end offset.
    ///
    /// - Parameters:
    ///   - file: A reader over the whole file.
    ///   - layout: The header's counts and offsets.
    /// - Returns: The surfaces.
    /// - Throws: ``MalformedDataError`` when a surface lies outside the file or holds a bad count or index.
    static func readSurfaces(from file: BinaryReader, layout: TANLayout) throws(MalformedDataError) -> [TANSurface] {
        var surfaces: [TANSurface] = []
        surfaces.reserveCapacity(layout.surfaceCount)
        var offset = layout.surfacesOffset
        for index in 0..<layout.surfaceCount {
            let section = "surface \(index)"
            guard ModelRange.fits(offset, count: surfaceHeaderSize, within: layout.end) else {
                throw MalformedDataError(file: file.file, section: section, offset: offset, reason: "out of range")
            }
            let reader = try file.section(section, at: offset, count: layout.end - offset)
            let header = try TANSurfaceHeader(reading: reader, frameCount: layout.frameCount)
            surfaces.append(try readSurface(from: reader, header: header, frameCount: layout.frameCount))
            offset += header.end
        }
        return surfaces
    }

    /// Reads one surface's tables.
    ///
    /// - Parameters:
    ///   - reader: A reader from the surface's start to the file's end offset.
    ///   - header: The surface's checked header.
    ///   - frameCount: The model's number of frames.
    /// - Returns: The surface.
    /// - Throws: ``MalformedDataError`` for a triangle or collapse index out of range.
    private static func readSurface(
        from reader: BinaryReader, header: TANSurfaceHeader, frameCount: Int
    ) throws(MalformedDataError) -> TANSurface {
        let vertexCount = header.vertexCount
        let indexes = try SkeletalModel.readIndexes(
            try reader.section("triangles", at: header.trianglesOffset, count: header.triangleCount * 12),
            count: header.triangleCount * 3, vertexCount: vertexCount)
        let collapseMap = try SkeletalModel.readCollapseMap(
            try reader.section("collapse map", at: header.collapseOffset, count: vertexCount * 4), count: vertexCount)
        var stReader = try reader.section("texture coordinates", at: header.textureOffset, count: vertexCount * 8)
        var textureCoordinates: [SIMD2<Float>] = []
        textureCoordinates.reserveCapacity(vertexCount)
        for _ in 0..<vertexCount {
            textureCoordinates.append(SIMD2(try stReader.readFloat(), try stReader.readFloat()))
        }
        let packed = vertexCount * frameCount
        var xyzReader = try reader.section("positions", at: header.positionsOffset, count: packed * 8)
        var positions: [UInt16] = []
        var normals: [Int16] = []
        positions.reserveCapacity(packed * 3)
        normals.reserveCapacity(packed)
        for _ in 0..<packed {
            positions.append(try xyzReader.read(UInt16.self))
            positions.append(try xyzReader.read(UInt16.self))
            positions.append(try xyzReader.read(UInt16.self))
            normals.append(try xyzReader.read(Int16.self))
        }
        return TANSurface(
            name: header.name, vertexCount: vertexCount, minimumLevelOfDetail: header.minimumLevelOfDetail,
            indexes: indexes, collapseMap: collapseMap, textureCoordinates: textureCoordinates,
            packedPositions: positions, packedNormals: normals)
    }
}

/// A TAN surface's header, checked against the limits and the surface's own end offset.
struct TANSurfaceHeader {
    /// The surface's name.
    let name: String

    /// The number of vertices, 0...1200.
    let vertexCount: Int

    /// The fewest vertices the surface keeps.
    let minimumLevelOfDetail: Int

    /// The number of triangles, 0...4096.
    let triangleCount: Int

    /// The offset of the triangles from the surface's start.
    let trianglesOffset: Int

    /// The offset of the collapse map from the surface's start.
    let collapseOffset: Int

    /// The offset of the texture coordinates from the surface's start.
    let textureOffset: Int

    /// The offset of the packed positions and normals from the surface's start.
    let positionsOffset: Int

    /// The surface's size: the offset of the next surface from this one.
    let end: Int

    /// Reads and checks a surface header.
    ///
    /// - Parameters:
    ///   - surface: A reader from the surface's start to the file's end offset.
    ///   - frameCount: The model's number of frames, which the surface must repeat.
    /// - Throws: ``MalformedDataError`` for a frame count that differs from the model's, a count over its limit,
    ///   a minimum level of detail out of range or a table outside the surface.
    init(reading surface: BinaryReader, frameCount: Int) throws(MalformedDataError) {
        var header = surface
        _ = try header.read(UInt32.self)  // ident
        name = try header.readModelName(width: 64, of: "surface")
        let start = header
        let surfaceFrames = try header.readInt()
        vertexCount = try header.readInt()
        minimumLevelOfDetail = try header.readInt()
        triangleCount = try header.readInt()
        trianglesOffset = try header.readInt()
        collapseOffset = try header.readInt()
        textureOffset = try header.readInt()
        positionsOffset = try header.readInt()
        end = try header.readInt()
        guard surfaceFrames == frameCount else {
            throw start.malformed("has \(surfaceFrames) frames, the model \(frameCount)")
        }
        guard (0...ModelLimits.vertices).contains(vertexCount), (0...ModelLimits.triangles).contains(triangleCount)
        else { throw start.malformed("vertex or triangle count exceeds the limit") }
        guard minimumLevelOfDetail >= 0, minimumLevelOfDetail <= vertexCount else {
            throw start.malformed("minimum level of detail out of range")
        }
        guard end >= TANModel.surfaceHeaderSize, end <= surface.remaining,
            ModelRange.fits(trianglesOffset, count: triangleCount * 12, within: end),
            ModelRange.fits(collapseOffset, count: vertexCount * 4, within: end),
            ModelRange.fits(textureOffset, count: vertexCount * 8, within: end),
            ModelRange.fits(positionsOffset, count: vertexCount * frameCount * 8, within: end)
        else { throw start.malformed("offsets out of range") }
    }
}
