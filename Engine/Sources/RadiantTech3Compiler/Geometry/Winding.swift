// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: BaseWindingForPlane, ReverseWinding, WindingPlane, WindingArea, WindingBounds, WindingCenter,
// RemoveColinearPoints and WindingOnPlaneSide, id's common/polylib.c

/// A convex polygon, its points in order (`winding_t`).
struct Winding: Equatable, Sendable {
    /// The points, wound clockwise seen from the front of the polygon's plane.
    var points: [Vec3]

    /// Which side of a plane a point or winding lies on (`SIDE_FRONT`, `SIDE_BACK`, `SIDE_ON`, `SIDE_CROSS`).
    enum Side: Int {
        /// In front, beyond the epsilon.
        case front = 0
        /// Behind, beyond the epsilon.
        case back = 1
        /// Within the epsilon.
        case on = 2
        /// Some points in front and some behind.
        case cross = -2
    }

    /// Creates a winding from its points.
    ///
    /// - Parameter points: The points in order.
    init(points: [Vec3]) {
        self.points = points
    }

    /// A square on a plane, as large as the world, to be cut down (`BaseWindingForPlane`).
    ///
    /// - Parameters:
    ///   - normal: The plane's unit normal.
    ///   - distance: The plane's distance from the origin.
    init(plane normal: Vec3, distance: Float) {
        var axis = -1
        var largest = -GeometryConstants.worldSize
        for index in 0..<3 where abs(normal[index]) > largest {
            axis = index
            largest = abs(normal[index])
        }
        var up = Vec3.zero
        if axis == 2 { up.x = 1 } else { up.z = 1 }
        let along = GeometryMath.dot(up, normal)
        up = GeometryMath.multiplyAdd(up, -Double(along), normal)
        up = GeometryMath.normalize(up).vector
        let origin = normal * distance
        var right = GeometryMath.cross(up, normal)
        up *= GeometryConstants.maximumWorldCoordinate
        right *= GeometryConstants.maximumWorldCoordinate
        points = [(origin - right) + up, (origin + right) + up, (origin + right) - up, (origin - right) - up]
    }

    /// The winding with its points in reverse order (`ReverseWinding`).
    var reversed: Winding { Winding(points: points.reversed()) }

    /// The plane the winding's first three points lie on (`WindingPlane`).
    var plane: (normal: Vec3, distance: Float) {
        let first = points[1] - points[0]
        let second = points[2] - points[0]
        let normal = GeometryMath.normalize(GeometryMath.cross(second, first)).vector
        return (normal, GeometryMath.dot(points[0], normal))
    }

    /// The area, summed over the fan of triangles from the first point (`WindingArea`).
    var area: Float {
        var total: Float = 0
        for index in points.indices.dropFirst(2) {
            let first = points[index - 1] - points[0]
            let second = points[index] - points[0]
            total += Float(0.5 * Double(GeometryMath.length(GeometryMath.cross(first, second))))
        }
        return total
    }

    /// The box around the points (`WindingBounds`).
    var bounds: Bounds {
        var box = Bounds()
        for point in points { box.add(point) }
        return box
    }

    /// The average of the points (`WindingCenter`).
    var center: Vec3 {
        var sum = Vec3.zero
        for point in points { sum = point + sum }
        let scale = Float(1.0 / Double(points.count))
        return sum * scale
    }

    /// The winding without points that lie on the line between their neighbours (`RemoveColinearPoints`).
    var withoutColinearPoints: Winding {
        var kept: [Vec3] = []
        let count = points.count
        for index in 0..<count {
            let next = points[(index + 1) % count]
            let previous = points[(index + count - 1) % count]
            let outgoing = GeometryMath.normalize(next - points[index]).vector
            let incoming = GeometryMath.normalize(points[index] - previous).vector
            if GeometryMath.dot(outgoing, incoming) < 0.999 { kept.append(points[index]) }
        }
        return Winding(points: kept)
    }

    /// Which side of a plane the winding lies on, with `ON_EPSILON` (`WindingOnPlaneSide`).
    ///
    /// - Parameters:
    ///   - normal: The plane's normal.
    ///   - distance: The plane's distance.
    /// - Returns: `.front`, `.back`, `.on` or `.cross`.
    func side(normal: Vec3, distance: Float) -> Side {
        var front = false
        var back = false
        for point in points {
            let offset = GeometryMath.dot(point, normal) - distance
            if offset < -GeometryConstants.onEpsilon {
                if front { return .cross }
                back = true
            } else if offset > GeometryConstants.onEpsilon {
                if back { return .cross }
                front = true
            }
        }
        if back { return .back }
        return front ? .front : .on
    }
}
