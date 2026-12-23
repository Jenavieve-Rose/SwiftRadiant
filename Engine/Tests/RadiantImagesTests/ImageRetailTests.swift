// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantImages

/// Tests that decode every picture in the retail data (T3.2).
///
/// Follows: `testEveryRetailTextureDecodesAndMatchesItsHeader` in `ImageTests.cpp`; the reference's list of
/// known corrupt files (`kKnownCorrupt`) holds three model files and no picture, so every picture must decode.
@Suite("Retail images")
struct ImageRetailTests {
    @Test("Every retail TGA, FTX and JPEG decodes and matches its header", .tags(.retailData), RetailData.enabled)
    func everyRetailImageDecodes() throws {
        let assets = try RetailAssets()
        var counts = (ftx: 0, tga: 0, jpg: 0, ftxAlpha: 0)
        for entry in assets.entries(withExtension: "ftx") {
            let bytes = try assets.contents(of: entry)
            let image = try FTXImage(contents: bytes, file: entry.name).image
            #expect(image.width == Int(bytes[0]) | Int(bytes[1]) << 8 | Int(bytes[2]) << 16, "\(entry.name)")
            #expect(image.hasAlpha == (bytes[8] != 0), "\(entry.name)")
            if !image.hasAlpha { #expect(image.isOpaque, "\(entry.name)") }
            counts.ftx += 1
            counts.ftxAlpha += image.hasAlpha ? 1 : 0
        }
        for entry in assets.entries(withExtension: "tga") {
            let bytes = try assets.contents(of: entry)
            let image = try TargaImage(contents: bytes, file: entry.name).image
            #expect(image.width == Int(bytes[12]) | Int(bytes[13]) << 8, "\(entry.name)")
            #expect(image.height == Int(bytes[14]) | Int(bytes[15]) << 8, "\(entry.name)")
            #expect(image.hasAlpha == (bytes[16] == 32), "\(entry.name)")
            if bytes[16] == 24 { #expect(image.isOpaque, "\(entry.name)") }
            counts.tga += 1
        }
        for entry in assets.entries(withExtension: "jpg") {
            _ = try JPEGImage(contents: try assets.contents(of: entry), file: entry.name)
            counts.jpg += 1
        }
        #expect(counts.ftx == 3303)
        #expect(counts.tga == 22)
        #expect(counts.ftxAlpha == 964)
        #expect(counts.jpg == 0)
    }
}
