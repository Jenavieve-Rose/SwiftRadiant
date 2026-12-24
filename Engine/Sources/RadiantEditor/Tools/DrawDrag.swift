// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Drag_Begin and MoveSelection, id's q3radiant/Drag.cpp; Brush_Create, id's q3radiant/Brush.cpp
import RadiantGeometry
import RadiantMap

/// A brush that is being drawn.
struct DrawDrag {
    /// What the pointer does.
    enum Phase {
        /// It draws a rectangle.
        case rectangle

        /// It pulls the rectangle to its height.
        case height
    }

    /// The axis at right angles to the rectangle.
    private let axis: MapAxis

    /// The rectangle's place along ``axis``.
    private let level: Double

    /// The direction the brush grows in along ``axis``: 1 or −1.
    private let sign: Double

    /// Where the rectangle begins.
    private let start: MapPoint

    /// The range the brush fills along ``axis`` in a flat view, or `nil` in the 3D view, where it is pulled.
    private let depth: ClosedRange<Double>?

    /// The grid's step.
    let grid: Double

    /// What the pointer does.
    private(set) var phase = Phase.rectangle

    /// The box so far, or `nil` before the pointer moved.
    private(set) var box: MapBox?

    /// The axis that a flat view looks along, or `nil` in the 3D view.
    var viewAxis: MapAxis? { depth == nil ? nil : axis }

    /// Begins a rectangle, or returns `nil` when the pointer is over nothing.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - wall: The point of a wall under the pointer and the direction the wall faces, or `nil` for the floor at 0.
    ///   - depth: The range to fill in a flat view.
    ///   - grid: The grid's step.
    init?(
        at place: PointerPlace, on wall: (point: MapPoint, normal: SIMD3<Double>)?, depth: ClosedRange<Double>,
        grid: Double
    ) {
        self.grid = grid
        switch place {
        case .flat(let view, _):
            axis = MapAxis(rawValue: view.rawValue) ?? .z
            level = 0
            sign = 1
            self.depth = depth
        case .solid:
            let normal = wall?.normal ?? [0, 0, 1]
            let most = (0..<3).max { abs(normal[$0]) < abs(normal[$1]) } ?? 2
            axis = MapAxis(rawValue: most) ?? .z
            sign = normal[most] < 0 ? -1 : 1
            let height = wall?.point[most] ?? 0
            // A sloped wall has no one place along the axis, so the rectangle starts on the grid there.
            level = abs(normal[most]) > 0.9999 ? height : (height / grid).rounded() * grid
            self.depth = nil
        }
        guard let start = place.point(across: axis, at: level) else { return nil }
        self.start = start
    }

    /// Follows the pointer.
    ///
    /// - Parameter place: The pointer.
    mutating func move(to place: PointerPlace) {
        switch phase {
        case .rectangle:
            guard let end = place.point(across: axis, at: level) else { return }
            var new = MapBox.empty
            for side in 0..<3 where side != axis.rawValue {
                let from = (start[side] / grid).rounded(.toNearestOrAwayFromZero) * grid
                var to = (end[side] / grid).rounded(.toNearestOrAwayFromZero) * grid
                if to == from { to += end[side] < start[side] ? -grid : grid }
                new.minimum[side] = min(from, to)
                new.maximum[side] = max(from, to)
            }
            let range = depth ?? min(level, level + sign * grid)...max(level, level + sign * grid)
            new.minimum[axis.rawValue] = range.lowerBound
            new.maximum[axis.rawValue] = max(range.upperBound, range.lowerBound + 1)
            box = new
        case .height:
            guard var new = box, let pointer = place.level(along: axis, through: new.center) else { return }
            var top = (pointer / grid).rounded(.toNearestOrAwayFromZero) * grid
            if abs(top - level) < grid / 2 { top = level + sign * grid }
            new.minimum[axis.rawValue] = min(level, top)
            new.maximum[axis.rawValue] = max(level, top)
            box = new
        }
    }

    /// Ends the rectangle.
    ///
    /// - Returns: `true` if the pointer now pulls the brush to its height, or `false` when the brush is done.
    mutating func finishRectangle() -> Bool {
        guard phase == .rectangle, depth == nil, box != nil else { return false }
        phase = .height
        return true
    }
}
