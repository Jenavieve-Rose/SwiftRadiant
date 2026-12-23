// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadTan`, `TanModel`, `TanFrame` and `TanTag` in the reference's `engine/formats/src/tan.cpp` and
// `tan.h` (Ritual's `tikiHeader_t`, `tikiFrame_t`, `tikiTag_t` and `tikiTagData_t` in `qfiles.h`)
import RadiantFoundation

/// One frame of a TAN model (`tikiFrame_t`).
public struct TANFrame: Equatable, Sendable {
    /// The box round the frame's vertices.
    public var bounds: Bounds

    /// The scale that turns packed vertex coordinates into model units.
    public var scale: Vector3

    /// The offset added to scaled vertex coordinates.
    public var offset: Vector3

    /// How far the model moves during the frame.
    public var delta: Vector3

    /// The frame's radius.
    public var radius: Float

    /// The time the frame shows, in seconds.
    public var frameTime: Float
}

/// A named tag of a TAN model, placed in each frame (`tikiTag_t`, `tikiTagData_t`).
public struct TANTag: Equatable, Sendable {
    /// The tag's name, such as `tag_barrel`.
    public var name: String

    /// The tag's placement in each frame.
    public var frames: [TagOrientation]
}

/// A TIKI vertex-animated model (`.tan`, version 2): surfaces whose vertices are stored for every frame, and tags.
///
/// The 176-byte header holds the ident `TAN `, the version, the name, the frame, tag and surface counts, the total
/// time and delta, the offsets of the frames and surfaces, 16 tag offsets and the end offset. A position decodes as
/// the packed value times the frame's scale plus its offset.
///
/// ```swift
/// let gun = try TANModel(bytes: bytes, file: "models/weapons/pistol/pistol.tan")
/// let barrel = gun.tag(0, frame: 0)
/// ```
public struct TANModel: Equatable, Sendable {
    /// The file's ident, `TAN ` read as a little-endian integer.
    public static let ident: UInt32 = 0x204E_4154

    /// The only version.
    public static let version: Int32 = 2

    /// The size of the header in bytes.
    static let headerSize = 176

    /// The size of a frame in bytes.
    static let frameSize = 68

    /// The size of one frame of a tag in bytes: an origin and three axes.
    static let tagFrameSize = 48

    /// The name stored in the file.
    public var name: String

    /// The animation's length in seconds.
    public var totalTime: Float

    /// How far the model moves over the whole animation.
    public var totalDelta: Vector3

    /// The frames, at least one.
    public var frames: [TANFrame]

    /// The surfaces.
    public var surfaces: [TANSurface]

    /// The tags.
    public var tags: [TANTag]

    /// Decodes a TAN file.
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - file: The file's path, for errors.
    /// - Throws: ``MalformedDataError`` when the file is shorter than its header, has the wrong ident or a version
    ///   other than 2, a frame count outside 1...2048, more than 16 tags or 32 surfaces, a surface whose frame
    ///   count differs, or any count, offset or index that points outside the file or its tables.
    public init(bytes: [UInt8], file: String) throws(MalformedDataError) {
        guard bytes.count >= Self.headerSize else {
            throw MalformedDataError(file: file, section: "header", offset: 0, reason: "shorter than the header")
        }
        var header = BinaryReader(bytes, file: file, section: "header")
        guard try header.read(UInt32.self) == Self.ident else { throw header.malformed("wrong ident, not TAN") }
        let versionReader = header
        let version = try header.read(Int32.self)
        guard version == Self.version else { throw versionReader.malformed("wrong version \(version)") }
        name = try header.readModelName(width: 64, of: "model")
        let layout = try TANLayout(reading: &header, fileSize: bytes.count)
        totalTime = layout.totalTime
        totalDelta = layout.totalDelta
        let whole = BinaryReader(bytes, file: file)
        frames = try Self.readFrames(from: whole, layout: layout)
        tags = try Self.readTags(from: whole, layout: layout)
        surfaces = try Self.readSurfaces(from: whole, layout: layout)
    }

    /// Reads the frames.
    ///
    /// - Parameters:
    ///   - file: A reader over the whole file.
    ///   - layout: The header's counts and offsets.
    /// - Returns: The frames.
    /// - Throws: ``MalformedDataError`` when the frames lie outside the file.
    private static func readFrames(from file: BinaryReader, layout: TANLayout) throws(MalformedDataError) -> [TANFrame]
    {
        let size = layout.frameCount * frameSize
        guard ModelRange.fits(layout.framesOffset, count: size, within: layout.end) else {
            throw MalformedDataError(
                file: file.file, section: "frames", offset: layout.framesOffset, reason: "frames out of range")
        }
        var reader = try file.section("frames", at: layout.framesOffset, count: size)
        var frames: [TANFrame] = []
        frames.reserveCapacity(layout.frameCount)
        for _ in 0..<layout.frameCount {
            let bounds = Bounds(minimum: try reader.readVector(), maximum: try reader.readVector())
            let (scale, offset, delta) = (try reader.readVector(), try reader.readVector(), try reader.readVector())
            frames.append(
                TANFrame(
                    bounds: bounds, scale: scale, offset: offset, delta: delta, radius: try reader.readFloat(),
                    frameTime: try reader.readFloat()))
        }
        return frames
    }

    /// Reads the tags: each a name, then an origin and three axes per frame.
    ///
    /// - Parameters:
    ///   - file: A reader over the whole file.
    ///   - layout: The header's counts and offsets.
    /// - Returns: The tags.
    /// - Throws: ``MalformedDataError`` when a tag lies outside the file or its name is not terminated.
    private static func readTags(from file: BinaryReader, layout: TANLayout) throws(MalformedDataError) -> [TANTag] {
        var tags: [TANTag] = []
        tags.reserveCapacity(layout.tagCount)
        for index in 0..<layout.tagCount {
            let offset = layout.tagOffsets[index]
            let size = 64 + layout.frameCount * tagFrameSize
            guard ModelRange.fits(offset, count: size, within: layout.end) else {
                throw MalformedDataError(
                    file: file.file, section: "tag \(index)", offset: offset, reason: "out of range")
            }
            var reader = try file.section("tag \(index)", at: offset, count: size)
            let name = try reader.readModelName(width: 64, of: "tag")
            var frames: [TagOrientation] = []
            frames.reserveCapacity(layout.frameCount)
            for _ in 0..<layout.frameCount {
                let origin = try reader.readVector()
                let axis = Axis(
                    forward: try reader.readVector(), left: try reader.readVector(), up: try reader.readVector())
                frames.append(TagOrientation(origin: origin, axis: axis))
            }
            tags.append(TANTag(name: name, frames: frames))
        }
        return tags
    }
}

/// The counts, times and offsets of a TAN header, checked against the limits and the file's size.
struct TANLayout {
    /// The number of frames, 1...2048.
    let frameCount: Int

    /// The number of tags, 0...16.
    let tagCount: Int

    /// The number of surfaces, 0...32.
    let surfaceCount: Int

    /// The animation's length in seconds.
    let totalTime: Float

    /// The movement over the whole animation.
    let totalDelta: Vector3

    /// The offset of the frames.
    let framesOffset: Int

    /// The offset of the first surface.
    let surfacesOffset: Int

    /// The offsets of the 16 tag slots.
    let tagOffsets: [Int]

    /// The end offset, inside the file and past the header; every table lies before it.
    let end: Int

    /// Reads the fields that follow the name.
    ///
    /// - Parameters:
    ///   - header: The header reader, just past the name.
    ///   - fileSize: The file's size in bytes.
    /// - Throws: ``MalformedDataError`` when a count is outside its limits or the end is out of range.
    init(reading header: inout BinaryReader, fileSize: Int) throws(MalformedDataError) {
        let start = header
        frameCount = try header.readInt()
        tagCount = try header.readInt()
        surfaceCount = try header.readInt()
        totalTime = try header.readFloat()
        totalDelta = try header.readVector()
        framesOffset = try header.readInt()
        surfacesOffset = try header.readInt()
        var offsets: [Int] = []
        for _ in 0..<ModelLimits.tags { offsets.append(try header.readInt()) }
        tagOffsets = offsets
        let endReader = header
        end = try header.readInt()
        guard (1...ModelLimits.frames).contains(frameCount) else {
            throw start.malformed("frame count \(frameCount) outside 1...\(ModelLimits.frames)")
        }
        guard (0...ModelLimits.tags).contains(tagCount) else { throw start.malformed("tag count exceeds the limit") }
        guard (0...ModelLimits.surfaces).contains(surfaceCount) else {
            throw start.malformed("surface count exceeds the limit")
        }
        guard end >= TANModel.headerSize, end <= fileSize else { throw endReader.malformed("end offset out of range") }
    }
}
