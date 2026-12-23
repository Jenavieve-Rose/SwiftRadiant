// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `Draw_Init` and `VID_SetPalette`, WinQuake's gl_draw.c and gl_vidnt.c
public import RadiantFoundation

/// The 256 colours that Quake's or Quake II's images point into.
///
/// Quake keeps its palette in `gfx/palette.lmp`. Quake II has it at the end of `pics/colormap.pcx`, which
/// ``PCXImage`` reads.
///
/// ```swift
/// let palette = try Palette(contents: bytes, file: "gfx/palette.lmp")
/// let picture = image.colored(with: palette)
/// ```
public struct Palette: Equatable, Sendable {
    /// The size of a palette in bytes.
    public static let size = 768

    /// The colours, as red, green and blue.
    public let colors: [SIMD3<UInt8>]

    /// Reads a palette.
    ///
    /// - Parameters:
    ///   - contents: 256 triples of red, green and blue. Anything after them is ignored.
    ///   - file: The file's path, for error messages.
    /// - Throws: `MalformedDataError` when there are fewer than 768 bytes.
    public init(contents: [UInt8], file: String) throws(MalformedDataError) {
        var reader = BinaryReader(contents, file: file, section: "palette")
        let bytes = try reader.readBytes(Self.size)
        colors = stride(from: 0, to: Self.size, by: 3).map { SIMD3(bytes[$0], bytes[$0 + 1], bytes[$0 + 2]) }
    }
}

/// A picture whose pixels are positions in a palette.
///
/// ```swift
/// let picture = texture.levels[0].colored(with: palette)
/// ```
public struct IndexedImage: Equatable, Sendable {
    /// The number of pixels in a row.
    public let width: Int

    /// The number of rows.
    public let height: Int

    /// The pixels' positions in the palette, in rows from the top.
    public let pixels: [UInt8]

    /// Creates a picture from its pixels.
    ///
    /// - Parameters:
    ///   - width: The number of pixels in a row.
    ///   - height: The number of rows.
    ///   - pixels: The pixels in rows from the top. A count other than `width * height` leaves the picture empty, so
    ///     no size can disagree with its bytes.
    public init(width: Int, height: Int, pixels: [UInt8]) {
        let matches = width >= 0 && height >= 0 && pixels.count == width * height
        self.width = matches ? width : 0
        self.height = matches ? height : 0
        self.pixels = matches ? pixels : []
    }

    /// Returns the picture in colour.
    ///
    /// - Parameters:
    ///   - palette: The colours.
    ///   - transparentIndex: The position in the palette that means see-through, or `nil` for none.
    /// - Returns: The picture. See-through pixels are black with an alpha of 0; every other alpha is 255.
    public func colored(with palette: Palette, transparentIndex: UInt8? = nil) -> RGBAImage {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(pixels.count * RGBAImage.bytesPerPixel)
        for pixel in pixels {
            if pixel == transparentIndex {
                bytes += [0, 0, 0, 0]
            } else {
                let color = palette.colors[Int(pixel)]
                bytes.append(color.x)
                bytes.append(color.y)
                bytes.append(color.z)
                bytes.append(255)
            }
        }
        return RGBAImage(width: width, height: height, hasAlpha: transparentIndex != nil, pixels: bytes)
    }
}
