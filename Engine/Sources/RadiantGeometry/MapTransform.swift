// SPDX-License-Identifier: GPL-2.0-or-later
//
// Follows: Select_FlipAxis, Select_Scale and Select_RotateAxis, id's q3radiant/SELECT.CPP
public import RadiantMap

/// One of the map's three axes.
public enum MapAxis: Int, CaseIterable, Sendable {
    /// East.
    case x

    /// North.
    case y

    /// Up.
    case z
}

/// A change of place, turn, size or slant, for every point of an object at once.
///
/// ```swift
/// let turn = MapTransform.turn(.z, degrees: 90, about: box.center)
/// turn(point)
/// ```
public struct MapTransform: Equatable, Sendable {
    /// Where the change takes a step along each axis.
    let columns: [SIMD3<Double>]

    /// Where the change takes the map's origin.
    let offset: MapPoint

    /// The change that changes nothing.
    public static let identity = MapTransform.move(by: .zero)

    /// Creates a change.
    ///
    /// - Parameters:
    ///   - columns: Where it takes a step along each axis.
    ///   - offset: Where it takes the origin.
    private init(columns: [SIMD3<Double>], offset: MapPoint) {
        self.columns = columns
        self.offset = offset
    }

    /// Creates a change that leaves a point where it is.
    ///
    /// - Parameters:
    ///   - columns: Where it takes a step along each axis.
    ///   - center: The point.
    private init(columns: [SIMD3<Double>], about center: MapPoint) {
        self.init(columns: columns, offset: .zero)
        self = MapTransform(columns: columns, offset: center - turned(center))
    }

    /// A move.
    ///
    /// - Parameter offset: How far along each axis.
    /// - Returns: The change.
    public static func move(by offset: MapPoint) -> MapTransform {
        MapTransform(columns: [[1, 0, 0], [0, 1, 0], [0, 0, 1]], offset: offset)
    }

    /// A turn about a line along one of the axes, counterclockwise when seen from the axis's far end.
    ///
    /// Quarter turns are exact.
    ///
    /// - Parameters:
    ///   - axis: The axis.
    ///   - degrees: How far.
    ///   - center: A point on the line.
    /// - Returns: The change.
    public static func turn(_ axis: MapAxis, degrees: Double, about center: MapPoint) -> MapTransform {
        let circle = degrees.truncatingRemainder(dividingBy: 360)
        let (sine, cosine) = TexturePlacement.sineAndCosine(degrees: circle < 0 ? circle + 360 : circle)
        let (first, second) = ((axis.rawValue + 1) % 3, (axis.rawValue + 2) % 3)
        var columns = identity.columns
        columns[first][first] = cosine
        columns[first][second] = sine
        columns[second][first] = -sine
        columns[second][second] = cosine
        return MapTransform(columns: columns, about: center)
    }

    /// A change of size.
    ///
    /// - Parameters:
    ///   - factors: How many times as large along each axis.
    ///   - center: The point that stays.
    /// - Returns: The change.
    public static func scale(by factors: SIMD3<Double>, about center: MapPoint) -> MapTransform {
        MapTransform(columns: [[factors.x, 0, 0], [0, factors.y, 0], [0, 0, factors.z]], about: center)
    }

    /// A flip to the other side of a point.
    ///
    /// - Parameters:
    ///   - axis: The axis whose direction is turned around.
    ///   - center: The point.
    /// - Returns: The change.
    public static func flip(_ axis: MapAxis, about center: MapPoint) -> MapTransform {
        var factors = SIMD3<Double>.one
        factors[axis.rawValue] = -1
        return scale(by: factors, about: center)
    }

    /// A slant.
    ///
    /// - Parameters:
    ///   - axis: The axis that points slide along.
    ///   - other: The axis that says how far: more, the farther a point is from the center along it.
    ///   - amount: How far a point slides for each unit.
    ///   - center: The point that stays.
    /// - Returns: The change.
    public static func shear(
        _ axis: MapAxis, along other: MapAxis, by amount: Double, about center: MapPoint
    ) -> MapTransform {
        var columns = identity.columns
        columns[other.rawValue][axis.rawValue] += amount
        return MapTransform(columns: columns, about: center)
    }

    /// The smallest turn that takes one direction to another, and a point to its new place.
    ///
    /// - Parameters:
    ///   - old: The direction before, one unit long.
    ///   - new: The direction after, one unit long.
    ///   - point: The point before.
    ///   - place: The point after.
    /// - Returns: The change. For opposite directions, which have no smallest turn, it is a move.
    static func turn(
        from old: SIMD3<Double>, to new: SIMD3<Double>, taking point: MapPoint, to place: MapPoint
    ) -> MapTransform {
        let (axis, cosine) = (old.cross(new), old.dot(new))
        guard cosine > -0.9999 else { return .move(by: place - point) }
        // Rodrigues' formula, with the sine inside the axis.
        let columns = identity.columns.map { step in
            step * cosine + axis.cross(step) + axis * (axis.dot(step) / (1 + cosine))
        }
        let turn = MapTransform(columns: columns, offset: .zero)
        return MapTransform(columns: columns, offset: place - turn(point))
    }

    /// Returns this change followed by another.
    ///
    /// - Parameter next: The other change.
    /// - Returns: Both as one.
    public func then(_ next: MapTransform) -> MapTransform {
        MapTransform(columns: columns.map { next.turned($0) }, offset: next(offset))
    }

    /// Returns a point's new place.
    ///
    /// - Parameter point: The point.
    /// - Returns: Where the change takes it.
    public func callAsFunction(_ point: MapPoint) -> MapPoint { turned(point) + offset }

    /// Returns a direction after the change, which a move leaves alone.
    ///
    /// - Parameter direction: The direction.
    /// - Returns: The new direction, as long as the change makes it.
    func turned(_ direction: SIMD3<Double>) -> SIMD3<Double> {
        columns[0] * direction.x + columns[1] * direction.y + columns[2] * direction.z
    }

    /// Returns the sum that gives at a point's new place what another gave at its old one.
    ///
    /// A plane's normal is such a sum, and so is a texture's axis.
    ///
    /// - Parameter sum: The factors of the old sum.
    /// - Returns: The factors of the new one. The change must have an ``inverse``.
    func carried(_ sum: SIMD3<Double>) -> SIMD3<Double> {
        let rows = [columns[1].cross(columns[2]), columns[2].cross(columns[0]), columns[0].cross(columns[1])]
        return (rows[0] * sum.x + rows[1] * sum.y + rows[2] * sum.z) / volume
    }

    /// How many times as large the change makes a solid, negative when it is a mirror image.
    private var volume: Double { columns[0].dot(columns[1].cross(columns[2])) }

    /// A Boolean value that indicates whether the change makes a mirror image.
    public var isMirrored: Bool { volume < 0 }

    /// A Boolean value that indicates whether the change only moves.
    public var isMove: Bool { columns == Self.identity.columns }

    /// A Boolean value that indicates whether the change keeps every length and angle.
    public var isRigid: Bool {
        (0..<3).allSatisfy { first in
            (0..<3).allSatisfy { second in
                abs(columns[first].dot(columns[second]) - (first == second ? 1 : 0)) < 1e-9
            }
        }
    }

    /// The change that takes every point back, or `nil` when this one flattens what it changes.
    public var inverse: MapTransform? {
        guard abs(volume) > 1e-9, volume.isFinite else { return nil }
        let rows = [carried([1, 0, 0]), carried([0, 1, 0]), carried([0, 0, 1])]
        let back = (0..<3).map { SIMD3(rows[0][$0], rows[1][$0], rows[2][$0]) }
        let turn = MapTransform(columns: back, offset: .zero)
        return MapTransform(columns: back, offset: -turn(offset))
    }
}

extension MapPoint {
    /// Returns the point without the noise of the sums it came from, so that a file has short numbers.
    ///
    /// - Parameter parts: How many parts of a unit are kept: a millionth, unless given.
    /// - Returns: The nearest point with that many parts, and never a negative 0.
    func tidied(parts: Double = 1e6) -> MapPoint { (self * parts).rounded(.toNearestOrAwayFromZero) / parts + 0 }

    /// Returns `true` if every coordinate is a whole number; otherwise, `false`.
    var isWhole: Bool { self == rounded(.toNearestOrAwayFromZero) }
}

extension MapPlanePoints {
    /// Returns `true` if every coordinate of the three points is a whole number; otherwise, `false`.
    var isWhole: Bool { first.isWhole && second.isWhole && third.isWhole }
}
