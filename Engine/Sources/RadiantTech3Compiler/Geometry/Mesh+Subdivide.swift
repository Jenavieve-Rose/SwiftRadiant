// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SubdivideMesh, RemoveLinearMeshColumnsRows and SubdivideMeshQuads, id's q3map/mesh.c

extension Mesh {
    /// The mesh with columns and rows added until each curve is within `maxError` of its control points
    /// and no edge is longer than `minLength` (`SubdivideMesh`).
    ///
    /// The original columns and rows start over from the mesh's own.
    ///
    /// - Parameters:
    ///   - maxError: The largest distance allowed between a curve and its control point.
    ///   - minLength: The longest edge left whole.
    /// - Returns: The subdivided mesh.
    func subdivided(maxError: Float, minLength: Float) -> Mesh {
        var out = self
        out.originalWidths = Array(0..<Mesh.maximumExpandedAxis)
        out.originalHeights = Array(0..<Mesh.maximumExpandedAxis)
        out.subdivideColumns(maxError: maxError, minLength: minLength)
        var turned = out.transposed
        turned.originalWidths = out.originalHeights
        turned.subdivideColumns(maxError: maxError, minLength: minLength)
        var result = turned.transposed
        result.originalWidths = out.originalWidths
        result.originalHeights = turned.originalWidths
        return result
    }

    /// Splits each three-column span that needs it into five, left to right (the first half of
    /// `SubdivideMesh`; the second half is this on the transposed mesh).
    ///
    /// - Parameters:
    ///   - maxError: The largest distance allowed between a curve and its control point.
    ///   - minLength: The longest edge left whole.
    private mutating func subdivideColumns(maxError: Float, minLength: Float) {
        var column = 0
        while column + 2 < width {
            if !spanNeedsSplit(column: column, maxError: maxError, minLength: minLength) {
                column += 2
                continue
            }
            if width + 2 >= Mesh.maximumExpandedAxis { break }
            insertColumns(after: column)
        }
    }

    /// Whether the three columns from `column` need splitting (the inner loop of `SubdivideMesh`).
    ///
    /// - Parameters:
    ///   - column: The span's first column.
    ///   - maxError: The largest distance allowed between a curve and its control point.
    ///   - minLength: The longest edge left whole.
    /// - Returns: Whether any row's edges are too long or its curve too far from its control point.
    private func spanNeedsSplit(column: Int, maxError: Float, minLength: Float) -> Bool {
        for row in 0..<height {
            let a = self[column, row].xyz
            let b = self[column + 1, row].xyz
            let c = self[column + 2, row].xyz
            var mid = Vec3.zero
            for axis in 0..<3 { mid[axis] = Float(Double(a[axis] + b[axis] * 2 + c[axis]) * 0.25) }
            if GeometryMath.length(b - a) > minLength || GeometryMath.length(c - b) > minLength { return true }
            if GeometryMath.length(b - mid) > maxError { return true }
        }
        return false
    }

    /// Replaces the span from `column` with five columns: the ends, the two midpoints and their midpoint.
    ///
    /// - Parameter column: The span's first column.
    private mutating func insertColumns(after column: Int) {
        let newWidth = width + 2
        var k = newWidth - 1
        while k > column + 3 {
            originalWidths[k] = originalWidths[k - 2]
            k -= 1
        }
        originalWidths[column + 3] = originalWidths[column + 1]
        originalWidths[column + 2] = originalWidths[column + 1]
        originalWidths[column + 1] = originalWidths[column]
        var grown: [DrawVertex] = []
        grown.reserveCapacity(newWidth * height)
        for row in 0..<height {
            let previous = DrawVertex.midpoint(self[column, row], self[column + 1, row])
            let next = DrawVertex.midpoint(self[column + 1, row], self[column + 2, row])
            let mid = DrawVertex.midpoint(previous, next)
            let line = verts[(row * width)..<(row * width + width)]
            grown.append(contentsOf: line.prefix(column + 1))
            grown.append(contentsOf: [previous, mid, next])
            grown.append(contentsOf: line.dropFirst(column + 2))
        }
        verts = grown
        width = newWidth
    }

    /// The mesh without inner columns and rows that lie on the line between their neighbours
    /// (`RemoveLinearMeshColumnsRows`).
    ///
    /// - Returns: The reduced mesh, its original columns and rows kept in step.
    func withoutLinearColumnsAndRows() -> Mesh {
        var out = self
        out.removeLinearColumns()
        var turned = out.transposed
        turned.originalWidths = out.originalHeights
        turned.removeLinearColumns()
        var result = turned.transposed
        result.originalWidths = out.originalWidths
        result.originalHeights = turned.originalWidths
        return result
    }

    /// Removes inner columns no row bends at by 0.1 units or more.
    private mutating func removeLinearColumns() {
        var column = 1
        while column < width - 1 {
            var largest: Float = 0
            for row in 0..<height {
                let projected = Mesh.project(
                    self[column, row].xyz, start: self[column - 1, row].xyz, end: self[column + 1, row].xyz)
                largest = max(largest, GeometryMath.length(self[column, row].xyz - projected))
            }
            guard largest < 0.1 else {
                column += 1
                continue
            }
            var kept: [DrawVertex] = []
            for row in 0..<height {
                for index in 0..<width where index != column { kept.append(self[index, row]) }
            }
            verts = kept
            width -= 1
            for k in column..<width { originalWidths[k] = originalWidths[k + 1] }
        }
    }
}
