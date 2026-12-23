// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `Image` and `ImageIsOpaque` in the reference's `engine/formats/include/fakk/image.h` and `image.cpp`

/// A decoded picture: its size, and four bytes for each pixel.
///
/// Every image format of the game decodes to one, so nothing after the decoders knows what kind of file a picture
/// came from.
///
/// ```swift
/// let image = try TargaImage(contents: bytes, file: "gfx/2d/logo.tga").image
/// let red = image.pixels[(row * image.width + column) * RGBAImage.bytesPerPixel]
/// ```
public struct RGBAImage: Equatable, Sendable {
    /// The size of a pixel in bytes.
    public static let bytesPerPixel = 4

    /// The largest width or height a texture of the game has, in pixels (`kImageMaxDimension`).
    public static let maximumDimension = 4096

    /// The number of pixels in a row.
    public let width: Int

    /// The number of rows.
    public let height: Int

    /// Whether the picture has an alpha channel: an FTX's header flag, or a 32-bit TGA.
    ///
    /// A picture can have the flag and still be opaque.
    public let hasAlpha: Bool

    /// The pixels as red, green, blue and alpha, in rows from the top.
    ///
    /// An alpha of 255 is opaque.
    public let pixels: [UInt8]

    /// Creates a picture from its pixels.
    ///
    /// - Parameters:
    ///   - width: The number of pixels in a row.
    ///   - height: The number of rows.
    ///   - hasAlpha: Whether the picture has an alpha channel.
    ///   - pixels: The pixels as red, green, blue and alpha, in rows from the top. A count other than
    ///     `width * height * 4` leaves the picture empty, so no size can disagree with its bytes.
    public init(width: Int, height: Int, hasAlpha: Bool, pixels: [UInt8]) {
        let matches = width >= 0 && height >= 0 && pixels.count == width * height * Self.bytesPerPixel
        self.width = matches ? width : 0
        self.height = matches ? height : 0
        self.hasAlpha = hasAlpha
        self.pixels = matches ? pixels : []
    }

    /// A Boolean value that indicates whether every pixel's alpha is 255 (`ImageIsOpaque`).
    public var isOpaque: Bool {
        stride(from: 3, to: pixels.count, by: Self.bytesPerPixel).allSatisfy { pixels[$0] == 255 }
    }
}
