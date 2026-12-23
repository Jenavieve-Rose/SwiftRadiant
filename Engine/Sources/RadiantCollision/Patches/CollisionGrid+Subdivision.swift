// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

// Follows: engine/qcommon/cm_patch.c:CM_SubdivideGridColumns, CM_RemoveDegenerateColumns, CM_NeedsSubdivision,
// CM_Subdivide, CM_ComparePoints

extension CollisionGrid {
    /// Adds columns until every approximating point is within `subdivisions` of the curve, and removes the
    /// approximating columns that are already close enough (`CM_SubdivideGridColumns`, `cm_patch.c`).
    ///
    /// A curve that would need more than ``maximumSize`` columns stays as it is, as the reference's guard does.
    ///
    /// - Parameter subdivisions: How far, in world units, the curve may stray from the flat pieces.
    mutating func subdivideColumns(subdivisions: Float) {
        var i = 0
        while i < width - 2 {
            let needsMore = (0..<height).contains { row in
                Self.needsSubdivision(self[i, row], self[i + 1, row], self[i + 2, row], subdivisions: subdivisions)
            }
            if !needsMore {
                // every point is close enough to the linear midpoints: drop the approximating column
                removeColumn(i + 1)
                i += 1
                continue
            }
            if width + 2 > Self.maximumSize {
                i += 2
                continue
            }
            for row in 0..<height {
                let previous = self[i, row]
                let middle = self[i + 1, row]
                let next = self[i + 2, row]
                var column = width - 1
                while column > i + 1 {
                    self[column + 2, row] = self[column, row]
                    column -= 1
                }
                let split = Self.subdivide(previous, middle, next)
                self[i + 1, row] = split.0
                self[i + 2, row] = split.1
                self[i + 3, row] = split.2
            }
            width += 2
            // the new approximating column at i + 1 may need removing or more subdivision, so i stays
        }
    }

    /// Removes each column that is the same as the one after it to within `POINT_EPSILON`
    /// (`CM_RemoveDegenerateColumns`, `cm_patch.c`).
    mutating func removeDegenerateColumns() {
        var i = 0
        while i < width - 1 {
            let same = (0..<height).allSatisfy { Self.comparePoints(self[i, $0], self[i + 1, $0]) }
            if same {
                removeColumn(i + 1)
                // check against the next column
                continue
            }
            i += 1
        }
    }

    /// Returns whether a quadratic curve is too far from its chord at its middle (`CM_NeedsSubdivision`).
    ///
    /// The curve's midpoint is summed in `double`, as the C's `0.5 *` literals make it, and rounded once.
    ///
    /// - Parameters:
    ///   - a: The first interpolating control point.
    ///   - b: The approximating control point.
    ///   - c: The second interpolating control point.
    ///   - subdivisions: The largest distance allowed.
    /// - Returns: `true` when the curve's midpoint is at least `subdivisions` from the chord's.
    static func needsSubdivision(_ a: Vector3, _ b: Vector3, _ c: Vector3, subdivisions: Float) -> Bool {
        var delta = Vector3.zero
        for axis in 0..<3 {
            let linear = Float(0.5 * Double(a[axis] + c[axis]))
            let curve = Float(0.5 * (0.5 * Double(a[axis] + b[axis]) + 0.5 * Double(b[axis] + c[axis])))
            delta[axis] = curve - linear
        }
        return PatchMath.length(delta) >= subdivisions
    }

    /// Splits a quadratic curve in two at its middle (`CM_Subdivide`, `cm_patch.c`).
    ///
    /// - Parameters:
    ///   - a: The first interpolating control point.
    ///   - b: The approximating control point.
    ///   - c: The second interpolating control point.
    /// - Returns: The new approximating point of the first half, the point on the curve, and the new approximating
    ///   point of the second half.
    static func subdivide(_ a: Vector3, _ b: Vector3, _ c: Vector3) -> (Vector3, Vector3, Vector3) {
        var first = Vector3.zero
        var middle = Vector3.zero
        var last = Vector3.zero
        for axis in 0..<3 {
            first[axis] = Float(0.5 * Double(a[axis] + b[axis]))
            last[axis] = Float(0.5 * Double(b[axis] + c[axis]))
            middle[axis] = Float(0.5 * Double(first[axis] + last[axis]))
        }
        return (first, middle, last)
    }

    /// Returns whether two points are the same to within `POINT_EPSILON` on every axis (`CM_ComparePoints`).
    ///
    /// - Parameters:
    ///   - a: The first point.
    ///   - b: The second point.
    /// - Returns: `false` when any axis differs by more than 0.1.
    static func comparePoints(_ a: Vector3, _ b: Vector3) -> Bool {
        for axis in 0..<3 {
            let d = Double(a[axis] - b[axis])
            if d < -0.1 || d > 0.1 { return false }
        }
        return true
    }
}
