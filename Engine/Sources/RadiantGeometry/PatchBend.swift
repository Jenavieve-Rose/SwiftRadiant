// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Patch_BendToggle and Patch_SelectBendNormal, id's q3radiant/PMESH.CPP. id's editor turns the rows on one side
// of a chosen one; ours bends the whole curve evenly, which gives the same for a quarter turn of three rows
public import RadiantMap

/// An even bend of curves along one axis.
///
/// One end stays, and the other turns around an axis at right angles to the length. A bend by a quarter turn moves it by
/// half the length forward and to the side, so that it stays on the grid.
///
/// ```swift
/// let bend = PatchBend(.y, along: .z, movesHigh: true, of: box, degrees: 90)
/// let elbow = bend.bending(pipe)
/// ```
public struct PatchBend: Sendable {
    /// The most that one span of points can turn, in degrees.
    private static let mostPerSpan = 90.0

    /// The step in which ``largestAngle(along:around:of:)`` counts, in degrees.
    private static let step = 15.0

    /// The middle of the end that stays.
    private let start: MapPoint

    /// The direction from the end that stays to the one that moves.
    private let forward: MapPoint

    /// The direction the curve bends in at first.
    private let side: MapPoint

    /// The box's size along ``forward``.
    private let length: Double

    /// How far the bend turns, in radians.
    private let angle: Double

    /// How far the bend's middle is from the box's middle line.
    private let radius: Double

    /// Lays out a bend.
    ///
    /// - Parameters:
    ///   - axis: The axis to turn around.
    ///   - along: The axis of the length, which is another one.
    ///   - movesHigh: Whether the end with the larger coordinate moves, and not the other one.
    ///   - box: The box around everything that is bent.
    ///   - degrees: How far the end turns, counterclockwise when seen from the far end of `axis`. It is brought into
    ///     what ``largestAngle(along:around:of:)`` allows.
    public init(_ axis: MapAxis, along: MapAxis, movesHigh: Bool, of box: MapBox, degrees: Double) {
        let most = Self.largestAngle(along: along, around: axis, of: box)
        let degrees = min(max(degrees, -most), most)
        var (forward, around) = (MapPoint.zero, MapPoint.zero)
        forward[along.rawValue] = movesHigh ? 1 : -1
        around[axis.rawValue] = degrees < 0 ? -1 : 1
        self.forward = forward
        side = around.cross(forward)
        length = box.size[along.rawValue]
        var start = box.center
        start[along.rawValue] = movesHigh ? box.minimum[along.rawValue] : box.maximum[along.rawValue]
        self.start = start
        angle = abs(degrees) * .pi / 180
        radius = Self.radius(degrees: abs(degrees), length: length)
    }

    /// Returns how far a box can be bent before its inner side folds.
    ///
    /// - Parameters:
    ///   - along: The axis of the length.
    ///   - axis: The axis to turn around.
    ///   - box: The box.
    /// - Returns: The angle in steps of 15 degrees, up to 360.
    public static func largestAngle(along: MapAxis, around axis: MapAxis, of box: MapBox) -> Double {
        guard along != axis, let side = MapAxis.allCases.first(where: { $0 != along && $0 != axis }) else { return 0 }
        let (length, half) = (box.size[along.rawValue], box.size[side.rawValue] / 2)
        guard length > 0 else { return 0 }
        var most = 0.0
        while most < 360, radius(degrees: most + step, length: length) >= half - 1e-9 { most += step }
        return most
    }

    /// Returns how far the middle of a bend is from the middle line.
    ///
    /// The control points of the middle line are as far apart after the bend as before.
    ///
    /// - Parameters:
    ///   - degrees: How far the bend turns.
    ///   - length: How long the curve is.
    /// - Returns: The distance.
    private static func radius(degrees: Double, length: Double) -> Double {
        let parts = max(1, ((degrees - 1e-6) / mostPerSpan).rounded(.up))
        let half = degrees / parts / 2 * .pi / 180
        return half > 0 ? length / (2 * parts * tangent(half)) : .infinity
    }

    /// Returns the tangent of an angle below a right one.
    ///
    /// - Parameter angle: The angle in radians.
    /// - Returns: The tangent, which is 1 for half a right angle.
    private static func tangent(_ angle: Double) -> Double {
        let (sine, cosine) = TexturePlacement.sineAndCosine(degrees: angle * 180 / .pi)
        return abs(angle - .pi / 4) < 1e-12 ? 1 : sine / cosine
    }

    // MARK: Bending

    /// Returns a curve after the bend.
    ///
    /// Where the bend turns more than a right angle within one span, the curve gets more points first.
    ///
    /// - Parameter patch: The curve, inside the box.
    /// - Returns: The new curve with the same picture.
    public func bending(_ patch: MapPatch) -> MapPatch {
        guard angle > 0, length > 0, patch.hasProperSize else { return patch }
        let patch = divided(divided(patch, .columns), .rows)
        let points = patch.positions
        var new = patch
        for column in points.indices {
            for row in points[column].indices {
                var pairs: [(MapPoint, MapPoint)] = []
                if !column.isMultiple(of: 2) { pairs.append((points[column - 1][row], points[column + 1][row])) }
                if !row.isMultiple(of: 2) { pairs.append((points[column][row - 1], points[column][row + 1])) }
                let pair = pairs.max { turn(from: $0.0, to: $0.1) < turn(from: $1.0, to: $1.1) }
                new.columns[column][row].position = place(of: points[column][row], between: pair).tidied()
            }
        }
        return new
    }

    /// Returns the curve with enough points for the bend along one of its sides.
    ///
    /// - Parameters:
    ///   - patch: The curve.
    ///   - direction: What to add.
    /// - Returns: The curve, of the same shape.
    private func divided(_ patch: MapPatch, _ direction: PatchDirection) -> MapPatch {
        var patch = patch
        var span = 0
        while true {
            let count = direction == .columns ? patch.width : patch.height
            guard span * 2 + 2 < count, count + 2 <= PatchForm.mostPoints else { return patch }
            let points = patch.positions
            let lines =
                direction == .columns
                ? points[0].indices.map { (points[span * 2][$0], points[span * 2 + 2][$0]) }
                : points.map { ($0[span * 2], $0[span * 2 + 2]) }
            if lines.contains(where: { turn(from: $0.0, to: $0.1) > Self.mostPerSpan * .pi / 180 + 1e-6 }) {
                patch = patch.dividing(direction, span: span)
            } else {
                span += 1
            }
        }
    }

    /// Returns how far the bend turns between two points.
    ///
    /// - Parameters:
    ///   - first: A point.
    ///   - second: Another.
    /// - Returns: The angle, which isn't below 0.
    private func turn(from first: MapPoint, to second: MapPoint) -> Double {
        abs((second - first).dot(forward)) / length * angle
    }

    /// Returns the place of a control point after the bend.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - pair: The points on the curve before and after it, or `nil` when it is on the curve itself.
    /// - Returns: The place.
    private func place(of point: MapPoint, between pair: (MapPoint, MapPoint)?) -> MapPoint {
        guard let pair, turn(from: pair.0, to: pair.1) > 1e-9 else { return place(of: point) }
        let way = pair.1 - pair.0
        let offset = point - pair.0
        if let unit = way.unit, offset.cross(unit).length < 0.01 {
            // Between two points of a straight line, it goes where the directions at both of them meet.
            let ends = (along(pair.0), along(pair.1))
            let half = abs(ends.1 - ends.0) / 2
            let (_, cosine) = TexturePlacement.sineAndCosine(degrees: half * 180 / .pi)
            return place(of: point, turned: (ends.0 + ends.1) / 2, stretch: 1 / cosine)
        }
        let middle = place(of: (pair.0 + point * 2 + pair.1) / 4)
        return middle * 2 - (place(of: pair.0) + place(of: pair.1)) / 2
    }

    /// Returns the angle that the bend has reached at a point.
    ///
    /// - Parameter point: The point.
    /// - Returns: The angle in radians.
    private func along(_ point: MapPoint) -> Double { (point - start).dot(forward) / length * angle }

    /// Returns the place of a point after the bend.
    ///
    /// - Parameters:
    ///   - point: The point.
    ///   - turned: The angle at its place, or `nil` for the one it has.
    ///   - stretch: How much farther from the bend's middle it goes.
    /// - Returns: The place.
    private func place(of point: MapPoint, turned: Double? = nil, stretch: Double = 1) -> MapPoint {
        let offset = point - start
        let inward = offset.dot(side)
        let rest = offset - forward * offset.dot(forward) - side * inward
        let (sine, cosine) = TexturePlacement.sineAndCosine(degrees: (turned ?? along(point)) * 180 / .pi)
        let distance = (radius - inward) * stretch
        return start + rest + side * (radius - distance * cosine) + forward * (distance * sine)
    }
}
