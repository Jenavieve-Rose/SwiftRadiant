// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the surface loop of `LoadSkb` in the reference's `engine/formats/src/skeletal.cpp` (Ritual's
// `skelSurface_t`, `skelVertex_t` and `skelWeight_t` in `qfiles.h`)
import RadiantFoundation

extension SkeletalModel {
    /// The size of a surface header in bytes.
    static let surfaceHeaderSize = 96

    /// The size of a bone weight in bytes.
    static let weightSize = 20

    /// Reads every surface; each follows the one before at its own end offset.
    ///
    /// - Parameters:
    ///   - file: A reader over the whole file.
    ///   - layout: The header's counts and offsets.
    /// - Returns: The surfaces.
    /// - Throws: ``MalformedDataError`` when a surface lies outside the file or holds a bad count or index.
    static func readSurfaces(
        from file: BinaryReader, layout: SkeletalModelLayout
    ) throws(MalformedDataError) -> [SkeletalSurface] {
        var surfaces: [SkeletalSurface] = []
        surfaces.reserveCapacity(layout.surfaceCount)
        var offset = layout.surfacesOffset
        for index in 0..<layout.surfaceCount {
            let section = "surface \(index)"
            guard ModelRange.fits(offset, count: surfaceHeaderSize, within: layout.end) else {
                throw MalformedDataError(file: file.file, section: section, offset: offset, reason: "out of range")
            }
            let reader = try file.section(section, at: offset, count: layout.end - offset)
            let (surface, size) = try readSurface(from: reader, boneCount: layout.boneCount)
            surfaces.append(surface)
            offset += size
        }
        return surfaces
    }

    /// Reads one surface: its header, triangles, collapse map and vertices.
    ///
    /// - Parameters:
    ///   - reader: A reader from the surface's start to the file's end offset.
    ///   - boneCount: The number of bones, which weights must index.
    /// - Returns: The surface and its size, the distance to the next one.
    /// - Throws: ``MalformedDataError`` for a count over its limit, an offset outside the surface or a bad index.
    private static func readSurface(
        from reader: BinaryReader, boneCount: Int
    ) throws(MalformedDataError) -> (SkeletalSurface, Int) {
        var header = reader
        _ = try header.read(UInt32.self)  // ident, "SKL " as the exporter wrote it
        let name = try header.readModelName(width: 64, of: "surface")
        let countsReader = header
        let (triangleCount, vertexCount, minimumLOD) = (
            try header.readInt(), try header.readInt(), try header.readInt()
        )
        let offsets = (
            triangles: try header.readInt(), vertices: try header.readInt(), collapse: try header.readInt(),
            end: try header.readInt()
        )
        guard (0...ModelLimits.triangles).contains(triangleCount), (0...ModelLimits.vertices).contains(vertexCount)
        else { throw countsReader.malformed("triangle or vertex count exceeds the limit") }
        guard offsets.end >= surfaceHeaderSize, offsets.end <= reader.remaining,
            ModelRange.fits(offsets.triangles, count: triangleCount * 12, within: offsets.end),
            ModelRange.fits(offsets.collapse, count: vertexCount * 4, within: offsets.end),
            ModelRange.fits(offsets.vertices, count: 0, within: offsets.end)
        else { throw countsReader.malformed("offsets out of range") }
        guard minimumLOD >= 0, minimumLOD <= vertexCount else {
            throw countsReader.malformed("minimum level of detail out of range")
        }
        let indexes = try readIndexes(
            try reader.section("triangles", at: offsets.triangles, count: triangleCount * 12),
            count: triangleCount * 3, vertexCount: vertexCount)
        let collapseMap = try readCollapseMap(
            try reader.section("collapse map", at: offsets.collapse, count: vertexCount * 4), count: vertexCount)
        let vertices = try readVertices(
            try reader.section("vertices", at: offsets.vertices, count: offsets.end - offsets.vertices),
            count: vertexCount, boneCount: boneCount)
        let surface = SkeletalSurface(
            name: name, minimumLevelOfDetail: minimumLOD, indexes: indexes, vertices: vertices,
            collapseMap: collapseMap)
        return (surface, offsets.end)
    }

    /// Reads triangle indexes and checks each names a vertex.
    ///
    /// - Parameters:
    ///   - reader: The triangles.
    ///   - count: The number of indexes.
    ///   - vertexCount: The number of vertices.
    /// - Returns: The indexes.
    /// - Throws: ``MalformedDataError`` for an index out of range.
    static func readIndexes(
        _ reader: BinaryReader, count: Int, vertexCount: Int
    ) throws(MalformedDataError) -> [Int32] {
        var reader = reader
        var indexes: [Int32] = []
        indexes.reserveCapacity(count)
        for _ in 0..<count {
            let index = try reader.read(Int32.self)
            guard ModelRange.contains(Int(index), below: vertexCount) else {
                throw reader.malformed("triangle index out of range")
            }
            indexes.append(index)
        }
        return indexes
    }

    /// Reads a collapse map and checks each vertex collapses onto itself or a lower-numbered one.
    ///
    /// - Parameters:
    ///   - reader: The collapse map.
    ///   - count: The number of vertices.
    /// - Returns: The map.
    /// - Throws: ``MalformedDataError`` for a target out of range.
    static func readCollapseMap(_ reader: BinaryReader, count: Int) throws(MalformedDataError) -> [Int32] {
        var reader = reader
        var map: [Int32] = []
        map.reserveCapacity(count)
        for vertex in 0..<count {
            let target = try reader.read(Int32.self)
            guard ModelRange.contains(Int(target), below: vertex + 1) else {
                throw reader.malformed("collapse map out of range")
            }
            map.append(target)
        }
        return map
    }

    /// Reads a surface's vertices, which vary in size with their weight counts.
    ///
    /// - Parameters:
    ///   - reader: The vertices, up to the surface's end.
    ///   - count: The number of vertices.
    ///   - boneCount: The number of bones, which weights must index.
    /// - Returns: The vertices.
    /// - Throws: ``MalformedDataError`` for a bad weight or a vertex past the surface's end.
    private static func readVertices(
        _ reader: BinaryReader, count: Int, boneCount: Int
    ) throws(MalformedDataError) -> [SkeletalVertex] {
        var reader = reader
        var vertices: [SkeletalVertex] = []
        vertices.reserveCapacity(count)
        for index in 0..<count {
            vertices.append(try readVertex(&reader, index: index, boneCount: boneCount))
        }
        return vertices
    }

    /// Reads one vertex and its weights.
    ///
    /// - Parameters:
    ///   - reader: The vertices, at this one.
    ///   - index: The vertex's index, for errors.
    ///   - boneCount: The number of bones, which weights must index.
    /// - Returns: The vertex.
    /// - Throws: ``MalformedDataError`` for a weight count outside 1...100 or past the surface, or a bad bone.
    private static func readVertex(
        _ reader: inout BinaryReader, index: Int, boneCount: Int
    ) throws(MalformedDataError) -> SkeletalVertex {
        let normal = try reader.readVector()
        let textureCoordinates = SIMD2<Float>(try reader.readFloat(), try reader.readFloat())
        let countReader = reader
        let weightCount = try reader.readInt()
        guard (1...ModelLimits.weights).contains(weightCount), weightCount * weightSize <= reader.remaining else {
            throw countReader.malformed("vertex \(index) weights out of range")
        }
        var weights: [SkeletalWeight] = []
        weights.reserveCapacity(weightCount)
        for _ in 0..<weightCount {
            let boneReader = reader
            let bone = try reader.readInt()
            let weight = try reader.readFloat()
            let offset = try reader.readVector()
            guard ModelRange.contains(bone, below: boneCount) else {
                throw boneReader.malformed("vertex weight bone out of range")
            }
            weights.append(SkeletalWeight(bone: bone, weight: weight, offset: offset))
        }
        return SkeletalVertex(normal: normal, textureCoordinates: textureCoordinates, weights: weights)
    }
}
