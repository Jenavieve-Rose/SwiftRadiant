// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

// Follows: engine/qcommon/cm_polylib.c:BaseWindingForPlane, ChopWindingInPlace, WindingBounds, CopyWinding

/// A convex polygon on a plane, which patch generation cuts down to a facet to check it and to find its bevels
/// (`winding_t`, `cm_polylib.c`).
///
/// A value type, so copying it is `CopyWinding` and dropping it is `FreeWinding`.
///
/// ```swift
/// var winding = try PatchWinding(plane: normal, distance: distance)
/// guard winding.chop(normal: border, distance: borderDistance, epsilon: 0.1) else { return false }
/// ```
struct PatchWinding {
    /// The most corners a winding can have (`MAX_POINTS_ON_WINDING`, `cm_polylib.h`).
    static let maximumPoints = 64

    /// The corners in order.
    private(set) var points: [Vector3]

    /// Creates a square that covers a plane out to ``PatchMath/mapSize`` (`BaseWindingForPlane`).
    ///
    /// - Parameters:
    ///   - normal: The plane's normal.
    ///   - distance: The plane's distance from the origin.
    /// - Throws: `EngineError.drop(_:)` when no component of the normal is a number.
    init(plane normal: Vector3, distance: Float) throws(EngineError) {
        var largest = -PatchMath.mapSize
        var major = -1
        for axis in 0..<3 {
            let v = abs(normal[axis])
            if v > largest {
                major = axis
                largest = v
            }
        }
        guard major != -1 else { throw .drop("BaseWindingForPlane: no axis found") }
        var up = Vector3.zero
        if major == 2 { up.x = 1 } else { up.z = 1 }
        let v = PatchMath.dot(up, normal)
        up = PatchMath.multiplyAdd(up, -v, normal)
        PatchMath.normalize(&up)
        let origin = Vector3(normal.x * distance, normal.y * distance, normal.z * distance)
        var right = PatchMath.cross(up, normal)
        up = Vector3(up.x * PatchMath.mapSize, up.y * PatchMath.mapSize, up.z * PatchMath.mapSize)
        right = Vector3(right.x * PatchMath.mapSize, right.y * PatchMath.mapSize, right.z * PatchMath.mapSize)
        points = [(origin - right) + up, (origin + right) + up, (origin + right) - up, (origin - right) - up]
    }

    /// The box round the corners (`WindingBounds`, `cm_polylib.c`), starting from ±99999.
    var bounds: Bounds { Bounds(containing: points) }

    /// Cuts away the part behind a plane (`ChopWindingInPlace`, `cm_polylib.c`).
    ///
    /// A corner counts as in front when its distance plus 0.0005 exceeds `epsilon`, and behind when its distance
    /// minus 0.0005 is below `−epsilon`, both in `double` as the C's literals make them.
    ///
    /// - Parameters:
    ///   - normal: The direction of the plane's front.
    ///   - distance: The plane's distance from the origin.
    ///   - epsilon: How far a corner may be from the plane and still count as on it.
    /// - Returns: `false` when nothing is in front, which the reference marks by freeing the winding.
    /// - Throws: `EngineError.drop(_:)` when the result has more corners than a winding may.
    mutating func chop(normal: Vector3, distance: Float, epsilon: Float) throws(EngineError) -> Bool {
        let count = points.count
        guard count >= 1 else { return true }
        var dists = [Float](repeating: 0, count: count + 1)
        var sides = [PatchPlaneSide](repeating: .on, count: count + 1)
        var fronts = 0
        var backs = 0
        for (index, point) in points.enumerated() {
            let dot = PatchMath.dot(point, normal) - distance
            dists[index] = dot
            if Double(dot) + 0.0005 > Double(epsilon) {
                sides[index] = .front
                fronts += 1
            } else if Double(dot) - 0.0005 < Double(-epsilon) {
                sides[index] = .back
                backs += 1
            }
        }
        sides[count] = sides[0]
        dists[count] = dists[0]
        if fronts == 0 { return false }
        if backs == 0 { return true }
        points = try Self.clipped(points, dists: dists, sides: sides, normal: normal, distance: distance)
        return true
    }

    /// Builds the front part of a winding that crosses a plane (the second half of `ChopWindingInPlace`).
    private static func clipped(
        _ points: [Vector3], dists: [Float], sides: [PatchPlaneSide], normal: Vector3, distance: Float
    ) throws(EngineError) -> [Vector3] {
        let maximum = points.count + 4
        var result: [Vector3] = []
        result.reserveCapacity(maximum)
        for (index, p1) in points.enumerated() {
            if sides[index] == .on {
                result.append(p1)
                continue
            }
            if sides[index] == .front { result.append(p1) }
            if sides[index + 1] == .on || sides[index + 1] == sides[index] { continue }
            // generate a split point
            let p2 = points[(index + 1) % points.count]
            let dot = dists[index] / (dists[index] - dists[index + 1])
            var middle = Vector3.zero
            for axis in 0..<3 {
                // avoid round off error when possible
                if normal[axis] == 1 {
                    middle[axis] = distance
                } else if normal[axis] == -1 {
                    middle[axis] = -distance
                } else {
                    middle[axis] = p1[axis] + dot * (p2[axis] - p1[axis])
                }
            }
            result.append(middle)
        }
        if result.count > maximum { throw .drop("ClipWinding: points exceeded estimate") }
        if result.count > maximumPoints { throw .drop("ClipWinding: MAX_POINTS_ON_WINDING") }
        return result
    }
}
