// SPDX-License-Identifier: GPL-2.0-or-later
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// Caps for the open ends of curves (5.3a, T5.1).
@Suite("Caps on curves")
struct PatchCapTests {
    /// The box that the curves fill.
    private static let box = MapBox(minimum: [0, 0, 0], maximum: [128, 96, 64])

    /// Makes a form.
    ///
    /// - Parameters:
    ///   - form: The form.
    ///   - axis: The axis it goes along.
    /// - Returns: The curve.
    private func make(_ form: PatchForm, along axis: MapAxis = .z) -> MapPatch {
        form.patch(filling: Self.box, along: axis, points: [3, 3], like: nil)
    }

    /// Returns the sum of a surface's parts, each as a vector that points where it faces and is as long as its size.
    ///
    /// - Parameter patch: The curve.
    /// - Returns: The sum.
    private func area(_ patch: MapPatch) -> MapPoint {
        let points = ShapeSamples.surface(patch, steps: 16)
        var sum = MapPoint.zero
        for column in 1..<points.count {
            for row in 1..<points[column].count {
                let start = points[column - 1][row - 1].position
                let across = points[column][row].position - start
                sum += (points[column][row - 1].position - start).cross(across) / 2
                sum += across.cross(points[column - 1][row].position - start) / 2
            }
        }
        return sum
    }

    /// Checks that a curve and its caps have no gap, and all face to the same side of what they enclose.
    ///
    /// - Parameters:
    ///   - patch: The curve.
    ///   - part: The part that is closed.
    ///   - open: What the caps leave open: the sum of the flat sides that no cap is for.
    /// - Returns: `true` if the parts add up to nothing, as they do for a closed surface.
    private func isClosed(_ patch: MapPatch, _ part: PatchCap, open: MapPoint = .zero) -> Bool {
        let sum = patch.caps(part).reduce(area(patch)) { $0 + area($1) }
        return (sum + open).length < 0.5
    }

    @Test("A cylinder gets two round ends that face away from it, or into a pipe", arguments: MapAxis.allCases)
    func cylinder(axis: MapAxis) {
        let post = make(.cylinder, along: axis)
        let caps = post.caps(.ends)
        #expect(caps.count == 2)
        #expect(isClosed(post, .ends) && isClosed(post.turnedInsideOut(), .ends))
        // The curve of three points goes through three quarters of the way to its corner.
        let whole = Self.box.size[(axis.rawValue + 1) % 3] * Self.box.size[(axis.rawValue + 2) % 3]
        for cap in caps {
            #expect(abs(area(cap).length / whole - 5.0 / 6) < 0.005)
            let place = cap.columns[0][0].position[axis.rawValue]
            #expect(cap.columns.joined().allSatisfy { $0.position[axis.rawValue] == place })
            #expect(area(cap)[axis.rawValue] * (place - Self.box.center[axis.rawValue]) > 0)
        }
        for cap in post.turnedInsideOut().caps(.ends) {
            let place = cap.columns[0][0].position[axis.rawValue]
            #expect(area(cap)[axis.rawValue] * (place - Self.box.center[axis.rawValue]) < 0)
        }
    }

    @Test("A cap's edge has the points of the curve's, so no gap can show")
    func edges() {
        for form in [PatchForm.cylinder, .halfCylinder, .quarterCylinder] {
            let patch = make(form)
            for (cap, row) in zip(patch.caps(.ends), [0, patch.height - 1]) {
                let points = Set(cap.columns.joined().map(\.position))
                #expect(patch.columns.allSatisfy { points.contains($0[row].position) })
            }
        }
    }

    @Test("An arch gets half rounds at its ends, and its corners are filled up to its box")
    func arch() {
        let arch = make(.halfCylinder)
        let whole = Self.box.size.x * Self.box.size.y
        let (ends, corners) = (arch.caps(.ends), arch.caps(.corners))
        #expect(ends.count == 2 && corners.count == 2)
        #expect(ends.allSatisfy { abs(area($0).length / whole - 5.0 / 6) < 0.005 })
        #expect(corners.allSatisfy { abs(area($0).length / whole - 1.0 / 6) < 0.005 })
        // Seen from inside the arch the ends face inward, and the wall around it faces outward.
        #expect(area(ends[1]).z < 0 && area(corners[1]).z > 0)
        #expect(area(ends[0]).z > 0 && area(corners[0]).z < 0)
    }

    @Test("A quarter's ends reach the corner across, in a box that isn't square too")
    func quarter() {
        let patch = make(.quarterCylinder)
        // id's editor takes the mirror image of the round corner, which is somewhere else in such a box.
        let corner = MapPoint(0, 96, 64)
        #expect(patch.caps(.ends).count == 2)
        #expect(patch.caps(.ends)[1].columns.joined().contains { $0.position == corner })
        #expect(patch.caps(.ends)[1].columns.joined().allSatisfy { $0.position.z == 64 })
    }

    @Test("A hole's corners are filled all around it")
    func hole() {
        let hole = make(.cylinder).turnedInsideOut()
        let corners = hole.caps(.corners)
        #expect(corners.count == 4)
        #expect(corners.allSatisfy { abs(area($0).length / (128 * 96) - 1.0 / 12) < 0.0025 })
        #expect(corners.allSatisfy { (area($0).z > 0) == ($0.columns[0][0].position.z > 0) })
    }

    @Test("A cone is closed at its base only, and a sheet has nothing to close")
    func noCap() {
        let cone = make(.cone)
        #expect(cone.caps(.ends).count == 1 && isClosed(cone, .ends))
        #expect(cone.turnedInsideOut().caps(.ends).count == 1 && isClosed(cone.turnedInsideOut(), .ends))
        #expect(make(.sheet).caps(.ends).isEmpty && make(.sheet).caps(.corners).isEmpty)
    }

    @Test("Any number of points around gets caps, along either side of the grid")
    func anyRing() {
        for spans in [2, 3, 5, 6, 7, 8, 10, 15] {
            var ring = make(.cylinder)
            let points = (0...(spans * 2)).map { step -> MapPoint in
                let turn = MapTransform.turn(.z, degrees: Double(step) / Double(spans) * 180, about: .zero)
                return turn([step.isMultiple(of: 2) ? 64 : 64 / MapPoint.halfTurn(of: spans), 0, 0]).tidied()
            }
            ring.columns = points.map { point in
                [0, 32, 64].map { MapPatchVertex(position: point + [0, 0, $0], textureCoordinate: .zero) }
            }
            ring.width = ring.columns.count
            for patch in [ring, ring.transposed(), ring.turnedInsideOut()] {
                #expect(patch.caps(.ends).count == 2 && isClosed(patch, .ends), "\(spans)")
                #expect(patch.caps(.ends).allSatisfy { $0.width % 2 == 1 && $0.height % 2 == 1 })
                #expect(patch.caps(.ends).allSatisfy { max($0.width, $0.height) <= 31 })
            }
        }
    }

    @Test("Swapping rows and columns keeps the side a curve is seen from")
    func transposed() {
        let arch = make(.halfCylinder)
        #expect((area(arch) - area(arch.transposed())).length < 1e-9)
        #expect(arch.transposed().width == 3 && arch.transposed().height == 5)
        #expect(arch.transposed().transposed().columns.count == 5)
    }

    @Test("A cap's picture lies as it would on a wall there")
    func texture() {
        let cap = make(.cylinder).caps(.ends)[1].laidFlat(pictureSize: [128, 64], scale: 0.5)
        for vertex in cap.columns.joined() {
            let place = SIMD2(vertex.position.x, -vertex.position.y) / 0.5 / [128, 64]
            #expect((vertex.textureCoordinate - place).max().magnitude < 1e-9)
        }
    }
}

extension MapPoint {
    /// The cosine of half the angle of a span, by which the points between two on a circle are farther out.
    ///
    /// - Parameter spans: The number of spans around the circle.
    /// - Returns: The cosine, but at least a fifth, as two spans would need points infinitely far out.
    fileprivate static func halfTurn(of spans: Int) -> Double {
        let half = MapTransform.turn(.z, degrees: 180 / Double(spans), about: .zero)([1, 0, 0]).x
        return half < 0.2 ? 0.2 : half
    }
}
