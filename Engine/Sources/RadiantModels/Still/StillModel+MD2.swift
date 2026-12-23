// SPDX-License-Identifier: GPL-2.0-or-later
// Follows: Mod_LoadAliasModel, id's ref_soft/r_model.c, with dmdl_t of qcommon/qfiles.h
import RadiantFoundation

extension StillModel {
    /// Decodes a Quake II `.md2` in its first frame, painted with one of its skins.
    ///
    /// A vertex with more than one place in the skin is split. The OpenGL command list is not read.
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - file: The file's path, for errors.
    ///   - number: The skin's number. One the model doesn't have means the first.
    /// - Throws: ``MalformedDataError`` when the file is not a version 8 model or refers to what it doesn't hold.
    public init(md2 bytes: [UInt8], file: String, skin number: Int = 0) throws(MalformedDataError) {
        let whole = BinaryReader(bytes, file: file)
        let header = try MD2StillHeader(reading: whole)
        let places = try header.readPlaces(whole)
        let frame = try header.readFirstFrame(whole)
        var list = StillVertexList<SIMD2<Int>>()
        var indices: [UInt32] = []
        var reader = try whole.section("triangles", at: header.trianglesStart, count: header.triangleCount * 12)
        for _ in 0..<header.triangleCount {
            let start = reader
            var numbers: [Int] = []
            for _ in 0..<6 { numbers.append(Int(try reader.read(UInt16.self))) }
            for corner in 0..<3 {
                let key = SIMD2(numbers[corner], numbers[corner + 3])
                guard key.x < frame.count, key.y < places.count else {
                    throw start.malformed("a triangle has a corner that isn't there")
                }
                indices.append(
                    list.index(of: key) {
                        Vertex(
                            position: frame[key.x].position, normal: frame[key.x].normal,
                            textureCoordinate: places[key.y])
                    })
            }
        }
        let surface = Surface(
            name: "", vertices: list.vertices, indices: Self.reversed(indices),
            skin: try header.readSkin(number, whole))
        try self.init(checking: [surface], file: file)
    }
}

/// The numbers at the start of an `.md2` file (`dmdl_t`), with their ranges checked.
private struct MD2StillHeader {
    /// The most of anything a model may hold here.
    static let limit = 65536

    /// The width of the skins.
    let skinWidth: Int
    /// The height of the skins.
    let skinHeight: Int
    /// The number of skins.
    let skinCount: Int
    /// The number of corners in a frame.
    let vertexCount: Int
    /// The number of places in the skin.
    let placeCount: Int
    /// The number of triangles.
    let triangleCount: Int
    /// The position of the skins' names.
    let skinsStart: Int
    /// The position of the places in the skin.
    let placesStart: Int
    /// The position of the triangles.
    let trianglesStart: Int
    /// The position of the frames.
    let framesStart: Int

    /// Reads the header.
    init(reading file: BinaryReader) throws(MalformedDataError) {
        var reader = file
        guard try reader.readBytes(4) == Array("IDP2".utf8) else { throw file.malformed("not a model: no IDP2") }
        let version = try reader.readInt()
        guard version == 8 else { throw file.malformed("version \(version), not 8") }
        var numbers: [Int] = []
        for _ in 0..<15 { numbers.append(try reader.readInt()) }
        (skinWidth, skinHeight, skinCount, vertexCount) = (numbers[0], numbers[1], numbers[3], numbers[4])
        (placeCount, triangleCount) = (numbers[5], numbers[6])
        (skinsStart, placesStart, trianglesStart, framesStart) = (numbers[9], numbers[10], numbers[11], numbers[12])
        guard skinWidth > 0, skinHeight > 0 else { throw file.malformed("a skin with no size") }
        guard (0...Self.limit).contains(skinCount), numbers[8] > 0,
            [vertexCount, placeCount, triangleCount].allSatisfy({ (1...Self.limit).contains($0) })
        else { throw file.malformed("an impossible number of skins, corners, places, triangles or frames") }
    }

    /// Reads the places, as parts of the whole skin.
    func readPlaces(_ file: BinaryReader) throws(MalformedDataError) -> [SIMD2<Float>] {
        var reader = try file.section("texture coordinates", at: placesStart, count: placeCount * 4)
        var places: [SIMD2<Float>] = []
        for _ in 0..<placeCount {
            let s = Float(try reader.read(Int16.self))
            let t = Float(try reader.read(Int16.self))
            places.append(SIMD2((s + 0.5) / Float(skinWidth), (t + 0.5) / Float(skinHeight)))
        }
        return places
    }

    /// Reads the first frame's positions and normals.
    func readFirstFrame(
        _ file: BinaryReader
    ) throws(MalformedDataError) -> [(position: SIMD3<Float>, normal: SIMD3<Float>)] {
        var reader = try file.section("frames", at: framesStart, count: 40 + vertexCount * 4)
        let scale = try reader.readVector()
        let translation = try reader.readVector()
        try reader.skip(16)
        var corners: [(position: SIMD3<Float>, normal: SIMD3<Float>)] = []
        for _ in 0..<vertexCount {
            let start = reader
            let packed = try reader.readBytes(4)
            guard Int(packed[3]) < QuakeNormals.table.count else {
                throw start.malformed("there is no normal \(packed[3])")
            }
            let position = SIMD3<Float>(Float(packed[0]), Float(packed[1]), Float(packed[2])) * scale + translation
            corners.append((position, QuakeNormals.table[Int(packed[3])]))
        }
        return corners
    }

    /// Reads a skin's name, or the first one's when there is no such skin, if the model names any.
    func readSkin(_ number: Int, _ file: BinaryReader) throws(MalformedDataError) -> StillModel.Skin {
        guard skinCount > 0 else { return .none }
        var reader = try file.section("skins", at: skinsStart, count: skinCount * 64)
        if (0..<skinCount).contains(number) { try reader.skip(number * 64) }
        let name = try reader.readText(width: 64)
        return name.isEmpty ? .none : .file(name)
    }
}
