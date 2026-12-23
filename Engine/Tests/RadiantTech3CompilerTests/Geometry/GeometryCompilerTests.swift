// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ProcessWorldModel, ProcessSubModel, FogDrawSurfs and LeakFile, id's q3map/bsp.c, fog.c and leakfile.c

import RadiantBSP
import RadiantFoundation
import Testing

@testable import RadiantMap
@testable import RadiantTech3Compiler

@Suite("The BSP stage on small maps")
struct GeometryCompilerTests {
    /// The text of the room every test starts from, with a player start inside.
    static let room = TestMaps.room(SIMD3(0, 0, 0), SIMD3(256, 256, 128))

    /// Compiles map text.
    ///
    /// - Parameters:
    ///   - text: The map.
    ///   - script: A shader script for the map's textures.
    /// - Returns: The result.
    /// - Throws: The compiler's error.
    static func compile(_ text: String, script: String = "") throws -> GeometryResult {
        let document = try MapDocument(bytes: Array(text.utf8), file: "test.map")
        return try GeometryCompiler(document: document, shaders: try GeometryTestData.plainShaders(script: script))
            .compile()
    }

    /// A start point inside the room.
    static let start = TestMaps.entity([("classname", "info_player_start"), ("origin", "64 64 32")])

    @Test("A sealed box room makes one cluster, inward faces and a portal file")
    func boxRoom() throws {
        let result = try Self.compile(TestMaps.entity([("classname", "worldspawn")], Self.room) + Self.start)
        let bsp = result.bsp
        #expect(result.leak == nil)
        #expect(bsp.models.count == 1)
        #expect(bsp.brushes.count == 6)
        #expect(bsp.surfaces.count == 6)
        #expect(bsp.surfaces.allSatisfy { $0.kind == .planar && $0.vertexCount == 4 && $0.indexCount == 6 })
        #expect(result.portalText.hasPrefix("PRT1\n1\n0\n"))
        let inside = bsp.leafs.dropFirst().filter { $0.cluster >= 0 }
        #expect(inside.count == 1)
        #expect(inside.first?.leafSurfaceCount == 6)
        #expect(bsp.models[0].mins == SIMD3(-16, -16, -16))
        #expect(bsp.models[0].maxs == SIMD3(272, 272, 144))
        #expect(bsp.lightDefs.count == bsp.surfaces.count)
        #expect(bsp.surfaces.allSatisfy { $0.lightmap == 0 })
    }

    @Test("A func_door becomes an inline model centred on an origin at the middle of its brush")
    func door() throws {
        let door = TestMaps.entity([("classname", "func_door")], TestMaps.box(SIMD3(100, 100, 0), SIMD3(116, 164, 96)))
        let result = try Self.compile(TestMaps.entity([("classname", "worldspawn")], Self.room) + Self.start + door)
        let bsp = result.bsp
        #expect(bsp.models.count == 2)
        #expect(bsp.models[1].brushCount == 1)
        #expect(bsp.models[1].surfaceCount == 6)
        #expect(bsp.models[1].mins == SIMD3(-8, -32, -48))
        #expect(bsp.models[1].maxs == SIMD3(8, 32, 48))
        #expect(bsp.entities.contains("\"model\" \"*1\""))
        #expect(bsp.entities.contains("\"origin\" \"108 132 48\""))
        #expect(bsp.brushes.count == 7)
    }

    @Test("A patch is written with its control points and grid size")
    func patch() throws {
        let world = TestMaps.entity([("classname", "worldspawn")], Self.room + TestMaps.patch(at: SIMD3(32, 32, 0)))
        let bsp = try Self.compile(world + Self.start).bsp
        let patches = bsp.surfaces.filter { $0.kind == .patch }
        #expect(patches.count == 1)
        #expect(patches.first?.patchWidth == 3)
        #expect(patches.first?.vertexCount == 9)
        #expect(patches.first?.indexCount == 0)
        #expect((patches.first?.lightmap ?? -1) >= 0)
    }

    @Test("A fog volume makes a fog record and fogs the faces inside it")
    func fog() throws {
        let script = "textures/test/fog\n{\n surfaceparm fog\n surfaceparm nolightmap\n surfaceparm trans\n}\n"
        let fogBrush = TestMaps.box(SIMD3(0, 0, 0), SIMD3(256, 256, 48), texture: "test/fog")
        let world = TestMaps.entity([("classname", "worldspawn")], Self.room + fogBrush)
        let bsp = try Self.compile(world + Self.start, script: script).bsp
        #expect(bsp.fogs.count == 1)
        #expect(bsp.fogs.first?.shader == "textures/test/fog")
        #expect(bsp.surfaces.contains { $0.fog == 0 })
        #expect(bsp.surfaces.contains { $0.fog == -1 })
    }

    @Test("A room with a hole leaks, with a trail from outside to the start")
    func leak() throws {
        let leaky = TestMaps.room(SIMD3(0, 0, 0), SIMD3(256, 256, 128), gap: true)
        let result = try Self.compile(TestMaps.entity([("classname", "worldspawn")], leaky) + Self.start)
        let trail = try #require(result.leak)
        #expect(trail.count >= 2)
        #expect(trail.last == SIMD3(64, 64, 32), "\(trail)")
        #expect(result.portalText.isEmpty)
    }

    @Test("Compiling twice gives byte-identical output")
    func determinism() throws {
        let world = TestMaps.entity([("classname", "worldspawn")], Self.room + TestMaps.patch(at: SIMD3(32, 32, 0)))
        let first = try Self.compile(world + Self.start)
        let second = try Self.compile(world + Self.start)
        #expect(first.bsp.bytes() == second.bsp.bytes())
        #expect(first.portalText == second.portalText)
    }
}
