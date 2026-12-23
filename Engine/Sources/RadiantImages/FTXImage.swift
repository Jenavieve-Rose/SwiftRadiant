// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `DecodeFtx`, `ParseFtxHeader` and `ValidateFtxSize` in the reference's `engine/formats/src/image.cpp`
// and `ftx.cpp`, from Ritual's `ftx_t` in `qfiles.h`
public import RadiantFoundation

/// A Ritual texture, an `.ftx` file.
///
/// The file is three little-endian integers (width, height and a has-alpha flag) and then the texels as red,
/// green, blue and alpha, top row first. Every retail texture holds one level, `12 + width * height * 4` bytes,
/// and the renderer makes the mip levels when it loads one. Bytes after the first level are ignored.
///
/// ```swift
/// let texture = try FTXImage(contents: bytes, file: "textures/eden/wall.ftx").image
/// ```
public struct FTXImage: Equatable, Sendable {
    /// The size of the header in bytes (`kFtxHeaderSize`).
    public static let headerSize = 12

    /// The picture.
    public let image: RGBAImage

    /// Decodes a texture.
    ///
    /// The size is checked against the bytes present before anything is reserved for the texels.
    ///
    /// - Parameters:
    ///   - contents: The whole file.
    ///   - file: The file's path, for error messages.
    /// - Throws: ``MalformedDataError`` when the file is shorter than its header or its first level, or the
    ///   picture's size is zero or over ``RGBAImage/maximumDimension``.
    public init(contents: [UInt8], file: String) throws(MalformedDataError) {
        var reader = BinaryReader(contents, file: file)
        let width = Int(try reader.read(UInt32.self))
        let height = Int(try reader.read(UInt32.self))
        let hasAlpha = try reader.read(UInt32.self) != 0
        let limit = RGBAImage.maximumDimension
        guard (1...limit).contains(width), (1...limit).contains(height) else {
            throw reader.malformed("implausible dimensions \(width)x\(height)")
        }
        let count = width * height * RGBAImage.bytesPerPixel
        guard reader.remaining >= count else {
            throw reader.malformed(
                "file holds \(contents.count) bytes, top level needs \(Self.headerSize + count)")
        }
        image = RGBAImage(width: width, height: height, hasAlpha: hasAlpha, pixels: try reader.readBytes(count))
    }
}
