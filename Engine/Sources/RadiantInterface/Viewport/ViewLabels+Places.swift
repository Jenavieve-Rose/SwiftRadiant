// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import RadiantGeometry
import RadiantMap
import RadiantRenderer
import simd

extension ViewLabels {
    /// The least size of the box on the screen, in points, for it to have handles.
    ///
    /// Below it they would cover it.
    private static let leastSize = 28.0

    /// The smallest radius of a ring in a flat view, in points.
    private static let leastRadius = 48.0

    /// The gap between an edge and the middle of its number, in points.
    private static let gap = 16.0

    /// Returns where a point of the map is in the window.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - view: The view's position.
    ///   - frame: The view's frame.
    ///   - state: The views.
    /// - Returns: The place from the window's top left, or `nil` behind the viewer.
    static func place(of point: MapPoint, in view: Int, frame: CGRect, state: ViewState) -> CGPoint? {
        let extent = SIMD2<Double>(frame.width, frame.height)
        let place =
            if let axis = state.kinds[view].axis {
                state[axis].place(of: axis.flatten(point), size: extent) as SIMD2<Double>?
            } else {
                state.camera.place(of: point, aspect: extent.x / extent.y)
            }
        return place.map { points($0, extent) }.map { CGPoint(x: frame.minX + $0.x, y: frame.minY + $0.y) }
    }

    /// Finds the rings: one in a flat view, and in the 3D view one around each axis.
    ///
    /// - Parameters:
    ///   - box: The box to go around.
    ///   - state: The views.
    ///   - size: The window's size in points.
    /// - Returns: The rings.
    static func rings(around box: MapBox, state: ViewState, size: CGSize) -> [Ring] {
        var found: [Ring] = []
        for (view, frame) in state.frames(in: size) where frame.width > 0 && frame.height > 0 {
            let flat = state.kinds[view].axis
            for axis in MapAxis.allCases where flat == nil || flat?.rawValue == axis.rawValue {
                let (first, second) = ((axis.rawValue + 1) % 3, (axis.rawValue + 2) % 3)
                // In a flat view the ring clears the box's corners; in 3D all three are one size, as on a globe.
                var radius = simd_length(box.size) / 2 * 1.1
                if let flat {
                    radius = max(
                        hypot(box.size[first], box.size[second]) / 2 + 12 / state[flat].scale,
                        leastRadius / state[flat].scale)
                }
                let places = (0...64).compactMap { step -> CGPoint? in
                    let angle = Double(step % 64) / 64 * 2 * .pi
                    var point = box.center
                    point[first] += cos(angle) * radius
                    point[second] += sin(angle) * radius
                    return place(of: point, in: view, frame: frame, state: state)
                }
                // A ring that reaches behind the viewer has no outline on the screen.
                guard places.count == 65 else { continue }
                found.append(Ring(id: found.count, view: view, axis: axis, points: places))
            }
        }
        return found
    }

    /// Finds the handles: in a flat view on the four sides it shows, and in the 3D view on the sides the viewer sees.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - state: The views.
    ///   - size: The window's size in points.
    ///   - hasCorners: Whether the corners have handles too.
    /// - Returns: The handles.
    static func handles(of box: MapBox, state: ViewState, size: CGSize, hasCorners: Bool) -> [Handle] {
        var found: [Handle] = []
        for (index, frame) in state.frames(in: size) where frame.width > 0 && frame.height > 0 {
            let extent = SIMD2<Double>(frame.width, frame.height)
            let view = state.kinds[index].axis
            let place = { (point: MapPoint) -> SIMD2<Double>? in
                if let view { return points(state[view].place(of: view.flatten(point), size: extent), extent) }
                return state.camera.place(of: point, aspect: extent.x / extent.y).map { points($0, extent) }
            }
            for axis in MapAxis.allCases where view?.rawValue != axis.rawValue {
                var ends = [box.center, box.center]
                ends[0][axis.rawValue] = box.minimum[axis.rawValue]
                ends[1][axis.rawValue] = box.maximum[axis.rawValue]
                guard let low = place(ends[0]), let high = place(ends[1]) else { continue }
                // A box seen from its end in 3D is as good to pull as any, but one that is tiny isn't.
                if view != nil, simd_distance(low, high) < leastSize { continue }
                for (end, spot) in zip(ends, [low, high]) {
                    let isHigh = end == ends[1]
                    let toViewer = state.camera.position[axis.rawValue] - end[axis.rawValue]
                    if view == nil, isHigh ? toViewer <= 0 : toViewer >= 0 { continue }
                    let point = CGPoint(x: frame.minX + spot.x, y: frame.minY + spot.y)
                    guard frame.contains(point) else { continue }
                    var toward = SIMD3<Double>.zero
                    toward[axis.rawValue] = isHigh ? 1 : -1
                    found.append(Handle(id: found.count, view: index, toward: toward, place: point))
                }
            }
            if hasCorners { addCorners(of: box, to: &found, in: index, frame: frame, state: state) }
        }
        return found
    }

    /// Adds the handles on the corners that a view shows.
    ///
    /// A corner too near a handle that is there already gets none.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - found: The handles so far.
    ///   - index: The view's position.
    ///   - frame: The view's frame.
    ///   - state: The views.
    private static func addCorners(
        of box: MapBox, to found: inout [Handle], in index: Int, frame: CGRect, state: ViewState
    ) {
        for corner in 0..<8 {
            var toward = SIMD3<Double>.zero
            for axis in 0..<3 { toward[axis] = corner & (1 << axis) == 0 ? -1 : 1 }
            if let view = state.kinds[index].axis {
                // The four corners a flat view shows are each seen once.
                guard toward[view.rawValue] > 0 else { continue }
                toward[view.rawValue] = 0
            }
            let point = box.center + toward * box.size / 2
            guard let spot = Self.place(of: point, in: index, frame: frame, state: state), frame.contains(spot)
            else { continue }
            let isCrowded = found.contains {
                $0.view == index && hypot($0.place.x - spot.x, $0.place.y - spot.y) < leastSize / 2
            }
            if !isCrowded { found.append(Handle(id: found.count, view: index, toward: toward, place: spot)) }
        }
    }

    /// Finds the numbers of a flat view: the width below the box, and the height to its right.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - axis: The view.
    ///   - camera: Its viewer.
    ///   - size: The view's size in points.
    /// - Returns: The lengths, and their places from the view's top left.
    static func edges(
        of box: MapBox, in axis: FlatAxis, camera: FlatCamera, size: SIMD2<Double>
    ) -> [(length: Double, place: SIMD2<Double>)] {
        let low = points(camera.place(of: axis.flatten(box.minimum), size: size), size)
        let high = points(camera.place(of: axis.flatten(box.maximum), size: size), size)
        return [
            (box.size[axis.across], SIMD2((low.x + high.x) / 2, low.y + gap)),
            (box.size[axis.up], SIMD2(high.x + gap + 6, (low.y + high.y) / 2)),
        ]
    }

    /// Finds the numbers of the 3D view: one for each direction, at the lowest edge that has room beside it or, for
    /// the height, the one furthest to the right.
    ///
    /// - Parameters:
    ///   - box: The box.
    ///   - camera: The viewer.
    ///   - size: The view's size in points.
    /// - Returns: The lengths, and their places from the view's top left. There are none when the box reaches behind the
    ///   viewer.
    static func edges(
        of box: MapBox, camera: PerspectiveCamera, size: SIMD2<Double>
    ) -> [(length: Double, place: SIMD2<Double>)] {
        let aspect = size.x / size.y
        let corners = box.corners.compactMap { camera.place(of: $0, aspect: aspect).map { points($0, size) } }
        guard corners.count == 8 else { return [] }
        let middle = corners.reduce(.zero, +) / 8
        return (0..<3).compactMap { axis in
            // The four edges along the axis run from a corner without the axis's bit to the one with it.
            let ends = (0..<8).filter { $0 & (1 << axis) == 0 }
            var edges = ends.map { (from: corners[$0], to: corners[$0 | (1 << axis)]) }
            edges.sort { first, second in
                let (one, other) = (first.from + first.to, second.from + second.to)
                return axis == 2 ? one.x > other.x : one.y > other.y
            }
            // An edge that runs away from the viewer has no side outside the box to put its number on.
            let places = edges.lazy.map { place(beside: $0.from, $0.to, away: middle) }
            return places.first { !isInside($0, of: corners) }.map { (box.size[axis], $0) }
        }
    }

    /// Returns the place for a number beside an edge.
    ///
    /// - Parameters:
    ///   - from: One end of the edge.
    ///   - to: The other.
    ///   - middle: The point to stay away from.
    /// - Returns: The place, at right angles from the middle of the edge.
    private static func place(
        beside from: SIMD2<Double>, _ to: SIMD2<Double>, away middle: SIMD2<Double>
    ) -> SIMD2<Double> {
        let (center, along) = ((from + to) / 2, to - from)
        let length = simd_length(along)
        guard length > 0 else { return center + SIMD2(0, gap) }
        let normal = SIMD2(-along.y, along.x) / length
        return center + (simd_dot(normal, center - middle) < 0 ? -normal : normal) * gap
    }

    /// Returns `true` if a place is inside the outline of some points; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - place: The place.
    ///   - points: The points.
    /// - Returns: `true` if no direction from the place has every point on one side.
    private static func isInside(_ place: SIMD2<Double>, of points: [SIMD2<Double>]) -> Bool {
        let angles = points.map { atan2($0.y - place.y, $0.x - place.x) }.sorted()
        guard let first = angles.first, let last = angles.last else { return false }
        let gaps = zip(angles, angles.dropFirst()).map { $1 - $0 } + [first + 2 * .pi - last]
        return (gaps.max() ?? 0) < .pi
    }

    /// Turns a place in a view into points from its top left.
    ///
    /// - Parameters:
    ///   - place: The place, from −1 to 1 to the right and up.
    ///   - size: The view's size in points.
    /// - Returns: The points to the right and down.
    static func points(_ place: SIMD2<Double>, _ size: SIMD2<Double>) -> SIMD2<Double> {
        SIMD2(place.x + 1, 1 - place.y) * size / 2
    }
}
