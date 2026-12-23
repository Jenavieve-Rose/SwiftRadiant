// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `DecodeTga` in the reference's `engine/formats/src/image.cpp`, after the Truevision TGA 2.0
// specification; the structure is SwiftQuake3's `TargaImage`
public import RadiantFoundation

/// A Targa picture (`.tga`).
///
/// ```swift
/// let logo = try TargaImage(contents: bytes, file: "gfx/2d/logo.tga").image
/// ```
public struct TargaImage: Equatable, Sendable {
    /// The picture, with its rows from the top whatever order the file stores them in.
    public let image: RGBAImage

    /// Decodes a picture.
    ///
    /// The size is checked against the bytes present before any pixels are reserved: an uncompressed picture
    /// needs all its pixels, and a run-length coded one at least one packet for every 128.
    ///
    /// - Parameters:
    ///   - contents: The whole file.
    ///   - file: The file's path, for error messages.
    /// - Throws: ``MalformedDataError`` when the header is one the game doesn't load, the pixels are cut short,
    ///   or a run goes past the end of the picture.
    public init(contents: [UInt8], file: String) throws(MalformedDataError) {
        var reader = BinaryReader(contents, file: file)
        let header = try TargaHeader(reading: &reader)
        let stored = try reader.readBytes(reader.remaining)
        let packetBytes = header.bytesPerPixel + 1
        let needed =
            header.isRunLengthCoded
            ? (header.pixelCount + 127) / 128 * packetBytes : header.pixelCount * header.bytesPerPixel
        guard stored.count >= needed else { throw reader.malformed("pixel data is truncated") }
        let linear =
            header.isRunLengthCoded
            ? try Self.expand(runs: stored, for: header, reader: reader)
            : Self.convert(stored, for: header)
        image = RGBAImage(
            width: header.width, height: header.height, hasAlpha: header.bytesPerPixel == 4,
            pixels: Self.orient(linear, for: header))
    }

    /// Converts one stored pixel to red, green, blue and alpha.
    ///
    /// - Parameters:
    ///   - bytes: The stored bytes.
    ///   - start: The position of the pixel's first byte.
    ///   - header: The file's header.
    /// - Returns: The four bytes.
    private static func pixel(_ bytes: [UInt8], at start: Int, for header: TargaHeader) -> [UInt8] {
        if header.isGrey { return [bytes[start], bytes[start], bytes[start], 255] }
        return [bytes[start + 2], bytes[start + 1], bytes[start], header.bytesPerPixel == 4 ? bytes[start + 3] : 255]
    }

    /// Converts uncompressed pixels, in file order.
    ///
    /// - Parameters:
    ///   - stored: The bytes after the header; at least a whole picture.
    ///   - header: The file's header.
    /// - Returns: The picture's pixels as red, green, blue and alpha, in file order.
    private static func convert(_ stored: [UInt8], for header: TargaHeader) -> [UInt8] {
        var linear: [UInt8] = []
        linear.reserveCapacity(header.pixelCount * RGBAImage.bytesPerPixel)
        for index in 0..<header.pixelCount {
            linear += pixel(stored, at: index * header.bytesPerPixel, for: header)
        }
        return linear
    }

    /// Expands run-length coded pixels, in file order.
    ///
    /// - Parameters:
    ///   - stored: The bytes after the header.
    ///   - header: The file's header.
    ///   - reader: A reader for the errors' position.
    /// - Returns: The picture's pixels as red, green, blue and alpha, in file order.
    /// - Throws: ``MalformedDataError`` when a packet is cut short or runs past the picture.
    private static func expand(
        runs stored: [UInt8], for header: TargaHeader, reader: BinaryReader
    ) throws(MalformedDataError) -> [UInt8] {
        var linear: [UInt8] = []
        linear.reserveCapacity(header.pixelCount * RGBAImage.bytesPerPixel)
        var position = 0
        var done = 0
        while done < header.pixelCount {
            guard position < stored.count else { throw reader.malformed("RLE data is truncated") }
            let packet = Int(stored[position])
            let count = (packet & 0x7F) + 1
            position += 1
            guard count <= header.pixelCount - done else { throw reader.malformed("RLE packet runs past the image") }
            let isRun = packet & 0x80 != 0
            let bytes = isRun ? header.bytesPerPixel : count * header.bytesPerPixel
            guard position + bytes <= stored.count else { throw reader.malformed("RLE data is truncated") }
            for index in 0..<count {
                let start = position + (isRun ? 0 : index * header.bytesPerPixel)
                linear += pixel(stored, at: start, for: header)
            }
            position += bytes
            done += count
        }
        return linear
    }

    /// Puts the rows from the top and each row left to right.
    ///
    /// - Parameters:
    ///   - linear: The pixels in file order.
    ///   - header: The file's header.
    /// - Returns: The pixels as the picture holds them.
    private static func orient(_ linear: [UInt8], for header: TargaHeader) -> [UInt8] {
        guard !header.startsAtTop || header.isMirrored else { return linear }
        let (width, height, size) = (header.width, header.height, RGBAImage.bytesPerPixel)
        var pixels = [UInt8](repeating: 0, count: linear.count)
        for row in 0..<height {
            let source = header.startsAtTop ? row : height - 1 - row
            for column in 0..<width {
                let from = (source * width + (header.isMirrored ? width - 1 - column : column)) * size
                let to = (row * width + column) * size
                pixels.replaceSubrange(to..<to + size, with: linear[from..<from + size])
            }
        }
        return pixels
    }
}
