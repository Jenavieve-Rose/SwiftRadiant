// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantMap

/// The smallest convex solid around some points, as polygons of them.
///
/// Walls that are known to stay can be given. The others are found by turning a plane about each edge that has a wall
/// on one side only, until it meets a point.
struct ConvexHull {
    /// How far a point may be from a wall's plane and still lie on the wall.
    static let tolerance = 0.01

    /// A directed edge between two points, as the wall to its left goes along it.
    private struct Edge: Hashable {
        /// The point where it starts.
        let start: Int

        /// The point where it ends.
        let end: Int

        /// The same edge as the wall on its other side goes along it.
        var reversed: Edge { Edge(start: end, end: start) }
    }

    /// The points.
    private let points: [MapPoint]

    /// The polygons found so far.
    private var walls: [[Int]] = []

    /// The edges that a polygon goes along.
    private var edges: Set<Edge> = []

    /// Finds the polygons around some points.
    ///
    /// - Parameters:
    ///   - points: The points, no two of them in one place.
    ///   - known: Polygons that are part of the solid.
    /// - Returns: The positions of each polygon's corners, counterclockwise when seen from outside, the known ones first.
    ///   It is `nil` when the points enclose nothing, or a known polygon isn't on the outside.
    static func walls(around points: [MapPoint], known: [[Int]] = []) -> [[Int]]? {
        var hull = ConvexHull(points: points)
        for wall in known {
            guard hull.isOutside(wall), hull.add(wall) else { return nil }
        }
        if hull.walls.isEmpty {
            guard let first = hull.firstWall(), hull.add(first) else { return nil }
        }
        // A solid of n corners has at most 2n - 4 walls.
        while let open = hull.openEdge() {
            guard hull.walls.count < points.count * 2, let wall = hull.wall(along: open), hull.add(wall) else {
                return nil
            }
        }
        return hull.walls.count >= 4 ? hull.walls : nil
    }

    /// Starts without polygons.
    ///
    /// - Parameter points: The points.
    private init(points: [MapPoint]) { self.points = points }

    /// Adds a polygon.
    ///
    /// - Parameter wall: Its corners.
    /// - Returns: `false` if another one goes along one of its edges the same way, so that they can't both be right.
    private mutating func add(_ wall: [Int]) -> Bool {
        for edge in Self.edges(of: wall) where !edges.insert(edge).inserted { return false }
        walls.append(wall)
        return true
    }

    /// Returns the edges of a polygon.
    ///
    /// - Parameter wall: Its corners.
    /// - Returns: The edges in order.
    private static func edges(of wall: [Int]) -> [Edge] {
        wall.indices.map { Edge(start: wall[$0], end: wall[($0 + 1) % wall.count]) }
    }

    /// Returns an edge that has a wall on one side only, as the missing wall goes along it.
    private func openEdge() -> Edge? {
        for wall in walls.reversed() {
            for edge in Self.edges(of: wall) where !edges.contains(edge.reversed) { return edge.reversed }
        }
        return nil
    }

    /// Finds a wall to begin with.
    ///
    /// - Returns: Its corners, or `nil` when all points lie on one plane.
    private func firstWall() -> [Int]? {
        for first in points.indices {
            for second in points.indices.dropFirst(first + 1) {
                for third in points.indices.dropFirst(second + 1) {
                    for corners in [[first, second, third], [first, third, second]] {
                        guard let normal = normal(of: corners), isBehind(normal, through: first) else { continue }
                        if let wall = polygon(facing: normal, through: first), wall.count >= 3 { return wall }
                    }
                }
            }
        }
        return nil
    }

    /// Finds the wall that goes along an edge.
    ///
    /// - Parameter edge: The edge.
    /// - Returns: Its corners, or `nil` when there is no such wall with all points behind it.
    private func wall(along edge: Edge) -> [Int]? {
        guard let along = (points[edge.end] - points[edge.start]).unit else { return nil }
        var best: (corner: Int, normal: SIMD3<Double>)?
        for corner in points.indices where corner != edge.start && corner != edge.end {
            let side = points[corner] - points[edge.start]
            guard (side - along * side.dot(along)).length > Self.tolerance, let normal = along.cross(side).unit else {
                continue
            }
            guard let current = best else {
                best = (corner, normal)
                continue
            }
            if side.dot(current.normal) > 0 { best = (corner, normal) }
        }
        guard let best, isBehind(best.normal, through: edge.start) else { return nil }
        let triangle = [edge.start, edge.end, best.corner]
        guard let wall = polygon(facing: best.normal, through: edge.start), Self.edges(of: wall).contains(edge) else {
            return triangle
        }
        // A wall that has been found already means that this one is a sliver between it and its neighbour.
        return Self.edges(of: wall).contains { edges.contains($0) } ? triangle : wall
    }

    /// Returns the direction a polygon faces, one unit long.
    ///
    /// - Parameter corners: The polygon.
    /// - Returns: The direction, or `nil` when its corners lie on one line.
    private func normal(of corners: [Int]) -> SIMD3<Double>? { Self.normal(of: corners.map { points[$0] }) }

    /// Returns the direction a polygon faces, one unit long.
    ///
    /// - Parameter corners: The polygon's corners, counterclockwise when seen from the side it faces.
    /// - Returns: The direction, or `nil` when the corners lie on one line.
    static func normal(of corners: [MapPoint]) -> SIMD3<Double>? {
        guard let first = corners.first else { return nil }
        var sum = SIMD3<Double>.zero
        for (corner, next) in zip(corners.dropFirst(), corners.dropFirst(2)) {
            sum += (corner - first).cross(next - first)
        }
        return sum.length > 1e-6 ? sum.unit : nil
    }

    /// Returns `true` if no point is in front of a plane; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - normal: The direction the plane faces.
    ///   - corner: A point on it.
    /// - Returns: `true` if all points are on it or behind it.
    private func isBehind(_ normal: SIMD3<Double>, through corner: Int) -> Bool {
        let distance = points[corner].dot(normal)
        return points.allSatisfy { $0.dot(normal) - distance <= Self.tolerance }
    }

    /// Returns `true` if a known polygon can be part of the solid; otherwise, `false`.
    ///
    /// - Parameter wall: The polygon.
    /// - Returns: `true` if no point is in front of it.
    private func isOutside(_ wall: [Int]) -> Bool {
        guard let normal = normal(of: wall) else { return false }
        let distance = wall.map { points[$0].dot(normal) }.max() ?? 0
        return points.allSatisfy { $0.dot(normal) - distance <= Self.tolerance }
    }

    /// Returns the polygon around the points of a plane (Andrew's monotone chain).
    ///
    /// - Parameters:
    ///   - normal: The direction the plane faces.
    ///   - corner: A point on it.
    /// - Returns: Its corners, counterclockwise from the front, without those in the middle of an edge.
    private func polygon(facing normal: SIMD3<Double>, through corner: Int) -> [Int]? {
        let distance = points[corner].dot(normal)
        let rough: SIMD3<Double> = abs(normal.z) < 0.7 ? [0, 0, 1] : [1, 0, 0]
        guard let across = rough.cross(normal).unit else { return nil }
        let up = normal.cross(across)
        let flat = points.indices
            .filter { abs(points[$0].dot(normal) - distance) <= Self.tolerance }
            .map { (index: $0, place: SIMD2(points[$0].dot(across), points[$0].dot(up))) }
            .sorted { ($0.place.x, $0.place.y) < ($1.place.x, $1.place.y) }
        guard flat.count >= 3 else { return nil }
        let halves = [flat, flat.reversed()].map { half in
            var chain: [(index: Int, place: SIMD2<Double>)] = []
            for next in half {
                while chain.count > 1,
                    !Self.turnsLeft(chain[chain.count - 2].place, chain[chain.count - 1].place, next.place)
                {
                    chain.removeLast()
                }
                chain.append(next)
            }
            return chain.dropLast().map(\.index)
        }
        return halves[0] + halves[1]
    }

    /// Returns `true` if a way over three places turns left at the second by more than nothing; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - first: Where it starts.
    ///   - second: Where it turns.
    ///   - third: Where it ends.
    /// - Returns: `true` if the second place is to the right of the straight way.
    private static func turnsLeft(_ first: SIMD2<Double>, _ second: SIMD2<Double>, _ third: SIMD2<Double>) -> Bool {
        let (way, turn) = (third - first, second - first)
        return turn.x * way.y - turn.y * way.x > tolerance / 10 * (way * way).sum().squareRoot()
    }
}
