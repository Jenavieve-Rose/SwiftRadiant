// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Cap, CapSpecial and Patch_CapCurrent, id's q3radiant/PMESH.CPP. Ours take any number of points, face the same
// side of what they close as the curve does, and find a quarter's far corner in a box that isn't square too
public import RadiantMap

/// The part of a curve's open ends that caps fill.
public enum PatchCap: CaseIterable, Hashable, Sendable {
    /// The round part, such as the end of a post.
    case ends

    /// What is between the round part and the box around it, such as the wall above an arch.
    case corners
}

extension MapPatch {
    /// Makes flat curves that close the open ends of this one.
    ///
    /// They face the same side of what is closed as the curve: away from a post, and into a pipe. Their edges have the
    /// curve's own points, so that no gap shows between them.
    ///
    /// ```swift
    /// let wall = arch.caps(.corners).map { $0.laidFlat(pictureSize: size, scale: 1) }
    /// ```
    ///
    /// - Parameter part: What to fill.
    /// - Returns: The caps with this curve's texture, flags and settings, those at the first row or column first. Each
    ///   round end gets one, or for the corners one for every two spans of the curve. Their texture coordinates are all
    ///   0.
    public func caps(_ part: PatchCap) -> [MapPatch] {
        guard hasProperSize, !isFlat else { return [] }
        let turned = transposed()
        let ways = [self, turned]
        let round = ways.first { $0.roundEnds.contains(where: Self.isClosed) } ?? ways.first { !$0.roundEnds.isEmpty }
        guard let round else { return [] }
        let points = round.positions
        return [0, round.height - 1].flatMap { row -> [MapPatch] in
            let edge = points.map { $0[row] }
            guard Self.isRound(edge) else { return [] }
            switch part {
            case .ends: return [replacingPoints(Self.end(on: edge, isLast: row > 0))]
            case .corners: return Self.corners(on: edge, isLast: row > 0).map(replacingPoints)
            }
        }
    }

    /// The first and the last row, as far as they are round.
    private var roundEnds: [[MapPoint]] {
        [0, height - 1].map { row in columns.map { $0[row].position } }.filter(Self.isRound)
    }

    /// The axis that a round curve goes along, or `nil` for a flat one or one without a round end.
    public var roundAxis: MapAxis? {
        guard !isFlat else { return nil }
        let turned = transposed()
        let ways = [self, turned].filter { !$0.roundEnds.isEmpty }
        guard let round = ways.first(where: { $0.roundEnds.contains(where: Self.isClosed) }) ?? ways.first else {
            return nil
        }
        let way = round.positions.reduce(MapPoint.zero) { $0 + ($1.last ?? .zero) - ($1.first ?? .zero) }
        return MapAxis.allCases.max { abs(way[$0.rawValue]) < abs(way[$1.rawValue]) }
    }

    /// Whether all points lie in one plane.
    private var isFlat: Bool {
        guard let first = columns.first?.first?.position, let normal = area.unit else { return false }
        return columns.joined().allSatisfy { abs(($0.position - first).dot(normal)) < 0.01 }
    }

    /// Returns `true` if points don't lie on one line; otherwise, `false`.
    ///
    /// - Parameter edge: The points.
    /// - Returns: `true` if they enclose something.
    private static func isRound(_ edge: [MapPoint]) -> Bool {
        guard let start = edge.first, let far = edge.max(by: { ($0 - start).length < ($1 - start).length }),
            let way = (far - start).unit
        else { return false }
        return edge.contains { ($0 - start).cross(way).length > 0.1 }
    }

    /// Returns `true` if an edge ends where it begins; otherwise, `false`.
    ///
    /// - Parameter edge: Its points.
    /// - Returns: `true` if it goes all the way around.
    static func isClosed(_ edge: [MapPoint]) -> Bool {
        guard let first = edge.first, let last = edge.last else { return false }
        return (first - last).length < 0.1
    }

    /// Lays out a cap that fills a round end.
    ///
    /// - Parameters:
    ///   - edge: The points of the curve's edge.
    ///   - isLast: Whether the edge is the curve's last row, and not its first.
    /// - Returns: The points, column by column.
    private static func end(on edge: [MapPoint], isLast: Bool) -> [[MapPoint]] {
        let spans = (edge.count - 1) / 2
        if isClosed(edge), spans >= 4, spans.isMultiple(of: 2) {
            // Seen from the front, the cap has its edge the other way around than the curve beside it.
            return disc(inside: isLast ? edge : edge.reversed())
        }
        return strip(from: edge, to: [MapPoint](repeating: middle(of: edge), count: edge.count), isLast: isLast)
    }

    /// Lays out the caps that fill the corners around a round end.
    ///
    /// The curve bends toward the point between each two on it, and what is left there is filled. Two such corners share
    /// a cap, whose far side goes from one through the point between them to the other.
    ///
    /// - Parameters:
    ///   - edge: The points of the curve's edge.
    ///   - isLast: Whether the edge is the curve's last row, and not its first.
    /// - Returns: The points of each cap, column by column.
    private static func corners(on edge: [MapPoint], isLast: Bool) -> [[[MapPoint]]] {
        stride(from: 0, to: edge.count - 1, by: 4).map { start in
            let near = Array(edge[start...min(start + 4, edge.count - 1)])
            var far = near
            far[0] = near[1]
            far[near.count - 1] = near[near.count - 2]
            return strip(from: near, to: far, isLast: isLast)
        }
    }

    /// Lays out a grid of three rows between two edges.
    ///
    /// - Parameters:
    ///   - near: The points of the edge that the curve has too.
    ///   - far: The points of the other edge.
    ///   - isLast: Whether the near edge is the curve's last row, and not its first.
    /// - Returns: The points, column by column, so that the grid faces the same side as the curve.
    static func strip(from near: [MapPoint], to far: [MapPoint], isLast: Bool) -> [[MapPoint]] {
        zip(near, far).map { near, far in
            let column = [near, (near + far) / 2, far]
            return isLast ? column : column.reversed()
        }
    }

    /// Returns the point that the parts of a round end meet in.
    ///
    /// - Parameter edge: The end's points.
    /// - Returns: The middle of a ring, the far corner of a quarter, or the middle between the ends of an arch.
    private static func middle(of edge: [MapPoint]) -> MapPoint {
        let last = edge.count - 1
        if isClosed(edge) {
            let points = stride(from: 0, to: last, by: 2).map { edge[$0] }
            return points.reduce(.zero, +) / Double(points.count)
        }
        return last == 2 ? edge[0] + edge[2] - edge[1] : (edge[0] + edge[last]) / 2
    }

    /// Lays out a grid whose edge is a ring of points.
    ///
    /// A grid has no point where many edges meet, so light falls on it more evenly than on a fan.
    ///
    /// - Parameter ring: The points, counterclockwise as seen from the front, with the first one again at the end. They
    ///   are 9, 13, 17 and so on.
    /// - Returns: The points, column by column.
    private static func disc(inside ring: [MapPoint]) -> [[MapPoint]] {
        let around = ring.count - 1
        let width = around / 8 * 2
        let height = around / 2 - width
        var grid = [[MapPoint]](
            repeating: [MapPoint](repeating: .zero, count: height + 1), count: width + 1)
        for column in 0...width {
            grid[column][0] = ring[column]
            grid[column][height] = ring[2 * width + height - column]
        }
        for row in 0...height {
            grid[width][row] = ring[width + row]
            grid[0][row] = ring[around - row]
        }
        for column in 1..<width {
            for row in 1..<height {
                let (x, y) = (Double(column) / Double(width), Double(row) / Double(height))
                let sides = grid[0][row] * (1 - x) + grid[width][row] * x
                let ends = grid[column][0] * (1 - y) + grid[column][height] * y
                let low = grid[0][0] * (1 - x) + grid[width][0] * x
                let high = grid[0][height] * (1 - x) + grid[width][height] * x
                grid[column][row] = sides + ends - low * (1 - y) - high * y
            }
        }
        return grid
    }
}
