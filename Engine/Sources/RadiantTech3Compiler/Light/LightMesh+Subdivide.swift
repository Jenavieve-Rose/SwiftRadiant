// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SubdivideMesh, ProjectPointOntoVector, RemoveLinearMeshColumnsRows and SubdivideMeshQuads,
// id's q3map/mesh.c
import RadiantFoundation

extension LightMesh {
    /// The mesh as rows of points, the `expand[row][column]` array of id's code.
    private var rows: [[LightMeshVertex]] {
        (0..<height).map { Array(vertices[($0 * width)..<($0 * width + width)]) }
    }

    /// Creates a mesh from rows of equal length.
    ///
    /// - Parameter rows: The rows.
    private init(rows: [[LightMeshVertex]]) {
        self.init(width: rows.first?.count ?? 0, height: rows.count, vertices: rows.flatMap { $0 })
    }

    /// Returns the mesh with columns and rows added until the curve is within an error (`SubdivideMesh`).
    ///
    /// - Parameters:
    ///   - maximumError: The farthest a span's middle control point may lie from its curve's midpoint.
    ///   - minimumLength: The longest a span between control points may be before it is split anyway.
    /// - Returns: The subdivided mesh.
    func subdivided(maximumError: Float, minimumLength: Float) -> LightMesh {
        var expanded = Self.subdivideColumns(rows, maximumError: maximumError, minimumLength: minimumLength)
        expanded = Self.transpose(expanded)
        expanded = Self.subdivideColumns(expanded, maximumError: maximumError, minimumLength: minimumLength)
        return LightMesh(rows: Self.transpose(expanded))
    }

    /// Runs the horizontal pass of `SubdivideMesh` over rows of points.
    ///
    /// - Parameters:
    ///   - rows: The rows.
    ///   - maximumError: The error that forces a split.
    ///   - minimumLength: The span length that forces a split.
    /// - Returns: The rows with columns inserted.
    private static func subdivideColumns(
        _ rows: [[LightMeshVertex]], maximumError: Float, minimumLength: Float
    ) -> [[LightMeshVertex]] {
        var rows = rows
        var width = rows.first?.count ?? 0
        var j = 0
        while j + 2 < width {
            let needsSplit = rows.contains { row in
                let previous = row[j + 1].position - row[j].position
                let next = row[j + 2].position - row[j + 1].position
                let middle = (row[j].position + row[j + 1].position * 2 + row[j + 2].position) * 0.25
                if LightMath.length(previous) > minimumLength || LightMath.length(next) > minimumLength {
                    return true
                }
                return LightMath.length(row[j + 1].position - middle) > maximumError
            }
            if width + 2 >= maximumExpandedAxis { break }
            if !needsSplit {
                j += 2
                continue
            }
            width += 2
            for index in rows.indices {
                let previous = LightMeshVertex.midpoint(rows[index][j], rows[index][j + 1])
                let next = LightMeshVertex.midpoint(rows[index][j + 1], rows[index][j + 2])
                let middle = LightMeshVertex.midpoint(previous, next)
                rows[index].replaceSubrange((j + 1)...(j + 1), with: [previous, middle, next])
            }
            // Back up and check this set again; it may need more subdivision.
        }
        return rows
    }

    /// Returns rows of points with rows and columns swapped.
    ///
    /// - Parameter rows: The rows.
    /// - Returns: The columns, as rows.
    private static func transpose(_ rows: [[LightMeshVertex]]) -> [[LightMeshVertex]] {
        guard let first = rows.first else { return [] }
        return first.indices.map { column in rows.map { $0[column] } }
    }

    /// Returns a point projected onto the line through two points (`ProjectPointOntoVector`).
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - start: A point of the line.
    ///   - end: Another point of the line.
    /// - Returns: The nearest point of the line.
    private static func project(_ point: Vector3, start: Vector3, end: Vector3) -> Vector3 {
        let offset = point - start
        let direction = LightMath.normalized(end - start)
        return GeometryMath.multiplyAdd(start, GeometryMath.wideDot(offset, direction), direction)
    }

    /// Returns the mesh without columns and rows that lie on a straight line between their neighbours
    /// (`RemoveLinearMeshColumnsRows`).
    ///
    /// - Returns: The reduced mesh.
    func removingLinearColumnsAndRows() -> LightMesh {
        var expanded = Self.removeLinearColumns(rows)
        expanded = Self.removeLinearColumns(Self.transpose(expanded))
        return LightMesh(rows: Self.transpose(expanded))
    }

    /// Runs the column pass of `RemoveLinearMeshColumnsRows` over rows of points.
    ///
    /// - Parameter rows: The rows.
    /// - Returns: The rows without straight columns.
    private static func removeLinearColumns(_ rows: [[LightMeshVertex]]) -> [[LightMeshVertex]] {
        var rows = rows
        var j = 1
        while j < (rows.first?.count ?? 0) - 1 {
            var maximumLength: Float = 0
            for row in rows {
                let projected = project(row[j].position, start: row[j - 1].position, end: row[j + 1].position)
                maximumLength = max(maximumLength, LightMath.length(row[j].position - projected))
            }
            if maximumLength < 0.1 {
                for index in rows.indices { rows[index].remove(at: j) }
            } else {
                j += 1
            }
        }
        return rows
    }

    /// Returns the mesh with evenly spaced points added so no span is longer than a length
    /// (`SubdivideMeshQuads`).
    ///
    /// - Parameters:
    ///   - minimumLength: The sample size: spans are split into pieces of at most this length.
    ///   - maximumSize: The most points a side may have.
    /// - Returns: The mesh.
    func subdividedQuads(minimumLength: Float, maximumSize: Int) -> LightMesh {
        var expanded = Self.subdivideQuadColumns(rows, minimumLength: minimumLength, maximumSize: maximumSize)
        expanded = Self.transpose(expanded)
        expanded = Self.subdivideQuadColumns(expanded, minimumLength: minimumLength, maximumSize: maximumSize)
        return LightMesh(rows: Self.transpose(expanded))
    }

    /// Runs one pass of `SubdivideMeshQuads` over rows of points.
    ///
    /// - Parameters:
    ///   - rows: The rows.
    ///   - minimumLength: The sample size.
    ///   - maximumSize: The most points a row may have.
    /// - Returns: The rows with points inserted.
    private static func subdivideQuadColumns(
        _ rows: [[LightMeshVertex]], minimumLength: Float, maximumSize: Int
    ) -> [[LightMeshVertex]] {
        var rows = rows
        let originalWidth = rows.first?.count ?? 0
        guard originalWidth > 1 else { return rows }
        let maximumSubdivisions = (maximumSize - originalWidth) / (originalWidth - 1)
        var j = 0
        for _ in 0..<(originalWidth - 1) {
            var maximumLength: Float = 0
            for row in rows {
                maximumLength = max(maximumLength, LightMath.length(row[j + 1].position - row[j].position))
            }
            let subdivisions = min(Int(maximumLength / minimumLength), maximumSubdivisions)
            if subdivisions > 0 {
                for index in rows.indices {
                    let start = rows[index][j]
                    let end = rows[index][j + 1]
                    let inserted = (1...subdivisions).map { k in
                        LightMeshVertex.lerp(start, end, Float(k) / Float(subdivisions + 1))
                    }
                    rows[index].insert(contentsOf: inserted, at: j + 1)
                }
            }
            j += subdivisions + 1
        }
        return rows
    }
}
