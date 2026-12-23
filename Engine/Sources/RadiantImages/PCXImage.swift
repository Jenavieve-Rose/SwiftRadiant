// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `pcx_t`, id's Quake II common/qfiles.h, and `LoadPCX`, its common/lbmlib.c
public import RadiantFoundation

/// A PCX picture with 256 colours, and its palette.
///
/// Quake II draws its skins and menus with them, and its palette is that of `pics/colormap.pcx`.
///
/// ```swift
/// let palette = try PCXImage(contents: bytes, file: "pics/colormap.pcx").palette
/// ```
public struct PCXImage: Equatable, Sendable {
    /// The size of the header in bytes.
    private static let headerSize = 128

    /// The picture.
    public let image: IndexedImage

    /// The picture's own palette, from the end of the file.
    public let palette: Palette

    /// Reads a picture.
    ///
    /// id's `LoadPCX` ignores the length of a stored row, so it skews a picture whose rows are padded, and lets a run
    /// go past the end of its row, so a damaged file writes outside the picture. Here padding is dropped and a run
    /// ends with its row. No PCX in Quake II or its mission packs has either, so all of them decode as they do there.
    ///
    /// - Parameters:
    ///   - contents: The whole file.
    ///   - file: The file's path, for error messages.
    /// - Throws: `MalformedDataError` when it is cut short, its size is impossible, or it is another kind of PCX.
    public init(contents: [UInt8], file: String) throws(MalformedDataError) {
        let whole = BinaryReader(contents, file: file)
        var header = whole
        guard try header.readBytes(4) == [10, 5, 1, 8] else {
            throw whole.malformed("not a PCX with 256 colours")
        }
        let left = Int(try header.read(UInt16.self))
        let top = Int(try header.read(UInt16.self))
        let width = Int(try header.read(UInt16.self)) - left + 1
        let height = Int(try header.read(UInt16.self)) - top + 1
        // Two resolutions, sixteen colours and an unused byte stand before the number of planes.
        try header.skip(4 + 48 + 1)
        let planes = try header.read(UInt8.self)
        let rowSize = Int(try header.read(UInt16.self))
        let sizes = 1...RGBAImage.maximumDimension
        guard sizes.contains(width), sizes.contains(height), rowSize >= width else {
            throw header.malformed("a picture of \(width) by \(height) pixels in rows of \(rowSize) bytes")
        }
        guard planes == 1 else { throw header.malformed("\(planes) colour planes") }
        let bodySize = contents.count - Self.headerSize - Palette.size
        var body = try whole.section("pixels", at: Self.headerSize, count: bodySize)
        var pixels: [UInt8] = []
        pixels.reserveCapacity(width * height)
        for _ in 0..<height { pixels += try Self.readRow(from: &body, size: rowSize).prefix(width) }
        image = IndexedImage(width: width, height: height, pixels: pixels)
        palette = try Palette(contents: Array(contents.suffix(Palette.size)), file: file)
    }

    /// Reads one row.
    ///
    /// A byte of 192 or more is the length of a run plus 192, and the byte after it is what repeats.
    ///
    /// - Parameters:
    ///   - body: The pixels' reader, which moves to the next row.
    ///   - size: The number of bytes in a row once decoded.
    /// - Returns: The row, exactly `size` bytes.
    /// - Throws: `MalformedDataError` when the pixels end before the row does.
    private static func readRow(from body: inout BinaryReader, size: Int) throws(MalformedDataError) -> [UInt8] {
        var row: [UInt8] = []
        row.reserveCapacity(size)
        while row.count < size {
            let byte = try body.read(UInt8.self)
            guard byte >= 0xC0 else {
                row.append(byte)
                continue
            }
            let length = min(Int(byte & 0x3F), size - row.count)
            row += repeatElement(try body.read(UInt8.self), count: length)
        }
        return row
    }
}
