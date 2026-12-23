// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantBSP
import RadiantFoundation
import Testing

@testable import RadiantMap
@testable import RadiantTech3Compiler

/// The light stage's geometry, colour and key helpers, on small hand-made inputs.
@Suite("Light stage pieces")
struct LightPieceTests {
    /// A 64-unit square in the z = 0 plane, counter-clockwise seen from above.
    static let square: [Vector3] = [
        Vector3(0, 0, 0), Vector3(64, 0, 0), Vector3(64, 64, 0), Vector3(0, 64, 0),
    ]

    @Test("A polygon's area, centre and bounds follow id's polylib")
    func windingMeasures() {
        #expect(LightWinding.area(Self.square) == 4096)
        #expect(LightWinding.center(Self.square) == Vector3(32, 32, 0))
        let bounds = LightWinding.bounds(Self.square)
        #expect(bounds.mins == .zero && bounds.maxs == Vector3(64, 64, 0))
        #expect(LightWinding.reversed(Self.square).first == Vector3(0, 64, 0))
    }

    @Test("Clipping a square through its middle gives two halves sharing the cut")
    func windingClip() throws {
        let (front, back) = LightWinding.clip(Self.square, normal: Vector3(1, 0, 0), distance: 32, epsilon: 0.1)
        let frontPoints = try #require(front)
        let backPoints = try #require(back)
        #expect(LightWinding.area(frontPoints) == 2048)
        #expect(LightWinding.area(backPoints) == 2048)
        #expect(frontPoints.allSatisfy { $0.x >= 32 })
        let (whole, none) = LightWinding.clip(Self.square, normal: Vector3(1, 0, 0), distance: -8, epsilon: 0.1)
        #expect(whole == Self.square && none == nil)
    }

    @Test("Bright colours scale down to keep their hue, then truncate to bytes")
    func colorBytes() {
        #expect(LightStage.colorBytes(Vector3(10.9, 0.5, 255)) == SIMD3(10, 0, 255))
        #expect(LightStage.colorBytes(Vector3(510, 255, 0)) == SIMD3(255, 127, 0))
        #expect(LightStage.colorBytes(Vector3(-3, 0, 1)) == SIMD3(0, 0, 1))
    }

    @Test("Normals encode as id's two-byte latitude and longitude")
    func latLong() {
        #expect(LightMath.latLong(Vector3(0, 0, 1)) == (0, 0))
        #expect(LightMath.latLong(Vector3(0, 0, -1)) == (128, 0))
        #expect(LightMath.latLong(Vector3(1, 0, 0)) == (63, 0))
        #expect(LightMath.latLong(Vector3(0, 1, 0)) == (63, 63))
    }

    @Test("A small square right above a point covers the solid angle the form factor predicts")
    func formFactor() {
        let far = Self.square.map { $0 - Vector3(32, 32, -1000) }
        let factor = LightWorld.formFactor(.zero, Vector3(0, 0, 1), far)
        let reversed = LightWorld.formFactor(.zero, Vector3(0, 0, 1), far.reversed())
        // A small source straight overhead: area / (π d²); the winding gives the sign.
        let expected = 4096 / (Float.pi * 1000 * 1000)
        #expect(abs(abs(factor) - expected) < expected * 0.02)
        #expect(factor == -reversed)
    }

    @Test("Entity keys read numbers the way atof and sscanf do")
    func entityKeys() {
        let entity = MapEntity(pairs: [
            MapKeyValue(key: "light", value: " 250x"), MapKeyValue(key: "_color", value: "1 .5"),
            MapKeyValue(key: "angles", value: "-90 0 0"), MapKeyValue(key: "bad", value: "abc"),
        ])
        #expect(entity.lightFloat("light") == 250)
        #expect(entity.lightVector("_color") == Vector3(1, 0.5, 0))
        #expect(entity.lightFloat("bad") == 0 && entity.lightFloat("missing") == 0)
        #expect(abs(LightMath.forward(entity.lightVector("angles")).z - 1) < 1e-6)
    }

    @Test("Ritual's light keys: angles and spot_angle make a spotlight, spawn flags 2 and 4 mark sphere lights")
    func entityLights() {
        let lights = LightSource.entityLights([
            MapEntity(pairs: [MapKeyValue(key: "classname", value: "worldspawn")]),
            MapEntity(pairs: [
                MapKeyValue(key: "classname", value: "light"), MapKeyValue(key: "origin", value: "8 16 32"),
                MapKeyValue(key: "angles", value: "90 0 0"), MapKeyValue(key: "spot_angle", value: "30"),
                MapKeyValue(key: "spawnflags", value: "6"), MapKeyValue(key: "_color", value: "2 1 0"),
            ]),
            MapEntity(pairs: [MapKeyValue(key: "classname", value: "light")]),
        ])
        #expect(lights.count == 2)
        let spot = lights[0]
        #expect(spot.kind == .spotlight && spot.entity == 1)
        #expect(abs(spot.normal.z + 1) < 1e-6)
        #expect(abs(spot.radiusByDistance - 0.57735) < 1e-5)
        #expect(!spot.lightsEntities && spot.entityTrace)
        #expect(spot.color == Vector3(1, 0.5, 0) && spot.photons == 300 * 7500)
        #expect(lights[1].kind == .point && lights[1].color == Vector3(1, 1, 1))
    }

    @Test("A flat 3 × 3 patch loses its straight middle rows and columns")
    func flatPatch() {
        let points = (0..<9).map { index in
            LightMeshVertex(
                position: Vector3(Float(index % 3) * 32, Float(index / 3) * 32, 0), textureCoordinates: .zero,
                normal: .zero)
        }
        var mesh = LightMesh(width: 3, height: 3, vertices: points).subdivided(maximumError: 8, minimumLength: 999)
        mesh.putOnCurve()
        mesh.makeNormals()
        #expect(mesh.vertices.allSatisfy { $0.normal == Vector3(0, 0, 1) || $0.normal == Vector3(0, 0, -1) })
        let reduced = mesh.removingLinearColumnsAndRows()
        #expect(reduced.width == 2 && reduced.height == 2)
        let quads = reduced.subdividedQuads(minimumLength: 16, maximumSize: 128)
        // 64 / 16 = 4 points inserted in each span.
        #expect(quads.width == 6 && quads.height == 6)
    }

    @Test("A segment through a quad facet hits it just short of the plane; one beside it doesn't")
    func facetTrace() throws {
        let corners = Self.square.map { LightMeshVertex(position: $0, textureCoordinates: .zero, normal: .zero) }
        let facet = try #require(LightFacet(corners[0], corners[1], corners[2], corners[3]))
        let test = LightSurfaceTest(
            origin: Vector3(32, 32, 0), radius: 46, isPatch: false, facets: [facet], alphaShadow: false, image: nil)
        let tracer = LightTracer(
            tree: LightTraceTree(nodes: [], solidLeaves: [false]), surfaceTests: [test], leafRanges: [0..<1],
            leafSurfaces: [0], patchShadows: false)
        var scratch = LightTraceScratch(surfaceCount: 1)
        let hit = tracer.trace(Vector3(32, 32, 50), Vector3(32, 32, -50), testAll: false, scratch: &scratch)
        // The facet faces down (id's PlaneFromPoints winding), so the hit is 0.1 past the middle.
        #expect(hit.passSolid && abs(hit.hitFraction - 0.501) < 1e-4)
        let miss = tracer.trace(Vector3(100, 32, 50), Vector3(100, 32, -50), testAll: false, scratch: &scratch)
        #expect(!miss.passSolid && miss.hitFraction == 1)
    }

    @Test("A facet's texture matrix gives back its corners' texture coordinates")
    func facetTextureMatrix() throws {
        let points = [Vector3(0, 0, 1), Vector3(64, 0, 3), Vector3(0, 64, 7)]
        let corners = points.map {
            LightMeshVertex(position: $0, textureCoordinates: SIMD2($0.x / 64, $0.y / 32), normal: .zero)
        }
        let facet = try #require(LightFacet(corners[0], corners[1], corners[2]))
        let (s, t) = facet.textureMatrix
        for corner in corners {
            let p = corner.position
            #expect(abs(p.dot(Vector3(s.x, s.y, s.z)) + s.w - corner.textureCoordinates.x) < 1e-4)
            #expect(abs(p.dot(Vector3(t.x, t.y, t.z)) + t.w - corner.textureCoordinates.y) < 1e-4)
        }
    }

    @Test("The exact-π switch scales form factors by id's constant over π")
    func formFactorPi() {
        let far = Self.square.map { $0 - Vector3(32, 32, -1000) }
        let id = LightWorld.formFactor(.zero, Vector3(0, 0, 1), far)
        let exact = LightWorld.formFactor(.zero, Vector3(0, 0, 1), far, exactPi: true)
        #expect(Double(exact / id) == Double(Float(3.141592657 / Double.pi)))
    }

    @Test("A translucent-shadow surface without an image passes light unless the fix is on")
    func alphaShadowWithoutImage() throws {
        let corners = Self.square.map { LightMeshVertex(position: $0, textureCoordinates: .zero, normal: .zero) }
        let facet = try #require(LightFacet(corners[0], corners[1], corners[2], corners[3]))
        let test = LightSurfaceTest(
            origin: Vector3(32, 32, 0), radius: 46, isPatch: false, facets: [facet], alphaShadow: true, image: nil)
        var tracer = LightTracer(
            tree: LightTraceTree(nodes: [], solidLeaves: [false]), surfaceTests: [test], leafRanges: [0..<1],
            leafSurfaces: [0], patchShadows: false)
        var scratch = LightTraceScratch(surfaceCount: 1)
        let passed = tracer.trace(Vector3(32, 32, 50), Vector3(32, 32, -50), testAll: false, scratch: &scratch)
        #expect(passed.filter == Vector3(1, 1, 1))
        tracer.fixAlphaShadowWithoutImage = true
        let blocked = tracer.trace(Vector3(32, 32, 50), Vector3(32, 32, -50), testAll: false, scratch: &scratch)
        #expect(blocked.filter == .zero)
    }

    @Test("A full trace that starts in solid reports the far end unless the solid hit is kept")
    func solidHitPoint() {
        var tracer = LightTracer(
            tree: LightTraceTree(nodes: [], solidLeaves: [true]), surfaceTests: [], leafRanges: [0..<0],
            leafSurfaces: [], patchShadows: false)
        var scratch = LightTraceScratch(surfaceCount: 0)
        let start = Vector3(0, 0, 0)
        let stop = Vector3(0, 0, 100)
        let id = tracer.trace(start, stop, testAll: true, scratch: &scratch)
        #expect(id.passSolid && id.hit == stop && id.hitFraction == 1)
        tracer.keepSolidHitPoint = true
        let kept = tracer.trace(start, stop, testAll: true, scratch: &scratch)
        #expect(kept.passSolid && kept.hit == start && kept.hitFraction == 0)
    }

    @Test(
        "The light grid's spacing is the world's gridsize key, else 192 × 192 × 320",
        arguments: [(nil, Vector3(192, 192, 320), 4), ("64 64 32", Vector3(64, 64, 32), 125)])
    func gridSizeKey(value: String?, size: Vector3, points: Int) async throws {
        let room = TestMaps.room(SIMD3(0, 0, 0), SIMD3(256, 256, 128))
        let keys = [("classname", "worldspawn")] + (value.map { [("gridsize", $0)] } ?? [])
        let text =
            TestMaps.entity(keys, room)
            + TestMaps.entity([("classname", "info_player_start"), ("origin", "64 64 32")])
        let map = try BSPMap(bytes: try await MapCompilerTests.compile(text).bsp.bytes(), name: "test")
        let stage = LightStage(input: try LightInput(map: map), options: LightOptions())
        #expect(stage.grid.size == size)
        #expect(stage.grid.pointCount == points)
        #expect(map.lightGrid.count == points * 8)
    }

    @Test("Visibility lists sort nearest first and keep every light")
    func sphereLightOrder() {
        let distances: [Float] = [5, 1, 3, 3, 9, 0, 7, 3, 2, 8, 1, 6, 4, 3, 5]
        var entries = distances.enumerated().map { (distance: $0.element, light: $0.offset) }
        LightStage.sortByDistance(&entries)
        #expect(entries.map(\.distance) == distances.sorted())
        #expect(Set(entries.map(\.light)) == Set(distances.indices))
    }
}
