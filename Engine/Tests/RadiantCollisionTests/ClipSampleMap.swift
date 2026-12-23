// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantBSP
import RadiantTestSupport

@testable import RadiantCollision

/// Builds a small version 12 map in memory for the clip map's unit tests; no binary fixtures are kept.
///
/// The world is split at x = 0 by one node: leaf 1 in front (cluster 1, area 1) holds a solid cube brush over
/// x 8…24, y and z −8…8, and two 3 × 3 patches (one solid, one water, which doesn't collide); leaf 0 behind
/// (cluster 0, area 0) is empty. Submodel 1 is a water cube over x −24…−8. Cluster 0 sees only itself; cluster 1
/// sees both.
struct ClipSampleMap {
    /// The bytes of each lump.
    var lumps: [BSPLump: [UInt8]] = [:]

    /// The sample map, vised.
    init() {
        lumps[.shaders] =
            Self.shader("textures/test/solid", contents: 1, subdivisions: 0)
            + Self.shader("textures/test/water", contents: 0x20, subdivisions: 32)
        var planes: [Float] = [1, 0, 0, 0]
        planes += Self.cube(mins: [8, -8, -8], maxs: [24, 8, 8])
        planes += Self.cube(mins: [-24, -8, -8], maxs: [-8, 8, 8])
        lumps[.planes] = Self.floats(planes)
        lumps[.brushSides] = Self.words((0..<12).flatMap { [UInt32($0 + 1), $0 < 6 ? 0 : 1] })
        lumps[.brushes] = Self.words([0, 6, 0, 6, 6, 1])
        lumps[.leafBrushes] = Self.words([0])
        lumps[.leafSurfaces] = Self.words([0, 1])
        let none = UInt32(bitPattern: -1)
        lumps[.leafs] =
            Self.words([0, 0] + [UInt32](repeating: 0, count: 6) + [0, 0, 0, 0])
            + Self.words([1, 1] + [UInt32](repeating: 0, count: 6) + [0, 2, 0, 1])
        lumps[.nodes] = Self.words([0, UInt32(bitPattern: -2), none] + [UInt32](repeating: 0, count: 6))
        lumps[.surfaces] = Self.patch(shader: 0, firstVertex: 0) + Self.patch(shader: 1, firstVertex: 9)
        lumps[.drawVerts] = (0..<18).flatMap { Self.vertex(Float($0 % 3) * 8, Float($0 / 3 % 3) * 8) }
        lumps[.models] =
            Self.floats([-32, -32, -32, 32, 32, 32]) + Self.words([0, 2, 0, 1])
            + Self.floats([-24, -8, -8, -8, 8, 8]) + Self.words([0, 0, 1, 1])
        lumps[.visibility] = Self.words([2, 1]) + [0b01, 0b11]
        lumps[.entities] = Array("{ \"classname\" \"worldspawn\" }\u{0}".utf8)
    }

    /// The sample without visibility, its leafs in no cluster, as an unvised map's are.
    var unvised: ClipSampleMap {
        var copy = self
        copy.lumps[.visibility] = []
        let none = UInt32(bitPattern: -1)
        copy.lumps[.leafs] =
            Self.words([none, 0] + [UInt32](repeating: 0, count: 6) + [0, 0, 0, 0])
            + Self.words([none, 1] + [UInt32](repeating: 0, count: 6) + [0, 2, 0, 1])
        return copy
    }

    /// The file: the header and directory, then the lumps one after another.
    var bytes: [UInt8] {
        var builder = ByteBuilder()
        builder.append(BSPHeader.ident)
        builder.append(BSPHeader.version)
        builder.append(UInt32(0))
        var position = BSPHeader.size
        for lump in BSPLump.allCases {
            let length = lumps[lump]?.count ?? 0
            builder.append(UInt32(position))
            builder.append(UInt32(length))
            position += length
        }
        for lump in BSPLump.allCases { builder.append(bytes: lumps[lump] ?? []) }
        return Array(builder.data)
    }

    /// Decodes the map and loads its clip map.
    ///
    /// - Returns: The clip map.
    /// - Throws: ``MalformedDataError`` when the bytes are refused.
    func clipMap() throws -> ClipMap {
        try ClipMap(map: try BSPMap(bytes: bytes, name: "maps/sample.bsp"))
    }

    /// Six planes bounding a box, in the order `CM_BoundBrush` reads them: −x, +x, −y, +y, −z, +z.
    private static func cube(mins: SIMD3<Float>, maxs: SIMD3<Float>) -> [Float] {
        (0..<3).flatMap { axis -> [Float] in
            var normal = SIMD3<Float>.zero
            normal[axis] = 1
            return [-normal.x, -normal.y, -normal.z, -mins[axis], normal.x, normal.y, normal.z, maxs[axis]]
        }
    }

    /// A shader record.
    private static func shader(_ name: String, contents: UInt32, subdivisions: UInt32) -> [UInt8] {
        var builder = ByteBuilder()
        builder.append(text: name, paddedTo: 64)
        for value in [0, contents, subdivisions] { builder.append(value) }
        return Array(builder.data)
    }

    /// A 3 × 3 patch surface record.
    private static func patch(shader: UInt32, firstVertex: UInt32) -> [UInt8] {
        let none = UInt32(bitPattern: -1)
        let head: [UInt32] = [shader, none, 2, firstVertex, 9, 0, 0, none, 0, 0, 0, 0]
        return words(head) + floats([Float](repeating: 0, count: 12)) + words([3, 3]) + floats([0])
    }

    /// A draw vertex at (x, y, 0).
    private static func vertex(_ x: Float, _ y: Float) -> [UInt8] {
        floats([x, y, 0, 0, 0, 0, 0, 0, 0, 1]) + [255, 255, 255, 255]
    }

    /// Writes 32-bit words.
    private static func words(_ values: [UInt32]) -> [UInt8] {
        var builder = ByteBuilder()
        for value in values { builder.append(value) }
        return Array(builder.data)
    }

    /// Writes 32-bit floats.
    private static func floats(_ values: [Float]) -> [UInt8] {
        var builder = ByteBuilder()
        for value in values { builder.append(value) }
        return Array(builder.data)
    }
}
