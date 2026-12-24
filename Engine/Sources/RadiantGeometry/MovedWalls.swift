// SPDX-License-Identifier: GPL-2.0-or-later
//
// For: SnapPlane, id's q3map/map.c, and ParseBrush, id's qutils/QBSP/MAP.C and bsp/qbsp3/map.c
public import RadiantMap

/// How a brush differs from what the game's compiler makes of it.
///
/// Most compilers straighten a wall that is almost along an axis. It turns about the map's origin then, so far from there
/// it moves by some units. The oldest ones drop the fractions of the points that say where a wall is.
///
/// ```swift
/// if let moved = brush.wallsMoved(byCompilerOf: document.dialect) {
///     print(moved.count, moved.distance)
///     brush = brush.asCompiled(by: document.dialect) ?? brush
/// }
/// ```
public struct MovedWalls: Equatable, Sendable {
    /// The least distance that counts, in the map's units.
    ///
    /// Smaller ones are lost when the compiler rounds the corners.
    public static let leastDistance = 0.125

    /// How many of the brush's walls move at least that far.
    public let count: Int

    /// How far the farthest corner moves, in the map's units.
    public let distance: Double
}

extension MapDocument.Brush {
    /// Returns how many walls the game's compiler will move, and how far.
    ///
    /// - Parameter dialect: How the map's game reads the numbers of a face.
    /// - Returns: The walls that move at least ``MovedWalls/leastDistance``, or `nil` when there are none.
    public func wallsMoved(byCompilerOf dialect: MapDialect) -> MovedWalls? {
        let planes = compiledPlanes(dialect)
        // In most brushes every wall is where it says.
        guard !planes.isEmpty else { return nil }
        let distances = BrushShape(self, dialect: dialect.exact).faces.compactMap { face in
            planes[face.index].map { plane in face.corners.reduce(0) { max($0, abs(plane.height(of: $1))) } }
        }
        .filter { $0 >= MovedWalls.leastDistance }
        return distances.max().map { MovedWalls(count: distances.count, distance: $0) }
    }

    /// Returns the brush with its walls where the game's compiler leaves them alone.
    ///
    /// A wall that is almost along an axis is put where the compiler puts it. One that isn't on whole units goes to the
    /// nearest ones, which are closer than what is left when the fractions are dropped.
    ///
    /// - Parameter dialect: How the map's game reads the numbers of a face.
    /// - Returns: The brush, or `nil` when it is too small for walls on whole units.
    public func asCompiled(by dialect: MapDialect) -> MapDocument.Brush? {
        var brush = self
        // One wall can change the corners of the next, by which the points of that are chosen.
        for _ in 0..<4 {
            let planes = brush.compiledPlanes(dialect)
            if planes.isEmpty { return BrushShape(brush, dialect: dialect).problem == nil ? brush : nil }
            let walls = BrushShape(brush, dialect: dialect.exact).faces
            for (index, plane) in planes {
                let isStraight = abs(plane.normal[plane.textureAxis]) == 1
                let near = walls.first { $0.index == index }.flatMap { wall in
                    dialect.hasWholePoints && !isStraight
                        ? WallPoints.whole(near: wall.corners, facing: wall.plane.normal) : nil
                }
                brush.faces[index].points =
                    near
                    ?? brush.faces[index].points.map { point in
                        let there = point - plane.normal * plane.height(of: point)
                        return dialect.hasWholePoints ? there.rounded(.toNearestOrAwayFromZero) : there
                    }
            }
        }
        return nil
    }

    /// Returns the planes of the walls that the compiler doesn't leave exactly where their points put them.
    ///
    /// - Parameter dialect: How the map's game reads the numbers.
    /// - Returns: The planes the compiler makes, by the walls' positions in the brush.
    private func compiledPlanes(_ dialect: MapDialect) -> [Int: FacePlane] {
        guard dialect.snapsPlanes || dialect.hasWholePoints else { return [:] }
        var planes: [Int: FacePlane] = [:]
        for index in faces.indices {
            let points = faces[index].points
            let read = dialect.hasWholePoints ? points.map { $0.rounded(.towardZero) } : points
            if !dialect.snapsPlanes, read == points { continue }
            // Points that fall together leave no plane. Then the wall goes to the nearest whole units.
            guard let exact = FacePlane(points, snaps: false) else { continue }
            let plane = FacePlane(read, snaps: dialect.snapsPlanes) ?? exact
            // A distance that is all but whole is made whole, which nobody sees.
            if plane.normal != exact.normal || read != points { planes[index] = plane }
        }
        return planes
    }
}
