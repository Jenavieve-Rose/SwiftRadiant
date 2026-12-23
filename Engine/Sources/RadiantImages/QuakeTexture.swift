// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `miptex_t` and `dmiptexlump_t`, id's qutils/common/bspfile.h, and `Mod_LoadTextures`, WinQuake's
// gl_model.c
public import RadiantFoundation

/// A Quake wall texture: a name and the picture in four sizes.
///
/// WADs hold them, and every compiled map holds a copy of each one it uses. The 1996 game shipped no WADs for its
/// own maps, so there the maps are where the textures come from.
///
/// ```swift
/// let textures = try QuakeTexture.textures(inMap: bytes, file: "maps/start.bsp")
/// ```
public struct QuakeTexture: Equatable, Sendable {
    /// The palette position that is see-through in a texture whose name begins with `{`.
    public static let transparentIndex: UInt8 = 255

    /// The versions of map that ``textures(inMap:file:)`` reads.
    ///
    /// They are id's 29, and `BSP2` and `2PSB`, which later compilers write for large maps. The three keep
    /// textures in the same way.
    private static let mapVersions: [Int32] = [29, 0x3250_5342, 0x4253_5032]

    /// The texture's name, at most 15 letters.
    public let name: String

    /// The picture, then the same at half, a quarter and an eighth of its size.
    public let levels: [IndexedImage]

    /// A Boolean value that indicates whether the texture has see-through parts, which `{` at the start of its name
    /// says.
    public var isCutOut: Bool { name.hasPrefix("{") }

    /// Reads a texture.
    ///
    /// - Parameters:
    ///   - contents: The texture, from its name on.
    ///   - file: The file's path, for error messages.
    /// - Throws: `MalformedDataError` when it is cut short or its size is impossible.
    public init(contents: [UInt8], file: String) throws(MalformedDataError) {
        try self.init(from: BinaryReader(contents, file: file))
    }

    /// Reads a texture.
    ///
    /// - Parameter reader: A reader over the texture and nothing before it.
    /// - Throws: `MalformedDataError` when it is cut short or its size is impossible.
    private init(from reader: BinaryReader) throws(MalformedDataError) {
        var header = reader
        name = try header.readText(width: 16)
        levels = try MipLevels.read(header: &header, in: reader)
    }

    /// Reads the textures a compiled Quake map carries.
    ///
    /// - Parameters:
    ///   - contents: The whole map.
    ///   - file: The map's path, for error messages.
    /// - Returns: The textures in the map's order, without the gaps the compiler leaves for ones it didn't find.
    /// - Throws: `MalformedDataError` when it isn't a Quake map or a texture lies outside it.
    public static func textures(
        inMap contents: [UInt8], file: String
    ) throws(MalformedDataError) -> [QuakeTexture] {
        let whole = BinaryReader(contents, file: file)
        var header = whole
        let version = try header.read(Int32.self)
        guard mapVersions.contains(version) else { throw whole.malformed("not a Quake map: version \(version)") }
        // The third of the header's lumps holds the textures.
        try header.skip(2 * 8)
        let offset = Int(try header.read(Int32.self))
        let size = Int(try header.read(Int32.self))
        guard size > 0 else { return [] }
        let lump = try whole.section("textures", at: offset, count: size)
        var directory = lump
        let count = Int(try directory.read(Int32.self))
        guard count >= 0, count * 4 <= directory.remaining else { throw lump.malformed("\(count) textures") }
        var textures: [QuakeTexture] = []
        for index in 0..<count {
            let start = Int(try directory.read(Int32.self))
            if start == -1 { continue }
            let bytes = try lump.section("texture \(index)", at: start, count: size - start)
            textures.append(try QuakeTexture(from: bytes))
        }
        return textures
    }
}

/// The reader of the four sizes that Quake's and Quake II's textures share.
enum MipLevels {
    /// The number of sizes (`MIPLEVELS`).
    static let count = 4

    /// Reads a texture's width, height and offsets, and the four pictures they lead to.
    ///
    /// - Parameters:
    ///   - header: The texture's reader, at its width. It moves past the offsets.
    ///   - texture: A reader over the whole texture, which the offsets count from.
    /// - Returns: The pictures, the largest first.
    /// - Throws: `MalformedDataError` when the size is impossible or a picture lies outside the texture.
    static func read(
        header: inout BinaryReader, in texture: BinaryReader
    ) throws(MalformedDataError) -> [IndexedImage] {
        let width = Int(try header.read(UInt32.self))
        let height = Int(try header.read(UInt32.self))
        let sizes = 1...RGBAImage.maximumDimension
        guard sizes.contains(width), sizes.contains(height) else {
            throw header.malformed("a texture of \(width) by \(height) pixels")
        }
        var levels: [IndexedImage] = []
        for level in 0..<count {
            let offset = Int(try header.read(UInt32.self))
            guard offset > 0 else { throw header.malformed("the texture's pixels are missing") }
            let (width, height) = (width >> level, height >> level)
            var pixels = try texture.section(texture.section, at: offset, count: width * height)
            levels.append(IndexedImage(width: width, height: height, pixels: try pixels.readBytes(width * height)))
        }
        return levels
    }
}
