// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: SetupVertexSelection, id's q3radiant/VERTSEL.CPP
public import RadiantGeometry
public import RadiantMap
import simd

/// A corner of the selected brushes, or an edge, to take hold of.
///
/// Brushes that meet at a corner share its handle.
public struct CornerHandle: Hashable, Sendable {
    /// The corner, or one end of the edge.
    public let first: MapPoint

    /// The other end of the edge, or `nil` for a corner.
    public let second: MapPoint?

    /// Where the handle is: on the corner, or in the middle of the edge.
    public var place: MapPoint { second.map { (first + $0) / 2 } ?? first }

    /// Returns the handle after a move.
    ///
    /// - Parameter offset: How far.
    /// - Returns: The handle.
    func moved(by offset: MapPoint) -> CornerHandle {
        CornerHandle(first: first + offset, second: second.map { $0 + offset })
    }

    /// The points that move with the handle.
    var points: [MapPoint] { [first] + [second].compactMap(\.self) }
}

/// What the corners of a selection were worked out for.
struct CornerKey: Equatable {
    /// The map's version.
    let version: Int

    /// What is selected.
    let selection: Set<MapDocument.ObjectID>

    /// Whether the handles are those of edges.
    let isEdges: Bool
}

/// The corners of the selected brushes.
struct SelectedCorners {
    /// A brush with its corners.
    struct Part {
        /// The brush.
        let brush: MapDocument.Brush

        /// Its corners.
        let corners: BrushCorners

        /// The position in ``SelectedCorners/places`` of each corner.
        let places: [Int]
    }

    /// A curve with its points.
    struct Curve {
        /// The curve.
        let patch: MapDocument.Patch

        /// The position in ``SelectedCorners/places`` of each control point, column by column.
        let places: [[Int]]
    }

    /// The brushes whose shape can be worked out.
    let parts: [Part]

    /// The curves, whose control points can be moved as corners.
    let curves: [Curve]

    /// The places of all corners, each of them once.
    let places: PlaceIndex

    /// The handles.
    let handles: [CornerHandle]

    /// The handles by the positions in ``places`` of their ends, the smaller one first, and −1 for a corner's second.
    private let handleOfEnds: [SIMD2<Int>: CornerHandle]

    /// Works out the corners of some brushes and the points of some curves.
    ///
    /// - Parameters:
    ///   - brushes: The brushes.
    ///   - patches: The curves, which have no edges to take hold of.
    ///   - dialect: How the map's game reads the numbers.
    ///   - isEdges: Whether the handles are those of edges.
    init(
        of brushes: [MapDocument.Brush], and patches: [MapDocument.Patch] = [], dialect: MapDialect, isEdges: Bool
    ) {
        var (index, parts) = (PlaceIndex(), [Part]())
        var edges: Set<SIMD2<Int>> = []
        var ordered: [SIMD2<Int>] = []
        for brush in brushes {
            guard let corners = BrushCorners(brush, dialect: dialect) else { continue }
            let places = corners.points.map { index.insert($0) }
            parts.append(Part(brush: brush, corners: corners, places: places))
            guard isEdges else { continue }
            for edge in corners.edges {
                let ends = SIMD2(places[edge.first], places[edge.second])
                let sorted = SIMD2(ends.min(), ends.max())
                if edges.insert(sorted).inserted { ordered.append(sorted) }
            }
        }
        curves =
            isEdges
            ? []
            : patches.map { patch in
                Curve(patch: patch, places: patch.shape.columns.map { $0.map { index.insert($0.position) } })
            }
        let points = index.points
        self.parts = parts
        places = index
        if !isEdges { ordered = points.indices.map { SIMD2($0, -1) } }
        handles = ordered.map { CornerHandle(first: points[$0.x], second: isEdges ? points[$0.y] : nil) }
        handleOfEnds = Dictionary(uniqueKeysWithValues: zip(ordered, handles))
    }

    /// Returns the lines between the points of the curves, along their columns and their rows.
    ///
    /// - Parameters:
    ///   - moving: The positions in ``places`` of points that have moved.
    ///   - offset: How far they have.
    /// - Returns: The points of each line.
    func nets(moving: Set<Int> = [], by offset: MapPoint = .zero) -> [[MapPoint]] {
        curves.flatMap { curve in
            let points = zip(curve.patch.shape.columns, curve.places).map { column, places in
                zip(column, places).map { moving.contains($1) ? $0.position + offset : $0.position }
            }
            return points + (0..<curve.patch.shape.height).map { row in points.map { $0[row] } }
        }
    }

    /// Finds those of some handles that these brushes have.
    ///
    /// - Parameter chosen: The handles, whose places may be a little off.
    /// - Returns: The handles as they are here.
    func matching(_ chosen: Set<CornerHandle>) -> Set<CornerHandle> {
        Set(
            chosen.compactMap { handle in
                guard let first = places.position(of: handle.first) else { return nil }
                guard let end = handle.second else { return handleOfEnds[SIMD2(first, -1)] }
                guard let second = places.position(of: end) else { return nil }
                return handleOfEnds[SIMD2(min(first, second), max(first, second))]
            })
    }
}

/// Points in the map, found by their place.
struct PlaceIndex {
    /// How far apart two points can be and still count as one, along each axis.
    static let reach = 0.1

    /// The points.
    private(set) var points: [MapPoint] = []

    /// The positions of the points in each cube of one unit.
    ///
    /// The cubes lie around the whole numbers, where most corners are.
    private var cubes: [SIMD3<Int>: [Int]] = [:]

    /// Finds a point.
    ///
    /// - Parameter point: Its place.
    /// - Returns: The position of the point there, or `nil`.
    func position(of point: MapPoint) -> Int? {
        let (low, high) = (Self.cube(point - Self.reach), Self.cube(point + Self.reach))
        for x in low.x...high.x {
            for y in low.y...high.y {
                for z in low.z...high.z {
                    for index in cubes[SIMD3(x, y, z)] ?? []
                    where all(abs(points[index] - point) .<= MapPoint(repeating: Self.reach)) { return index }
                }
            }
        }
        return nil
    }

    /// Adds a point, unless there is one at its place.
    ///
    /// - Parameter point: The point.
    /// - Returns: Its position.
    mutating func insert(_ point: MapPoint) -> Int {
        if let known = position(of: point) { return known }
        points.append(point)
        cubes[Self.cube(point), default: []].append(points.count - 1)
        return points.count - 1
    }

    /// Returns the cube that a point is in.
    ///
    /// - Parameter point: The point.
    /// - Returns: The cube's middle.
    private static func cube(_ point: MapPoint) -> SIMD3<Int> {
        // Farther out the numbers have no room for a fraction, and one cube for all is enough.
        let farthest = MapPoint(repeating: 1e15)
        let middle = point.rounded(.toNearestOrAwayFromZero).clamped(lowerBound: -farthest, upperBound: farthest)
        return SIMD3(Int(middle.x), Int(middle.y), Int(middle.z))
    }
}
