// SPDX-License-Identifier: GPL-2.0-or-later
import RadiantMap

extension WallPoints {
    /// Returns three points of the plane through a wall's corners.
    ///
    /// - Parameters:
    ///   - corners: The corners, counterclockwise when seen from outside.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: Three of the corners where they are whole, and otherwise points made for it. It is `nil` when the
    ///   corners lie on one line.
    static func through(_ corners: [MapPoint], dialect: MapDialect) -> MapPlanePoints? {
        let around = straightened(corners, dialect: dialect)
        guard let normal = ConvexHull.normal(of: around) else { return nil }
        let whole = around.filter(\.isWhole)
        var best: (points: MapPlanePoints, area: Double)?
        for first in whole.indices {
            for second in whole.indices.dropFirst(first + 1) {
                for third in whole.indices.dropFirst(second + 1) {
                    // Counterclockwise corners, turned around into a map file's order.
                    let area = (whole[second] - whole[first]).cross(whole[third] - whole[first]).length
                    guard area > (best?.area ?? 0.5) else { continue }
                    best = (MapPlanePoints(whole[third], whole[second], whole[first]), area)
                }
            }
        }
        if let best, let plane = FacePlane(best.points, snaps: false),
            around.allSatisfy({ abs(plane.height(of: $0)) < ConvexHull.tolerance })
        {
            return best.points
        }
        if dialect.hasWholePoints { return self.whole(near: around, facing: normal) }
        return spread(over: around, facing: normal)?.map { $0.tidied() }
    }

    /// Returns the corners of a wall as the game's compiler will straighten it.
    ///
    /// The compiler turns a wall that is almost along an axis onto it, about the first of the wall's points. With the
    /// corners straight beforehand, the wall ends in the middle of them, whichever point comes first.
    ///
    /// - Parameters:
    ///   - around: The wall's corners.
    ///   - dialect: How the map's game reads the numbers.
    /// - Returns: The corners, on one plane along an axis if the compiler would put the wall there.
    private static func straightened(_ around: [MapPoint], dialect: MapDialect) -> [MapPoint] {
        guard dialect.snapsPlanes, let wall = ConvexHull.normal(of: around),
            let points = spread(over: around, facing: wall), let plane = FacePlane(points),
            let axis = (0..<3).first(where: { abs(plane.normal[$0]) == 1 })
        else { return around }
        let places = around.map { $0[axis] }
        guard let low = places.min(), let high = places.max(), low < high else { return around }
        return around.map { corner in
            var corner = corner
            corner[axis] = (low + high) / 2
            return corner.tidied()
        }
    }
}
