// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: edgeLine_t, originalEdge_t, InsertPointOnEdge, AddEdge, AddSurfaceEdges, ColinearEdge,
// AddPatchEdges and FixTJunctions, id's q3map/tjunction.c, and MakeNormalVectors, id's common/mathlib.c

/// Adds the vertices that close t-junction cracks between an entity's faces (`FixTJunctions`).
struct TJunctionFixer {
    /// How close two points on a line count as one (`LINE_POSITION_EPSILON`).
    static let linePositionEpsilon: Float = 0.25

    /// How far a point may be from a line and lie on it (`POINT_ON_LINE_EPSILON`).
    static let pointOnLineEpsilon: Float = 0.25

    /// A line that edges lie along, with the points on it (`edgeLine_t`).
    struct EdgeLine {
        /// Two planes through the line.
        var normals: (Vec3, Vec3)

        /// The planes' distances.
        var distances: (Float, Float)

        /// A point on the line.
        var origin: Vec3

        /// The line's direction.
        var direction: Vec3

        /// The points on the line by distance along it, with that distance (`edgePoint_t`).
        var points: [(intercept: Float, xyz: Vec3)] = []
    }

    /// What ``add(_:_:nonAxial:)`` returns for an edge left for later.
    static let deferredEdge = -2

    /// A non-axial edge left until every axial line is in (`originalEdge_t`).
    struct Deferred {
        /// The edge's start.
        var start: Vec3
        /// The edge's end.
        var end: Vec3
        /// The face and vertex the edge starts at; nil for a patch border.
        var owner: (Int, Int)?
        /// The edge's length, as `AddEdge` measures it.
        var length: Float {
            GeometryMath.normalize(end - start).length
        }
    }

    /// The lines found so far.
    var lines: [EdgeLine] = []

    /// The axial lines by axis and the unit cells of their other two coordinates, for finding a line fast.
    var axialCells: [SIMD3<Int32>: [Int]] = [:]

    /// The lines that are not axial, by number.
    var otherLines: [Int] = []

    /// Fixes the t-junctions of an entity's surfaces (`FixTJunctions`).
    ///
    /// q3map sorts the non-axial edges by length with a comparison that never says "greater" (`EdgeCompare`),
    /// so their order is whatever the C runtime's `qsort` makes of it; ``CRTQuickSort`` gives the order of the
    /// runtime Ritual's compiler was built with.
    ///
    /// - Parameters:
    ///   - surfaces: The surfaces.
    ///   - shaders: The shaders.
    /// - Returns: The surfaces with vertices added.
    mutating func fix(_ surfaces: [DrawSurface], shaders: ShaderTable) -> [DrawSurface] {
        var result = surfaces
        var edgeLines: [[Int]] = Array(repeating: [], count: surfaces.count)
        var deferred: [Deferred] = []
        for index in surfaces.indices {
            let info = shaders[surfaces[index].shader]
            if case .patch(let width, let height) = surfaces[index].kind {
                addPatchEdges(surfaces[index].verts, width: width, height: height, deferred: &deferred)
            } else if !info.autosprite && !info.noTJunctions && !surfaces[index].isModel {
                let verts = surfaces[index].verts
                edgeLines[index] = verts.indices.map { vertex in
                    let end = verts[(vertex + 1) % verts.count].xyz
                    let line = add(verts[vertex].xyz, end, nonAxial: false)
                    if line == Self.deferredEdge {
                        deferred.append(Deferred(start: verts[vertex].xyz, end: end, owner: (index, vertex)))
                    }
                    return line == Self.deferredEdge ? -1 : line
                }
            }
        }
        CRTQuickSort.sort(&deferred) { first, second in first.length < second.length ? -1 : 0 }
        for edge in deferred {
            let line = add(edge.start, edge.end, nonAxial: true)
            if let (surface, vertex) = edge.owner { edgeLines[surface][vertex] = line }
        }
        for index in surfaces.indices where !surfaces[index].isPatch && !surfaces[index].isModel {
            let info = shaders[surfaces[index].shader]
            guard !info.autosprite && !info.noTJunctions, !surfaces[index].verts.isEmpty else { continue }
            (result[index].verts, result[index].junctionSlots) = fixSurface(
                surfaces[index].verts, edgeLines: edgeLines[index])
        }
        return result
    }

    /// Adds the border edges of a patch whose three control points are in line (`AddPatchEdges`).
    ///
    /// - Parameters:
    ///   - verts: The control points.
    ///   - width: The patch's width.
    ///   - height: The patch's height.
    ///   - deferred: The edges left until the axial ones are in.
    private mutating func addPatchEdges(_ verts: [DrawVertex], width: Int, height: Int, deferred: inout [Deferred]) {
        for column in stride(from: 0, to: width - 2, by: 2) {
            for row in [0, height - 1] {
                let start = row * width + column
                if Self.isColinear(verts[start].xyz, verts[start + 1].xyz, verts[start + 2].xyz) {
                    addOrDefer(verts[start].xyz, verts[start + 2].xyz, deferred: &deferred)
                }
            }
        }
        for row in stride(from: 0, to: height - 2, by: 2) {
            for column in [0, width - 1] {
                let start = row * width + column
                if Self.isColinear(verts[start].xyz, verts[start + width].xyz, verts[start + 2 * width].xyz) {
                    addOrDefer(verts[start].xyz, verts[start + 2 * width].xyz, deferred: &deferred)
                }
            }
        }
    }

    /// Whether the middle point is within a tenth of a unit of the line through the others (`ColinearEdge`).
    ///
    /// - Parameters:
    ///   - first: The first point.
    ///   - middle: The middle point.
    ///   - last: The last point.
    /// - Returns: Whether they are in line.
    static func isColinear(_ first: Vec3, _ middle: Vec3, _ last: Vec3) -> Bool {
        let midpoint = middle - first
        let (direction, length) = GeometryMath.normalize(last - first)
        guard length != 0 else { return false }
        let along = GeometryMath.dot(midpoint, direction)
        return GeometryMath.length(midpoint - direction * along) < 0.1
    }

    /// Two unit vectors at right angles to a direction and to each other (`MakeNormalVectors`).
    ///
    /// - Parameter forward: The direction.
    /// - Returns: The right and up vectors.
    static func normalVectors(_ forward: Vec3) -> (Vec3, Vec3) {
        var right = Vec3(forward.z, -forward.x, forward.y)
        let dot = GeometryMath.dot(right, forward)
        right = GeometryMath.multiplyAdd(right, -Double(dot), forward)
        right = GeometryMath.normalize(right).vector
        return (right, GeometryMath.cross(right, forward))
    }
}
