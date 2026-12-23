// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantTestSupport

/// Small, valid SKB, SKA and TAN files built in memory, for tests that need no retail data.
///
/// The skeleton has a root bone and a child 10 units along the root's x axis, and one surface of one triangle
/// whose vertices hang off the child. The animation has two frames: the root at rest, then turned a quarter turn
/// so that its x axis points along -y. The TAN model has two frames of one triangle and one tag.
enum ModelSampleFiles {
    /// The byte offsets of fields the malformed-file tests change.
    enum Offset {
        /// The version, in every format.
        static let version = 4

        /// The SKB surface count, then its bone count; the SKA frame count and bone count in version 3.
        static let skbSurfaceCount = 72, skbBoneCount = 76, skbEnd = 88

        /// The SKA frame count, bone count and frame time in version 3.
        static let skaFrameCount = 76, skaBoneCount = 80, skaFrameTime = 88

        /// The TAN frame, tag and surface counts, and the end offset.
        static let tanFrameCount = 72, tanTagCount = 76, tanSurfaceCount = 80, tanEnd = 172

        /// The first SKB surface; its triangles' first index lies 96 bytes on.
        static let skbSurface = 92 + 72 * 2

        /// The first TAN surface; its frame count lies 68 bytes on and its first index 104 bytes on.
        static let tanSurface = 176 + 68 * 2 + (64 + 48 * 2)
    }

    /// The sine and cosine of an eighth of a turn, as version 3 shorts.
    static let halfTurnComponent: Int16 = 23170

    /// Returns a skeletal model with two bones and one surface.
    ///
    /// - Parameter version: The version, 1...3; version 1 bones have no flags.
    /// - Returns: The file.
    static func skeletalModel(version: Int32 = 3) -> [UInt8] {
        let boneSize = version == 1 ? 68 : 72
        let surfacesOffset = 92 + boneSize * 2
        let surfaceSize = 96 + 12 + 12 + 3 * 44
        var builder = ByteBuilder()
        builder.append(UInt32(0x204C_4B53))
        builder.append(version)
        builder.append(text: "sample", paddedTo: 64)
        for value in [1, 2, 92, surfacesOffset, surfacesOffset + surfaceSize] { builder.append(Int32(value)) }
        for (parent, name) in [(-1, "root"), (0, "tag_child")] {
            builder.append(Int32(parent))
            if version != 1 { builder.append(Int32(parent == -1 ? 0 : 1)) }
            builder.append(text: name, paddedTo: 64)
        }
        builder.append(UInt32(0x204C_4B53))
        builder.append(text: "skin", paddedTo: 64)
        for value in [1, 3, 0, 96, 120, 108, surfaceSize] { builder.append(Int32(value)) }
        for value in [0, 1, 2, 0, 0, 1] { builder.append(Int32(value)) }  // the triangle, then the collapse map
        for vertex in 0..<3 {
            for value: Float in [0, 0, 1, 0, 0] { builder.append(value) }
            builder.append(Int32(1))
            builder.append(Int32(1))
            for value: Float in [1, 0, Float(vertex), 0] { builder.append(value) }
        }
        return [UInt8](builder.data)
    }

    /// Returns a skeletal animation of two frames for the two-bone skeleton.
    ///
    /// - Parameter version: The version: 3 packs shorts, 1 and 2 store floats.
    /// - Returns: The file.
    static func skeletalAnimation(version: Int32 = 3) -> [UInt8] {
        var builder = ByteBuilder()
        builder.append(UInt32(0x4E41_4B53))
        builder.append(version)
        builder.append(text: "turn", paddedTo: 64)
        if version == 3 { builder.append(Int32(0)) }
        builder.append(Int32(2))
        builder.append(Int32(2))
        for value: Float in [0.2, 0.1, 0, 0, 0] { builder.append(value) }
        if version != 3 { builder.append(Int32(0)) }
        builder.append(Int32(108))
        for frame in 0..<2 {
            for value: Float in [-1, -11, -1, 11, 1, 1, 12, 0, 0, 0] { builder.append(value) }
            let turn = frame == 1 ? halfTurnComponent : 0
            appendBone(
                &builder, rotation: [0, 0, turn, frame == 1 ? halfTurnComponent : 32767], offset: [0, 0, 0],
                version: version)
            appendBone(&builder, rotation: [0, 0, 0, 32767], offset: [630, 0, 0], version: version)
        }
        return [UInt8](builder.data)
    }

    /// Appends one bone of an animation frame.
    ///
    /// - Parameters:
    ///   - builder: The file so far.
    ///   - rotation: The quaternion as shorts over 32767.
    ///   - offset: The offset as shorts over 63.
    ///   - version: The version, which decides shorts or floats.
    private static func appendBone(_ builder: inout ByteBuilder, rotation: [Int16], offset: [Int16], version: Int32) {
        if version == 3 {
            for value in rotation + offset + [0] { builder.append(value) }
        } else {
            for value in rotation { builder.append(Float(value) / 32767) }
            for value in offset { builder.append(Float(value) / 63) }
        }
    }

    /// Returns a TAN model of two frames, one tag and one triangle.
    ///
    /// The triangle's vertices pack as 0, 1 and 2 on x; frame 0 scales them by 1 and frame 1 by 2 and moves them
    /// up 4. The tag sits at x = 1 in frame 0 and x = 3 in frame 1.
    ///
    /// - Returns: The file.
    static func tanModel() -> [UInt8] {
        let framesOffset = 176
        let tagOffset = framesOffset + 68 * 2
        let surfaceOffset = tagOffset + 64 + 48 * 2
        let surfaceSize = 104 + 12 + 12 + 24 + 3 * 2 * 8
        var builder = ByteBuilder()
        builder.append(UInt32(0x204E_4154))
        builder.append(Int32(2))
        builder.append(text: "sample", paddedTo: 64)
        for value in [2, 1, 1] { builder.append(Int32(value)) }
        for value: Float in [0.2, 0, 0, 0] { builder.append(value) }
        builder.append(Int32(framesOffset))
        builder.append(Int32(surfaceOffset))
        for slot in 0..<16 { builder.append(Int32(slot == 0 ? tagOffset : 0)) }
        builder.append(Int32(surfaceOffset + surfaceSize))
        for frame in 0..<2 {
            let scale = Float(frame + 1)
            for value: Float in [0, 0, Float(frame * 4), 2 * scale, 0, Float(frame * 4)] { builder.append(value) }
            for value: Float in [scale, 1, 1, 0, 0, Float(frame * 4), 0, 0, 0, 3, 0.1] { builder.append(value) }
        }
        builder.append(text: "tag_barrel", paddedTo: 64)
        for frame in 0..<2 {
            for value: Float in [Float(frame * 2 + 1), 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1] { builder.append(value) }
        }
        builder.append(UInt32(0x204E_4154))
        builder.append(text: "skin", paddedTo: 64)
        for value in [2, 3, 0, 1, 104, 116, 128, 152, surfaceSize] { builder.append(Int32(value)) }
        for value in [0, 1, 2, 0, 0, 1] { builder.append(Int32(value)) }
        for value: Float in [0, 0, 1, 0, 0, 1] { builder.append(value) }
        for _ in 0..<2 {
            for vertex in 0..<3 { for value in [UInt16(vertex), 0, 0, 0] { builder.append(value) } }
        }
        return [UInt8](builder.data)
    }

    /// Returns bytes with a 32-bit integer written over four of them.
    ///
    /// - Parameters:
    ///   - bytes: The file.
    ///   - value: The integer.
    ///   - offset: Where to write it.
    /// - Returns: The changed file.
    static func patched(_ bytes: [UInt8], _ value: Int32, at offset: Int) -> [UInt8] {
        var bytes = bytes
        for index in 0..<4 { bytes[offset + index] = UInt8(truncatingIfNeeded: value >> (8 * index)) }
        return bytes
    }
}
