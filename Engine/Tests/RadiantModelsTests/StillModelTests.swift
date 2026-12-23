// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import RadiantTestSupport
import Testing

@testable import RadiantModels

/// Each model format decodes to one still shape: counter-clockwise triangles, unit normals and its skin.
@Suite("Still models")
struct StillModelTests {
    /// The z of the cross product of each triangle's sides: positive when wound counter-clockwise seen from +z.
    private static func turns(_ surface: StillModel.Surface) -> [Float] {
        stride(from: 0, to: surface.indices.count, by: 3).map { start in
            let points = (0..<3).map { surface.vertices[Int(surface.indices[start + $0])].position }
            let (a, b) = (points[1] - points[0], points[2] - points[0])
            return a.x * b.y - a.y * b.x
        }
    }

    @Test("MDL: first skin and frame, seam corners split, winding reversed", arguments: [false, true])
    func mdl(isGrouped: Bool) throws {
        let model = try StillModel(mdl: StillSampleFiles.mdl(isGrouped: isGrouped), file: "progs/x.mdl")
        let surface = try #require(model.surfaces.first)
        #expect(model.surfaces.count == 1)
        #expect(surface.skin == .indexed(width: 8, height: 4, pixels: (0..<32).map { UInt8($0) }))
        #expect(surface.vertices.count == 4)
        #expect(Self.turns(surface) == [64, 64])
        #expect(surface.vertices.allSatisfy { $0.normal == SIMD3(0, 0, 1) })
        #expect(model.bounds == Bounds(minimum: Vector3(10, 20, 30), maximum: Vector3(18, 28, 30)))
        let coordinates = surface.indices.map { surface.vertices[Int($0)].textureCoordinate }
        #expect(coordinates[0] == SIMD2(0.5 / 8, 0.5 / 4))
        #expect(coordinates[3] == SIMD2(4.5 / 8, 0.5 / 4))
    }

    @Test("MD2: skin path, first frame, winding reversed")
    func md2() throws {
        let model = try StillModel(md2: StillSampleFiles.md2(), file: "models/x/tris.md2")
        let surface = try #require(model.surfaces.first)
        #expect(surface.skin == .file("models/x/skin.pcx"))
        #expect(surface.vertices.count == 3)
        #expect(Self.turns(surface) == [64])
        #expect(surface.vertices[0].position == SIMD3(10, 20, 30))
        #expect(surface.vertices[0].normal == SIMD3(0, 0, 1))
        #expect(surface.vertices.map(\.textureCoordinate).contains(SIMD2(4.5 / 8, 0.5 / 4)))
    }

    @Test("MD3: each surface's first shader, winding reversed")
    func md3() throws {
        let model = try StillModel(md3: StillSampleFiles.md3(), file: "models/x/x.md3")
        let surface = try #require(model.surfaces.first)
        #expect(surface.name == "body")
        #expect(surface.skin == .file("models/x/skin"))
        #expect(Self.turns(surface) == [16])
        #expect(surface.vertices.allSatisfy { $0.normal == SIMD3(0, 0, 1) })
        #expect(surface.vertices.map(\.textureCoordinate).contains(SIMD2(0, 0.5)))
        #expect(model.bounds == Bounds(minimum: Vector3(0, 0, 0), maximum: Vector3(4, 4, 0)))
    }

    @Test("BSP: only model 0's faces, with their pictures")
    func bsp() throws {
        let model = try StillModel(brushModel: StillSampleFiles.bsp(), file: "maps/b_x.bsp")
        let surface = try #require(model.surfaces.first)
        #expect(model.surfaces.count == 1)
        #expect(surface.name == "med100")
        #expect(surface.skin == .indexed(width: 16, height: 16, pixels: [UInt8](repeating: 7, count: 256)))
        #expect(surface.vertices.count == 4)
        #expect(Self.turns(surface) == [256, 256])
        #expect(surface.vertices.allSatisfy { $0.normal == SIMD3(0, 0, 1) })
        #expect(surface.vertices.map(\.textureCoordinate).contains(SIMD2(1, 0)))
    }

    @Test("BSP: a missing picture gives no skin, and another version is refused")
    func bspFailures() throws {
        let model = try StillModel(brushModel: StillSampleFiles.bsp(hasPicture: false), file: "maps/b_x.bsp")
        #expect(model.surfaces.map(\.skin) == [.none])
        var bytes = StillSampleFiles.bsp()
        bytes[0] = 30
        #expect(throws: MalformedDataError.self) { try StillModel(brushModel: bytes, file: "maps/b_x.bsp") }
    }
}
