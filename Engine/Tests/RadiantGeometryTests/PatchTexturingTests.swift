// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// The pictures on curves (5.3b, T5.1).
@Suite("Textures on curves")
struct PatchTexturingTests {
    /// A picture's size.
    private static let picture = SIMD2(128.0, 64.0)

    /// The box that the curves fill.
    private static let box = MapBox(minimum: [0, 0, 0], maximum: [128, 96, 64])

    /// Returns how much larger a picture is on a curve than it should be, across and down, wherever it was measured.
    ///
    /// - Parameters:
    ///   - patch: The curve.
    ///   - scale: The units that a pixel should cover.
    /// - Returns: The lengths along the surface, each divided by the pixels that show there.
    private func sizes(_ patch: MapPatch, scale: Double) -> [Double] {
        let points = ShapeSamples.surface(patch, steps: 8)
        var found: [Double] = []
        let add = { (first: MapPatchVertex, second: MapPatchVertex) in
            let shift = (second.textureCoordinate - first.textureCoordinate) * Self.picture
            let (length, pixels) = ((second.position - first.position).length, (shift * shift).sum().squareRoot())
            if length > 0.01 { found.append(pixels * scale / length) }
        }
        for column in points.indices {
            for row in points[column].indices {
                if column > 0 { add(points[column - 1][row], points[column][row]) }
                if row > 0 { add(points[column][row - 1], points[column][row]) }
            }
        }
        return found
    }

    /// Returns `true` if a picture can be read from the front everywhere on a curve; otherwise, `false`.
    ///
    /// - Parameter patch: The curve.
    /// - Returns: `false` when it is a mirror image somewhere.
    private func isReadable(_ patch: MapPatch) -> Bool {
        let points = ShapeSamples.surface(patch)
        return (1..<points.count).allSatisfy { column in
            (1..<points[column].count).allSatisfy { row in
                let start = points[column - 1][row - 1].textureCoordinate
                let across = points[column][row - 1].textureCoordinate - start
                let along = points[column - 1][row].textureCoordinate - start
                return across.x * along.y - across.y * along.x < 0
            }
        }
    }

    @Test("A picture is as large on a curve as on a wall, all along it", arguments: [1, 0.5])
    func size(scale: Double) {
        for form in PatchForm.allCases where form != .cone {
            for axis in MapAxis.allCases {
                let patch = form.patch(filling: Self.box, along: axis, points: [5, 5], like: nil)
                    .laidNaturally(pictureSize: Self.picture, scale: scale)
                // A curve's points are closer together in the middle of a span than at its ends.
                #expect(sizes(patch, scale: scale).allSatisfy { abs($0 - 1) < 0.35 }, "\(form)")
                // Over the whole curve it is exact.
                let points = ShapeSamples.surface(patch, steps: 64)
                let length = zip(points, points.dropFirst()).reduce(0) {
                    $0 + ($1.1[0].position - $1.0[0].position).length
                }
                let ends = points[points.count - 1][0].textureCoordinate - points[0][0].textureCoordinate
                let shown = (ends * Self.picture * ends * Self.picture).sum().squareRoot() * scale
                #expect(abs(shown - length) < 0.1, "\(form)")
            }
        }
    }

    @Test("A picture stands upright and isn't mirrored, on every form in every direction")
    func upright() {
        for form in PatchForm.allCases {
            for axis in MapAxis.allCases {
                let patch = form.patch(filling: Self.box, along: axis, points: [3, 3], like: nil)
                for patch in [patch, patch.turnedInsideOut(), patch.transposed()] {
                    let laid = patch.laidNaturally(pictureSize: Self.picture, scale: 1)
                    #expect(isReadable(laid), "\(form)")
                    #expect(isReadable(laid.turnedInsideOut()), "\(form)")
                    #expect(isReadable(laid.fitted(times: [2, 1])), "\(form)")
                    guard form == .cylinder, axis == .z else { continue }
                    let vertices = laid.columns.joined()
                    let top = vertices.filter { $0.position.z == Self.box.maximum.z }
                    #expect(top.allSatisfy { $0.textureCoordinate.y == 0 })
                    #expect(vertices.allSatisfy { $0.position.z == 64 || $0.textureCoordinate.y > 0 })
                }
            }
        }
    }

    @Test("A curve that is one point at an end still gets numbers")
    func pointedEnd() {
        // id's editor divides 0 by 0 when the first row is one point.
        let cone = PatchForm.cone.patch(filling: Self.box, along: nil, points: [3, 3], like: nil)
        let point = MapPatch(
            texture: "none", width: 3, height: 3, flags: cone.flags, settings: [],
            columns: Array(repeating: Array(repeating: cone.columns[0][0], count: 3), count: 3))
        for patch in [cone, cone.turnedInsideOut(), cone.transposed(), point] {
            let laid = patch.laidNaturally(pictureSize: Self.picture, scale: 1)
            #expect(laid.columns.joined().allSatisfy { all($0.textureCoordinate.isFinite) })
        }
        #expect(cone.laidNaturally(pictureSize: Self.picture, scale: 1).columns[8][2].textureCoordinate.x > 2)
    }

    @Test("A fitted picture shows as often as asked")
    func fitted() {
        let patch = PatchForm.cylinder.patch(filling: Self.box, along: nil, points: [3, 5], like: nil)
        let places = patch.fitted(times: [3, 2]).columns.joined().map(\.textureCoordinate)
        #expect(places.map(\.x).min() == 0 && places.map(\.x).max() == 3)
        #expect(places.map(\.y).min() == 0 && places.map(\.y).max() == 2)
    }

    @Test("Turned inside out twice, a curve is as it was")
    func insideOut() {
        let patch = PatchForm.halfCylinder.patch(filling: Self.box, along: nil, points: [3, 3], like: nil)
            .laidNaturally(pictureSize: Self.picture, scale: 1)
        #expect(patch.turnedInsideOut() != patch)
        for (old, new) in zip(patch.columns.joined(), patch.turnedInsideOut().turnedInsideOut().columns.joined()) {
            #expect(old.position == new.position)
            #expect((old.textureCoordinate - new.textureCoordinate).max() < 1e-8)
        }
    }
}

extension SIMD2<Double> {
    /// Which of the numbers are neither infinite nor missing.
    fileprivate var isFinite: SIMDMask<SIMD2<Int64>> { self .< .infinity .& (self .> -.infinity) }
}
