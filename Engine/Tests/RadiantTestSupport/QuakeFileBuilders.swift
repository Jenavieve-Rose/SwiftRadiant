// SPDX-License-Identifier: GPL-2.0-or-later
public import Foundation

/// Builders of small Quake and Quake II image files for tests.
///
/// ```swift
/// let texture = QuakeFiles.texture(named: "wall", width: 16, height: 16) { x, y in UInt8(x) }
/// let archive = QuakeFiles.wad([("wall", 68, texture)])
/// ```
public enum QuakeFiles {
    /// Builds a Quake texture with its three smaller sizes, which hold the numbers 1, 2 and 3.
    ///
    /// - Parameters:
    ///   - name: The texture's name.
    ///   - width: Its width in pixels.
    ///   - height: Its height in pixels.
    ///   - pixel: Returns the palette index of a pixel from its column and row.
    /// - Returns: The bytes.
    public static func texture(
        named name: String, width: Int, height: Int, pixel: (_ column: Int, _ row: Int) -> UInt8
    ) -> Data {
        var file = ByteBuilder()
        file.append(text: name, paddedTo: 16)
        file.append(UInt32(width))
        file.append(UInt32(height))
        appendLevels(to: &file, start: 40, width: width, height: height, header: Data(), pixel: pixel)
        return file.data
    }

    /// Builds a Quake II texture with its three smaller sizes, which hold the numbers 1, 2 and 3.
    ///
    /// - Parameters:
    ///   - name: The texture's name.
    ///   - width: Its width in pixels.
    ///   - height: Its height in pixels.
    ///   - next: The name of the animation's next frame.
    ///   - flags: The surface flags, content flags and value.
    ///   - pixel: Returns the palette index of a pixel from its column and row.
    /// - Returns: The bytes.
    public static func wal(
        named name: String, width: Int, height: Int, next: String = "", flags: (Int32, Int32, Int32) = (0, 0, 0),
        pixel: (_ column: Int, _ row: Int) -> UInt8
    ) -> Data {
        var file = ByteBuilder()
        file.append(text: name, paddedTo: 32)
        file.append(UInt32(width))
        file.append(UInt32(height))
        var rest = ByteBuilder()
        rest.append(text: next, paddedTo: 32)
        for flag in [flags.0, flags.1, flags.2] { rest.append(flag) }
        appendLevels(to: &file, start: 100, width: width, height: height, header: rest.data, pixel: pixel)
        return file.data
    }

    /// Adds the four offsets, the rest of the header and the four sizes of a texture.
    ///
    /// - Parameters:
    ///   - file: The file, which ends after the texture's size.
    ///   - start: Where the largest size begins.
    ///   - width: The width in pixels.
    ///   - height: The height in pixels.
    ///   - header: What stands between the offsets and the pixels.
    ///   - pixel: Returns the palette index of a pixel.
    private static func appendLevels(
        to file: inout ByteBuilder, start: Int, width: Int, height: Int, header: Data, pixel: (Int, Int) -> UInt8
    ) {
        let sizes = (0..<4).map { (width >> $0) * (height >> $0) }
        for level in 0..<4 { file.append(UInt32(start + sizes[..<level].reduce(0, +))) }
        file.append(bytes: header)
        for row in 0..<height { file.append(bytes: (0..<width).map { pixel($0, row) }) }
        for level in 1..<4 { file.append(bytes: repeatElement(UInt8(level), count: sizes[level])) }
    }

    /// Builds a WAD.
    ///
    /// - Parameter lumps: Each lump's name, type and bytes.
    /// - Returns: The bytes.
    public static func wad(_ lumps: [(name: String, kind: UInt8, bytes: Data)]) -> Data {
        var file = ByteBuilder()
        file.append(bytes: "WAD2".utf8)
        file.append(Int32(lumps.count))
        file.append(Int32(12 + lumps.map(\.bytes.count).reduce(0, +)))
        for lump in lumps { file.append(bytes: lump.bytes) }
        var offset = 12
        for lump in lumps {
            file.append(Int32(offset))
            file.append(Int32(lump.bytes.count))
            file.append(Int32(lump.bytes.count))
            file.append(bytes: [lump.kind, 0, 0, 0])
            file.append(text: lump.name, paddedTo: 16)
            offset += lump.bytes.count
        }
        return file.data
    }

    /// Builds a Quake BSP that holds nothing but textures.
    ///
    /// - Parameters:
    ///   - textures: The textures, or `nil` where the compiler left a gap.
    ///   - version: The map's version.
    /// - Returns: The bytes.
    public static func map(textures: [Data?], version: Int32 = 29) -> Data {
        var lump = ByteBuilder()
        lump.append(Int32(textures.count))
        var offset = 4 + 4 * textures.count
        for texture in textures {
            lump.append(texture == nil ? Int32(-1) : Int32(offset))
            offset += texture?.count ?? 0
        }
        for texture in textures.compactMap(\.self) { lump.append(bytes: texture) }
        var file = ByteBuilder()
        file.append(version)
        for index in 0..<15 {
            file.append(Int32(124))
            file.append(index == 2 ? Int32(lump.count) : 0)
        }
        file.append(bytes: lump.data)
        return file.data
    }

    /// A palette whose colour *i* is red *i*, green 255 − *i* and blue 7.
    public static let palette = Data((0..<256).flatMap { [UInt8($0), UInt8(255 - $0), 7] })

    /// Builds a PCX without runs longer than one byte.
    ///
    /// - Parameters:
    ///   - width: The width in pixels.
    ///   - rows: The rows' bytes, already encoded.
    ///   - rowSize: The number of bytes each row decodes to.
    /// - Returns: The bytes, which end in ``palette``.
    public static func pcx(width: Int, rows: [[UInt8]], rowSize: Int) -> Data {
        var file = ByteBuilder()
        file.append(bytes: [10, 5, 1, 8])
        for value in [0, 0, width - 1, rows.count - 1, width, rows.count] { file.append(UInt16(value)) }
        file.append(bytes: repeatElement(0, count: 49))
        file.append(bytes: [1])
        file.append(UInt16(rowSize))
        file.append(bytes: repeatElement(0, count: 128 - file.count))
        for row in rows { file.append(bytes: row) }
        file.append(bytes: [12])
        file.append(bytes: palette)
        return file.data
    }
}
