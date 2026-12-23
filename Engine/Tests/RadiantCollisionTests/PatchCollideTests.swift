// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantCollision

/// Checks patch collision generation on small made-up patches (`cm_patch.c`, `cm_polylib.c`).
@Suite("Patch collide generation")
struct PatchCollideTests {
    /// Returns a 3 by 3 patch's control points, row after row, 32 units apart, with heights by column.
    static func patch(heights: [Float]) -> [Vector3] {
        (0..<3).flatMap { row in (0..<3).map { column in Vector3(Float(column) * 32, Float(row) * 32, heights[column]) }
        }
    }

    @Test("A flat 3x3 patch becomes one quad facet with four edges and its back")
    func flatPatch() throws {
        let collide = try PatchCollide(width: 3, height: 3, points: Self.patch(heights: [0, 0, 0]), subdivisions: 16)
        #expect(collide.bounds == Bounds(minimum: Vector3(-1, -1, -1), maximum: Vector3(65, 65, 1)))
        #expect(collide.facets.count == 1)
        let facet = try #require(collide.facets.first)
        #expect(collide.planes[facet.surfacePlane].normal == Vector3(0, 0, 1))
        #expect(collide.planes[facet.surfacePlane].signBits == 0)
        let borders = collide.borders[facet.borders]
        #expect(borders.count == 5)
        #expect(borders.last == PatchBorder(plane: facet.surfacePlane, isInward: true, noAdjust: false))
        // the four edges stand upright on the quad's sides
        let edges = borders.dropLast().map { collide.planes[$0.plane] }
        #expect(edges.allSatisfy { $0.normal.z == 0 && abs($0.normal.x) + abs($0.normal.y) == 1 })
    }

    @Test("A curved 3x3 patch is subdivided into slanted facets, each closed by its own plane turned round")
    func curvedPatch() throws {
        let collide = try PatchCollide(
            width: 3, height: 3, points: Self.patch(heights: [0, 128, 0]), subdivisions: 16)
        #expect(collide.facets.count > 2)
        for facet in collide.facets {
            let borders = collide.borders[facet.borders]
            #expect(borders.last == PatchBorder(plane: facet.surfacePlane, isInward: true, noAdjust: false))
            #expect(borders.allSatisfy { collide.planes.indices.contains($0.plane) })
            #expect(borders.count <= PatchCollide.maximumBorderCount)
        }
        for plane in collide.planes {
            #expect(abs(plane.normal.dot(plane.normal) - 1) < 1e-5)
        }
        #expect(collide.bounds.minimum.z == -1 && collide.bounds.maximum.z == 65)
    }

    @Test("Generation is deterministic: the same patch gives the same collide")
    func deterministic() throws {
        let points = Self.patch(heights: [0, 96, 16])
        let first = try PatchCollide(width: 3, height: 3, points: points, subdivisions: 8)
        let second = try PatchCollide(width: 3, height: 3, points: points, subdivisions: 8)
        #expect(first == second)
    }

    @Test("Sizes that aren't a quadratic patch's are refused with the reference's messages")
    func badSizes() {
        let points = [Vector3](repeating: .zero, count: 25)
        #expect(throws: EngineError.drop("CM_GeneratePatchFacets: even sizes are invalid for quadratic meshes")) {
            try PatchCollide(width: 4, height: 3, points: points, subdivisions: 16)
        }
        #expect(throws: EngineError.self) { try PatchCollide(width: 2, height: 3, points: points, subdivisions: 16) }
        #expect(throws: EngineError.drop("CM_GeneratePatchFacets: source is > MAX_GRID_SIZE")) {
            try PatchCollide(width: 131, height: 3, points: [Vector3](repeating: .zero, count: 393), subdivisions: 16)
        }
    }

    @Test("A curve that needs more than 129 columns stops there, and the rest of it stays as it is")
    func fullGrid() throws {
        let points = (0..<3).flatMap { row in
            (0..<129).map { Vector3(Float($0) * 32, Float(row) * 32, $0.isMultiple(of: 2) ? 0 : 512) }
        }
        var grid = try CollisionGrid(width: 129, height: 3, points: points)
        grid.subdivideColumns(subdivisions: 1)
        #expect(grid.width == CollisionGrid.maximumSize)
        #expect((0..<129).allSatisfy { grid[$0, 1] == points[129 + $0] })
    }

    @Test("A quadratic curve splits at its middle into two halves")
    func subdivideCurve() {
        let (first, middle, last) = CollisionGrid.subdivide(Vector3(0, 0, 0), Vector3(1, 2, 3), Vector3(2, 0, 0))
        #expect(first == Vector3(0.5, 1, 1.5))
        #expect(middle == Vector3(1, 1, 1.5))
        #expect(last == Vector3(1.5, 1, 1.5))
        #expect(CollisionGrid.needsSubdivision(.zero, Vector3(0, 0, 64), Vector3(64, 0, 0), subdivisions: 16))
        #expect(!CollisionGrid.needsSubdivision(.zero, Vector3(32, 0, 1), Vector3(64, 0, 0), subdivisions: 16))
    }

    @Test("A winding chopped by a plane through its middle keeps the front half")
    func chopWinding() throws {
        var winding = try PatchWinding(plane: Vector3(0, 0, 1), distance: 0)
        #expect(winding.points.count == 4)
        #expect(try winding.chop(normal: Vector3(1, 0, 0), distance: 0, epsilon: 0.1))
        #expect(winding.points.count == 4)
        #expect(winding.bounds.minimum.x == 0 && winding.bounds.maximum.x == PatchMath.mapSize)
        #expect(try !winding.chop(normal: Vector3(-1, 0, 0), distance: 1, epsilon: 0.1))
    }

    @Test("Normalising follows q_math.c: tiny vectors are left as they are and return their squared length")
    func normalize() {
        let small: Float = 1e-4
        var tiny = Vector3(small, 0, 0)
        #expect(PatchMath.normalize(&tiny) == small * small)
        #expect(tiny == Vector3(small, 0, 0))
        var long = Vector3(3, 4, 0)
        #expect(PatchMath.normalize(&long) == 5)
        #expect(long == Vector3(Float(3) * (1 / Float(5)), Float(4) * (1 / Float(5)), 0))
    }
}
