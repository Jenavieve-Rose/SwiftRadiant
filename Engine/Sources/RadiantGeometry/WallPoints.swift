// SPDX-License-Identifier: GPL-2.0-or-later
//
// For: ParseBrush, id's qutils/QBSP/MAP.C and bsp/qbsp3/map.c, which read a wall's points with `atoi`
import RadiantMap

/// Chooses the three points that say in a map file where a wall is.
enum WallPoints {
    /// How many squares the area around a wall is divided into, each way, to look for whole points.
    private static let squares = 4

    /// The most columns of whole points looked at each way.
    private static let mostSteps = 48.0

    /// Returns three points of a wall's plane that have a fraction along one axis only.
    ///
    /// The compilers work in `Float`. Points far apart, whole along the other two axes, give them the wall's direction
    /// even when the wall is a thin strip far from the map's origin.
    ///
    /// - Parameters:
    ///   - corners: The wall's corners.
    ///   - normal: The direction it faces, one unit long.
    /// - Returns: The points in a map file's order, or `nil` when there are no corners.
    static func spread(over corners: [MapPoint], facing normal: SIMD3<Double>) -> MapPlanePoints? {
        guard let corner = corners.first else { return nil }
        let area = Area(around: corners, facing: normal, reach: 64)
        let distance = corner.dot(normal)
        let points = [(0.0, 0.0), (0, 1), (1, 1)].map { across, along in
            var point = area.low
            point[area.across] += across * area.size[area.across]
            point[area.along] += along * area.size[area.along]
            point[area.depth] = 0
            point[area.depth] = (distance - point.dot(normal)) / normal[area.depth]
            return point
        }
        // Across, along and depth follow each other like x, y and z, so the order depends only on the side it faces.
        let isForward = normal[area.depth] > 0
        return isForward
            ? MapPlanePoints(points[0], points[1], points[2]) : MapPlanePoints(points[2], points[1], points[0])
    }

    /// The part of the grid around a wall, seen along the axis the wall faces most.
    private struct Area {
        /// The axis the wall faces most.
        let depth: Int

        /// The axis after ``depth``.
        let across: Int

        /// The axis after ``across``.
        let along: Int

        /// The whole point where the area starts.
        let low: MapPoint

        /// The area's whole size.
        let size: MapPoint

        /// Works out the area.
        ///
        /// - Parameters:
        ///   - corners: The wall's corners.
        ///   - normal: The direction it faces.
        ///   - reach: The least distance from the middle to each side.
        init(around corners: [MapPoint], facing normal: SIMD3<Double>, reach: Double) {
            depth = (0..<3).max { abs(normal[$0]) < abs(normal[$1]) } ?? 2
            (across, along) = ((depth + 1) % 3, (depth + 2) % 3)
            let box = MapBox(containing: corners)
            let reach = pointwiseMax(box.size / 2, MapPoint(repeating: reach))
            low = (box.center - reach).rounded(.down)
            size = (reach * 2).rounded(.up)
        }
    }

    /// Returns three whole points whose plane is close to a wall.
    ///
    /// - Parameters:
    ///   - corners: The wall's corners.
    ///   - normal: The direction it faces, one unit long.
    /// - Returns: The points, for which the corner farthest from their plane is the nearest that was found, or `nil`
    ///   when there are none.
    static func whole(near corners: [MapPoint], facing normal: SIMD3<Double>) -> MapPlanePoints? {
        guard let corner = corners.first, corners.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        else { return nil }
        let candidates = candidates(near: corners, facing: normal, distance: corner.dot(normal))
        var best: (points: MapPlanePoints, error: Double)?
        for first in candidates.indices {
            for second in candidates.indices.dropFirst(first + 1) {
                let side = candidates[first] - candidates[second]
                for third in candidates.indices.dropFirst(second + 1) {
                    guard let found = side.cross(candidates[third] - candidates[second]).unit else { continue }
                    let turn = found.dot(normal)
                    guard abs(turn) > 0.5 else { continue }
                    let distance = candidates[second].dot(found)
                    var error = 0.0
                    for corner in corners { error = max(error, abs(corner.dot(found) - distance)) }
                    guard error < (best?.error ?? .infinity) - 1e-9 else { continue }
                    let points = MapPlanePoints(candidates[first], candidates[second], candidates[third])
                    best = (turn > 0 ? points : MapPlanePoints(points.third, points.second, points.first), error)
                }
            }
        }
        return best?.points
    }

    /// Returns whole points on a wall's plane or close to it, spread over the wall and around it.
    ///
    /// - Parameters:
    ///   - corners: The wall's corners.
    ///   - normal: The direction it faces.
    ///   - distance: Its plane's distance from the origin.
    /// - Returns: The wall's own corners made whole, then the two best points of each square around it.
    private static func candidates(
        near corners: [MapPoint], facing normal: SIMD3<Double>, distance: Double
    ) -> [MapPoint] {
        // Along the axis the wall faces most, a whole point is never farther from it than half a unit.
        let area = Area(around: corners, facing: normal, reach: 32)
        let (depth, across, along, low, size) = (area.depth, area.across, area.along, area.low, area.size)
        let steps = pointwiseMax((size / mostSteps).rounded(.up), .one)
        var squaresFound = [[(point: MapPoint, error: Double)]](repeating: [], count: squares * squares)
        for column in stride(from: 0, through: size[across], by: steps[across]) {
            for row in stride(from: 0, through: size[along], by: steps[along]) {
                var point = MapPoint.zero
                point[across] = low[across] + column
                point[along] = low[along] + row
                let place = (distance - point.dot(normal)) / normal[depth]
                point[depth] = place.rounded()
                let error = abs((place - point[depth]) * normal[depth])
                let square =
                    min(squares - 1, Int(column / size[across] * Double(squares))) * squares
                    + min(squares - 1, Int(row / size[along] * Double(squares)))
                if squaresFound[square].count < 2 {
                    squaresFound[square].append((point, error))
                } else if error < squaresFound[square][1].error {
                    squaresFound[square][1] = (point, error)
                }
                if squaresFound[square].count == 2, squaresFound[square][1].error < squaresFound[square][0].error {
                    squaresFound[square].swapAt(0, 1)
                }
            }
        }
        var result: [MapPoint] = []
        for point in corners.map({ $0.rounded(.toNearestOrAwayFromZero) }) + squaresFound.joined().map(\.point)
        where !result.contains(point) {
            result.append(point)
        }
        return result
    }
}
