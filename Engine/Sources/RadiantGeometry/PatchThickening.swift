// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Patch_Thicken and Patch_MeshNormals, id's q3radiant/PMESH.CPP. Ours move the points until the wall is as thick
// as asked at folds too, and put no wall across a seam
public import RadiantMap

extension MapPatch {
    /// Makes the back of a wall whose front is this curve, and what closes its edges.
    ///
    /// ```swift
    /// let inside = try pipe.thickened(by: 8, closesEdges: true)
    /// ```
    ///
    /// - Parameters:
    ///   - thickness: How thick the wall is, in the map's units.
    ///   - closesEdges: Whether the edges between front and back are closed. An edge that is one point or meets the
    ///     opposite one, as in a pipe, has nothing to close.
    /// - Returns: The back, with the picture of the front, and then the edges, whose texture coordinates are all 0.
    /// - Throws: ``CombiningProblem/wallsTooThin`` without a thickness above 0, and ``CombiningProblem/wallsTooThick``
    ///   when the curve bends too much for so thick a wall. ``CombiningProblem/brokenPatch`` when it hasn't
    ///   ``hasProperSize``.
    public func thickened(by thickness: Double, closesEdges: Bool) throws(CombiningProblem) -> [MapPatch] {
        guard hasProperSize else { throw .brokenPatch }
        guard thickness > 0, thickness.isFinite else { throw .wallsTooThin }
        var back = self
        for (column, moves) in moves(by: -thickness).enumerated() {
            for (row, move) in moves.enumerated() {
                back.columns[column][row].position = (columns[column][row].position + move).tidied()
            }
        }
        guard !isTurnedOver(in: back) else { throw .wallsTooThick }
        let edges = closesEdges ? edges(to: back) + transposed().edges(to: back.transposed()) : []
        return [back.turnedInsideOut()] + edges
    }

    /// Lays out the walls at the first and the last row.
    ///
    /// - Parameter back: The wall's back, with its points in the order of the front's.
    /// - Returns: A curve for each of the two rows that needs one.
    private func edges(to back: MapPatch) -> [MapPatch] {
        let rows = [0, height - 1].map { row in
            (columns.map { $0[row].position }, back.columns.map { $0[row].position })
        }
        guard !Self.meet(rows[0].0, rows[1].0) else { return [] }
        return rows.enumerated().compactMap { index, row in
            let (near, far) = row
            guard !Self.meet(near, [MapPoint](repeating: near[0], count: near.count)) else { return nil }
            return replacingPoints(Self.strip(from: near, to: far, isLast: index == 1))
        }
    }

    /// Returns `true` if two edges lie on each other; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - first: The points of one edge.
    ///   - second: Those of the other.
    /// - Returns: `true` if each point is where the other edge's is.
    private static func meet(_ first: [MapPoint], _ second: [MapPoint]) -> Bool {
        zip(first, second).allSatisfy { ($0 - $1).length < 0.1 }
    }

    // MARK: Moving the points

    /// Works out how the points move when every part of the control grid moves the way it faces.
    ///
    /// - Parameter distance: How far each part moves. It is below 0 for a move backward.
    /// - Returns: The moves, column by column.
    private func moves(by distance: Double) -> [[MapPoint]] {
        var places: [MapPoint] = []
        var directions: [[MapPoint]] = []
        // Points at one place move together: those of a seam, and those of a cone's tip.
        let groups = positions.map { column in
            column.map { point in
                let group = BrushCorners.position(of: point, in: &places)
                if group == directions.count { directions.append([]) }
                return group
            }
        }
        for column in 1..<width {
            for row in 1..<height {
                let corners = [(column - 1, row - 1), (column, row - 1), (column, row), (column - 1, row)]
                let points = corners.map { columns[$0.0][$0.1].position }
                let whole = (points[2] - points[0]).cross(points[3] - points[1]).unit
                for (index, corner) in corners.enumerated() {
                    let (next, last) = (points[(index + 1) % 4], points[(index + 3) % 4])
                    let own = (next - points[index]).cross(last - points[index]).unit
                    guard let direction = own ?? whole else { continue }
                    let group = groups[corner.0][corner.1]
                    if !directions[group].contains(where: { $0.dot(direction) > 0.9999 }) {
                        directions[group].append(direction)
                    }
                }
            }
        }
        let moves = directions.map { Self.move(of: $0) * distance }
        return groups.map { $0.map { moves[$0] } }
    }

    /// Returns the move that takes a corner one unit along each direction that meets in it.
    ///
    /// - Parameter directions: The directions, each one unit long.
    /// - Returns: The move, which is longer the sharper the corner is, but at most four units long.
    private static func move(of directions: [MapPoint]) -> MapPoint {
        guard let first = directions.first else { return .zero }
        guard let middle = directions.reduce(.zero, +).unit else { return first }
        let part = directions.reduce(0) { $0 + $1.dot(middle) } / Double(directions.count)
        return middle / max(part, 0.25)
    }

    /// Returns `true` if a part of the control grid faces the other way after its points moved; otherwise, `false`.
    ///
    /// - Parameter other: The curve with the moved points.
    /// - Returns: `true` if there was no room for the move.
    private func isTurnedOver(in other: MapPatch) -> Bool {
        (1..<width).contains { column in
            (1..<height).contains { row in
                let (old, new) = (square(column, row), other.square(column, row))
                return old.length > 1e-6 && old.dot(new) <= 1e-6
            }
        }
    }

    /// Returns a square of the control grid as a vector that points where it faces.
    ///
    /// - Parameters:
    ///   - column: The column on its right.
    ///   - row: The row above it.
    /// - Returns: The vector, which is twice as long as the square is large.
    private func square(_ column: Int, _ row: Int) -> MapPoint {
        let (low, high) = (columns[column - 1][row - 1].position, columns[column][row].position)
        return (high - low).cross(columns[column - 1][row].position - columns[column][row - 1].position)
    }
}
