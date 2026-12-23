// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: AdjustBrushesForOrigin and CreateBrushWindings, id's q3map/map.c and brush.c, and FloodAreas_r,
// id's q3map/portals.c, and SurfaceAsTriFan, id's q3map/surface.c

import RadiantBSP
import RadiantFoundation
import Testing

@testable import RadiantMap
@testable import RadiantTech3Compiler

@Suite("The switch that fixes Ritual's compiler bugs")
struct RitualBugSwitchTests {
    /// Compiles map text with or without the fixes.
    ///
    /// - Parameters:
    ///   - text: The map.
    ///   - fixes: Whether ``GeometryOptions/fixesRitualBugs`` is on.
    /// - Returns: The file.
    /// - Throws: The compiler's error.
    static func compile(_ text: String, fixes: Bool) throws -> BSPFile {
        let script = """
            textures/test/portal
            {
            surfaceparm areaportal
            surfaceparm trans
            surfaceparm structural
            surfaceparm nodraw
            }
            """
        let document = try MapDocument(bytes: Array(text.utf8), file: "test.map")
        var options = GeometryOptions()
        options.fixesRitualBugs = fixes
        let shaders = try GeometryTestData.plainShaders(script: script)
        return try GeometryCompiler(document: document, shaders: shaders, options: options).compile().bsp
    }

    /// A wedge sloping down to +x, whose missing +x and +z sides become bevels, as a func_door's one brush; its
    /// planes leave the +x bevel's winding as a sliver along the bottom edge once the brush is moved.
    static let wedgeDoor = TestMaps.entity(
        [("classname", "func_door")],
        "{\n"
            + [
                "( 100.7 0 0 ) ( 100.7 1 0 ) ( 100.7 0 1 )", "( 0 100 0 ) ( 0 100 1 ) ( 1 100 0 )",
                "( 0 164 0 ) ( 1 164 0 ) ( 0 164 1 )", "( 0 0 0 ) ( 1 0 0 ) ( 0 1 0 )",
                "( 164.7 0 0 ) ( 100.7 0 15.7 ) ( 164.7 1 0 )",
            ].map { "\($0) test/wall 0 0 0 1 1 0 0 0\n" }.joined() + "}\n")

    @Test("A moved brush's bevel makes a surface of no area unless the fix is on")
    func movedBevels() throws {
        let world = TestMaps.entity([("classname", "worldspawn")], GeometryCompilerTests.room)
        let text = world + GeometryCompilerTests.start + Self.wedgeDoor
        let retail = try Self.compile(text, fixes: false)
        let fixed = try Self.compile(text, fixes: true)
        #expect(retail.models.map(\.surfaceCount) == [6, 7])
        #expect(fixed.models.map(\.surfaceCount) == [6, 5])
    }

    /// Two rooms joined by a doorway that an area portal brush fills, with two posts that cut it in three.
    static let portalMap: String = {
        var brushes = TestMaps.room(SIMD3(0, 0, 0), SIMD3(512, 256, 128))
        brushes += TestMaps.box(SIMD3(240, 0, 0), SIMD3(272, 96, 128))
        brushes += TestMaps.box(SIMD3(240, 160, 0), SIMD3(272, 256, 128))
        brushes += TestMaps.box(SIMD3(240, 96, 96), SIMD3(272, 160, 128))
        brushes += TestMaps.box(SIMD3(248, 96, 0), SIMD3(264, 160, 96), texture: "test/portal")
        brushes += TestMaps.box(SIMD3(240, 116, 0), SIMD3(272, 120, 96))
        brushes += TestMaps.box(SIMD3(240, 136, 0), SIMD3(272, 140, 96))
        return TestMaps.entity([("classname", "worldspawn")], brushes) + GeometryCompilerTests.start
    }()

    @Test("An area portal leaf the flood meets late keeps no area unless the fix is on")
    func portalLeafAreas() throws {
        let retail = try Self.compile(Self.portalMap, fixes: false)
        let fixed = try Self.compile(Self.portalMap, fixes: true)
        let arealess = { (bsp: BSPFile) in
            bsp.leafs.indices.filter { bsp.leafs[$0].cluster >= 0 && bsp.leafs[$0].area < 0 }
        }
        #expect(arealess(retail) == [12])
        #expect(arealess(fixed).isEmpty)
        #expect(retail.leafs.count == fixed.leafs.count)
    }

    @Test("A fan writes three times the indexes it uses unless the fix is on")
    func fanIndexes() {
        // A face one unit square: every triangle is a sliver, so no strip works and it becomes a fan.
        let corners: [SIMD3<Float>] = [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(1, 1, 0), SIMD3(0, 1, 0)]
        let square = corners.map { corner in
            var vertex = DrawVertex()
            vertex.xyz = corner
            return vertex
        }
        var retailVerts = square
        var fixedVerts = square
        let retail = GeometryCompile.stripIndexes(&retailVerts, asID: false)
        let fixed = GeometryCompile.stripIndexes(&fixedVerts, asID: true)
        let fan = [4, 0, 1, 4, 1, 2, 4, 2, 3, 4, 3, 0]
        #expect(retail.written.count == 36)
        #expect(Array(retail.written.prefix(12)) == fan)
        #expect(retail.used == 12)
        #expect(fixed.written == fan)
        #expect(fixed.used == 12)
        #expect(retailVerts.count == 5 && fixedVerts.count == 5)
    }
}
