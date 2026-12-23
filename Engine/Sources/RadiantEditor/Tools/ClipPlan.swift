// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: the clipper of id's q3radiant/XYWnd.cpp (CXYWnd::Clip, ProduceSplitLists) and CSG.CPP
import RadiantGeometry
import RadiantMap

/// A cut that is being laid out.
struct ClipPlan {
    /// The points so far, up to three.
    private(set) var points: [MapPoint] = []

    /// The direction that a cut through only two points runs in besides: into the wall, or along the view.
    private var depth = SIMD3<Double>.zero

    /// Whether the part in front of the plane stays, and not the one behind it.
    var keepsFront = false

    /// The most points the view that they are in can use.
    private var limit = 2

    /// Adds a point, or begins anew when there are enough.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - depth: The direction a cut through two points runs in besides.
    ///   - limit: The most points: two in a flat view, and three in the 3D view.
    mutating func add(_ point: MapPoint, depth: SIMD3<Double>, limit: Int) {
        if points.count >= limit || limit != self.limit { points = [] }
        if points.isEmpty { self.depth = depth }
        self.limit = limit
        points.append(point)
    }

    /// Moves a point.
    ///
    /// - Parameters:
    ///   - index: Its position.
    ///   - point: Its new place.
    mutating func move(_ index: Int, to point: MapPoint) {
        guard points.indices.contains(index) else { return }
        points[index] = point
    }

    /// Three points of the plane to cut along, or `nil` when there isn't one yet.
    var plane: MapPlanePoints? {
        guard points.count > 1 else { return nil }
        let third = points.count == 3 ? points[2] : points[0] + depth * 64
        let plane = MapPlanePoints(points[0], points[1], third)
        return FacePlane(plane) == nil ? nil : plane
    }

    /// Returns the point of the map that the pointer means, on the grid.
    ///
    /// - Parameters:
    ///   - place: The pointer.
    ///   - wall: The wall under it in the 3D view, or `nil` for the floor at 0.
    ///   - level: Where a point lies along the axis that a flat view looks along.
    ///   - grid: The grid's step.
    /// - Returns: The point with the direction and the limit for ``add(_:depth:limit:)``, or `nil` when the pointer is
    ///   over nothing.
    static func point(
        at place: PointerPlace, on wall: (point: MapPoint, normal: SIMD3<Double>)?, level: Double, grid: Double
    ) -> (point: MapPoint, depth: SIMD3<Double>, limit: Int)? {
        let snap = { (value: Double) in (value / grid).rounded(.toNearestOrAwayFromZero) * grid }
        var depth = SIMD3<Double>.zero
        switch place {
        case .flat(let view, let spot):
            var point = MapPoint.zero
            point[view.rawValue] = level
            point[view.across] = snap(spot.x)
            point[view.up] = snap(spot.y)
            depth[view.rawValue] = 1
            return (point, depth, 2)
        case .solid:
            let normal = wall?.normal ?? [0, 0, 1]
            let most = (0..<3).max { abs(normal[$0]) < abs(normal[$1]) } ?? 2
            guard let hit = wall?.point ?? place.point(across: .z, at: 0) else { return nil }
            // On the grid along the wall, and then back onto it.
            var point = hit
            for axis in 0..<3 where axis != most { point[axis] = snap(hit[axis]) }
            let slide = (0..<3).filter { $0 != most }.reduce(0) { $0 + normal[$1] * (point[$1] - hit[$1]) }
            point[most] = hit[most] - slide / normal[most]
            depth[most] = 1
            return (point, depth, 3)
        }
    }
}
