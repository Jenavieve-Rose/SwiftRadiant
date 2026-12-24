// SPDX-License-Identifier: GPL-2.0-or-later
public import RadiantMap

/// The sums on points of a map that shapes are worked out with.
///
/// They use `Double`, as a map's text can hold more digits than `Float` does.
extension SIMD3<Double> {
    /// Returns the dot product with another vector.
    ///
    /// - Parameter other: The other vector.
    /// - Returns: The sum of the products of their parts.
    func dot(_ other: Self) -> Double { (self * other).sum() }

    /// Returns the cross product with another vector.
    ///
    /// - Parameter other: The other vector.
    /// - Returns: A vector at right angles to both.
    func cross(_ other: Self) -> Self {
        Self(y * other.z - z * other.y, z * other.x - x * other.z, x * other.y - y * other.x)
    }

    /// The vector's length.
    var length: Double { dot(self).squareRoot() }

    /// The vector made one unit long, or `nil` when it has no direction.
    var unit: Self? {
        let length = length
        return length > 1e-12 && length.isFinite ? self / length : nil
    }
}

/// A box along the map's axes.
///
/// ```swift
/// var box = MapBox(containing: brush.points)
/// box.size  // [64, 64, 128]
/// ```
public struct MapBox: Equatable, Sendable {
    /// The corner with the smallest coordinates.
    public var minimum: MapPoint

    /// The corner with the largest coordinates.
    public var maximum: MapPoint

    /// A box that holds nothing, to add points to.
    public static let empty = MapBox(
        minimum: MapPoint(repeating: .infinity), maximum: MapPoint(repeating: -.infinity))

    /// Creates a box from its corners.
    ///
    /// - Parameters:
    ///   - minimum: The corner with the smallest coordinates.
    ///   - maximum: The corner with the largest coordinates.
    public init(minimum: MapPoint, maximum: MapPoint) {
        self.minimum = minimum
        self.maximum = maximum
    }

    /// Creates the smallest box around some points.
    ///
    /// - Parameter points: The points. Without any, the box is empty.
    public init(containing points: some Sequence<MapPoint>) {
        self = .empty
        for point in points { insert(point) }
    }

    /// Grows the box to hold a point.
    ///
    /// - Parameter point: The point.
    public mutating func insert(_ point: MapPoint) {
        minimum = pointwiseMin(minimum, point)
        maximum = pointwiseMax(maximum, point)
    }

    /// Grows the box to hold another box.
    ///
    /// - Parameter box: The other box.
    public mutating func insert(_ box: MapBox) {
        minimum = pointwiseMin(minimum, box.minimum)
        maximum = pointwiseMax(maximum, box.maximum)
    }

    /// A Boolean value that indicates whether the box holds nothing.
    public var isEmpty: Bool { any(minimum .> maximum) }

    /// The lengths of the box's sides.
    public var size: MapPoint { maximum - minimum }

    /// The point in the middle of the box.
    public var center: MapPoint { (minimum + maximum) / 2 }

    /// Returns the box moved by an offset.
    ///
    /// - Parameter offset: How far to move it along each axis.
    /// - Returns: The moved box.
    public func moved(by offset: MapPoint) -> MapBox { MapBox(minimum: minimum + offset, maximum: maximum + offset) }

    /// Returns `true` if two boxes share some space; otherwise, `false`.
    ///
    /// - Parameter other: The other box.
    /// - Returns: `true` if they do more than touch.
    func sharesSpace(with other: MapBox) -> Bool {
        all(minimum .< other.maximum) && all(maximum .> other.minimum)
    }

    /// The box's eight corners.
    ///
    /// Bit 0 of a corner's position chooses the larger x, bit 1 the larger y and bit 2 the larger z.
    public var corners: [MapPoint] {
        (0..<8).map { corner in
            MapPoint(
                corner & 1 == 0 ? minimum.x : maximum.x, corner & 2 == 0 ? minimum.y : maximum.y,
                corner & 4 == 0 ? minimum.z : maximum.z)
        }
    }
}
