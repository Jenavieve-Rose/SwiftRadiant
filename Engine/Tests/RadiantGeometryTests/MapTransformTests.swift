// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation
import Testing

@testable import RadiantGeometry
@testable import RadiantMap

/// Moving, turning, scaling, shearing and flipping points (4.1a).
@Suite("Transforms")
struct MapTransformTests {
    @Test("Each kind of change puts a point where it belongs, about its own middle")
    func points() {
        #expect(MapTransform.move(by: [8, 0, -8])([1, 2, 3]) == [9, 2, -5])
        #expect(MapTransform.turn(.z, degrees: 90, about: [10, 10, 0])([20, 10, 5]) == [10, 20, 5])
        #expect(MapTransform.turn(.x, degrees: -90, about: .zero)([1, 0, 1]) == [1, 1, 0])
        #expect(MapTransform.scale(by: [2, 1, 0.5], about: [10, 0, 0])([20, 4, 8]) == [30, 4, 4])
        #expect(MapTransform.flip(.x, about: [10, 0, 0])([12, 5, 5]) == [8, 5, 5])
        // Along x by half the height above z = 16.
        #expect(MapTransform.shear(.x, along: .z, by: 0.5, about: [0, 0, 16])([1, 2, 32]) == [9, 2, 32])
    }

    @Test("Quarter turns are exact, and any number of whole circles is no turn")
    func quarterTurns() {
        let point = MapPoint(123, -457, 89)
        for axis in MapAxis.allCases {
            for turns in -8...8 {
                let moved = MapTransform.turn(axis, degrees: Double(turns) * 90, about: [16, 8, 24])(point)
                #expect(moved.isWhole)
                if turns % 4 == 0 { #expect(moved == point) }
            }
        }
    }

    @Test("The inverse takes a point back, and a change that flattens has none")
    func inverse() throws {
        let change = MapTransform.turn(.y, degrees: 33, about: [5, 6, 7])
            .then(.scale(by: [2, 3, -1], about: [1, 1, 1])).then(.move(by: [9, 8, 7]))
        let point = MapPoint(100, -200, 300)
        let back = try #require(change.inverse)
        #expect((back(change(point)) - point).length < 1e-9)
        #expect(change.isMirrored)
        #expect(MapTransform.scale(by: [1, 0, 1], about: .zero).inverse == nil)
    }
}
