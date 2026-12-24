// SPDX-License-Identifier: GPL-2.0-or-later
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// Changes to curves: more and fewer points, thickness (5.3b, T5.1).
@Suite("Editing curves")
struct PatchEditingTests {
    /// The box that the curves fill.
    private static let box = MapBox(minimum: [0, 0, 0], maximum: [128, 96, 64])

    /// Makes a form with a picture on it.
    ///
    /// - Parameters:
    ///   - form: The form.
    ///   - box: The box it fills.
    ///   - points: The numbers of its points.
    /// - Returns: The curve.
    private func make(
        _ form: PatchForm, in box: MapBox = Self.box, points: SIMD2<Int> = [3, 3]
    ) -> MapPatch {
        form.patch(filling: box, along: .z, points: points, like: nil)
            .laidNaturally(pictureSize: [128, 128], scale: 1)
    }

    /// Returns how far apart the points of two curves are at most, in place and on the picture.
    ///
    /// - Parameters:
    ///   - first: A curve.
    ///   - second: Another.
    /// - Returns: The distance, which is infinite when they have different numbers of points.
    private func difference(_ first: [[MapPatchVertex]], _ second: [[MapPatchVertex]]) -> Double {
        guard first.map(\.count) == second.map(\.count) else { return .infinity }
        return zip(first.joined(), second.joined()).map { old, new in
            let shift = old.textureCoordinate - new.textureCoordinate
            return max((old.position - new.position).length, abs(shift.x) * 128, abs(shift.y) * 128)
        }.max() ?? 0
    }

    // MARK: Points

    @Test("More points leave a curve and its picture as they are, and taking them away gives the old ones back")
    func insertAndRemove() throws {
        for form in PatchForm.allCases {
            for direction in PatchDirection.allCases {
                let old = make(form)
                let more = try #require(old.inserting(direction))
                #expect(direction == .columns ? more.width == old.width + 2 : more.height == old.height + 2)
                // One span became two, so half the steps in each of the new ones reach the same places.
                let spans = direction == .columns ? old.width / 2 : old.height / 2
                if spans == 1 {
                    let points = ShapeSamples.surface(more, steps: 2)
                    var fewer = ShapeSamples.surface(old, steps: 4)
                    if direction == .columns {
                        fewer = fewer.map { column in stride(from: 0, to: column.count, by: 2).map { column[$0] } }
                    } else {
                        fewer = stride(from: 0, to: fewer.count, by: 2).map { fewer[$0] }
                    }
                    #expect(difference(points, fewer) < 1e-6)
                }
                let back = try #require(more.removing(direction))
                #expect(difference(back.columns, old.columns) < 1e-6, "\(form)")
            }
        }
    }

    @Test("Points are added in the longest span, or where they are asked for")
    func insertPlace() throws {
        var sheet = make(.sheet, points: [5, 3])
        for row in 0..<3 { sheet.columns[2][row].position.x = 32 }
        for row in 0..<3 { sheet.columns[1][row].position.x = 16 }
        #expect(try #require(sheet.inserting(.columns)).columns.map { $0[0].position.x }.prefix(3) == [0, 16, 32])
        let first = try #require(sheet.inserting(.columns, near: 1))
        #expect(first.columns.map { $0[0].position.x }.prefix(5) == [0, 8, 16, 24, 32])
    }

    @Test("A curve keeps at least 3 and gets at most 31 points along a side")
    func limits() throws {
        #expect(make(.sheet).removing(.columns) == nil && make(.sheet).removing(.rows) == nil)
        var sheet = make(.sheet)
        for _ in 0..<14 {
            sheet = try #require(sheet.inserting(.columns)?.inserting(.rows))
        }
        #expect(sheet.width == 31 && sheet.height == 31)
        #expect(sheet.inserting(.columns) == nil && sheet.inserting(.rows) == nil)
    }

    // MARK: Thickness

    @Test("A thick pipe has the wall between two cylinders, and no wall across its seam")
    func thickPipe() throws {
        let outer = make(.cylinder)
        let parts = try outer.thickened(by: 16, closesEdges: true)
        // The inside and the two rings at the ends.
        #expect(parts.count == 3)
        let smaller = MapBox(minimum: [16, 16, 0], maximum: [112, 80, 64])
        let inner = make(.cylinder, in: smaller).turnedInsideOut()
        #expect(zip(parts[0].positions.joined(), inner.positions.joined()).allSatisfy { ($0 - $1).length < 1e-6 })
        #expect(try outer.thickened(by: 16, closesEdges: false).count == 1)
    }

    @Test("Thickness is even around a point, a fold and an edge, and leaves no gap", arguments: PatchForm.allCases)
    func closed(form: PatchForm) throws {
        let front = make(form)
        for patch in [front, front.turnedInsideOut(), front.transposed()] {
            let parts = try patch.thickened(by: 8, closesEdges: true)
            #expect(parts.count == [.sheet: 5, .cylinder: 3, .halfCylinder: 5, .quarterCylinder: 5, .cone: 2][form])
            let sum = parts.reduce(patch.exactArea) { $0 + $1.exactArea }
            #expect(sum.length < 1e-6)
        }
    }

    @Test("A cone's tip moves until its sides are as thick as asked")
    func thickCone() throws {
        let box = MapBox(minimum: [-64, -64, 0], maximum: [64, 64, 64])
        let parts = try make(.cone, in: box).thickened(by: 8, closesEdges: false)
        let tip = try #require(parts[0].positions.joined().max { $0.z < $1.z })
        // The sides slope by 45 degrees.
        #expect((tip - [0, 0, 64 - 8 * 2.0.squareRoot()]).length < 1e-6)
    }

    @Test("Walls thicker than there is room for are refused, and so are those without any thickness")
    func refused() {
        let post = make(.cylinder)
        #expect(throws: CombiningProblem.wallsTooThick) { try post.thickened(by: 48, closesEdges: true) }
        #expect(throws: CombiningProblem.wallsTooThick) { try post.thickened(by: 200, closesEdges: true) }
        #expect(throws: CombiningProblem.wallsTooThin) { try post.thickened(by: 0, closesEdges: true) }
        #expect(throws: CombiningProblem.wallsTooThin) { try post.thickened(by: .nan, closesEdges: true) }
        // Outward there is always room.
        #expect(throws: Never.self) { try post.turnedInsideOut().thickened(by: 200, closesEdges: true) }
    }
}

extension MapPatch {
    /// The sum of a curve's surface, each part as a vector that points where it faces and is as long as its size.
    fileprivate var exactArea: MapPoint {
        // Along each row and column the sums of a curve of this kind are those of its points on a fine grid.
        let points = ShapeSamples.surface(self, steps: 32).map { $0.map(\.position) }
        return replacingPoints(points).area
    }
}
