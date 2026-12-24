// SPDX-License-Identifier: GPL-2.0-or-later
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// Bending curves (5.3c, T5.1).
@Suite("Bending curves")
struct PatchBendTests {
    /// The box of a standing pipe.
    private static let box = MapBox(minimum: [-32, -32, 0], maximum: [32, 32, 128])

    /// A standing pipe.
    private let pipe = PatchForm.cylinder.patch(filling: Self.box, along: nil, points: [3, 3], like: nil)

    /// Returns the box around some points.
    ///
    /// - Parameter points: The points.
    /// - Returns: The box, without the last digits of the sums.
    private func bounds(of points: [MapPoint]) -> MapBox {
        let box = MapBox(containing: points)
        return MapBox(minimum: box.minimum.tidied(), maximum: box.maximum.tidied())
    }

    @Test("A quarter bend ends on the grid, its free end turned and the other where it was")
    func quarter() {
        let bend = PatchBend(.y, along: .z, movesHigh: true, of: Self.box, degrees: 90)
        let bent = bend.bending(pipe)
        #expect(bent.width == 9 && bent.height == 3)
        #expect(bent.positions.map { $0[0] } == pipe.positions.map { $0[0] })
        // Seen from the far end of y, a turn from z goes toward x.
        #expect(bounds(of: bent.positions.map { $0[2] }) == MapBox(minimum: [64, -32, 32], maximum: [64, 32, 96]))
        #expect(bounds(of: bent.positions.map { $0[1] }).minimum == [-32, -32, 32])
    }

    @Test("The other end can be the one that moves")
    func lowEnd() {
        let bent = PatchBend(.y, along: .z, movesHigh: false, of: Self.box, degrees: 90).bending(pipe)
        #expect(bent.positions.map { $0[2] } == pipe.positions.map { $0[2] })
        #expect(bounds(of: bent.positions.map { $0[0] }) == MapBox(minimum: [-64, -32, 32], maximum: [-64, 32, 96]))
        let back = PatchBend(.y, along: .z, movesHigh: true, of: Self.box, degrees: -90).bending(pipe)
        #expect(bounds(of: back.positions.map { $0[2] }) == MapBox(minimum: [-64, -32, 32], maximum: [-64, 32, 96]))
    }

    @Test("A bend by more than a quarter turn gets more points, and stays round")
    func half() {
        let bent = PatchBend(.y, along: .z, movesHigh: true, of: Self.box, degrees: 180).bending(pipe)
        #expect(bent.height == 5)
        // Both ends stand on the floor beside each other.
        #expect(bounds(of: bent.positions.map { $0[4] }) == MapBox(minimum: [32, -32, 0], maximum: [96, 32, 0]))
        let long = MapBox(minimum: [-16, -16, 0], maximum: [16, 16, 512])
        let ring = PatchBend(.x, along: .z, movesHigh: true, of: long, degrees: 360).bending(
            PatchForm.cylinder.patch(filling: long, along: nil, points: [3, 3], like: nil))
        #expect(ring.height == 9)
        #expect(ring.positions.allSatisfy { ($0[0] - $0[8]).length < 1e-6 })
        // The middle of the pipe stays about as far from the ring's.
        for column in ShapeSamples.surface(ring) {
            let far = column.map { SIMD2($0.position.y - ring.center.y, $0.position.z - ring.center.z) }.map {
                ($0 * $0).sum().squareRoot()
            }
            #expect((far.max() ?? 0) / (far.min() ?? 1) < 1.07)
        }
    }

    @Test("Where a bent pipe meets a straight one, both go the same way")
    func smooth() {
        for degrees in [15.0, 45, 90, 135, 180] {
            let bent = PatchBend(.y, along: .z, movesHigh: true, of: Self.box, degrees: degrees).bending(pipe)
            let turn = MapTransform.turn(.y, degrees: degrees, about: .zero)
            for column in bent.positions {
                guard let start = (column[1] - column[0]).unit,
                    let end = (column[column.count - 1] - column[column.count - 2]).unit
                else { continue }
                #expect((start - [0, 0, 1]).length < 1e-6)
                #expect((end - turn([0, 0, 1])).length < 1e-6)
            }
        }
    }

    @Test("What was thickened and capped stays joined when all of it is bent")
    func together() throws {
        let parts = [pipe] + (try pipe.thickened(by: 8, closesEdges: true)) + pipe.caps(.ends)
        let bent = parts.map(PatchBend(.x, along: .z, movesHigh: true, of: Self.box, degrees: 120).bending)
        let outside = Set(bent[0].positions.flatMap { [$0[0], $0[$0.count - 1]] })
        for cap in bent.suffix(2) { #expect(cap.positions.joined().filter(outside.contains).count >= 8) }
        let sum = bent.dropLast(2).reduce(MapPoint.zero) { sum, patch in
            sum + patch.replacingPoints(ShapeSamples.surface(patch, steps: 16).map { $0.map(\.position) }).area
        }
        #expect(sum.length < 0.01)
    }

    @Test("A bend stops where the inner side would fold")
    func limit() {
        // The middle line of a half circle is as far from its middle as half the pipe is wide.
        let most = PatchBend.largestAngle(along: .z, around: .y, of: Self.box)
        #expect(most >= 180 && most < 210)
        let thin = MapBox(minimum: [0, -32, 0], maximum: [0, 32, 128])
        #expect(PatchBend.largestAngle(along: .z, around: .y, of: thin) == 360)
        let thick = MapBox(minimum: [-32, -32, 0], maximum: [32, 32, 8])
        #expect(PatchBend.largestAngle(along: .z, around: .y, of: thick) < 15)
    }

    @Test("A sheet can be bent along either side, and what was round is bent too")
    func others() {
        let box = MapBox(minimum: .zero, maximum: [128, 64, 0])
        let sheet = PatchForm.sheet.patch(filling: box, along: .z, points: [3, 3], like: nil)
        let across = PatchBend(.y, along: .x, movesHigh: true, of: box, degrees: 90).bending(sheet)
        #expect(bounds(of: across.positions[2]) == MapBox(minimum: [64, 0, -64], maximum: [64, 64, -64]))
        let arch = PatchForm.halfCylinder.patch(filling: Self.box, along: .y, points: [3, 3], like: nil)
        let bent = PatchBend(.y, along: .z, movesHigh: true, of: Self.box, degrees: 30).bending(arch)
        #expect(bent.positions.map { $0[0].y } == arch.positions.map { $0[0].y })
        #expect(bent.positions[0] == arch.positions[0])
    }
}

extension MapPatch {
    /// The middle of the box around the curve's points on it.
    fileprivate var center: MapPoint {
        MapBox(containing: ShapeSamples.surface(self).joined().map(\.position)).center
    }
}
