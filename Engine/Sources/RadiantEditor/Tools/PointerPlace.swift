// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
public import RadiantGeometry
import RadiantMap
import simd

/// Where the pointer is, in the map.
public enum PointerPlace: Equatable, Sendable {
    /// In the 3D view: somewhere along a line from the viewer.
    case solid(PickRay)

    /// In a flat view: to the right, and up.
    case flat(FlatAxis, SIMD2<Double>)

    /// The farthest from the viewer that a place still counts, so that a drag toward the horizon doesn't send an object
    /// out of the map.
    private static let farthest = 16_384.0

    /// Returns the place on a plane at right angles to an axis.
    ///
    /// - Parameters:
    ///   - axis: The axis.
    ///   - level: The plane's place along it.
    /// - Returns: The point, or `nil` when the pointer isn't over the plane. In a flat view the axis is the one it looks
    ///   along, or the answer lies on the plane's edge.
    func point(across axis: MapAxis, at level: Double) -> MapPoint? {
        switch self {
        case .solid(let ray):
            let slope = ray.direction[axis.rawValue]
            guard abs(slope) > 1e-6 else { return nil }
            let distance = (level - ray.origin[axis.rawValue]) / slope
            guard distance > 0, distance < Self.farthest else { return nil }
            var point = ray.origin + ray.direction * distance
            point[axis.rawValue] = level
            return point
        case .flat(let view, let place):
            var point = MapPoint.zero
            point[axis.rawValue] = level
            point[view.across] = place.x
            point[view.up] = place.y
            return point
        }
    }

    /// Returns the place on the upright plane through a point that faces the viewer.
    ///
    /// - Parameter point: The point.
    /// - Returns: The place, or `nil` when the viewer looks straight up or down.
    func uprightPoint(through point: MapPoint) -> MapPoint? {
        guard case .solid(let ray) = self else { return nil }
        let normal = SIMD3(ray.direction.x, ray.direction.y, 0)
        let slope = (normal * ray.direction).sum()
        guard slope > 1e-4 else { return nil }
        let distance = (normal * (point - ray.origin)).sum() / slope
        return distance > 0 && distance < Self.farthest ? ray.origin + ray.direction * distance : nil
    }

    /// Returns how far along any line the pointer is in the 3D view.
    ///
    /// - Parameters:
    ///   - direction: The line's direction, of any length.
    ///   - point: The point to count from.
    /// - Returns: The distance to the line's point nearest to the pointer, or `nil` in a flat view, or when the viewer
    ///   looks along the line.
    func distance(along direction: SIMD3<Double>, from point: MapPoint) -> Double? {
        guard case .solid(let ray) = self, simd_length(direction) > 0 else { return nil }
        let way = simd_normalize(direction)
        let slope = simd_dot(way, ray.direction)
        let spread = 1 - slope * slope
        guard spread > 1e-3 else { return nil }
        let offset = ray.origin - point
        let along = (simd_dot(offset, way) - simd_dot(offset, ray.direction) * slope) / spread
        return abs(along) < Self.farthest ? along : nil
    }

    /// Returns how far along a line parallel to an axis the pointer is.
    ///
    /// - Parameters:
    ///   - axis: The axis.
    ///   - point: A point on the line.
    /// - Returns: The coordinate along the axis of the line's point nearest to the pointer, or `nil` when the view looks
    ///   along the line.
    func level(along axis: MapAxis, through point: MapPoint) -> Double? {
        switch self {
        case .solid(let ray):
            let slope = ray.direction[axis.rawValue]
            let spread = 1 - slope * slope
            guard spread > 1e-3 else { return nil }
            let offset = ray.origin - point
            let along = (offset[axis.rawValue] - (offset * ray.direction).sum() * slope) / spread
            return abs(along) < Self.farthest ? point[axis.rawValue] + along : nil
        case .flat(let view, let place):
            if view.across == axis.rawValue { return place.x }
            return view.up == axis.rawValue ? place.y : nil
        }
    }
}

/// The keys held during a drag.
public struct DragModifiers: OptionSet, Sendable {
    /// The keys as bits.
    public let rawValue: Int

    /// Creates a set of keys.
    ///
    /// - Parameter rawValue: The keys as bits.
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// Keep a move on one axis.
    public static let straight = DragModifiers(rawValue: 1)

    /// In the 3D view, move up and down instead of along the floor.
    public static let vertical = DragModifiers(rawValue: 2)

    /// Turn by any angle, and not in steps.
    public static let free = DragModifiers(rawValue: 4)
}
