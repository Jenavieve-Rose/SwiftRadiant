// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: `LoadSka`, `SkaAnim` and `SkaFrame` in the reference's `engine/formats/src/skeletal.cpp` and
// `skeletal.h` (Ritual's `skelAnimHeader_t`, `skelFrame_t` and `skelBone_t` in `qfiles.h`)
import RadiantFoundation

/// One frame of a skeletal animation (`skelFrame_t`).
public struct SkeletalFrame: Equatable, Sendable {
    /// The box round the posed model, as the exporter measured it.
    public var bounds: Bounds

    /// The radius of the posed model.
    public var radius: Float

    /// How far the model moves during the frame.
    public var delta: Vector3

    /// Each bone's rotation and offset relative to its parent, one per bone of the skeleton.
    public var bones: [BonePose]
}

/// A skeletal animation (`.ska`): bone poses at a fixed frame rate (`SkaAnim`).
///
/// The 108-byte header holds the ident `SKAN`, the version, the name, the kind (version 3 only), the frame and bone
/// counts, the total and frame times, the total delta and the offset of the frames. Version 3 packs each bone's
/// quaternion as four shorts over 32767 and its offset as three shorts over 63; versions 1 and 2 store seven
/// floats.
///
/// ```swift
/// let run = try SkeletalAnimation(bytes: bytes, file: "models/players/newjulie/run_norm.ska")
/// let seconds = run.totalTime
/// ```
public struct SkeletalAnimation: Equatable, Sendable {
    /// How the animation treats bone offsets (`TIKI_ANIM_*`).
    public enum Kind: Int32, Equatable, Sendable {
        /// Offsets move the bones (`TIKI_ANIM_NORMAL`).
        case normal = 0

        /// The animation carries no offsets (`TIKI_ANIM_NO_OFFSETS`).
        case noOffsets = 1
    }

    /// The file's ident, `SKAN` read as a little-endian integer.
    public static let ident: UInt32 = 0x4E41_4B53

    /// The packed version; versions 1 and 2 store floats.
    public static let version: Int32 = 3

    /// The size of the header in bytes.
    static let headerSize = 108

    /// The size of a frame before its bones, in bytes.
    static let frameBaseSize = 40

    /// The name stored in the file.
    public var name: String

    /// The file's version, 1...3.
    public var version: Int32

    /// How the animation treats offsets.
    ///
    /// Anything but 1 plays as normal: three retail files hold 0xCCCCCCCC.
    public var kind: Kind

    /// The number of bones each frame poses, which must equal the skeleton's.
    public var boneCount: Int

    /// The animation's length in seconds.
    public var totalTime: Float

    /// The time each frame shows, in seconds; positive.
    public var frameTime: Float

    /// How far the model moves over the whole animation.
    public var totalDelta: Vector3

    /// The frames, at least one.
    public var frames: [SkeletalFrame]

    /// Decodes a skeletal animation file.
    ///
    /// - Parameters:
    ///   - bytes: The file's contents.
    ///   - file: The file's path, for errors.
    /// - Throws: ``MalformedDataError`` when the file is shorter than its header, has the wrong ident or a version
    ///   outside 1...3, a frame count outside 1...2048, a bone count outside 1...100, a frame time that isn't
    ///   positive, a total time that isn't finite, or frames that lie outside the file.
    public init(bytes: [UInt8], file: String) throws(MalformedDataError) {
        guard bytes.count >= Self.headerSize else {
            throw MalformedDataError(file: file, section: "header", offset: 0, reason: "shorter than the header")
        }
        var header = BinaryReader(bytes, file: file, section: "header")
        guard try header.read(UInt32.self) == Self.ident else { throw header.malformed("wrong ident, not SKAN") }
        let versionReader = header
        version = try header.read(Int32.self)
        guard (1...Self.version).contains(version) else { throw versionReader.malformed("wrong version \(version)") }
        name = try header.readModelName(width: 64, of: "animation")
        let fields = try SkeletalAnimationHeader(reading: &header, packed: version == Self.version)
        kind = fields.kind == Kind.noOffsets.rawValue ? .noOffsets : .normal
        boneCount = fields.boneCount
        totalTime = fields.totalTime
        frameTime = fields.frameTime
        totalDelta = fields.totalDelta
        let boneSize = version == Self.version ? 16 : 28
        let frameSize = Self.frameBaseSize + boneSize * boneCount
        guard ModelRange.fits(fields.framesOffset, count: frameSize * fields.frameCount, within: bytes.count),
            fields.framesOffset >= Self.headerSize
        else { throw header.malformed("frames out of range") }
        var reader = try BinaryReader(bytes, file: file).section(
            "frames", at: fields.framesOffset, count: frameSize * fields.frameCount)
        var frames: [SkeletalFrame] = []
        frames.reserveCapacity(fields.frameCount)
        for _ in 0..<fields.frameCount {
            frames.append(try Self.readFrame(&reader, boneCount: boneCount, packed: version == Self.version))
        }
        self.frames = frames
    }

    /// Reads one frame: bounds, radius, delta and the bones.
    ///
    /// - Parameters:
    ///   - reader: The frames, at this one.
    ///   - boneCount: The number of bones.
    ///   - packed: Whether bones are packed shorts (version 3) or floats.
    /// - Returns: The frame.
    /// - Throws: ``MalformedDataError`` when the frame is cut short.
    private static func readFrame(
        _ reader: inout BinaryReader, boneCount: Int, packed: Bool
    ) throws(MalformedDataError) -> SkeletalFrame {
        let bounds = Bounds(minimum: try reader.readVector(), maximum: try reader.readVector())
        let radius = try reader.readFloat()
        let delta = try reader.readVector()
        var bones: [BonePose] = []
        bones.reserveCapacity(boneCount)
        for _ in 0..<boneCount {
            bones.append(packed ? try readPackedBone(&reader) : try readFloatBone(&reader))
        }
        return SkeletalFrame(bounds: bounds, radius: radius, delta: delta, bones: bones)
    }

    /// Reads a version 3 bone: four quaternion shorts over 32767, three offset shorts over 63, and padding.
    ///
    /// - Parameter reader: The frame, at the bone.
    /// - Returns: The bone's pose.
    /// - Throws: ``MalformedDataError`` when fewer than 16 bytes are left.
    private static func readPackedBone(_ reader: inout BinaryReader) throws(MalformedDataError) -> BonePose {
        let quaternionScale: Float = 1 / 32767
        let offsetScale: Float = 1 / 63
        let x = Float(try reader.read(Int16.self)) * quaternionScale
        let y = Float(try reader.read(Int16.self)) * quaternionScale
        let z = Float(try reader.read(Int16.self)) * quaternionScale
        let w = Float(try reader.read(Int16.self)) * quaternionScale
        let offsetX = Float(try reader.read(Int16.self)) * offsetScale
        let offsetY = Float(try reader.read(Int16.self)) * offsetScale
        let offsetZ = Float(try reader.read(Int16.self)) * offsetScale
        _ = try reader.read(Int16.self)  // padding
        return BonePose(rotation: Quaternion(x: x, y: y, z: z, w: w), offset: Vector3(offsetX, offsetY, offsetZ))
    }

    /// Reads a version 1 or 2 bone: a quaternion and an offset as seven floats.
    ///
    /// - Parameter reader: The frame, at the bone.
    /// - Returns: The bone's pose.
    /// - Throws: ``MalformedDataError`` when fewer than 28 bytes are left.
    private static func readFloatBone(_ reader: inout BinaryReader) throws(MalformedDataError) -> BonePose {
        let rotation = Quaternion(
            x: try reader.readFloat(), y: try reader.readFloat(), z: try reader.readFloat(), w: try reader.readFloat())
        return BonePose(rotation: rotation, offset: try reader.readVector())
    }
}

/// The fields of a skeletal animation's header after its name, checked against the limits.
struct SkeletalAnimationHeader {
    /// The stored kind; 0 for versions 1 and 2, which have none.
    let kind: Int32

    /// The number of frames, 1...2048.
    let frameCount: Int

    /// The number of bones, 1...100.
    let boneCount: Int

    /// The length in seconds, finite.
    let totalTime: Float

    /// The time of one frame, positive.
    let frameTime: Float

    /// The movement over the whole animation.
    let totalDelta: Vector3

    /// The offset of the first frame.
    let framesOffset: Int

    /// Reads the fields that follow the name.
    ///
    /// - Parameters:
    ///   - header: The header reader, just past the name.
    ///   - packed: Whether the file is version 3, which has a kind and no unused field.
    /// - Throws: ``MalformedDataError`` when a count or time is out of range.
    init(reading header: inout BinaryReader, packed: Bool) throws(MalformedDataError) {
        let start = header
        kind = packed ? try header.read(Int32.self) : 0
        frameCount = try header.readInt()
        boneCount = try header.readInt()
        totalTime = try header.readFloat()
        frameTime = try header.readFloat()
        totalDelta = try header.readVector()
        if !packed { _ = try header.read(Int32.self) }  // unused by the version 1 and 2 readers
        framesOffset = try header.readInt()
        guard (1...ModelLimits.frames).contains(frameCount) else {
            throw start.malformed("frame count \(frameCount) outside 1...\(ModelLimits.frames)")
        }
        guard (1...ModelLimits.bones).contains(boneCount) else {
            throw start.malformed("bone count \(boneCount) exceeds the limit \(ModelLimits.bones)")
        }
        guard frameTime > 0, totalTime.isFinite else { throw start.malformed("frame time is not positive") }
    }
}
