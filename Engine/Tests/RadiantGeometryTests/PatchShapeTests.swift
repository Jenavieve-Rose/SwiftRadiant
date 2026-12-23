// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// The triangles of patches (T3.4).
@Suite("Patch shapes")
struct PatchShapeTests {
    @Test("A flat patch is two triangles")
    func flat() {
        let rows = (0..<5).map { row in (0..<3).map { MapPoint(Double($0) * 32, Double(row) * 16, 0) } }
        let shape = PatchShape(ShapeSamples.patch(rows: rows))
        #expect(shape.width == 2 && shape.height == 2)
        #expect(shape.triangles.count == 6)
        #expect(shape.box == MapBox(minimum: [0, 0, 0], maximum: [64, 64, 0]))
        #expect(shape.vertices.map(\.textureCoordinate) == [[0, 0], [1, 0], [0, 1], [1, 1]])
    }

    @Test("A flat patch whose texture is stretched keeps the points that stretch it")
    func stretched() {
        var patch = ShapeSamples.patch(
            rows: (0..<3).map { row in (0..<3).map { MapPoint(Double($0) * 32, Double(row) * 32, 0) } })
        for row in 0..<3 { patch.columns[1][row].textureCoordinate.x = 0.9 }
        #expect(PatchShape(patch).width == 3)
    }

    @Test("A quarter of a pipe keeps within the tolerance of its curve and looks inward or outward all over")
    func pipe() {
        let rows = [0.0, 32, 64].map { z in [MapPoint(64, 0, z), MapPoint(64, 64, z), MapPoint(0, 64, z)] }
        let shape = PatchShape(ShapeSamples.patch(rows: rows), tolerance: 1)
        #expect(shape.width > 4 && shape.height == 2)
        for column in 1..<shape.width {
            let (first, second) = (shape.vertices[column - 1].position, shape.vertices[column].position)
            // The curve x = 64(1 − t²), y = 64(1 − (1 − t)²) at the t of the chord's middle.
            let middle = (first + second) / 2
            let nearest = (0...1000).map { step -> Double in
                let t = Double(step) / 1000
                return (MapPoint(64 * (1 - t * t), 64 * (1 - (1 - t) * (1 - t)), 0) - middle).length
            }.min()
            #expect((nearest ?? .infinity) < 1)
        }
        let directions = shape.vertices.map { $0.normal.dot([0.7, 0.7, 0]) }
        #expect(directions.allSatisfy { $0 > 0 } || directions.allSatisfy { $0 < 0 })
    }

    @Test("Grids that aren't patches give nothing", arguments: [(2, 3), (3, 4), (1, 1), (0, 3), (-3, 3)])
    func badGrids(width: Int, height: Int) {
        var patch = ShapeSamples.patch(rows: [[.zero, .zero, .zero], [.zero, .zero, .zero], [.zero, .zero, .zero]])
        patch.width = width
        patch.height = height
        let shape = PatchShape(patch)
        #expect(shape.vertices.isEmpty && shape.triangles.isEmpty && shape.box.isEmpty)
    }
}
