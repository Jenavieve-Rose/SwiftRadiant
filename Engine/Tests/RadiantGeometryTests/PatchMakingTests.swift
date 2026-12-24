// SPDX-License-Identifier: GPL-2.0-or-later
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// New curves and their caps (5.3a, T5.1, T5.8).
@Suite("Making curves")
struct PatchMakingTests {
    /// Sizes that aren't whole or don't divide evenly, too.
    private static let sizes: [MapPoint] = [[128, 96, 64], [100, 333.5, 77], [16, 16, 200], [7, 9, 11]]

    /// The boxes that curves fill.
    private static let boxes = sizes.map { MapBox(minimum: [-7, 13, 16.25], maximum: MapPoint(-7, 13, 16.25) + $0) }

    /// Every direction to make a form in.
    private static let axes: [MapAxis?] = [nil, .x, .y, .z]

    /// Returns the sum of a surface's triangles, each as a vector that points where it faces and is as long as its size.
    ///
    /// - Parameter patch: The curve.
    /// - Returns: The sum.
    private func area(_ patch: MapPatch) -> MapPoint {
        let shape = PatchShape(patch, tolerance: 0.05)
        let triangles = shape.triangles
        var sum = MapPoint.zero
        for start in stride(from: 0, to: triangles.count, by: 3) {
            let points = triangles[start..<(start + 3)].map { shape.vertices[$0].position }
            sum += (points[1] - points[0]).cross(points[2] - points[0]) / 2
        }
        return sum
    }

    /// Returns `true` if every part of a round curve faces away from a line through its box's middle; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - patch: The curve.
    ///   - center: The middle of what the curve goes around.
    ///   - axis: The direction of the line.
    /// - Returns: `true` if it does.
    private func facesAway(_ patch: MapPatch, from center: MapPoint, along axis: MapAxis) -> Bool {
        PatchShape(patch).vertices.allSatisfy { vertex in
            var way = vertex.position - center
            way[axis.rawValue] = 0
            return way.dot(vertex.normal) > 0
        }
    }

    @Test("A curve fills its brush, whatever its size", arguments: PatchForm.allCases)
    func fills(form: PatchForm) throws {
        for box in Self.boxes {
            for axis in Self.axes {
                for rows in [3, 5, 9] {
                    let patch = form.patch(filling: box, along: axis, points: [9, rows], like: nil)
                    #expect(patch.height == rows && patch.columns.count == patch.width)
                    var around = MapBox(containing: ShapeSamples.surface(patch).joined().map(\.position))
                    if form == .sheet {
                        let flat = try #require((0..<3).first { around.size[$0] < 1e-9 })
                        #expect(abs(around.center[flat] - box.center[flat]) < 1e-9)
                        (around.minimum[flat], around.maximum[flat]) = (box.minimum[flat], box.maximum[flat])
                    }
                    #expect((around.minimum - box.minimum).length < 0.01)
                    #expect((around.maximum - box.maximum).length < 0.01)
                }
            }
        }
    }

    @Test("A sheet's points are evenly spread, not in whole steps")
    func evenSheet() {
        let box = MapBox(minimum: .zero, maximum: [100, 50, 32])
        let sheet = PatchForm.sheet.patch(filling: box, along: .z, points: [9, 5], like: nil)
        #expect(sheet.columns.map { $0[0].position.x } == (0...8).map { Double($0) * 12.5 })
        #expect(sheet.columns[0].map(\.position.y) == (0...4).map { Double($0) * 12.5 })
        #expect(sheet.columns.joined().allSatisfy { $0.position.z == 16 })
    }

    @Test("A sheet lies across the thinnest side of its brush, or across the view")
    func sheetDirection() {
        let wall = MapBox(minimum: .zero, maximum: [128, 8, 96])
        #expect(area(PatchForm.sheet.patch(filling: wall, along: nil, points: [3, 3], like: nil)).x == 0)
        #expect(abs(area(PatchForm.sheet.patch(filling: wall, along: nil, points: [3, 3], like: nil)).y) == 128 * 96)
        #expect(area(PatchForm.sheet.patch(filling: wall, along: .z, points: [3, 3], like: nil)).z == 128 * 8)
    }

    @Test("A grid gets an odd number of points that every compiler reads")
    func gridSize() {
        for (asked, given) in [(1, 3), (3, 3), (4, 5), (31, 31), (32, 31), (99, 31)] {
            let sheet = PatchForm.sheet.patch(filling: Self.boxes[0], along: nil, points: [asked, asked], like: nil)
            #expect(sheet.width == given && sheet.height == given)
        }
    }

    @Test("Posts face outward and arches inward, along each axis", arguments: MapAxis.allCases)
    func facing(axis: MapAxis) {
        let box = Self.boxes[1]
        for form in [PatchForm.cylinder, .quarterCylinder, .cone] {
            // A cone always stands, and a quarter goes around the corner across from its own.
            let along = form == .cone ? MapAxis.z : axis
            let patch = form.patch(filling: box, along: axis, points: [3, 3], like: nil)
            var center = box.center
            if form == .quarterCylinder { center = patch.columns[0][0].position + patch.columns[2][0].position }
            if form == .quarterCylinder { center -= patch.columns[1][0].position }
            #expect(facesAway(patch.shapeWithoutTip, from: center, along: along), "\(form)")
        }
        let arch = PatchForm.halfCylinder.patch(filling: box, along: axis, points: [3, 3], like: nil)
        let foot = (arch.columns[0][0].position + arch.columns[4][0].position) / 2
        #expect(facesAway(arch.turnedInsideOut(), from: foot, along: axis))
    }

    @Test("Without a view a half cylinder is an arch along its shorter side")
    func arch() {
        let box = MapBox(minimum: .zero, maximum: [128, 32, 96])
        let arch = PatchForm.halfCylinder.patch(filling: box, along: nil, points: [3, 3], like: nil)
        #expect(arch.columns[2].allSatisfy { $0.position.z == 96 && $0.position.x == 64 })
        #expect(arch.columns[0].allSatisfy { $0.position.z == 0 && $0.position.x == 0 })
    }

    @Test("A curve gets the texture, flags and settings of its brush")
    func texture() {
        var face = ShapeSamples.box([0, 0, 0], [8, 8, 8]).faces[0]
        face.texture = "test/pipe"
        face.flags = MapSurfaceFlags(contents: 0, surfaceFlags: 536_870_912, value: 0)
        face.settings = [.addParameter("nonsolid")]
        let patch = PatchForm.cylinder.patch(filling: Self.boxes[0], along: nil, points: [3, 3], like: face)
        #expect(patch.texture == "test/pipe" && patch.flags == face.flags && patch.settings == face.settings)
    }
}

extension MapPatch {
    /// The curve without its last row, where a cone has no direction to look in.
    fileprivate var shapeWithoutTip: MapPatch {
        guard Set(columns.map { $0[height - 1].position }).count == 1 else { return self }
        var short = self
        for column in columns.indices {
            for row in columns[column].indices {
                let (first, last) = (columns[column][0].position, columns[column][height - 1].position)
                short.columns[column][row].position =
                    first + (last - first) * 0.5 * Double(row) / Double(height - 1)
            }
        }
        return short
    }
}
