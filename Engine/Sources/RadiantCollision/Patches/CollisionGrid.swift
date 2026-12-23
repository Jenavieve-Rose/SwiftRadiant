// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantFoundation

// Follows: engine/qcommon/cm_patch.h:cGrid_t; engine/qcommon/cm_patch.c:CM_GeneratePatchCollide, CM_SetGridWrapWidth,
// CM_TransposeGrid

/// A patch's points while its collision is made, subdivided until flat pieces lie close to the curve
/// (`cGrid_t`, `cm_patch.h`).
///
/// The points sit in a fixed square of ``maximumSize`` by ``maximumSize`` like the reference's
/// `points[MAX_GRID_SIZE][MAX_GRID_SIZE]`, indexed `[column][row]`, so transposing in place leaves exactly the
/// values the reference leaves.
///
/// ```swift
/// var grid = try CollisionGrid(width: 3, height: 3, points: controlPoints)
/// grid.subdivide(subdivisions: 16)
/// ```
struct CollisionGrid {
    /// The most points along either side (`MAX_GRID_SIZE`, `cm_patch.h`).
    static let maximumSize = 129

    /// The number of columns in use.
    var width: Int

    /// The number of rows in use.
    var height: Int

    /// A Boolean value that indicates whether the first and last columns are the same points.
    private(set) var wrapWidth = false

    /// A Boolean value that indicates whether the first and last rows are the same points.
    private(set) var wrapHeight = false

    /// The points, column after column, ``maximumSize`` to a column.
    private var points: [Vector3]

    /// Copies a patch's control points into a grid (the first part of `CM_GeneratePatchCollide`, `cm_patch.c`).
    ///
    /// - Parameters:
    ///   - width: The control points in a row, odd and at least 3.
    ///   - height: The rows, odd and at least 3.
    ///   - control: The control points, row after row.
    /// - Throws: `EngineError.drop(_:)` with the reference's message when the size isn't a patch's.
    init(width: Int, height: Int, points control: [Vector3]) throws(EngineError) {
        guard width > 2, height > 2, control.count >= width * height else {
            throw .drop("CM_GeneratePatchFacets: bad parameters: (\(width), \(height))")
        }
        guard !width.isMultiple(of: 2), !height.isMultiple(of: 2) else {
            throw .drop("CM_GeneratePatchFacets: even sizes are invalid for quadratic meshes")
        }
        guard width <= Self.maximumSize, height <= Self.maximumSize else {
            throw .drop("CM_GeneratePatchFacets: source is > MAX_GRID_SIZE")
        }
        self.width = width
        self.height = height
        points = Array(repeating: .zero, count: Self.maximumSize * Self.maximumSize)
        for column in 0..<width {
            for row in 0..<height {
                self[column, row] = control[row * width + column]
            }
        }
    }

    /// The point in a column and row.
    subscript(column: Int, row: Int) -> Vector3 {
        get { points[column * Self.maximumSize + row] }
        set { points[column * Self.maximumSize + row] = newValue }
    }

    /// Makes the grid fine enough in both directions (the middle of `CM_GeneratePatchCollide`, `cm_patch.c`).
    ///
    /// - Parameter subdivisions: How far, in world units, the curve may stray from the flat pieces.
    mutating func subdivide(subdivisions: Float) {
        setWrapWidth()
        subdivideColumns(subdivisions: subdivisions)
        removeDegenerateColumns()
        transpose()
        setWrapWidth()
        subdivideColumns(subdivisions: subdivisions)
        removeDegenerateColumns()
    }

    /// The box round the points in use, columns first (`ClearBounds` and `AddPointToBounds`, `q_math.c`).
    var bounds: Bounds {
        var bounds = Bounds.empty
        for column in 0..<width {
            for row in 0..<height {
                bounds.insert(self[column, row])
            }
        }
        return bounds
    }

    /// Notes whether the first and last columns are the same points to within `WRAP_POINT_EPSILON`
    /// (`CM_SetGridWrapWidth`, `cm_patch.c`).
    mutating func setWrapWidth() {
        wrapWidth = (0..<height).allSatisfy { row in
            let d = self[0, row] - self[width - 1, row]
            return (0..<3).allSatisfy { !(Double(d[$0]) < -0.1 || Double(d[$0]) > 0.1) }
        }
    }

    /// Swaps the columns and rows in place (`CM_TransposeGrid`, `cm_patch.c`).
    mutating func transpose() {
        if width > height {
            for i in 0..<height {
                for j in (i + 1)..<max(width, i + 1) {
                    if j < height {
                        swapAt(i, j)
                    } else {
                        self[i, j] = self[j, i]
                    }
                }
            }
        } else {
            for i in 0..<width {
                for j in (i + 1)..<max(height, i + 1) {
                    if j < width {
                        swapAt(i, j)
                    } else {
                        self[j, i] = self[i, j]
                    }
                }
            }
        }
        swap(&width, &height)
        swap(&wrapWidth, &wrapHeight)
    }

    /// Swaps the points at `[i][j]` and `[j][i]`.
    private mutating func swapAt(_ i: Int, _ j: Int) {
        let temporary = self[i, j]
        self[i, j] = self[j, i]
        self[j, i] = temporary
    }

    /// Removes a column by moving the ones after it down (the column loop of `CM_SubdivideGridColumns` and
    /// `CM_RemoveDegenerateColumns`).
    ///
    /// - Parameter removed: The column to remove; the columns from `removed + 1` move down one.
    mutating func removeColumn(_ removed: Int) {
        for row in 0..<height {
            for column in (removed + 1)..<max(width, removed + 1) {
                self[column - 1, row] = self[column, row]
            }
        }
        width -= 1
    }
}
