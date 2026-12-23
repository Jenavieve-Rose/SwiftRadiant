// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_RotateAxis, Select_Scale and Select_Shear, id's q3radiant/SELECT.CPP
import Foundation
import RadiantGeometry
import RadiantMap
import simd

/// A drag of a ring around the selection.
struct TurnDrag {
    /// The step of an ordinary turn, in degrees.
    private static let step = 15.0

    /// The axis the ring goes around.
    let axis: MapAxis

    /// The ring's middle.
    let center: MapPoint

    /// Where the pointer was last, in degrees around the middle.
    private var angle: Double

    /// How far the pointer has gone around since the drag began, in degrees.
    private var gone = 0.0

    /// Begins a drag, or returns `nil` when the pointer isn't over the ring's plane.
    ///
    /// - Parameters:
    ///   - axis: The axis the ring goes around.
    ///   - box: The box around the selection.
    ///   - place: The pointer.
    init?(_ axis: MapAxis, of box: MapBox, at place: PointerPlace) {
        self.axis = axis
        // Whole units, so that quarter turns take whole corners to whole corners.
        center = box.center.rounded(.toNearestOrAwayFromZero)
        guard let angle = Self.angle(of: place, axis: axis, center: center) else { return nil }
        self.angle = angle
    }

    /// Follows the pointer.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - isFree: Whether it turns by any angle, and not in steps.
    /// - Returns: How far the selection turns, in degrees.
    mutating func degrees(at place: PointerPlace, isFree: Bool) -> Double {
        if let angle = Self.angle(of: place, axis: axis, center: center) {
            // The short way around from the last place, so that more than half a turn can add up.
            gone += (angle - self.angle).remainder(dividingBy: 360)
            self.angle = angle
        }
        return isFree ? gone : (gone / Self.step).rounded(.toNearestOrAwayFromZero) * Self.step
    }

    /// Returns the pointer's direction from a point.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - axis: The axis to look along.
    ///   - center: The point.
    /// - Returns: The degrees, counterclockwise when seen from the axis's far end.
    private static func angle(of place: PointerPlace, axis: MapAxis, center: MapPoint) -> Double? {
        guard let point = place.point(across: axis, at: center[axis.rawValue]) else { return nil }
        let way = point - center
        let (first, second) = (way[(axis.rawValue + 1) % 3], way[(axis.rawValue + 2) % 3])
        return first == 0 && second == 0 ? nil : atan2(second, first) * 180 / .pi
    }
}

/// A drag of a side or a corner of the selection's box that stretches everything in it.
struct ScaleDrag {
    /// Which side or corner: −1 or 1 along each axis that it moves along, and 0 along the others.
    private let toward: SIMD3<Double>

    /// The box before.
    private let box: MapBox

    /// The grid's step.
    private let grid: Double

    /// Where the pointer was when the drag began: along each axis, or along the line through the box for its corner.
    private var start = SIMD3<Double>.zero

    /// Whether the drag is of a corner in the 3D view, which goes along the line through the box.
    private let isAlongLine: Bool

    /// Begins a drag, or returns `nil` when the pointer says nothing there.
    ///
    /// - Parameters:
    ///   - toward: Which side or corner.
    ///   - box: The selection's box.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    init?(toward: SIMD3<Double>, of box: MapBox, at place: PointerPlace, grid: Double) {
        self.toward = toward
        self.box = box
        self.grid = grid
        isAlongLine = (0..<3).allSatisfy { toward[$0] != 0 }
        guard let start = levels(at: place) else { return nil }
        self.start = start
    }

    /// The point that stays: the middle of the opposite side, or the opposite corner.
    private var anchor: MapPoint { box.center - toward * box.size / 2 }

    /// The point that is dragged.
    private var handle: MapPoint { box.center + toward * box.size / 2 }

    /// Returns where the pointer is along what the drag follows.
    ///
    /// - Parameter place: The pointer.
    /// - Returns: The place along each axis, or how far along the line in all three.
    private func levels(at place: PointerPlace) -> SIMD3<Double>? {
        if isAlongLine { return place.distance(along: handle - anchor, from: anchor).map { SIMD3(repeating: $0) } }
        var levels = SIMD3<Double>.zero
        for axis in MapAxis.allCases where toward[axis.rawValue] != 0 {
            guard let level = place.level(along: axis, through: handle) else { return nil }
            levels[axis.rawValue] = level
        }
        return levels
    }

    /// Returns the change for a place of the pointer.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - isEven: Whether a corner keeps the proportions.
    /// - Returns: The change, or `nil` when the pointer says nothing there.
    func change(to place: PointerPlace, isEven: Bool) -> MapTransform? {
        guard let levels = levels(at: place) else { return nil }
        var factors = SIMD3<Double>.one
        if isAlongLine {
            let length = simd_length(handle - anchor)
            guard length > 0, let largest = (0..<3).max(by: { box.size[$0] < box.size[$1] }) else { return nil }
            let wanted = box.size[largest] * (1 + (levels.x - start.x) / length)
            factors = SIMD3(repeating: factor(for: wanted, of: box.size[largest]))
        } else {
            for axis in 0..<3 where toward[axis] != 0 {
                let side = handle[axis] + levels[axis] - start[axis]
                let snapped = (side / grid).rounded(.toNearestOrAwayFromZero) * grid
                factors[axis] = factor(for: (snapped - anchor[axis]) * toward[axis], of: box.size[axis], snaps: false)
            }
            if isEven,
                let most = (0..<3).filter({ toward[$0] != 0 }).max(by: {
                    abs(factors[$0] - 1) < abs(factors[$1] - 1)
                })
            {
                for axis in 0..<3 where toward[axis] != 0 { factors[axis] = factors[most] }
            }
        }
        return .scale(by: factors, about: anchor)
    }

    /// Returns how many times as large a length becomes.
    ///
    /// - Parameters:
    ///   - wanted: The new length.
    ///   - length: The old one.
    ///   - snaps: Whether the new one is put on the grid.
    /// - Returns: The factor, for a length of at least one step of the grid unless the old one was shorter.
    private func factor(for wanted: Double, of length: Double, snaps: Bool = true) -> Double {
        guard length > 0 else { return 1 }
        let new = snaps ? (wanted / grid).rounded(.toNearestOrAwayFromZero) * grid : wanted
        return max(new, min(grid, length)) / length
    }
}

/// A drag of a side of the selection's box along itself, which slants everything in it.
struct ShearDrag {
    /// The axis at right angles to the side.
    private let axis: MapAxis

    /// Whether it is the side with the larger coordinate.
    private let isHigh: Bool

    /// The box before.
    private let box: MapBox

    /// The grid's step.
    private let grid: Double

    /// Where the pointer was on the side's plane when the drag began.
    private let start: MapPoint

    /// Begins a drag, or returns `nil` when the pointer isn't over the side's plane or the box is flat.
    ///
    /// - Parameters:
    ///   - axis: The axis at right angles to the side.
    ///   - isHigh: Whether it is the side with the larger coordinate.
    ///   - box: The selection's box.
    ///   - place: The pointer.
    ///   - grid: The grid's step.
    init?(_ axis: MapAxis, isHigh: Bool, of box: MapBox, at place: PointerPlace, grid: Double) {
        self.axis = axis
        self.isHigh = isHigh
        self.box = box
        self.grid = grid
        guard box.size[axis.rawValue] > 0, let start = Self.point(at: place, across: axis, box: box, isHigh: isHigh)
        else { return nil }
        self.start = start
    }

    /// Returns the change for a place of the pointer.
    ///
    /// - Parameter place: The pointer.
    /// - Returns: The change, or `nil` when the pointer isn't over the side's plane.
    func change(to place: PointerPlace) -> MapTransform? {
        guard let point = Self.point(at: place, across: axis, box: box, isHigh: isHigh) else { return nil }
        let way = point - start
        guard
            let along = MapAxis.allCases.filter({ $0 != axis }).max(by: {
                abs(way[$0.rawValue]) < abs(way[$1.rawValue])
            })
        else { return nil }
        let slide = (way[along.rawValue] / grid).rounded(.toNearestOrAwayFromZero) * grid
        let amount = slide / box.size[axis.rawValue] * (isHigh ? 1 : -1)
        return .shear(along, along: axis, by: amount, about: isHigh ? box.minimum : box.maximum)
    }

    /// Returns the pointer's place on the side's plane.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - axis: The axis at right angles to the side.
    ///   - box: The selection's box.
    ///   - isHigh: Whether it is the side with the larger coordinate.
    /// - Returns: The point. In a flat view only the direction along the side counts.
    private static func point(at place: PointerPlace, across axis: MapAxis, box: MapBox, isHigh: Bool) -> MapPoint? {
        let level = (isHigh ? box.maximum : box.minimum)[axis.rawValue]
        guard case .flat(let view, let spot) = place else { return place.point(across: axis, at: level) }
        var point = box.center
        point[view.across] = spot.x
        point[view.up] = spot.y
        point[axis.rawValue] = level
        return point
    }
}
