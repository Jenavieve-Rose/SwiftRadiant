// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import RadiantFoundation
import Testing

@testable import RadiantMap
@testable import RadiantTech3Compiler

/// The light stage's rounding and Ritual's changes to it, each pinned where another choice gives other bytes.
@Suite("Light stage rounding")
struct LightRoundingTests {
    /// Returns a world of one open leaf with one light and no surfaces.
    ///
    /// - Parameter light: The light.
    /// - Returns: The world.
    static func world(_ light: LightSource) -> LightWorld {
        let tracer = LightTracer(
            tree: LightTraceTree(nodes: [], solidLeaves: [false]), surfaceTests: [], leafRanges: [0..<0],
            leafSurfaces: [], patchShadows: false)
        return LightWorld(
            tracer: tracer, lights: [light], ambient: .zero,
            sun: LightSun(world: MapEntity(pairs: []), skyBounds: []))
    }

    @Test("Sphere light numbers go through six-decimal text")
    func printed() {
        #expect(LightStage.printed(0.123_456_7) == 0.123457)
        #expect(LightStage.printed(1) == 1)
        #expect(LightStage.printed(-4.371_139e-8) == 0)
        #expect(LightStage.printed(-0.0).sign == .plus)
    }

    @Test("A height a little over 1 encodes as 0 instead of trapping")
    func latLongOverOne() {
        let over = Vector3(1e-4, 0, Float(1).nextUp)
        #expect(LightMath.latLong(over).0 == 0)
    }

    @Test("Only the red channel of a lightmap colour is truncated before it is narrowed")
    func wideRed() throws {
        // A maximum m for which (255 / m) * m falls just short of 255 in double but is 255 as a float.
        let maximum = try #require(
            (256..<4096).lazy.map(Float.init).first { 255 / Double($0) * Double($0) < 255 })
        let grey = Vector3(repeating: maximum)
        #expect(LightStage.colorBytes(grey) == SIMD3(255, 255, 255))
        #expect(LightStage.colorBytes(grey, wideRed: true) == SIMD3(254, 255, 255))
    }

    @Test("A control point goes on the curve with one rounding")
    func onCurve() {
        // Rounding each sum to float on the way gives 8388609.
        let points = [Float(1), 16_777_216, 5].map {
            LightMeshVertex(position: Vector3($0, 0, 0), textureCoordinates: .zero, normal: .zero)
        }
        var mesh = LightMesh(width: 3, height: 1, vertices: points)
        mesh.putOnCurve()
        #expect(mesh.vertices[1].position.x == 8_388_610)
    }

    @Test("Spotlights are no brighter within 16 units; point lights are")
    func nearLights() {
        func red(_ kind: LightSource.Kind, height: Float, limited: Bool = false) -> Float {
            var light = LightSource(
                kind: kind, origin: Vector3(0, 0, height), photons: 1000, color: Vector3(1, 1, 1))
            light.normal = Vector3(0, 0, -1)
            light.radiusByDistance = 100
            var scratch = LightTraceScratch(surfaceCount: 0)
            var world = Self.world(light)
            world.limitsNearLights = limited
            return world.lighting(
                at: .zero, normal: Vector3(0, 0, 1), testOcclusion: false, forceSunLight: false, scratch: &scratch
            ).x
        }
        #expect(red(.point, height: 8) == Float(15.625))
        #expect(red(.spotlight, height: 8) == Float(3.90625))
        #expect(red(.point, height: 8, limited: true) == Float(3.90625))
        #expect(red(.point, height: 20) == red(.spotlight, height: 20))
    }
}
