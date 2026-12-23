// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: Mod_LoadBrushModel and its loaders, id's WinQuake model.c, with the records of bspfile.h
import RadiantFoundation

/// A face of a brush model (`dface_t`).
struct BrushModelFace {
    /// The plane it lies on.
    var plane: Int
    /// Whether it faces the plane's back.
    var isOnBack: Bool
    /// The first of its entries in the surface edges.
    var firstEdge: Int
    /// The number of its edges.
    var edgeCount: Int
    /// Its texture information.
    var textureInfo: Int
}

/// How a picture lies on a face (`texinfo_t`).
struct BrushModelTextureInfo {
    /// The s axis and its offset.
    var s: SIMD4<Float>
    /// The t axis and its offset.
    var t: SIMD4<Float>
    /// The picture's number.
    var texture: Int
}

/// The parts of a version 29 BSP that drawing its first model needs.
struct BrushModelLumps {
    /// The side given to a missing picture (`r_notexture_mip`).
    static let missingSize = 16
    /// The most edges a face may have here.
    static let largestFace = 256
    /// The most faces model 0 may have here: 16-bit indices reach no further.
    static let mostFaces = 65536

    /// The fifteen parts.
    private let lumps: [BinaryReader]
    /// The whole file.
    private let file: BinaryReader

    /// Reads the directory.
    init(bytes: [UInt8], file name: String) throws(MalformedDataError) {
        file = BinaryReader(bytes, file: name, section: "header")
        var header = file
        let version = try header.readInt()
        // Larger maps start with a name instead of a number, such as BSP2.
        let ident = String(gameBytes: bytes.prefix(4))
        guard version == 29 else {
            throw file.malformed(
                ident == "BSP2" || ident == "2PSB" ? "\(ident), not version 29" : "version \(version), not 29")
        }
        var lumps: [BinaryReader] = []
        for index in 0..<15 {
            let start = try header.readInt()
            let count = try header.readInt()
            lumps.append(try file.section("lump \(index)", at: start, count: count))
        }
        self.lumps = lumps
    }

    /// Returns a reader for one record of a part.
    private func record(_ lump: Int, _ index: Int, size: Int) throws(MalformedDataError) -> BinaryReader {
        guard ModelRange.contains(index, below: lumps[lump].remaining / size) else {
            throw lumps[lump].malformed("there is no record \(index)")
        }
        return try lumps[lump].section("lump \(lump)", at: index * size, count: size)
    }

    /// Reads the faces of model 0.
    func worldFaces() throws(MalformedDataError) -> [BrushModelFace] {
        var model = try record(14, 0, size: 64)
        try model.skip(56)
        let first = try model.readInt()
        let count = try model.readInt()
        let total = lumps[7].remaining / 20
        guard ModelRange.fits(first, count: count, within: total), count <= Self.mostFaces else {
            throw model.malformed("model 0 has \(count) faces from \(first), of \(total)")
        }
        var faces: [BrushModelFace] = []
        for index in first..<(first + count) {
            var reader = try record(7, index, size: 20)
            faces.append(
                BrushModelFace(
                    plane: Int(try reader.read(UInt16.self)), isOnBack: try reader.read(UInt16.self) != 0,
                    firstEdge: try reader.readInt(), edgeCount: Int(try reader.read(UInt16.self)),
                    textureInfo: Int(try reader.read(UInt16.self))))
        }
        return faces
    }

    /// Reads one texture information record.
    func textureInfo(_ index: Int) throws(MalformedDataError) -> BrushModelTextureInfo {
        var reader = try record(6, index, size: 40)
        let s = SIMD4(
            try reader.readFloat(), try reader.readFloat(), try reader.readFloat(), try reader.readFloat())
        let t = SIMD4(
            try reader.readFloat(), try reader.readFloat(), try reader.readFloat(), try reader.readFloat())
        return BrushModelTextureInfo(s: s, t: t, texture: try reader.readInt())
    }

    /// Returns an empty surface with a picture's name and first mip.
    func surface(forTexture index: Int) throws(MalformedDataError) -> StillModel.Surface {
        var surface = StillModel.Surface(name: "", vertices: [], indices: [], skin: .none)
        var directory = lumps[2]
        guard !directory.isAtEnd else { return surface }
        let count = try directory.readInt()
        guard ModelRange.contains(index, below: count) else {
            throw lumps[2].malformed("there is no picture \(index)")
        }
        try directory.skip(index * 4)
        let offset = try directory.readInt()
        guard offset != -1 else { return surface }
        var header = try lumps[2].section("picture \(index)", at: offset, count: max(lumps[2].remaining - offset, 0))
        let picture = header
        surface.name = try header.readText(width: 16)
        let width = try header.readInt()
        let height = try header.readInt()
        let pixelStart = try header.readInt()
        guard (1...4096).contains(width), (1...4096).contains(height), pixelStart >= 40 else {
            throw picture.malformed("a picture of \(width) by \(height) at \(pixelStart)")
        }
        var pixels = try picture.section("pixels", at: pixelStart, count: width * height)
        surface.skin = .indexed(width: width, height: height, pixels: try pixels.readBytes(width * height))
        return surface
    }

    /// Reads a face's corners in order (`BuildSurfaceDisplayList`).
    private func corners(of face: BrushModelFace) throws(MalformedDataError) -> [SIMD3<Float>] {
        guard (3...Self.largestFace).contains(face.edgeCount) else {
            throw lumps[7].malformed("a face of \(face.edgeCount) edges")
        }
        var corners: [SIMD3<Float>] = []
        for step in 0..<face.edgeCount {
            var surfaceEdge = try record(13, face.firstEdge + step, size: 4)
            let number = try surfaceEdge.readInt()
            var edge = try record(12, abs(number), size: 4)
            // A negative number walks the edge backwards, from its second vertex.
            if number < 0 { try edge.skip(2) }
            var vertex = try record(3, Int(try edge.read(UInt16.self)), size: 12)
            corners.append(try vertex.readVector())
        }
        return corners
    }

    /// Appends a face to a surface as a fan of triangles.
    func append(
        _ face: BrushModelFace, info: BrushModelTextureInfo, to surface: inout StillModel.Surface
    ) throws(MalformedDataError) {
        var plane = try record(1, face.plane, size: 20)
        let outward = StillModel.unit(try plane.readVector())
        let normal = face.isOnBack ? -outward : outward
        var size = SIMD2(Float(Self.missingSize), Float(Self.missingSize))
        if case .indexed(let width, let height, _) = surface.skin { size = SIMD2(Float(width), Float(height)) }
        let first = UInt32(surface.vertices.count)
        let points = try corners(of: face)
        for point in points {
            let s = (point * SIMD3(info.s.x, info.s.y, info.s.z)).sum() + info.s.w
            let t = (point * SIMD3(info.t.x, info.t.y, info.t.z)).sum() + info.t.w
            surface.vertices.append(
                StillModel.Vertex(position: point, normal: normal, textureCoordinate: SIMD2(s, t) / size))
        }
        // The file's corners go clockwise seen from the front.
        for corner in 2..<UInt32(points.count) {
            surface.indices += [first, first + corner, first + corner - 1]
        }
    }
}
