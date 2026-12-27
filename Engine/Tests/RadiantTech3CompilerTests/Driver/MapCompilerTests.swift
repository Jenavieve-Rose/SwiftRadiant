// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: main, id's q3map/bsp.c (the stages run one after another)

import Foundation
import RadiantBSP
import RadiantFoundation
import Testing

@testable import RadiantMap
@testable import RadiantTech3Compiler

@Suite("The map compiler on small maps")
struct MapCompilerTests {
    /// A sealed room with a start and a light.
    static let sealed =
        TestMaps.entity([("classname", "worldspawn")], TestMaps.room(SIMD3(0, 0, 0), SIMD3(256, 256, 128)))
        + TestMaps.entity([("classname", "info_player_start"), ("origin", "64 64 32")])
        + TestMaps.entity([("classname", "light"), ("origin", "128 128 96"), ("light", "400")])

    /// A room with a hole in the +x wall.
    static let leaky =
        TestMaps.entity(
            [("classname", "worldspawn")], TestMaps.room(SIMD3(0, 0, 0), SIMD3(256, 256, 128), gap: true))
        + TestMaps.entity([("classname", "info_player_start"), ("origin", "64 64 32")])

    /// Compiles map text.
    ///
    /// - Parameters:
    ///   - text: The map.
    ///   - options: The switches.
    /// - Returns: The result.
    /// - Throws: The compiler's error.
    static func compile(_ text: String, options: MapCompileOptions = MapCompileOptions()) async throws
        -> MapCompileResult
    {
        let document = try MapSource(bytes: Array(text.utf8), file: "test.map")
        return try await MapCompiler.compile(
            document: document, shaders: try GeometryTestData.plainShaders(), options: options, file: "test.map")
    }

    @Test("A sealed room compiles to a BSP the loader reads, with visibility and light")
    func endToEnd() async throws {
        let result = try await Self.compile(Self.sealed)
        let map = try BSPMap(bytes: result.bsp.bytes(), name: "test")
        #expect(map.surfaces.count == 6)
        #expect(map.visibility.clusterCount == 1)
        #expect(result.clusterCount == 1)
        #expect(result.timings.map(\.stage) == ["geometry", "vis", "light"])
        #expect(!map.lightGrid.isEmpty)
        #expect(map.lightmaps.contains { $0 != 0 })
        #expect(map.entLights.count == 1)
    }

    @Test("With vis off every cluster sees every cluster, in q3map's row layout")
    func noVis() async throws {
        // A second sealed room makes a second cluster.
        let other = TestMaps.room(SIMD3(512, 0, 0), SIMD3(768, 256, 128))
        let text =
            TestMaps.entity(
                [("classname", "worldspawn")], TestMaps.room(SIMD3(0, 0, 0), SIMD3(256, 256, 128)) + other)
            + TestMaps.entity([("classname", "info_player_start"), ("origin", "64 64 32")])
            + TestMaps.entity([("classname", "info_player_deathmatch"), ("origin", "600 64 32")])
        var options = MapCompileOptions()
        options.vis = .none
        let result = try await Self.compile(text, options: options)
        #expect(result.timings.map(\.stage) == ["geometry", "vis", "light"])
        let map = try BSPMap(bytes: result.bsp.bytes(), name: "test")
        let clusters = map.visibility.clusterCount
        #expect(clusters == 2)
        #expect(map.visibility.clusterBytes == 8)
        #expect(map.visibility.bits.count == clusters * 8)
        #expect(map.visibility.bits[0] == 0b11 && map.visibility.bits[8] == 0b11)
        #expect(map.visibility.bits.dropFirst().prefix(7).allSatisfy { $0 == 0 })
    }

    @Test("Fast vis and no light give a loadable map without light")
    func fastNoLight() async throws {
        var options = MapCompileOptions()
        options.vis = .fast
        options.lights = false
        let result = try await Self.compile(Self.sealed, options: options)
        #expect(result.timings.map(\.stage) == ["geometry", "vis"])
        let map = try BSPMap(bytes: result.bsp.bytes(), name: "test")
        #expect(map.lightGrid.isEmpty)
        #expect(map.lightmaps.allSatisfy { $0 == 0 })
    }

    @Test("A leak stops the compile before vis, naming the trail")
    func leak() async throws {
        let error = await #expect(throws: MapCompileError.self) { try await Self.compile(Self.leaky) }
        #expect(error?.description.contains("map leaks") == true)
        #expect(error?.description.contains("trail") == true)
    }

    @Test("The same bytes come from compiling twice and from one core and all")
    func deterministic() async throws {
        let first = try await Self.compile(Self.sealed).bsp.bytes()
        let second = try await Self.compile(Self.sealed).bsp.bytes()
        var serial = MapCompileOptions()
        serial.concurrency = 1
        let one = try await Self.compile(Self.sealed, options: serial).bsp.bytes()
        #expect(first == second)
        #expect(first == one)
    }

    @Test("One switch turns on the known-bug fixes of the BSP and light stages")
    func fixesKnownBugs() async throws {
        let world = TestMaps.entity([("classname", "worldspawn")], GeometryCompilerTests.room)
        let light = TestMaps.entity([("classname", "light"), ("origin", "128 128 96"), ("light", "300")], "")
        let text = world + GeometryCompilerTests.start + light + RitualBugSwitchTests.wedgeDoor
        var options = MapCompileOptions()
        let retail = try await Self.compile(text, options: options).bsp
        options.fixesKnownBugs = true
        let fixed = try await Self.compile(text, options: options).bsp
        #expect(retail.models.map(\.surfaceCount) == [6, 7])
        #expect(fixed.models.map(\.surfaceCount) == [6, 5])
        let plain = MapCompiler.lightOptions(MapCompileOptions())
        #expect(!plain.fixAlphaShadowWithoutImage && !plain.exactFormFactorPi && !plain.keepSolidHitPoint)
        let lights = MapCompiler.lightOptions(options)
        #expect(lights.fixAlphaShadowWithoutImage && lights.exactFormFactorPi && lights.keepSolidHitPoint)
    }

    @Test("Shaders load from a loose folder")
    func looseShaders() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "gameshaders-\(UUID().uuidString)")
        let scripts = folder.appending(path: "scripts")
        try FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try "textures/test/glass\n{\n surfaceparm trans\n}\n".write(
            to: scripts.appending(path: "a.shader"), atomically: true, encoding: .utf8)
        let game = try GameShaders(folder: folder)
        #expect(game.scriptCount == 1)
        #expect(game.shaderCount == 1)
        #expect(throws: MalformedDataError.self) {
            try GameShaders(folder: folder.appending(path: "missing"))
        }
    }
}
