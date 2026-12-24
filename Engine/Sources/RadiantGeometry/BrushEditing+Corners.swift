// SPDX-License-Identifier: GPL-2.0-or-later
//
// Replaces: SelectVertexByRay and Brush_MoveVertex, id's q3radiant/VERTSEL.CPP and Brush.cpp, which move the points of
// planes and split walls in place
public import RadiantMap

/// A brush after some of its corners were moved.
public struct CornerChange: Sendable {
    /// The new brush.
    public let brush: MapDocument.Brush

    /// The positions of the walls whose locked texture slid, as the map's format can't hold it.
    public let slidingWalls: [Int]
}

extension MapDocument.Brush {
    /// How far a corner of a finished brush may be from where it was put.
    private static let farthest = 0.1

    /// The same in a game that reads whole numbers, for a corner that is put between them.
    private static let farthestWhole = 1.0

    /// Returns the brush after a move of some of its corners.
    ///
    /// The new brush is the convex solid around the corners. Walls that still lie where they did keep their text. A
    /// wall whose corners no longer lie on one plane becomes several, each with its texture.
    ///
    /// - Parameters:
    ///   - moved: The positions of the corners that move.
    ///   - corners: The brush's corners.
    ///   - offset: How far they move.
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: `true` to turn a texture with its wall.
    /// - Returns: The change, or `nil` when a corner would end inside the brush, or it would enclose nothing.
    public func movingCorners(
        _ moved: Set<Int>, of corners: BrushCorners, by offset: MapPoint, dialect: MapDialect, locksTextures: Bool
    ) -> CornerChange? {
        movingCorners(
            moved, of: corners, by: offset, dialect: dialect, locksTextures: locksTextures, keepsWalls: true)
    }

    /// Returns the brush after a move of some of its corners.
    ///
    /// - Parameters:
    ///   - moved: The positions of the corners that move.
    ///   - corners: The brush's corners.
    ///   - offset: How far they move.
    ///   - dialect: How the map's game reads the numbers.
    ///   - locksTextures: `true` to turn a texture with its wall.
    ///   - keepsWalls: `true` to keep the points of walls that stay or only move; `false` to make every wall from its
    ///     corners, which only a test asks for.
    /// - Returns: The change, or `nil` when it isn't possible.
    func movingCorners(
        _ moved: Set<Int>, of corners: BrushCorners, by offset: MapPoint, dialect: MapDialect, locksTextures: Bool,
        keepsWalls: Bool
    ) -> CornerChange? {
        guard offset.x.isFinite, offset.y.isFinite, offset.z.isFinite else { return nil }
        let goals = corners.points.indices.map { index in
            moved.contains(index) ? (corners.points[index] + offset).tidied() : corners.points[index]
        }
        var points: [MapPoint] = []
        let places = goals.map { BrushCorners.position(of: $0, in: &points) }
        let old = corners.walls.map { wall in
            CornerWall(index: wall.index, before: wall.corners, moved: moved, corners: corners, places: places)
        }
        let known = old.filter { $0.staysFlat(points) }
        guard
            let hull = ConvexHull.walls(around: points, known: known.map(\.after))
                ?? ConvexHull.walls(around: points)
        else { return nil }
        var parts: [Part] = hull.map { wall in
            let source = CornerWall.source(of: wall, among: old, points: points)
            return Part(source: source, corners: wall)
        }
        guard parts.allSatisfy({ !$0.source.isTurnedOver(in: $0.corners, points) }) else { return nil }
        parts.sort { ($0.source.index, $0.corners.min() ?? 0) < ($1.source.index, $1.corners.min() ?? 0) }
        let builder = CornerWallBuilder(
            corners: corners, places: places, points: points, offset: keepsWalls ? offset : nil, dialect: dialect,
            locksTextures: locksTextures)
        var brush = self
        var sliding: [Int] = []
        brush.faces = []
        for part in parts {
            guard let made = builder.face(faces[part.source.index], from: part.source, corners: part.corners) else {
                return nil
            }
            if made.slides { sliding.append(brush.faces.count) }
            brush.faces.append(made.face)
        }
        let shape = BrushShape(brush, dialect: dialect)
        guard Self.isRight(shape, points: points, hull: hull, dialect: dialect) else { return nil }
        // A wall that is a sliver can end behind the others.
        brush.faces = shape.faces.map { brush.faces[$0.index] }
        sliding = shape.faces.indices.filter { sliding.contains(shape.faces[$0].index) }
        return CornerChange(brush: brush, slidingWalls: sliding)
    }

    /// A wall of the new brush.
    private struct Part {
        /// The wall it comes from.
        let source: CornerWall

        /// The positions of its corners.
        let corners: [Int]
    }

    /// Returns `true` if a finished brush is the solid around its corners; otherwise, `false`.
    ///
    /// The corners themselves aren't compared. Where two walls are almost parallel, a corner goes far along the edge
    /// between them although neither wall moved.
    ///
    /// - Parameters:
    ///   - shape: The brush's shape.
    ///   - points: The corners' places. One can lie in the middle of a wall or an edge, and is then no corner.
    ///   - hull: The walls around them.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: `true` if the brush is right.
    private static func isRight(
        _ shape: BrushShape, points: [MapPoint], hull: [[Int]], dialect: MapDialect
    ) -> Bool {
        guard shape.problem == nil else { return false }
        let limit = dialect.hasWholePoints && !points.allSatisfy(\.isWhole) ? farthestWhole : farthest
        let walls = hull.compactMap { wall in
            ConvexHull.normal(of: wall.map { points[$0] }).map { (point: points[wall[0]], normal: $0) }
        }
        let isInside = shape.faces.lazy.flatMap(\.corners).allSatisfy { corner in
            walls.allSatisfy { (corner - $0.point).dot($0.normal) <= limit }
        }
        return isInside
            && points.allSatisfy { point in
                abs(shape.faces.map { $0.plane.height(of: point) }.max() ?? .infinity) <= limit
            }
    }
}

/// A wall of a brush whose corners move.
struct CornerWall {
    /// The wall's position in the brush.
    let index: Int

    /// The positions of its corners in the brush before.
    let before: [Int]

    /// The positions of its corners among the new places, without those that fell together.
    let after: [Int]

    /// The direction it faced.
    let normal: SIMD3<Double>

    /// Whether none of its corners moves.
    let isStill: Bool

    /// Whether all of its corners move, and so the wall as a whole.
    let isCarried: Bool

    /// Works out where a wall's corners go.
    ///
    /// - Parameters:
    ///   - index: The wall's position in the brush.
    ///   - before: The positions of its corners.
    ///   - moved: The corners that move.
    ///   - corners: The brush's corners.
    ///   - places: The position of each corner among the new places.
    init(index: Int, before: [Int], moved: Set<Int>, corners: BrushCorners, places: [Int]) {
        self.index = index
        self.before = before
        let new = before.map { places[$0] }
        after = new.indices.filter { new[$0] != new[($0 + 1) % new.count] }.map { new[$0] }
        normal = ConvexHull.normal(of: before.map { corners.points[$0] }) ?? .zero
        isStill = moved.isDisjoint(with: before)
        isCarried = moved.isSuperset(of: before)
    }

    /// Returns `true` if the wall is still one flat wall with the same corners; otherwise, `false`.
    ///
    /// - Parameter points: The new places.
    /// - Returns: `true` if its corners lie on a plane, and go around it once.
    func staysFlat(_ points: [MapPoint]) -> Bool {
        guard after.count >= 3, Set(after).count == after.count else { return false }
        if isStill { return true }
        let places = after.map { points[$0] }
        guard let normal = ConvexHull.normal(of: places) else { return false }
        let heights = places.map { ($0 - places[0]).dot(normal) }
        guard heights.allSatisfy({ abs($0) <= ConvexHull.tolerance }) else { return false }
        return places.indices.allSatisfy { index in
            let (next, last) = (places[(index + 1) % places.count], places[(index + 2) % places.count])
            return (next - places[index]).cross(last - next).dot(normal) > 0
        }
    }

    /// Returns `true` if a new wall shows the back of this one, as when a brush is pushed through itself; otherwise,
    /// `false`.
    ///
    /// - Parameters:
    ///   - corners: The new wall's corners.
    ///   - points: The new places.
    /// - Returns: `true` if the corners they share go around the other way.
    func isTurnedOver(in corners: [Int], _ points: [MapPoint]) -> Bool {
        let shared = after.filter(corners.contains)
        guard let old = ConvexHull.normal(of: shared.map { points[$0] }),
            let new = ConvexHull.normal(of: corners.map { points[$0] })
        else { return false }
        return old.dot(new) < 0
    }

    /// Finds the wall that a new wall comes from: the one it shares the most corners with, and then the one that faced
    /// most the same way.
    ///
    /// - Parameters:
    ///   - corners: The new wall's corners.
    ///   - walls: The walls before. There is at least one.
    ///   - points: The new places.
    /// - Returns: The wall.
    static func source(of corners: [Int], among walls: [CornerWall], points: [MapPoint]) -> CornerWall {
        let normal = ConvexHull.normal(of: corners.map { points[$0] }) ?? .zero
        var best = (wall: walls[0], shared: -1, facing: -2.0)
        for wall in walls {
            let shared = wall.after.count { corners.contains($0) }
            let facing = wall.normal.dot(normal)
            if shared > best.shared || (shared == best.shared && facing > best.facing + 1e-9) {
                best = (wall, shared, facing)
            }
        }
        return best.wall
    }
}
