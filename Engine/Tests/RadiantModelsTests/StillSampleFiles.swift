// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantTestSupport

/// Small model files built in memory, each with a triangle wound clockwise seen from +z, as id's files are.
enum StillSampleFiles {
    /// The corners of the sample triangle: clockwise seen from +z.
    static let corners: [SIMD3<UInt8>] = [SIMD3(0, 0, 0), SIMD3(0, 4, 0), SIMD3(4, 0, 0)]

    /// The number of the normal (0, 0, 1) in id's table.
    static let upNormal: UInt8 = 5

    /// An `.mdl` with an 8 by 4 skin, two triangles (the second back-facing) and one frame.
    ///
    /// Corner 0 is on the seam, so the back-facing triangle reads it half the skin further right.
    ///
    /// - Parameter isGrouped: Whether the skin and the frame are groups of two.
    /// - Returns: The file.
    static func mdl(isGrouped: Bool = false) -> [UInt8] {
        var file = ByteBuilder()
        file.append(text: "IDPO", paddedTo: 4)
        file.append(Int32(6))
        for value: Float in [2, 2, 2, 10, 20, 30, 16, 0, 0, 0] { file.append(value) }
        for value: Int32 in [1, 8, 4, 3, 2, 1, 0, 0] { file.append(value) }
        file.append(Float(1))
        appendSkin(to: &file, isGrouped: isGrouped)
        for (onSeam, s, t): (Int32, Int32, Int32) in [(0x20, 0, 0), (0, 3, 0), (0, 0, 3)] {
            file.append(onSeam)
            file.append(s)
            file.append(t)
        }
        for front: Int32 in [1, 0] {
            file.append(front)
            for index: Int32 in [0, 1, 2] { file.append(index) }
        }
        appendFrame(to: &file, isGrouped: isGrouped)
        return [UInt8](file.data)
    }

    /// Appends the skin, whose pixels count up from 0.
    private static func appendSkin(to file: inout ByteBuilder, isGrouped: Bool) {
        file.append(Int32(isGrouped ? 1 : 0))
        if isGrouped {
            file.append(Int32(2))
            file.append(Float(0.1))
            file.append(Float(0.2))
        }
        file.append(bytes: (0..<32).map { UInt8($0) })
        if isGrouped { file.append(bytes: [UInt8](repeating: 200, count: 32)) }
    }

    /// Appends the frame.
    private static func appendFrame(to file: inout ByteBuilder, isGrouped: Bool) {
        file.append(Int32(isGrouped ? 1 : 0))
        if isGrouped {
            file.append(Int32(2))
            file.append(bytes: [UInt8](repeating: 0, count: 8))
            file.append(Float(0.1))
            file.append(Float(0.2))
        }
        for _ in 0..<(isGrouped ? 2 : 1) {
            file.append(bytes: [UInt8](repeating: 0, count: 8))
            file.append(text: "stand1", paddedTo: 16)
            for corner in corners { file.append(bytes: [corner.x, corner.y, corner.z, upNormal]) }
        }
    }

    /// An `.md2` with one skin of 8 by 4, one triangle and one frame.
    static func md2() -> [UInt8] {
        var file = ByteBuilder()
        file.append(text: "IDP2", paddedTo: 4)
        // version, skin size, frame size, counts of skins, corners, places, triangles, commands, frames,
        // then the offsets of skins, places, triangles, frames, commands and the end
        let numbers: [Int32] = [8, 8, 4, 52, 1, 3, 3, 1, 0, 1, 68, 132, 144, 156, 208, 208]
        for number in numbers { file.append(number) }
        file.append(text: "models/x/skin.pcx", paddedTo: 64)
        for (s, t): (Int16, Int16) in [(0, 0), (4, 0), (0, 2)] {
            file.append(s)
            file.append(t)
        }
        for index: UInt16 in [0, 1, 2, 0, 1, 2] { file.append(index) }
        for value: Float in [2, 2, 2, 10, 20, 30] { file.append(value) }
        file.append(text: "stand1", paddedTo: 16)
        for corner in corners { file.append(bytes: [corner.x, corner.y, corner.z, upNormal]) }
        return [UInt8](file.data)
    }

    /// An `.md3` with one frame, no tags and one surface of one triangle.
    static func md3() -> [UInt8] {
        var file = ByteBuilder()
        file.append(text: "IDP3", paddedTo: 4)
        file.append(Int32(15))
        file.append(text: "models/x/x.md3", paddedTo: 64)
        // flags, frames, tags, surfaces, skins, offsets of frames, tags, surfaces and the end
        for number: Int32 in [0, 1, 0, 1, 0, 108, 164, 164, 0] { file.append(number) }
        file.append(bytes: [UInt8](repeating: 0, count: 56))
        file.append(text: "IDP3", paddedTo: 4)
        file.append(text: "body", paddedTo: 64)
        // flags, frames, shaders, corners, triangles, offsets of triangles, shaders, places, corners, end
        for number: Int32 in [0, 1, 1, 3, 1, 108, 120, 188, 212, 236] { file.append(number) }
        for index: Int32 in [0, 1, 2] { file.append(index) }
        file.append(text: "models/x/skin", paddedTo: 64)
        file.append(Int32(0))
        for value: Float in [0, 0, 1, 0, 0, 0.5] { file.append(value) }
        for corner in corners {
            for axis in 0..<3 { file.append(Int16(corner[axis]) * 64) }
            file.append(UInt16(0))
        }
        return [UInt8](file.data)
    }

    /// A version 29 BSP with one square face on the plane z = 0, facing up, and a second face in no model.
    ///
    /// - Parameter hasPicture: Whether the texture lump holds the face's picture.
    /// - Returns: The file.
    static func bsp(hasPicture: Bool = true) -> [UInt8] {
        var lumps = [[UInt8]](repeating: [], count: 15)
        lumps[1] = floats([0, 0, 1, 0]) + ints([2])
        lumps[2] = textureLump(hasPicture: hasPicture)
        lumps[3] = floats([0, 0, 0, 0, 16, 0, 16, 16, 0, 16, 0, 0])
        lumps[6] = floats([1, 0, 0, 0, 0, -1, 0, 16]) + ints([0, 0])
        let face = shorts([0, 0]) + ints([0]) + shorts([4, 0]) + [0, 0, 0, 0] + ints([-1])
        lumps[7] = face + face
        lumps[12] = shorts([0, 0, 0, 1, 1, 2, 2, 3, 3, 0])
        lumps[13] = ints([1, 2, 3, 4])
        lumps[14] = floats([0, 0, 0, 16, 16, 0, 0, 0, 0]) + ints([0, 0, 0, 0, 0, 0, 1])
        var file = ByteBuilder()
        file.append(Int32(29))
        var offset: Int32 = 4 + 15 * 8
        for lump in lumps {
            file.append(offset)
            file.append(Int32(lump.count))
            offset += Int32(lump.count)
        }
        for lump in lumps { file.append(bytes: lump) }
        return [UInt8](file.data)
    }

    /// A texture lump with one 16 by 16 picture, or with one entry that has none.
    private static func textureLump(hasPicture: Bool) -> [UInt8] {
        guard hasPicture else { return ints([1, -1]) }
        var file = ByteBuilder()
        for number: Int32 in [1, 8] { file.append(number) }
        file.append(text: "med100", paddedTo: 16)
        for number: Int32 in [16, 16, 40, 296, 360, 376] { file.append(number) }
        for (size, colour): (Int, UInt8) in [(256, 7), (64, 1), (16, 2), (4, 3)] {
            file.append(bytes: [UInt8](repeating: colour, count: size))
        }
        return [UInt8](file.data)
    }

    /// Little-endian floats.
    private static func floats(_ values: [Float]) -> [UInt8] {
        var file = ByteBuilder()
        for value in values { file.append(value) }
        return [UInt8](file.data)
    }

    /// Little-endian 32-bit integers.
    private static func ints(_ values: [Int32]) -> [UInt8] {
        var file = ByteBuilder()
        for value in values { file.append(value) }
        return [UInt8](file.data)
    }

    /// Little-endian 16-bit integers.
    private static func shorts(_ values: [UInt16]) -> [UInt8] {
        var file = ByteBuilder()
        for value in values { file.append(value) }
        return [UInt8](file.data)
    }
}
