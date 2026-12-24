// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: FindPoint, FindEdge and SetupVertexSelection, id's q3radiant/VERTSEL.CPP
public import RadiantMap
import simd

/// The corners and edges of a brush, to take hold of.
///
/// ```swift
/// if let corners = BrushCorners(brush, dialect: dialect) { drawHandles(at: corners.points) }
/// ```
public struct BrushCorners: Equatable, Sendable {
    /// How close two corners of neighbouring walls must be to count as one, in each direction (`FindPoint`).
    static let reach = 0.1

    /// An edge between two corners.
    public struct Edge: Hashable, Sendable {
        /// The position of one corner in ``BrushCorners/points``, the smaller one.
        public let first: Int

        /// The position of the other corner.
        public let second: Int
    }

    /// The corners.
    public let points: [MapPoint]

    /// The edges, each of them once.
    public let edges: [Edge]

    /// The walls: each one's position in the brush, and its corners, counterclockwise when seen from outside.
    let walls: [(index: Int, corners: [Int])]

    /// Finds the corners of a brush, or returns `nil` for one whose sides can't be worked out.
    ///
    /// - Parameters:
    ///   - brush: The brush.
    ///   - dialect: How the map's game reads the numbers.
    public init?(_ brush: MapDocument.Brush, dialect: MapDialect) {
        let shape = BrushShape(brush, dialect: dialect)
        // A compiler that rounds the distance of a wall moves its corners a little: far, where it meets another wall
        // at a flat angle. With the corners as the file has them they don't drift with each change.
        let exact = dialect.snapsPlanes ? BrushShape(brush, dialect: dialect.exact) : shape
        self.init(shape, known: exact.faces.flatMap(\.corners))
    }

    /// Finds the corners of a shape, or returns `nil` for one that encloses nothing.
    ///
    /// - Parameters:
    ///   - shape: The shape.
    ///   - known: The corners the brush has before a compiler rounds its walls.
    init?(_ shape: BrushShape, known: [MapPoint]) {
        guard shape.problem == nil else { return nil }
        var points: [MapPoint] = []
        var walls: [(index: Int, corners: [Int])] = []
        var (edges, found) = ([Edge](), Set<Edge>())
        for face in shape.faces {
            var corners = face.corners.map { corner in
                Self.position(of: Self.known(corner, among: known, on: shape) ?? corner, in: &points)
            }
            corners = corners.indices.filter { corners[$0] != corners[($0 + 1) % corners.count] }.map { corners[$0] }
            guard corners.count >= 3 else { continue }
            walls.append((face.index, corners))
            for (corner, next) in zip(corners, corners.dropFirst() + corners.prefix(1)) {
                let edge = Edge(first: min(corner, next), second: max(corner, next))
                if found.insert(edge).inserted { edges.append(edge) }
            }
        }
        self.points = points
        self.edges = edges
        self.walls = walls
    }

    /// Finds a corner as the file has it.
    ///
    /// - Parameters:
    ///   - corner: The corner as the compiler has it.
    ///   - known: The corners the brush has before the compiler rounds its walls.
    ///   - shape: The shape.
    /// - Returns: The closest known corner, when it lies on every wall that meets at the corner.
    private static func known(_ corner: MapPoint, among known: [MapPoint], on shape: BrushShape) -> MapPoint? {
        guard let closest = known.min(by: { ($0 - corner).length < ($1 - corner).length }),
            (closest - corner).length < 0.75
        else { return nil }
        let isOnWalls = shape.faces.allSatisfy { face in
            abs(face.plane.height(of: corner)) > FacePlane.distanceEpsilon
                || abs(face.plane.height(of: closest)) < FacePlane.distanceEpsilon * 2
        }
        return isOnWalls ? closest : nil
    }

    /// Returns the position of a corner among those found, and adds it when it is new.
    ///
    /// - Parameters:
    ///   - corner: The corner.
    ///   - points: The corners found.
    /// - Returns: The position.
    static func position(of corner: MapPoint, in points: inout [MapPoint]) -> Int {
        if let known = points.firstIndex(where: { all(abs($0 - corner) .<= MapPoint(repeating: reach)) }) {
            return known
        }
        points.append(settled(corner))
        return points.count - 1
    }

    /// Returns a corner without the noise of the planes it was worked out from.
    ///
    /// A corner that was put on a whole number would otherwise drift a little with each change.
    ///
    /// - Parameter corner: The corner.
    /// - Returns: The corner, with each coordinate whole that is within a thousandth of it.
    private static func settled(_ corner: MapPoint) -> MapPoint {
        let whole = corner.rounded(.toNearestOrAwayFromZero) + 0
        return corner.replacing(with: whole, where: abs(corner - whole) .< MapPoint(repeating: 0.001))
    }

    /// Returns `true` if two brushes have the same corners, edges and walls; otherwise, `false`.
    ///
    /// - Parameters:
    ///   - first: The corners of one brush.
    ///   - second: The corners of another.
    /// - Returns: `true` if they are equal.
    public static func == (first: BrushCorners, second: BrushCorners) -> Bool {
        first.points == second.points && first.edges == second.edges
            && first.walls.elementsEqual(second.walls) { $0.index == $1.index && $0.corners == $1.corners }
    }
}
