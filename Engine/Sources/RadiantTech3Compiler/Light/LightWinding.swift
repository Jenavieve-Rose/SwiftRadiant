// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: WindingArea, WindingBounds, WindingCenter, ReverseWinding and ClipWindingEpsilon,
// id's common/polylib.c
import RadiantFoundation

/// The polygon helpers the light stage uses on area lights, after id's `polylib.c`.
enum LightWinding {
    /// Returns a convex polygon's area, as a fan of triangles from its first point (`WindingArea`).
    ///
    /// - Parameter points: The polygon.
    /// - Returns: The area.
    static func area(_ points: [Vector3]) -> Float {
        var total: Float = 0
        guard points.count > 2 else { return 0 }
        for i in 2..<points.count {
            let cross = GeometryMath.cross(points[i - 1] - points[0], points[i] - points[0])
            total = Float(Double(total) + 0.5 * LightMath.wideLength(cross))
        }
        return total
    }

    /// Returns a polygon's bounds (`WindingBounds`).
    ///
    /// - Parameter points: The polygon.
    /// - Returns: The smallest and largest coordinates.
    static func bounds(_ points: [Vector3]) -> (mins: Vector3, maxs: Vector3) {
        var mins = Vector3(repeating: 99999)
        var maxs = Vector3(repeating: -99999)
        for point in points {
            mins = pointwiseMin(mins, point)
            maxs = pointwiseMax(maxs, point)
        }
        return (mins, maxs)
    }

    /// Returns the average of a polygon's points (`WindingCenter`).
    ///
    /// - Parameter points: The polygon.
    /// - Returns: The centre.
    static func center(_ points: [Vector3]) -> Vector3 {
        var sum = Vector3.zero
        for point in points { sum = point + sum }
        return GeometryMath.multiplyAdd(.zero, 1.0 / Double(points.count), sum)
    }

    /// Returns a polygon with its points in the opposite order (`ReverseWinding`).
    ///
    /// - Parameter points: The polygon.
    /// - Returns: The points, last first.
    static func reversed(_ points: [Vector3]) -> [Vector3] {
        Array(points.reversed())
    }

    /// Splits a polygon by a plane (`ClipWindingEpsilon`).
    ///
    /// - Parameters:
    ///   - points: The polygon.
    ///   - normal: The plane's unit normal.
    ///   - distance: The plane's distance.
    ///   - epsilon: How far from the plane a point counts as on it.
    /// - Returns: The parts in front and behind; `nil` where nothing lies on a side.
    static func clip(
        _ points: [Vector3], normal: Vector3, distance: Float, epsilon: Float
    ) -> (front: [Vector3]?, back: [Vector3]?) {
        var distances = points.map { Float(GeometryMath.wideDot($0, normal) - Double(distance)) }
        var sides = distances.map { $0 > epsilon ? 0 : ($0 < -epsilon ? 1 : 2) }
        let fronts = sides.filter { $0 == 0 }.count
        let backs = sides.filter { $0 == 1 }.count
        if fronts == 0 { return (nil, points) }
        if backs == 0 { return (points, nil) }
        sides.append(sides[0])
        distances.append(distances[0])
        var front: [Vector3] = []
        var back: [Vector3] = []
        for i in points.indices {
            let p1 = points[i]
            if sides[i] == 2 {
                front.append(p1)
                back.append(p1)
                continue
            }
            if sides[i] == 0 { front.append(p1) } else { back.append(p1) }
            if sides[i + 1] == 2 || sides[i + 1] == sides[i] { continue }
            let p2 = points[(i + 1) % points.count]
            let dot = Float(Double(distances[i]) / (Double(distances[i]) - Double(distances[i + 1])))
            var middle = Vector3.zero
            for j in 0..<3 {
                if normal[j] == 1 {
                    middle[j] = distance
                } else if normal[j] == -1 {
                    middle[j] = -distance
                } else {
                    middle[j] = Float(Double(p1[j]) + Double(dot) * (Double(p2[j]) - Double(p1[j])))
                }
            }
            front.append(middle)
            back.append(middle)
        }
        return (front, back)
    }
}
