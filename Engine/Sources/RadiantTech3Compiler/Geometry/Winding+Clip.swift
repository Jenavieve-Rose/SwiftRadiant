// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: ClipWindingEpsilon, ChopWindingInPlace, ChopWinding and AddWindingToConvexHull, id's common/polylib.c

extension Winding {
    /// The parts of the winding in front of and behind a plane (`ClipWindingEpsilon`).
    ///
    /// Points within `epsilon` of the plane go to both parts. When no point is in front the whole winding is
    /// the back part, and when none is behind it is the front part.
    ///
    /// - Parameters:
    ///   - normal: The plane's normal.
    ///   - distance: The plane's distance.
    ///   - epsilon: How far from the plane a point counts as on it.
    /// - Returns: The front and back parts, either `nil` when empty.
    func clip(normal: Vec3, distance: Float, epsilon: Float) -> (front: Winding?, back: Winding?) {
        let classified = classify(normal: normal, distance: distance, epsilon: epsilon)
        if classified.counts[0] == 0 { return (nil, self) }
        if classified.counts[1] == 0 { return (self, nil) }
        var front: [Vec3] = []
        var back: [Vec3] = []
        front.reserveCapacity(points.count + 4)
        back.reserveCapacity(points.count + 4)
        for index in points.indices {
            let point = points[index]
            let side = classified.sides[index]
            if side == .on {
                front.append(point)
                back.append(point)
                continue
            }
            if side == .front { front.append(point) } else { back.append(point) }
            let nextSide = classified.sides[index + 1]
            if nextSide == .on || nextSide == side { continue }
            let mid = split(index: index, dists: classified.dists, normal: normal, distance: distance)
            front.append(mid)
            back.append(mid)
        }
        return (Winding(points: front), Winding(points: back))
    }

    /// The part of the winding in front of a plane, or `nil` when none is (`ChopWindingInPlace`).
    ///
    /// - Parameters:
    ///   - normal: The plane's normal.
    ///   - distance: The plane's distance.
    ///   - epsilon: How far from the plane a point counts as on it.
    /// - Returns: The front part; the winding itself when no point is behind.
    func chopped(normal: Vec3, distance: Float, epsilon: Float) -> Winding? {
        let classified = classify(normal: normal, distance: distance, epsilon: epsilon)
        if classified.counts[0] == 0 { return nil }
        if classified.counts[1] == 0 { return self }
        var front: [Vec3] = []
        front.reserveCapacity(points.count + 4)
        for index in points.indices {
            let point = points[index]
            let side = classified.sides[index]
            if side == .on {
                front.append(point)
                continue
            }
            if side == .front { front.append(point) }
            let nextSide = classified.sides[index + 1]
            if nextSide == .on || nextSide == side { continue }
            front.append(split(index: index, dists: classified.dists, normal: normal, distance: distance))
        }
        return Winding(points: front)
    }

    /// The front part with `ON_EPSILON` (`ChopWinding`).
    ///
    /// - Parameters:
    ///   - normal: The plane's normal.
    ///   - distance: The plane's distance.
    /// - Returns: The front part, or `nil`.
    func chopped(normal: Vec3, distance: Float) -> Winding? {
        clip(normal: normal, distance: distance, epsilon: GeometryConstants.onEpsilon).front
    }

    /// Each point's side of a plane and distance from it, the first repeated at the end, and the counts.
    ///
    /// - Parameters:
    ///   - normal: The plane's normal.
    ///   - distance: The plane's distance.
    ///   - epsilon: How far from the plane a point counts as on it.
    /// - Returns: The sides, the distances and the count of each side (front, back, on).
    private func classify(
        normal: Vec3, distance: Float, epsilon: Float
    ) -> (sides: [Side], dists: [Float], counts: [Int]) {
        var sides: [Side] = []
        var dists: [Float] = []
        sides.reserveCapacity(points.count + 1)
        dists.reserveCapacity(points.count + 1)
        var counts = [0, 0, 0]
        for point in points {
            let offset = Float(GeometryMath.wideDot(point, normal) - Double(distance))
            let side: Side = offset > epsilon ? .front : (offset < -epsilon ? .back : .on)
            sides.append(side)
            dists.append(offset)
            counts[side.rawValue] += 1
        }
        if let first = sides.first, let firstDist = dists.first {
            sides.append(first)
            dists.append(firstDist)
        }
        return (sides, dists, counts)
    }

    /// The point where the edge from point `index` to the next crosses the plane, snapped on axial planes.
    ///
    /// - Parameters:
    ///   - index: The edge's first point.
    ///   - dists: The points' distances from the plane, the first repeated at the end.
    ///   - normal: The plane's normal.
    ///   - distance: The plane's distance.
    /// - Returns: The crossing point.
    private func split(index: Int, dists: [Float], normal: Vec3, distance: Float) -> Vec3 {
        let first = points[index]
        let second = points[(index + 1) % points.count]
        let fraction = Double(Float(Double(dists[index]) / (Double(dists[index]) - Double(dists[index + 1]))))
        var mid = Vec3.zero
        for axis in 0..<3 {
            if normal[axis] == 1 {
                mid[axis] = distance
            } else if normal[axis] == -1 {
                mid[axis] = -distance
            } else {
                let from = Double(first[axis])
                mid[axis] = Float(from + fraction * (Double(second[axis]) - from))
            }
        }
        return mid
    }

    /// Grows a convex hull on the same plane to take in this winding's points (`AddWindingToConvexHull`).
    ///
    /// - Parameters:
    ///   - hull: The hull so far, `nil` for none; on return the grown hull.
    ///   - normal: The plane's normal.
    func add(toHull hull: inout Winding?, normal: Vec3) {
        guard var hullPoints = hull?.points else {
            hull = self
            return
        }
        for point in points {
            let count = hullPoints.count
            var directions: [Vec3] = []
            directions.reserveCapacity(count)
            for index in 0..<count {
                let edge = GeometryMath.normalize(hullPoints[(index + 1) % count] - hullPoints[index]).vector
                directions.append(GeometryMath.cross(normal, edge))
            }
            var outside = false
            var hullSide = [Bool](repeating: false, count: count)
            for index in 0..<count {
                let offset = GeometryMath.dot(point - hullPoints[index], directions[index])
                if offset >= GeometryConstants.onEpsilon { outside = true }
                hullSide[index] = offset >= -GeometryConstants.onEpsilon
            }
            guard outside else { continue }
            guard let start = (0..<count).first(where: { !hullSide[$0] && hullSide[($0 + 1) % count] }) else {
                continue
            }
            var grown = [point]
            let first = (start + 1) % count
            for step in 0..<count {
                if hullSide[(first + step) % count] && hullSide[(first + step + 1) % count] { continue }
                grown.append(hullPoints[(first + step + 1) % count])
            }
            hullPoints = grown
        }
        hull = Winding(points: hullPoints)
    }
}
