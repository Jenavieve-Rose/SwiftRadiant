// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SubdivideMeshQuads, id's q3map/mesh.c

extension Mesh {
    /// The mesh with evenly spaced columns and rows added so no span is much longer than `minLength`, for
    /// lightmap texels (`SubdivideMeshQuads`; its width and height tables are unused by the BSP stage).
    ///
    /// - Parameters:
    ///   - minLength: The units per added column or row.
    ///   - maxSize: The most columns or rows the result may have.
    /// - Returns: The subdivided mesh, its original columns and rows kept in step.
    func subdividedQuads(minLength: Float, maxSize: Int) -> Mesh {
        var out = self
        out.addEvenColumns(minLength: minLength, maxSize: maxSize, originalWidth: width)
        var turned = out.transposed
        turned.originalWidths = out.originalHeights
        turned.addEvenColumns(minLength: minLength, maxSize: maxSize, originalWidth: height)
        var result = turned.transposed
        result.originalWidths = out.originalWidths
        result.originalHeights = turned.originalWidths
        return result
    }

    /// Adds columns inside each of the original spans in proportion to its longest edge.
    ///
    /// - Parameters:
    ///   - minLength: The units per added column.
    ///   - maxSize: The most columns the result may have.
    ///   - originalWidth: The columns before any were added.
    private mutating func addEvenColumns(minLength: Float, maxSize: Int, originalWidth: Int) {
        let maxSubdivisions = (maxSize - originalWidth) / (originalWidth - 1)
        var column = 0
        for _ in 0..<(originalWidth - 1) {
            var longest: Float = 0
            for row in 0..<height {
                longest = max(longest, GeometryMath.length(self[column + 1, row].xyz - self[column, row].xyz))
            }
            let subdivisions = min(Int(longest / minLength), maxSubdivisions)
            if subdivisions > 0 { insertEvenColumns(subdivisions, after: column) }
            column += subdivisions + 1
        }
    }

    /// Adds `count` columns evenly between `column` and the next.
    ///
    /// - Parameters:
    ///   - count: The columns to add.
    ///   - column: The span's first column.
    private mutating func insertEvenColumns(_ count: Int, after column: Int) {
        let newWidth = width + count
        var k = newWidth - 1
        while k >= column + count {
            originalWidths[k] = originalWidths[k - count]
            k -= 1
        }
        for step in 1...count { originalWidths[column + step] = originalWidths[column] }
        var grown: [DrawVertex] = []
        grown.reserveCapacity(newWidth * height)
        for row in 0..<height {
            let line = verts[(row * width)..<(row * width + width)]
            let start = self[column, row]
            let end = self[column + 1, row]
            grown.append(contentsOf: line.prefix(column + 1))
            for step in 1...count {
                let amount = Float(step) / Float(count + 1)
                grown.append(DrawVertex.lerp(start, end, amount: amount))
            }
            grown.append(contentsOf: line.dropFirst(column + 1))
        }
        verts = grown
        width = newWidth
    }
}
