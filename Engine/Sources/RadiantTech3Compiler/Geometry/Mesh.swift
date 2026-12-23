// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: drawVert_t, mesh_t, LerpDrawVert, LerpDrawVertAmount, TransposeMesh, InvertMesh, MakeMeshNormals,
// PutMeshOnCurve and ProjectPointOntoVector, id's q3map/mesh.c and common/qfiles.h

/// A vertex of a draw surface (`drawVert_t`).
struct DrawVertex: Equatable, Sendable {
    /// The position.
    var xyz = Vec3.zero

    /// The texture coordinates.
    var st = SIMD2<Float>.zero

    /// The lightmap coordinates; t-junction fixing keeps an edge number in the first while it works.
    var lightmap = SIMD2<Float>.zero

    /// The normal.
    var normal = Vec3.zero

    /// The colour, white until the light stage.
    var color = SIMD4<UInt8>(255, 255, 255, 255)

    /// The midpoint of two vertices, normals left alone (`LerpDrawVert`).
    ///
    /// - Parameters:
    ///   - a: The first vertex.
    ///   - b: The second vertex.
    /// - Returns: The midpoint; its normal is `a`'s.
    static func midpoint(_ a: DrawVertex, _ b: DrawVertex) -> DrawVertex {
        var out = a
        out.xyz = Vec3(
            Float(0.5 * Double(a.xyz.x + b.xyz.x)), Float(0.5 * Double(a.xyz.y + b.xyz.y)),
            Float(0.5 * Double(a.xyz.z + b.xyz.z)))
        out.st = SIMD2(Float(0.5 * Double(a.st.x + b.st.x)), Float(0.5 * Double(a.st.y + b.st.y)))
        out.lightmap = SIMD2(
            Float(0.5 * Double(a.lightmap.x + b.lightmap.x)), Float(0.5 * Double(a.lightmap.y + b.lightmap.y)))
        out.color = SIMD4(
            UInt8((Int(a.color.x) + Int(b.color.x)) >> 1), UInt8((Int(a.color.y) + Int(b.color.y)) >> 1),
            UInt8((Int(a.color.z) + Int(b.color.z)) >> 1), UInt8((Int(a.color.w) + Int(b.color.w)) >> 1))
        return out
    }

    /// The vertex `amount` of the way from `a` to `b`, the normal renormalized (`LerpDrawVertAmount`).
    ///
    /// - Parameters:
    ///   - a: The start.
    ///   - b: The end.
    ///   - amount: How far along, 0 to 1.
    /// - Returns: The vertex.
    static func lerp(_ a: DrawVertex, _ b: DrawVertex, amount: Float) -> DrawVertex {
        var out = DrawVertex()
        out.xyz = a.xyz + amount * (b.xyz - a.xyz)
        out.st = a.st + amount * (b.st - a.st)
        out.lightmap = a.lightmap + amount * (b.lightmap - a.lightmap)
        for channel in 0..<4 {
            let start = Float(a.color[channel])
            out.color[channel] = UInt8(start + amount * Float(Int(b.color[channel]) - Int(a.color[channel])))
        }
        out.normal = GeometryMath.normalize(a.normal + amount * (b.normal - a.normal)).vector
        return out
    }
}

/// A grid of vertices, row by row (`mesh_t`), with the original column and row each came from
/// (`originalWidths` and `originalHeights`, globals in q3map).
struct Mesh: Equatable, Sendable {
    /// The largest grid subdivision makes on an axis (`MAX_EXPANDED_AXIS`).
    static let maximumExpandedAxis = 128

    /// The columns.
    var width: Int

    /// The rows.
    var height: Int

    /// The vertices, `verts[row * width + column]`.
    var verts: [DrawVertex]

    /// For each column, the column of the mesh subdivision started from.
    var originalWidths: [Int] = Array(0..<Mesh.maximumExpandedAxis)

    /// For each row, the row of the mesh subdivision started from.
    var originalHeights: [Int] = Array(0..<Mesh.maximumExpandedAxis)

    /// The vertex at a column and row.
    ///
    /// - Parameters:
    ///   - column: The column.
    ///   - row: The row.
    subscript(column: Int, row: Int) -> DrawVertex {
        get { verts[row * width + column] }
        set { verts[row * width + column] = newValue }
    }

    /// The mesh with rows and columns swapped (`TransposeMesh`).
    var transposed: Mesh {
        var out = Mesh(width: height, height: width, verts: verts)
        for row in 0..<height {
            for column in 0..<width { out.verts[column * height + row] = verts[row * width + column] }
        }
        return out
    }

    /// Reverses each row (`InvertMesh`).
    mutating func invert() {
        for row in 0..<height {
            for column in 0..<(width / 2) {
                verts.swapAt(row * width + column, row * width + width - 1 - column)
            }
        }
    }

    /// Moves the odd control points onto the curve (`PutMeshOnCurve`).
    ///
    /// Each point is worked out in `double` and stored once, as Ritual's x87 build does; rounding the two halves
    /// (`prev` and `next`) puts normals of the retail maps' patches off.
    mutating func putOnCurve() {
        for column in 0..<width {
            for row in stride(from: 1, to: height, by: 2) {
                for axis in 0..<3 {
                    let here = Double(self[column, row].xyz[axis])
                    let previous = (here + Double(self[column, row + 1].xyz[axis])) * 0.5
                    let next = (here + Double(self[column, row - 1].xyz[axis])) * 0.5
                    self[column, row].xyz[axis] = Float((previous + next) * 0.5)
                }
            }
        }
        for row in 0..<height {
            for column in stride(from: 1, to: width, by: 2) {
                for axis in 0..<3 {
                    let here = Double(self[column, row].xyz[axis])
                    let previous = (here + Double(self[column + 1, row].xyz[axis])) * 0.5
                    let next = (here + Double(self[column - 1, row].xyz[axis])) * 0.5
                    self[column, row].xyz[axis] = Float((previous + next) * 0.5)
                }
            }
        }
    }

    /// The point on the line from `start` to `end` nearest `point` (`ProjectPointOntoVector`).
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - start: The line's start.
    ///   - end: The line's end.
    /// - Returns: The projection.
    static func project(_ point: Vec3, start: Vec3, end: Vec3) -> Vec3 {
        let direction = GeometryMath.normalize(end - start).vector
        return GeometryMath.multiplyAdd(start, Double(GeometryMath.dot(point - start, direction)), direction)
    }
}
