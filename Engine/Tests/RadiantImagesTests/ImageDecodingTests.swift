// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import Testing

@testable import RadiantImages

/// Tests of the TGA and FTX decoders on small pictures made in code (T3.2).
///
/// Follows: `ImageTests.cpp` in the reference.
@Suite("Image decoding")
struct ImageDecodingTests {
    /// Makes a TGA header.
    ///
    /// - Parameters:
    ///   - type: The image type.
    ///   - width: The width.
    ///   - height: The height.
    ///   - depth: The bits in a pixel.
    ///   - descriptor: The descriptor byte.
    /// - Returns: The 18 bytes.
    private func header(
        type: UInt8, width: UInt16, height: UInt16, depth: UInt8, descriptor: UInt8
    ) -> [UInt8] {
        [
            0, 0, type, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(width & 255), UInt8(width >> 8), UInt8(height & 255),
            UInt8(height >> 8), depth, descriptor,
        ]
    }

    /// Decodes bytes as a TGA.
    ///
    /// - Parameter bytes: The file.
    /// - Returns: The picture.
    /// - Throws: ``MalformedDataError`` for a bad file.
    private func tga(_ bytes: [UInt8]) throws(MalformedDataError) -> RGBAImage {
        try TargaImage(contents: bytes, file: "test.tga").image
    }

    @Test("A bottom-left TGA is turned so its rows run from the top")
    func orientation() throws {
        // Rows are stored bottom first: red, green, then blue, white.
        let bytes =
            header(type: 2, width: 2, height: 2, depth: 24, descriptor: 0)
            + [0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255]
        let image = try tga(bytes)
        #expect(image.pixels == [0, 0, 255, 255, 255, 255, 255, 255, 255, 0, 0, 255, 0, 255, 0, 255])
        #expect(!image.hasAlpha)
        #expect(image.isOpaque)
    }

    @Test("A run-length coded 32-bit TGA expands runs and literals")
    func runLength() throws {
        let bytes =
            header(type: 10, width: 2, height: 2, depth: 32, descriptor: 0x28)
            + [0x82, 1, 2, 3, 4, 0x00, 5, 6, 7, 8]
        let image = try tga(bytes)
        #expect(image.pixels == [3, 2, 1, 4, 3, 2, 1, 4, 3, 2, 1, 4, 7, 6, 5, 8])
        #expect(image.hasAlpha)
    }

    @Test("A greyscale TGA becomes grey pixels, and a right-to-left row is mirrored")
    func greyAndMirrored() throws {
        let grey = try tga(header(type: 3, width: 1, height: 1, depth: 8, descriptor: 0) + [77])
        #expect(grey.pixels == [77, 77, 77, 255])
        let mirrored = try tga(
            header(type: 2, width: 2, height: 1, depth: 24, descriptor: 0x30) + [1, 2, 3, 4, 5, 6])
        #expect(mirrored.pixels == [6, 5, 4, 255, 3, 2, 1, 255])
    }

    @Test(
        "Bad TGAs are refused",
        arguments: [
            ("a run past the picture", [UInt8(10), 2, 1, 24, 0, 0x85, 1, 2, 3]),
            ("short pixel data", [2, 4, 4, 32, 0]),
            ("a colour map", [1, 1, 1, 8, 0]),
            ("16-bit pixels", [2, 1, 1, 16, 0]),
            ("an empty picture", [2, 0, 1, 24, 0]),
        ])
    func refused(name: String, spec: [UInt8]) {
        let bytes =
            header(
                type: spec[0], width: UInt16(spec[1]), height: UInt16(spec[2]), depth: spec[3],
                descriptor: spec[4]) + spec.dropFirst(5)
        #expect(throws: MalformedDataError.self, "\(name)") { try tga(bytes) }
        #expect(throws: MalformedDataError.self) { try tga([1, 2, 3]) }
    }

    @Test("A TGA claiming the largest picture in a few bytes is refused before anything is reserved")
    func hugeClaim() {
        let bytes = header(type: 2, width: 4096, height: 4096, depth: 32, descriptor: 0) + [1, 2, 3, 4]
        #expect(throws: MalformedDataError.self) { try tga(bytes) }
        let runs = header(type: 10, width: 4096, height: 4096, depth: 32, descriptor: 0) + [0x80, 1, 2, 3, 4]
        #expect(throws: MalformedDataError.self) { try tga(runs) }
        let oversize = header(type: 2, width: 4097, height: 1, depth: 24, descriptor: 0)
        #expect(throws: MalformedDataError.self) { try tga(oversize) }
    }

    @Test("An FTX holds its size, its alpha flag and its first level of texels")
    func ftx() throws {
        let bytes: [UInt8] = [2, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0] + [1, 2, 3, 4, 5, 6, 7, 8] + [9, 9]
        let image = try FTXImage(contents: bytes, file: "t.ftx").image
        #expect((image.width, image.height, image.hasAlpha) == (2, 1, true))
        #expect(image.pixels == [1, 2, 3, 4, 5, 6, 7, 8])
        #expect(!image.isOpaque)
    }

    @Test("Bad FTXs are refused: short, empty, too large, or shorter than their texels")
    func ftxRefused() {
        let short: [UInt8] = [4, 0, 0, 0, 4, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3]
        let zero: [UInt8] = [0, 0, 0, 0, 4, 0, 0, 0, 0, 0, 0, 0]
        let large: [UInt8] = [1, 16, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        let enormous: [UInt8] = [255, 255, 255, 255, 255, 255, 255, 255, 0, 0, 0, 0]
        for bytes in [short, zero, large, enormous, [1, 2, 3]] {
            #expect(throws: MalformedDataError.self) { try FTXImage(contents: bytes, file: "t.ftx") }
        }
    }
}
