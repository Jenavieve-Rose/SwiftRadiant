// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Foundation
import ImageIO
import RadiantFoundation
import Testing

@testable import RadiantImages

/// Tests of the JPEG decoder, which ImageIO does (T3.2).
///
/// The retail data has no JPEG, so the pictures are made here.
@Suite("JPEG decoding")
struct ImageJPEGTests {
    /// Encodes a flat grey picture as a JPEG.
    ///
    /// - Parameters:
    ///   - width: The width.
    ///   - height: The height.
    /// - Returns: The file's bytes.
    private func makeJPEG(width: Int, height: Int) -> [UInt8] {
        let pixels = [UInt8](repeating: 128, count: width * height * 4)
        let provider = CGDataProvider(data: Data(pixels) as CFData)
        let space = CGColorSpaceCreateDeviceRGB()
        guard let provider,
            let picture = unsafe CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return [] }
        let output = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(output, "public.jpeg" as CFString, 1, nil) else {
            return []
        }
        CGImageDestinationAddImage(target, picture, nil)
        CGImageDestinationFinalize(target)
        return [UInt8](output as Data)
    }

    @Test("A JPEG decodes to an opaque picture of its size")
    func decodes() throws {
        let bytes = makeJPEG(width: 24, height: 16)
        try #require(!bytes.isEmpty)
        let image = try JPEGImage(contents: bytes, file: "levelshots/test.jpg").image
        #expect((image.width, image.height) == (24, 16))
        #expect(image.isOpaque)
        #expect(!image.hasAlpha)
        #expect(image.pixels.count == 24 * 16 * 4)
        #expect(image.pixels.prefix(3).allSatisfy { abs(Int($0) - 128) <= 3 })
    }

    @Test("Bytes that are not a JPEG are refused")
    func refused() {
        #expect(throws: MalformedDataError.self) { try JPEGImage(contents: [1, 2, 3, 4], file: "x.jpg") }
        #expect(throws: MalformedDataError.self) { try JPEGImage(contents: [], file: "x.jpg") }
        let truncated = Array(makeJPEG(width: 8, height: 8).prefix(20))
        #expect(throws: MalformedDataError.self) { try JPEGImage(contents: truncated, file: "x.jpg") }
    }
}
