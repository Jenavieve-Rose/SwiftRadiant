// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: R_LoadMD3, id's tr_model.c, and LerpMeshVertexes, tr_surface.c, with md3Header_t of qfiles.h
import Foundation
import RadiantFoundation

extension StillModel {
    /// Decodes a Quake III `.md3` in its first frame, each surface painted with its first shader.
    ///
    /// A model that holds tags only gives no surfaces.
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - file: The file's path, for errors.
    /// - Throws: ``MalformedDataError`` when the file is not a version 15 model or refers to what it doesn't hold.
    public init(md3 bytes: [UInt8], file: String) throws(MalformedDataError) {
        let whole = BinaryReader(bytes, file: file)
        var header = whole
        guard try header.readBytes(4) == Array("IDP3".utf8) else { throw whole.malformed("not a model: no IDP3") }
        let version = try header.readInt()
        guard version == 15 else { throw whole.malformed("version \(version), not 15") }
        try header.skip(64 + 4)
        let frameCount = try header.readInt()
        try header.skip(4)
        let surfaceCount = try header.readInt()
        try header.skip(12)
        var start = try header.readInt()
        // MD3_MAX_FRAMES and MD3_MAX_SURFACES
        guard (1...1024).contains(frameCount), (0...32).contains(surfaceCount) else {
            throw whole.malformed("\(frameCount) frames and \(surfaceCount) surfaces")
        }
        var surfaces: [Surface] = []
        for index in 0..<surfaceCount {
            let count = max(bytes.count - start, 0)
            let part = try whole.section("surface \(index)", at: start, count: count)
            let layout = try MD3SurfaceLayout(reading: part, frameCount: frameCount)
            surfaces.append(try layout.surface(in: part))
            start += layout.size
        }
        try self.init(checking: surfaces, file: file)
    }
}

/// The fixed part of an `.md3` surface (`md3Surface_t`), with its counts checked.
private struct MD3SurfaceLayout {
    /// The name in the file.
    let name: String
    /// The number of shaders.
    let shaderCount: Int
    /// The number of vertices in a frame.
    let vertexCount: Int
    /// The number of triangles.
    let triangleCount: Int
    /// The positions of the triangles, shaders, texture coordinates and vertices, from the surface's start.
    let offsets: (triangles: Int, shaders: Int, places: Int, vertices: Int)
    /// The surface's size, which leads to the next one.
    let size: Int

    /// Reads the header.
    init(reading surface: BinaryReader, frameCount: Int) throws(MalformedDataError) {
        var header = surface
        try header.skip(4)
        name = try header.readText(width: 64)
        try header.skip(4)
        let start = header
        let frames = try header.readInt()
        shaderCount = try header.readInt()
        vertexCount = try header.readInt()
        triangleCount = try header.readInt()
        offsets = (try header.readInt(), try header.readInt(), try header.readInt(), try header.readInt())
        size = try header.readInt()
        guard frames == frameCount else { throw start.malformed("\(frames) frames in a model of \(frameCount)") }
        // MD3_MAX_SHADERS, MD3_MAX_VERTS and MD3_MAX_TRIANGLES
        guard (0...256).contains(shaderCount), (0...4096).contains(vertexCount),
            (0...8192).contains(triangleCount), size >= 108
        else { throw start.malformed("impossible counts or size") }
    }

    /// Reads the surface's first frame.
    func surface(in part: BinaryReader) throws(MalformedDataError) -> StillModel.Surface {
        var skin = StillModel.Skin.none
        if shaderCount > 0 {
            var reader = try part.section("shaders", at: offsets.shaders, count: shaderCount * 68)
            let shader = try reader.readText(width: 64)
            if !shader.isEmpty { skin = .file(shader) }
        }
        return StillModel.Surface(
            name: name, vertices: try vertices(in: part), indices: StillModel.reversed(try indices(in: part)),
            skin: skin)
    }

    /// Reads the triangles.
    private func indices(in part: BinaryReader) throws(MalformedDataError) -> [UInt32] {
        var reader = try part.section("triangles", at: offsets.triangles, count: triangleCount * 12)
        var indices: [UInt32] = []
        for _ in 0..<(triangleCount * 3) {
            let start = reader
            let index = try reader.readInt()
            guard ModelRange.contains(index, below: vertexCount) else {
                throw start.malformed("there is no vertex \(index)")
            }
            indices.append(UInt32(index))
        }
        return indices
    }

    /// Reads the first frame's vertices with their places in the skin.
    private func vertices(in part: BinaryReader) throws(MalformedDataError) -> [StillModel.Vertex] {
        var places = try part.section("texture coordinates", at: offsets.places, count: vertexCount * 8)
        var packed = try part.section("vertices", at: offsets.vertices, count: vertexCount * 8)
        var vertices: [StillModel.Vertex] = []
        for _ in 0..<vertexCount {
            let x = Float(try packed.read(Int16.self))
            let y = Float(try packed.read(Int16.self))
            let z = Float(try packed.read(Int16.self))
            let normal = Self.normal(try packed.read(UInt16.self))
            vertices.append(
                StillModel.Vertex(
                    position: SIMD3(x, y, z) / 64, normal: normal,
                    textureCoordinate: SIMD2(try places.readFloat(), try places.readFloat())))
        }
        return vertices
    }

    /// Decodes a normal from two angles of 256 to a turn: round z in the high byte, from z in the low.
    private static func normal(_ packed: UInt16) -> SIMD3<Float> {
        let turn = Float(packed >> 8) * (2 * .pi / 256)
        let tilt = Float(packed & 255) * (2 * .pi / 256)
        return SIMD3(cos(turn) * sin(tilt), sin(turn) * sin(tilt), cos(tilt))
    }
}
