// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `miptex_t`, id's Quake II common/qfiles.h
public import RadiantFoundation

/// A Quake II wall texture: the picture in four sizes, and what a face with it is like.
///
/// A face in a map can change the flags and the value; these are what it starts with. The colours are those of the
/// game's one palette, in `pics/colormap.pcx`.
///
/// ```swift
/// let texture = try WALTexture(contents: bytes, file: "textures/e1u1/floor1_3.wal")
/// let glows = texture.surfaceFlags & 1 != 0
/// ```
public struct WALTexture: Equatable, Sendable {
    /// The name the texture was made under, which a renamed file may contradict.
    public let name: String

    /// The picture, then the same at half, a quarter and an eighth of its size.
    public let levels: [IndexedImage]

    /// The name of the animation's next frame, or an empty string.
    public let nextFrame: String

    /// The surface flags (`SURF_*`).
    public let surfaceFlags: UInt32

    /// The content flags (`CONTENTS_*`).
    public let contentFlags: UInt32

    /// The amount of light a face with the light flag gives off.
    public let value: Int32

    /// Reads a texture.
    ///
    /// - Parameters:
    ///   - contents: The whole file.
    ///   - file: The file's path, for error messages.
    /// - Throws: `MalformedDataError` when it is cut short or its size is impossible.
    public init(contents: [UInt8], file: String) throws(MalformedDataError) {
        let whole = BinaryReader(contents, file: file)
        var header = whole
        name = try header.readText(width: 32)
        levels = try MipLevels.read(header: &header, in: whole)
        nextFrame = try header.readText(width: 32)
        surfaceFlags = try header.read(UInt32.self)
        contentFlags = try header.read(UInt32.self)
        value = try header.read(Int32.self)
    }
}
