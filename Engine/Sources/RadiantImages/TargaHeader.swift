// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `TgaHeader` and the checks of `DecodeTga` in the reference's `engine/formats/src/image.cpp`
import RadiantFoundation

/// The 18-byte header of a Targa file, checked for the kinds the game loads.
///
/// The game ships truecolour pictures, uncompressed (type 2) and run-length coded (type 10), at 24 or 32 bits.
/// Greyscale (types 3 and 11, 8 bits) is read as Quake III's loader did.
struct TargaHeader: Equatable, Sendable {
    /// The size of the header in bytes (`kTgaHeaderSize`).
    static let size = 18

    /// The number of bytes of image identification after the header.
    let identificationLength: Int

    /// Whether the pixels are run-length coded (image types 10 and 11).
    let isRunLengthCoded: Bool

    /// Whether each pixel is one grey byte (image types 3 and 11).
    let isGrey: Bool

    /// The number of pixels in a row.
    let width: Int

    /// The number of rows.
    let height: Int

    /// The number of bytes in each stored pixel: 1, 3 or 4.
    let bytesPerPixel: Int

    /// Whether the first stored row is the top one.
    ///
    /// That is descriptor bit 5. Otherwise the first row is the bottom one.
    let startsAtTop: Bool

    /// Whether each row is stored right to left (descriptor bit 4).
    let isMirrored: Bool

    /// The number of pixels in the picture.
    var pixelCount: Int { width * height }

    /// Reads and checks a header.
    ///
    /// - Parameter reader: A reader at the start of the file; it ends after the header.
    /// - Throws: ``MalformedDataError`` when the file is shorter than the header, or the type, colour map,
    ///   depth or size is one the game doesn't load.
    init(reading reader: inout BinaryReader) throws(MalformedDataError) {
        guard reader.remaining >= Self.size else { throw reader.malformed("file is shorter than the header") }
        identificationLength = Int(try reader.read(UInt8.self))
        let colourMapType = try reader.read(UInt8.self)
        let imageType = try reader.read(UInt8.self)
        try reader.skip(5)  // the colour map's first entry, length and depth
        try reader.skip(4)  // the origin
        width = Int(try reader.read(UInt16.self))
        height = Int(try reader.read(UInt16.self))
        let depth = Int(try reader.read(UInt8.self))
        let descriptor = try reader.read(UInt8.self)
        isRunLengthCoded = imageType == 10 || imageType == 11
        isGrey = imageType == 3 || imageType == 11
        bytesPerPixel = depth / 8
        startsAtTop = descriptor & 0x20 != 0
        isMirrored = descriptor & 0x10 != 0
        guard [2, 3, 10, 11].contains(imageType) else { throw reader.malformed("unsupported image type \(imageType)") }
        guard colourMapType == 0 else { throw reader.malformed("colour-mapped images are not supported") }
        guard isGrey ? depth == 8 : (depth == 24 || depth == 32) else {
            throw reader.malformed("unsupported pixel depth \(depth)")
        }
        let limit = RGBAImage.maximumDimension
        guard (1...limit).contains(width), (1...limit).contains(height) else {
            throw reader.malformed("implausible dimensions")
        }
        guard reader.remaining >= identificationLength else { throw reader.malformed("truncated image id") }
        try reader.skip(identificationLength)
    }
}
