// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SubdivideMesh, PutMeshOnCurve, RemoveLinearMeshColumnsRows and MakeMeshNormals, id's q3map/mesh.c; PutPointsOnCurve, id's
// renderer/tr_curve.c, which moves the texture too
public import RadiantMap

/// A patch as triangles that follow its curve.
///
/// The compiler's own way of dividing a curve is used, so a patch looks here as its light is worked out.
public struct PatchShape: Equatable, Sendable {
    /// A point of the surface.
    public struct Vertex: Equatable, Sendable {
        /// The position.
        public var position: MapPoint

        /// The place on the texture: 0 to 1 across it, and more where it repeats.
        public var textureCoordinate: SIMD2<Double>

        /// The direction the surface looks in.
        public var normal = MapPoint.zero

        /// Returns the point halfway to another (`LerpDrawVert`).
        ///
        /// - Parameter other: The other point.
        /// - Returns: The point between them.
        func middle(to other: Vertex) -> Vertex {
            Vertex(
                position: (position + other.position) / 2,
                textureCoordinate: (textureCoordinate + other.textureCoordinate) / 2)
        }
    }

    /// The largest number of points along a side (`MAX_EXPANDED_AXIS`).
    private static let largestSide = 128

    /// The number of points in a row.
    public private(set) var width: Int

    /// The number of rows.
    public private(set) var height: Int

    /// The points, row by row.
    public private(set) var vertices: [Vertex]

    /// The box around the surface.
    public private(set) var box: MapBox

    /// Works out a patch's surface.
    ///
    /// - Parameters:
    ///   - patch: The patch. One whose grid isn't complete or isn't odd both ways gets no surface.
    ///   - tolerance: The farthest the triangles may be from the curve, in the map's units.
    public init(_ patch: MapPatch, tolerance: Double = 2) {
        width = patch.width
        height = patch.height
        vertices = []
        box = .empty
        vertices.reserveCapacity(max(0, width * height))
        for row in 0..<max(0, height) {
            for column in 0..<max(0, width) {
                guard let vertex = patch.vertex(row: row, column: column) else { continue }
                vertices.append(Vertex(position: vertex.position, textureCoordinate: vertex.textureCoordinate))
            }
        }
        let isGrid = width >= 3 && height >= 3 && width % 2 == 1 && height % 2 == 1
        guard isGrid, vertices.count == width * height else {
            (width, height, vertices) = (0, 0, [])
            return
        }
        divideRows(tolerance: tolerance)
        transpose()
        divideRows(tolerance: tolerance)
        transpose()
        putOnCurve()
        dropStraightColumns()
        transpose()
        dropStraightColumns()
        transpose()
        setNormals()
        box = MapBox(containing: vertices.lazy.map(\.position))
    }

    /// The triangles, three positions in ``vertices`` each, counterclockwise when seen from the front.
    public var triangles: [Int] {
        var result: [Int] = []
        result.reserveCapacity(max(0, width - 1) * max(0, height - 1) * 6)
        for row in 0..<max(0, height - 1) {
            for column in 0..<max(0, width - 1) {
                let corner = row * width + column
                result += [corner, corner + 1, corner + width, corner + 1, corner + width + 1, corner + width]
            }
        }
        return result
    }

    /// Swaps rows and columns (`TransposeMesh`).
    private mutating func transpose() {
        var turned: [Vertex] = []
        turned.reserveCapacity(vertices.count)
        for column in 0..<width {
            for row in 0..<height { turned.append(vertices[row * width + column]) }
        }
        vertices = turned
        swap(&width, &height)
    }

    /// Splits each span of three columns until its curve is close enough to straight (`SubdivideMesh`).
    ///
    /// - Parameter tolerance: The farthest a curve may be from its control point.
    private mutating func divideRows(tolerance: Double) {
        var column = 0
        while column + 2 < width {
            guard isCurved(column: column, tolerance: tolerance) else {
                column += 2
                continue
            }
            guard width + 2 < Self.largestSide else { return }
            split(column: column)
        }
    }

    /// Returns `true` if a span's control points are far from its curve in some row; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - column: The span's first column.
    ///   - tolerance: The farthest they may be.
    /// - Returns: `true` if the span needs splitting.
    private func isCurved(column: Int, tolerance: Double) -> Bool {
        (0..<height).contains { row in
            let start = row * width + column
            let control = vertices[start + 1].position
            let middle = (vertices[start].position + control * 2 + vertices[start + 2].position) / 4
            return (control - middle).length > tolerance
        }
    }

    /// Replaces a span's three columns with five that make the same curve.
    ///
    /// - Parameter column: The span's first column.
    private mutating func split(column: Int) {
        var grown: [Vertex] = []
        grown.reserveCapacity((width + 2) * height)
        for row in 0..<height {
            let line = vertices[(row * width)..<((row + 1) * width)]
            let control = line[line.startIndex + column + 1]
            let before = line[line.startIndex + column].middle(to: control)
            let after = control.middle(to: line[line.startIndex + column + 2])
            grown += line.prefix(column + 1)
            grown += [before, before.middle(to: after), after]
            grown += line.dropFirst(column + 2)
        }
        vertices = grown
        width += 2
    }

    /// Moves the control points between the ends of each span onto the curve (`PutMeshOnCurve`).
    private mutating func putOnCurve() {
        for _ in 0..<2 {
            for row in 0..<height {
                for index in stride(from: row * width + 1, to: (row + 1) * width - 1, by: 2) {
                    let ends = (vertices[index - 1], vertices[index + 1])
                    vertices[index].position = (vertices[index].position * 2 + ends.0.position + ends.1.position) / 4
                    vertices[index].textureCoordinate =
                        (vertices[index].textureCoordinate * 2 + ends.0.textureCoordinate + ends.1.textureCoordinate)
                        / 4
                }
            }
            transpose()
        }
    }

    /// Drops the columns that lie on a straight line between their neighbours (`RemoveLinearMeshColumnsRows`).
    ///
    /// Unlike the compiler's, a column stays when the texture would slide without it.
    private mutating func dropStraightColumns() {
        var column = 1
        while column < width - 1 {
            let isStraight = (0..<height).allSatisfy { row in
                let index = row * width + column
                let (start, end) = (vertices[index - 1], vertices[index + 1])
                let line = end.position - start.position
                let length = line.dot(line)
                let part = length > 0 ? (vertices[index].position - start.position).dot(line) / length : 0
                let slide =
                    start.textureCoordinate + (end.textureCoordinate - start.textureCoordinate) * part
                    - vertices[index].textureCoordinate
                return (start.position + line * part - vertices[index].position).length < 0.1
                    && max(abs(slide.x), abs(slide.y)) < 0.002
            }
            guard isStraight else {
                column += 1
                continue
            }
            let (dropped, oldWidth) = (column, width)
            vertices = vertices.enumerated().filter { $0.offset % oldWidth != dropped }.map(\.element)
            width -= 1
        }
    }

    /// Sets each point's direction from the triangles around it, joining the edges of a closed surface.
    private mutating func setNormals() {
        var sums = [MapPoint](repeating: .zero, count: vertices.count)
        let triangles = triangles
        for start in stride(from: 0, to: triangles.count, by: 3) {
            let corners = (triangles[start], triangles[start + 1], triangles[start + 2])
            let first = vertices[corners.1].position - vertices[corners.0].position
            let normal = first.cross(vertices[corners.2].position - vertices[corners.0].position)
            for corner in [corners.0, corners.1, corners.2] { sums[corner] += normal }
        }
        for row in 0..<height { Self.join(&sums, vertices, row * width, row * width + width - 1) }
        for column in 0..<width { Self.join(&sums, vertices, column, (height - 1) * width + column) }
        for index in vertices.indices { vertices[index].normal = sums[index].unit ?? MapPoint(0, 0, 1) }
    }

    /// Gives two points of a seam the same direction when they lie at the same place.
    ///
    /// - Parameters:
    ///   - sums: The directions.
    ///   - vertices: The points.
    ///   - first: One point's position in the list.
    ///   - second: The other's.
    private static func join(_ sums: inout [MapPoint], _ vertices: [Vertex], _ first: Int, _ second: Int) {
        guard (vertices[first].position - vertices[second].position).length < 1 else { return }
        let sum = sums[first] + sums[second]
        sums[first] = sum
        sums[second] = sum
    }
}
