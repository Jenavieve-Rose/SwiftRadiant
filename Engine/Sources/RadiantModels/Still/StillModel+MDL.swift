// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: Mod_LoadAliasModel, id's WinQuake model.c, with the records of modelgen.h
import RadiantFoundation

extension StillModel {
    /// Decodes a Quake `.mdl`: its first skin and first frame, the first of each when they are groups.
    ///
    /// A vertex on the seam that a back-facing triangle uses is split, as that triangle reads it half the skin's
    /// width further right. Frames after the first are not read.
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - file: The file's path, for errors.
    ///   - number: The skin's number. One the model doesn't have means the first.
    /// - Throws: ``MalformedDataError`` when the file is not a version 6 model or refers to what it doesn't hold.
    public init(mdl bytes: [UInt8], file: String, skin number: Int = 0) throws(MalformedDataError) {
        var reader = BinaryReader(bytes, file: file, section: "alias model")
        let header = try MDLHeader(reading: &reader)
        let pixels = try header.readSkins(&reader, choosing: number)
        let places = try header.readPlaces(&reader)
        let triangles = try header.readTriangles(&reader)
        let corners = try header.readFirstFrame(&reader)
        var list = StillVertexList<Int>()
        var indices: [UInt32] = []
        for triangle in triangles {
            for index in triangle.corners {
                let place = places[index]
                let isBack = !triangle.facesFront && place.isOnSeam
                indices.append(
                    list.index(of: index * 2 + (isBack ? 1 : 0)) {
                        header.vertex(corners[index], place: place, isBack: isBack)
                    })
            }
        }
        let skin = Skin.indexed(width: header.skinWidth, height: header.skinHeight, pixels: pixels)
        try self.init(
            checking: [Surface(name: "", vertices: list.vertices, indices: Self.reversed(indices), skin: skin)],
            file: file)
    }
}

/// A vertex's place in an `.mdl` skin (`stvert_t`).
private struct MDLPlace {
    /// Whether it lies where the front and back halves of the skin meet.
    let isOnSeam: Bool
    /// Texels from the left.
    let s: Int
    /// Texels from the top.
    let t: Int
}

/// A triangle of an `.mdl` (`dtriangle_t`).
private struct MDLTriangle {
    /// Whether it reads the front half of the skin.
    let facesFront: Bool
    /// The three vertices.
    let corners: [Int]
}

/// The fixed part of an `.mdl` file (`mdl_t`), with its counts checked, and the parts that follow it.
private struct MDLHeader {
    /// The most of anything a model may hold here.
    static let limit = 65536
    /// The largest side of a skin.
    static let largestSkin = 4096

    /// The size of one step of a packed position.
    let scale: SIMD3<Float>
    /// The place of the packed position zero.
    let origin: SIMD3<Float>
    /// The number of skins.
    let skinCount: Int
    /// The width of the skins.
    let skinWidth: Int
    /// The height of the skins.
    let skinHeight: Int
    /// The number of vertices in a frame.
    let vertexCount: Int
    /// The number of triangles.
    let triangleCount: Int

    /// Reads the header.
    init(reading reader: inout BinaryReader) throws(MalformedDataError) {
        let start = reader
        guard try reader.readBytes(4) == Array("IDPO".utf8) else { throw start.malformed("not a model: no IDPO") }
        let version = try reader.readInt()
        guard version == 6 else { throw start.malformed("version \(version), not 6") }
        scale = try reader.readVector()
        origin = try reader.readVector()
        try reader.skip(16)
        skinCount = try reader.readInt()
        skinWidth = try reader.readInt()
        skinHeight = try reader.readInt()
        vertexCount = try reader.readInt()
        triangleCount = try reader.readInt()
        let frameCount = try reader.readInt()
        try reader.skip(12)
        guard (1...Self.largestSkin).contains(skinWidth), (1...Self.largestSkin).contains(skinHeight) else {
            throw start.malformed("a skin of \(skinWidth) by \(skinHeight)")
        }
        let counts = [skinCount, vertexCount, triangleCount, frameCount]
        guard counts.allSatisfy({ (1...Self.limit).contains($0) }) else {
            throw start.malformed("counts \(counts) of skins, vertices, triangles and frames")
        }
    }

    /// Reads the number of pictures in a skin or frame: 1, or a group's count.
    private func groupCount(_ reader: inout BinaryReader) throws(MalformedDataError) -> (count: Int, isGroup: Bool) {
        let start = reader
        guard try reader.readInt() != 0 else { return (1, false) }
        let count = try reader.readInt()
        guard (1...Self.limit).contains(count) else { throw start.malformed("a group of \(count)") }
        return (count, true)
    }

    /// Reads past every skin and returns the pixels of one, or of the first when there is no such skin.
    func readSkins(_ reader: inout BinaryReader, choosing number: Int) throws(MalformedDataError) -> [UInt8] {
        var chosen: [UInt8] = []
        let number = (0..<skinCount).contains(number) ? number : 0
        let size = skinWidth * skinHeight
        for skin in 0..<skinCount {
            let group = try groupCount(&reader)
            if group.isGroup { try reader.skip(group.count * 4) }
            for picture in 0..<group.count {
                if skin == number && picture == 0 {
                    chosen = try reader.readBytes(size)
                } else {
                    try reader.skip(size)
                }
            }
        }
        return chosen
    }

    /// Reads the places in the skin.
    func readPlaces(_ reader: inout BinaryReader) throws(MalformedDataError) -> [MDLPlace] {
        var places: [MDLPlace] = []
        for _ in 0..<vertexCount {
            places.append(
                MDLPlace(isOnSeam: try reader.readInt() != 0, s: try reader.readInt(), t: try reader.readInt()))
        }
        return places
    }

    /// Reads the triangles.
    func readTriangles(_ reader: inout BinaryReader) throws(MalformedDataError) -> [MDLTriangle] {
        var triangles: [MDLTriangle] = []
        for _ in 0..<triangleCount {
            let start = reader
            let facesFront = try reader.readInt() != 0
            let corners = [try reader.readInt(), try reader.readInt(), try reader.readInt()]
            guard corners.allSatisfy({ ModelRange.contains($0, below: vertexCount) }) else {
                throw start.malformed("a triangle has a vertex that isn't there")
            }
            triangles.append(MDLTriangle(facesFront: facesFront, corners: corners))
        }
        return triangles
    }

    /// Reads the first frame's vertices, each three position bytes and a normal's number.
    func readFirstFrame(_ reader: inout BinaryReader) throws(MalformedDataError) -> [[UInt8]] {
        let group = try groupCount(&reader)
        // A group has a box for all its poses and a time for each.
        if group.isGroup { try reader.skip(8 + group.count * 4) }
        try reader.skip(8 + 16)
        var vertices: [[UInt8]] = []
        for _ in 0..<vertexCount {
            let start = reader
            let vertex = try reader.readBytes(4)
            guard Int(vertex[3]) < QuakeNormals.table.count else {
                throw start.malformed("there is no normal \(vertex[3])")
            }
            vertices.append(vertex)
        }
        return vertices
    }

    /// Makes a vertex (`R_AliasTransformFinalVert`, `GL_MakeAliasModelDisplayLists`).
    func vertex(_ packed: [UInt8], place: MDLPlace, isBack: Bool) -> StillModel.Vertex {
        let position = SIMD3<Float>(Float(packed[0]), Float(packed[1]), Float(packed[2])) * scale + origin
        let s = Float(place.s) + (isBack ? Float(skinWidth / 2) : 0)
        let coordinate = SIMD2((s + 0.5) / Float(skinWidth), (Float(place.t) + 0.5) / Float(skinHeight))
        return StillModel.Vertex(
            position: position, normal: QuakeNormals.table[Int(packed[3])], textureCoordinate: coordinate)
    }
}
