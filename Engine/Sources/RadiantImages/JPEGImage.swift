// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the `.jpg` entry of the extension list in `tr_fakk.c` of the reference; the decoding is ImageIO's
import CoreGraphics
import Foundation
import ImageIO
public import RadiantFoundation

/// A JPEG picture, decoded by ImageIO.
///
/// The retail data holds no JPEG, so the file type is for additions players make. ImageIO is not the decoder of
/// `jpeg-6`, which the reference links, and may differ from it by a few levels of colour. A picture is opaque.
///
/// ```swift
/// let screenshot = try JPEGImage(contents: bytes, file: "levelshots/zoo.jpg").image
/// ```
public struct JPEGImage: Equatable, Sendable {
    /// The picture, always opaque.
    public let image: RGBAImage

    /// Decodes a picture.
    ///
    /// The size ImageIO reports is checked against ``RGBAImage/maximumDimension`` before a bitmap is made.
    ///
    /// - Parameters:
    ///   - contents: The whole file.
    ///   - file: The file's path, for error messages.
    /// - Throws: ``MalformedDataError`` when the file isn't a JPEG, is damaged, or is larger than the limit.
    public init(contents: [UInt8], file: String) throws(MalformedDataError) {
        let fail = { (reason: String) in MalformedDataError(file: file, offset: 0, reason: reason) }
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(Data(contents) as CFData, options),
            CGImageSourceGetType(source) == "public.jpeg" as CFString,
            let picture = CGImageSourceCreateImageAtIndex(source, 0, options)
        else { throw fail("not a JPEG image") }
        let limit = RGBAImage.maximumDimension
        guard (1...limit).contains(picture.width), (1...limit).contains(picture.height) else {
            throw fail("implausible dimensions \(picture.width)x\(picture.height)")
        }
        guard let pixels = Self.pixels(of: picture) else { throw fail("the picture can't be converted") }
        image = RGBAImage(width: picture.width, height: picture.height, hasAlpha: false, pixels: pixels)
    }

    /// Draws a picture into red, green, blue and alpha bytes.
    ///
    /// - Parameter picture: The decoded picture.
    /// - Returns: The pixels in rows from the top, or `nil` when no bitmap can be made.
    private static func pixels(of picture: CGImage) -> [UInt8]? {
        let (width, height) = (picture.width, picture.height)
        var pixels = [UInt8](repeating: 255, count: width * height * RGBAImage.bytesPerPixel)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = unsafe CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * RGBAImage.bytesPerPixel,
                    space: CGColorSpace(name: CGColorSpace.sRGB)
                        ?? CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return false }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        for alpha in stride(from: 3, to: pixels.count, by: RGBAImage.bytesPerPixel) { pixels[alpha] = 255 }
        return pixels
    }
}
