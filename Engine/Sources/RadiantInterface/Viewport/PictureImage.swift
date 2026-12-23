// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Foundation
import RadiantImages

extension CGImage {
    /// Makes an image from a decoded picture.
    ///
    /// - Parameters:
    ///   - picture: The picture.
    ///   - keepsAlpha: Whether what is see-through in the picture is so in the image.
    /// - Returns: The image, or `nil` for a picture without pixels.
    static func make(from picture: RGBAImage, keepsAlpha: Bool = false) -> CGImage? {
        guard picture.width > 0, picture.height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
            let provider = CGDataProvider(data: Data(picture.pixels) as CFData)
        else { return nil }
        let alpha: CGImageAlphaInfo = keepsAlpha ? .last : .noneSkipLast
        // The pointer is to an array of decoding ranges, and there is none.
        return unsafe CGImage(
            width: picture.width, height: picture.height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: picture.width * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
