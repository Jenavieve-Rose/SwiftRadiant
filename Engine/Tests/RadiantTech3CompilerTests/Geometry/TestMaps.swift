// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ParseRawBrush and ParsePatch, id's q3map/map.c (the text they read)

/// Small map texts for the geometry tests.
enum TestMaps {
    /// An axial box brush's six sides in map text.
    ///
    /// - Parameters:
    ///   - mins: The least corner.
    ///   - maxs: The greatest corner.
    ///   - texture: The texture on every side, under `textures/`.
    /// - Returns: The brush's text.
    static func box(_ mins: SIMD3<Int>, _ maxs: SIMD3<Int>, texture: String = "test/wall") -> String {
        let (a, b) = (mins, maxs)
        let sides = [
            "( \(a.x) 0 0 ) ( \(a.x) 1 0 ) ( \(a.x) 0 1 )", "( \(b.x) 0 0 ) ( \(b.x) 0 1 ) ( \(b.x) 1 0 )",
            "( 0 \(a.y) 0 ) ( 0 \(a.y) 1 ) ( 1 \(a.y) 0 )", "( 0 \(b.y) 0 ) ( 1 \(b.y) 0 ) ( 0 \(b.y) 1 )",
            "( 0 0 \(a.z) ) ( 1 0 \(a.z) ) ( 0 1 \(a.z) )", "( 0 0 \(b.z) ) ( 0 1 \(b.z) ) ( 1 0 \(b.z) )",
        ]
        return "{\n" + sides.map { "\($0) \(texture) 0 0 0 1 1 0 0 0\n" }.joined() + "}\n"
    }

    /// A hollow room's six wall brushes, 16 units thick, around the given inside.
    ///
    /// - Parameters:
    ///   - mins: The inside's least corner.
    ///   - maxs: The inside's greatest corner.
    ///   - gap: Whether to leave the +x wall out, so the room leaks.
    /// - Returns: The brushes' text.
    static func room(_ mins: SIMD3<Int>, _ maxs: SIMD3<Int>, gap: Bool = false) -> String {
        let (a, b) = (mins &- 16, maxs &+ 16)
        var walls = [
            box(SIMD3(a.x, a.y, a.z), SIMD3(mins.x, b.y, b.z)),
            box(SIMD3(mins.x, a.y, a.z), SIMD3(maxs.x, mins.y, b.z)),
            box(SIMD3(mins.x, maxs.y, a.z), SIMD3(maxs.x, b.y, b.z)),
            box(SIMD3(mins.x, mins.y, a.z), SIMD3(maxs.x, maxs.y, mins.z)),
            box(SIMD3(mins.x, mins.y, maxs.z), SIMD3(maxs.x, maxs.y, b.z)),
        ]
        if !gap { walls.append(box(SIMD3(maxs.x, a.y, a.z), SIMD3(b.x, b.y, b.z))) }
        return walls.joined()
    }

    /// An entity's text.
    ///
    /// - Parameters:
    ///   - pairs: The key and value pairs, in order.
    ///   - body: The brushes and patches.
    /// - Returns: The entity's text.
    static func entity(_ pairs: [(String, String)], _ body: String = "") -> String {
        "{\n" + pairs.map { "\"\($0.0)\" \"\($0.1)\"\n" }.joined() + body + "}\n"
    }

    /// A 3 by 3 patch bowing up from the floor at the given corner.
    ///
    /// - Parameter origin: The patch's least corner.
    /// - Returns: The patch's text.
    static func patch(at origin: SIMD3<Int>) -> String {
        var rows = ""
        for column in 0..<3 {
            let points = (0..<3).map { row in
                let height = origin.z + (column == 1 && row == 1 ? 32 : 0)
                return "( \(origin.x + column * 64) \(origin.y + row * 64) \(height) \(column) \(row) )"
            }
            rows += "( " + points.joined(separator: " ") + " )\n"
        }
        return "{\npatchDef2\n{\ntest/curve\n( 3 3 0 0 0 )\n(\n" + rows + ")\n}\n}\n"
    }
}
